#include <stdint.h>

#define FM_CH_COUNT     6u
#define MAX_CH          6u

#define NOTE_MIN        0x00u
#define NOTE_MAX        0x5Fu
#define NOTEL_MIN       0x60u
#define NOTEL_MAX       0xBFu

#define COM_REST        0xC0u
#define COM_KEYOFF      0xC1u
#define COM_DRUM        0xC2u
#define COM_LEN         0xC3u
#define COM_INST        0xC4u
#define COM_VOL         0xC5u
#define COM_PITCH       0xC6u
#define COM_FADE        0xC7u
#define COM_RAW         0xC8u
#define COM_JUMP        0xFEu
#define COM_END         0xFFu

#define PORT_FM0_ADDR   0x04D8u
#define PORT_FM0_DATA   0x04DAu
#define PORT_FM1_ADDR   0x04DCu
#define PORT_FM1_DATA   0x04DEu
#define PORT_FM_STAT    0x04D8u
#define PORT_WAIT_06C   0x006Cu

#define WAIT_ADDR_CNT   2u
#define WAIT_DATA_CNT   6u

#define FM_INST_BYTES   25u
#define FM_INST_COUNT   3u

#ifndef NOTE_OFFSET
#define NOTE_OFFSET     0
#endif

static const uint8_t fm_ch_bank[FM_CH_COUNT] = {
    0u, 0u, 0u, 1u, 1u, 1u
};

static const uint8_t fm_ch_slot[FM_CH_COUNT] = {
    0u, 1u, 2u, 0u, 1u, 2u
};

static const uint8_t fm_ch_key_code[FM_CH_COUNT] = {
    0u, 1u, 2u, 4u, 5u, 6u
};

/* slot (0..2) ごとのオペレータオフセット 4要素 */
static const uint8_t opn_slot_op_ofs[3u * 4u] = {
    0x00u, 0x08u, 0x04u, 0x0Cu,
    0x01u, 0x09u, 0x05u, 0x0Du,
    0x02u, 0x0Au, 0x06u, 0x0Eu
};

/* 1音色 = 25バイト: alg_fb(1) + mul_dt(4) + tl(4) + ks_ar(4) + dr(4) + sr(4) + sl_rr(4) */
static const uint8_t fm_inst_table[FM_INST_COUNT * FM_INST_BYTES] = {
    /* @0 : PSG寄せ */
    0x14u,
    0x01u, 0x01u, 0x01u, 0x01u,
    34u,   16u,   127u,  127u,
    0x1Fu, 0x1Fu, 0x1Fu, 0x1Fu,
    0u,    0u,    0u,    0u,
    0u,    0u,    0u,    0u,
    0x0Eu, 0x0Eu, 0x0Eu, 0x0Eu,

    /* @1 : 基準音色 */
    0x04u,
    0x01u, 0x01u, 0x01u, 0x01u,
    0x20u, 0x18u, 0x20u, 0x00u,
    0x1Fu, 0x1Fu, 0x1Fu, 0x1Fu,
    0x05u, 0x05u, 0x05u, 0x05u,
    0x00u, 0x00u, 0x00u, 0x00u,
    0x17u, 0x17u, 0x17u, 0x17u,

    /* @2 : ベース寄り */
    0x00u,
    0x01u, 0x01u, 0x01u, 0x01u,
    0x28u, 0x20u, 0x20u, 0x02u,
    0x1Fu, 0x1Fu, 0x1Fu, 0x1Fu,
    0x08u, 0x06u, 0x06u, 0x04u,
    0x02u, 0x02u, 0x02u, 0x02u,
    0x26u, 0x26u, 0x26u, 0x16u
};

/* 96音階 (C1..B8): { 0xA4+slot用, 0xA0+slot用 } */
static const uint8_t key_table[12u * 8u][2u] = {
    { 0x02u, 0x6Au }, { 0x02u, 0x8Fu }, { 0x02u, 0xB6u }, { 0x02u, 0xDFu },
    { 0x03u, 0x0Bu }, { 0x03u, 0x39u }, { 0x03u, 0x6Au }, { 0x03u, 0x9Eu },
    { 0x03u, 0xD5u }, { 0x04u, 0x10u }, { 0x04u, 0x4Eu }, { 0x04u, 0x8Fu },

    { 0x0Au, 0x6Au }, { 0x0Au, 0x8Fu }, { 0x0Au, 0xB6u }, { 0x0Au, 0xDFu },
    { 0x0Bu, 0x0Bu }, { 0x0Bu, 0x39u }, { 0x0Bu, 0x6Au }, { 0x0Bu, 0x9Eu },
    { 0x0Bu, 0xD5u }, { 0x0Cu, 0x10u }, { 0x0Cu, 0x4Eu }, { 0x0Cu, 0x8Fu },

    { 0x12u, 0x6Au }, { 0x12u, 0x8Fu }, { 0x12u, 0xB6u }, { 0x12u, 0xDFu },
    { 0x13u, 0x0Bu }, { 0x13u, 0x39u }, { 0x13u, 0x6Au }, { 0x13u, 0x9Eu },
    { 0x13u, 0xD5u }, { 0x14u, 0x10u }, { 0x14u, 0x4Eu }, { 0x14u, 0x8Fu },

    { 0x1Au, 0x6Au }, { 0x1Au, 0x8Fu }, { 0x1Au, 0xB6u }, { 0x1Au, 0xDFu },
    { 0x1Bu, 0x0Bu }, { 0x1Bu, 0x39u }, { 0x1Bu, 0x6Au }, { 0x1Bu, 0x9Eu },
    { 0x1Bu, 0xD5u }, { 0x1Cu, 0x10u }, { 0x1Cu, 0x4Eu }, { 0x1Cu, 0x8Fu },

    { 0x22u, 0x6Au }, { 0x22u, 0x8Fu }, { 0x22u, 0xB6u }, { 0x22u, 0xDFu },
    { 0x23u, 0x0Bu }, { 0x23u, 0x39u }, { 0x23u, 0x6Au }, { 0x23u, 0x9Eu },
    { 0x23u, 0xD5u }, { 0x24u, 0x10u }, { 0x24u, 0x4Eu }, { 0x24u, 0x8Fu },

    { 0x2Au, 0x6Au }, { 0x2Au, 0x8Fu }, { 0x2Au, 0xB6u }, { 0x2Au, 0xDFu },
    { 0x2Bu, 0x0Bu }, { 0x2Bu, 0x39u }, { 0x2Bu, 0x6Au }, { 0x2Bu, 0x9Eu },
    { 0x2Bu, 0xD5u }, { 0x2Cu, 0x10u }, { 0x2Cu, 0x4Eu }, { 0x2Cu, 0x8Fu },

    { 0x32u, 0x6Au }, { 0x32u, 0x8Fu }, { 0x32u, 0xB6u }, { 0x32u, 0xDFu },
    { 0x33u, 0x0Bu }, { 0x33u, 0x39u }, { 0x33u, 0x6Au }, { 0x33u, 0x9Eu },
    { 0x33u, 0xD5u }, { 0x34u, 0x10u }, { 0x34u, 0x4Eu }, { 0x34u, 0x8Fu },

    { 0x3Au, 0x6Au }, { 0x3Au, 0x8Fu }, { 0x3Au, 0xB6u }, { 0x3Au, 0xDFu },
    { 0x3Bu, 0x0Bu }, { 0x3Bu, 0x39u }, { 0x3Bu, 0x6Au }, { 0x3Bu, 0x9Eu },
    { 0x3Bu, 0xD5u }, { 0x3Cu, 0x10u }, { 0x3Cu, 0x4Eu }, { 0x3Cu, 0x8Fu }
};

static const uint8_t *ch_ptr[MAX_CH];
static uint8_t ch_active[MAX_CH];
static uint8_t ch_wait[MAX_CH];
static uint8_t ch_len[MAX_CH];
static uint8_t ch_inst[MAX_CH];
static uint8_t ch_vol[MAX_CH];

static uint8_t fade_mode;
static uint8_t fade_speed;
static uint8_t fade_timer;
static uint8_t fade_att;
static uint8_t fade_max;

static const uint8_t *song_base;
static uint8_t song_rel;

static inline uint8_t io_in8(uint16_t port) {
    uint8_t val;
    __asm__ volatile ("inb %1, %0" : "=a"(val) : "Nd"(port));
    return val;
}

static inline void io_out8(uint16_t port, uint8_t val) {
    __asm__ volatile ("outb %0, %1" : : "a"(val), "Nd"(port));
}

static void towns_wait_cycles(unsigned int count) {
    while (count-- > 0u) {
        (void)io_in8(PORT_WAIT_06C);
        io_out8(PORT_WAIT_06C, 0x00u);
    }
}

static void towns_wait_fm_ready(unsigned int extra_count) {
    towns_wait_cycles(1u);
    while ((io_in8(PORT_FM_STAT) & 0x80u) != 0u) {
        towns_wait_cycles(1u);
    }
    if (extra_count > 0u) {
        towns_wait_cycles(extra_count);
    }
}

void set_fm(uint8_t bank, uint8_t reg, uint8_t data) {
    uint16_t addr_port;
    uint16_t data_port;

    if (bank == 0u) {
        addr_port = PORT_FM0_ADDR;
        data_port = PORT_FM0_DATA;
    } else if (bank == 1u) {
        addr_port = PORT_FM1_ADDR;
        data_port = PORT_FM1_DATA;
    } else {
        return;
    }

    while ((io_in8(PORT_FM_STAT) & 0x80u) != 0u) {
        towns_wait_cycles(1u);
    }

    io_out8(addr_port, reg);
    towns_wait_fm_ready(WAIT_ADDR_CNT);

    io_out8(data_port, data);
    towns_wait_fm_ready(WAIT_DATA_CNT);
}

static void fm_key_off_raw(uint8_t ch) {
    if (ch >= FM_CH_COUNT) {
        return;
    }
    set_fm(0u, 0x28u, fm_ch_key_code[ch]);
}

static void fm_key_on_raw(uint8_t ch) {
    if (ch >= FM_CH_COUNT) {
        return;
    }
    set_fm(0u, 0x28u, (uint8_t)(0xF0u | fm_ch_key_code[ch]));
}

void hw_mute_all(void) {
    uint8_t ch;
    for (ch = 0u; ch < FM_CH_COUNT; ch++) {
        fm_key_off_raw(ch);
    }
}

static void hw_set_inst(uint8_t ch) {
    uint8_t inst_id;
    const uint8_t *p;
    uint8_t bank;
    uint8_t slot;
    uint8_t op;

    if (ch >= FM_CH_COUNT) {
        return;
    }

    inst_id = ch_inst[ch];
    if (inst_id >= FM_INST_COUNT) {
        inst_id = 0u;
    }

    p = &fm_inst_table[(unsigned int)inst_id * FM_INST_BYTES];
    bank = fm_ch_bank[ch];
    slot = fm_ch_slot[ch];

    set_fm(bank, (uint8_t)(0xB0u + slot), p[0]);

    for (op = 0u; op < 4u; op++) {
        uint8_t ofs = opn_slot_op_ofs[(unsigned int)slot * 4u + op];
        set_fm(bank, (uint8_t)(0x30u + ofs), p[1u + op]);
        set_fm(bank, (uint8_t)(0x40u + ofs), p[5u + op]);
        set_fm(bank, (uint8_t)(0x50u + ofs), p[9u + op]);
        set_fm(bank, (uint8_t)(0x60u + ofs), p[13u + op]);
        set_fm(bank, (uint8_t)(0x70u + ofs), p[17u + op]);
        set_fm(bank, (uint8_t)(0x80u + ofs), p[21u + op]);
    }
}

static void hw_set_note(uint8_t ch, uint8_t note_id) {
    int note_idx;
    uint8_t bank;
    uint8_t slot;

    if (ch >= FM_CH_COUNT) {
        return;
    }

    note_idx = (int)note_id + NOTE_OFFSET;
    if (note_idx < 0) {
        note_idx = 0;
    } else if (note_idx > 95) {
        note_idx = 95;
    }

    bank = fm_ch_bank[ch];
    slot = fm_ch_slot[ch];

    set_fm(bank, (uint8_t)(0xA4u + slot), key_table[note_idx][0]);
    set_fm(bank, (uint8_t)(0xA0u + slot), key_table[note_idx][1]);
}

static void hw_key_on(uint8_t ch) {
    fm_key_off_raw(ch);
    fm_key_on_raw(ch);
}

static void hw_key_off(uint8_t ch) {
    fm_key_off_raw(ch);
}

static const uint8_t *resolve_rel_addr(uint16_t raw_ofs) {
    if (song_rel != 0u) {
        return song_base + raw_ofs;
    }
    return (const uint8_t *)(uintptr_t)raw_ofs;
}

void snd_fade(uint8_t speed, uint8_t max_att) {
    fade_speed = (speed == 0u) ? 1u : speed;
    fade_max = max_att;
    fade_timer = 0u;
    fade_att = 0u;
    fade_mode = 1u;
}

static void update_fade(void) {
    uint8_t ch;
    if (fade_mode != 1u) {
        return;
    }
    fade_timer++;
    if (fade_timer < fade_speed) {
        return;
    }
    fade_timer = 0u;
    if (fade_att < fade_max) {
        fade_att++;
        return;
    }
    fade_mode = 2u;
    for (ch = 0u; ch < MAX_CH; ch++) {
        ch_active[ch] = 0u;
    }
    hw_mute_all();
}

static void snd_init_common(const uint8_t *song_data, uint8_t is_rel) {
    uint8_t ch;
    uint8_t trk_cnt;

    song_base = song_data;
    song_rel = is_rel;

    for (ch = 0u; ch < MAX_CH; ch++) {
        ch_ptr[ch] = 0;
        ch_active[ch] = 0u;
        ch_wait[ch] = 0u;
        ch_len[ch] = 6u;
        ch_inst[ch] = 0u;
        ch_vol[ch] = 14u;
    }

    fade_mode = 0u;
    fade_speed = 1u;
    fade_timer = 0u;
    fade_att = 0u;
    fade_max = 15u;

    hw_mute_all();

    if (song_data == 0) {
        return;
    }

    trk_cnt = song_data[0];
    if (trk_cnt > MAX_CH) {
        trk_cnt = MAX_CH;
    }

    for (ch = 0u; ch < trk_cnt; ch++) {
        uint16_t ofs = (uint16_t)song_data[1u + (uint16_t)ch * 2u]
                     | ((uint16_t)song_data[2u + (uint16_t)ch * 2u] << 8);
        ch_ptr[ch] = resolve_rel_addr(ofs);
        ch_active[ch] = 1u;
        ch_wait[ch] = 0u;
        hw_set_inst(ch);
    }
}

void snd_init(const uint8_t *song_data) {
    snd_init_common(song_data, 0u);
}

void snd_init_rel(const uint8_t *song_data) {
    snd_init_common(song_data, 1u);
}

void snd_stop(void) {
    uint8_t ch;
    for (ch = 0u; ch < MAX_CH; ch++) {
        ch_active[ch] = 0u;
    }
    hw_mute_all();
}

static void decode_channel(uint8_t ch) {
    const uint8_t *p = ch_ptr[ch];

    if (p == 0) {
        ch_active[ch] = 0u;
        return;
    }

    for (;;) {
        uint8_t cmd = *p++;

        if (cmd <= NOTE_MAX) {
            uint8_t w = ch_len[ch];
            ch_ptr[ch] = p;
            hw_set_note(ch, cmd);
            hw_key_on(ch);
            ch_wait[ch] = (w == 0u) ? 0u : (uint8_t)(w - 1u);
            return;
        }

        if (cmd <= NOTEL_MAX) {
            uint8_t note_id = (uint8_t)(cmd - NOTEL_MIN);
            uint8_t w = *p++;
            ch_ptr[ch] = p;
            hw_set_note(ch, note_id);
            hw_key_on(ch);
            ch_wait[ch] = (w == 0u) ? 0u : (uint8_t)(w - 1u);
            return;
        }

        switch (cmd) {
            case COM_REST: {
                uint8_t w = *p++;
                ch_ptr[ch] = p;
                hw_key_off(ch);
                ch_wait[ch] = (w == 0u) ? 0u : (uint8_t)(w - 1u);
                return;
            }
            case COM_KEYOFF:
                hw_key_off(ch);
                break;
            case COM_DRUM:
            case COM_PITCH:
                p++;
                break;
            case COM_LEN:
                ch_len[ch] = *p++;
                break;
            case COM_INST:
                ch_inst[ch] = *p++;
                hw_set_inst(ch);
                break;
            case COM_VOL:
                ch_vol[ch] = *p++;
                break;
            case COM_FADE: {
                uint8_t spd = *p++;
                uint8_t att = *p++;
                snd_fade(spd, att);
                break;
            }
            case COM_RAW: {
                uint8_t target = *p++;
                uint8_t reg = *p++;
                uint8_t val = *p++;
                if (target <= 1u) {
                    set_fm(target, reg, val);
                }
                break;
            }
            case COM_JUMP: {
                uint16_t ofs = (uint16_t)p[0] | ((uint16_t)p[1] << 8);
                p = resolve_rel_addr(ofs);
                break;
            }
            case COM_END:
                p--;
                ch_ptr[ch] = p;
                ch_active[ch] = 0u;
                hw_key_off(ch);
                return;
            default:
                break;
        }
    }
}

void snd_update(void) {
    uint8_t ch;

    if (fade_mode == 1u) {
        update_fade();
    }

    for (ch = 0u; ch < MAX_CH; ch++) {
        if (ch_active[ch] == 0u) {
            continue;
        }
        if (ch_wait[ch] == 0u) {
            decode_channel(ch);
        } else {
            ch_wait[ch]--;
        }
    }
}
