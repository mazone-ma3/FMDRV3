//#include <stdio.h>
//#iinclude <stdlib.h>
//#include <conio.h>

#include <stddef.h>
#include <stdint.h>

extern void snd_init(void);
extern void snd_init_rel(void);
extern void snd_update(void);
extern const uint8_t song_test[];
extern void snd_fade(void);
extern void snd_stop(void);
extern void  _hw_mute_all(void);

#define jiffy ((volatile unsigned char *)0xfc9e)

#define DI() __asm__ volatile("di\n\t")
#define EI() __asm__ volatile("ei\n\t")

unsigned char INTWORK[5] = {0,0,0,0,0};	// 割り込みベクタ保存
unsigned char vdps0;	// VDPステータス保存

/* VSYNC割り込み本体 1/60s */
void intvsync(void)
{
__asm__ volatile(
	";intvsync:\n\t"
	"ld	(_vdps0),a\n\t"
	"push	af\n\t"
	";	push	ix\n\t"

	"push	bc\n\t"
	"push	de\n\t"
	"push	hl\n\t"
);

//	for(;;);
	snd_update();

/*	if(spr_flag == 1){
		spr_flag = 0;
//		set_spr_atr_adr(spr_next); 
//		write_VDP(11, ((spr_next << 1) & 0x02));

//		if(spr_page)
//			set_vdp(5, 0x36);
//		else
//			set_vdp(5, 0x37);


__asm__ volatile(
	"ld	a,(_VDP_writeadr)\n\t"
	"inc	a\n\t"
	"ld	c,a\n\t"
	"ld	a,(_spr_page)\n\t"
	"or	a\n\t"
	"jr	nz,intvsyncskip\n\t"
	"ld	a,36h\n\t"
	"jr	intvsyncend\n\t"
	"intvsyncskip:\n\t"
	"ld	a,37h\n\t"
	"intvsyncend:\n\t"
	"out	(c),a\n\t"
	"ld	a,5 | 0x80\n\t"
	"out	(c),a\n\t"
);*/

/*
	ld	a,(_spr_next)
	add	a,a
	and	a,#0x02
	out	(c),a
	ld	a,11 | 0x80
	out	(c),a
__endasm;*/
//	}
__asm__ volatile(
//	";	pop	ix\n\t"
	"pop	hl\n\t"
	"pop	de\n\t"
	"pop	bc\n\t"

	"pop	af\n\t"
	"jp	_INTWORK\n\t"
);
}

/* 割り込み登録 */
void set_int(void)
{
__asm__ volatile(
//	";DI\n\t"
	"LD	IY,-609\n\t"
	"PUSH	IY\n\t"
	"POP	HL\n\t"
	"LD	DE,_INTWORK\n\t"
	"LD	BC,5\n\t"
	"LDIR\n\t"
	"LD	HL,_intvsync\n\t"
	"LD	(IY+1),L\n\t"
	"LD	(IY+2),H\n\t"
	"LD	(IY+0),0x0C3\n\t"
//	";EI\n\t"
);
}

/* 割り込み登録 FAR CALL(DOS時) */
void set_int2(void)
{
__asm__ volatile(
//	";DI\n\t"
	"LD	IY,-609\n\t"
	"PUSH	IY\n\t"
	"POP	HL\n\t"
	"LD	DE,_INTWORK\n\t"
	"LD	BC,5\n\t"
	"LDIR\n\t"

	"LD	HL,_intvsync\n\t"
	"LD	(IY+2),L\n\t"
	"LD	(IY+3),H\n\t"
	"LD	(IY+0),0xF7\n\t"
	"LD	(IY+4),0xC9\n\t"

	"ld	a,h\n\t"
	"ld	hl,#0xf341	;slot0\n\t"
	"cp	#0x40\n\t"
	"jr	c,slotset2\n\t"
	"inc	hl			;slot1\n\t"
	"cp	#0x80\n\t"
	"jr	c,slotset2\n\t"
	"inc	hl			;slot2\n\t"
	"cp	#0xc0\n\t"
	"jr	c,slotset2\n\t"
	"inc	hl			;slot3\n\t"
"slotset2:\n\t"
	"LD	A,(HL)\n\t"
	"LD	(IY+1),A\n\t"

//	";EI\n\t"
);
}

/* 割り込み解除 */
void reset_int(void)
{
	EI();
	if(INTWORK[0] != 0){
//		while(spr_flag != 0);
	}
__asm__ volatile(
	"DI\n\t"
	"LD	HL,_INTWORK\n\t"
	"LD	A,(HL)\n\t"
	"OR	A\n\t"
	"JR	Z,reset_intend\n\t"
	"LD	DE,-609\n\t"
	"LD	BC,5\n\t"
	"PUSH	HL\n\t"
	"LDIR\n\t"
	"POP	HL\n\t"
	"XOR	A\n\t"
	"LD	(HL),A\n\t"
	"reset_intend:\n\t"
	"EI\n\t"
);
}

// 1文字出力(DOS)
void dos_putchar(char c) {
//    c; /* 未使用警告回避用（環境に応じて調整） */
	register unsigned char re __asm__("e") = c;
__asm__ volatile(
        "ld  c, #0x02\n\t"//    ; コンソール出力
        "call 0x0005\n\t"
	:
	: "r"(re)
	: "bc","d","hl"
);
}

// 1文字出力 (MSX BIOS CHPUT: 0x00A2)
void msx_putchar(char c) {
	register unsigned char ra __asm__("a") = c;
__asm__ volatile(
    "call 0x00A2\n"//     ; CHPUT 呼び出し（AF以外のレジスタは保存される）
	:
	: "r"(ra)
	: //"bc","de","hl"
);
}

/* 文字列出力 */
void puts(const char *s) {
    while (*s) {
        if (*s == '\n') {
            msx_putchar('\r');
        }
        msx_putchar(*s++);
    }
}

/* OPLL有効化 */
__attribute__((noinline)) void enable_opll(unsigned char slot)
{
	register unsigned char rd __asm__("d") = slot;

__asm__ volatile(
	"push	iy\n\t"
	"push	ix\n\t"
	"push	bc\n\t"
	"push	de\n\t"
	"push	hl\n\t"
	"ld	hl,0x0d000\n\t"
//	";ld	d,a\n\t"
	"ld	e,0\n\t"
	"push	de\n\t"
	"pop	iy\n\t"
	"ld ix,#0x04113	; INIOPL\n\t"

	"call	#0x001c	; CALSLT\n\t"
	"pop	hl\n\t"
	"pop	de\n\t"
	"pop	bc\n\t"
	"pop	ix\n\t"
	"pop	iy\n\t"
	:
	:"r"(rd)
	:
);
}

/* 文字列比較 */
int strcmp(const char *s1, const char *s2) {
    while (*s1 != '\0' && *s1 == *s2) {
        s1++;
        s2++;
    }
    return (unsigned char)*s1 - (unsigned char)*s2;
}

#define exptbl_pointer ((volatile unsigned char *)0xfcc1)

char slot_chr[5];
unsigned char i, j, k, l, opll_mode = 0, cpu; //, opll_slot = 0;

extern unsigned char opll_slot;

/* スロット読み込み */
__attribute__((noinline)) unsigned char read_slot(unsigned char slot, unsigned short adr)
{
	register unsigned char ra __asm__("a") = slot;
	register unsigned short rde __asm__("de") = adr;
__asm__ volatile(
	"push	bc\n\t"
	"push	de\n\t"
	"push	de\n\t"
	"pop	hl\n\t"
	"call	#0x000c	; RDSLT\n\t"
	"pop	de\n\t"
	"pop	bc\n\t"
	:"+r"(ra)
	: "r"(rde)
	:
);
	return ra;
}

/* OPLLスロット検索 */
void play_bgm(void)
{
//	DI();
	for(i = 0; i < 4; ++i){
		if(!exptbl_pointer[i]){
//			puts("%d "
			puts("basic slot.");// \n", i);
			k = i;
			slot_chr[4] = '\0';
			for(l = 0; l < 4; ++l){
				slot_chr[l] = read_slot(k, 0x401c + l);
			}
			if(!strcmp(slot_chr, "OPLL")){
				puts("slot ");
				for(l = 0; l < 4; ++l){
					slot_chr[l] = read_slot(k, 0x4018 + l);
				}
				if(!strcmp(slot_chr, "APRL")){
					puts("internal ");
					opll_mode = 1;
					opll_slot = k;
				}else{
					puts("external ");
					if(!opll_mode){
						opll_mode = 2;
						opll_slot = k;
					}
				}
				puts("OPLL basic slot ");//%d \n", i);
			}
		}else{
//			printf("%d expand slot. \n", i);
			for(j = 0; j < 4; ++j){
				k = j * 4 + i | 0x80;
				slot_chr[4] = '\0';
				for(l = 0; l < 4; ++l){
					slot_chr[l] = read_slot(k, 0x401c + l);
				}
				if(!strcmp(slot_chr, "OPLL")){
					puts("found ");
					for(l = 0; l < 4; ++l){
						slot_chr[l] = read_slot(k, 0x4018 + l);
					}
					if(!strcmp(slot_chr, "APRL")){
						puts("internal ");
						opll_mode = 1;
						opll_slot = k;
					}else{
						puts("external ");
						if(!opll_mode){
							opll_mode = 2;
							opll_slot = k;
						}
					}
					puts("OPLL expand slot");// %d - %d \n", i, j);
				}
			}
		}
	}
	if(!opll_mode){
		puts("OPLL not found.\n");
		for(;;);
	}else if(opll_mode == 1){
		enable_opll(opll_slot);
//		mem[WORK_SLOT] = opll_slot;
	}else if(opll_mode == 2){
		enable_opll(opll_slot);
		puts("OPLL ON");
//		mem[WORK_SLOT] = opll_slot;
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

__attribute__((optnone)) int main(void)
{
	int i;
	unsigned char old_jiffy;

	DI();

	play_bgm();

	DI();
	set_int();

	puts("\nSTART\n");
	start_bgm(song_test);

	for(i = 0; i < 500; ++i){
		while(old_jiffy == *jiffy);
		old_jiffy = *jiffy;
//		snd_update();
	}

	fade(4,15);
	puts("FADE\n");
	for(i = 0; i < 500; ++i){
		while(old_jiffy == *jiffy);
		old_jiffy = *jiffy;
//		snd_update();
	}

	puts("START\n");
	start_bgm(song_test);
	for(i = 0; i < 500; ++i){
		while(old_jiffy == *jiffy);
		old_jiffy = *jiffy;
//		snd_update();
	}

	snd_stop();
	puts("STOP\n");
	for(i = 0; i < 100; ++i){
		while(old_jiffy == *jiffy);
		old_jiffy = *jiffy;
//		snd_update();
	}

	puts("START\n");
	start_bgm(song_test);
	for(;;);

	reset_int();

	return 0;
}

