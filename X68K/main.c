/* main.c X68000 elf2x68k By m@3 */

//#include "mode.h"
#define DEBUG2

#include <stddef.h>
#include <stdint.h>

#ifndef DEBUG2
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>

#include <x68k/iocs.h>
#include <x68k/dos.h>
#endif


#ifdef DEBUG2
void _iocs_g_clr_on(void) {
	register long rd0 asm ("d0");
dum0:	rd0 = 0x90;
__asm volatile(
	"trap #15\n"
	:			/* 値が返るレジスタ変数 */
	:"d"(rd0)	/* 引数として使われるレジスタ変数 */
);
}

void _iocs_b_curoff(void) {
	register long rd0 asm ("d0");
dum1:	rd0 = 0x1f;
__asm volatile(
	"trap #15\n"
	:			/* 値が返るレジスタ変数 */
	:"d"(rd0)	/* 引数として使われるレジスタ変数 */
);
}

void _iocs_b_curon(void) {
	register long rd0 asm ("d0");
dum2:	rd0 = 0x1e;
__asm volatile(
	"trap #15\n"
	:			/* 値が返るレジスタ変数 */
	:"d"(rd0)	/* 引数として使われるレジスタ変数 */
);
}

void _iocs_crtmod(int mode) {
	register long rd1 asm ("d1");
	register long rd0 asm ("d0");
dum3:	rd1 = mode;
	rd0 = 0x10;
__asm volatile(
	"trap #15\n"
	:			/* 値が返るレジスタ変数 */
	:"d"(rd0),"d"(rd1)	/* 引数として使われるレジスタ変数 */
);
}

void _iocs_b_super(int mode) {
	register long ra1 asm ("a1");
	register long rd0 asm ("d0");
dum4:	ra1 = mode;
	rd0 = 0x81;
__asm volatile(
	"trap #15\n"
	:			/* 値が返るレジスタ変数 */
	:"d"(rd0),"d"(ra1)	/* 引数として使われるレジスタ変数 */
);
}

int _iocs_bitsns(int no) {
	register long rd1 asm ("d1");
	register long rd0 asm ("d0");
dum5:	rd1 = no;
	rd0 =0x04;
__asm volatile(
	"trap #15\n"
	:"=d"(rd0)	/* 値が返るレジスタ変数 */
	:"d"(rd0),"d"(rd1)	/* 引数として使われるレジスタ変数 */
);
	return rd0;
}

int _iocs_opmintst(void  (* func)(void)) {
	register long ra1 asm ("a1");
	register long rd0 asm ("d0");
dum5:
	ra1= (long)func;
	rd0 =0x6a;
__asm volatile(
	"trap #15\n"
	:"=d"(rd0)	/* 値が返るレジスタ変数 */
	:"d"(ra1),"d"(rd0)	/* 引数として使われるレジスタ変数 */
);
	return rd0;
}

#define  exit(value)
#endif

/************************************************************************/
/*		BIT操作マクロ定義												*/
/************************************************************************/

/* BITデータ算出 */
#define BITDATA(n) (1 << (n))

/* BITセット */
#define BITSET(BITNUM, NUMERIC) {	\
	NUMERIC |= BITDATA(BITNUM);		\
}

/* BITクリア */
#define BITCLR(BITNUM, NUMERIC) {	\
	NUMERIC &= ~BITDATA(BITNUM);	\
}

/* BITチェック */
#define BITTST(BITNUM, NUMERIC) (NUMERIC & BITDATA(BITNUM))

/* BIT反転 */
#define BITNOT(BITNUM, NUMERIC) {	\
	NUMERIC ^= BITDATA(BITNUM);		\
}

void g_init(void)
{
/*	CRTMOD(0x0a); */ 	/* 256x256 256colors 2plane 31kHz */
//	CRTMOD(0x06);	/* 256x256 16colors 4plane 31kHz */
//	CRTMOD(0x0e);	/* 256x256 65536colors 1plane 31kHz */
//	CRTMOD(0x04);	/* 512x512 16colors 4plane 31kHz */
	_iocs_crtmod(0x10);	/* 768x512 16colors 1plane 31kHz */

	_iocs_g_clr_on();
	_iocs_b_curoff();
}

/*終了処理*/
void end()
{
	_iocs_b_curon();
	_iocs_crtmod(0x10);	/* 768x512 16colors 1plane 31kHz */
}


/*垂直同期待ち*/
void wait_vsync(void)
{
	unsigned char volatile *vsync = (unsigned char *)0xe88001;	/* MFP */
	/* VSYNC待ち */
	while(!((*vsync) & 0x10));	/* 調査中 */
	while((*vsync) & 0x10);		/* 調査中 */
}

void sys_wait(unsigned char wait)
{
	unsigned char i;
	for(i = 0; i < wait; ++i)
		wait_vsync();
}


// vsync
void vsync(void) {
	wait_vsync();
}

void wait(int j) {
	int i;
	for (i = 0; i < j; ++i)
		vsync();
}


#define reg ((unsigned char *)0xe9a001)


void snd_init_rel(const uint8_t *song_data);
void snd_update();
extern const uint8_t song_test[];
void set_fm(void);

void write_fm(uint8_t regi, uint8_t data)
{
	register long rd0 asm ("d0") = regi;
	register long rd1 asm ("d1") = data;
__asm volatile(
	"bsr	set_fm\n"
	://"=d"(rd0)	/* 値が返るレジスタ変数 */
	:"d"(rd0),"d"(rd1)	/* 引数として使われるレジスタ変数 */
);
}


//void snd_fade(uint8_t speed, uint8_t max_att);


unsigned short *vram;

void paint_text(unsigned short color)
{
	unsigned short i, j;
	unsigned char *vram_adr = (unsigned char *)0xe00000; // * 2;

	for (i = 0; i < 512; ++i){
		for (j = 0; j < 0x80; ++j){
			*(vram_adr + j + i * 0x80 + 0x20000 * 0) = color; /* bit */;
			*(vram_adr + j + i * 0x80 + 0x20000 * 1) = color; /* bit */;
			*(vram_adr + j + i * 0x80 + 0x20000 * 2) = color; /* bit */;
			*(vram_adr + j + i * 0x80 + 0x20000 * 3) = color; /* bit */;
		}
	}
}

void  __attribute__((interrupt)) int_fm(void)
{
	unsigned char i, j, no, ch;
	unsigned char data;

	write_fm(0x14, 0x2a);
	snd_update();
}


int init_int(void)
{
	int ret = 0;
	/* 割り込み off */
	__asm volatile("ori.w	#0x0700,%sr\n");
	ret = _iocs_opmintst(int_fm);
	/* 割り込み on */
	__asm volatile("andi.w	#0x0f8ff,%sr\n");
	return ret;
}

int	main(int argc,char **argv){
//	unsigned char fadeflag = 0;
	int i = 0;

dum:	_iocs_b_super(0);		/* スーパーバイザモード 最適化防止にラベルを付ける */

	g_init();

//	pal_all(0,org_pal);
//	clear(3);

	snd_init_rel(song_test);

	paint_text(0x3333);


	write_fm(0x12, 191);
	init_int();
	write_fm(0x14, 0x2a);


#ifdef DEBUG2
//	for(;;)
#endif
//		main2();


//	for(i = 0; i < 500; ++i){
//		vram_put_hex8(0, 1, i++, VRAM_ATTR_DEF);
//		while(!(inp(0xa0) & 0x20));
//		while((inp(0xa0) & 0x20));
		wait_vsync();
//		snd_update();
//		dbg_draw_channels();
//	}

//	snd_fade(4,15);

	for(;;){
		wait_vsync();
//		snd_update();
	}

//	clear(3);
	end();

#ifndef DEBUG2
	while(_iocs_b_keysns())
		_iocs_b_keyinp();
#endif

	exit(0);

	return 0;
}
