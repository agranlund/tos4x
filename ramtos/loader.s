	.text
start:
	move.l	4(sp),a5		; basepage
	lea	stacktop,sp
	move.l	$c(a5),d0		; text + data + bss + basepage
	add.l	$14(a5),d0
	add.l	$1c(a5),d0
	add.l	#$100,d0
	move.l	d0,-(sp)
	move.l	a5,-(sp)
	clr.w	-(sp)
	move.w	#$4a,-(sp)		; Mshrink
	trap	#1
	lea	12(sp),sp

; verify image
	move.l	imgsize,d0
	cmp.l	#$54494d47,d0		; 'TIMG'
	beq	badimg
	cmp.l	#34+48,d0
	blt	badimg
	lea	image,a0
	cmp.w	#$46fc,(a0)			; move.w #$2700.sr
	bne	badimg
	cmp.b	#$60,34(a0)			; bra
	bne	badimg

; already running?
	pea	sysbase
	move.w	#$26,-(sp)		; Supexec
	trap	#14
	addq.l	#6,sp
	cmp.l	image+34+8,d0
	beq	running

; top of largest free block
	moveq	#-1,d0
	bsr	malloc
	move.l	d0,d7
	cmp.l	imgsize,d7
	blt	nomem
	move.l	d7,d0
	bsr	malloc
	tst.l	d0
	ble	nomem
	add.l	d7,d0
	sub.l	imgsize,d0
	sub.l	#16,d0
	and.w	#-4,d0
	move.l	d0,place
; must be above os_beg + size - 34
	move.l	image+34+8,d0
	add.l	imgsize,d0
	sub.l	#34,d0
	cmp.l	place,d0
	bhi	nomem

; copy image
	lea	image,a0
	move.l	place,a1
	move.l	imgsize,d0
	addq.l	#3,d0
	lsr.l	#2,d0
copy:
	move.l	(a0)+,(a1)+
	subq.l	#1,d0
	bne	copy

	pea	go_super
	move.w	#$26,-(sp)		; Supexec
	trap	#14
go_super:
	move.w	#$2700,sr
	moveq	#0,d1
	move.l	$5a0.w,d0		; _p_cookies
	beq	gocache
	move.l	d0,a0
cookie:
	move.l	(a0)+,d0
	beq	gocache
	cmp.l	#$5f435055,d0		; '_CPU'
	beq	cpufound
	addq.l	#4,a0
	bra	cookie
cpufound:
	move.l	(a0),d1
gocache:
	cmp.l	#20,d1
	blt	gostart
	cmp.l	#40,d1
	blt	go030
	nop
	dc.w	$f4f8			; cpusha bc
	nop
	bra	gostart
go030:
	move.l	#$0808,d0
	dc.w	$4e7b,$0002		; movec d0,cacr
gostart:
.if RAVEN
	clr.w	$59e.w			; _longframe = 0, else tos does cold reset
.endif
	move.l	place,a0
	jmp	(a0)

sysbase:
	move.l	$4f2.w,d0
	rts

malloc:
	move.l	d0,-(sp)
	move.w	#$48,-(sp)		; Malloc
	trap	#1
	addq.l	#6,sp
	rts

running:
	pea	msgrun
	move.w	#9,-(sp)		; Cconws
	trap	#1
	addq.l	#6,sp
	clr.w	-(sp)			; Pterm0
	trap	#1
badimg:
	lea	msgimg,a0
	bra	fail
nomem:
	lea	msgmem,a0
fail:
	move.l	a0,-(sp)
	move.w	#9,-(sp)		; Cconws
	trap	#1
	addq.l	#6,sp
	move.w	#1,-(sp)		; Cconin
	trap	#1
	addq.l	#2,sp
	move.w	#1,-(sp)
	move.w	#$4c,-(sp)		; Pterm
	trap	#1

	.data
msgimg:	dc.b	13,10,'TOSRAM: no RAM TOS image',13,10,0
msgmem:	dc.b	13,10,'TOSRAM: not enough memory above the OS',13,10,0
msgrun:	dc.b	13,10,'TOSRAM: running',13,10,0
	.even
imgsize:	dc.l	$54494d47	; 'TIMG', must be last in data

	.bss
	.even
place:	ds.l	1
	ds.l	256
stacktop:
image:					; must be last in bss
