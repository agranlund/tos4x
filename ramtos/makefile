# RAVEN: TOS 4.04 as a RAM TOS, the 4.92 RAM TOS recipe: glue0 (the loader) first, text and
# data after it at $(ADDR), bss at $400.  ADDR must be $400 + the bss size; the host Makefile
# links once to learn it.  glue2 puts endaesbss in the data, so the image ends with it.
# The host Makefile then writes text and data to tos.img (romimg, no fill, no CRC).
# tosram.prg loads and starts it under a running TOS (loader.s).

PARTS = glue0.o allbios.awu smvdi.o gemdos.030 glue1.o ttaesusa.o glue2.o

tos.abs: $(PARTS)
	aln -a $(ADDR) xt 400 -o tos.abs $(PARTS)

tosram.prg: loader.o
	aln -o tosram.prg loader.o

loader.o: loader.s
	mac loader.s

glue0.o: glue0.s
	mac glue0.s

glue1.o: glue1.s
	mac glue1.s

glue2.o: glue2.s
	mac glue2.s
