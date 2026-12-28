extern void _snd_init(void);
extern void snd_init_rel(void);
//extern void snd_init_rel_safe(void);
extern void _snd_update(void);
extern unsigned short song_test;

#define disable() __asm__ volatile("orcc	#0x10\n\t");
#define enable() __asm__ volatile("andcc	#0xef\n\t");

#define submode (unsigned char *)0xfd12

static unsigned char timer_count = 0;

void _snd_timer(void)
{
	if(++timer_count >= 8){
		_snd_update();
		timer_count = 0;
	}
}

__attribute__((noinline)) void set_irq(void)
{
__asm__ volatile(

"_TINIT:\n\t"
	"orcc	#0x10\n\t"
	"ldx		0xFFF8\n\t"
//	";cmpx	#_IRQET\n\t"
//	";beq		_TCLOSE\n\t"
	"stx		_IRQJP\n\t"
	"ldx		#_IRQET\n\t"
	"stx		0x0FFF8\n\t"

	"lda		0xFD03\n\t"
	"anda	#0x04\n\t"
	"ora	#4\n\t"
	"sta		0xFD02\n\t"

"_TCLOSE:\n\t"
	"bra	_ENDIRQ\n\t"
);
}

__attribute__((noinline)) void reset_irq(void)
{
__asm__ volatile(
	"orcc	#0x10\n\t"
	"ldx		_IRQJP\n\t"
	"stx		0xFFF8\n\t"
	"bra	_ENDIRQ\n\t"

"_IRQET:\n\t"
//	";rti\n\t"
//	";jmp		[_IRQJP]\n\t"

	"pshs	D,X\n\t"
	"lda		0xFD03\n\t"
	"anda	#4\n\t"
	"bne		_IRQRT\n\t"

	"jsr	_snd_timer\n\t"

"_IRQRT:\n\t"
	"puls	D,X\n\t"
	"rti\n\t"
	"jmp		[_IRQJP]\n\t"

"_IRQJP:	.space	2\n\t"
"_TCOUNT:	.space	1\n\t"
"_ENDIRQ:\n\t"
	"andcc	#0xEF\n\t"
);

}

__attribute__((noinline)) void timer_on(void)
{
__asm__ volatile(
	"jmp	_SCAN\n\t"
"_SUBOUT:\n\t"
	".byte	16\n\t"
	".space	1\n\t"
	".word	_TMRCON\n\t"
	".word	6\n\t"
	".byte	2\n\t"
"_TMRCON:\n\t"
	".space	2\n\t"
	".byte	0x3d\n\t"
	".byte	0x89\n\t"	//RS 00011001
	".byte	0x03\n\t"	//TC
	".space	4\n\t"
	".space	4\n\t"

	".byte  0\n\t"
	".byte  0\n\t"
	".byte  0\n\t"
	".byte  0\n\t"

	".byte  0\n\t"
	".byte  0\n\t"
	".byte  0\n\t"
	".byte  0\n\t"
"_SCAN:\n\t"
	"ldx	#_SUBOUT\n\t"
	"jsr [0xFBFA]\n\t"
);
}

__attribute__((optnone)) int main(void)
{
	unsigned char old_jiffy;
//	register unsigned short rhl __asm("hl");

	disable();
//	rhl = *(volatile unsigned short *)(song_test);
//	snd_init();
__asm__ volatile(
	"ldx #song_test\n\t"
	"lbsr _snd_init_rel\n\t"
	:
	:
	: "x"
);

	set_irq();
	timer_on();

	enable();

	for(;;){
//		while((*submode & 0x01)); /* WAIT VSYNC */
//		while(!(*submode & 0x01));
//		_snd_update();
	}

	reset_irq();

	return 0;
}
