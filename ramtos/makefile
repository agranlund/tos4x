ifndef RAVEN
RAVEN=1
endif

PARTS = glue0.o allbios.awu smvdi.o gemdos.030 glue1.o ttaesusa.o glue2.o

tos.abs: $(PARTS)
	aln -a $(ADDR) xt 400 -o tos.abs $(PARTS)

loader.prg: loader.o
	aln -o loader.prg loader.o

loader.o: loader.s
	mac -dRAVEN=$(RAVEN) loader.s
romload.prg: romload.o
	aln -o romload.prg romload.o

romload.o: romload.s
	mac -dRAVEN=$(RAVEN) romload.s

glue0.o: glue0.s
	mac -dRAVEN=$(RAVEN) glue0.s

glue1.o: glue1.s
	mac -dRAVEN=$(RAVEN) glue1.s

glue2.o: glue2.s
	mac -dRAVEN=$(RAVEN) glue2.s
