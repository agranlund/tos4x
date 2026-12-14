* load embedded rom image in top of tt-ram, pmmu mapped to e00000.

RVCOFF		equ	$a4		; cache_Off()
RVCFLUSH	equ	$a8		; cache_Flush()
RVMAP		equ	$ac		; mmu_Map(log,phys,size,flags)
RVINVAL		equ	$b4		; mmu_Invalid(log,size)
RVFLUSH		equ	$b8		; mmu_Flush()
RVPDESC		equ	$bc		; mmu_GetPageDescriptor(log)
ROMFLG		equ	$0f		; readonly, writethrough
ROMSIZE		equ	ROMKB*1024

.if ROMSIZE>$80000
NMAPS		equ	2
.else
NMAPS		equ	4
.endif

	.text
start:
	move.l	4(sp),a5			; basepage
	lea		stacktop,sp
	move.l	$10(a5),d0			; image: img_data to end of data
	add.l	$14(a5),d0
	sub.l	#img_data,d0
	move.l	d0,img_len
	move.l	$c(a5),d0			; text + data + bss + basepage
	add.l	$14(a5),d0
	add.l	$1c(a5),d0
	add.l	#$100,d0
	move.l	d0,-(sp)
	move.l	a5,-(sp)
	clr.w	-(sp)
	move.w	#$4a,-(sp)			; Mshrink()
	trap	#1
	lea		12(sp),sp

	pea		super
	move.w	#$26,-(sp)			; Supexec()
	trap	#14
	addq.l	#6,sp
	clr.w	-(sp)				; Pterm0()
	trap	#1

super:
; raven bios table
	move.l	$5a0.w,a0			; _p_cookies
cookie:
	move.l	(a0)+,d0
	beq		exit
	cmp.l	#$5241564e,d0		; 'RAVN'
	addq.l	#4,a0
	bne		cookie
	move.l	-4(a0),a6

; bail if current rom is softloaded already
	move.l	$4f2.w,a0			; _sysbase
	move.l	8(a0),-(sp)			; os_beg
	move.l	RVPDESC(a6),a0		; mmu_GetPageDescriptor(os_beg)
	jsr		(a0)
	addq.l	#4,sp
	move.l	d0,a0
	cmp.l	#$40000000,(a0)
	blo		exit

; target address in logical ram
	move.w	#$2700,sr
	move.l	$5a4.w,d0			; _ramtop
	sub.l	#ROMSIZE,d0
	move.l	d0,ram_log

; fill with $ff, copy rom
	move.l	d0,a1
	moveq	#-1,d1
	move.l	#ROMSIZE/16-1,d0
fill:
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	move.l	d1,(a1)+
	dbra	d0,fill

	move.l	ram_log,a1
	lea		img_data,a0
	move.l	img_len,d0
	lsr.l	#4,d0
	subq.l	#1,d0
copy:
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	dbra	d0,copy

; init lowram
	lea		img_data,a0
	move.l	(a0)+,0.w
	move.l	(a0),4.w
	lea		8.w,a0
lowram:
	clr.l	(a0)+
	cmp.w	#$1000,a0
	bne		lowram

; get physical ram address
	move.l	ram_log,-(sp)
	move.l	RVPDESC(a6),a0		; mmu_GetPageDescriptor(ram_log)
	jsr		(a0)
	addq.l	#4,sp
	move.l	d0,a0
	move.l	(a0),d7
	and.w	#$f000,d7

; map logical $e00000
	lea		maps,a5
	moveq	#NMAPS-1,d6
map:
	pea		ROMFLG
	pea		ROMSIZE
	move.l	d7,-(sp)
	move.l	(a5)+,-(sp)
	move.l	RVMAP(a6),a0		; mmu_Map(log, phys, size, flags)
	jsr		(a0)
	lea		16(sp),sp
	dbra	d6,map

; invalidate logical ram location
	pea		$100000
	move.l	ram_log,d0
	and.l	#$fff00000,d0
	move.l	d0,-(sp)
	move.l	RVINVAL(a6),a0		; mmu_Invalid(ram_log, 1MB);
	jsr		(a0)
	addq.l	#8,sp

; flush and go
	move.l	RVFLUSH(a6),a0		; mmu_Flush()
	jsr		(a0)
	move.l	RVCFLUSH(a6),a0		; cache_Flush()
	jsr		(a0)
	move.l	RVCOFF(a6),a0		; cache_Off()
	jsr		(a0)
	jmp	$00e00000

exit:
	rts

	.data
	.even
maps:
	dc.l	$00e00000
	dc.l	$ffe00000
.if NMAPS=4
	dc.l	$00e80000
	dc.l	$ffe80000
.endif

	.bss
	.even
ram_log:
	ds.l	1
img_len:
	ds.l	1

	ds.l	1024
stacktop:
img_data:	; must be last in bss
