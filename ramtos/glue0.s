; copy osimg to os_beg and jump to it
	.globl	endaesbss
	.text
	move.w	#$2700,sr
	lea	osimg(pc),a0
	move.l	8(a0),a1		; os_beg
	move.l	a1,a2
	move.l	#endaesbss,a3
copy:	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	cmp.l	a3,a1
	blt	copy
	jmp	(a2)
osimg:
