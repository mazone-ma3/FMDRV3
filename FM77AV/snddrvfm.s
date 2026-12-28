; =====================================================================
; 6ch サウンドドライバ（MC6809 / llvm-mc6809 / FM-77AV YM2203）
; - ch.0..2 = FM (3ch) / ch.3..5 = SSG (3ch)
; - FM/SSG ともに OPN アドレス ($FD15 = reg, $FD16 = data) をラッチ方式で使用
; - D (= A:B) を使うと A と B が壊れる前提で保護・分離
; - SoA（項目別連続配列）+ チャンネル番号 B (0..5) 維持
; - U をシーケンスポインタ (,U+) として活用
; - MSXバイナリ互換（ヘッダ / JUMP の 16bit は Little-Endian）
; - 曲先頭相対オフセット（SONG_BASE + rel16_le）対応
; =====================================================================

        .equ    MAX_CH,         6
        .equ    FM_CH_COUNT,    3
        .equ    SSG_CH_COUNT,   3
        .equ    INST_COUNT,     3
        .equ    FM_INST_SIZE,   25

;        .equ    OPN_COM,       0xFD0d
;        .equ    OPN_DATA,       0xFD0e

        .equ    OPN_COM,       0xFD15
        .equ    OPN_DATA,       0xFD16

        ; OPN ラッチ制御値（環境に合わせて調整）
        .equ    OPN_CMD_READ,   0x04
        .equ    OPN_CMD_ADDR,   0x03
        .equ    OPN_CMD_DATA,   0x02
        .equ    OPN_CMD_IDLE,   0x00

        ; コマンド定数（com.inc 未定義時のフォールバック）
        .equ    NOTE_MIN,       0x00
        .equ    NOTE_MAX,       0x5F
        .equ    NOTEL_MIN,      0x60
        .equ    NOTEL_MAX,      0xBF
        .equ    COM_REST,       0xC0
        .equ    COM_KEYOFF,     0xC1
        .equ    COM_DRUM,       0xC2
        .equ    COM_LEN,        0xC3
        .equ    COM_INST,       0xC4
        .equ    COM_VOL,        0xC5
        .equ    COM_PITCH,      0xC6
        .equ    COM_FADE,       0xC7
        .equ    COM_RAW,        0xC8
        .equ    COM_JUMP,       0xFE
        .equ    COM_END,        0xFF

        .include "com.inc"

; 必要ならウェイト命令を調整（不要なら空にする）
.macro OPN_WAIT
        nop
        nop
.endm

; =====================================================================
; ワークエリア（SoA：項目別連続配列 / ch.0..2=FM, ch.3..5=SSG）
; =====================================================================
        .section .data

CH_PTR:         .word   0, 0, 0, 0, 0, 0
CH_ACTIVE:      .byte   0, 0, 0, 0, 0, 0
CH_WAIT:        .byte   0, 0, 0, 0, 0, 0
CH_LEN:         .byte   6, 6, 6, 6, 6, 6
CH_INST:        .byte   0, 0, 0, 0, 0, 0
CH_VOL:         .byte   14, 14, 14, 14, 14, 14

SSG_MIXER:      .byte   0xbf            ; R#7: tone A..C 有効(0), noise A..C 無効(1)
FADE_MODE:      .byte   0               ; 0=なし, 1=フェード中, 2=完了
FADE_SPEED:     .byte   1
FADE_TIMER:     .byte   0
FADE_ATT:       .byte   0
FADE_MAX:       .byte   15

SONG_BASE:      .word   0
SONG_REL:       .byte   1               ; 1=曲先頭相対オフセット, 0=絶対アドレス

; FM 音色・音量適用用ワーク
INST_SLOT:      .byte   0
INST_OP_IDX:    .byte   0
INST_OP_OFS:    .byte   0
VOL_SLOT:       .byte   0
VOL_ATT:        .byte   0

; =====================================================================
; コードセクション
; =====================================================================
        .section .text

        .include "PSGTONE.INC"
;        .include "FMTONE.INC"
		.include "keyfm.inc"

        .globl  _snd_init
        .globl  _snd_init_rel
        .globl  _snd_update
        .globl  _snd_fade
        .globl  _snd_stop
        .globl  _hw_mute_all
        .globl  set_opn
        .globl  WRTSSG

; =====================================================================
; 曲初期化
; 入力: X = 曲データ先頭アドレス
; =====================================================================
_snd_init:
        pshs    a,x
        leax    SONG_REL,pcr
        clra
        sta     ,x
        puls    a,x
        lbra    snd_init_common

_snd_init_rel:
        pshs    a,x,y
        leay    SONG_BASE,pcr
        stx     ,y
        leay    SONG_REL,pcr
        lda     #1
        sta     ,y
        puls    a,x,y

snd_init_common:
;		lbra	_test_set_opn_ssg
;		lbra	_test_set_opn_rapid


        pshs    a,b,x,y,u

        leax    SONG_REL,pcr
        tst     ,x
        beq     .Linit_use_x
        leax    SONG_BASE,pcr
        ldu     ,x
        bra     .Linit_clear_work
.Linit_use_x:
        tfr     x,u

.Linit_clear_work:
        leax    work_init_template,pcr
        leay    CH_PTR,pcr
        ldb     #(work_init_end - work_init_template)
.Linit_clr_loop:
        lda     ,x+
        sta     ,y+
        decb
        bne     .Linit_clr_loop

        ldb     ,u+                     ; B = track_count
        lbeq    .Linit_mute

        clra                            ; A = ch (0..MAX_CH-1)
.Linit_trk_loop:
        cmpb    #0
        lbeq    .Linit_mute
        cmpa    #MAX_CH
        lbcc    .Linit_mute

        pshs    a,b                     ; [0,s]=ch, [1,s]=残track数

        ldb     ,u+                     ; lo
        lda     ,u+                     ; hi -> D = LE 16bit（A,B を上書き）
        lbsr    resolve_addr_d          ; D = 実アドレス（A,B 破壊可）

        pshs    d                       ; [0,s..1,s]=実アドレス, [2,s]=ch
        ldb     2,s
        lslb                            ; B = ch * 2
        leay    CH_PTR,pcr
        leay    b,y
        puls    d
        std     ,y

        ldb     ,s
        leay    CH_ACTIVE,pcr
        lda     #1
        sta     b,y

        puls    a,b
        inca
        decb
        lbra    .Linit_trk_loop

.Linit_mute:
        lbsr    _hw_mute_all

        ; FM 3ch (0..2) へ初期音色 CH_INST[ch] を適用
        ldb     #0
.Linit_fm_inst:
        lbsr    fm_apply_inst_b
        incb
        cmpb    #FM_CH_COUNT
        bcs     .Linit_fm_inst

        puls    a,b,x,y,u,pc

; =====================================================================
; 外部強制停止
; =====================================================================
_snd_stop:
        pshs    a,b,x
        leax    FADE_MODE,pcr
        clra
        sta     ,x
        leax    FADE_TIMER,pcr
        sta     ,x
        leax    FADE_ATT,pcr
        sta     ,x

        leax    CH_ACTIVE,pcr
        ldb     #MAX_CH
.Lstop_loop:
        sta     ,x+
        decb
        bne     .Lstop_loop

        lbsr    _hw_mute_all
        puls    a,b,x,pc

; =====================================================================
; 外部フェード開始
; 入力: A = speed, B = max_att
; =====================================================================
_snd_fade:
        pshs    a,b,x
        leax    FADE_SPEED,pcr
        sta     ,x
        leax    FADE_MAX,pcr
        stb     ,x
        leax    FADE_TIMER,pcr
        clr     ,x
        leax    FADE_ATT,pcr
        clr     ,x
        leax    FADE_MODE,pcr
        lda     #1
        sta     ,x
        puls    a,b,x,pc

; =====================================================================
; 相対オフセット -> 実アドレス変換
; 入力: D = オフセット（またはアドレス）※ D (=A:B) を使用するため A,B は破壊
; 出力: D = 実アドレス / 保持: X, Y, U
; =====================================================================
resolve_addr_d:
        pshs    x
        leax    SONG_REL,pcr
        tst     ,x
        beq     .Lres_done
        leax    SONG_BASE,pcr
        addd    ,x                      ; D = A:B に加算（A,B 変化）
.Lres_done:
        puls    x,pc

; =====================================================================
; 60Hz 毎フレーム更新（B = チャンネル番号 0..MAX_CH-1 維持）
; =====================================================================
_snd_update:
        pshs    a,b,x,y,u

        leax    FADE_MODE,pcr
        lda     ,x
        cmpa    #1
        bne     .Lupd_ch_start
        lbsr    update_fade

.Lupd_ch_start:
        ldb     #0

.Lupd_loop:
        leax    CH_ACTIVE,pcr
        lda     b,x
        beq     .Lupd_next

        leax    CH_WAIT,pcr
        lda     b,x
        beq     .Lupd_decode

        deca
        sta     b,x
        lbra    .Lupd_next

.Lupd_decode:
        lbsr    decode_channel          ; B 維持

.Lupd_next:
        incb
        cmpb    #MAX_CH
        lbcs    .Lupd_loop

        puls    a,b,x,y,u,pc

; =====================================================================
; フェードアウト更新
; =====================================================================
update_fade:
        pshs    x
        leax    FADE_TIMER,pcr
        inc     ,x
        lda     ,x
        leax    FADE_SPEED,pcr
        cmpa    ,x
        lbcs    .Lfade_ret

        leax    FADE_TIMER,pcr
        clr     ,x

        leax    FADE_ATT,pcr
        lda     ,x
        leax    FADE_MAX,pcr
        cmpa    ,x
        lbcc    .Lfade_complete

        inca
        leax    FADE_ATT,pcr
        sta     ,x

        pshs    b
        ldb     #0
.Lfade_ch_loop:
        lbsr    apply_vol_b
        incb
        cmpb    #MAX_CH
        bcs     .Lfade_ch_loop
        puls    b
.Lfade_ret:
        puls    x,pc

.Lfade_complete:
        leax    FADE_MODE,pcr
        lda     #2
        sta     ,x
        puls    x
        lbra    _hw_mute_all

; =====================================================================
; 1チャンネル分のデコード
; 入力: B = チャンネル番号 (0..MAX_CH-1) / 出力: B 保持
; 運用: U = seq_ptr
; =====================================================================
decode_channel:
        pshs    b                       ; [0,s] = ch

        pshs    b
        lslb                            ; B = ch * 2
        leay    CH_PTR,pcr
        leay    b,y
        ldu     ,y                      ; U = seq_ptr
        puls    b

.Lnext_byte:
        lda     ,u+

        cmpa    #(NOTE_MAX+1)
        lbcs    .Lnote

        cmpa    #(NOTEL_MAX+1)
        lbcs    .Lnotel

        cmpa    #COM_REST
        lbeq    .Lrest
        cmpa    #COM_KEYOFF
        lbeq    .Lkeyoff
        cmpa    #COM_DRUM
        lbeq    .Ldrum
        cmpa    #COM_LEN
        lbeq    .Llen
        cmpa    #COM_VOL
        lbeq    .Lvol
        cmpa    #COM_INST
        lbeq    .Linst
        cmpa    #COM_PITCH
        lbeq    .Lpitch
        cmpa    #COM_FADE
        lbeq    .Lfade
        cmpa    #COM_RAW
        lbeq    .Lraw
        cmpa    #COM_JUMP
        lbeq    .Ljump
        cmpa    #COM_END
        lbeq    .Lend
        lbra    .Lnext_byte

; --- ノートオン（デフォルト音長） ---
.Lnote:
        ldb     ,s
        lbsr    save_u_ptr              ; A=note_id 保持
        lbsr    hw_key_off
        lbsr    hw_set_note
        lbsr    apply_vol_b
        lbsr    hw_key_on

        ldb     ,s
        leay    CH_LEN,pcr
        lda     b,y
        deca
        lbra    .Lset_wait

; --- 音長つきノートオン ---
.Lnotel:
        suba    #NOTEL_MIN              ; A = note_id
        pshs    a                       ; [0,s] = note_id, [1,s] = ch
        lda     ,u+                     ; A = frames
        deca
        pshs    a                       ; [0,s] = wait_frames, [1,s] = note_id, [2,s] = ch

        lda     1,s
        ldb     2,s
        lbsr    save_u_ptr
        lbsr    hw_key_off
        lbsr    hw_set_note
        lbsr    apply_vol_b
        lbsr    hw_key_on

        puls    a                       ; A = wait_frames
        leas    1,s                     ; note_id 破棄
        ldb     ,s
        lbra    .Lset_wait

; --- 休符 ---
.Lrest:
        lda     ,u+
        deca
        pshs    a                       ; [0,s] = frames, [1,s] = ch
        ldb     1,s
        lbsr    save_u_ptr
        lbsr    hw_key_off
        puls    a
        ldb     ,s
        lbra    .Lset_wait

.Lset_wait:
        leay    CH_WAIT,pcr
        sta     b,y
        puls    b,pc

; --- キーオフのみ ---
.Lkeyoff:
        ldb     ,s
        lbsr    hw_key_off
        lbra    .Lnext_byte

; --- ドラム（予約・1バイト消費） ---
.Ldrum:
        leau    1,u
        lbra    .Lnext_byte

; --- デフォルト音長 ---
.Llen:
        lda     ,u+
        ldb     ,s
        leay    CH_LEN,pcr
        sta     b,y
        lbra    .Lnext_byte

; --- 音量 ---
.Lvol:
        lda     ,u+
        ldb     ,s
        leay    CH_VOL,pcr
        sta     b,y
        lbsr    apply_vol_b
        lbra    .Lnext_byte

; --- 音色 ---
.Linst:
        lda     ,u+
        ldb     ,s
        leay    CH_INST,pcr
        sta     b,y
        lbsr    hw_set_inst
        lbsr    apply_vol_b
        lbra    .Lnext_byte

; --- ピッチ系（予約・1バイト消費） ---
.Lpitch:
        leau    1,u
        lbra    .Lnext_byte

; --- フェード開始 ---
.Lfade:
        lda     ,u+                     ; speed
        ldb     ,u+                     ; max_att
        lbsr    _snd_fade
        lbra    .Lnext_byte

; --- 生レジスタ書き込み (chip, reg, val) ---
.Lraw:
        lda     ,u+                     ; chip
        ldb     ,u+                     ; reg
        pshs    a,b                     ; [0,s]=chip, [1,s]=reg
        lda     ,u+                     ; val
        pshs    a                       ; [0,s]=val, [1,s]=chip, [2,s]=reg

        lda     1,s
        cmpa    #1
        lbhi    .Lraw_done
        lda     2,s                     ; A = reg
        ldb     ,s                      ; B = val
        lbsr    set_opn

.Lraw_done:
        leas    3,s
        lbra    .Lnext_byte

; --- 無条件ジャンプ（LE 16bit 相対オフセット） ---
.Ljump:
        ldb     ,u+
        lda     ,u+
        lbsr    resolve_addr_d          ; D(=A:B) 破壊して実アドレス化
        tfr     d,u
        lbra    .Lnext_byte

; --- トラック終端 ---
.Lend:
        leau    -1,u
        ldb     ,s
        lbsr    save_u_ptr
        leay    CH_ACTIVE,pcr
        clr     b,y
        lbsr    hw_key_off
        puls    b,pc

; =====================================================================
; U (seq_ptr) を CH_PTR[B*2] に保存
; 入力: U = seq_ptr, B = ch (0..MAX_CH-1) / 保持: A, B, U
; =====================================================================
save_u_ptr:
        pshs    a,b,y
        lslb
        leay    CH_PTR,pcr
        leay    b,y
        stu     ,y
        puls    a,b,y,pc

; =====================================================================
; チャンネル種別振り分け（B = 0..2: FM / B = 3..5: SSG）
; 入力: A = note_id（必要時）, B = ch (0..5) / 保持: B
; =====================================================================
hw_set_note:
        pshs    b
        cmpb    #FM_CH_COUNT
        bcc     .Lnote_ssg
        lbsr    fm_set_note_b
        puls    b,pc
.Lnote_ssg:
        subb    #FM_CH_COUNT
        lbsr    ssg_set_note_b
        puls    b,pc

apply_vol_b:
        pshs    b
        cmpb    #FM_CH_COUNT
        bcc     .Lvol_ssg
        lbsr    fm_apply_vol_b
        puls    b,pc
.Lvol_ssg:
        subb    #FM_CH_COUNT
        lbsr    ssg_apply_vol_b
        puls    b,pc

hw_set_inst:
        pshs    b
        cmpb    #FM_CH_COUNT
        bcc     .Linst_ssg
        lbsr    fm_apply_inst_b
.Linst_ssg:
        puls    b,pc

hw_key_on:
        pshs    b
        cmpb    #FM_CH_COUNT
        bcc     .Lkon_ssg
        lbsr    fm_key_on_b
        puls    b,pc
.Lkon_ssg:
        subb    #FM_CH_COUNT
        lbsr    ssg_key_on_b
        puls    b,pc

hw_key_off:
        pshs    b
        cmpb    #FM_CH_COUNT
        bcc     .Lkoff_ssg
        lbsr    fm_key_off_b
        puls    b,pc
.Lkoff_ssg:
        subb    #FM_CH_COUNT
        lbsr    ssg_key_off_b
        puls    b,pc

; =====================================================================
; FM 出力層（入力: B = 0..2 / 保持: B）
; ※ D (=A:B) を使う箇所は事前に A,B を退避し、B を壊さないようにする
; =====================================================================
get_fm_inst_ptr_b:
        ; 出力: X = 音色先頭アドレス / 保持: A, B, Y, U
        pshs    a,b,y
        leay    CH_INST,pcr
        lda     b,y
        cmpa    #INST_COUNT
        bcs     .Linst_ok
        lda     #(INST_COUNT - 1)
.Linst_ok:
        ldb     #FM_INST_SIZE
        mul                             ; D (=A:B) に inst * 25 -> A,B 破壊
        leax    fm_inst_table,pcr
        leax    d,x                     ; D を加算
        puls    a,b,y,pc                ; 元の A,B を復元

fm_apply_inst_b:
        ; 入力: B = FM ch (0..2) / 保持: B
        pshs    a,b,x,y,u

        lbsr    get_fm_inst_ptr_b       ; X = 音色先頭（A,B 保持）
        leay    INST_SLOT,pcr
        stb     ,y                      ; INST_SLOT = ch (0..2)

        ; 0xB0 + slot : ALG/FB
        lda     ,x+
        pshs    a                       ; [0,s] = alg_fb
        lda     INST_SLOT,pcr
        adda    #0xB0
        puls    b                       ; B = alg_fb
        lbsr    set_opn                 ; A = reg, B = val

        leay    INST_OP_IDX,pcr
        clr     ,y

.Lop_loop:
        lda     INST_SLOT,pcr
        lsla
        lsla
        adda    INST_OP_IDX,pcr
        pshs    x
        leax    fm_slot_op_ofs_table,pcr
        ldb     a,x
        puls    x
        stb     INST_OP_OFS,pcr

        ; +0: 0x30 + op_ofs (MUL/DT)
        lda     INST_OP_OFS,pcr
        adda    #0x30
        ldb     ,x+
        lbsr    set_opn

        ; +1: 0x40 + op_ofs (TL)
        lda     INST_OP_OFS,pcr
        adda    #0x40
        ldb     ,x+
        lbsr    set_opn

        ; +2: 0x50 + op_ofs (KS/AR)
        lda     INST_OP_OFS,pcr
        adda    #0x50
        ldb     ,x+
        lbsr    set_opn

        ; +3: 0x60 + op_ofs (DR)
        lda     INST_OP_OFS,pcr
        adda    #0x60
        ldb     ,x+
        lbsr    set_opn

        ; +4: 0x70 + op_ofs (SR)
        lda     INST_OP_OFS,pcr
        adda    #0x70
        ldb     ,x+
        lbsr    set_opn

        ; +5: 0x80 + op_ofs (SL/RR)
        lda     INST_OP_OFS,pcr
        adda    #0x80
        ldb     ,x+
        lbsr    set_opn

        inc     INST_OP_IDX,pcr
        lda     INST_OP_IDX,pcr
        cmpa    #4
        bcs     .Lop_loop

        puls    a,b,x,y,u,pc

; ヘルパ: X = 音色先頭, A = 音色内TLバイトオフセット, B = TLレジスタオフセット(0x00,0x04,0x08,0x0C)
write_op_tl_b:
        pshs    a,b,x
        pshs    b                       ; [0,s] = reg_ofs (0x00..0x0C)
        ldb     a,x                     ; B = 音色データの元TL値 (0..127)
        lda     VOL_ATT,pcr             ; A = 減衰加算値
        pshs    a                       ; [0,s] = VOL_ATT, [1,s] = reg_ofs
        tfr     b,a
        adda    ,s+                     ; A = base_tl + VOL_ATT
        cmpa    #0x7F
        bls     .Ltl_clamp_ok
        lda     #0x7F
.Ltl_clamp_ok:
        tfr     a,b                     ; B = 最終TL値
        puls    a                       ; A = reg_ofs
        adda    #0x40
        adda    VOL_SLOT,pcr            ; A = 0x40 + reg_ofs + slot
        lbsr    set_opn
        puls    a,b,x,pc

fm_apply_vol_b:
        ; 入力: B = FM ch (0..2) / 保持: B
        pshs    a,b,x,y,u

        stb     VOL_SLOT,pcr

        leax    CH_VOL,pcr
        lda     b,x
        anda    #0x0F
        suba    FADE_ATT,pcr
        bcc     .Lvol_pos
        clra
.Lvol_pos:
        eora    #0x0F
        anda    #0x0F
        lsla
        sta     VOL_ATT,pcr

        lbsr    get_fm_inst_ptr_b       ; X = 音色先頭（A,B 保持）
        lda     ,x
        anda    #0x07                   ; A = ALG (0..7)

        pshs    a
        lda     #20
        ldb     #0x0C
        lbsr    write_op_tl_b
        puls    a

        cmpa    #4
        bcs     .Lvol_done

        pshs    a
        lda     #14
        ldb     #0x08
        lbsr    write_op_tl_b
        puls    a

        cmpa    #5
        beq     .Lvol_op3
        cmpa    #6
        bne     .Lvol_chk_alg7
.Lvol_op3:
        pshs    a
        lda     #8
        ldb     #0x04
        lbsr    write_op_tl_b
        puls    a

.Lvol_chk_alg7:
        cmpa    #7
        bne     .Lvol_done

        pshs    a
        lda     #2
        ldb     #0x00
        lbsr    write_op_tl_b
        puls    a

.Lvol_done:
        puls    a,b,x,y,u,pc

; ワーク領域（.section .data に追加）
FM_TMP_CH:      .byte   0
FM_TMP_B1:      .byte   0
FM_TMP_B2:      .byte   0

; =====================================================================
; FM 音程設定（入力: A = note_id, B = fm_ch 0..2 / 保持: B）
; =====================================================================
fm_set_note_b:
        pshs    a,b,x,y

        stb     FM_TMP_CH,pcr           ; FM slot (0..2) を退避

        ; D = (00:note_id) * 2（A=上位, B=下位）
        tfr     a,b                     ; B = note_id
        clra                            ; D = 00:note_id
        aslb                            ; B <<= 1, C = bit7
        rola                            ; A = (A << 1) | C -> D = note_id * 2

        leax    key_table,pcr
        leax    d,x                     ; X = &key_table[note_id * 2]

        lda     ,x+                     ; テーブル1バイト目
        sta     FM_TMP_B2,pcr
        lda     ,x                      ; テーブル2バイト目
        sta     FM_TMP_B1,pcr

        ; 0xA4 + slot : Block / F-Num 上位（テーブルの並びに合わせて B1 / B2 を確認）
        lda     FM_TMP_CH,pcr
        adda    #0xA4
        ldb     FM_TMP_B2,pcr
        lbsr    set_opn

        ; 0xA0 + slot : F-Num 下位
        lda     FM_TMP_CH,pcr
        adda    #0xA0
        ldb     FM_TMP_B1,pcr
        lbsr    set_opn

        puls    a,b,x,y,pc

fm_key_on_b:
        ; 入力: B = FM ch (0..2) / 保持: B
        pshs    a,b
        tfr     b,a
        ora     #0xF0
        tfr     a,b
        lda     #0x28
        lbsr    set_opn
        puls    a,b,pc

fm_key_off_b:
        ; 入力: B = FM ch (0..2) / 保持: B
        pshs    a,b
        tfr     b,a
        tfr     a,b
        lda     #0x28
        lbsr    set_opn
        puls    a,b,pc

; =====================================================================
; SSG 出力層（入力: B = SSG ch 0..2 / 保持: B）
; =====================================================================
; =====================================================================
; SSG ミキサー確認用（毎回 R#7 へ出力して切り分け）
; =====================================================================
ssg_key_on_b:
        ; 入力: B = SSG ch (0..2) / 保持: B
        pshs    a,b,x
        leax    mixer_on_mask,pcr
        lda     b,x                     ; 0xFE, 0xFD, 0xFB
        leax    SSG_MIXER,pcr
        anda    ,x                      ; 該当トーンbitを 0（有効）にする
        sta     ,x
        tfr     a,b                     ; B = ミキサ値
        lda     #7                      ; A = レジスタ 7
        lbsr    set_opn
        puls    a,b,x,pc

; =====================================================================
; SSG 音量・キーオフ（入力: B = SSG ch 0..2 / 保持: B）
; ※ CH_VOL はドライバ全体の ch 0..5（FM 0..2, SSG 3..5）で保持
; =====================================================================
ssg_key_off_b:
        pshs    a,b
        tfr     b,a
        adda    #8                      ; R#8, R#9, R#10
        ldb     #0
        lbsr    set_opn
        puls    a,b,pc

ssg_apply_vol_b:
        pshs    a,b,x
        pshs    b                       ; [0,s] = ssg_ch (0..2)

        ; パート番号 (3..5) に変換して CH_VOL[3 + ssg_ch] を参照
        addb    #FM_CH_COUNT            ; B = 3..5
        leax    CH_VOL,pcr
        lda     b,x                     ; A = SSGパートの音量
        suba    FADE_ATT,pcr
        bcc     .Lssg_vol_ok
        clra
.Lssg_vol_ok:
        anda    #0x0F
        pshs    a                       ; [0,s] = 出力音量(0..15), [1,s] = ssg_ch(0..2)

        lda     1,s                     ; A = ssg_ch (0..2)
        adda    #8                      ; A = R#8..R#10
        puls    b                       ; B = 出力音量(0..15)
        lbsr    set_opn

        leas    1,s                     ; ssg_ch 破棄
        puls    a,b,x,pc

; ワーク領域（.section .data に追加）
SSG_TMP_CH:     .byte   0
SSG_TMP_FINE:   .byte   0
SSG_TMP_COARSE: .byte   0

; =====================================================================
; SSG 音程設定（入力: A = note_id, B = ssg_ch 0..2 / 保持: B）
; =====================================================================
; 入力: A = note_id (0..95), B = ssg_ch (0..2)
; 出力: B 保持
ssg_set_note_b:
        pshs    a,b,x,y

        stb     SSG_TMP_CH,pcr          ; SSG ch (0..2) を退避

        ; note_id (A) -> D = note_id * 2（A=上位, B=下位）
        clrb                            ; B = 0
        ; A が 0..127 前提なら D = A * 2 は lslb / rola ではなく、
        ; まず D = (0:A) を作って 1ビット左シフトする
        tfr     a,b                     ; 一旦 B に note_id
        clra                            ; D = 00:note_id (A=上位0, B=下位note_id)
        aslb                            ; B <<= 1, C = bit7
        rola                            ; A = (A << 1) | C -> D = note_id * 2

        leax    psg_period_lut,pcr
        leax    d,x                     ; X = &psg_period_lut[note_id * 2]

        lda     ,x+                     ; fine (1バイト目)
        sta     SSG_TMP_FINE,pcr
        lda     ,x                      ; coarse (2バイト目)
        anda    #0x0F
        sta     SSG_TMP_COARSE,pcr

        ; R#0 / R#2 / R#4 (fine)
        lda     SSG_TMP_CH,pcr
        lsla
        ldb     SSG_TMP_FINE,pcr
        lbsr    set_opn

        ; R#1 / R#3 / R#5 (coarse)
        lda     SSG_TMP_CH,pcr
        lsla
        inca
        ldb     SSG_TMP_COARSE,pcr
        lbsr    set_opn

        puls    a,b,x,y,pc


_hw_mute_all:
        pshs    a,b
        ldb     #0
.Lmute_fm:
        lbsr    fm_key_off_b
        incb
        cmpb    #FM_CH_COUNT
        bcs     .Lmute_fm

        lda     #8
        ldb     #0
        lbsr    set_opn
        lda     #9
        ldb     #0
        lbsr    set_opn
        lda     #10
        ldb     #0
        lbsr    set_opn
        puls    a,b,pc

WRTSSG:
        lbra    set_opn

; =====================================================================
; OPN レジスタ出力（ラッチ方式 / FM・SSG 共通）
; 入力: A = reg, B = val / 保持: A, B, X, Y, U
; =====================================================================
set_opn:
		bra	.Lopn_Skip

		pshs	a,b

.Lopn_loop:
		lda		#OPN_CMD_READ
		sta		OPN_COM
        OPN_WAIT
		ldb		OPN_DATA
		lda		#0
		sta		OPN_COM
        OPN_WAIT
		andb		#0x80
		bne		.Lopn_loop

		puls	a,b

.Lopn_Skip:

        pshs    a,b

        sta     OPN_DATA                ; レジスタ番号をデータ側へセット
        lda     #3 ;OPN_CMD_ADDR
        sta     OPN_COM                ; アドレスラッチ
        OPN_WAIT
        lda     #OPN_CMD_IDLE
        sta     OPN_COM
        OPN_WAIT

        stb     OPN_DATA                ; データ値をセット
        lda     #2 ;OPN_CMD_DATA
        sta     OPN_COM                ; データラッチ
        OPN_WAIT
        lda     #OPN_CMD_IDLE
        sta     OPN_COM
        OPN_WAIT
        puls    a,b,pc

; =====================================================================
; テーブル・音色データ・初期化テンプレート（6ch）
; =====================================================================
mixer_on_mask:
        .byte   0xFE, 0xFD, 0xFB

fm_slot_op_ofs_table:
        .byte   0x00, 0x08, 0x04, 0x0C
        .byte   0x01, 0x09, 0x05, 0x0D
        .byte   0x02, 0x0A, 0x06, 0x0E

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
        .word   0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0
        .byte   0, 0, 0, 0, 0, 0
        .byte   6, 6, 6, 6, 6, 6
        .byte   0, 0, 0, 0, 0, 0
        .byte   14, 14, 14, 14, 14, 14

        .byte   0xbf
        .byte   0
        .byte   1
        .byte   0
        .byte   0
        .byte   15

;        .word   0		; 上書きしてしまうので要らない
;        .byte   254	; 同上
work_init_end:



; =====================================================================
; set_opn 単体テストルーチン
; - 目的: OPN ($FD15 / $FD16) ラッチ・ビジー待ち経由で SSG R#0/R#1/R#7/R#8 に書けるか確認
; - 前提: 既存の set_opn, OPN_COM, OPN_DATA, OPN_CMD_* が定義済みであること
; =====================================================================

        .section .text
        .globl  _test_set_opn_ssg

; ---------------------------------------------------------------------
; テスト1: SSG ch.0 (R#0, R#1) に固定周期を書き、R#7/R#8 でトーン出力する
; ---------------------------------------------------------------------
_test_set_opn_ssg:
        pshs    a,b,x,y,u

        ; 1) R#0 (fine) = 0x55
        lda     #0
        ldb     #0x55
        lbsr    set_opn

        ; 2) R#1 (coarse) = 0x02
        lda     #1
        ldb     #0x02
        lbsr    set_opn

        ; 3) R#8 (ch.0 vol) = 12 (0x0C)
        lda     #8
        ldb     #12
        lbsr    set_opn

        ; 4) R#7 (mixer) = 0xBF (トーン有効側に合わせて調整)
        lda     #7
        ldb     #0xB8
        lbsr    set_opn

        puls    a,b,x,y,u,pc

; ---------------------------------------------------------------------
; テスト2: 短いウェイトを挟んで R#0 / R#1 を連続更新する
; （1回目の書き込みが消える・無視される場合の切り分け用）
; ---------------------------------------------------------------------
        .globl  _test_set_opn_rapid
_test_set_opn_rapid:
        pshs    a,b,x,y,u

        ldb     #4
.Lrapid_loop:
        pshs    b                       ; カウンタ退避（set_opn内でBを使う場合の保険）

        lda     #0
        ldb     #0x30
        lbsr    set_opn

        lda     #1
        ldb     #0x01
        lbsr    set_opn

        ; 適当な待ちループ（実機/エミュレータの速度に合わせて調整）
        ldx     #0x4000
.Ldelay1:
        leax    -1,x
        bne     .Ldelay1

        lda     #0
        ldb     #0x80
        lbsr    set_opn

        lda     #1
        ldb     #0x03
        lbsr    set_opn

        ldx     #0x4000
.Ldelay2:
        leax    -1,x
        bne     .Ldelay2

        puls    b
        decb
        bne     .Lrapid_loop

        ; テスト終了後に ch.0 音量0
        lda     #8
        ldb     #0
        lbsr    set_opn

        puls    a,b,x,y,u,pc
