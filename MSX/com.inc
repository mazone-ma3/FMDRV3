        ; 音階定数
        .equ    NOTE_C1,    0x00
        .equ    NOTE_C1P,   0x01
        .equ    NOTE_D1,    0x02
        .equ    NOTE_D1P,   0x03
        .equ    NOTE_E1,    0x04
        .equ    NOTE_F1,    0x05
        .equ    NOTE_F1P,   0x06
        .equ    NOTE_G1,    0x07
        .equ    NOTE_G1P,   0x08
        .equ    NOTE_A1,    0x09
        .equ    NOTE_A1P,   0x0a
        .equ    NOTE_B1,    0x0b

        .equ    NOTE_C2,    0x0c
        .equ    NOTE_C2P,   0x0d
        .equ    NOTE_D2,    0x0e
        .equ    NOTE_D2P,   0x0f
        .equ    NOTE_E2,    0x10
        .equ    NOTE_F2,    0x11
        .equ    NOTE_F2P,   0x12
        .equ    NOTE_G2,    0x13
        .equ    NOTE_G2P,   0x14
        .equ    NOTE_A2,    0x15
        .equ    NOTE_A2P,   0x16
        .equ    NOTE_B2,    0x17

        .equ    NOTE_C3,    0x18
        .equ    NOTE_C3P,   0x19
        .equ    NOTE_D3,    0x1a
        .equ    NOTE_D3P,   0x1b
        .equ    NOTE_E3,    0x1c
        .equ    NOTE_F3,    0x1d
        .equ    NOTE_F3P,   0x1e
        .equ    NOTE_G3,    0x1f
        .equ    NOTE_G3P,   0x20
        .equ    NOTE_A3,    0x21
        .equ    NOTE_A3P,   0x22
        .equ    NOTE_B3,    0x23

        .equ    NOTE_C4,    0x24
        .equ    NOTE_C4P,   0x25
        .equ    NOTE_D4,    0x26
        .equ    NOTE_D4P,   0x27
        .equ    NOTE_E4,    0x28
        .equ    NOTE_F4,    0x29
        .equ    NOTE_F4P,   0x2a
        .equ    NOTE_G4,    0x2b
        .equ    NOTE_G4P,   0x2c
        .equ    NOTE_A4,    0x2d
        .equ    NOTE_A4P,   0x2e
        .equ    NOTE_B4,    0x2f

        .equ    NOTE_C5,    0x30
        .equ    NOTE_C5P,   0x31
        .equ    NOTE_D5,    0x32
        .equ    NOTE_D5P,   0x33
        .equ    NOTE_E5,    0x34
        .equ    NOTE_F5,    0x35
        .equ    NOTE_F5P,   0x36
        .equ    NOTE_G5,    0x37
        .equ    NOTE_G5P,   0x38
        .equ    NOTE_A5,    0x39
        .equ    NOTE_A5P,   0x3a
        .equ    NOTE_B5,    0x3b

        .equ    NOTE_C6,    0x3c
        .equ    NOTE_C6P,   0x3d
        .equ    NOTE_D6,    0x3e
        .equ    NOTE_D6P,   0x3f
        .equ    NOTE_E6,    0x40
        .equ    NOTE_F6,    0x41
        .equ    NOTE_F6P,   0x42
        .equ    NOTE_G6,    0x43
        .equ    NOTE_G6P,   0x44
        .equ    NOTE_A6,    0x45
        .equ    NOTE_A6P,   0x46
        .equ    NOTE_B6,    0x47

        .equ    NOTE_C7,    0x48
        .equ    NOTE_C7P,   0x49
        .equ    NOTE_D7,    0x4a
        .equ    NOTE_D7P,   0x4b
        .equ    NOTE_E7,    0x4c
        .equ    NOTE_F7,    0x4d
        .equ    NOTE_F7P,   0x4e
        .equ    NOTE_G7,    0x4f
        .equ    NOTE_G7P,   0x50
        .equ    NOTE_A7,    0x51
        .equ    NOTE_A7P,   0x52
        .equ    NOTE_B7,    0x53

        .equ    NOTE_C8,    0x54
        .equ    NOTE_C8P,   0x55
        .equ    NOTE_D8,    0x56
        .equ    NOTE_D8P,   0x57
        .equ    NOTE_E8,    0x58
        .equ    NOTE_F8,    0x59
        .equ    NOTE_F8P,   0x5a
        .equ    NOTE_G8,    0x5b
        .equ    NOTE_G8P,   0x5c
        .equ    NOTE_A8,    0x5d
        .equ    NOTE_A8P,   0x5e
        .equ    NOTE_B8,    0x5f

        .equ    NOTEL_C1,   0x60
        .equ    NOTEL_C1P,  0x61
        .equ    NOTEL_D1,   0x62
        .equ    NOTEL_D1P,  0x63
        .equ    NOTEL_E1,   0x64
        .equ    NOTEL_F1,   0x65
        .equ    NOTEL_F1P,  0x66
        .equ    NOTEL_G1,   0x67
        .equ    NOTEL_G1P,  0x68
        .equ    NOTEL_A1,   0x69
        .equ    NOTEL_A1P,  0x6a
        .equ    NOTEL_B1,   0x6b

        .equ    NOTEL_C2,   0x6c
        .equ    NOTEL_C2P,  0x6d
        .equ    NOTEL_D2,   0x6e
        .equ    NOTEL_D2P,  0x6f
        .equ    NOTEL_E2,   0x70
        .equ    NOTEL_F2,   0x71
        .equ    NOTEL_F2P,  0x72
        .equ    NOTEL_G2,   0x73
        .equ    NOTEL_G2P,  0x74
        .equ    NOTEL_A2,   0x75
        .equ    NOTEL_A2P,  0x76
        .equ    NOTEL_B2,   0x77

        .equ    NOTEL_C3,   0x78
        .equ    NOTEL_C3P,  0x79
        .equ    NOTEL_D3,   0x7a
        .equ    NOTEL_D3P,  0x7b
        .equ    NOTEL_E3,   0x7c
        .equ    NOTEL_F3,   0x7d
        .equ    NOTEL_F3P,  0x7e
        .equ    NOTEL_G3,   0x7f
        .equ    NOTEL_G3P,  0x80
        .equ    NOTEL_A3,   0x81
        .equ    NOTEL_A3P,  0x82
        .equ    NOTEL_B3,   0x83

        .equ    NOTEL_C4,   0x84
        .equ    NOTEL_C4P,  0x85
        .equ    NOTEL_D4,   0x86
        .equ    NOTEL_D4P,  0x87
        .equ    NOTEL_E4,   0x88
        .equ    NOTEL_F4,   0x89
        .equ    NOTEL_F4P,  0x8a
        .equ    NOTEL_G4,   0x8b
        .equ    NOTEL_G4P,  0x8c
        .equ    NOTEL_A4,   0x8d
        .equ    NOTEL_A4P,  0x8e
        .equ    NOTEL_B4,   0x8f

        .equ    NOTEL_C5,   0x90
        .equ    NOTEL_C5P,  0x91
        .equ    NOTEL_D5,   0x92
        .equ    NOTEL_D5P,  0x93
        .equ    NOTEL_E5,   0x94
        .equ    NOTEL_F5,   0x95
        .equ    NOTEL_F5P,  0x96
        .equ    NOTEL_G5,   0x97
        .equ    NOTEL_G5P,  0x98
        .equ    NOTEL_A5,   0x99
        .equ    NOTEL_A5P,  0x9a
        .equ    NOTEL_B5,   0x9b

        .equ    NOTEL_C6,   0x9c
        .equ    NOTEL_C6P,  0x9d
        .equ    NOTEL_D6,   0x9e
        .equ    NOTEL_D6P,  0x9f
        .equ    NOTEL_E6,   0xa0
        .equ    NOTEL_F6,   0xa1
        .equ    NOTEL_F6P,  0xa2
        .equ    NOTEL_G6,   0xa3
        .equ    NOTEL_G6P,  0xa4
        .equ    NOTEL_A6,   0xa5
        .equ    NOTEL_A6P,  0xa6
        .equ    NOTEL_B6,   0xa7

        .equ    NOTEL_C7,   0xa8
        .equ    NOTEL_C7P,  0xa9
        .equ    NOTEL_D7,   0xaa
        .equ    NOTEL_D7P,  0xab
        .equ    NOTEL_E7,   0xac
        .equ    NOTEL_F7,   0xad
        .equ    NOTEL_F7P,  0xae
        .equ    NOTEL_G7,   0xaf
        .equ    NOTEL_G7P,  0xb0
        .equ    NOTEL_A7,   0xb1
        .equ    NOTEL_A7P,  0xb2
        .equ    NOTEL_B7,   0xb3

        .equ    NOTEL_C8,   0xb4
        .equ    NOTEL_C8P,  0xb5
        .equ    NOTEL_D8,   0xb6
        .equ    NOTEL_D8P,  0xb7
        .equ    NOTEL_E8,   0xb8
        .equ    NOTEL_F8,   0xb9
        .equ    NOTEL_F8P,  0xba
        .equ    NOTEL_G8,   0xbb
        .equ    NOTEL_G8P,  0xbc
        .equ    NOTEL_A8,   0xbd
        .equ    NOTEL_A8P,  0xbe
        .equ    NOTEL_B8,   0xbf

        .equ    NOTE_OFFSET,3

        .equ    NOTE_MIN,   0x00
        .equ    NOTE_MAX,   0x5f
        .equ    NOTEL_MIN,  0x60
        .equ    NOTEL_MAX,  0xbf

        .equ    COM_REST,   0xC0

        .equ    COM_KEYOFF, 0xC1
        .equ    COM_LEN,    0xC3
        .equ    COM_INST,   0xC4
        .equ    COM_VOL,    0xC5
        .equ    COM_FADE,   0xC7
        .equ    COM_RAW,    0xC8
        .equ    COM_JUMP,   0xfe
        .equ    COM_END,    0xff

; --- シーケンス記述用マクロ ---
.macro cmd_len frames
        .byte   COM_LEN, \frames
.endm

.macro cmd_inst inst
        .byte   COM_INST, \inst
.endm

.macro cmd_vol vol
        .byte   COM_VOL, \vol
.endm

.macro cmd_fade speed, max_att
        .byte   COM_FADE, \speed, \max_att
.endm

.macro cmd_raw chip, reg, val
        .byte   COM_RAW, \chip, \reg, \val
.endm

.macro cmd_rest, frames
        .byte   COM_REST, \frames
.endm

.macro cmd_keyoff
        .byte   COM_KEYOFF
.endm

.macro cmd_jump addr
        .byte   COM_JUMP
        .short  \addr
.endm

.macro cmd_end
        .byte   COM_END
.endm
