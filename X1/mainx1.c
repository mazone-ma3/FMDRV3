#include <stdint.h>

#define DI() __asm__ volatile("di\n")
#define EI() __asm__ volatile("ei\n")

// 8ビットポートに出力する例
static inline void outp(unsigned short port, unsigned char val) {
	register unsigned short rbc __asm("bc") = port;
	register unsigned char ra __asm("a") = val;

    __asm__ volatile (
//        "ld bc, %0\n\t"
//        "ld a, %1\n\t"
        "out (c), %1"
        : // 出力オペランドなし
        : "r"(rbc),"r"(ra)//"r" (port), "r" (val) // 入力オペランド (%0: port, %1: val)
        : "cc"        // 破壊されるレジスタ・フラグ
    );
}


// 8ビットポートから値を読み込む関数
//static inline 
__attribute((noinline)) unsigned char inp(unsigned short port) {
	register unsigned short rbc __asm("bc") = port;
    unsigned char val;
    __asm__ volatile (
//        "ld bc, %1\n\t"       // BCレジスタにポート番号をセット
        "in a, (c)\n\t"      // ポートからAレジスタに読み込み
        "ld %0, a"           // 読み込んだ値をC側の変数（val）に渡す
        : "=r" (val)         // 出力オペランド (%0)
        : "r"(rbc)// "r" (port)         // 入力オペランド (%1)
        : "a", "cc"     // 破壊されるレジスタ・フラグ
    );
    return val;
}

extern void snd_update(void);
extern void snd_init_rel(void);
extern void snd_fade(void);
extern void startint(void);
extern void stopint(void);
extern void hw_mute_all(void);

extern const uint8_t song_test[];
extern void snd_dbg_dump(void);

void wait_vsync(void)
{
	while(!(inp(0x1a01) & 0x80)); /* WAIT VSYNC */
	while((inp(0x1a01) & 0x80));
}

/* 文字列出力 */
void puts(const char *s) {
	unsigned short adr = 0x3000+40;
    while (*s) {
        if (*s != '\n') {
	        outp(adr++, *s);
		}
		s++;
    }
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

	startint();

	EI();
}

/* フェードアウト */
void fade(unsigned char speed, unsigned char max)
{
	DI();

	register unsigned char ra __asm("a") = speed;
	register unsigned char rb __asm("a") = max;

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

void snd_stop(void)
{
	stopint();
	hw_mute_all();
}

__attribute__((optnone)) int main(void)
{
	int i;

//	snd_init_rel(song_test);
__asm__ volatile(
	"ld	hl,_song_test\n\t"
	"call _snd_init_rel\n\t"
	:
	:
	: "hl"
);
/*	for(i = 0; i < 500; ++i){
		wait_vsync();
		snd_update();
	}
//	snd_fade(4, 15);
	for(i = 0; i < 500; ++i){
		wait_vsync();
		snd_update();
	}

//	snd_init_rel(song_test);
	for(i = 0; i < 500; ++i){
		wait_vsync();
		snd_update();
	}
//	snd_stop();
	for(i = 0; i < 500; ++i){
		wait_vsync();
		snd_update();
	}
*/

/*	for(;;){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}*/

#define DEBUG

#ifdef DEBUG

	puts("\nSTART\n");
	start_bgm(song_test);

	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}

	fade(4,15);
	puts("FADE \n");
	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}

	puts("START\n");
	start_bgm(song_test);
	for(i = 0; i < 500; ++i){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}

	snd_stop();
	puts("STOP \n");
	for(i = 0; i < 100; ++i){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}

	puts("START\n");
	start_bgm(song_test);
	for(;;){
		wait_vsync();
//		snd_update();
		snd_dbg_dump();
	}

	stopint();
	hw_mute_all();
#endif

	return 0;
}
