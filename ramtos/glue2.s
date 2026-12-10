	.globl	the_magic
	.globl	endaesbss
	.globl	gemstart
	.text
the_magic:
	dc.l	$87654321
	dc.l	endaesbss
	dc.l	gemstart
	.data
endaesbss:
	dc.b	'kbad'
