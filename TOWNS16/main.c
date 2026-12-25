#include <i86.h>
#include <stdint.h>

#define DEBUG2

void poke(int a, int b, char c) {
	*((char __far *)MK_FP(a,b)) = c;
}

char peek(int a, int b) {
	return *((char __far *)MK_FP(a,b));
}
#ifdef DEBUG2
extern void set_int41(void);
extern char key_matrix[128];

void outp(int adr, char data)
{
	register unsigned char  ral __asm ("ax") = data;
	register unsigned short rdx __asm ("dx") = adr;

__asm volatile(
//	"xchg %dx,%ax\n\t"
//	"out	%ax,%dx\n\t"
	"outb	%0,%1\n\t"
	:
	: "r"(ral),"r"(rdx)
	:
);
}
// ポートへ1バイト出力
/*static inline void outp(uint16_t port, uint8_t data) {
__asm__ volatile ("out %0, %1" : : "a"(data), "Nd"(port));
}*/

/*void outpw(int adr, int data)
{
__asm volatile(
	"xchg %dx,%ax\n\t"
	"out	%ax,%dx\n\t"
);
}*/
// ポートへ2バイト出力
static inline void outpw(uint16_t port, uint16_t val) {
	__asm__ volatile ("outw %0, %1" : : "a"(val), "Nd"(port));
}

/*int inp(int adr)
{
__asm volatile(
	"mov	%ax,%dx\n\t"
	"in	%dx,%ax\n\t"
);
}*/
// ポートから1バイト入力
uint8_t inp(uint16_t port) {
	uint8_t ret;
	__asm__ volatile ("inb %1, %0" : "=a"(ret) : "Nd"(port));
	return ret;
}

void _disable(void)
{
__asm volatile(
	"cli\n\t"
);
}

void _enable(void)
{
__asm volatile(
	"sti\n\t"
);
}
#endif

void outpm(int offset, int adr, char data)
{
//	unsigned char __far *p = MK_FP(offset, adr);
//	*p = data;
	*((unsigned char __far *)MK_FP(offset, adr)) = data;
}
/*void outpm(int offset, int adr, int data)
{
	outp(adr, data);
}
*/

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
__asm volatile(
	"mov	$0x06,%ah\n\t"
	"mov	$0x00,%al\n\t"	//key buffer clear
	"int	$90\n\t"
);
#endif
}


void snd_init_rel(const uint8_t *song_data);
void snd_update();
extern const uint8_t song_test[];

void _startint();

void main_c(void)
{
	outp(0x4ec, 0x40); //(inp(0x4ec) | 0x40) & 0xc0);
	outp(0x4d5, 0x02);

	snd_init_rel(song_test);

	_startint();

//	vram_putc(0, 0, '?', VRAM_ATTR_DEF);

	int i = 0;
	for(;;){
//		vram_put_hex8(0, 1, i++, VRAM_ATTR_DEF);
//		while(!(inp(0xa0) & 0x20));
//		while((inp(0xa0) & 0x20));
		wait_vsync();
//		snd_update();
//		dbg_draw_channels();
	}
}
