    .code16
    .text
    .global _startint
	.extern snd_update

_startint:
    cli

    /* 1. 割り込みベクタ 0x4D (IRQ 13: 0x4D * 4 = 0x0134) の登録 */
    xorw    %ax, %ax
    movw    %ax, %es
    movw    $fm_isr, %es:0x0134     /* オフセット */
    movw    %cs, %es:0x0136         /* セグメント */

    /* 2. 8259A PIC のマスク解除 (IRQ 7 カスケード と IRQ 13 音源) */
    /* マスタPIC (0x0002): bit7 (IRQ7: スレーブ接続) をクリア */
    inb     $0x02, %al
    andb    $0x7F, %al              /* 0b01111111 */
    outb    %al, $0x02

    /* スレーブPIC (0x0012): bit5 (IRQ13: 音源) をクリア */
    inb     $0x12, %al
    andb    $0xDF, %al              /* 0b11011111 */
    outb    %al, $0x12

    /* 3. FM音源 (YM2612) のタイマ設定 */
    /* Timer B カウンタ値設定 (Reg 0x26) */
    movb    $0x26, %ah
    movb    $199, %al              /* 周期値 (大きいほど周期が短い) */
    call    write_fm0

    /* Timer B スタート & 割り込み有効 & フラグクリア (Reg 0x27 = 0x2A) */
    /* bit5: Timer B Reset (1), bit3: Enable (1), bit1: Load (1) */
    movb    $0x27, %ah
    movb    $0x2A, %al              /* 0b00101010 */
    call    write_fm0

    sti

	ret

main_loop:
    hlt
    jmp     main_loop

/* --------------------------------------------------------- */
/* FM音源 割り込みハンドラ (INT 0x4D / IRQ 13)                 */
/* --------------------------------------------------------- */
fm_isr:
    pushw   %ax
    pushw   %dx

    /* INT 13 割り込み要因の確認 (0x04E9: bit0 = FM音源) */
    movw    $0x04E9, %dx
    inb     %dx, %al
    testb   $0x01, %al
    jz      1f

    /* FM音源ステータス確認 (0x04D8: bit1 = Timer B オーバーフロー) */
    movw    $0x04D8, %dx
    inb     %dx, %al
    testb   $0x02, %al
    jz      1f

    /* --- ここに定期実行したい処理を記述 --- */
    incw    %cs:tick_count
	call	snd_update
    /* ------------------------------------ */

    /* Timer B オーバーフローフラグのリセットと再ロード (Reg 0x27 = 0x2A) */
    movb    $0x27, %ah
    movb    $0x2A, %al
    call    write_fm0

1:
    /* スレーブPIC・マスタPIC へ EOI (0x20) を発行 */
    movb    $0x20, %al
    outb    %al, $0x10              /* スレーブ PIC */
    outb    %al, $0x00              /* マスタ PIC */

    popw    %dx
    popw    %ax
    iret

/* --------------------------------------------------------- */
/* FM音源 バンク0 レジスタ書き込み (AH=Reg, AL=Data)          */
/* --------------------------------------------------------- */
write_fm0:
    pushw   %dx
    pushw   %ax
    movw    $0x04D8, %dx
1:
    inb     %dx, %al
    testb   $0x80, %al              /* bit7: BUSYフラグ待ち */
    jnz     1b

    movb    %ah, %al
    outb    %al, %dx                /* アドレスレジスタ0 (0x04D8) へ出力 */

    movw    $0x04D8, %dx
2:
    inb     %dx, %al
    testb   $0x80, %al
    jnz     2b

    popw    %ax
    movw    $0x04DA, %dx
    outb    %al, %dx                /* データレジスタ0 (0x04DA) へ出力 */
    popw    %dx
    ret

tick_count:
    .word   0
