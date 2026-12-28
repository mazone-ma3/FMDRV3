; =====================================================================
; 11ch サウンドドライバ（PSG 3ch + YM2151 FM 8ch / llvm-mc / Z80 / X1）
; - IX / IY 不使用
; - SoA（項目別連続配列）+ チャンネルループは BC = 0x00cc（B=0, C=0..10）維持
; - 自前 WRTPSG（0x1C00 / 0x1B00 直叩き・BC/DE/HL 非破壊）
; - 自前 set_fm（0x0700 / 0x0701 直叩き・BC/DE/HL 非破壊）
; - PSG ミキサ（R#7）変化なしスキップ維持
; - 絶対アドレス（_snd_init）と曲先頭相対オフセット（_snd_init_rel）両対応
; =====================================================================

        .equ    FM_CH_COUNT,    8
        .equ    PSG_CH_COUNT,   3
        .equ    MAX_CH,         (FM_CH_COUNT + PSG_CH_COUNT)

        .include "com.inc"

; =====================================================================
; ワークエリア（SoA：Ch.0..2 = PSG, Ch.3..10 = FM 0..7）
; =====================================================================
        .section .data

CH_PTR:         .short  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
CH_ACTIVE:      .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
CH_WAIT:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
CH_LEN:         .byte   6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6
CH_INST:        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
CH_VOL:         .byte   14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14

FM_OP_MASK:     .byte   0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78
FM_CUR_CH:      .byte   0
FM_TONE_PTR:    .short  0

PSG_MIXER:      .byte   0x3F            ; R#7 シャドウ（bit0..2: tone A..C 0=有効）
FADE_MODE:      .byte   0               ; 0=なし, 1=フェード中, 2=完了
FADE_SPEED:     .byte   1
FADE_TIMER:     .byte   0
FADE_ATT:       .byte   0
FADE_MAX:       .byte   15
SONG_BASE:      .short  0               ; 相対モード時の曲データ先頭アドレス
SONG_REL:       .byte   0               ; 0=絶対アドレス, 1=曲先頭相対オフセット

; =====================================================================
; コードセクション
; =====================================================================
        .section .text

        .include "PSGTONE.INC"
        .include "keyx1.inc"
        .include "tonex1.inc"

        .globl  _snd_init
        .globl  _snd_init_rel
        .globl  _snd_update
        .globl  _snd_fade
        .globl  _hw_mute_all
		.globl	snd_dbg_dump

        .extern _song_test

; =====================================================================
; 曲初期化（LDIR 一括初期化）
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
;		call fm_direct_beep_test
;		ret

        push    hl
        push    de
        push    bc

        push    hl
        ld      hl, work_init_template
        ld      de, CH_PTR
        ld      bc, work_init_end - work_init_template
        ldir
        pop     hl

        ld      b, (hl)                 ; B = track_count
        inc     hl
        call    _hw_mute_all

        ld      a, b
        or      a
        jr      z, .Linit_done

        ld      c, 0                    ; C = チャンネル番号 (0..MAX_CH-1)
.Linit_ch_loop:
        ld      a, b
        or      a
        jr      z, .Linit_done

        push    bc
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        call    resolve_addr_de         ; DE = 実アドレス

        ld      b, 0
        push    hl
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

        dec     b
        inc     c
        ld      a, c
        cp      MAX_CH
        jr      c, .Linit_ch_loop

.Linit_done:
        pop     bc
        pop     de
        pop     hl
        ret

; =====================================================================
; 相対オフセット -> 実アドレス変換（SONG_REL=1 のときのみ SONG_BASE を加算）
; 入力: DE = アドレスまたは相対オフセット
; 出力: DE = 実アドレス / 破壊: AF, HL / 保持: BC
; =====================================================================
resolve_addr_de:
        ld      a, (SONG_REL)
        or      a
        ret     z

        push    hl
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

        ld      bc, 0x0000              ; B = 0, C = 0 (Ch.0)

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

;		call _snd_dbg_dump

        ret

; =====================================================================
; フェードアウト更新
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

        ld      bc, 0x0000
.Lfade_vol_loop:
        call    apply_vol_bc
        inc     c
        ld      a, c
        cp      MAX_CH
        jr      c, .Lfade_vol_loop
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

        cp      NOTE_MAX+1
        jr      c, .Lnote               ; note_on（A = note_id）

        cp      NOTEL_MAX+1
        jr      c, .Lnotel              ; note_on length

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

; --- note_on（A = note_id）---
.Lnote:
;        ld      e, a                    ; E = note_id

        call    save_ptr
;        ld      a, e                    ; A = note_id を復元

		push	af
        call    hw_key_off
		pop	af
        call    hw_set_note

;		call fm_direct_beep_test
;		halt

        call    apply_vol_bc
        call    hw_key_on

        ld      hl, CH_LEN
        add     hl, bc
        ld      a, (hl)
        dec     a
        jr      .Lset_wait

; --- note_on length ---
.Lnotel:
        sub     NOTEL_MIN
;		push	de
        ld      d, a                    ; E = note_id

        ld      a, (hl)
        dec     a
        inc     hl                      ; A = wait (frames - 1)

        push    af
        call    save_ptr
        ld      a, d                    ; A = note_id を復元

;		call fm_direct_beep_test
;		halt

		push	af
        call    hw_key_off
		pop	af
        call    hw_set_note
        call    apply_vol_bc
        call    hw_key_on
        pop     af
;		pop		de

        jr      .Lset_wait

; --- rest ---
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

; --- keyoff ---
.Lkeyoff:
        call    hw_key_off
        jr      .Lnext_byte

; --- len ---
.Llen:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      hl, CH_LEN
        add     hl, bc
        ld      (hl), a
        pop     hl

;		call fm_direct_beep_test
;		halt

        jr      .Lnext_byte

; --- vol ---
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

; --- inst ---
.Linst:
        ld      a, (hl)
        inc     hl
        push    hl
        ld      hl, CH_INST
        add     hl, bc
        ld      (hl), a
        call    hw_set_inst

;		call fm_direct_beep_test
;		halt

        pop     hl
        jr      .Lnext_byte

; --- jump ---
.Ljump:
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        call    resolve_addr_de
        ex      de, hl
        jr      .Lnext_byte

; --- end ---
.Lend:
        dec     hl
        call    save_ptr
        ld      hl, CH_ACTIVE
        add     hl, bc
        ld      (hl), 0
        jp      hw_key_off

; --- fade ---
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

; --- raw ---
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

; 入力: HL = 保存する seq_ptr, BC = 0x00cc / 保持: A, BC, DE / 破壊: HL
save_ptr:
;		push	hl
		push	de
        ex      de, hl
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        ld      (hl), e
        inc     hl
        ld      (hl), d
		pop		de
;		pop	hl
        ret

; =====================================================================
; 音量反映（保持: BC, DE / 破壊: AF, HL）
; =====================================================================
apply_vol_bc:
        push    de
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lfm_vol_hook
		sub		a,FM_CH_COUNT
		push	bc
		ld		c,a

        ld      hl, CH_VOL
        add     hl, bc

        ld      a, (hl)
        ld      hl, FADE_ATT
        sub     (hl)
        jr      nc, .Lok
        xor     a
.Lok:
        and     0x0F
        ld      e, a
        ld      a, c
        add     a, 8                    ; R#8, R#9, R#10
        call    WRTPSG

		pop		bc
        pop     de
        ret

.Lfm_vol_hook:
        ; FMch (0..7) 音量・フェード反映フック（必要に応じてキャリア TL へ展開）
        pop     de
        ret

; =====================================================================
; ハードウェア出力層（すべて BC 保持）
; =====================================================================
_hw_mute_all:
        push    bc
        push    de

        ld      a, 8
        ld      e, 0
        call    WRTPSG
        ld      a, 9
        ld      e, 0
        call    WRTPSG
        ld      a, 10
        ld      e, 0
        call    WRTPSG

        ld      d, 0x08
        ld      e, 0
.Lfm_mute_loop:
        call    set_fm
        inc     e
        ld      a, e
        cp      FM_CH_COUNT
        jr      c, .Lfm_mute_loop

        pop     de
        pop     bc
        ret

hw_key_on:
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lfm_key_on
		sub		a,FM_CH_COUNT
		push	bc
		ld		c,a

        ld      hl, mixer_on_mask
        add     hl, bc

		pop		bc
        ld      a, (PSG_MIXER)
        ld      e, a
        and     (hl)
        cp      e
        ret     z

        ld      (PSG_MIXER), a
        ld      e, a
        ld      a, 7
        jp      WRTPSG

.Lfm_key_on:
        push    de
        ld      a, c
;        sub     PSG_CH_COUNT            ; A = fm_ch (0..7)
        ld      e, a

        push    hl
        push    bc
        ld      c, e
        ld      b, 0
        ld      hl, FM_OP_MASK
        add     hl, bc
        ld      a, (hl)
        pop     bc
        pop     hl

        or      a
        jr      nz, .Lfm_mask_set
        ld      a, 0x78
.Lfm_mask_set:
        or      e
        ld      e, a
        ld      d, 0x08
        call    set_fm
        pop     de
        ret

hw_key_off:
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lfm_key_off
		sub		a,FM_CH_COUNT

;        ld      a, c
        add     a, 8
        ld      e, 0
        jp      WRTPSG

.Lfm_key_off:
        push    de
        ld      a, c
;        sub     PSG_CH_COUNT
        ld      e, a
        ld      d, 0x08
        call    set_fm
        pop     de
        ret

hw_set_note:
        ; 入力: A = note_id (0..95), BC = ch (0..10) / 保持: BC / 破壊: AF, DE, HL

;		call fm_direct_beep_test
;		halt

        push    bc
        push    de
        push    hl

        ld      d, a                    ; D = note_id を退避
        ld      a, c
        cp      FM_CH_COUNT
        jr      c, .Lfm_set_note
		sub		a,FM_CH_COUNT

        ; --- PSG 周期設定 ---
        ld      a, d
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, psg_period_lut
        add     hl, de

        ld      e, (hl)                 ; fine
        inc     hl
        ld      d, (hl)                 ; coarse

;        push    bc
        push    de

        ld      a, c
        add     a, a                    ; 0, 2, 4
        ld      c, a
        call    WRTPSG

        pop     de
        inc     c                       ; 1, 3, 5
        ld      a, d
        and     0x0F
        ld      e, a
        ld      a, c
        call    WRTPSG

;        pop     bc

        pop     hl
        pop     de
        pop     bc
        ret

.Lfm_set_note:
        ; 入力: D = note_id (0..95), BC = ch (3..10)
        ; 保持: BC / 破壊: AF, DE, HL
;        push    bc
;        push    de
;        push    hl

        cp      keyx1_len
        jr      c, .Lkc_ok
;        ld      a, d ;keyx1_len - 1

.Lkc_ok:
        ld      e, d                    ; E = clamped note_id
        ld      d, 0                    ; DE = note_id (0..95)
        ld      hl, key_table
        add     hl, de                  ; HL = &key_table[note_id]
        ld      e, (hl)                 ; E = KC 値

        ; KC レジスタ（0x28 + fm_ch）へ書き込み
        ld      a, c
;        sub     PSG_CH_COUNT            ; A = fm_ch (0..7)
        add     a, 0x28                 ; reg 0x28..0x2F
        ld      d, a
        call    set_fm                  ; D = reg, E = KC

        ; KF レジスタ（0x30 + fm_ch）へ書き込み（微調整なし = 0）
        ld      a, c
;        sub     PSG_CH_COUNT            ; A = fm_ch (0..7)
        add     a, 0x30                 ; reg 0x30..0x37
        ld      d, a
        ld      e, 0
        call    set_fm                  ; D = reg, E = 0

        pop     hl
        pop     de
        pop     bc
        ret

; =====================================================================
; 音色設定（FMch 0..7 / フラット展開・深い push/pop なし）
; 入力: BC = ch (0..10) / 保持: BC / 破壊: AF, DE, HL
; =====================================================================
        .section .data
;FM_CUR_CH:      .byte   0
FM_SLOT_J:      .byte   0
FM_OP_IDX:      .byte   0
;FM_TONE_PTR:    .short  0

; 1オペレータ分（11バイト）の一時置き場
TMP_AR:         .byte   0
TMP_DR:         .byte   0
TMP_SR:         .byte   0
TMP_RR:         .byte   0
TMP_SL:         .byte   0
TMP_OL:         .byte   0
TMP_KS:         .byte   0
TMP_MUL:        .byte   0
TMP_DT1:        .byte   0
TMP_DT2:        .byte   0
TMP_AME:        .byte   0

        .section .text
hw_set_inst:
        ld      a, c
        cp      FM_CH_COUNT
        ret     nc                       ; PSG ch は何もしない

        push    bc
        push    de
        push    hl

        ; fm_ch (0..7)
        ld      a, c
;        sub     PSG_CH_COUNT
        ld      (FM_CUR_CH), a

        ; inst_id 取得（0..OPM_INST_COUNT-1 に丸め）
        ld      hl, CH_INST
        add     hl, bc
        ld      a, (hl)
        cp      OPM_INST_COUNT
        jr      c, .Linst_ok
        ld      a, OPM_INST_COUNT - 1
.Linst_ok:
        ; HL = tone_table + inst_id * 47
        ld      hl, tone_table
        or      a
        jr      z, .Ltone_ptr_ready
        ld      b, a
        ld      de, OPM_INST_SIZE       ; 47
.Lmul47_loop:
        add     hl, de
        djnz    .Lmul47_loop
.Ltone_ptr_ready:
        ld      (FM_TONE_PTR), hl

        ; 4オペレータ分（op_idx = 0..3）
        xor     a
        ld      (FM_OP_IDX), a

.Lop_loop:
        ; 1) 11バイトを順番に読み出す（+0..+10）
        ld      a, (FM_OP_IDX)
        ld      hl, (FM_TONE_PTR)
        or      a
        jr      z, .Lread_op_bytes
        ld      b, a
        ld      de, 11
.Ladd11_loop:
        add     hl, de
        djnz    .Ladd11_loop

.Lread_op_bytes:
        ld      a, (hl)
        ld      (TMP_AR), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_DR), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_SR), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_RR), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_SL), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_OL), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_KS), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_MUL), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_DT1), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_DT2), a
        inc     hl
        ld      a, (hl)
        ld      (TMP_AME), a

        ; 2) j = fm_ch + opm_op_ofs[op_idx] * 8
        ld      a, (FM_OP_IDX)
        ld      e, a
        ld      d, 0
        ld      hl, opm_op_ofs
        add     hl, de
        ld      a, (hl)                 ; 0, 2, 1, 3
        add     a, a
        add     a, a
        add     a, a                    ; *8
        ld      hl, FM_CUR_CH
        add     a, (hl)                 ; j = fm_ch + ofs*8
        ld      (FM_SLOT_J), a

        ; 3) 各レジスタへ書き込み（D = reg, E = data）
        ; 0x40 + j : (DT1 << 4) | (MUL & 0x0F)
        ld      a, (TMP_DT1)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        and     0x70
        ld      b, a
        ld      a, (TMP_MUL)
        and     0x0F
        or      b
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0x40
        ld      d, a
        call    set_fm

        ; 0x60 + j : OL & 0x7F
        ld      a, (TMP_OL)
        and     0x7F
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0x60
        ld      d, a
        call    set_fm

        ; 0x80 + j : (KS << 6) | (AR & 0x1F)
        ld      a, (TMP_KS)
        rrca
        rrca
        and     0xC0
        ld      b, a
        ld      a, (TMP_AR)
        and     0x1F
        or      b
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0x80
        ld      d, a
        call    set_fm

        ; 0xA0 + j : (AME << 7) | (DR & 0x1F)
        ld      a, (TMP_AME)
        rrca
        and     0x80
        ld      b, a
        ld      a, (TMP_DR)
        and     0x1F
        or      b
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0xA0
        ld      d, a
        call    set_fm

        ; 0xC0 + j : (DT2 << 6) | (SR & 0x1F)
        ld      a, (TMP_DT2)
        rrca
        rrca
        and     0xC0
        ld      b, a
        ld      a, (TMP_SR)
        and     0x1F
        or      b
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0xC0
        ld      d, a
        call    set_fm

        ; 0xE0 + j : (SL << 4) | (RR & 0x0F)
        ld      a, (TMP_SL)
        add     a, a
        add     a, a
        add     a, a
        add     a, a
        and     0xF0
        ld      b, a
        ld      a, (TMP_RR)
        and     0x0F
        or      b
        ld      e, a
        ld      a, (FM_SLOT_J)
        add     a, 0xE0
        ld      d, a
        call    set_fm

        ; 次のオペレータへ
        ld      a, (FM_OP_IDX)
        inc     a
        ld      (FM_OP_IDX), a
        cp      4
        jr      c, .Lop_loop

        ; 4) +44: CON, +45: FL -> 0x20 + fm_ch
        ld      hl, (FM_TONE_PTR)
        ld      de, 44
        add     hl, de
        ld      a, (hl)                 ; CON
        and     0x07
        ld      b, a
        inc     hl                      ; +45: FL
        ld      a, (hl)
        add     a, a
        add     a, a
        add     a, a
        and     0x38
        or      b
        or      0xC0                    ; RL/FB 有効
        ld      e, a
        ld      a, (FM_CUR_CH)
        add     a, 0x20
        ld      d, a
        call    set_fm

        ; 5) +46: OP_MASK -> FM_OP_MASK[fm_ch]
        inc     hl                      ; +46: OP_MASK
        ld      a, (hl)
        and     0x0F
        add     a, a
        add     a, a
        add     a, a
        ld      e, a
        ld      a, (FM_CUR_CH)
        ld      c, a
        ld      b, 0
        ld      hl, FM_OP_MASK
        add     hl, bc
        ld      (hl), e

        pop     hl
        pop     de
        pop     bc
        ret

hw_raw_write:
        ; 入力: B = chip (0 = PSG, 1 = FM), C = reg, A = val / 保持: HL
        ld      e, a
        ld      d, c
        ld      a, b
        or      a
        jr      z, .Lraw_psg
        dec     a
        ret     nz
        jp      set_fm

.Lraw_psg:
        ld      a, d
        jp      WRTPSG

; =====================================================================
; 自前 WRTPSG（X1 PSG I/O 0x1C00 / 0x1B00 直叩き）
; 入力: A = reg (0..15), E = value / 保持: BC, DE, HL（破壊: AF のみ）
; =====================================================================
WRTPSG:
        push    de
        push    bc
        ld      bc, 0x1C00
        out     (c), a
        ld      a, e
        dec     b                       ; 0x1B00
        out     (c), a
        pop     bc
        pop     de
        ret

; =====================================================================
; YM2151 レジスタ設定 set_fm（X1 I/O 0x0700 / 0x0701）
; 入力: D = reg, E = data / 保持: BC, DE, HL（破壊: AF のみ）
; =====================================================================
set_fm:
        push    bc
        push    hl
        ld      bc, 0x0701
.Lfm_busy1:
        in      a, (c)
        and     0x80
        jr      nz, .Lfm_busy1

        dec     c                       ; 0x0700
        ld      a, d
        out     (c), a                  ; reg

        ex      (sp), hl                ; 短いウェイト（IX不使用）
        ex      (sp), hl

        inc     c                       ; 0x0701
        ld      a, e
        out     (c), a                  ; data

        pop     hl
        pop     bc
        ret

; =====================================================================
; テーブル・初期値テンプレート
; =====================================================================
mixer_on_mask:
        .byte   0xFE, 0xFD, 0xFB

opm_op_ofs:
        .byte   0, 2, 1, 3

work_init_template:
        .short  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14
        .byte   0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78
        .byte   0
        .short  0
        .byte   0x3F
        .byte   0
        .byte   1
        .byte   0
        .byte   0
        .byte   15
work_init_end:
        .short  0
        .byte   0


; YM2151 FM 0ch 単音ベタ鳴らしテスト（IX/IY不使用・BC/DE/HL保持）
fm_direct_beep_test:
        push    af
        push    bc
        push    de
        push    hl

        ; 1. RL=11(LR出力), FB=0, CON=7（全4オペレータ並列出力で鳴りやすくする）
        ld      d, 0x20
        ld      e, 0xC7
        call    set_fm

        ; 2. 全4スロット（j = 0, 8, 16, 24）に最低限のパラメータを設定
        ;    AR=31(最大), D1R=0, D2R=0, RR=7, TL=16(小さめで音量を出す), MUL=1
        ld      b, 0                    ; slot loop counter (0..3)
.Ltest_slot:
        ld      a, b
        add     a, a
        add     a, a
        add     a, a                    ; A = slot * 8 (0, 8, 16, 24)
        ld      c, a                    ; C = j

        ; DT1=0, MUL=1 -> 0x40 + j
        ld      a, 0x40
        add     a, c
        ld      d, a
        ld      e, 0x01
        call    set_fm

        ; TL=16 -> 0x60 + j
        ld      a, 0x60
        add     a, c
        ld      d, a
        ld      e, 16
        call    set_fm

        ; KS=0, AR=31 -> 0x80 + j
        ld      a, 0x80
        add     a, c
        ld      d, a
        ld      e, 31
        call    set_fm

        ; AME=0, D1R=0 -> 0xA0 + j
        ld      a, 0xA0
        add     a, c
        ld      d, a
        ld      e, 0
        call    set_fm

        ; DT2=0, D2R=0 -> 0xC0 + j
        ld      a, 0xC0
        add     a, c
        ld      d, a
        ld      e, 0
        call    set_fm

        ; SL=0, RR=7 -> 0xE0 + j
        ld      a, 0xE0
        add     a, c
        ld      d, a
        ld      e, 7
        call    set_fm

        inc     b
        ld      a, b
        cp      4
        jr      c, .Ltest_slot

        ; 3. 音程設定（KC = 0x4A 付近、KF = 0）
        ld      d, 0x28
        ld      e, 0x4A
        call    set_fm
        ld      d, 0x30
        ld      e, 0x00
        call    set_fm

        ; 4. FM 0ch キーオン（全4スロット有効: 0x78 | 0 = 0x78）
        ld      d, 0x08
        ld      e, 0x78
        call    set_fm

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret


; =====================================================================
; チャンネル状態デバッグ表示（X1 テキストVRAM 直書き / IX・IY 不使用）
; - 1チャンネルあたり 1行（80桁）で表示:
;   [c] A=xx W=xx I=xx V=xx P=xxxx
; - 呼び出し元で BC/DE/HL/AF を壊さないよう退避・復帰
; =====================================================================

        .equ    DBG_VRAM_BASE,  0x3000      ; X1 テキストVRAM先頭（環境に合わせて調整）
        .equ    DBG_LINE_STRIDE, 80         ; 1行の桁数

        .section .data
DBG_LINE_PTR:   .short  0
DBG_CH_IDX:     .byte   0

        .section .text
        .globl  _snd_dbg_dump

_snd_dbg_dump:
        push    af
        push    bc
        push    de
        push    hl

        ld      hl, DBG_VRAM_BASE+80
        ld      (DBG_LINE_PTR), hl

        xor     a
        ld      (DBG_CH_IDX), a             ; c = 0

.Ldbg_ch_loop:
        ld      a, (DBG_CH_IDX)
        ld      c, a
        ld      b, 0

        ld      hl, (DBG_LINE_PTR)
;        ld      de, hl                      ; DE = 現在の行VRAM先頭アドレス
		push	hl
		pop	de

        ; チャンネル番号（0..F）
        ld      a, c
        call    dbg_put_hex_nibble
        inc     de

        ; 区切りスペース
        ld      a, ' '
        ld      (de), a
        inc     de

        ; 'A' + '=' + CH_ACTIVE[c]
        ld      a, 'A'
        ld      (de), a
        inc     de
        ld      a, '='
        ld      (de), a
        inc     de
        ld      hl, CH_ACTIVE
        add     hl, bc
        ld      a, (hl)
        call    dbg_put_hex_byte

        ld      a, ' '
        ld      (de), a
        inc     de

        ; 'W' + '=' + CH_WAIT[c]
        ld      a, 'W'
        ld      (de), a
        inc     de
        ld      a, '='
        ld      (de), a
        inc     de
        ld      hl, CH_WAIT
        add     hl, bc
        ld      a, (hl)
        call    dbg_put_hex_byte

        ld      a, ' '
        ld      (de), a
        inc     de

        ; 'I' + '=' + CH_INST[c]
        ld      a, 'I'
        ld      (de), a
        inc     de
        ld      a, '='
        ld      (de), a
        inc     de
        ld      hl, CH_INST
        add     hl, bc
        ld      a, (hl)
        call    dbg_put_hex_byte

        ld      a, ' '
        ld      (de), a
        inc     de

        ; 'V' + '=' + CH_VOL[c]
        ld      a, 'V'
        ld      (de), a
        inc     de
        ld      a, '='
        ld      (de), a
        inc     de
        ld      hl, CH_VOL
        add     hl, bc
        ld      a, (hl)
        call    dbg_put_hex_byte

        ld      a, ' '
        ld      (de), a
        inc     de

        ; 'P' + '=' + CH_PTR[c] (上位バイト -> 下位バイト)
        ld      a, 'P'
        ld      (de), a
        inc     de
        ld      a, '='
        ld      (de), a
        inc     de
        ld      hl, CH_PTR
        add     hl, bc
        add     hl, bc
        inc     hl                          ; 上位バイトへ
        ld      a, (hl)
        call    dbg_put_hex_byte
        dec     hl                          ; 下位バイトへ
        ld      a, (hl)
        call    dbg_put_hex_byte

        ; 次の行へ進める
        ld      hl, (DBG_LINE_PTR)
        ld      bc, DBG_LINE_STRIDE
        add     hl, bc
        ld      (DBG_LINE_PTR), hl

        ; 次のチャンネルへ
        ld      a, (DBG_CH_IDX)
        inc     a
        ld      (DBG_CH_IDX), a
        cp      MAX_CH
        jr      c, .Ldbg_ch_loop

        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; ---------------------------------------------------------------------
; 1バイト（A）を2桁16進ASCIIにして (DE) へ書き込む（DE += 2）
; 入力: A = 値, DE = 書込先VRAMアドレス / 破壊: AF
; ---------------------------------------------------------------------
dbg_put_hex_byte:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    dbg_put_hex_nibble
        inc     de
        pop     af
        call    dbg_put_hex_nibble
        inc     de
        ret

; ---------------------------------------------------------------------
; 下位4ビット（A & 0x0F）を '0'-'9' / 'A'-'F' にして (DE) へ書き込む
; 入力: A = 値, DE = 書込先VRAMアドレス / 破壊: AF
; ---------------------------------------------------------------------
dbg_put_hex_nibble:
        and     0x0F
        cp      10
        jr      c, .Ldbg_digit
        add     a, 'A' - 10
		push	bc
		push	de
		pop	bc
        out      (c), a		; I/O上のVRAMに書く
		pop	bc
        ret
.Ldbg_digit:
        add     a, '0'
		push	bc
		push	de
		pop	bc
        out      (c), a		; I/O上のVRAMに書く
		pop	bc
        ret
