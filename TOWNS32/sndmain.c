//#include <i86.h>
#include <stdint.h>

#include "snd.h"
char sndwork[SndWorkSize];

#define DEBUG2

#ifdef DEBUG2
extern void set_int41(void);
extern char key_matrix[128];
#endif

#ifdef DEBUG2
//extern void set_int41(void);
//extern char key_matrix[128];

// ポートへ1バイト出力
static inline void outp(uint16_t port, uint8_t data) {
__asm__ volatile ("outb %0, %1" : : "a"(data), "Nd"(port));
}

// ポートから1バイト入力
static inline uint8_t inp(uint16_t port) {
	uint8_t ret;
	__asm__ volatile ("inb %1, %0" : "=a"(ret) : "Nd"(port));
	return ret;
}

/* --- 2バイト（16ビット）の入出力 --- */

// ポートへ2バイト出力
static inline void outpw(uint16_t port, uint16_t val) {
	__asm__ volatile ("outw %0, %1" : : "a"(val), "Nd"(port));
}

// ポートから2バイト入力
static inline uint16_t inpw(uint16_t port) {
	uint16_t ret;
	__asm__ volatile ("inw %1, %0" : "=a"(ret) : "Nd"(port));
	return ret;
}

#endif

void _disable(void)
{
__asm__ volatile(
	"cli\n\t"
);
}

void _enable(void)
{
__asm__ volatile(
	"sti\n\t"
);
}

/*垂直同期待ち*/
void wait_vsync(void)
{
//	while(!vsync_flag);
//	vsync_flag = 0;
	/* VSYNC(=1)待ち */
	do{
		outp(0x440, 30);
	}while((inp(0x0443) & 0x04)); /* 動作中 */
	do{
		outp(0x440, 30);
	}while(!(inp(0x0443) & 0x04)); /* 動作中 */
#ifndef DEBUG2
__asm__ volatile(
	"mov	$0x06,%ah\n\t"
	"mov	$0x00,%al\n\t"	//key buffer clear
	"int	$90\n\t"
);
#endif
}


void snd_init_rel(const uint8_t *song_data);
void snd_update();
extern const uint8_t song_test[];

void int_fm(void)
{
	snd_update();
}

void SND_int(void)
{
//	return;

	_disable();
//	SND_fm_timer_a_set(0,0);
	SND_fm_timer_b_set(0,0);

	_disable();
	__asm__ volatile (
		"push	%eax\n"
		"leal _int_fm,%eax\n"
		"mov %eax,(ms_timer_b_int)\n"
		"pop	%eax\n"
	);

	SND_fm_timer_b_set(1,199);

	_enable();
}


void main(void)
{
	SND_init(sndwork);
	SND_pcm_mode_set( 1 ); 
//	SND_elevol_mute(0x33);

	outp(0x4ec, 0x40); //(inp(0x4ec) | 0x40) & 0xc0);
	outp(0x4d5, 0x02);

	snd_init_rel(song_test);

//	vram_putc(0, 0, '?', VRAM_ATTR_DEF);

	SND_int();

//	int i = 0;
	for(;;){
//		vram_put_hex8(0, 1, i++, VRAM_ATTR_DEF);
//		while(!(inp(0xa0) & 0x20));
//		while((inp(0xa0) & 0x20));
		wait_vsync();
//		snd_update();
//		dbg_draw_channels();
	}
}
