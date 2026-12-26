	.global _startint
	.global _stopint
	.global TIMERB_FREQ
	.extern _snd_update
	.extern WRTSSG
	.extern _fm_io_base

	.text

_startint:
	di

	push	af
	push	bc
	push	de
	push	hl

	LD	A,5
	;LD	(S.ILVL),A
	OUT	(0xE4),A	;  CUT INT 5-7
	LD	A,3
	OUT	(0xE6),A	;  VRTC=ON;RTCLOCK=ON;USART=OFF

	LD C,0x32
	IN A,(C)
	LD	B,A
	OR 0x10
;	OUT (C),A		; MAIN-RAM

;	ld	a,0x10
;	out	(c),a


	LD	A,I			; システムの割り込みベクタ(INT3 F308H)
	LD	H,A
	LD	L,8
	LD	DE,inttmr
	LD	(HL),E		; 開始アドレス下位をベクタにセットする
	INC	HL
	LD	(HL),D		; 開始アドレス上位ベクタにセットする

	LD	A,B
	OUT (C),A		; 元に戻す

	LD	A,(TIMERB_FREQ)
	LD	E,A		; TIMER-B 256-13021/(64分音符当たりの割り込み回数)/テンポ
	LD	A,0x26
	CALL	WRTSSG

	LD	A,0x27
	LD	E,0x78
	CALL	WRTSSG     ;  Timer-B OFF

	LD	A,0x27
	LD	E,0x7A
	CALL	WRTSSG     ;  Timer-B ON

;	LD	A,5
;	OUT	(0x0E4),A

    xor     a
    out     (0xe6), a           ; 外部割り込みマスク全禁止（VRTCや1/600sの暴発を防ぐ）
    ld      a, 0x07
    out     (0xe4), a           ; 割り込みレベル 0?6 許可


;	POP DE
;	POP AF

	LD	A,(_fm_io_base)
	CP	0xA8
	JR	Z,STTMB3

	LD	A,0x32 ;(M_VECTR)
	LD	C,A
	IN	A,(C)
	AND	0x7F
	OUT	(C),A




	jr	end


STTMB3:
	LD	C,0xAA
	XOR	A
	OUT (C),A

end:
	pop		hl
	pop		de
	pop		bc
	pop		af

	ei
	ret

_stopint:
	di

	LD	C,0xAA
	XOR	A
	OUT (C),A

	ei

	ret

inttmr:
;	di
;	halt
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

PLSET1:
;	push	de
	LD	E,0x38		; TIMER-OFF DATA
	LD	A,0x27
	CALL	WRTSSG		; TIMER-OFF
PLSET2:
	LD	E,0x3A
	LD	A,0x27
	CALL	WRTSSG		; TIMER-ON

	call	_snd_update

	LD	A,7
	OUT	(0xE4),A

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
TIMERB_FREQ:
	.BYTE	199		; TIMER-B 256-13021/(64分音符当たりの割り込み回数)/テンポ
