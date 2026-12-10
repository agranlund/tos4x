/*
 * loader with embedded rom image
 * usage: prgimg loader.prg tos.img out.prg
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned long be32(const unsigned char *p)
{
    return (unsigned long)p[0] << 24 | (unsigned long)p[1] << 16 | p[2] << 8 | p[3];
}

static void put32(unsigned char *p, unsigned long v)
{
    p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v;
}

static unsigned char *load(const char *name, long *len)
{
    unsigned char *p;
    FILE *f = fopen(name, "rb");

    if (!f || fseek(f, 0, SEEK_END) || (*len = ftell(f)) < 0 || fseek(f, 0, SEEK_SET)
        || !(p = malloc(*len + 1)) || fread(p, 1, *len, f) != (size_t)*len) {
        fprintf(stderr, "prgimg: can't read %s\n", name);
        exit(1);
    }
    fclose(f);
    return p;
}

int main(int argc, char **argv)
{
    unsigned char *prg, *img, *bss, *slot, h[28], pad = 0;
    unsigned long tlen, dlen, blen, slen, ilen;
    long plen, l;
    FILE *f;

    if (argc != 4) {
        fprintf(stderr, "usage: prgimg loader.prg tos.img out.prg\n");
        return 2;
    }
    prg = load(argv[1], &plen);
    img = load(argv[2], &l);
    ilen = l;
    if (plen < 28 || prg[0] != 0x60 || prg[1] != 0x1a) {
        fprintf(stderr, "prgimg: %s is not a program\n", argv[1]);
        return 1;
    }
    tlen = be32(prg + 2);
    dlen = be32(prg + 6);
    blen = be32(prg + 10);
    slen = be32(prg + 14);
    if (28 + tlen + dlen + slen > (unsigned long)plen || dlen < 4) {
        fprintf(stderr, "prgimg: %s is truncated\n", argv[1]);
        return 1;
    }
    slot = prg + 28 + tlen + dlen - 4;
    if (memcmp(slot, "TIMG", 4)) {
        fprintf(stderr, "prgimg: %s does not end its data with 'TIMG'\n", argv[1]);
        return 1;
    }
    put32(slot, ilen);

    memcpy(h, prg, 28);
    put32(h + 6, dlen + blen + ilen + (ilen & 1));
    put32(h + 10, 0);
    put32(h + 14, 0);
    bss = calloc(1, blen + 1);
    if (!(f = fopen(argv[3], "wb"))
        || fwrite(h, 1, 28, f) != 28
        || fwrite(prg + 28, 1, tlen + dlen, f) != tlen + dlen
        || fwrite(bss, 1, blen, f) != blen
        || fwrite(img, 1, ilen, f) != ilen
        || ((ilen & 1) && fwrite(&pad, 1, 1, f) != 1)
        || fwrite(prg + 28 + tlen + dlen + slen, 1, plen - (28 + tlen + dlen + slen), f)
           != plen - (28 + tlen + dlen + slen)
        || fclose(f)) {
        fprintf(stderr, "prgimg: can't write %s\n", argv[3]);
        return 1;
    }
    return 0;
}
