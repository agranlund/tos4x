
CROSSTOS ?= ../raven/sw/purec/src/crosstos
TOOLS    ?= tools/atari
CC       ?= cc
RAVEN    ?= 1
ifeq ($(RAVEN),1)
AES      ?= 340
else
AES      ?= 410
endif

ifeq ($(RAVEN),1)
TARGET   := raven
else
TARGET   := falcon
endif
OUT      ?= out/$(TARGET)
BIN      ?= bin/$(TARGET)
# raven roms are rom packages: trimmed, no padding to ROMKB
ROMTRIM  := $(if $(filter 1,$(RAVEN)),-t)

W       := $(abspath $(OUT))/root
LOG     := $(abspath $(OUT))/log
XTOS    := $(abspath $(OUT))/bin/xtos
ROMIMG  := $(abspath $(OUT))/bin/romimg
PRGIMG  := $(abspath $(OUT))/bin/prgimg

ROMPRG_OUT	:= $(BIN)/tos404.prg
ROMIMG_OUT	:= $(BIN)/tos404.img
AESPRG_OUT	:= $(BIN)/aes340.prg
MINT_OUT	:= $(BIN)/mint.prg

# AES 3.40 (aes/) or AES 4.10 (multitos/, MultiTOS 1.08), mt: + MiNT
ifeq ($(AES),410)
AESDIR		:= multitos
AESOBJ		:= aes40usa.o
ROMKB		:= 1024
MTOS		:= 1
BIOSDIR		:= bios500
ROMPRG_OUT	:= $(BIN)/tos500.prg
ROMIMG_OUT	:= $(BIN)/tos500.img
ROMABS		:= $(OUT)/tos500.abs
ROMMT_PRG	:= $(BIN)/tos500mt.prg
ROMMT_IMG	:= $(BIN)/tos500mt.img
AESPRG_OUT	:= $(BIN)/aes410.prg
AESPRG		:= gem.sys
else
AESDIR		:= aes
AESOBJ		:= ttaesusa.o
AESPRG		:= usa.prg
ROMKB		:= 512
MTOS		:= 0
BIOSDIR		:= bios
endif

export LC_ALL := C
export TOS_ROOT_PATH := $(W)

PATH_LC := C:\LC\BIN;C:\SLAV;C:\BIN;C:\UTIL
PATH_PC := C:\LC\BIN;C:\PUREC;C:\SLAV;C:\BIN;C:\UTIL

# $(call stage,part,srcdir): a fresh copy of srcdir as $(W)/part
stage = rm -rf $(W)/$(1) && cp -R $(2) $(W)/$(1) && find $(W)/$(1) -type f -exec touch -t 199301010000 {} +

# RAVEN=x after a leading -f file (Lattice make wants options first)
makeargs = $(if $(filter -f,$(firstword $(1))),$(wordlist 1,2,$(1)) RAVEN=$(RAVEN) $(wordlist 3,99,$(1)),RAVEN=$(RAVEN) $(1))

# $(call tosmake,dir,PATH,MACPATH,make args,log): Lattice MAKE.TTP in $(W)/dir
tosmake = @echo '  $(1): make $(4)'; (cd $(W)/$(1) && $(XTOS) -e 'PATH=$(2)' -e 'INCLUDE=C:\LC\INCLUDE' -e 'MACPATH=$(3)' \
	$(W)/lc/bin/MAKE.TTP $(call makeargs,$(4)) </dev/null) >>$(LOG)/$(5).log 2>&1 || { tail -30 $(LOG)/$(5).log; exit 1; }

# $(call run,dir,input,prog,log): prog with input on stdin
run = @echo '  $(1): $(notdir $(3))'; (cd $(W)/$(1) && printf '$(2)' | $(XTOS) $(3)) >>$(LOG)/$(4).log 2>&1 || { tail -30 $(LOG)/$(4).log; exit 1; }

# $(call ifile,dir,name): case insensitive file name
ifile = "$$(find $(W)/$(1) -maxdepth 1 -iname '$(2)' | head -1)"

srcs = $(shell find $(1) -type f)

.PHONY: all clean
# no AES= given: every variant of the target, one at a time (they share $(W)/rom)
# falcon: aes 4.10 only (aes 3.40 is in its rom), no romload
ifeq ($(origin AES),file)
all:
	@for a in $(if $(filter 1,$(RAVEN)),340) 410; do echo "== $(TARGET) AES=$$a"; \
		$(MAKE) --no-print-directory AES=$$a || exit 1; done
else ifeq ($(RAVEN),1)
all: $(ROMIMG_OUT) $(ROMPRG_OUT) $(ROMMT_IMG) $(ROMMT_PRG) $(if $(filter 340,$(AES)),$(AESPRG_OUT))
else
all: $(if $(filter 410,$(AES)),$(ROMIMG_OUT) $(ROMMT_IMG))
endif

# disk MultiTOS for any TOS 4: \AUTO\MINT.PRG + GEM= in \MULTITOS\MINT.CNF
.PHONY: multitos
multitos:
	@$(MAKE) --no-print-directory AES=410 $(BIN)/aes410.prg $(MINT_OUT)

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

$(XTOS): $(CROSSTOS)/xtos.c $(CROSSTOS_OBJ) | $(OUT)/bin
	$(CC) -O2 -w -I$(CROSSTOS) -I$(CROSSTOS)/tinyalloc -o $@ $^

$(ROMIMG): tools/romimg.c | $(OUT)/bin
	$(CC) -O2 -Wall -o $@ $<

$(PRGIMG): tools/prgimg.c | $(OUT)/bin
	$(CC) -O2 -Wall -o $@ $<

$(OUT)/obj $(OUT)/bin $(BIN):
	mkdir -p $@

# ------------------------------------------------------------
# virtual drive
# ------------------------------------------------------------

$(OUT)/root.done: $(XTOS)
	rm -rf $(W) $(LOG) && mkdir -p $(W) $(LOG)
	for d in bin glue inc include lc mtos purec slav util; do ln -s $(abspath $(TOOLS))/$$d $(W)/$$d; done
	cp $(TOOLS)/slav/AS68SYMB.DAT $(W)/
	touch $@

# ------------------------------------------------------------
# BIOS: Lattice make, per AES (MTOS: version 5.00 instead of 4.04)
# ------------------------------------------------------------
$(OUT)/$(BIOSDIR).done: $(OUT)/root.done $(call srcs,bios)
	@echo BIOS MTOS=$(MTOS); rm -f $(LOG)/$(BIOSDIR).log
	$(call stage,$(BIOSDIR),bios)
	@# MAS rejects clr.l An; replace with suba.l An,An
	perl -pi -e 's/clr\.l\ta([05])/suba.l\ta$$1,a$$1/g' $(W)/$(BIOSDIR)/startup.s
	perl -pi -e 's/clr\.l\ta5/suba.l\ta5,a5/g' $(W)/$(BIOSDIR)/xinout.s
	$(call tosmake,$(BIOSDIR)/dsp,$(PATH_LC),C:\INC\DSP\,dsp.o,$(BIOSDIR))
	$(call tosmake,$(BIOSDIR)/spsound,$(PATH_LC),C:\INC\,spsound.o,$(BIOSDIR))
	@# prevent writing todays date into version.s
	touch $(W)/$(BIOSDIR)/version
	$(call tosmake,$(BIOSDIR),$(PATH_LC),C:\INC\,RAM=0 MTOS=$(MTOS) allbios,$(BIOSDIR))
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

$(AESPRG_OUT): $(OUT)/$(AESDIR).done | $(BIN)
	cp $(call ifile,$(AESDIR),$(AESPRG)) $@

# ------------------------------------------------------------
# AES 4.10, Lattice make, makegem
# ------------------------------------------------------------
AESBIND := header apexit aptplay apfind apread aptreco apwrite evbutto evdclic evkeybd \
	evmesag evmouse evmulti evtimer fmalert fmbutton fmcente fmdial fmdo fmerror \
	fmkeybd fsinput fsexinpu grdragb grgrowb grhandl grmbox grmksta grmouse grrubbo \
	grshrin grslide grwatch mnbar mnichec mnienab mnregis mntext mnattach mnpopup \
	mnistart mnsetting mntnorm obadd obchang obdelet obdraw obedit obsysvar obfind \
	oboffse oborder rccopy rcequal rcinter rcunion rsfree rsgaddr rsload rsobfix \
	rssaddr scread scwrite shenvrn shfind shget shput shread shwrite wncalc \
	wnclose wncreat wndelet wnfind wnget wnopen wnset wnupdat wmnew apterm \
	apsearch rsfixit min max obgclip
ADDQ := s/add \#1,/addq \#1,/g; s/add\.l \#1,/addq.l \#1,/g; s/move \#1,R0/moveq \#1,R0/g

# $(call xrun,dir,cmd,log): cmd in $(W)/dir
xrun = (cd $(W)/$(1) && $(2)) >>$(LOG)/$(3).log 2>&1 || { tail -30 $(LOG)/$(3).log; exit 1; }

$(OUT)/multitos.done: $(OUT)/root.done $(call srcs,multitos)
	@echo MULTITOS; rm -f $(LOG)/multitos.log
	$(call stage,multitos,multitos)
	@# aesbin73: Alcyon C and MadMac per member, with the addq/moveq forms of the lost original assembler
	@echo '  multitos/aesbind: aesbin73'
	@$(call xrun,multitos/aesbind,for m in $(AESBIND); do \
		$(XTOS) $(W)/bin/CP68.TTP -I 'C:\MULTITOS\AESBIND\' $$m.c $$m.i && \
		$(XTOS) $(W)/bin/C068.TTP $$m.i $$m.1 $$m.2 $$m.3 -f && \
		$(XTOS) $(W)/bin/C168.TTP $$m.1 $$m.2 $$m.s && \
		perl -pi -e '$(ADDQ)' $$m.s && \
		$(XTOS) $(W)/slav/MAC.PRG -6 $$m.s || exit 1; done && \
		echo $(AESBIND:=.o) | xargs -n 10 $(XTOS) $(W)/bin/AR68.PRG r aesbin73 && \
		$(XTOS) $(W)/slav/DOINDEX.PRG aesbin73 && \
		cp aesbin73 aesbin73.ndx ..,multitos)
	@# resource glue; Spanish left out of the ROM, as TOS 5.00
	@echo '  multitos: superglu'
	@$(call xrun,multitos,for c in usa grm fre ita; do $(XTOS) $(W)/mtos/SUPERGLU.PRG -c $$c || exit 1; done,multitos)
	perl -pi -e 's/\$$\(RSC4\) \$$\(RSC6\)/\$$(RSC4)/g; s/ -i \$$\(RSC6\) _SPARSC//g' $(W)/multitos/makegem
	perl -pi -e 's/\*\)SPARSC,/*)USARSC,/' $(W)/multitos/deskrom.c
	@# makegem links with the MultiTOS aln
	cp $(W)/mtos/ALN.TOS $(W)/multitos/ALN.TOS
	$(call tosmake,multitos,C:\MULTITOS;C:\UTIL;C:\LC\BIN;C:\SLAV,C:\INC\,-f makegem aes40usa.o,multitos)
	@# gem.sys: PRGFLAGS.TTP hangs, so prgflags 7 is set here
	perl -pi -e 's/^\t+prgflags .*\n//' $(W)/multitos/makegem
	$(call tosmake,multitos,C:\MULTITOS;C:\UTIL;C:\LC\BIN;C:\SLAV,C:\INC\,-f makegem gem.sys,multitos)
	printf '\000\000\000\007' | dd of=$(call ifile,multitos,gem.sys) bs=1 seek=22 conv=notrunc 2>/dev/null
	touch $@

# ------------------------------------------------------------
# ROM
# ------------------------------------------------------------
$(ROMIMG_OUT): $(OUT)/$(BIOSDIR).done $(OUT)/pixvdi.done $(OUT)/gemdos.done $(OUT)/$(AESDIR).done $(ROMIMG) $(call srcs,rom) | $(BIN)
	@echo ROM; rm -f $(LOG)/rom.log
	$(call stage,rom,rom)
	cp $(call ifile,$(BIOSDIR),allbios.owu) $(W)/rom/ALLBIOS.OWU
	cp $(call ifile,pixvdi/sources,smvdi.o) $(W)/rom/SMVDI.O
	cp $(call ifile,gemdos,gemdos.030) $(W)/rom/GEMDOS.030
	cp $(call ifile,$(AESDIR),$(AESOBJ)) $(W)/rom/$(AESOBJ)
	$(call tosmake,rom,$(PATH_LC),C:\INC\,AES=$(AESOBJ) ROMKB=$(ROMKB),rom)
	$(ROMIMG) $(ROMTRIM) $(call ifile,rom,tos.abs) $(W)/rom/TOS.IMG $$(($(ROMKB)*1024))
	cp $(W)/rom/TOS.IMG $@
	$(if $(ROMABS),cp $(call ifile,rom,tos.abs) $(ROMABS))

# same rom + MiNT kernel, run after the AUTO pass (startup.s romexec)
# own copy of tos.abs: $(W)/rom is shared with the aes 3.40 build
$(ROMMT_IMG): $(ROMIMG_OUT) $(OUT)/mintrom.prg $(ROMIMG) | $(BIN)
	$(ROMIMG) -p $(OUT)/mintrom.prg $(ROMTRIM) $(ROMABS) $@ $$(($(ROMKB)*1024))

# rom image in tt-ram, mapped at $e00000 (raven)
# ------------------------------------------------------------
# ROM as program
# ------------------------------------------------------------
$(ROMPRG_OUT) $(ROMMT_PRG): $(BIN)/%.prg: $(BIN)/%.img $(PRGIMG) | $(BIN)
	$(call tosmake,rom,$(PATH_LC),C:\INC\,ROMKB=$(ROMKB) romload.prg,rom)
	$(PRGIMG) $(call ifile,rom,romload.prg) $< $@

# ------------------------------------------------------------
# MiNT, Pure C, asmtrans
# ------------------------------------------------------------
PUREC    ?= $(TOOLS)/purec
MINT_C   := bios xbios console dos dosdir dosfile dosmem dossig filesys main mem proc \
	signal timeout tty util biosfs pipefs procfs tosfs debug rendez unifs shmfs \
	fasttext nalloc2 welcome realloc memprot
MINT_S   := context intr syscall quickzer quickmov cpu

# mint.prg: MultiTOS kernel for AUTO, reads mint.cnf
# mintrom.prg: TOS_INTEGRATED kernel for tos500mt only
$(MINT_OUT): MINT_W := $(abspath $(OUT))/mint
$(MINT_OUT): MINT_DEF := -DMULTITOS
$(OUT)/mintrom.prg: MINT_W := $(abspath $(OUT))/mintrom
$(OUT)/mintrom.prg: MINT_DEF := -DMULTITOS -DTOS_INTEGRATED

$(OUT)/bin/asmtrans: mint/src/asmtab.c mint/src/trutil.c mint/src/trans.c | $(OUT)/bin
	$(CC) -O2 -w -o $@ $^

# $(call xrun_mint,cmd): cmd in $(MINT_W), Pure C install as C:\PC
xrun_mint = (cd $(MINT_W) && export TOS_ROOT_PATH=$(MINT_W) && $(1)) >>$(LOG)/$(notdir $(MINT_W)).log 2>&1 || { tail -30 $(LOG)/$(notdir $(MINT_W)).log; exit 1; }

$(MINT_OUT) $(OUT)/mintrom.prg: $(XTOS) $(OUT)/bin/asmtrans $(call srcs,mint/src) | $(BIN)
	@echo MINT $(MINT_DEF); rm -rf $(MINT_W) && mkdir -p $(LOG) && rm -f $(LOG)/$(notdir $(MINT_W)).log && cp -R mint/src $(MINT_W)
	ln -s $(abspath $(PUREC)) $(MINT_W)/pc
	@# asmtrans chokes on CR; pasm wants CRLF
	perl -pi -e 's/\r$$//' $(MINT_W)/*.spp $(MINT_W)/magic.i
	@$(call xrun_mint,for f in $(MINT_S); do \
		$(abspath $(OUT))/bin/asmtrans $(MINT_DEF) -purec -o $$f.s $$f.spp && \
		perl -pi -e 's/\n/\r\n/' $$f.s && \
		$(XTOS) pc/PASM.TTP -3 -8 -S $$f.s || exit 1; done)
	@$(call xrun_mint,for f in $(MINT_C); do \
		$(XTOS) pc/PCC.TTP $(MINT_DEF) -D__STDC__ -W-stv -P -I. -Ipurec '-IC:\PC\INCLUDE' $$f.c || exit 1; done)
	@$(call xrun_mint,$(XTOS) pc/PLINK.TTP -O=MINT.PRG 'C:\PC\LIB\PCSTART.O' \
		$(foreach f,$(MINT_C) $(MINT_S),$(shell echo $(f) | tr a-z A-Z).O) 'C:\PC\LIB\PCTOSLIB.LIB' 'C:\PC\LIB\PCSTDLIB.LIB' && test -s MINT.PRG)
	cp $(MINT_W)/MINT.PRG $@

clean:
	rm -rf $(OUT)
