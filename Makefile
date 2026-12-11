
CROSSTOS ?= ../raven/sw/purec/src/crosstos
TOOLS    ?= tools/atari
LST      ?= tools/tos404.lst
OUT      ?= out
CC       ?= cc
RAVEN    ?= 1

W       := $(abspath $(OUT))/root
LOG     := $(abspath $(OUT))/log
TOSRUN  := $(abspath $(OUT))/bin/tosrun
ROMIMG  := $(abspath $(OUT))/bin/romimg
PRGIMG  := $(abspath $(OUT))/bin/prgimg

export LC_ALL := C
export TOS_ROOT_PATH := $(W)

PATH_LC := C:\LC\BIN;C:\SLAV;C:\BIN;C:\UTIL
PATH_PC := C:\LC\BIN;C:\PUREC;C:\SLAV;C:\BIN;C:\UTIL

# $(call stage,part,srcdir): a fresh copy of srcdir as $(W)/part
stage = rm -rf $(W)/$(1) && cp -R $(2) $(W)/$(1) && find $(W)/$(1) -type f -exec touch -t 199301010000 {} +

# RAVEN=x after a leading -f file (Lattice make wants options first)
makeargs = $(if $(filter -f,$(firstword $(1))),$(wordlist 1,2,$(1)) RAVEN=$(RAVEN) $(wordlist 3,99,$(1)),RAVEN=$(RAVEN) $(1))

# $(call tosmake,dir,PATH,MACPATH,make args,log): Lattice MAKE.TTP in $(W)/dir
tosmake = @echo '  $(1): make $(4)'; (cd $(W)/$(1) && $(TOSRUN) -e 'PATH=$(2)' -e 'INCLUDE=C:\LC\INCLUDE' -e 'MACPATH=$(3)' \
	$(W)/lc/bin/MAKE.TTP $(call makeargs,$(4)) </dev/null) >>$(LOG)/$(5).log 2>&1 || { tail -30 $(LOG)/$(5).log; exit 1; }

# $(call run,dir,input,prog,log): prog with input on stdin
run = @echo '  $(1): $(notdir $(3))'; (cd $(W)/$(1) && printf '$(2)' | $(TOSRUN) $(3)) >>$(LOG)/$(4).log 2>&1 || { tail -30 $(LOG)/$(4).log; exit 1; }

# $(call ifile,dir,name): case insensitive file name
ifile = "$$(find $(W)/$(1) -maxdepth 1 -iname '$(2)' | head -1)"

srcs = $(shell find $(1) -type f)

.PHONY: all check clean
all: $(OUT)/tos.img $(OUT)/tosram.img $(OUT)/tosram.prg $(OUT)/tosrom.prg

# ------------------------------------------------------------
# host tools
# ------------------------------------------------------------

CROSSTOS_SRC := \
	cpu.c \
	gemdos.c \
	bios.c \
	xbios.c \
	vt52.c \
	paths.c \
	tinyalloc/tinyalloc.c \
	musashi/m68kcpu.c \
	musashi/m68kops.c \
	musashi/m68kdasm.c \
	musashi/softfloat/softfloat.c

CROSSTOS_OBJ := $(addprefix $(OUT)/obj/,$(notdir $(CROSSTOS_SRC:.c=.o)))
vpath %.c $(addprefix $(CROSSTOS)/,$(sort $(dir $(CROSSTOS_SRC))))

$(OUT)/obj/%.o: %.c | $(OUT)/obj
	$(CC) -c -O2 -w -std=gnu99 -I$(CROSSTOS) -I$(CROSSTOS)/tinyalloc -o $@ $<

$(TOSRUN): tools/tosrun.c $(CROSSTOS_OBJ) | $(OUT)/bin
	$(CC) -O2 -w -I$(CROSSTOS) -I$(CROSSTOS)/tinyalloc -o $@ $^

$(ROMIMG): tools/romimg.c | $(OUT)/bin
	$(CC) -O2 -Wall -o $@ $<

$(PRGIMG): tools/prgimg.c | $(OUT)/bin
	$(CC) -O2 -Wall -o $@ $<

$(OUT)/obj $(OUT)/bin:
	mkdir -p $@

# ------------------------------------------------------------
# virtual drive
# ------------------------------------------------------------

$(OUT)/root.done: $(TOSRUN)
	rm -rf $(W) $(LOG) && mkdir -p $(W) $(LOG)
	for d in bin glue inc include lc purec slav util; do ln -s $(abspath $(TOOLS))/$$d $(W)/$$d; done
	cp $(TOOLS)/slav/AS68SYMB.DAT $(W)/
	touch $@

# ------------------------------------------------------------
# BIOS: Lattice make
# ------------------------------------------------------------
$(OUT)/bios.done: $(OUT)/root.done $(call srcs,bios)
	@echo BIOS; rm -f $(LOG)/bios.log
	$(call stage,bios,bios)
	@# MAS rejects clr.l An; replace with suba.l An,An
	perl -pi -e 's/clr\.l\ta([05])/suba.l\ta$$1,a$$1/g' $(W)/bios/startup.s
	perl -pi -e 's/clr\.l\ta5/suba.l\ta5,a5/g' $(W)/bios/xinout.s
	$(call tosmake,bios/dsp,$(PATH_LC),C:\INC\DSP\,dsp.o,bios)
	$(call tosmake,bios/spsound,$(PATH_LC),C:\INC\,spsound.o,bios)
	@# prevent writing todays date into version.s
	touch $(W)/bios/version
	$(call tosmake,bios,$(PATH_LC),C:\INC\,RAM=0 allbios,bios)
	touch $@

$(OUT)/biosram.done: $(OUT)/bios.done
	$(call tosmake,bios,$(PATH_LC),C:\INC\,RAM=1 allbios,bios)
	touch $@

$(OUT)/vdivtg.done: $(OUT)/root.done $(call srcs,bios)
	@echo VDIVTG; rm -f $(LOG)/vdivtg.log
	$(call stage,vdivtg,bios)
	cp $(W)/vdivtg/vdivtg.c $(W)/vdivtg/vtg.c
	$(call tosmake,vdivtg,$(PATH_LC),C:\INC\,vdivtg.o,vdivtg)
	touch $@

# ------------------------------------------------------------
# GEMDOS, Lattice make, PureC pasm
# ------------------------------------------------------------
$(OUT)/gemdos.done: $(OUT)/root.done $(call srcs,gemdos)
	@echo GEMDOS; rm -f $(LOG)/gemdos.log
	$(call stage,gemdos,gemdos)
	$(call tosmake,gemdos,$(PATH_PC),C:\INC\,gemdos.030,gemdos)
	touch $@

# ------------------------------------------------------------
# PIXVDI, Lattice make, makevdi
# ------------------------------------------------------------
$(OUT)/pixvdi.done: $(OUT)/root.done $(OUT)/vdivtg.done $(call srcs,pixvdi)
	@echo PIXVDI; rm -f $(LOG)/pixvdi.log
	$(call stage,pixvdi,pixvdi)
	mkdir $(W)/pixvdi/objs
	cp $(W)/vdivtg/vdivtg.o $(W)/pixvdi/sources/VDIVTG.O
	rm -f $(call ifile,pixvdi/sources,smscreen.prg)
	$(call tosmake,pixvdi/sources,$(PATH_LC),C:\INC\,-f makevdi screen.prg,pixvdi)
	$(call tosmake,pixvdi/sources,$(PATH_LC),C:\INC\,-f makevdi smvdi.o,pixvdi)
	$(call tosmake,pixvdi/sources,$(PATH_LC),C:\INC\,-f makevdi smscreen.prg,pixvdi)
	touch $@

# ------------------------------------------------------------
# AES, Lattice make, makeimg MadMac
# ------------------------------------------------------------
$(OUT)/aes.done: $(OUT)/root.done $(call srcs,aes)
	@echo AES; rm -f $(LOG)/aes.log
	$(call stage,aes,aes)
	@# NEWGLUE leaves stale bytes from the previous country; glue.swe followed spa
	$(call run,aes,spa\rswe\rexit\r,$(W)/glue/NEWGLUE.PRG,aes)
	$(call run,aes,fre\rgrm\rita\rspa\rusa\rexit\r,$(W)/glue/NEWGLUE.PRG,aes)
	@# glue.ita: padding from the 1993-01-19 German resource
	printf '\000\000\014\030' | dd of=$(call ifile,aes,glue.ita) bs=1 seek=5326 conv=notrunc 2>/dev/null
	@# glue.grm: made with SIZEGLUE
	$(call run,aes,grm\rexit\r,$(W)/glue/SIZEGLUE.PRG,aes)
	@# functions.o -> function.o
	perl -pi -e 's/functions\.o/function.o/g' $(W)/aes/makeimg $(W)/aes/makeprg
	@# Swedish in ROM:
	@# perl -pi -e 's|/\*EXTERN\tBYTE\tSWERSC\[\];\*/|EXTERN\tBYTE\tSWERSC[];|; s|USARSC\t\t/\* suppose to be SWEDISH\t\*/|SWERSC\t\t/* SWEDISH\t*/|' $(W)/aes/gemrom.c
	@# perl -pi -e 's/-i glue\.ita _ITARSC -i glue\.spa/-i glue.ita _ITARSC -i glue.swe _SWERSC -i glue.spa/' $(W)/aes/makeimg
	$(call tosmake,aes,$(PATH_LC),C:\INC\,-f makeimg,aes)
	@# Swedish in USA.PRG
	perl -pi -e 's|/\*EXTERN\tBYTE\tSWERSC\[\];\*/|EXTERN\tBYTE\tSWERSC[];|; s|USARSC\t\t/\* suppose to be SWEDISH\t\*/|SWERSC\t\t/* SWEDISH\t*/|' $(W)/aes/gemrom.c
	rm -f $(call ifile,aes,gemrom.oo)
	$(call tosmake,aes,$(PATH_LC),C:\INC\,-f makeprg,aes)
	touch $@

# ------------------------------------------------------------
# ROM
# ------------------------------------------------------------
$(OUT)/tos.img: $(OUT)/bios.done $(OUT)/pixvdi.done $(OUT)/gemdos.done $(OUT)/aes.done $(ROMIMG) $(call srcs,rom)
	@echo ROM; rm -f $(LOG)/rom.log
	$(call stage,rom,rom)
	cp $(call ifile,bios,allbios.owu) $(W)/rom/ALLBIOS.OWU
	cp $(call ifile,pixvdi/sources,smvdi.o) $(W)/rom/SMVDI.O
	cp $(call ifile,gemdos,gemdos.030) $(W)/rom/GEMDOS.030
	cp $(call ifile,aes,ttaesusa.o) $(W)/rom/TTAESUSA.O
	$(call tosmake,rom,$(PATH_LC),C:\INC\,,rom)
	$(ROMIMG) $(call ifile,rom,tos.abs) $(W)/rom/TOS.IMG 524288
	cp $(W)/rom/TOS.IMG $@

# ------------------------------------------------------------
# RAM TOS
# ------------------------------------------------------------
# first link gets the bss size
$(OUT)/ramtos.addr: $(OUT)/biosram.done $(OUT)/pixvdi.done $(OUT)/gemdos.done $(OUT)/aes.done $(call srcs,ramtos)
	@echo RAMTOS; rm -f $(LOG)/ramtos.log
	$(call stage,ramtos,ramtos)
	cp $(call ifile,bios,allbios.awu) $(W)/ramtos/ALLBIOS.AWU
	cp $(call ifile,pixvdi/sources,smvdi.o) $(W)/ramtos/SMVDI.O
	cp $(call ifile,gemdos,gemdos.030) $(W)/ramtos/GEMDOS.030
	cp $(call ifile,aes,ttaesusa.o) $(W)/ramtos/TTAESUSA.O
	$(call tosmake,ramtos,$(PATH_LC),C:\INC\,ADDR=400,ramtos)
	bss=$$(od -An -tx1 -j10 -N4 $(call ifile,ramtos,tos.abs) | tr -d ' \n') && \
		printf '%x\n' $$(((0x400 + 0x$$bss + 3) & ~3)) >$@
	rm -f $(call ifile,ramtos,tos.abs)

$(OUT)/tosram.img: $(OUT)/ramtos.addr $(ROMIMG)
	$(call tosmake,ramtos,$(PATH_LC),C:\INC\,ADDR=$(shell cat $(OUT)/ramtos.addr),ramtos)
	$(ROMIMG) $(call ifile,ramtos,tos.abs) $(W)/ramtos/TOS.IMG
	cp $(W)/ramtos/TOS.IMG $@

$(OUT)/tosram.prg: $(OUT)/tosram.img $(PRGIMG)
	$(call tosmake,ramtos,$(PATH_LC),C:\INC\,loader.prg,ramtos)
	$(PRGIMG) $(call ifile,ramtos,loader.prg) $< $@

# rom image in tt-ram, mapped at $e00000 (raven)
$(OUT)/tosrom.prg: $(OUT)/tos.img $(OUT)/ramtos.addr $(PRGIMG)
	$(call tosmake,ramtos,$(PATH_LC),C:\INC\,romload.prg,ramtos)
	$(PRGIMG) $(call ifile,ramtos,romload.prg) $< $@

check: all
	sh tools/check.sh $(LST) $(W)

clean:
	rm -rf $(OUT)
