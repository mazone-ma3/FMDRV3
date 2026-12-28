	.global _startint
	.global _stopint
	.global TIMERB_FREQ
	.extern _snd_update
	.extern WRTSSG
	.extern _fm_io_base

	.equ VEC_HIGH,0xee       ; 割り込みベクタテーブルの上位アドレス (Iレジスタ用)
	.equ VEC_LOW,0xC0         ; CTCベクタ下位バイト (下位3ビットは0にする)
	.equ CTC_CH0,0x1FA0       ; CTC チャンネル0 I/Oポート
	.equ CTC_CH1,0x1FA1       ; CTC チャンネル1 I/Oポート
	.equ CTC_CH2,0x1FA2       ; CTC チャンネル2 I/Oポート
	.equ CTC_CH3,0x1FA3       ; CTC チャンネル3 I/Oポート


	.text

_startint:
	di

	push	af
	push	bc
	push	de
	push	hl

	IM	2

	LD	A,VEC_HIGH
	LD	I,A
	LD	H,A			; システムワークの上位アドレス

	LD	L,VEC_LOW+6	; CTC Ch.3 割り込みベクタ

	LD	DE,inttmr
	LD	(HL),E		; 開始アドレス下位をベクタにセットする
	INC	HL
	LD	(HL),D		; 開始アドレス上位ベクタにセットする


	LD	BC,CTC_CH0

	LD	A,VEC_LOW
	OUT	(C),A

	LD	A,3
	OUT	(C),A	;	CTC Ch.0 Reset

	LD	BC,CTC_CH3
	OUT	(C),A	;	CTC Ch.3 Reset

	LD	BC,CTC_CH0	;	CTC Ch.0 Set

	LD	A,0b111
	OUT	(C),A
	LD	A,(CTCCH0)	; 200
	OUT	(C),A

	LD	BC,CTC_CH3	;	CTC Ch.3 Set
	LD	A,0b11000111
	OUT	(C),A
	LD	A,(CTCCH3)	; 22
	OUT	(C),A

	pop		hl
	pop		de
	pop		bc
	pop		af

	ei
	ret

_stopint:
	di

	push	af
	push	bc
	LD	BC,CTC_CH3
	LD	A,3
	OUT	(C),A	;	CTC Ch.3 Reset
	pop	bc
	pop		af

	ei

	ret

inttmr:
    push    af
    push    bc
    push    de
    push    hl
    exx
    ex      af, af'
    push    af
    push    bc
    push    de
    push    hl
    push    ix
    push    iy

	call	_snd_update

    pop     iy
    pop     ix
    pop     hl
    pop     de
    pop     bc
    pop     af
    ex      af, af'
    exx
    pop     hl
    pop     de
    pop     bc
    pop     af
    ei
    reti

	.section .data

CTCCH0:
	.BYTE	200	; CTC Ch.0
CTCCH3:
	.BYTE	21	; CTC Ch.3
