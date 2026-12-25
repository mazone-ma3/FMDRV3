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



// ==========================================
// 1. 外部シンボル宣言 (snddrv98 / song_test)
// ==========================================
extern const uint8_t song_test[];
extern void snd_init_rel(const void *song_data);
extern void snd_update(void);
extern void dbg_draw_channels(void);
extern uint8_t fm_ext_enabled;

// ==========================================
// 2. 低レベル I/O ヘルパー (gcc-ia16 最適化バグ対策済み)
// ==========================================
static inline void outp(uint16_t port, uint8_t val) {
    __asm__ volatile ("outb %%al, (%1)" : : "a"((uint16_t)val), "d"(port));
}

static inline uint8_t inp(uint16_t port) {
    uint16_t val;
    __asm__ volatile ("inb (%1), %%al" : "=a"(val) : "d"(port));
    return (uint8_t)val;
}

static inline void io_wait(void) {
    outp(0x5F, 0x00); // PC-98 ウェイト用ダミーポート
}

// FM音源レジスタ読み書き (26K / 86音源共通: 0x0188 / 0x018A)
static void fm_write(uint8_t reg, uint8_t val) {
    while (inp(0x0188) & 0x80);
    outp(0x0188, reg);
    io_wait();
    outp(0x018A, val);
    io_wait();
}

static uint8_t fm_read(uint8_t reg) {
    while (inp(0x0188) & 0x80);
    outp(0x0188, reg);
    io_wait();
    return inp(0x018A);
}

// ==========================================
// 3. 割り込み管理・コンテキスト情報
// ==========================================
typedef uint32_t FAR_VECT;

typedef struct {
    uint8_t  int_vect;     // 割り込みベクタ番号 (0x0B, 0x12, 0x14, 0x15)
    uint8_t  is_slave;     // 0: マスタPIC, 1: スレーブPIC
    uint8_t  mask_bit;     // 解除するマスクビット
    uint8_t  orig_mask;    // 初期化前のマスク状態
    FAR_VECT orig_isr;     // 元の割り込みベクタ
} FM_IRQ_INFO;

static FM_IRQ_INFO fm_irq;

// 自プログラムの DS 保存用 (.text に配置し CS 相対で参照)
__asm__ (
    ".text\n\t"
    ".align 2\n\t"
    "app_ds: .word 0\n\t"
    ".previous\n\t"
);

// 割り込み専用スタックと退避領域
static uint8_t  __attribute__((used)) isr_stack[512];
static uint16_t __attribute__((used)) saved_ss;
static uint16_t __attribute__((used)) saved_sp;

// 割り込みエントリポイント宣言
extern void fm_timer_isr(void);

// ==========================================
// 4. 割り込みベクタ操作 (_dos_getvect / _dos_setvect 相当)
// ==========================================
static FAR_VECT my_dos_getvect(unsigned int intno) {
    uint16_t seg, off;
    uint16_t offset_in_ivt = intno * 4;

    __asm__ volatile (
        "push %%es\n\t"
        "xor %%ax, %%ax\n\t"
        "mov %%ax, %%es\n\t"
        "movw %%es:(%2), %0\n\t"
        "movw %%es:2(%2), %1\n\t"
        "pop %%es"
        : "=&r"(off), "=&r"(seg)
        : "b"(offset_in_ivt)
        : "ax", "memory"
    );
    return ((uint32_t)seg << 16) | off;
}

static void my_dos_setvect(unsigned int intno, FAR_VECT handler) {
    uint16_t seg = (uint16_t)(handler >> 16);
    uint16_t off = (uint16_t)(handler & 0xFFFF);
    uint16_t offset_in_ivt = intno * 4;

    __asm__ volatile (
        "push %%es\n\t"
        "push %%ax\n\t"
        "xor %%ax, %%ax\n\t"
        "mov %%ax, %%es\n\t"
        "pop %%ax\n\t"
        "cli\n\t"
        "movw %0, %%es:(%2)\n\t"
        "movw %1, %%es:2(%2)\n\t"
        "sti\n\t"
        "pop %%es"
        :
        : "r"(off), "r"(seg), "b"(offset_in_ivt)
        : "memory"
    );
}

// ==========================================
// 5. EOI 送信・割り込みハンドラ本体
// ==========================================
static inline void send_eoi(void) {
    if (fm_irq.is_slave) {
        outp(0x08, 0x20); // スレーブ EOI
        io_wait();
        outp(0x08, 0x0B); // スレーブ ISR 確認
        io_wait();
        if (inp(0x08) == 0) {
            outp(0x00, 0x20); // マスタ EOI
        }
    } else {
        outp(0x00, 0x20); // マスタのみ EOI
    }
}

static void __attribute__((used)) isr_main_body(void) {
    // FM音源のタイマフラグをクリアして継続 (Timer B)
    fm_write(0x27, 0x3A);

    // サウンドドライバ更新
    snd_update();

    // PICへ割り込み終了通知
    send_eoi();
}

// 割り込みエントリポイント (純粋アセンブリでレジスタ退避・スタック切替・iretを実行)
__asm__ (
    ".text\n\t"
    ".align 2\n\t"
    "fm_timer_isr:\n\t"
    "push %ax\n\t"
    "push %bx\n\t"
    "push %cx\n\t"
    "push %dx\n\t"
    "push %si\n\t"
    "push %di\n\t"
    "push %bp\n\t"
    "push %ds\n\t"
    "push %es\n\t"

    "mov %cs:app_ds, %ax\n\t"
    "mov %ax, %ds\n\t"
    "mov %ax, %es\n\t"

    "mov %ss, saved_ss\n\t"
    "mov %sp, saved_sp\n\t"
    "mov %ax, %ss\n\t"
    "mov $isr_stack + 512, %sp\n\t"

    "cld\n\t"
    "call isr_main_body\n\t"

    "mov saved_ss, %ss\n\t"
    "mov saved_sp, %sp\n\t"

    "pop %es\n\t"
    "pop %ds\n\t"
    "pop %bp\n\t"
    "pop %di\n\t"
    "pop %si\n\t"
    "pop %dx\n\t"
    "pop %cx\n\t"
    "pop %bx\n\t"
    "pop %ax\n\t"
    "iret\n\t"
    ".previous\n\t"
);

// ==========================================
// 6. ベアメタル用 8259A PIC 初期化
// ==========================================
void pic_init_baremetal(void) {
    __asm__ volatile ("cli");

    // ICW1: エッジトリガ, カスケード接続, ICW4あり
    outp(0x00, 0x11); io_wait();
    outp(0x08, 0x11); io_wait();

    // ICW2: ベクタベース (マスタ=0x08, スレーブ=0x10)
    outp(0x02, 0x08); io_wait();
    outp(0x0A, 0x10); io_wait();

    // ICW3: カスケード接続 (PC-98はマスタの IR7 にスレーブが接続)
    outp(0x02, 0x80); io_wait();
    outp(0x0A, 0x07); io_wait();

    // ICW4: 8086モード, ノーマルEOI
    outp(0x02, 0x01); io_wait();
    outp(0x0A, 0x01); io_wait();

    // OCW1: 全割り込み一旦マスク後、マスタのスレーブ線(IR7)のみ開ける
    outp(0x0A, 0xFF); io_wait();
    outp(0x02, 0x7F); io_wait();
}

// ==========================================
// 7. FM音源タイマ 初期化・開始・停止
// ==========================================
int fm_timer_init_and_start(uint8_t timer_b_count) {
    // 1. 86音源(OPNA)のマスク解除 (26Kでも無害)
    outp(0xA460, 0x01);
    io_wait();

    // 2. FM音源の存在チェック
    if (inp(0x0188) == 0xFF) {
        return -1;
    }

    // 3. Reg 0x07 で I/OポートA/B を入力モードにし、Reg 0x0E から INT 設定を自動判別
    fm_write(0x07, 0x3F);
    uint8_t port_a = fm_read(0x0E);
    switch (port_a & 0xC0) {
        case 0x00: // INT0 (IRQ3)
            fm_irq.int_vect = 0x0B;
            fm_irq.is_slave = 0;
            fm_irq.mask_bit = (1 << 3);
            break;
        case 0x40: // INT6 (IRQ13)
            fm_irq.int_vect = 0x15;
            fm_irq.is_slave = 1;
            fm_irq.mask_bit = (1 << 5);
            break;
        case 0x80: // INT41 (IRQ10)
            fm_irq.int_vect = 0x12;
            fm_irq.is_slave = 1;
            fm_irq.mask_bit = (1 << 2);
            break;
        case 0xC0: // INT5 (IRQ12 - 標準)
        default:
            fm_irq.int_vect = 0x14;
            fm_irq.is_slave = 1;
            fm_irq.mask_bit = (1 << 4);
            break;
    }

    // 4. 割り込みベクタ登録
    uint16_t cs_val;
    __asm__ volatile ("mov %%cs, %0" : "=r"(cs_val));
    FAR_VECT new_isr = ((uint32_t)cs_val << 16) | (uint16_t)(uintptr_t)fm_timer_isr;

    fm_irq.orig_isr = my_dos_getvect(fm_irq.int_vect);
    my_dos_setvect(fm_irq.int_vect, new_isr);

    // 5. PIC のマスク解除
    __asm__ volatile ("cli");
    if (fm_irq.is_slave) {
        fm_irq.orig_mask = inp(0x0A);
        outp(0x0A, fm_irq.orig_mask & ~fm_irq.mask_bit);
        io_wait();
        outp(0x02, inp(0x02) & ~0x80);
    } else {
        fm_irq.orig_mask = inp(0x02);
        outp(0x02, fm_irq.orig_mask & ~fm_irq.mask_bit);
    }
    __asm__ volatile ("sti");

    // 6. FM音源 Timer B 起動
    fm_write(0x27, 0x30);             // リセット & フラグクリア
    fm_write(0x26, timer_b_count);    // Timer B カウンタ設定
    fm_write(0x27, 0x3A);             // Timer B 開始 + 割り込み許可 + クリア

    return 0;
}

void fm_timer_stop(void) {
    fm_write(0x27, 0x30);

    __asm__ volatile ("cli");
    if (fm_irq.is_slave) {
        uint8_t cur = inp(0x0A) & ~fm_irq.mask_bit;
        outp(0x0A, cur | (fm_irq.orig_mask & fm_irq.mask_bit));
    } else {
        uint8_t cur = inp(0x02) & ~fm_irq.mask_bit;
        outp(0x02, cur | (fm_irq.orig_mask & fm_irq.mask_bit));
    }
    __asm__ volatile ("sti");

    if (fm_irq.orig_isr) {
        my_dos_setvect(fm_irq.int_vect, fm_irq.orig_isr);
    }
}

// ==========================================
// 8. メインエントリ (startup.o から呼ばれる)
// ==========================================
void main_c(void) {
    __asm__ volatile ("cli");

    // 割り込みハンドラ用の DS を保存
    __asm__ volatile ("mov %%ds, %%cs:app_ds" : : : "memory");

    // PIC 初期化
    pic_init_baremetal();

    // サウンドドライバ初期化 (必ず割り込み許可前に実行)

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
			fm_write(0x29, 0x83);//2);
//			PARTSUU = 9;
		}else{
			fm_ext_enabled = 0;
//			printf("0x188 = OPN ");
//			PARTSUU = 6;
		}
		vram_put_hex8(0, 0, fm_ext_enabled, VRAM_ATTR_DEF);
	}
	fm_write( 0x7, 0x38);

    snd_init_rel(song_test);

	// 1/60秒 (60Hz)
    if (fm_timer_init_and_start(199) != 0) {
        while (1) {
            __asm__ volatile ("hlt");
        }
    }

    // メインループ
    while (1) {
//        __asm__ volatile ("hlt");
		while(!(inp(0xa0) & 0x20));
		while((inp(0xa0) & 0x20));
		dbg_draw_channels();
    }
}
