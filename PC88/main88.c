#include <stdint.h>

#define DI() __asm__ volatile("di\n")
#define EI() __asm__ volatile("ei\n")

// 8ビットポートに出力する例
static inline void outp(unsigned char port, unsigned char val) {
    __asm__ volatile (
        "ld c, %0\n\t"
        "ld a, %1\n\t"
        "out (c), a"
        : // 出力オペランドなし
        : "r" (port), "r" (val) // 入力オペランド (%0: port, %1: val)
        : "c", "a", "cc"        // 破壊されるレジスタ・フラグ
    );
}


// 8ビットポートから値を読み込む関数
static inline unsigned char inp(unsigned char port) {
    unsigned char val;
    __asm__ volatile (
        "ld c, %1\n\t"       // Cレジスタにポート番号をセット
        "in a, (c)\n\t"      // ポートからAレジスタに読み込み
        "ld %0, a"           // 読み込んだ値をC側の変数（val）に渡す
        : "=r" (val)         // 出力オペランド (%0)
        : "r" (port)         // 入力オペランド (%1)
        : "c", "a", "cc"     // 破壊されるレジスタ・フラグ
    );
    return val;
}

extern void snd_update(void);
extern void snd_init_rel(void);
extern void snd_stop(void);
extern void snd_fade(void);
extern void startint(void);
extern void stopint(void);
extern void hw_mute_all(void);

extern const uint8_t song_test[];
extern unsigned char fm_io_base;
extern unsigned char fm_ext_enabled;

extern void test_fm_single_note(void);
extern void song_test_init(void);

void wait_vsync(void)
{
	while((inp(0x40) & 0x20)); /* WAIT VSYNC */
	while(!(inp(0x40) & 0x20));
}

/* 文字列出力 */
void puts(const char *s) {
}

/* 演奏開始 */
void start_bgm(const uint8_t song[])
{
	register short rhl __asm("hl") = (short)song;
//	rhl = *(volatile unsigned short *)(song_test);
//	snd_init();
	DI();

__asm__ volatile(
//	";ld	hl,_song_test\n\t"
	"call _snd_init_rel\n\t"
	:
	:"r"(rhl)
	:
);
	EI();
}

/* フェードアウト */
void fade(unsigned char speed, unsigned char max)
{
	DI();

	register unsigned char ra __asm("a") = speed;
	register unsigned char rb __asm("b") = max;

__asm__ volatile(
//	";ld	a,4\n\t"
//	";ld	b,15\n\t"
	"call _snd_fade\n\t"
	:
	:"r"(ra),"r"(rb)
	:
);
	EI();
}

__attribute__((optnone)) int main(void)
{
	int i;

	fm_io_base = 0x44;

	outp(0x44, 0x00);
	outp(0x45, 0x00);
	outp(0x44, 0x00);
	outp(0x45, 0x01);
	outp(0x44, 0x00);
	if(inp(0x45) != 1){
//		printf("0x44 not found / ");
	}else{
		outp(0x44 ,0xff);
		if(inp(0x45) == 0x01){
//			printf("0x44 = OPNA / ");
//			mem[WORK_PART] = 9;
			fm_ext_enabled = 1;
		}else{
//			printf("0x44 = OPN / ");
//			mem[WORK_PART] = 6;
			fm_ext_enabled = 0;
		}
	}

	outp(0xa8, 0x00);
	outp(0xa9, 0x00);
	outp(0xa8, 0x00);
	outp(0xa9, 0x01);
	outp(0xa8, 0x00);
	if(inp(0xa9) != 1){
//		printf("0xa8 not found\n");
	}else{
		outp(0xa8 ,0xff);
		if(inp(0xa9) == 0x01){
//			if(mem[WORK_PART] != 9){
//				mem[WORK_IO]
				fm_io_base = 0xa8;
				fm_ext_enabled = 1;
//				mem[WORK_PART] = 9;
//			}
//			printf("0xa8 = OPNA\n");
		}else{
//			if(mem[WORK_PART] == 0){
//				mem[WORK_IO] = 0xa8;
				fm_io_base = 0xa8;
				fm_ext_enabled = 0;
//				mem[WORK_PART] = 6;
//			}
//			printf("0xa8 = OPN\n");
		}
	}

//	test_fm_single_note();

//	snd_init_rel(song_test);

//	song_test_init();

/*__asm__ volatile(
	"ld	hl,_song_test\n\t"
	"call _snd_init_rel\n\t"
	:
	:
	: "hl"
);*/


/*	for(;;){
		wait_vsync();
		snd_update();
	}*/

#define DEBUG

#ifdef DEBUG
	startint();

	puts("\nSTART\n");
	start_bgm(song_test);

	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
	}

	fade(4,15);
	puts("FADE\n");
	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
	}

	puts("START\n");
	start_bgm(song_test);
	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
	}

	snd_stop();
	puts("STOP\n");
	for(i = 0; i < 100; ++i){
		wait_vsync();
//		snd_update();
	}

	puts("START\n");
	start_bgm(song_test);
	for(;;);

	stopint();
	hw_mute_all();
#endif


	return 0;
}
