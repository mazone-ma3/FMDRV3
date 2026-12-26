; =====================================================================
; 音量感調整済み PSG風 FMユーザー音色テーブル（各8バイト：R#00..R#07）
; =====================================================================
_opll_tone_psg_like:
        ; @0 既定（パターンA：標準PSG風・バランス重視）
        .byte   0x21, 0x21, 0x24-0x04*3, 0x00, 0xF2, 0xF0, 0x16, 0x17

_opll_user_tone_ptrs:
        .short  tone_psg_loud_mod
        .short  tone_psg_half_wave
        .short  tone_psg_pluck_bright

; @16（パターンB：音量感アップ・微変調）
tone_psg_loud_mod:
        .byte   0x21, 0x21, 0x1C, 0x00, 0xF2, 0xF0, 0x06, 0x07

; @17（パターンC：半波整流 WF=1 で輪郭強調）
tone_psg_half_wave:
        .byte   0x21, 0x21, 0x20, 0x10, 0xF3, 0xF0, 0x06, 0x07

; @18（パターンD：短音・アルペジオ向け）
tone_psg_pluck_bright:
        .byte   0x22, 0x21, 0x1E, 0x00, 0xF4, 0xF0, 0x28, 0x18
