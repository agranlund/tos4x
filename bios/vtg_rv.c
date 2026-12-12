/* vtg_rv.c - Raven video functions
 * ======================================================================
 * � 1992 Atari Corp.
 *
 * Copy of vtg.c for Raven: fixed 640x480 mono, reported as
 * Falcon ST-high on VGA.  No video hardware is touched.
 * Globals are kept in vtg.c order so the OS BSS layout matches.
 */

/* Imports
 *=======================================================================
 */
#include "portab.h"
#include "sparrow.h"

#define RVMODE	(STMODE|VGA|COL80|BPP1)
#define RVSIZE	(640L*480L/8L)


#undef MLOCAL
#define MLOCAL /* keep locals global for debugging */

/* System vars */
#define sshiftmd ((BYTE *)0x44cL) /* ST shift mode shadow */
#define v_bas_ad ((long *)0x44eL) /* VDI display base */


/* Definitions
 *=======================================================================
 */

GLOBAL int	modecode;   /* @DEFAULT 0 */

/* Sparrow video mode word (modecode)
 * """"""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""""
 * The sparrow knowledge tables are taken from the VTG Cookbook with
 * several simplifications.  Always assume a 2us video burst.
 *
 * The mode word is encoded thusly:
 * 0000000i sopvcbbb
 *               ^^^ log2 bits per pixel
 *              c--- columns: 1=80 0=40
 *             v---- VGA mode
 *            p----- 1=PAL 0=NTSC
 *           o------ overscan
 *          s------- ST compatibility mode
 *        i -------- interlace (TV) / vertical doubling (VGA)
 *
 * NOTE: isXXX() macros are logical macros which must result in 0 or 1.
 *	 To test a single bit, (mode & BIT) may be more efficient.
 */

/* log2 bits per pixel values */
#define BPPMASK	0x007	/* modecode mask for log2(bits per pixel) */
#define BPP1	0x000
#define BPP2	0x001
#define BPP4	0x002
#define BPP8	0x003
#define BPP16	0x004
#define BPP32	0x005
#define BPP(m)	((m) & BPPMASK)

/* # of columns */
#define COLMASK	0x008	/* modecode mask for # of columns */
#define COL40	0x000
#define COL80	0x008
#define is40(m)	(((m) & COLMASK) == COL40)
#define is80(m)	(((m) & COLMASK) == COL80)


/* video modes */
#define VIDMASK	0x1f0	/* modecode mask for monitor type & display mode */

/* monitor types */
#define MONMASK	0x010	/* VGA/TV monitor mask */
#define TV	0x000
#define VGA	0x010
#define PAL	0x020
#define isTV(m)  (((m) & MONMASK) == TV)
#define isVGA(m) (((m) & MONMASK) == VGA)
#define isPAL(m) (((m) & PAL) == PAL)

/* display modes */
#define OVERSCAN 0x040	/* h & v res are 1.2 * normal */
#define STMODE	 0x080	/* ST compatible mode */
#define VERTFLAG 0x100	/* Interlace (TV) / Vertical doubling (VGA) */
#define isOVERSCAN(m)	(((m) & OVERSCAN) == OVERSCAN)
#define isSTMODE(m)	(((m) & STMODE) == STMODE)
#define isVMODE(m)	(((m) & VERTFLAG) == VERTFLAG)
/*
 * NOTE: In VGA modes, setting VERTFLAG *halves* the vertical resolution;
 *	in TV modes, setting VERTFLAG *doubles* the vertical resolution.
 */

/*
 * Monitor types for VgetMonitor
 */
#define MON_MONO    0
#define MON_COLOR   1
#define MON_VGA	    2
#define MON_TV	    3


/* Sparrow video timing registers
 *-----------------------------------------------------------------------
 */

/* Horizontal timing registers */
typedef struct {
	WORD ht;	/* half-line total */
	WORD bb;	/* blank begin */
	WORD be;	/* blank end */
	WORD db;	/* display begin */
	WORD de;	/* display end */
	WORD ss;	/* sync start */
#ifdef EXTENDED_HT
	WORD fs;	/* field sync end */
	WORD ee;	/* equalization end */
#endif
} HTREGS;

/* Vertical timing registers */
typedef struct {
	WORD ft;	/* field total (ft&1 == non-interlace) */
	WORD bb;	/* blank begin */
	WORD be;	/* blank end */
	WORD db;	/* display begin */
	WORD de;	/* display end */
	WORD ss;	/* sync start */
} VTREGS;

/* Hardware and shadow timing registers */
MLOCAL HTREGS xh;
MLOCAL VTREGS xv;

/* Control register shadows */
MLOCAL WORD xhoff, xvwrap, xvco, xvmc;
MLOCAL long xdoff;

/* Algorithmic timing definitions
 *-----------------------------------------------------------------------
 */
typedef struct {
	long inclk;		/* 1/32MHz, 1/25Mhz, or external */
	long sync_width;	/* HHS-HSS */
	long front_porch;	/* HHS-HBB (includes sync pulse) */
	long back_porch;	/* HBE */
/* HBLANK = sync_width + front_porch + back_porch, or HHS-HBB+HBE */
	long rborder;		/* HBB-HBEI */
	long lborder;		/* HDBI-HBE */
	long display;		/* HDEI-HDBI */
	long line;		/* display + lborder + rborder + HBLANK */
} HTIMING;

HTIMING	htv;	/* timing variables */

/* External values flags (@DEFAULT to 0) */
MLOCAL WORD vtg_user;

/* bits in userdef */
#define USER_HTV    0x0001
#define USER_XV	    0x0002
#define USER_HOFF   0x0004
#define USER_VWRAP  0x0008
#define USER_VCO    0x0010
#define USER_VMC    0x0020


/* VDI screen definition structure
 *-----------------------------------------------------------------------
 */
typedef struct {
	void	*name;		/* $00 */
	WORD	devId;		/* $04 */
	WORD	planes; 	/* $06 */
	WORD	lineWrap;	/* $08 */
	WORD	xRez;		/* $10 */
	WORD	yRez;		/* $12 */
	WORD	xSize;		/* $14 */
	WORD	ySize;		/* $16 */
	WORD	formId; 	/* $18 */
	void	*fntptr;	/* $1a */
	WORD	maxPen; 	/* $1e */
	WORD	colFlag;	/* $20 */
	WORD	palSize;	/* $22 */
	WORD	lookupTable;	/* $24 */
	void	*softRoutines;	/* $26 */
	void	*hardRoutines;	/* $2a */
	void	*curRoutines;	/* $2e */
	void	*base;		/* $32 */
} SCREENDEF;

/* Pixel size for 91 dpi (* 2 for 45 dpi) */
#define DPI91_SIZE 278

void dev_init( SCREENDEF *p );
MLOCAL SCREENDEF sdef;



/************************************************************************/

GLOBAL WORD VsetMode(WORD mcode);
GLOBAL WORD VgetMonitor(void);
GLOBAL void VsetSync(WORD external);
GLOBAL long VgetSize(WORD mode);
GLOBAL void VsetVars(WORD mask, WORD user, void *vars);
GLOBAL void VsetRGB(WORD index, WORD count, long *array);
GLOBAL void VgetRGB(WORD index, WORD count, long *array);
GLOBAL WORD ValidMode(WORD trymode);
GLOBAL WORD setscreen(long log, long phys, WORD rez, WORD mode);
GLOBAL WORD getrez(void);

/************************************************************************/


/* WORD VsetMode( WORD mcode ) 					XBIOS @88
 * ======================================================================
 * This is the XBIOS call VsetMode( int modecode ) that will set the VTG
 * into a specific video mode. If you call this call with a -1 for the
 * modecode value, the call will return the current video mode.
 *
 */
GLOBAL WORD
VsetMode( WORD mcode )
{
    return modecode;
}

/* WORD VgetMonitor( void ) 					XBIOS @89
 * ======================================================================
 * This is an XBIOS call that returns the type of the monitor you are
 * currently using. The hardware actually checks this all the time and
 * this call can be made at any time and check accordingly to make
 * changes according to what monitor you have hooked up. Whether the
 * OS will take care of this is up to speculation.
 */
GLOBAL WORD
VgetMonitor( void )
{
    return MON_VGA;
}

/* void VsetSync(WORD external)					XBIOS @90
 * ======================================================================
 * Set internal/external clock and syncs.
 */
GLOBAL void
VsetSync(WORD external)
{
}


/* long VgetSize(WORD mode) 					XBIOS @91
 * ======================================================================
 * This function takes a modecode and returns a size of a screen in
 * bytes.
 */
GLOBAL long
VgetSize( WORD mode )
{
    return RVSIZE;
}


/* void VsetVars(WORD mask, WORD user, void *vars)		XBIOS @92
 *=======================================================================
 * Set or clear external variable usage.
 * ----------------------------------------------------------------------
 * NOTE: This function is PRIVATE, NOT DOCUMENTED, and
 *	 _definitely_ SUBJECT TO CHANGE. Do NOT release information on
 *	 this calls.  It is for Atari use only.
 * ----------------------------------------------------------------------
 */
GLOBAL void
VsetVars(WORD mask, WORD user, void *vars)
{
}

/* n_rgb variable, used by vblank routine to determine # of colors to move */
GLOBAL WORD n_rgb;
static long sp_lut[256];

/* void VsetRGB(index, count, array)				XBIOS @93
 *=======================================================================
 * Set colors by RGB value.
 * Each long in array[] has 4 bytes: 'xRGB'
 */
GLOBAL void
VsetRGB(WORD index, WORD count, long *array)
{
    if (index >= 0 && index+count <= 256)
    {
	long *lut = &sp_lut[index];
	while (--count >= 0)
	    *lut++ = *array++;
    }
}

/* void VgetRGB(WORD index, WORD count, long *array)		XBIOS @94
 *=======================================================================
 * Get colors by RGB value.
 * Output longs in array[] have 4 bytes: 'xRGB'
 */
GLOBAL void
VgetRGB(WORD index, WORD count, long *array)
{
    if (index >= 0 && index+count <= 256)
    {
	long *lut = &sp_lut[index];
	while (--count >= 0)
	    *array++ = *lut++;
    }
}


/* WORD ValidMode(WORD mode)					XBIOS @95
 *-----------------------------------------------------------------------
 * Return a valid version of a mode code, based on what
 * monitor is attached.  The idea here is to get a similar-looking
 * screen if a VGA mode is set on a non-VGA monitor, or vice versa.
 */
GLOBAL WORD
ValidMode(WORD mode)
{
    return RVMODE;
}


/* WORD getrez(void)						XBIOS @4
 *=======================================================================
 * Return a number corresponding to the aspect ratio
 * of the current resolution.
 */
WORD
getrez(void)
{
    return *sshiftmd;
}

/* WORD VsetScreen(log, phys, rez, mode)			XBIOS @5
 *=======================================================================
 * Set screen pointers and/or resolution.
 * If rez == 3, set Sparrow mode `mode'.
 * If setting a Sparrow mode, and log and phys are both 0L, reallocate
 * the screen if possible (-1 returned on error).
 * As before, if log or phys are -1L, the pointers are not set, and
 * if rez and/or mode are -1, the rez is not changed.
 *
 * Returns last screen mode, or -1 on Srealloc() error.
 */
GLOBAL WORD
setscreen(long log, long phys, WORD rez, WORD mode)
{
    if (log > 0L) {
		*v_bas_ad = log;
	}

	if (rez > 0) {

		/* falcon mode inquiry */
		if ((rez == 3) && (mode == -1)) {
			return modecode;
		}

		*sshiftmd = 2;
		modecode = RVMODE;
		sdef.name = sdef.fntptr = sdef.softRoutines =
		sdef.hardRoutines = sdef.curRoutines = sdef.base = (void *)0L;
		sdef.colFlag = 1;
		sdef.palSize = 4096;
		sdef.planes = 1;
		sdef.maxPen = 2;
		sdef.lineWrap = 80;
		sdef.xRez = 640;
		sdef.yRez = 480;
		sdef.xSize = sdef.ySize = DPI91_SIZE;
		sdef.formId = 2;
		sdef.lookupTable = 1;
		dev_init(&sdef);
	}

	return modecode;
}
