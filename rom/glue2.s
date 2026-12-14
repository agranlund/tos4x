; GEM magic, end of the AES bss, AES start, ROM PRG
	.globl	the_magic
	.globl	endaesbss
	.globl	gemstart
	.globl	romsize
	.globl	romprg
romsize	equ	ROMKB*1024
	.text
the_magic:
	dc.l	$87654321
	dc.l	endaesbss
	dc.l	gemstart
	.data
	.even
romprg:			; PRG appended by romimg -p
	.bss
endaesbss:
