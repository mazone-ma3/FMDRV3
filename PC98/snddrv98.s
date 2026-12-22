	.arch i8086
	.code16
	.text

	.equ	VRAM_TEXT_SEG,  0xA000
	.equ	VRAM_ATTR_SEG,  0xA200
	.equ	ATTR_NORMAL,    0xE1
	.equ	DBG_START_ROW,  2
	.equ	DBG_START_COL,  2
	.equ	DBG_LINE_COLS,  32

	.global	dbg_draw_channels

/* ------------------------------------------------------------------
 * 1セル描画: AL = ANK文字コード, DI = VRAMバイトオフセット (row*160 + col*2)
 * 破壊レジスタなし（AX, BX, DX, ES を退避・復元）
 * ------------------------------------------------------------------ */
dbg_put_cell:
	pushw	%ax
	pushw	%bx
	pushw	%dx
	pushw	%es

	movw	$VRAM_TEXT_SEG, %dx
	movw	%dx, %es
	xorb	%ah, %ah
	movw	%ax, %es:(%di)

	movw	$VRAM_ATTR_SEG, %dx
	movw	%dx, %es
	movb	$ATTR_NORMAL, %es:1(%di)

	popw	%es
	popw	%dx
	popw	%bx
	popw	%ax
	ret

/* 16進1桁出力: AL 下位4ビット -> ASCII, DI を 2 進める */
dbg_put_hex4:
	pushw	%ax
	andb	$0x0F, %al
	cmpb	$10, %al
	jb	.Lhex4_digit
	addb	$('A' - 10), %al
	jmp	.Lhex4_out
.Lhex4_digit:
	addb	$'0', %al
.Lhex4_out:
	callw	dbg_put_cell
	addw	$2, %di
	popw	%ax
	ret

/* 16進2桁出力: AL -> 2文字, DI を 4 進める */
/* 16進2桁出力: AL -> 2文字, DI を 4 進める */
dbg_put_hex8:
	pushw	%ax
	pushw	%cx
	pushw	%ax
	shrb	$1, %al
	shrb	$1, %al
	shrb	$1, %al
	shrb	$1, %al
	callw	dbg_put_hex4
	popw	%ax
	callw	dbg_put_hex4
	popw	%cx
	popw	%ax
	ret

/* 16進4桁出力: AX -> 4文字, DI を 8 進める */
dbg_put_hex16:
	pushw	%ax
	pushw	%ax
	movb	%ah, %al
	callw	dbg_put_hex8
	popw	%ax
	callw	dbg_put_hex8
	popw	%ax
	ret

/* 空白出力: AL = ' ', DI を 2 進める */
dbg_put_sp:
	pushw	%ax
	movb	$' ', %al
	callw	dbg_put_cell
	addw	$2, %di
	popw	%ax
	ret

/* ------------------------------------------------------------------
 * 全9チャンネル（0..8）を重複しない専用行へ描画
 * 破壊レジスタなし
 * ------------------------------------------------------------------ */
dbg_draw_channels:
	pushw	%ax
	pushw	%bx
	pushw	%cx
	pushw	%dx
	pushw	%si
	pushw	%di

	xorw	%bx, %bx		/* BX = ch (0..8) */

.Ldbg_ch_loop:
	/* 行先頭オフセット計算: ((DBG_START_ROW + ch) * 80 + DBG_START_COL) * 2 */
	movw	%bx, %ax
	addw	$DBG_START_ROW, %ax
	movw	$160, %dx
	mulw	%dx			/* AX = row * 160 */
	addw	$(DBG_START_COL * 2), %ax
	movw	%ax, %di		/* DI = このチャンネルの開始VRAMオフセット */

	/* まず行の固定幅分を空白でクリア（桁ズレ・残像防止） */
	movw	$DBG_LINE_COLS, %cx
	pushw	%di
.Ldbg_clr_loop:
	callw	dbg_put_sp
	loopw	.Ldbg_clr_loop
	popw	%di

	/* "C" + ch(0..8) + ":" */
	movb	$'C', %al
	callw	dbg_put_cell
	addw	$2, %di

	movw	%bx, %ax
	addb	$'0', %al
	callw	dbg_put_cell
	addw	$2, %di

	movb	$':', %al
	callw	dbg_put_cell
	addw	$2, %di
	callw	dbg_put_sp

	/* A=<ch_active> */
	movb	$'A', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	$'=', %al
	callw	dbg_put_cell
	addw	$2, %di

	movw	%bx, %si
	movb	ch_active(%si), %al
	andb	$0x01, %al
	addb	$'0', %al
	callw	dbg_put_cell
	addw	$2, %di
	callw	dbg_put_sp

	/* W=<ch_wait> */
	movb	$'W', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	$'=', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	ch_wait(%si), %al
	callw	dbg_put_hex8
	callw	dbg_put_sp

	/* I=<ch_inst> */
	movb	$'I', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	$'=', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	ch_inst(%si), %al
	callw	dbg_put_hex8
	callw	dbg_put_sp

	/* V=<ch_vol> */
	movb	$'V', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	$'=', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	ch_vol(%si), %al
	callw	dbg_put_hex8
	callw	dbg_put_sp

	/* P=<ch_ptr> */
	movb	$'P', %al
	callw	dbg_put_cell
	addw	$2, %di
	movb	$'=', %al
	callw	dbg_put_cell
	addw	$2, %di
	movw	%bx, %si
	shlw	$1, %si
	movw	ch_ptr(%si), %ax
	callw	dbg_put_hex16

	incw	%bx
	cmpw	$9, %bx
	jb	.Ldbg_ch_loop

	popw	%di
	popw	%si
	popw	%dx
	popw	%cx
	popw	%bx
	popw	%ax
	ret


/* PC-9801 テキストVRAM (0xA000:0000) 左上に '*' を1文字表示
 * 破壊レジスタなし（AX, BX, DX, ES を退避・復元） */
.macro PUT_STAR_UL
	pushw	%ax
	pushw	%bx
	pushw	%dx
	pushw	%es

	pushw	%ax

	movw	$0xA000, %ax
	movw	%ax, %es
	xorw	%bx, %bx            /* BX = 0x0000 (画面左上) */

	popw	%ax

//	movw	$0x002A, %ax        /* AL = 0x2A ('*'), AH = 0x00 */

	movb	$0x30,%bl
	addb	%bl,%al
	movb	$0x00,%ah
	movw	%ax, %es:0x0000(%bx)

	/* アトリビュートVRAM (0xA200:0000) にも属性を書く場合（白・表示有効） */
	movw	$0xA200, %ax
	movw	%ax, %es
	movb	$0xE1, %es:0x0000(%bx)

	popw	%es
	popw	%dx
	popw	%bx
	popw	%ax
.endm

	.equ FM_CH_COUNT, 6
	.equ SSG_CH_COUNT, 3
	.equ MAX_CH, 9

	.equ NOTE_MIN, 0x00
	.equ NOTE_MAX, 0x5F
	.equ NOTEL_MIN, 0x60
	.equ NOTEL_MAX, 0xBF

	.equ COM_REST,   0xC0
	.equ COM_KEYOFF, 0xC1
	.equ COM_DRUM,   0xC2
	.equ COM_LEN,    0xC3
	.equ COM_INST,   0xC4
	.equ COM_VOL,    0xC5
	.equ COM_PITCH,  0xC6
	.equ COM_FADE,   0xC7
	.equ COM_RAW,    0xC8
	.equ COM_JUMP,   0xFE
	.equ COM_END,    0xFF

	.equ PORT_FM0_ADDR, 0x0188
	.equ PORT_FM1_ADDR, 0x018C
	.equ PORT_WAIT_05F, 0x005F
	.equ FM_WAIT_COUNT, 20

	.equ SSG_PORT_ADDR, 0x0188
	.equ SSG_PORT_DATA, 0x018A
	.equ SSG_WAIT_COUNT, 8

	.equ SSG_REG_MIXER, 0x07
	.equ SSG_REG_VOL_A, 0x08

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

	.include "PSGTONE.INC"
	.include "KEY98.INC"

/* ------------------------------------------------------------------
 * ワークエリア・テーブル（.section .data）
 * ------------------------------------------------------------------ */
	.section .data
fm_ext_enabled:
	.byte	0
fm_cur_bank:
	.byte	0

ch_ptr:
	.word	0, 0, 0, 0, 0, 0, 0, 0, 0
ch_active:
	.byte	0, 0, 0, 0, 0, 0, 0, 0, 0
ch_wait:
	.byte	0, 0, 0, 0, 0, 0, 0, 0, 0
ch_len:
	.byte	6, 6, 6, 6, 6, 6, 6, 6, 6
ch_inst:
	.byte	0, 0, 0, 0, 0, 0, 0, 0, 0
ch_vol:
	.byte	14, 14, 14, 14, 14, 14, 14, 14, 14
ch_tone_on:
	.byte	0, 0, 0, 0, 0, 0, 0, 0, 0

ssg_mixer:
	.byte	0x3F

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

/* FM ch 0..5 の属性テーブル */
fm_ch_bank:
	.byte	0, 0, 0, 1, 1, 1
fm_ch_slot:
	.byte	0, 1, 2, 0, 1, 2
fm_ch_key_code:
	.byte	0, 1, 2, 4, 5, 6

/* slot (0..2) ごとのオペレータオフセット 4要素 */
opn_slot_op_ofs:
	.byte	0x00, 0x08, 0x04, 0x0C
	.byte	0x01, 0x09, 0x05, 0x0D
	.byte	0x02, 0x0A, 0x06, 0x0E

/*
 * 1音色 = 25バイト構成（hw_set_inst の参照オフセットに合わせる）:
 *   +0       : alg_fb       ((FB << 3) | ALG)
 *   +1..+4   : mul_dt[0..3] ((DT << 4) | MUL)   ※ OP1, OP2, OP3, OP4 の順
 *   +5..+8   : tl[0..3]     (0..127, 小さいほど大きい)
 *   +9..+12  : ks_ar[0..3]  ((KS << 6) | AR)
 *   +13..+16 : dr[0..3]     (DR, 0..31)
 *   +17..+20 : sr[0..3]     (SR, 0..15)
 *   +21..+24 : sl_rr[0..3]  ((SL << 4) | RR)
 */
.equ FM_INST_BYTES, 25

/*
 * PSG（矩形波）寄せ・フルート感控えめ (@0):
 * - ALG=4, FB=2 -> (2 << 3) | 4 = 0x14 (OP1->OP2 のみ使用、OP3/OP4 はミュート)
 * - OP1: MUL=1, TL=34 (浅い変調で角を少し足す)
 * - OP2: MUL=1, TL=16 (主音・基音)
 * - AR=31 (即立ち上がり), DR=0, SR=0, SL=0, RR=14 (切れ味重視)
 */
fm_inst_table:
    /* @0 : PSG寄せ (ALG=4, FB=2 -> 0x14) */
    .byte 0x14                       /* +0 : alg_fb */

    /* +1..+4 : mul_dt (DT=0; MUL = 1, 1, 1, 1) */
    .byte 0x01, 0x01, 0x01, 0x01

    /* +5..+8 : tl (OP1=34, OP2=16, OP3=127, OP4=127) */
    .byte 34, 16, 127, 127

    /* +9..+12 : ks_ar (AR=31 で即立ち上がり) */
    .byte 0x1F, 0x1F, 0x1F, 0x1F

    /* +13..+16 : dr (0 で減衰なし) */
    .byte 0, 0, 0, 0

    /* +17..+20 : sr (0 でサステイン減衰なし) */
    .byte 0, 0, 0, 0

    /* +21..+24 : sl_rr (SL=0, RR=14 でパキッと切る) */
    .byte 0x0E, 0x0E, 0x0E, 0x0E

/* FM 音色テーブル（1音色 25バイト: alg_fb(1) + mul_dt(4) + tl(4) + ks_ar(4) + dr(4) + sr(4) + sl_rr(4)） */
//fm_inst_table:
	/* 1: 基準音色 */
	.byte	0x04
	.byte	0x01, 0x01, 0x01, 0x01
	.byte	0x20, 0x18, 0x20, 0x00
	.byte	0x1F, 0x1F, 0x1F, 0x1F
	.byte	0x05, 0x05, 0x05, 0x05
	.byte	0x00, 0x00, 0x00, 0x00
	.byte	0x17, 0x17, 0x17, 0x17

	/* 2: ベース寄りテスト用 */
	.byte	0x00
	.byte	0x01, 0x01, 0x01, 0x01
	.byte	0x28, 0x20, 0x20, 0x02
	.byte	0x1F, 0x1F, 0x1F, 0x1F
	.byte	0x08, 0x06, 0x06, 0x04
	.byte	0x02, 0x02, 0x02, 0x02
	.byte	0x26, 0x26, 0x26, 0x16

	.text

/* ------------------------------------------------------------------
 * チャンネル有効判定: BX = ch (0..8)
 * 戻り値: CF=1 なら利用可, CF=0 なら利用不可（全レジスタ保持）
 * ------------------------------------------------------------------ */
ch_is_available:
	cmpw	$FM_CH_COUNT, %bx
	jae	.Lch_avail_ssg

	cmpb	$1, fm_ch_bank(%bx)
	jne	.Lch_avail_yes
	cmpb	$0, fm_ext_enabled
	je	.Lch_avail_no

.Lch_avail_yes:
	stc
	ret

.Lch_avail_ssg:
	cmpw	$MAX_CH, %bx
	jb	.Lch_avail_yes

.Lch_avail_no:
	clc
	ret

/* ------------------------------------------------------------------
 * set_fm:
 *   入力: AL = bank (0 or 1), AH = reg, DL = data
 *   破壊: AX, DX（BX, CX, SI, DI は保持）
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

	movb	%dl, %bh        /* BH = 出力データ（data） */

	movw	%si, %dx
.Lfm_busy1_loop:
	in	%dx, %al
	testb	$0x80, %al
	jnz	.Lfm_busy1_loop

	movb	%ah, %al        /* AL = reg */
	out	%al, %dx

.Lfm_busy2_loop:
	in	%dx, %al
	testb	$0x80, %al
	jnz	.Lfm_busy2_loop

	movw	$PORT_WAIT_05F, %dx
	movw	$FM_WAIT_COUNT, %cx
	xorb	%al, %al
.Lfm_wait_loop:
	out	%al, %dx
	loop	.Lfm_wait_loop

	leaw	2(%si), %dx     /* DX = データポート（0x18A / 0x18E） */
	movb	%bh, %al        /* AL = data */
	out	%al, %dx

.Lfm_exit:
	popw	%di
	popw	%ax
	popw	%dx
	popw	%si
	popw	%cx
	popw	%bx
	ret

/* ------------------------------------------------------------------
 * SSG 内部ヘルパ: AL = レジスタ番号, AH = データ値
 * AX, DX を破壊（BX, CX, SI, DI は保持）
 * ------------------------------------------------------------------ */
ssg_write_reg:
	pushw	%dx
	pushw	%cx
	pushw	%ax

	movw	$SSG_PORT_ADDR, %dx
	out	%al, %dx

	movw	$PORT_WAIT_05F, %dx
	movw	$SSG_WAIT_COUNT, %cx
	xorb	%al, %al
.Lssg_wait_addr:
	out	%al, %dx
	loop	.Lssg_wait_addr

	popw	%ax
	movb	%ah, %al
	movw	$SSG_PORT_DATA, %dx
	out	%al, %dx

	movw	$PORT_WAIT_05F, %dx
	movw	$SSG_WAIT_COUNT, %cx
	xorb	%al, %al
.Lssg_wait_data:
	out	%al, %dx
	loop	.Lssg_wait_data

	popw	%cx
	popw	%dx
	ret

/* AL = 次のミキサー値（AX, DX 破壊） */
ssg_write_mixer:
	cmpb	ssg_mixer, %al
	je	.Lmix_done
	movb	%al, ssg_mixer
	movb	%al, %ah
	movb	$SSG_REG_MIXER, %al
	callw	ssg_write_reg
.Lmix_done:
	ret

/* BX = ch (6..8) に対して音量を計算し AL に返す（他レジスタ保持） */
calc_ch_vol:
	pushw	%cx
	movb	ch_vol(%bx), %al
	andb	$0x0F, %al
	xorb	%ah, %ah
	movb	fade_att, %cl
	xorb	%ch, %ch
	subw	%cx, %ax
	jns	.Lvol_nonneg
	xorw	%ax, %ax
.Lvol_nonneg:
	cmpw	$15, %ax
	jbe	.Lvol_ok
	movw	$15, %ax
.Lvol_ok:
	popw	%cx
	ret

/* BX = ch 0..8 の音量を反映（AX, DX 保持） */
apply_vol_ch:
	cmpw	$FM_CH_COUNT, %bx
	jb	.Lvol_fm_noop

	pushw	%ax
	pushw	%dx
	movw	%bx, %dx
	subw	$FM_CH_COUNT, %dx      /* DX = ssg_ch (0..2) */

	cmpb	$2, fade_mode
	je	.Lvol_muted
	cmpb	$0, ch_tone_on(%bx)
	jne	.Lvol_tone_active
.Lvol_muted:
	xorb	%ah, %ah
	jmp	.Lvol_write
.Lvol_tone_active:
	callw	calc_ch_vol
	movb	%al, %ah
.Lvol_write:
	movb	$SSG_REG_VOL_A, %al
	addb	%dl, %al
	callw	ssg_write_reg
	popw	%dx
	popw	%ax
.Lvol_fm_noop:
	ret

apply_all_vols:
	pushw	%bx
	movw	$FM_CH_COUNT, %bx
.Lall_vols_loop:
	callw	apply_vol_ch
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lall_vols_loop
	popw	%bx
	ret

/* ------------------------------------------------------------------
 * FM 音色適用: BX = fm_ch (0..5)
 * ------------------------------------------------------------------ */
hw_set_inst:
	cmpw	$FM_CH_COUNT, %bx
	jae	.Linst_done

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
	addw	%ax, %si                /* SI = &fm_inst_table[inst_id] */

	movb	fm_ch_bank(%bx), %al

	cmpb	$1,%al
	je	test

test:
	movb	%al, fm_cur_bank

	movb	%bl,%al
	movb	fm_ch_slot(%bx), %al

	xorb	%ah, %ah
	pushw	%ax                     /* slot (0..2) を一時退避 */

	/* 0xB0 + slot : alg_fb */
	movb	(%si), %dl
	movb	%al, %ah
	addb	$0xB0, %ah
	movb	fm_cur_bank, %al

	callw	set_fm

	/* slot ごとの opn_slot_op_ofs 先頭インデックスを BX に作る (slot * 4) */
	popw	%ax                     /* BX = slot (0..2) */
	movw	%ax,%bx

	shlw	$1, %bx
	shlw	$1, %bx

	xorw	%cx, %cx                /* CX = op index (0..3) */
.Lop_loop:
	pushw	%cx                     /* ループカウンタ CX を退避 */

	pushw	%bx
	addw	%cx, %bx
	movb	opn_slot_op_ofs(%bx), %dh /* DH = ofs */
	popw	%bx

	pushw	%si
	addw	%cx, %si

	/* 0x30 + ofs : mul_dt */
	movb	1(%si), %dl
	movb	%dh, %ah
	addb	$0x30, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	/* 0x40 + ofs : tl */
	movb	5(%si), %dl
	movb	%dh, %ah
	addb	$0x40, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	/* 0x50 + ofs : ks_ar */
	movb	9(%si), %dl
	movb	%dh, %ah
	addb	$0x50, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	/* 0x60 + ofs : dr */
	movb	13(%si), %dl
	movb	%dh, %ah
	addb	$0x60, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	/* 0x70 + ofs : sr */
	movb	17(%si), %dl
	movb	%dh, %ah
	addb	$0x70, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	/* 0x80 + ofs : sl_rr */
	movb	21(%si), %dl
	movb	%dh, %ah
	addb	$0x80, %ah
	movb	fm_cur_bank, %al
	callw	set_fm

	popw	%si
	popw	%cx                     /* ループカウンタ CX を復元 */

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
 * キーオン / キーオフ / 音程設定: BX = ch (0..8)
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

	cmpw	$FM_CH_COUNT, %bx
	jae	.Lkon_ssg

	callw	fm_key_off_raw
	callw	fm_key_on_raw
	ret

.Lkon_ssg:
	pushw	%ax
	pushw	%cx
	pushw	%dx
	movw	%bx, %dx
	subw	$FM_CH_COUNT, %dx      /* DX = ssg_ch (0..2) */
	movb	$1, ch_tone_on(%bx)
	movb	$1, %al
	movb	%dl, %cl
	shlb	%cl, %al
	notb	%al
	andb	ssg_mixer, %al
	callw	ssg_write_mixer
	callw	apply_vol_ch
	popw	%dx
	popw	%cx
	popw	%ax
.Lkon_done:
	ret

hw_key_off:
	callw	ch_is_available
	jnc	.Lkoff_done

	cmpw	$FM_CH_COUNT, %bx
	jae	.Lkoff_ssg

	callw	fm_key_off_raw
	ret

.Lkoff_ssg:
	pushw	%ax
	pushw	%cx
	pushw	%dx
	movw	%bx, %dx
	subw	$FM_CH_COUNT, %dx      /* DX = ssg_ch (0..2) */
	movb	$0, ch_tone_on(%bx)
	movb	$1, %al
	movb	%dl, %cl
	shlb	%cl, %al
	orb	ssg_mixer, %al
	callw	ssg_write_mixer
	movb	$SSG_REG_VOL_A, %al
	addb	%dl, %al
	xorb	%ah, %ah
	callw	ssg_write_reg
	popw	%dx
	popw	%cx
	popw	%ax
.Lkoff_done:
	ret

/* AL = note_id, BX = ch (0..8) */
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
	shlw	$1, %ax                /* AX = idx * 2 */

	cmpw	$FM_CH_COUNT, %bx
	jae	.Lnote_ssg

	/* FM 音程設定: key_table[idx][0] -> 0xA4+slot, key_table[idx][1] -> 0xA0+slot */
	movb	fm_ch_slot(%bx), %cl

	movw	$key_table, %si
	addw	%ax, %si                /* SI = &key_table[idx][0] */
	movb	(%si), %dl
	movb	$0xA4, %ah
	addb	%cl, %ah
	movb	fm_ch_bank(%bx), %al
	callw	set_fm

	movb	1(%si), %dl             /* SI は set_fm で保持されるのでそのまま次バイトを読める */
	movb	$0xA0, %ah
	addb	%cl, %ah
	movb	fm_ch_bank(%bx), %al
	callw	set_fm
	jmp	.Lnote_exit

.Lnote_ssg:
	movw	%bx, %dx
	subw	$FM_CH_COUNT, %dx      /* DX = ssg_ch (0..2) */
	movw	$ssg_period_lut, %si
	addw	%ax, %si

	movb	(%si), %ah
	movb	%dl, %al
	shlb	$1, %al
	callw	ssg_write_reg

	movb	1(%si), %ah
	andb	$0x0F, %ah
	movb	%dl, %al
	shlb	$1, %al
	incb	%al
	callw	ssg_write_reg

.Lnote_exit:
	popw	%si
	popw	%dx
	popw	%cx
	popw	%ax
.Lnote_done:
	ret

/* 全消音（外部からも呼べる） */
hw_mute_all:
	pushw	%ax
	pushw	%bx
	pushw	%dx

	xorw	%bx, %bx
.Lmute_fm_loop:
	callw	fm_key_off_raw
	incw	%bx
	cmpw	$FM_CH_COUNT, %bx
	jb	.Lmute_fm_loop

	movw	$FM_CH_COUNT, %bx
.Lmute_ssg_loop:
	movb	$0, ch_tone_on(%bx)
	movw	%bx, %dx
	subw	$FM_CH_COUNT, %dx
	movb	$SSG_REG_VOL_A, %al
	addb	%dl, %al
	xorb	%ah, %ah
	callw	ssg_write_reg
	incw	%bx
	cmpw	$MAX_CH, %bx
	jb	.Lmute_ssg_loop

	movb	$0x3F, %al
	callw	ssg_write_mixer

	popw	%dx
	popw	%bx
	popw	%ax
	ret

/* AX = raw_addr -> AX = 解決後アドレス */
resolve_addr:
	cmpb	$0, song_rel
	je	.Lres_done
	addw	song_base, %ax
.Lres_done:
	ret

/* ------------------------------------------------------------------
 * 公開 API: snd_init(song_data), snd_init_rel(song_data) [Cスタック引数]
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
	movb	$0, ch_tone_on(%bx)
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

/* ------------------------------------------------------------------
 * 公開 API: snd_stop()
 * ------------------------------------------------------------------ */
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

/* ------------------------------------------------------------------
 * 公開 API: snd_fade(AL = speed, DL = max_att)
 * ------------------------------------------------------------------ */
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

/* ------------------------------------------------------------------
 * フェード更新
 * ------------------------------------------------------------------ */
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

/* ------------------------------------------------------------------
 * チャンネルデコード: BX = ch (0..8)
 * ------------------------------------------------------------------ */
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
	lodsb                   /* AL = target (0: SSG, 1: FM bank 0, 2: FM bank 1) */
	movb	(%si), %dl       /* DL = reg */
	movb	1(%si), %dh      /* DH = data */
	addw	$2, %si

	cmpb	$0, %al
	je	.Lraw_ssg

	cmpb	$1, %al
	je	.Lraw_fm0

	cmpb	$2, %al
	je	.Lraw_fm1

	popw	%dx
	jmp	.Ldecode_loop

.Lraw_ssg:
	movb	%dh, %ah        /* AH = data */
	movb	%dl, %al        /* AL = reg */
	cmpb	$SSG_REG_MIXER, %al
	jne	.Lraw_ssg_write
	movb	%ah, %al
	callw	ssg_write_mixer
	jmp	.Ldecode_loop
.Lraw_ssg_write:
	callw	ssg_write_reg
	jmp	.Ldecode_loop

.Lraw_fm0:
	movb	%dl, %ah        /* AH = reg */
	movb	%dh, %dl        /* DL = data */
	xorb	%al, %al        /* AL = bank 0 */
	callw	set_fm
	jmp	.Ldecode_loop

.Lraw_fm1:
	movb	%dl, %ah        /* AH = reg */
	movb	%dh, %dl        /* DL = data */
	movb	$1, %al         /* AL = bank 1 */
	callw	set_fm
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

/* ------------------------------------------------------------------
 * 公開 API: snd_update()
 * ------------------------------------------------------------------ */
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
