; =====================================================================
; PC-98版準拠 FM 音色配列（1音色 25バイト × INST_COUNT）
; バイトレイアウト（1音色 25B）:
;   +0        : alg_fb
;   +1..+6    : OP1 (mul_dt, tl, ks_ar, dr, sr, sl_rr)  -> TL は +2
;   +7..+12   : OP3 (mul_dt, tl, ks_ar, dr, sr, sl_rr)  -> TL は +8
;   +13..+18  : OP2 (mul_dt, tl, ks_ar, dr, sr, sl_rr)  -> TL は +14
;   +19..+24  : OP4 (mul_dt, tl, ks_ar, dr, sr, sl_rr)  -> TL は +20
; =====================================================================
        .equ    FM_INST_SIZE,   25

fm_inst_table:
        ; @0 : PSG（矩形波）寄せ（ALG=4, FB=2 -> 0x14）
        .byte   0x14
        .byte   0x01, 34,  0x1F, 0, 0, 0x0E    ; OP1
        .byte   0x01, 127, 0x1F, 0, 0, 0x0E    ; OP3
        .byte   0x01, 16,  0x1F, 0, 0, 0x0E    ; OP2
        .byte   0x01, 127, 0x1F, 0, 0, 0x0E    ; OP4

        ; @1 : 基準音色（ALG=4, FB=0 -> 0x04）
        .byte   0x04
        .byte   0x01, 0x20, 0x1F, 0x05, 0x00, 0x17  ; OP1
        .byte   0x01, 0x20, 0x1F, 0x05, 0x00, 0x17  ; OP3
        .byte   0x01, 0x18, 0x1F, 0x05, 0x00, 0x17  ; OP2
        .byte   0x01, 0x00, 0x1F, 0x05, 0x00, 0x17  ; OP4

        ; @2 : ベース寄りテスト用（ALG=0, FB=0 -> 0x00）
        .byte   0x00
        .byte   0x01, 0x28, 0x1F, 0x08, 0x02, 0x26  ; OP1
        .byte   0x01, 0x20, 0x1F, 0x06, 0x02, 0x26  ; OP3
        .byte   0x01, 0x20, 0x1F, 0x06, 0x02, 0x26  ; OP2
        .byte   0x01, 0x02, 0x1F, 0x04, 0x02, 0x16  ; OP4
