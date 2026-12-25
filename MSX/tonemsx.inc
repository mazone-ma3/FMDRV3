; =====================================================================
; PSG似 FMユーザー音色テーブル（各8バイト：R#00..R#07）
; =====================================================================
_opll_tone_psg_like:
        ; @0 既定：素直なPSGトーン風（変調控えめ・立ち上がり速め）
        .byte   0x21, 0x21, 0x34, 0x00, 0xF2, 0xF1, 0x17, 0x18

_opll_user_tone_ptrs:
        .short  tone_psg_square_like
        .short  tone_psg_pluck
        .short  tone_psg_bass

; @16: 少し倍音を足した矩形波・リード風
tone_psg_square_like:
        .byte   0x21, 0x21, 0x26, 0x00, 0xF3, 0xF1, 0x16, 0x17

; @17: 歯切れの良いPSGプラック／アルペジオ風
tone_psg_pluck:
        .byte   0x02, 0x01, 0x22, 0x00, 0xF5, 0xF2, 0x28, 0x29

; @18: 低音域向けの太めPSGベース風
tone_psg_bass:
        .byte   0x01, 0x01, 0x20, 0x01, 0xF2, 0xF1, 0x17, 0x18
