/* snddrv68.s - X68000 OPM 8ch アセンブラ試作 */
    .text
    .even

    .equ OPM_ADDR, 0xE90001
    .equ OPM_DATA, 0xE90003
    .equ NUM_CH,   8

    .equ NOTE_MAX,   0x5F
    .equ NOTEL_MIN,  0x60
    .equ NOTEL_MAX,  0xBF
    .equ COM_REST,   0xC0
    .equ COM_KEYOFF, 0xC1
    .equ COM_LEN,    0xC3
    .equ COM_INST,   0xC4
    .equ COM_VOL,    0xC5
    .equ COM_JUMP,   0xFE
    .equ COM_END,    0xFF

    .global snd_init_rel
    .global snd_stop
    .global snd_update

    .include "key68.inc"
    .include "tone.inc"

op_slot_tbl:
    .byte   0, 2, 1, 3
    .even

/* void snd_init_rel(const uint8_t *song_data) -> 4(sp) */
snd_init_rel:
    movem.l %d2-%d4/%a2-%a3, -(%sp)

    movea.l 24(%sp), %a0        /* 5*4 + 4 = 24(%sp) */
    move.l  %a0, song_base

    /* 全チャンネル状態を初期化 */
    moveq.l #0, %d2
.init_ch_loop:
    lea     ch_active, %a0
    clr.b   0(%a0,%d2.w)
    lea     ch_wait, %a0
    clr.b   0(%a0,%d2.w)
    lea     ch_len, %a0
    move.b  #6, 0(%a0,%d2.w)
    lea     ch_inst, %a0
    clr.b   0(%a0,%d2.w)
    lea     ch_op_mask, %a0
    move.b  #0x78, 0(%a0,%d2.w)

    lea     ch_ptr, %a0
    move.w  %d2, %d0
    lsl.w   #2, %d0
    clr.l   0(%a0,%d0.w)

    addq.w  #1, %d2
    cmpi.w  #NUM_CH, %d2
    bcs     .init_ch_loop

    /* 全chキーオフ (reg 0x08, data = ch 0..7) */
    moveq.l #0, %d2
.mute_all_loop:
    move.b  #0x08, %d0
    move.b  %d2, %d1
    bsr     set_fm
    addq.w  #1, %d2
    cmpi.w  #NUM_CH, %d2
    bcs     .mute_all_loop

    /* 全chにデフォルト音色0を適用 */
    moveq.l #0, %d2
.init_tone_loop:
    move.w  %d2, %d0
    moveq.l #0, %d1             /* inst_id = 0 */
    bsr     opm_apply_inst_ch
    addq.w  #1, %d2
    cmpi.w  #NUM_CH, %d2
    bcs     .init_tone_loop

    /* 曲ヘッダ解析: [track_count:1B] [seq_addr_le:2B * track_count] */
    movea.l song_base, %a0
    moveq.l #0, %d0
    move.b  (%a0)+, %d0         /* track_count */
    beq     .init_done
    cmpi.w  #NUM_CH, %d0
    bls     .trk_cnt_ok
    moveq.l #NUM_CH, %d0
.trk_cnt_ok:
    move.w  %d0, %d3             /* %d3 = 有効トラック数 */
    moveq.l #0, %d2             /* %d2 = ch index (0..d3-1) */

.trk_setup_loop:
    moveq.l #0, %d1
    move.b  1(%a0), %d1
    lsl.w   #8, %d1
    or.b    (%a0), %d1
    addq.l  #2, %a0

    movea.l song_base, %a1
    adda.l  %d1, %a1

    lea     ch_ptr, %a2
    move.w  %d2, %d0
    lsl.w   #2, %d0
    move.l  %a1, 0(%a2,%d0.w)

    lea     ch_active, %a2
    move.b  #1, 0(%a2,%d2.w)

    addq.w  #1, %d2
    cmp.w   %d3, %d2
    bcs     .trk_setup_loop

.init_done:
    movem.l (%sp)+, %d2-%d4/%a2-%a3
    rts

/* void snd_stop(void) */
snd_stop:
    move.l  %d2, -(%sp)
    lea     ch_active, %a0
    moveq.l #0, %d2
.stop_loop:
    clr.b   0(%a0,%d2.w)
    move.w  %d2, %d0
    bsr     hw_mute_ch
    addq.w  #1, %d2
    cmpi.w  #NUM_CH, %d2
    bcs     .stop_loop
    move.l  (%sp)+, %d2
    rts

/* 入力: d0.b = ch (0..7) */
hw_mute_ch:
    andi.w  #0x0007, %d0
    move.b  %d0, %d1            /* slot=0, ch=d0 -> key-off */
    move.b  #0x08, %d0
    bra     set_fm

/* d0.b = reg, d1.b = data (d0-d1 / a0 破壊想定) */
set_fm:
        lea     0xE90001, %a0           | %a0 = OPM_ADDR, 2(%a0) = OPM_DATA

1:
        tst.b   2(%a0)                  | 前の処理のBUSY解除待ち (bit7=BUSY)
        bmi.s   1b                      | Nフラグ=1 (BUSY中) なら 1: へ戻る

        move.b  %d0, (%a0)              | レジスタ番号(アドレス)書き込み
        tst.b   2(%a0)                  | X68030等 高速機向け：アドレス後の遅延

        move.b  %d1, 2(%a0)             | データ書き込み

        | データ書き込み直後にBUSYフラグが立つまでのタイムラグ吸収 (高速機対策)
        tst.b   2(%a0)                  | ダミーリード1回目
        tst.b   2(%a0)                  | ダミーリード2回目

2:
        tst.b   2(%a0)                  | 書き込み完了(BUSY解除)待ち
        bmi.s   2b                      | Nフラグ=1 なら 2: へ戻る

        rts

/* 入力: d0.b = ch (0..7), d1.b = inst_id */
opm_apply_inst_ch:
    movem.l %d2-%d5/%a0-%a3, -(%sp)

    moveq.l #0, %d5
    move.b  %d0, %d5
    andi.w  #0x0007, %d5         /* %d5 = ch (0..7) */

    moveq.l #0, %d0
    move.b  %d1, %d0             /* %d0 = inst_id */

    /* 音色変更中に鳴らないよう対象chをキーオフ */
    move.l  %d0, -(%sp)
    move.b  #0x08, %d0
    move.b  %d5, %d1
    bsr     set_fm
    move.l  (%sp)+, %d0

    andi.l  #0x000000FF, %d0
    cmpi.w  #OPM_INST_COUNT, %d0
    bcs     .inst_ok
    moveq.l #0, %d0
.inst_ok:
    mulu.w  #OPM_INST_SIZE, %d0
    lea     tone_table, %a3
    adda.l  %d0, %a3             /* %a3 = tone_table[inst_id] */

    lea     op_slot_tbl, %a1
    moveq.l #0, %d2              /* %d2 = op loop (0..3) */

.op_loop:
    moveq.l #0, %d3
    move.b  (%a1)+, %d3
    lsl.w   #3, %d3              /* op_slot * 8 */
    add.w   %d5, %d3             /* + ch (0..7) */

    move.w  %d2, %d4
    mulu.w  #11, %d4
    lea     0(%a3,%d4.w), %a2    /* %a2 = オペレータ先頭 */

    movem.w %d2/%d5, -(%sp)
    move.l  %a1, -(%sp)

    /* 0x40 + slot : DT1<<4 | MUL */
    move.b  8(%a2), %d1
    lsl.b   #4, %d1
    move.b  7(%a2), %d0
    andi.b  #0x0F, %d0
    or.b    %d1, %d0
    move.b  %d0, %d1
    move.b  #0x40, %d0
    add.b   %d3, %d0
    bsr     set_fm

    /* 0x60 + slot : OL */
    move.b  5(%a2), %d1
    andi.b  #0x7F, %d1
    move.b  #0x60, %d0
    add.b   %d3, %d0
    bsr     set_fm

    /* 0x80 + slot : KS<<6 | AR */
    move.b  6(%a2), %d1
    lsl.b   #6, %d1
    move.b  0(%a2), %d0
    andi.b  #0x1F, %d0
    or.b    %d1, %d0
    move.b  %d0, %d1
    move.b  #0x80, %d0
    add.b   %d3, %d0
    bsr     set_fm

    /* 0xA0 + slot : AME<<7 | DR */
    move.b  10(%a2), %d1
    lsl.b   #7, %d1
    move.b  1(%a2), %d0
    andi.b  #0x1F, %d0
    or.b    %d1, %d0
    move.b  %d0, %d1
    move.b  #0xA0, %d0
    add.b   %d3, %d0
    bsr     set_fm

    /* 0xC0 + slot : DT2<<6 | SR */
    move.b  9(%a2), %d1
    lsl.b   #6, %d1
    move.b  2(%a2), %d0
    andi.b  #0x1F, %d0
    or.b    %d1, %d0
    move.b  %d0, %d1
    move.b  #0xC0, %d0
    add.b   %d3, %d0
    bsr     set_fm

    /* 0xE0 + slot : SL<<4 | RR */
    move.b  4(%a2), %d1
    lsl.b   #4, %d1
    move.b  3(%a2), %d0
    andi.b  #0x0F, %d0
    or.b    %d1, %d0
    move.b  %d0, %d1
    move.b  #0xE0, %d0
    add.b   %d3, %d0
    bsr     set_fm

    movea.l (%sp)+, %a1
    movem.w (%sp)+, %d2/%d5

    addq.w  #1, %d2
    cmpi.w  #4, %d2
    bcs     .op_loop

    /* 0x20 + ch */
    move.b  45(%a3), %d1
    lsl.b   #3, %d1
    andi.b  #0x38, %d1
    move.b  44(%a3), %d0
    andi.b  #0x07, %d0
    or.b    %d0, %d1
    ori.b   #0xC0, %d1
    move.b  #0x20, %d0
    add.b   %d5, %d0
    bsr     set_fm

    move.b  46(%a3), %d0
    andi.b  #0x0F, %d0
    lsl.b   #3, %d0
    bne     .save_mask
    move.b  #0x78, %d0
.save_mask:
    lea     ch_op_mask, %a0
    move.b  %d0, 0(%a0,%d5.w)

    movem.l (%sp)+, %d2-%d5/%a0-%a3
    rts

/* 入力: d0.b = ch (0..7), d1.b = note_id */
opm_key_on_ch:
    movem.l %d2-%d3/%a0, -(%sp)

    moveq.l #0, %d2
    move.b  %d0, %d2
    andi.w  #0x0007, %d2         /* %d2 = ch (0..7) */

    moveq.l #0, %d3
    move.b  %d1, %d3             /* %d3 = note_id */

    /* key off */
    move.b  #0x08, %d0
    move.b  %d2, %d1
    bsr     set_fm

    /* KC (0x28 + ch) */
    lea     key_table, %a0
    move.b  0(%a0,%d3.w), %d1
    move.b  #0x28, %d0
    add.b   %d2, %d0
    bsr     set_fm

    /* KF (0x30 + ch) */
    move.b  #0x30, %d0
    add.b   %d2, %d0
    moveq.l #0, %d1
    bsr     set_fm

    /* key on (mask | ch) */
    lea     ch_op_mask, %a0
    move.b  0(%a0,%d2.w), %d1
    or.b    %d2, %d1
    move.b  #0x08, %d0
    bsr     set_fm

    movem.l (%sp)+, %d2-%d3/%a0
    rts

/* void snd_update(void) */
snd_update:
    movem.l %d2-%d7/%a2-%a6, -(%sp)
    moveq.l #0, %d7              /* %d7 = current ch (0..7) */

.ch_loop:
    lea     ch_active, %a2
    tst.b   0(%a2,%d7.w)
    beq     .next_ch

    lea     ch_wait, %a2
    tst.b   0(%a2,%d7.w)
    beq     .decode
    subq.b  #1, 0(%a2,%d7.w)
    bra     .next_ch

.decode:
    lea     ch_ptr, %a2
    move.w  %d7, %d0
    lsl.w   #2, %d0
    movea.l 0(%a2,%d0.w), %a0

.loop:
    moveq.l #0, %d0
    move.b  (%a0)+, %d0

    cmpi.b  #NOTE_MAX, %d0
    bhi     .check_notel

    /* 0x00..0x5F: ノートオン */
    move.w  %d7, %d1
    lsl.w   #2, %d1
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d1.w)

    move.b  %d0, %d1             /* note_id */
    move.b  %d7, %d0             /* ch */
    bsr     opm_key_on_ch

    lea     ch_len, %a3
    move.b  0(%a3,%d7.w), %d0
    beq     .zero_wait_note
    subq.b  #1, %d0
.zero_wait_note:
    lea     ch_wait, %a3
    move.b  %d0, 0(%a3,%d7.w)
    bra     .next_ch

.check_notel:
    cmpi.b  #NOTEL_MAX, %d0
    bhi     .check_cmd
    subi.b  #NOTEL_MIN, %d0      /* %d0 = note_id */
    moveq.l #0, %d1
    move.b  (%a0)+, %d1         /* frames */

    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)

    move.l  %d1, -(%sp)
    move.b  %d0, %d1             /* note_id */
    move.b  %d7, %d0             /* ch */
    bsr     opm_key_on_ch
    move.l  (%sp)+, %d1

    tst.b   %d1
    beq     .zero_wait_notel
    subq.b  #1, %d1
.zero_wait_notel:
    lea     ch_wait, %a3
    move.b  %d1, 0(%a3,%d7.w)
    bra     .next_ch

.check_cmd:
    cmpi.b  #COM_REST, %d0
    beq     .do_rest
    cmpi.b  #COM_KEYOFF, %d0
    beq     .do_keyoff
    cmpi.b  #COM_LEN, %d0
    beq     .do_len
    cmpi.b  #COM_INST, %d0
    beq     .do_inst
    cmpi.b  #COM_VOL, %d0
    beq     .do_vol
    cmpi.b  #COM_JUMP, %d0
    beq     .do_jump
    cmpi.b  #COM_END, %d0
    beq     .do_end
    bra     .loop

.do_rest:
    moveq.l #0, %d1
    move.b  (%a0)+, %d1
    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)

    move.l  %d1, -(%sp)
    move.b  %d7, %d0
    bsr     hw_mute_ch
    move.l  (%sp)+, %d1

    cmpi.b  #1, %d1
    bls     .rest_wait_zero
    subq.b  #1, %d1
    bra     .set_wait_and_next
.rest_wait_zero:
    moveq.l #0, %d1
.set_wait_and_next:
    lea     ch_wait, %a3
    move.b  %d1, 0(%a3,%d7.w)
    bra     .next_ch

.do_keyoff:
    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)

    move.b  %d7, %d0
    bsr     hw_mute_ch

    lea     ch_ptr, %a3
    movea.l 0(%a3,%d2.w), %a0
    bra     .loop

.do_len:
    lea     ch_len, %a3
    move.b  (%a0)+, 0(%a3,%d7.w)
    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)
    bra     .loop

.do_inst:
    moveq.l #0, %d1
    move.b  (%a0)+, %d1         /* inst_id */
    lea     ch_inst, %a3
    move.b  %d1, 0(%a3,%d7.w)

    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)

    move.b  %d7, %d0             /* ch */
    bsr     opm_apply_inst_ch

    lea     ch_ptr, %a3
    movea.l 0(%a3,%d2.w), %a0
    bra     .loop

.do_vol:
    addq.l  #1, %a0
    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)
    bra     .loop

.do_jump:
    moveq.l #0, %d1
    move.b  1(%a0), %d1
    lsl.w   #8, %d1
    or.b    (%a0), %d1
    movea.l song_base, %a0
    adda.l  %d1, %a0

    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)
    bra     .loop

.do_end:
    subq.l  #1, %a0
    move.w  %d7, %d2
    lsl.w   #2, %d2
    lea     ch_ptr, %a3
    move.l  %a0, 0(%a3,%d2.w)

    lea     ch_active, %a3
    clr.b   0(%a3,%d7.w)

    move.b  %d7, %d0
    bsr     hw_mute_ch
    bra     .next_ch

.next_ch:
    addq.w  #1, %d7
    cmpi.w  #NUM_CH, %d7
    bcs     .ch_loop

    movem.l (%sp)+, %d2-%d7/%a2-%a6
    rts

    .data
    .even
song_base:   .long 0
ch_ptr:      .long 0, 0, 0, 0, 0, 0, 0, 0
ch_active:   .byte 0, 0, 0, 0, 0, 0, 0, 0
ch_wait:     .byte 0, 0, 0, 0, 0, 0, 0, 0
ch_len:      .byte 6, 6, 6, 6, 6, 6, 6, 6
ch_inst:     .byte 0, 0, 0, 0, 0, 0, 0, 0
ch_op_mask:  .byte 0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78, 0x78
    .even
