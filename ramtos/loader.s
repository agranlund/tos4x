; RAVEN: TOSRAM.PRG, starts a RAM TOS image under a running TOS (Falcon, TT).
;   TOSRAM.PRG [image]      default TOSRAM.IMG in the current directory, then \AUTO\TOSRAM.IMG
; The image goes to the top of the largest free block, above the area glue0 copies the OS to
; (os_beg up to endaesbss), so glue0 never overwrites itself. It is entered in supervisor mode
; with interrupts and caches off. The RAM TOS keeps the memory configuration of the running one.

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

; the name: the command line, up to a blank, else the defaults
	lea	$80(a5),a0
	moveq	#0,d1
	move.b	(a0)+,d1
	cmp.w	#126,d1
	bhi	defname
	lea	argname,a1
	move.l	a1,a2
	bra	argnext
argcopy:
	move.b	(a0)+,d0
	cmp.b	#' ',d0
	bls	argend
	move.b	d0,(a1)+
argnext:
	dbra	d1,argcopy
argend:
	clr.b	(a1)
	cmp.l	a1,a2
	beq	defname
	move.l	a2,a0
	bsr	fopen
	bpl	opened
	bra	nofile
defname:
	lea	name1,a0
	bsr	fopen
	bpl	opened
	lea	name2,a0
	bsr	fopen
	bmi	nofile
opened:
	move.w	d0,fh

; the size, then the image at the top of the largest free block
	move.w	#2,-(sp)		; Fseek(0, fh, 2)
	move.w	fh,-(sp)
	clr.l	-(sp)
	move.w	#$42,-(sp)
	trap	#1
	lea	10(sp),sp
	move.l	d0,size
	ble	badimg
	clr.w	-(sp)			; Fseek(0, fh, 0)
	move.w	fh,-(sp)
	clr.l	-(sp)
	move.w	#$42,-(sp)
	trap	#1
	lea	10(sp),sp

	moveq	#-1,d0			; Malloc(-1), Malloc(largest)
	bsr	malloc
	move.l	d0,d7
	cmp.l	size,d7
	blt	nomem
	move.l	d7,d0
	bsr	malloc
	tst.l	d0
	ble	nomem
	add.l	d7,d0
	sub.l	size,d0
	and.w	#-4,d0
	move.l	d0,place

	move.l	place,-(sp)		; Fread(fh, size, place)
	move.l	size,-(sp)
	move.w	fh,-(sp)
	move.w	#$3f,-(sp)
	trap	#1
	lea	12(sp),sp
	cmp.l	size,d0
	bne	badimg
	move.w	fh,-(sp)		; Fclose
	move.w	#$3e,-(sp)
	trap	#1
	addq.l	#4,sp

; glue0 (move.w #$2700,sr) and the OS header (bra) behind it
	move.l	place,a0
	cmp.w	#$46fc,(a0)
	bne	badimg
	cmp.b	#$60,34(a0)
	bne	badimg
; already running (the AUTO folder again under the RAM TOS): leave it
	pea	sysbase			; Supexec(sysbase)
	move.w	#$26,-(sp)
	trap	#14
	addq.l	#6,sp
	move.l	place,a0
	cmp.l	34+8(a0),d0
	beq	running
; the OS runs from os_beg up to os_beg + size - 34; the image must lie above that
	move.l	34+8(a0),d0
	add.l	size,d0
	sub.l	#34,d0
	cmp.l	place,d0
	bhi	nomem

	pea	go			; Supexec(go), no return
	move.w	#$26,-(sp)
	trap	#14

; ---- in supervisor mode
go:
	move.w	#$2700,sr
	moveq	#0,d1			; _CPU cookie, 0 if none
	move.l	$5a0.w,d0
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
	dc.w	$f4f8			; cpusha bc
	moveq	#0,d0
	bra	gocacr
go030:
	move.l	#$0808,d0		; clear and disable both caches
gocacr:
	dc.w	$4e7b,$0002		; movec d0,cacr
gostart:
	move.l	place,a0
	jmp	(a0)

sysbase:
	move.l	$4f2.w,d0
	rts

; ---- subroutines: fopen a0 = name -> d0 = handle (N set on error); malloc d0 -> d0
fopen:
	clr.w	-(sp)
	move.l	a0,-(sp)
	move.w	#$3d,-(sp)
	trap	#1
	addq.l	#8,sp
	tst.l	d0
	rts

malloc:
	move.l	d0,-(sp)
	move.w	#$48,-(sp)
	trap	#1
	addq.l	#6,sp
	rts

; ---- errors
running:
	pea	msgrun			; Cconws, Pterm0
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	clr.w	-(sp)
	trap	#1
nofile:
	lea	msgfile,a0
	bra	fail
badimg:
	lea	msgimg,a0
	bra	fail
nomem:
	lea	msgmem,a0
fail:
	move.l	a0,-(sp)		; Cconws
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	move.w	#1,-(sp)		; Cconin
	trap	#1
	addq.l	#2,sp
	move.w	#1,-(sp)		; Pterm(1)
	move.w	#$4c,-(sp)
	trap	#1

	.data
name1:	dc.b	'TOSRAM.IMG',0
name2:	dc.b	92,'AUTO',92,'TOSRAM.IMG',0
msgfile:	dc.b	13,10,'TOSRAM: no TOSRAM.IMG',13,10,0
msgimg:	dc.b	13,10,'TOSRAM: not a RAM TOS image',13,10,0
msgmem:	dc.b	13,10,'TOSRAM: not enough memory above the OS',13,10,0
msgrun:	dc.b	13,10,'TOSRAM: running',13,10,0

	.bss
	.even
fh:	ds.w	1
size:	ds.l	1
place:	ds.l	1
argname:	ds.b	128
	.even
	ds.l	256
stacktop:
