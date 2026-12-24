	.arch i8086
	.code16
	.text

	.equ FM_CH_COUNT, 6
	.equ MAX_CH,      6

	.equ NOTE_MIN,    0x00
	.equ NOTE_MAX,    0x5F
	.equ NOTEL_MIN,   0x60
	.equ NOTEL_MAX,   0xBF

	.equ COM_REST,    0xC0
	.equ COM_KEYOFF,  0xC1
	.equ COM_DRUM,    0xC2
	.equ COM_LEN,     0xC3
	.equ COM_INST,    0xC4
	.equ COM_VOL,     0xC5
	.equ COM_PITCH,   0xC6
	.equ COM_FADE,    0xC7
	.equ COM_RAW,     0xC8
	.equ COM_JUMP,    0xFE
	.equ COM_END,     0xFF

	.equ PORT_FM0_ADDR, 0x04D8
	.equ PORT_FM0_DATA, 0x04DA
	.equ PORT_FM1_ADDR, 0x04DC
	.equ PORT_FM1_DATA, 0x04DE
	.equ PORT_FM_STAT,  0x04D8
	.equ PORT_WAIT_06C, 0x006C

	.equ WAIT_ADDR_CNT, 3
	.equ WAIT_DATA_CNT, 8

	.equ FM_INST_BYTES, 25
	.equ FM_INST_COUNT, 3

	.ifndef NOTE_OFFSET
	.equ NOTE_OFFSET, 0
	.endif

	.global snd_init
	.global snd_init_rel
	.global snd_stop
	.global snd_fade
	.global snd_update
	.global hw_mute_all
	.global set_fm
	.global fm_ext_enabled

	.include "KEYTOW.INC"

/* ------------------------------------------------------------------
 * ワークエリア・テーブル（.section .data）
 * ------------------------------------------------------------------ */
	.section .data
fm_ext_enabled:
	.byte	1
fm_cur_bank:
	.byte	0

ch_ptr:
	.word	0, 0, 0, 0, 0, 0
ch_active:
	.byte	0, 0, 0, 0, 0, 0
ch_wait:
	.byte	0, 0, 0, 0, 0, 0
ch_len:
	.byte	6, 6, 6, 6, 6, 6
ch_inst:
	.byte	0, 0, 0, 0, 0, 0
ch_vol:
	.byte	14, 14, 14, 14, 14, 14

fade_mode:
	.byte	0
fade_speed:
	.byte	1
fade_timer:
	.byte	0
fade_att:
	.byte	0
fade_max:
	.byte	15

song_base:
	.word	0
song_rel:
	.byte	1

fm_ch_bank:
	.byte	0, 0, 0, 1, 1, 1
fm_ch_slot:
	.byte	0, 1, 2, 0, 1, 2
fm_ch_key_code:
	.byte	0, 1, 2, 4, 5, 6

opn_slot_op_ofs:
	.byte	0x00, 0x08, 0x04, 0x0C
	.byte	0x01, 0x09, 0x05, 0x0D
	.byte	0x02, 0x0A, 0x06, 0x0E

fm_inst_table:
	/* @0 : PSG寄せ */
	.byte	0x14
	.byte	0x01, 0x01, 0x01, 0x01
	.byte	34, 16, 127, 127
	.byte	0x1F, 0x1F, 0x1F, 0x1F
	.byte	0, 0, 0, 0
	.byte	0, 0, 0, 0
	.byte	0x0E, 0x0E, 0x0E, 0x0E

	/* @1 : 基準音色 */
	.byte	0x04
	.byte	0x01, 0x01, 0x01, 0x01
	.byte	0x20, 0x18, 0x20, 0x00
	.byte	0x1F, 0x1F, 0x1F, 0x1F
	.byte	0x05, 0x05, 0x05, 0x05
	.byte	0x00, 0x00, 0x00, 0x00
	.byte	0x17, 0x17, 0x17, 0x17

	/* @2: ベース寄りテスト用 */
	.byte	0x00
	.byte	0x01, 0x01, 0x01, 0x01
	.byte	0x28, 0x20, 0x20, 0x02
	.byte	0x1F, 0x1F, 0x1F, 0x1F
	.byte	0x08, 0x06, 0x06, 0x04
	.byte	0x02, 0x02, 0x02, 0x02
	.byte	0x26, 0x26, 0x26, 0x16

	.text

/* ------------------------------------------------------------------
 * チャンネル有効判定: BX = ch (0..5)
 * CF=1 利用可, CF=0 利用不可
 * ------------------------------------------------------------------ */
ch_is_available:
	cmpw	$MAX_CH, %bx
	jae	.Lch_avail_no

	cmpb	$1, fm_ch_bank(%bx)
	jne	.Lch_avail_yes
	cmpb	$0, fm_ext_enabled
	je	.Lch_avail_no

.Lch_avail_yes:
	stc
	ret

.Lch_avail_no:
	clc
	ret

/* ------------------------------------------------------------------
 * TOWNS ウェイト補助: CX = 回数（AX, DX 破壊）
 * 80386-16MHz?Pentium 向けにダミーI/Oと0x6Cを併用
 * ------------------------------------------------------------------ */
towns_io_wait:
	jcxz	.Lwait_done
	movw	$PORT_WAIT_06C, %dx
.Lwait_loop:
	in	%dx, %al
	xorb	%al, %al
	out	%al, %dx
	loop	.Lwait_loop
.Lwait_done:
	ret

/* ------------------------------------------------------------------
 * set_fm:
 *   入力: AL = bank (0 or 1), AH = reg, DL = data
 *   破壊: AX, DX（BX, CX, SI, DI 保持）
 * ------------------------------------------------------------------ */
set_fm:
	pushw	%bx
	pushw	%cx
	pushw	%si
	pushw	%dx
	pushw	%ax
	pushw	%di

	cmpb	$1, %al
	jne	.Lfm_chk_bank0
	cmpb	$0, fm_ext_enabled
	je	.Lfm_exit
	movw	$PORT_FM1_ADDR, %si
	jmp	.Lfm_start

.Lfm_chk_bank0:
	cmpb	$0, %al
	jne	.Lfm_exit
	movw	$PORT_FM0_ADDR, %si

.Lfm_start:
	movb	%dl, %bh		/* BH = data */
	movb	%ah, %bl		/* BL = reg */

.Lfm_busy1_loop:
	movw	$PORT_FM_STAT, %dx
	in	%dx, %al
	testb	$0x80, %al
	jnz	.Lfm_busy1_loop

	movw	%si, %dx		/* アドレスポート (0x4D8 / 0x4DC) */
	movb	%bl, %al
	out	%al, %dx

	movw	$WAIT_ADDR_CNT, %cx
	callw	towns_io_wait

.Lfm_busy2_loop:
	movw	$PORT_FM_STAT, %dx
	in	%dx, %al
	testb	$0x80, %al
	jnz	.Lfm_busy2_loop

	leaw	2(%si), %dx		/* データポート (0x4DA / 0x4DE) */
	movb	%bh, %al
	out	%al, %dx

	movw	$WAIT_DATA_CNT, %cx
	callw	towns_io_wait

.Lfm_exit:
	popw	%di
	popw	%ax
	popw	%dx
	popw	%si
	popw	%cx
	popw	%bx
	ret

/* FM音量は現状TL固定のためフックのみ維持 */
apply_vol_ch:
	ret

apply_all_vols:
	ret

/* ------------------------------------------------------------------
 * FM 音色適用: BX = fm_ch (0..5)
 * ------------------------------------------------------------------ */
hw_set_inst:
	callw	ch_is_available
	jnc	.Linst_done

	pushw	%ax
	pushw	%bx
	pushw	%cx
	pushw	%dx
	pushw	%si
	pushw	%di

	movb	ch_inst(%bx), %al
	xorb	%ah, %ah
	cmpw	$FM_INST_COUNT, %ax
	jb	.Linst_idx_ok
	xorw	%ax, %ax
.Linst_idx_ok:
	movw	$FM_INST_BYTES, %dx
	mulw	%dx
	movw	$fm_inst_table, %si
	addw	%ax, %si

	movb	fm_ch_bank(%bx), %al
	movb	%al, fm_cur_bank

	movb	fm_ch_slot(%bx), %al
	xorb	%ah, %ah
	pushw	%ax			/* slot */

	/* 0xB0 + slot : alg_fb */
	movb	(%si), %dl
	movb	%al, %ah
	addb	$0xB0, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	popw	%bx			/* BX = slot (0..2) */
	shlw	$1, %bx
	shlw	$1, %bx			/* BX = slot * 4 */

	xorw	%cx, %cx
.Lop_loop:
	pushw	%cx
	pushw	%bx
	addw	%cx, %bx
	movb	opn_slot_op_ofs(%bx), %dh
	popw	%bx

	pushw	%si
	addw	%cx, %si

	movb	1(%si), %dl
	movb	%dh, %ah
	addb	$0x30, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	movb	5(%si), %dl
	movb	%dh, %ah
	addb	$0x40, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	movb	9(%si), %dl
	movb	%dh, %ah
	addb	$0x50, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	movb	13(%si), %dl
	movb	%dh, %ah
	addb	$0x60, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	movb	17(%si), %dl
	movb	%dh, %ah
	addb	$0x70, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	movb	21(%si), %dl
	movb	%dh, %ah
	addb	$0x80, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	popw	%si
	popw	%cx
	incw	%cx
	cmpw	$4, %cx
	jb	.Lop_loop

	popw	%di
	popw	%si
	popw	%dx
	popw	%cx
	popw	%bx
	popw	%ax
.Linst_done:
	ret

/* ------------------------------------------------------------------
 * キーオン / キーオフ / 音程設定: BX = ch (0..5)
 * ------------------------------------------------------------------ */
fm_key_on_raw:
	pushw	%ax
	pushw	%dx
	movb	fm_ch_key_code(%bx), %dl
	orb	$0xF0, %dl
	movb	$0x28, %ah
	xorb	%al, %al
	callw	set_fm
	popw	%dx
	popw	%ax
	ret

fm_key_off_raw:
	pushw	%ax
	pushw	%dx
	movb	fm_ch_key_code(%bx), %dl
	movb	$0x28, %ah
	xorb	%al, %al
	callw	set_fm
	popw	%dx
	popw	%ax
	ret

hw_key_on:
	callw	ch_is_available
	jnc	.Lkon_done
	callw	fm_key_off_raw
	callw	fm_key_on_raw
.Lkon_done:
	ret

hw_key_off:
	callw	ch_is_available
	jnc	.Lkoff_done
	callw	fm_key_off_raw
.Lkoff_done:
	ret

/* AL = note_id, BX = ch (0..5) */
hw_set_note:
	callw	ch_is_available
	jnc	.Lnote_done

	pushw	%ax
	pushw	%cx
	pushw	%dx
	pushw	%si

	cbw
	addw	$NOTE_OFFSET, %ax
	cmpw	$0, %ax
	jge	.Lnote_low_ok
	xorw	%ax, %ax
.Lnote_low_ok:
	cmpw	$95, %ax
	jle	.Lnote_high_ok
	movw	$95, %ax
.Lnote_high_ok:
	shlw	$1, %ax

	movb	fm_ch_slot(%bx), %cl
	movw	$key_table, %si
	addw	%ax, %si

	movb	(%si), %dl
	movb	$0xA4, %ah
	addb	%cl, %ah
	movb	fm_ch_bank(%bx), %al
	callw	set_fm

	movb	1(%si), %dl
	movb	$0xA0, %ah
	addb	%cl, %ah
	movb	fm_ch_bank(%bx), %al
	callw	set_fm

	popw	%si
	popw	%dx
	popw	%cx
	popw	%ax
.Lnote_done:
	ret

hw_mute_all:
	pushw	%ax
	pushw	%bx
	pushw	%dx
	xorw	%bx, %bx
.Lmute_fm_loop:
	callw	fm_key_off_raw
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lmute_fm_loop
	popw	%dx
	popw	%bx
	popw	%ax
	ret

resolve_addr:
	cmpb	$0, song_rel
	je	.Lres_done
	addw	song_base, %ax
.Lres_done:
	ret

/* ------------------------------------------------------------------
 * 公開 API: snd_init(song_data), snd_init_rel(song_data)
 * ------------------------------------------------------------------ */
snd_init:
	pushw	%bx
	pushw	%cx
	pushw	%dx
	pushw	%si
	pushw	%bp
	movw	%sp, %bp
	movw	12(%bp), %ax
	popw	%bp
	movb	$0, song_rel
	jmp	.Lsnd_init_common

snd_init_rel:
	pushw	%bx
	pushw	%cx
	pushw	%dx
	pushw	%si
	pushw	%bp
	movw	%sp, %bp
	movw	12(%bp), %ax
	popw	%bp
	movw	%ax, song_base
	movb	$1, song_rel

.Lsnd_init_common:
	movw	%ax, %si
	xorw	%bx, %bx
.Linit_ch_loop:
	movw	%bx, %di
	shlw	$1, %di
	movw	$0, ch_ptr(%di)
	movb	$0, ch_active(%bx)
	movb	$0, ch_wait(%bx)
	movb	$6, ch_len(%bx)
	movb	$0, ch_inst(%bx)
	movb	$14, ch_vol(%bx)
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Linit_ch_loop

	movb	$0, fade_mode
	movb	$1, fade_speed
	movb	$0, fade_timer
	movb	$0, fade_att
	movb	$15, fade_max

	callw	hw_mute_all

	lodsb
	cmpb	$0, %al
	je	.Linit_exit

	movb	%al, %cl
	xorb	%ch, %ch
	cmpw	$MAX_CH, %cx
	jbe	.Ltrk_cnt_ok
	movw	$MAX_CH, %cx
.Ltrk_cnt_ok:
	xorw	%bx, %bx
.Ltrk_loop:
	cmpw	%cx, %bx
	jae	.Linit_exit
	lodsw
	callw	ch_is_available
	jnc	.Ltrk_skip
	callw	resolve_addr
	movw	%bx, %di
	shlw	$1, %di
	movw	%ax, ch_ptr(%di)
	movb	$1, ch_active(%bx)
	movb	$0, ch_wait(%bx)
	callw	hw_set_inst
.Ltrk_skip:
	incw	%bx
	jmp	.Ltrk_loop

.Linit_exit:
	popw	%si
	popw	%dx
	popw	%cx
	popw	%bx
	ret

snd_stop:
	pushw	%bx
	xorw	%bx, %bx
.Lstop_loop:
	movb	$0, ch_active(%bx)
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lstop_loop
	callw	hw_mute_all
	popw	%bx
	ret

snd_fade:
	pushw	%ax
	cmpb	$0, %al
	jne	.Lspd_ok
	movb	$1, %al
.Lspd_ok:
	movb	%al, fade_speed
	movb	%dl, fade_max
	movb	$0, fade_timer
	movb	$0, fade_att
	movb	$1, fade_mode
	popw	%ax
	ret

update_fade:
	pushw	%ax
	pushw	%bx
	pushw	%dx
	cmpb	$1, fade_mode
	jne	.Lfade_ret

	incb	fade_timer
	movb	fade_speed, %al
	cmpb	%al, fade_timer
	jb	.Lfade_ret

	movb	$0, fade_timer
	movb	fade_max, %al
	cmpb	%al, fade_att
	jb	.Lfade_step

	movb	$2, fade_mode
	xorw	%bx, %bx
.Lfade_stop_ch_loop:
	movb	$0, ch_active(%bx)
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lfade_stop_ch_loop
	callw	hw_mute_all
	jmp	.Lfade_ret

.Lfade_step:
	incb	fade_att
	callw	apply_all_vols

.Lfade_ret:
	popw	%dx
	popw	%bx
	popw	%ax
	ret

decode_channel:
	pushw	%ax
	pushw	%cx
	pushw	%dx
	pushw	%si
	pushw	%di

	movw	%bx, %di
	shlw	$1, %di
	movw	ch_ptr(%di), %si

.Ldecode_loop:
	lodsb

	cmpb	$NOTE_MAX, %al
	ja	.Lcheck_notel

	movw	%bx, %di
	shlw	$1, %di
	movw	%si, ch_ptr(%di)
	callw	hw_set_note
	callw	hw_key_on
	movb	ch_len(%bx), %al
	cmpb	$0, %al
	je	.Lset_wait_zero
	decb	%al
.Lset_wait_zero:
	movb	%al, ch_wait(%bx)
	jmp	.Ldecode_done

.Lcheck_notel:
	cmpb	$NOTEL_MAX, %al
	ja	.Lcheck_cmd

	subb	$NOTEL_MIN, %al
	movb	(%si), %dl
	incw	%si
	movw	%bx, %di
	shlw	$1, %di
	movw	%si, ch_ptr(%di)
	callw	hw_set_note
	callw	hw_key_on
	cmpb	$0, %dl
	je	.Lset_wait_notel_zero
	decb	%dl
.Lset_wait_notel_zero:
	movb	%dl, ch_wait(%bx)
	jmp	.Ldecode_done

.Lcheck_cmd:
	cmpb	$COM_REST, %al
	je	.Lcmd_rest
	cmpb	$COM_KEYOFF, %al
	je	.Lcmd_keyoff
	cmpb	$COM_DRUM, %al
	je	.Lcmd_skip1
	cmpb	$COM_LEN, %al
	je	.Lcmd_len
	cmpb	$COM_INST, %al
	je	.Lcmd_inst
	cmpb	$COM_VOL, %al
	je	.Lcmd_vol
	cmpb	$COM_PITCH, %al
	je	.Lcmd_skip1
	cmpb	$COM_FADE, %al
	je	.Lcmd_fade
	cmpb	$COM_RAW, %al
	je	.Lcmd_raw
	cmpb	$COM_JUMP, %al
	je	.Lcmd_jump
	cmpb	$COM_END, %al
	je	.Lcmd_end
	jmp	.Ldecode_loop

.Lcmd_rest:
	movb	(%si), %dl
	incw	%si
	movw	%bx, %di
	shlw	$1, %di
	movw	%si, ch_ptr(%di)
	callw	hw_key_off
	cmpb	$0, %dl
	je	.Lset_wait_rest_zero
	decb	%dl
.Lset_wait_rest_zero:
	movb	%dl, ch_wait(%bx)
	jmp	.Ldecode_done

.Lcmd_keyoff:
	callw	hw_key_off
	jmp	.Ldecode_loop

.Lcmd_skip1:
	incw	%si
	jmp	.Ldecode_loop

.Lcmd_len:
	lodsb
	movb	%al, ch_len(%bx)
	jmp	.Ldecode_loop

.Lcmd_inst:
	lodsb
	movb	%al, ch_inst(%bx)
	callw	hw_set_inst
	jmp	.Ldecode_loop

.Lcmd_vol:
	lodsb
	movb	%al, ch_vol(%bx)
	callw	apply_vol_ch
	jmp	.Ldecode_loop

.Lcmd_fade:
	lodsb
	movb	(%si), %dl
	incw	%si
	callw	snd_fade
	jmp	.Ldecode_loop

.Lcmd_raw:
	pushw	%dx
	lodsb			/* AL = target (0: FM bank 0, 1: FM bank 1) */
	movb	(%si), %dl	/* DL = reg */
	movb	1(%si), %dh	/* DH = data */
	addw	$2, %si

	cmpb	$0, %al
	je	.Lraw_fm0
	cmpb	$1, %al
	je	.Lraw_fm1

	popw	%dx
	jmp	.Ldecode_loop

.Lraw_fm0:
	movb	%dl, %ah
	movb	%dh, %dl
	xorb	%al, %al
	callw	set_fm
	popw	%dx
	jmp	.Ldecode_loop

.Lraw_fm1:
	movb	%dl, %ah
	movb	%dh, %dl
	movb	$1, %al
	callw	set_fm
	popw	%dx
	jmp	.Ldecode_loop

.Lcmd_jump:
	lodsw
	callw	resolve_addr
	movw	%ax, %si
	jmp	.Ldecode_loop

.Lcmd_end:
	decw	%si
	movw	%bx, %di
	shlw	$1, %di
	movw	%si, ch_ptr(%di)
	movb	$0, ch_active(%bx)
	callw	hw_key_off

.Ldecode_done:
	popw	%di
	popw	%si
	popw	%dx
	popw	%cx
	popw	%ax
	ret

snd_update:
	pushw	%bx
	cmpb	$1, fade_mode
	jne	.Lupd_ch_start
	callw	update_fade

.Lupd_ch_start:
	xorw	%bx, %bx
.Lupd_ch_loop:
	cmpb	$0, ch_active(%bx)
	je	.Lupd_next_ch

	cmpb	$0, ch_wait(%bx)
	je	.Lupd_decode
	decb	ch_wait(%bx)
	jmp	.Lupd_next_ch

.Lupd_decode:
	callw	decode_channel

.Lupd_next_ch:
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lupd_ch_loop

	popw	%bx
	ret
