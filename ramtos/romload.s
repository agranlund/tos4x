* RAVEN: load rom image to top of tt-ram, map it at $e00000 and boot it

RVMAP	equ	$ac		; mmu_Map(log,phys,size,flags)
RVINVAL	equ	$b4		; mmu_Invalid(log,size)
RVFLUSH	equ	$b8		; mmu_Flush()
RVPDESC	equ	$bc		; mmu_GetPageDescriptor(log)
ROMSIZE	equ	$80000
ROMFLG	equ	$0f		; readonly, writethrough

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
	cmp.l	#ROMSIZE,imgsize
	bne	badimg
	lea	image,a0
	cmp.b	#$60,(a0)		; bra
	bne	badimg
	cmp.l	#$e00000,8(a0)		; os_beg
	bne	badimg

; loader must be in st-ram, last tt-ram mb gets hidden
	cmp.l	#$01000000,a5
	bhs	nottram

; raven bios table + _ramtop
	pea	getinfo
	move.w	#$26,-(sp)		; Supexec
	trap	#14
	addq.l	#6,sp
	tst.l	rvbios
	beq	noraven
	move.l	ramtop,d0
	cmp.l	#$01100000,d0		; need 1mb+ tt-ram
	blo	nomem
	sub.l	#ROMSIZE+$1000,d0	; last mb, clear of first/last page
	move.l	d0,place

	pea	go_super
	move.w	#$26,-(sp)		; Supexec
	trap	#14
go_super:
	move.w	#$2700,sr
	lea	stacktop,sp
	move.l	rvbios,a6

; copy image
	lea	image,a0
	move.l	place,a1
	move.l	#ROMSIZE/16-1,d0
copy:
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	dbra	d0,copy
	nop
	dc.w	$f4f8			; cpusha bc
	nop

; physical address
	move.l	place,-(sp)
	move.l	RVPDESC(a6),a0
	jsr	(a0)
	addq.l	#4,sp
	move.l	d0,a0
	move.l	(a0),d7
	and.w	#$f000,d7

; map $e00000 + $e80000 mirror, 24 and 32 bit (as bootrom)
	lea	maps,a5
	moveq	#4-1,d6
map:
	pea	ROMFLG
	pea	ROMSIZE
	move.l	d7,-(sp)
	move.l	(a5)+,-(sp)
	move.l	RVMAP(a6),a0
	jsr	(a0)
	lea	16(sp),sp
	dbra	d6,map

; hide last tt-ram mb from the new os (berr ends its probe)
	pea	$100000
	move.l	place,d0
	and.l	#$fff00000,d0
	move.l	d0,-(sp)
	move.l	RVINVAL(a6),a0
	jsr	(a0)
	addq.l	#8,sp
	move.l	RVFLUSH(a6),a0
	jsr	(a0)

	nop
	dc.w	$f4f8			; cpusha bc
	nop
	clr.l	$420.w			; memvalid
	clr.l	$43a.w			; memval2
	clr.l	$51a.w			; memval3
	clr.l	$426.w			; resvalid
	clr.w	$59e.w			; _longframe = 0, else tos does a cold reset
	jmp	$00e00000

getinfo:
	move.l	$5a4.w,ramtop		; _ramtop
	move.l	$5a0.w,d0		; _p_cookies
	beq	gi_x
	move.l	d0,a0
gi_1:
	move.l	(a0)+,d0
	beq	gi_x
	cmp.l	#$5241564e,d0		; 'RAVN'
	beq	gi_2
	addq.l	#4,a0
	bra	gi_1
gi_2:
	move.l	(a0),rvbios
gi_x:
	rts

badimg:
	lea	msgimg,a0
	bra	fail
noraven:
	lea	msgrv,a0
	bra	fail
nottram:
	lea	msgst,a0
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
maps:	dc.l	$00e00000,$00e80000,$ffe00000,$ffe80000
msgimg:	dc.b	13,10,'TOSROM: no ROM image',13,10,0
msgrv:	dc.b	13,10,'TOSROM: no RAVN cookie',13,10,0
msgst:	dc.b	13,10,'TOSROM: must run from ST-RAM',13,10,0
msgmem:	dc.b	13,10,'TOSROM: needs 1MB+ TT-RAM',13,10,0
	.even
imgsize:	dc.l	$54494d47	; 'TIMG', must be last in data

	.bss
	.even
rvbios:	ds.l	1
ramtop:	ds.l	1
place:	ds.l	1
	ds.l	1024
stacktop:
image:					; must be last in bss
