# TOS 4 ROM image: BIOS, VDI, GEMDOS and AES linked at $E00000, bss at $400.

ifndef RAVEN
RAVEN=1
endif

# ttaesusa.o (aes/, AES 3.40) or aes40usa.o (multitos/, AES 4.10)
ifndef AES
AES=ttaesusa.o
endif

ifndef ROMKB
ROMKB=512
endif

PARTS = allbios.owu smvdi.o gemdos.030 glue1.o $(AES) glue2.o

tos.abs: $(PARTS)
	aln -a e00000 xt 400 -o tos.abs $(PARTS)

glue1.o: glue1.s
	mac -dRAVEN=$(RAVEN) glue1.s

glue2.o: glue2.s
	mac -dRAVEN=$(RAVEN) -dROMKB=$(ROMKB) glue2.s

romload.prg: romload.o
	aln -o romload.prg romload.o

romload.o: romload.s
	mac -dRAVEN=$(RAVEN) -dROMKB=$(ROMKB) romload.s
