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
extern void snd_stop(void);
extern const uint8_t song_test[];


void wait_vsync(void)
{
	while(!(inp(0x1a01) & 0x80)); /* WAIT VSYNC */
	while((inp(0x1a01) & 0x80));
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

	for(;;){
		wait_vsync();
		snd_update();
	}
	return 0;
}
