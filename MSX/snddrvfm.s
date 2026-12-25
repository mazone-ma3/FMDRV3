; =====================================================================
; 12ch サウンドドライバ（OPLL ch.0..8 + PSG ch.9..11 / llvm-mc / Z80）
; - IX/IY 不使用（opll_write 内部のみ局所退避）
; - SoA（項目別配列）+ チャンネルループは BC = 0x00cc 維持
; - 自前 WRTPSG（0xA0/0xA1 直叩き・BC/DE/HL 非破壊）
; - OPLL スロット番号は外側で設定するグローバルラベル opll_slot
; - 絶対アドレス（_snd_init）と曲先頭相対オフセット（_snd_init_rel）両対応
; =====================================================================

        .equ    MAX_CH,         12
        .equ    OPLL_CH_COUNT,  9

        .equ    CALSLT,         0x001C
        .equ    WRTOPL,         0x4110

        .include "com.inc"

; =====================================================================
; ワークエリア（SoA：12ch 分）
; =====================================================================
        .section .data
        .globl  _opll_slot
        .globl  opll_user_cur_inst

CH_PTR:         .short  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; 12ch * 2B = 24B
CH_ACTIVE:      .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; 12B
CH_WAIT:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; 12B
CH_LEN:         .byte   6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6 ; 12B
CH_INST:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; 12B
CH_VOL:         .byte   14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14 ; 12B

PSG_MIXER:      .byte   0x3F            ; R#7 シャドウ（bit0..2: PSG tone A..C 0=有効）
FADE_MODE:      .byte   0               ; 0=なし, 1=フェード中, 2=完了
FADE_SPEED:     .byte   1
FADE_TIMER:     .byte   0
FADE_ATT:       .byte   0
FADE_MAX:       .byte   15

opll_user_cur_inst: .byte   0xFF        ; R#00-R#07 へロード済みの論理音色ID
opll_blk_fhi:       .byte   0, 0, 0, 0, 0, 0, 0, 0, 0 ; ch0..8 の 0x20+ch 下位シャドウ
opll_inst_nibble:   .byte   0, 0, 0, 0, 0, 0, 0, 0, 0 ; ch0..8 の 0x30+ch 上位シャドウ

_opll_slot:          .byte   0           ; 外側で設定する OPLL スロット番号

SONG_BASE:      .short  0               ; 相対モード時の曲データ先頭アドレス
SONG_REL:       .byte   0               ; 0=絶対アドレス, 1=曲先頭相対オフセット

; =====================================================================
; コードセクション
; =====================================================================
        .section .text

        .include "PSGTONE.INC"
        .globl  _snd_init
        .globl  _snd_init_rel
        .globl  _snd_update
        .globl  _snd_fade
        .globl  _snd_stop
        .globl  _hw_mute_all

        .globl  opll_write
        .globl  opll_apply_inst_ch
        .globl  opll_flush_vol_inst_ch
        .globl  opll_set_key
        .globl  opll_key_on_ch
        .globl  opll_key_off_ch

		.globl _test_opll_single_note

		.extern _key_table

		.include "tonemsx.inc"

; =====================================================================
; 曲初期化（LDIR 一括初期化 + 12ch ループ展開）
; _snd_init     : 入力 HL = 曲データ先頭アドレス（絶対アドレス版）
; _snd_init_rel : 入力 HL = 曲データ先頭アドレス（相対オフセット版）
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

        ld      a, (hl)                 ; A = track_count
        inc     hl
        or      a
        jr      z, .Linit_mute

        cp      MAX_CH + 1
        jr      c, .Lcount_ok
        ld      a, MAX_CH
.Lcount_ok:
        ld      b, a                    ; B = 残りトラック数
        ld      c, 0                    ; C = チャンネル番号 (0..11)

.Linit_ch_loop:
        push    bc

        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        call    resolve_addr_de         ; DE = 実アドレス（HL, BC 保持）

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

        pop     bc
        pop     de
        pop     hl
        ret

; =====================================================================
; 外部からの強制停止
; =====================================================================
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

; =====================================================================
; 相対オフセット -> 実アドレス変換
; 入力: DE = アドレスまたは相対オフセット / 出力: DE = 実アドレス / 保持: BC
; =====================================================================
resolve_addr_de:
        push    hl
        ld      a, (SONG_REL)
        or      a
        ret     z

        push    bc
        ld      hl, (SONG_BASE)
        add     hl, de
        ex      de, hl
        pop     bc

        pop     hl
        ret

; =====================================================================
; 60Hz 毎フレーム更新（ループ中は BC = 0x00cc を維持）
; =====================================================================
_snd_update:
        push    hl
        push    de
        push    bc

        ld      a, (FADE_MODE)
        dec     a
        call    z, update_fade

        ld      bc, 0x0000              ; B = 0, C = 0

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
        call    decode_channel          ; BC 保持

.Lnext:
        inc     c
        ld      a, c
        cp      MAX_CH
        jr      c, .Lupd_loop

        pop     bc
        pop     de
        pop     hl
        ret

; =====================================================================
; フェードアウト更新（MAX_CH 全チャンネル反映）
; =====================================================================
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
        call    apply_vol_bc            ; BC 保持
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
; 1チャンネル分のデコード（入口: BC = 0x00cc / 出口でも BC 保持）
; =====================================================================
decode_channel:
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl                  ; HL = seq_ptr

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
; チャンネル種別分岐（C < 9: OPLL / C >= 9: PSG ch = C - 9）
; =====================================================================
to_psg_ch_bc:
		ld		d,a
        ld      a, c
        cp      OPLL_CH_COUNT           ; C < 9 なら Carry=1, C >= 9 なら Carry=0
        jr      c, .Lfm_ch              ; C < 9 は FM 側へ
        sub     OPLL_CH_COUNT
        ld      c, a
		ld		a,d
        scf                             ; PSG 側: Carry = 1 で戻る
        ret

.Lfm_ch:
		ld		a,d
        or      a                       ; FM 側: Carry = 0 で戻る
        ret

hw_set_note:
        push    bc
        call    to_psg_ch_bc
        jr      c, .Lpsg_note
        call    opll_set_key
        pop     bc
        ret
.Lpsg_note:
        call    psg_set_note_bc
        pop     bc
        ret

apply_vol_bc:
        push    bc
        call    to_psg_ch_bc
        jr      c, .Lpsg_vol
        call    opll_flush_vol_inst_ch
        pop     bc
        ret
.Lpsg_vol:
        pop     bc
        push    bc
        push    de
        push    hl

        ld      hl, CH_VOL
        add     hl, bc
        ld      a, (hl)
        ld      hl, FADE_ATT
        sub     (hl)
        jr      nc, .Lpsg_vol_ok
        xor     a
.Lpsg_vol_ok:
        and     0x0F
        ld      e, a

        call    to_psg_ch_bc
        ld      a, c
        add     a, 8
        call    WRTPSG

        pop     hl
        pop     de
        pop     bc
        ret

hw_set_inst:
        push    bc
        call    to_psg_ch_bc
        jr      c, .Lpsg_inst
        call    opll_apply_inst_ch
        pop     bc
        ret
.Lpsg_inst:
        pop     bc
        ret

hw_key_on:
        push    bc
        call    to_psg_ch_bc
        jr      c, .Lpsg_on
        call    opll_key_on_ch
        pop     bc
        ret
.Lpsg_on:
        call    psg_key_on_bc
        pop     bc
        ret

hw_key_off:
        push    bc
        call    to_psg_ch_bc
        jr      c, .Lpsg_off
        call    opll_key_off_ch
        pop     bc
        ret
.Lpsg_off:
        ld      a, c
        add     a, 8
        ld      e, 0
        call    WRTPSG
        pop     bc
        ret

hw_raw_write:
        ; 入力: B = chip (0 = PSG, 1 = OPLL), C = reg, A = val / 保持: HL
        push    bc
        push    de

        ld      e, a                    ; E = val
        ld      a, b
        or      a
        jr      z, .Lraw_psg
        dec     a
        jr      nz, .Lraw_done

        ; OPLL: D = reg (元の C), E = val
        ld      d, c
        call    opll_write
        jr      .Lraw_done

.Lraw_psg:
        ; PSG: A = reg (元の C), E = val
        ld      a, c
        call    WRTPSG

.Lraw_done:
        pop     de
        pop     bc
        ret

; =====================================================================
; OPLL 出力層（ch 0..8）d=reg e=val
; =====================================================================
opll_write:
        push    hl
        push    de
        push    bc
        push    ix
        push    iy

        push    de
        ld      a, (_opll_slot)
        ld      d, a
        ld      e, 0
        push    de
        pop     iy

        pop     de
        ld      a, d
        ld      ix, WRTOPL

        call    CALSLT

        pop     iy
        pop     ix
        pop     bc
        pop     de
        pop     hl
        ret

opll_apply_inst_ch:
        push    af
        push    bc
        push    de
        push    hl

        cp      16
        jr      nc, .Luser_table_inst
        or      a
        jr      z, .Lpsg_like_inst

        and     0x0F
        rlca
        rlca
        rlca
        rlca
        ld      hl, opll_inst_nibble
        add     hl, bc
        ld      (hl), a
        jr      .Lflush_0x30

.Lpsg_like_inst:
        ld      a, 0
        call    opll_load_user_tone_cached
        xor     a
        ld      hl, opll_inst_nibble
        add     hl, bc
        ld      (hl), a
        jr      .Lflush_0x30

.Luser_table_inst:
        call    opll_load_user_tone_cached
        xor     a
        ld      hl, opll_inst_nibble
        add     hl, bc
        ld      (hl), a

.Lflush_0x30:
        call    opll_flush_vol_inst_ch

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

opll_load_user_tone_cached:
        push    af
        push    bc
        push    de
        push    hl

        ld      hl, opll_user_cur_inst
        cp      (hl)
        jr      z, .Lskip_load

        ld      (hl), a
        or      a
        jr      z, .Luse_psg_like

        sub     16
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, _opll_user_tone_ptrs
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        jr      .Lwrite_8regs

.Luse_psg_like:
        ld      hl, _opll_tone_psg_like

.Lwrite_8regs:
        ld      d, 0x00
        ld      b, 8

.Lreg_loop:
        ld      e, (hl)
        inc     hl
        call    opll_write
        inc     d
        djnz    .Lreg_loop

.Lskip_load:

        pop     hl
        pop     de
        pop     bc
        pop     af

        ret

opll_flush_vol_inst_ch:
        push    af
		push	bc
        push    de
        push    hl

        ld      hl, CH_VOL
        add     hl, bc
        ld      a, (hl)
        ld      hl, FADE_ATT
        sub     (hl)
        jr      nc, .Lvol_ok
        xor     a
.Lvol_ok:
        and     0x0F
        cpl
        and     0x0F                    ; PSG基準（大=大音量）を OPLL（0=最大, 15=無音）へ反転
        ld      e, a

        ld      hl, opll_inst_nibble
        add     hl, bc
        ld      a, (hl)
        or      e
        ld      e, a

        ld      a, 0x30
        add     a, c
        ld      d, a
        call    opll_write

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

opll_set_key:
        push    af
        push    de
        push    hl

        ld      hl, _key_table
        add     a, a
        ld      e, a
        ld      d, 0
        add     hl, de

        ld      d, (hl)
        inc     hl
        ld      e, (hl)

        ld      hl, opll_blk_fhi
        add     hl, bc
        ld      (hl), d

		push	de

        push    af
        ld      a, 0x10
        add     a, c
		ld		d,a
        call    opll_write
        pop     af

        ld      a, 0x20
        add     a, c

		pop		de
		ld		e,d

		ld		d,a

        call    opll_write

        pop     hl
        pop     de
        pop     af
        ret

opll_key_on_ch:
        push    af
        push    de
        push    hl

        ld      hl, opll_blk_fhi
        add     hl, bc
        ld      a, (hl)
        or      0x10
        ld      e, a

        ld      a, 0x20
        add     a, c
        ld      d, a
        call    opll_write

        pop     hl
        pop     de
        pop     af
        ret

opll_key_off_ch:
        push    af
        push    de
        push    hl

        ld      hl, opll_blk_fhi
        add     hl, bc
        ld      a, (hl)
        and     0xEF
        ld      e, a

        ld      a, 0x20
        add     a, c
        ld      d, a
        call    opll_write

        pop     hl
        pop     de
        pop     af
        ret

; =====================================================================
; PSG 出力層（C = 0..2 / 保持: BC）
; =====================================================================
psg_key_on_bc:
        push    af
        push    de
        push    hl

        ld      hl, mixer_on_mask
        add     hl, bc
        ld      a, (PSG_MIXER)
        ld      e, a
        and     (hl)
        cp      e
        jr      z, .Lpsg_mix_skip

        ld      (PSG_MIXER), a
        ld      e, a
        ld      a, 7
        call    WRTPSG

.Lpsg_mix_skip:
        pop     hl
        pop     de
        pop     af
        ret

psg_set_note_bc:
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
        add     a, a                    ; fine reg (0, 2, 4)

        call    WRTPSG                  ; A = reg, E = fine

        pop     de                      ; D = coarse, E = fine

        ld      a, c
        add     a, a
        inc     a                       ; coarse reg (1, 3, 5)

        push    af
        ld      a, d
        and     0x0F
        ld      e, a
        pop     af

        call    WRTPSG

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
.Lmute_opll_loop:
        ld      hl, opll_blk_fhi
        add     hl, bc
        ld      a, (hl)
        and     0xEF
        ld      (hl), a
        ld      e, a
        ld      a, 0x20
        add     a, c
        ld      d, a
        call    opll_write

        ld      hl, opll_inst_nibble
        add     hl, bc
        ld      a, (hl)
        or      0x0F
        ld      e, a
        ld      a, 0x30
        add     a, c
        ld      d, a
        call    opll_write

        inc     c
        ld      a, c
        cp      OPLL_CH_COUNT
        jr      c, .Lmute_opll_loop

        ld      a, 8
        ld      e, 0
        call    WRTPSG
        ld      a, 9
        ld      e, 0
        call    WRTPSG
        ld      a, 10
        ld      e, 0
        call    WRTPSG

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

WRTPSG:
        out     (0xA0), a
        ld      a, e
        out     (0xA1), a
        ret

; =====================================================================
; 初期化テンプレート（CH_PTR ? opll_inst_nibble）
; =====================================================================
mixer_on_mask:
        .byte   0xFE, 0xFD, 0xFB

work_init_template:
        .short  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; CH_PTR (24B)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; CH_ACTIVE (12B)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; CH_WAIT (12B)
        .byte   6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6 ; CH_LEN (12B)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 ; CH_INST (12B)
        .byte   14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14 ; CH_VOL (12B)
        .byte   0xbF                    ; PSG_MIXER (1B)
        .byte   0                       ; FADE_MODE (1B)
        .byte   1                       ; FADE_SPEED (1B)
        .byte   0                       ; FADE_TIMER (1B)
        .byte   0                       ; FADE_ATT (1B)
        .byte   15                      ; FADE_MAX (1B)
        .byte   0xFF                    ; opll_user_cur_inst (1B)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0 ; opll_blk_fhi (9B)
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0 ; opll_inst_nibble (9B)
work_init_end:



; =====================================================================
; opll_write 単体テスト（ch.0 1音鳴動 / PSG 無音維持）
; 前提: _opll_slot に有効な MSX-MUSIC スロット番号が設定済み
; =====================================================================
        .equ    OPLL_CH0_FNUM_LO, 0x10
        .equ    OPLL_CH0_BLK_FHI, 0x20
        .equ    OPLL_CH0_INST_VOL,0x30
        .equ    OPLL_KEY_ON_BIT,  0x10

        .section .text
        .globl  _test_opll_single_note
        .extern opll_write
        .extern WRTPSG

_test_opll_single_note:
        push    af
        push    bc
        push    de
        push    hl

        ; 1. PSG 音量を念のため 0 に固定（Ch A/B/C = R#8/9/10）
        ld      a, 8
        ld      e, 0 ;15
        call    WRTPSG
        ld      a, 9
        ld      e, 0
        call    WRTPSG
        ld      a, 10
        ld      e, 0
        call    WRTPSG
        ld      a, 0
        ld      e, 200
        call    WRTPSG

        ; 2. OPLL ch.0 音色・音量設定（R#30）
        ;    上位4bit = ROM音色番号 (1..15), 下位4bit = 音量 (0=最大, 15=無音)
        ld      d, OPLL_CH0_INST_VOL
        ld      e, 0x30                 ; inst=1, vol=0 (最大)
        call    opll_write

        ; 3. OPLL ch.0 音程設定（R#10 = F-Num下位, R#20 = Block/F-Num上位 + Key-On）
        ;    例: A4 (440Hz付近) の目安値（環境側の key_table 値に合わせてもOK）
        ld      d, OPLL_CH0_FNUM_LO
        ld      e, 0xab                 ; F-Num 下位例
        call    opll_write

        ld      d, OPLL_CH0_BLK_FHI
        ld      e, #0x08 | OPLL_KEY_ON_BIT ; Block/F-Num上位例 + Key-On (0x10)
        call    opll_write

        ; 4. 数十フレーム待機するループ（呼び出し側で待つ場合は省略可）
        ld      bc, 0x4000
.Lwait_loop:
        dec     bc
        ld      a, b
        or      c
        jr      nz, .Lwait_loop

        ; 5. キーオフ（R#20 の Key-On bit4 を落とす）
        ld      d, OPLL_CH0_BLK_FHI
        ld      e, 0x08
        call    opll_write

        pop     hl
        pop     de
        pop     bc
        pop     af

        ret
