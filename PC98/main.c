#include <stddef.h>
#include <stdint.h>

// ポートへ1バイト出力
void outp(int adr, char data)
{
	register unsigned char  ral __asm ("ax") = data;
	register unsigned short rdx __asm ("dx") = adr;

__asm volatile(
	"outb	%0,%1\n\t"
	:
	: "r"(ral),"r"(rdx)
	:
);
}

// ポートへ2バイト出力
static inline void outpw(uint16_t port, uint16_t val) {
	__asm__ volatile ("outw %0, %1" : : "a"(val), "Nd"(port));
}

// ポートから1バイト入力
static inline uint8_t inp(uint16_t port) {
	uint8_t ret;
	__asm__ volatile ("inb %1, %0" : "=a"(ret) : "Nd"(port));
	return ret;
}

#include <stdint.h>

// PC-9801 テキストVRAM (セグメント 0xA000)
// 偶数アドレス: 文字コード (ANK / 半角英数字・記号)
// 奇数アドレス: アトリビュート (0xE1 = 白文字など。環境に合わせて調整)
#define VRAM_TEXT_SEG 0xA000u
#define VRAM_ATTR_DEF 0xE1u

static void vram_putc(uint8_t col, uint8_t row, uint8_t ch, uint8_t attr) {
    uint16_t ofs = (uint16_t)(((uint16_t)row * 80u + (uint16_t)col) * 2u);
#if defined(__ia16__) || defined(__WATCOMC__) || defined(__TURBOC__)
    volatile uint8_t __far *vram = (volatile uint8_t __far *)(((uint32_t)VRAM_TEXT_SEG << 16) | ofs);
    vram[0] = ch;
//    vram[1] = attr;
#else
    (void)ofs;
    (void)ch;
    (void)attr;
#endif
}

static void vram_put_hex8(uint8_t col, uint8_t row, uint8_t val, uint8_t attr) {
    static const char hex[] = "0123456789ABCDEF";
    vram_putc(col, row, (uint8_t)hex[(val >> 4) & 0x0Fu], attr);
    vram_putc((uint8_t)(col + 1u), row, (uint8_t)hex[val & 0x0Fu], attr);
}


void snd_init_rel(const uint8_t *song_data);
void snd_update();
extern const uint8_t song_test[];

extern uint8_t fm_ext_enabled;
/* 拡張FMが有効化できたら fm_ext_enabled = 1u; 基本音源のみなら 0u のまま */


extern void dbg_draw_channels(void);

#include <stdint.h>

/* アセンブラ側の set_fm を AL=bank, AH=reg, DL=data で呼ぶラッパ */
static void fm_write(uint8_t bank, uint8_t reg, uint8_t data)
{
    uint16_t ax_val = ((uint16_t)reg << 8) | (uint16_t)bank;
    uint16_t dx_val = (uint16_t)data;

    __asm__ volatile (
        "movw %0, %%ax\n\t"
        "movw %1, %%dx\n\t"
        "callw set_fm\n\t"
        :
        : "r" (ax_val), "r" (dx_val)
        : "ax", "dx", "cc", "memory"
    );
}

void fm_test_c_ch0(void)
{
    static const uint8_t op_ofs[4] = { 0x00u, 0x08u, 0x04u, 0x0Cu };
    uint8_t bank = 0u; /* FM ch 0 -> bank 0, slot 0, key_code 0 */
    int i;

    /* 1. キーオフ */
    fm_write(bank, 0x28u, 0x00u);

    /* 2. アルゴリズム 0, フィードバック 0 */
    fm_write(bank, 0xB0u, 0x00u);

    /* 3. 4オペレータ設定（op3=0x0C をキャリアとして TL=0x00 で最大出力） */
    for (i = 0; i < 4; i++) {
        uint8_t ofs = op_ofs[i];
        uint8_t tl  = (i == 3) ? 0x00u : 0x28u;

        fm_write(bank, (uint8_t)(0x30u + ofs), 0x01u); /* MUL=1, DT=0 */
        fm_write(bank, (uint8_t)(0x40u + ofs), tl);    /* TL */
        fm_write(bank, (uint8_t)(0x50u + ofs), 0x1Fu); /* KS=0, AR=31 */
        fm_write(bank, (uint8_t)(0x60u + ofs), 0x04u); /* DR=4 */
        fm_write(bank, (uint8_t)(0x70u + ofs), 0x00u); /* SR=0 */
        fm_write(bank, (uint8_t)(0x80u + ofs), 0x17u); /* SL=1, RR=7 */
    }

    /* 4. 音程 A4 (0xA4 -> 0x1C, 0xA0 -> 0x10) */
    fm_write(bank, 0xA4u, 0x1Cu);
    fm_write(bank, 0xA0u, 0x10u);

    /* 5. キーオン (ch 0 -> 0xF0) */
    fm_write(bank, 0x28u, 0xF0u);
}


void main_c(void)
{
	outp(0x188, 0x00);
	outp(0x18a, 0x00);
	outp(0x188, 0x00);
	outp(0x18a, 0x01);
	outp(0x188, 0x00);
	if(inp(0x18a) != 1){
//		printf("0x188 not found ");
//		return ERROR;
		for(;;);
	}else{
		outp(0x188 ,0xff);
		if(inp(0x18a) == 0x01){
			fm_ext_enabled = 1u;
//			printf("0x188 = OPNA ");
//			printf("0xa460 = %.2x ",inp(0xa460));
			outp(0xa460, (inp(0xa460) & 0xfc) | 1);
			fm_write(0, 0x29, 0x83);//2);
//			PARTSUU = 9;
		}else{
			fm_ext_enabled = 0;
//			printf("0x188 = OPN ");
//			PARTSUU = 6;
		}
		vram_put_hex8(0, 0, fm_ext_enabled, VRAM_ATTR_DEF);
	}
	fm_write(0, 0x7, 0x38);


	snd_init_rel(song_test);

	vram_putc(0, 0, '?', VRAM_ATTR_DEF);

	int i = 0;
	for(;;){
		vram_put_hex8(0, 1, i++, VRAM_ATTR_DEF);
		while(!(inp(0xa0) & 0x20));
		while((inp(0xa0) & 0x20));
		snd_update();
		dbg_draw_channels();
	}
}
