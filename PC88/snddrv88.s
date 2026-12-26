        .equ    MAX_CH,         9
        .equ    FM_CH_COUNT,    6
        .equ    INST_COUNT,     3
        .equ    FM_INST_SIZE,   25

        .include "com.inc"
        .include "key88.inc"
        .include "SSGTONE.INC"

; =====================================================================
; SoA ワークエリア（ch.0..5 = FM bank0/1 / ch.6..8 = SSG）
; =====================================================================
        .section .data
        .globl  _fm_io_base
        .globl  _fm_ext_enabled

CH_PTR:         .short  0, 0, 0, 0, 0, 0, 0, 0, 0
CH_ACTIVE:      .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
CH_WAIT:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
CH_LEN:         .byte   6, 6, 6, 6, 6, 6, 6, 6, 6
CH_INST:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
CH_VOL:         .byte   14, 14, 14, 14, 14, 14, 14, 14, 14

SSG_MIXER:      .byte   0x3F
FADE_MODE:      .byte   0               ; 0=なし, 1=フェード中, 2=完了
FADE_SPEED:     .byte   1
FADE_TIMER:     .byte   0
FADE_ATT:       .byte   0
FADE_MAX:       .byte   15

SONG_BASE:      .short  0
SONG_REL:       .byte   0

_fm_io_base:    .byte   0x44            ; 0x44 (内蔵) または 0xA8 (外付け23音源)
_fm_ext_enabled: .byte  1               ; 1 = 拡張(bank 1)有効

; 音色/音量適用用ワーク
INST_BANK:      .byte   0
INST_SLOT:      .byte   0
INST_OP_IDX:    .byte   0
INST_OP_OFS:    .byte   0
VOL_BANK:       .byte   0
VOL_SLOT:       .byte   0
VOL_ATT:        .byte   0

; =====================================================================
; コードセクション
; =====================================================================
        .section .text

        .globl  _snd_init
        .globl  _snd_init_rel
        .globl  _snd_update
        .globl  _snd_fade
        .globl  _snd_stop
        .globl  _hw_mute_all
        .globl  set_fm
        .globl  set_fm2
        .globl  WRTSSG

; =====================================================================
; 初期化・停止・フェード
; =====================================================================
_snd_init:
        push    af
        xor     a
        ld      (SONG_REL), a
        pop     af
        jr      snd_init_common

_snd_init_rel:
        push    af
        ld      (SONG_BASE), hl
        ld      a, 1
        ld      (SONG_REL), a
        pop     af

snd_init_common:
        push    hl
        push    de
        push    bc

        push    hl
        ld      hl, work_init_template
        ld      de, CH_PTR
        ld      bc, work_init_end - work_init_template
        ldir
        pop     hl

        ld      a, (hl)
        inc     hl
        or      a
        jr      z, .Linit_mute

        cp      MAX_CH + 1
        jr      c, .Lcount_ok
        ld      a, MAX_CH
.Lcount_ok:
        ld      b, a                    ; 残りトラック数
        ld      c, 0                    ; C = ch (0..MAX_CH-1)

.Linit_ch_loop:
        push    bc

        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        call    resolve_addr_de

        push    hl
        ld      b, 0
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        ld      (hl), e
        inc     hl
        ld      (hl), d

        ld      hl, CH_ACTIVE
        add     hl, bc
        ld      (hl), 1
        pop     hl

        pop     bc
        inc     c
        djnz    .Linit_ch_loop

.Linit_mute:
        call    _hw_mute_all

        ; 初期音色（CH_INST[c] = 0）を FM チャンネルへ反映
        ld      bc, 0x0000
.Linit_inst_loop:
        call    hw_set_inst
        inc     c
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Linit_inst_loop


        ld      a, (_fm_ext_enabled)
        or      a
        jr      z,.Linit_inst_skip

		LD		A,0x029
		LD		E,0x82
		CALL	WRTSSG	; OPNA拡張

.Linit_inst_skip:

        pop     bc
        pop     de
        pop     hl
        ret

_snd_stop:
        push    hl
        push    bc
        push    af

        xor     a
        ld      (FADE_MODE), a
        ld      (FADE_TIMER), a
        ld      (FADE_ATT), a

        ld      hl, CH_ACTIVE
        ld      b, MAX_CH
.Lstop_loop:
        ld      (hl), 0
        inc     hl
        djnz    .Lstop_loop

        call    _hw_mute_all

        pop     af
        pop     bc
        pop     hl
        ret

resolve_addr_de:
        push    hl
        ld      a, (SONG_REL)
        or      a
        jr      z, .Lresolve_done

        push    bc
        ld      hl, (SONG_BASE)
        add     hl, de
        ex      de, hl
        pop     bc

.Lresolve_done:
        pop     hl
        ret

; =====================================================================
; 1/60s 更新（BC 保持）
; =====================================================================
_snd_update:
        push    hl
        push    de
        push    bc

        ld      a, (FADE_MODE)
        dec     a
        call    z, update_fade

        ld      bc, 0x0000

.Lupd_loop:
        ld      hl, CH_ACTIVE
        add     hl, bc
        ld      a, (hl)
        or      a
        jr      z, .Lnext

        ld      hl, CH_WAIT
        add     hl, bc
        ld      a, (hl)
        or      a
        jr      z, .Ldo_decode

        dec     (hl)
        jr      .Lnext

.Ldo_decode:
        call    decode_channel

.Lnext:
        inc     c
        ld      a, c
        cp      MAX_CH
        jr      c, .Lupd_loop

        pop     bc
        pop     de
        pop     hl
        ret

update_fade:
        ld      hl, FADE_TIMER
        inc     (hl)
        ld      a, (FADE_SPEED)
        cp      (hl)
        ret     nc

        ld      (hl), 0

        ld      a, (FADE_ATT)
        ld      hl, FADE_MAX
        cp      (hl)
        jr      nc, .Lfade_done

        inc     a
        ld      (FADE_ATT), a

        push    bc
        ld      bc, 0x0000
.Lfade_ch_loop:
        call    apply_vol_bc
        inc     c
        ld      a, c
        cp      MAX_CH
        jr      c, .Lfade_ch_loop
        pop     bc
        ret

.Lfade_done:
        ld      a, 2
        ld      (FADE_MODE), a
        jp      _hw_mute_all

; =====================================================================
; チャンネルデコード（入口/出口: BC 保持）
; =====================================================================
decode_channel:
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl

.Lnext_byte:
        ld      a, (hl)
        inc     hl

        cp      NOTE_MAX + 1
        jr      c, .Lnote

        cp      NOTEL_MAX + 1
        jr      c, .Lnotel

        cp      COM_REST
        jr      z, .Lrest
        cp      COM_KEYOFF
        jr      z, .Lkeyoff
        cp      COM_LEN
        jr      z, .Llen
        cp      COM_VOL
        jr      z, .Lvol
        cp      COM_INST
        jr      z, .Linst
        cp      COM_JUMP
        jr      z, .Ljump
        cp      COM_END
        jr      z, .Lend
        cp      COM_FADE
        jr      z, .Lfade
        cp      COM_RAW
        jr      z, .Lraw

        jr      .Lnext_byte

.Lnote:
        call    save_ptr
		push	af
        call    hw_key_off
		pop		af
        call    hw_set_note
        call    apply_vol_bc
        call    hw_key_on

        ld      hl, CH_LEN
        add     hl, bc
        ld      a, (hl)
        dec     a
        jr      .Lset_wait

.Lnotel:
        sub     NOTEL_MIN
        ld      e, a
        ld      a, (hl)
        dec     a
        inc     hl

        push    af
        ld      a, e
        call    save_ptr
		push	af
        call    hw_key_off
		pop		af
        call    hw_set_note
        call    apply_vol_bc
        call    hw_key_on
        pop     af
        jr      .Lset_wait

.Lrest:
        ld      a, (hl)
        dec     a
        inc     hl

        push    af
        call    save_ptr
        call    hw_key_off
        pop     af

.Lset_wait:
        ld      hl, CH_WAIT
        add     hl, bc
        ld      (hl), a
        ret

.Lkeyoff:
        call    hw_key_off
        jr      .Lnext_byte

.Llen:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      hl, CH_LEN
        add     hl, bc
        ld      (hl), a
        pop     hl
        jr      .Lnext_byte

.Lvol:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      hl, CH_VOL
        add     hl, bc
        ld      (hl), a
        call    apply_vol_bc
        pop     hl
        jr      .Lnext_byte

.Linst:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      hl, CH_INST
        add     hl, bc
        ld      (hl), a
        call    hw_set_inst
        call    apply_vol_bc
        pop     hl
        jr      .Lnext_byte

.Ljump:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        call    resolve_addr_de
        ex      de, hl
        jr      .Lnext_byte

.Lend:
        dec     hl
        call    save_ptr
        ld      hl, CH_ACTIVE
        add     hl, bc
        ld      (hl), 0
        jp      hw_key_off

.Lfade:
        ld      a, (hl)
        inc     hl
        ld      (FADE_SPEED), a
        ld      a, (hl)
        inc     hl
        ld      (FADE_MAX), a
        call    snd_fade2
        jr      .Lnext_byte

_snd_fade:
        ld      (FADE_SPEED), a
        ld      a, b
        ld      (FADE_MAX), a

snd_fade2:
        xor     a
        ld      (FADE_TIMER), a
        ld      (FADE_ATT), a
        inc     a
        ld      (FADE_MODE), a
        ret

.Lraw:
        push    bc
        ld      b, (hl)
        inc     hl
        ld      c, (hl)
        inc     hl
        ld      a, (hl)
        inc     hl
        call    hw_raw_write
        pop     bc
        jr      .Lnext_byte

save_ptr:
        ex      de, hl
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret

; =====================================================================
; チャンネル種別ヘルパ
; =====================================================================
to_ssg_ch_bc:
        push    af
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lfm_side
        sub     FM_CH_COUNT
        ld      c, a
        pop     af
        scf
        ret

.Lfm_side:
        pop     af
        or      a
        ret

fm_bank_slot_bc:
        push    af
        ld      a, c
        cp      3
        jr      c, .Lfm_b0
        sub     3
        ld      c, a
        ld      b, 1
        pop     af
        ret

.Lfm_b0:
        ld      b, 0
        pop     af
        ret

; =====================================================================
; 音程・音量・音色・キーオン/オフ（すべて BC 保持）
; =====================================================================
hw_set_note:
;		push	hl
        push    bc
        call    to_ssg_ch_bc
        jr      c, .Lssg_note
        call    fm_set_note_bc
        pop     bc
;		pop		hl
        ret

.Lssg_note:
        call    ssg_set_note_bc
        pop     bc
        ret

apply_vol_bc:
        push    bc
        call    to_ssg_ch_bc
        jr      c, .Lssg_vol
        call    fm_apply_vol_bc
        pop     bc
        ret

.Lssg_vol:
        push    de
        push    hl
        ld      hl, CH_VOL
        add     hl, bc
        ld      a, (hl)
        ld      hl, FADE_ATT
        sub     (hl)
        jr      nc, .Lssg_vol_ok
        xor     a
.Lssg_vol_ok:
        and     0x0F
        ld      e, a
        ld      a, c
        add     a, 8
        call    WRTSSG
        pop     hl
        pop     de
        pop     bc
        ret

hw_set_inst:
        push    bc
        call    to_ssg_ch_bc
        jr      c, .Lssg_inst_done
        call    fm_apply_inst_bc
.Lssg_inst_done:
        pop     bc
        ret

hw_key_on:
        push    bc
        call    to_ssg_ch_bc
        jr      c, .Lssg_on
        call    fm_key_on_bc
        pop     bc
        ret

.Lssg_on:
        call    ssg_key_on_bc
        pop     bc
        ret

hw_key_off:
        push    bc
        call    to_ssg_ch_bc
        jr      c, .Lssg_off
        call    fm_key_off_bc
        pop     bc
        ret

.Lssg_off:
        ld      a, c
        add     a, 8
        ld      e, 0
        call    WRTSSG
        pop     bc
        ret

hw_raw_write:
        push    bc
        push    de
        ld      e, a
        ld      a, b
        or      a
        jr      z, .Lraw_ssg
        dec     a
        jr      z, .Lraw_fm0
        dec     a
        jr      z, .Lraw_fm1
        jr      .Lraw_done

.Lraw_ssg:
        ld      a, c
        call    WRTSSG
        jr      .Lraw_done

.Lraw_fm0:
        ld      d, c
        ld      b, 0
        call    set_fm
        jr      .Lraw_done

.Lraw_fm1:
        ld      d, c
        ld      b, 1
        call    set_fm

.Lraw_done:
        pop     de
        pop     bc
        ret

; =====================================================================
; 音色参照ヘルパ（fm_inst_table + CH_INST * 25）
; =====================================================================
get_inst_ptr_bc:
        push    af
        push    bc
        push    de

        ld      hl, CH_INST
        ld      b, 0
        add     hl, bc
        ld      a, (hl)
        cp      INST_COUNT
        jr      c, .Linst_idx_ok
        ld      a, INST_COUNT - 1
.Linst_idx_ok:

        ld      hl, fm_inst_table
        ld      de, FM_INST_SIZE
        or      a
        jr      z, .Linst_ptr_done
        ld      b, a
.Linst_mul_loop:
        add     hl, de
        djnz    .Linst_mul_loop

.Linst_ptr_done:
        pop     de
        pop     bc
        pop     af
        ret

; =====================================================================
; FM 出力層（C = 0..5 / BC 保持）
; =====================================================================
; テーブル: slot (0..2) * 4 + op_idx (0..3 -> OP1, OP3, OP2, OP4) -> op_ofs
fm_slot_op_ofs_table:
        .byte   0x00, 0x08, 0x04, 0x0C
        .byte   0x01, 0x09, 0x05, 0x0D
        .byte   0x02, 0x0A, 0x06, 0x0E

;        .byte   0x00, 0x04,0x08,  0x0C
 ;       .byte   0x01, 0x05,0x09,  0x0D
  ;      .byte   0x02, 0x06,0x0A,  0x0E

calc_tl_att:
        add     a, e
        cp      0x80
        ret     c
        ld      a, 0x7F
        ret

fm_apply_inst_bc:
        push    af
        push    bc
        push    de
        push    hl

        call    get_inst_ptr_bc

        push    hl
        call    fm_bank_slot_bc
        ld      a, b
        ld      (INST_BANK), a
        ld      a, c
        ld      (INST_SLOT), a
        pop     hl

        ; 0xB0 + slot : alg_fb
        ld      a, (INST_SLOT)
        add     a, 0xB0
        ld      d, a
        ld      e, (hl)
        inc     hl
        push    hl
        ld      a, (INST_BANK)
        ld      b, a
        call    set_fm
        pop     hl

        xor     a
        ld      (INST_OP_IDX), a

.Linst_op_loop:
        push    hl
        ld      a, (INST_SLOT)
        add     a, a
        add     a, a
        ld      hl, INST_OP_IDX
        add     a, (hl)
        ld      e, a
        ld      d, 0
        ld      hl, fm_slot_op_ofs_table
        add     hl, de
        ld      a, (hl)
        ld      (INST_OP_OFS), a
        pop     hl

        ; +0: 0x30 + op_ofs (mul_dt)
        ld      a, (INST_OP_OFS)
        add     a, 0x30
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ; +1: 0x40 + op_ofs (tl)
        ld      a, (INST_OP_OFS)
        add     a, 0x40
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ; +2: 0x50 + op_ofs (ks_ar)
        ld      a, (INST_OP_OFS)
        add     a, 0x50
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ; +3: 0x60 + op_ofs (dr)
        ld      a, (INST_OP_OFS)
        add     a, 0x60
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ; +4: 0x70 + op_ofs (sr)
        ld      a, (INST_OP_OFS)
        add     a, 0x70
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ; +5: 0x80 + op_ofs (sl_rr)
        ld      a, (INST_OP_OFS)
        add     a, 0x80
        ld      d, a
        ld      e, (hl)
        inc     hl
        call    .Linst_write_reg

        ld      a, (INST_OP_IDX)
        inc     a
        ld      (INST_OP_IDX), a
        cp      4
        jr      c, .Linst_op_loop

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

.Linst_write_reg:
        push    hl
        ld      a, (INST_BANK)
        ld      b, a
        call    set_fm
        pop     hl
        ret

write_op_tl_from_inst:
        push    bc

        ld      b, d
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      a, (hl)

        ld      hl, VOL_ATT
        ld      e, (hl)

        call    calc_tl_att
        ld      e, a

        ld      hl, VOL_SLOT
        ld      a, 0x40
        add     a, b
        add     a, (hl)
        ld      d, a

        ld      hl, VOL_BANK
        ld      b, (hl)
        call    set_fm

        pop     bc
        ret

fm_apply_vol_bc:
        push    af
        push    bc
        push    de
        push    hl

        push    bc
        ld      hl, CH_VOL
        ld      b, 0
        add     hl, bc
        ld      a, (hl)
        and     0x0F
        ld      hl, FADE_ATT
        sub     (hl)
        jr      nc, .Lvol_pos
        xor     a
.Lvol_pos:
        cpl
        and     0x0F
        add     a, a
        ld      (VOL_ATT), a
        pop     bc

        push    bc
        call    fm_bank_slot_bc
        ld      a, b
        ld      (VOL_BANK), a
        ld      a, c
        ld      (VOL_SLOT), a
        pop     bc

        call    get_inst_ptr_bc
        ld      a, (hl)
        and     0x07

        push    af
        push    hl
        ld      a, 20
        ld      d, 0x0C
        call    write_op_tl_from_inst
        pop     hl
        pop     af

        cp      4
        jr      c, .Lvol_end

        ; 修正: 25バイト音色配列の OP2 TL は +14（元は OP3 TL オフセット 8 になっていた）
        push    af
        push    hl
        ld      a, 14
        ld      d, 0x08
        call    write_op_tl_from_inst
        pop     hl
        pop     af

        cp      5
        jr      z, .Lvol_do_op3
        cp      6
        jr      nz, .Lvol_check_alg7
.Lvol_do_op3:
        push    af
        push    hl
        ld      a, 8
        ld      d, 0x04
        call    write_op_tl_from_inst
        pop     hl
        pop     af

.Lvol_check_alg7:
        cp      7
        jr      nz, .Lvol_end

        push    af
        push    hl
        ld      a, 2
        ld      d, 0x00
        call    write_op_tl_from_inst
        pop     hl
        pop     af

.Lvol_end:
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

fm_set_note_bc:
        push    af
        push    bc
        push    de
        push    hl

        ; A = ノート番号 (0..95), C = チャンネル番号 (0..5)
        ld      hl, key_table
        add     a, a
        ld      e, a
        ld      d, 0
        add     hl, de

        ld      e, (hl)                 ; E = FNUM_LO (またはテーブル1バイト目)
        inc     hl
        ld      d, (hl)                 ; D = BLK/FNUM_HI (またはテーブル2バイト目)

        ; 元の C（ch番号）を壊さず bank / slot を取得
        push    de                      ; スタックに (D, E) を退避
;        push    bc                      ; スタックに元の BC を退避
        call    fm_bank_slot_bc         ; B = bank (0/1), C = slot (0..2)
        ld      a, c                    ; A = slot (0..2)
;        pop     bc                      ; 元の BC を復元（C = ch番号）
        pop     de                      ; D = 2バイト目, E = 1バイト目

        ; 0xA4 + slot へ出力
        push    af                      ; A = slot を退避
        push    de                      ; D, E を退避
        add     a, 0xA4                 ; A = 0xA4 + slot
;		ld	e,d
;        ld      l, d                    ; L = 出力データ
        ld      d, a                    ; D = レジスタ 0xA4 + slot
;        ld      e, l                    ; E = 出力データ
        call    set_fm                  ; B = bank, D = 0xA4+slot, E = data
        pop     de
        pop     af                      ; A = slot を復元

        ; 0xA0 + slot へ出力
        push    af
        push    de
        add     a, 0xA0                 ; A = 0xA0 + slot
		ld	e,d
        ld      d, a                    ; D = レジスタ 0xA0 + slot（E はそのまま）
        call    set_fm                  ; B = bank, D = 0xA0+slot, E = data
        pop     de
        pop     af

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

fm_key_on_bc:
        push    af
        push    bc
        push    de
        push    hl

        call    fm_bank_slot_bc
        ld      a, b
        or      a
        jr      z, .Lkon_b0

        ld      a, c
        add     a, 4	;ch 4-6

        jr      .Lkon_send
.Lkon_b0:
        ld      a, c	;ch 0-2
.Lkon_send:
        or      0xF0
        ld      e, a
        ld      d, 0x28
        ld      b, 0
        call    set_fm

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

fm_key_off_bc:
        push    af
        push    bc
        push    de
        push    hl

        call    fm_bank_slot_bc
        ld      a, b
        or      a
        jr      z, .Lkoff_b0
        ld      a, c
        add     a, 4
        jr      .Lkoff_send
.Lkoff_b0:
        ld      a, c
.Lkoff_send:
        ld      e, a
        ld      d, 0x28
        ld      b, 0
        call    set_fm

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; =====================================================================
; SSG 出力層（C = 0..2 / BC 保持）
; =====================================================================
ssg_key_on_bc:
        push    af
        push    de
        push    hl

        ld      hl, mixer_on_mask
        add     hl, bc
        ld      a, (SSG_MIXER)
        ld      e, a
        and     (hl)
        cp      e
        jr      z, .Lssg_mix_skip

        ld      (SSG_MIXER), a
        ld      e, a
        ld      a, 7
        call    WRTSSG

.Lssg_mix_skip:
        pop     hl
        pop     de
        pop     af
        ret

ssg_set_note_bc:
        push    af
        push    bc
        push    de
        push    hl

        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, psg_period_lut
        add     hl, de

        ld      e, (hl)
        inc     hl
        ld      d, (hl)

        push    de
        ld      a, c
        add     a, a
        call    WRTSSG
        pop     de

        ld      a, c
        add     a, a
        inc     a
        push    af
        ld      a, d
        and     0x0F
        ld      e, a
        pop     af
        call    WRTSSG

        pop     bc
        pop     hl
        pop     de
        pop     af
        ret

_hw_mute_all:
        push    af
        push    bc
        push    de
        push    hl

        ld      bc, 0x0000
.Lmute_fm_loop:
        call    fm_key_off_bc
        inc     c
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lmute_fm_loop

        ld      a, 8
        ld      e, 0
        call    WRTSSG
        ld      a, 9
        ld      e, 0
        call    WRTSSG
        ld      a, 10
        ld      e, 0
        call    WRTSSG

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

WRTSSG:
        push    af
        push    bc
        push    de
        ld      d, a
        ld      b, 0
        call    set_fm
        pop     de
        pop     bc
        pop     af
        ret

; =====================================================================
; FM レジスタ出力（B = bank 0/1, D = reg, E = val）
; =====================================================================
set_fm2:
        push    af
        push    bc
        push    de
        push    hl
        ld      b, 1
        call    set_fm_inner
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

set_fm:
        push    af
        push    bc
        push    de
        push    hl
        call    set_fm_inner
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

set_fm_inner:
        ld      a, b
        or      a
        jr      nz, .Lfm_bank1

        ld      a, (_fm_io_base)
        ld      c, a
        inc     a
        ld      l, a
        jr      .Lfm_out_ready

.Lfm_bank1:
        ld      a, (_fm_ext_enabled)
        or      a
        ret     z

        ld      a, (_fm_io_base)
        cp      0xA8
        jr      z, .Lfm_b1_a8

        add     a, 2
        ld      c, a
        inc     a
        ld      l, a
        jr      .Lfm_out_ready

.Lfm_b1_a8:
        ld      c, 0xAC
        ld      l, 0xAD

.Lfm_out_ready:
.Lfm_wait_addr:
        in      a, (c)
        and     0x80
        jr      nz, .Lfm_wait_addr

        ld      a, d
        out     (c), a

        nop
        nop
        nop
        nop

        push    bc
        ld      c, l
        ld      a, e
        out     (c), a
        pop     bc
        ret

; =====================================================================
; テーブル・音色データ・初期化テンプレート
; =====================================================================
mixer_on_mask:
        .byte   0xFE, 0xFD, 0xFB

fm_inst_table:
        ; @0 : PSG（矩形波）寄せ（ALG=4, FB=2 -> 0x14）
        .byte   0x14
        .byte   0x01, 34,  0x1F, 0, 0, 0x0E
        .byte   0x01, 127, 0x1F, 0, 0, 0x0E
        .byte   0x01, 16,  0x1F, 0, 0, 0x0E
        .byte   0x01, 127, 0x1F, 0, 0, 0x0E

        ; @1 : 基準音色（ALG=4, FB=0 -> 0x04）
        .byte   0x04
        .byte   0x01, 0x20, 0x1F, 0x05, 0x00, 0x17
        .byte   0x01, 0x20, 0x1F, 0x05, 0x00, 0x17
        .byte   0x01, 0x18, 0x1F, 0x05, 0x00, 0x17
        .byte   0x01, 0x00, 0x1F, 0x05, 0x00, 0x17

        ; @2 : ベース寄りテスト用（ALG=0, FB=0 -> 0x00）
        .byte   0x00
        .byte   0x01, 0x28, 0x1F, 0x08, 0x02, 0x26
        .byte   0x01, 0x20, 0x1F, 0x06, 0x02, 0x26
        .byte   0x01, 0x20, 0x1F, 0x06, 0x02, 0x26
        .byte   0x01, 0x02, 0x1F, 0x04, 0x02, 0x16

work_init_template:
        .short  0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   6, 6, 6, 6, 6, 6, 6, 6, 6
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   14, 14, 14, 14, 14, 14, 14, 14, 14
        .byte   0x3F
        .byte   0
        .byte   1
        .byte   0
        .byte   0
        .byte   15
work_init_end:
        .short  0
        .byte   0
