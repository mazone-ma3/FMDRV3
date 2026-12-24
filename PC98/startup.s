	.arch i8086
	.code16
	.text

	.section .text.startup, "ax", @progbits
	.global _start
_start:
	cli

	/* 1. 現在の実行位置(CS:IP)から、_startの物理アドレスを計算し、
	      プログラム先頭が CS:0000 になるようにセグメントを正規化する */
	call	1f
1:	popw	%bx                     /* BX = ラベル 1: の現在の IP */
	subw	$(1b - _start), %bx     /* BX = _start の現在の IP (ロードオフセット) */
	movw	%bx, %ax
	movb	$4, %cl
	shrw	%cl, %ax                /* AX = オフセット / 16 (パラグラフ数) */
	movw	%cs, %dx
	addw	%ax, %dx                /* DX = _start を指す新しい CS セグメント */

	/* 新しい CS と正規化後の IP (.Lnorm_cs) をスタックに積んで retf でジャンプ */
	pushw	%dx
	movw	$.Lnorm_cs, %ax
	pushw	%ax
	lretw                           /* CS = DX, IP = .Lnorm_cs へ Far Jump！ */

.Lnorm_cs:
	/* 2. これでプログラム先頭(_start)が必ず CS:0000 になった！
	      DS / ES / SS を CS に揃えれば、リンカスクリプト(. = 0x0)と完全一致する */
	movw	%cs, %ax
	movw	%ax, %ds
	movw	%ax, %es
	movw	%ax, %ss
	movw	$0xFFFF, %sp

	/* 3. .bss 領域を 0 埋め */
	movw	$__bss_start, %di
	movw	$__bss_end, %cx
	cmpw	%di, %cx
	jbe	.Lbss_done
	subw	%di, %cx
	xorb	%al, %al
	cld
	rep stosb

.Lbss_done:
	/* 4. 割り込み許可は main_c 側でベクタ設定が終わってから行うため、ここでは cli のまま呼ぶ */
	callw	main_c

.Lhalt:
	hlt
	jmp	.Lhalt
