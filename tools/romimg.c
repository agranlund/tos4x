/*
 * aln -a output to TOS image
 * usage: romimg [-p prg] [-t] abs img size [banks]   $FF padding + CRC-16
 * -p: prg appended after text+data (glue2 romprg)
 * -t: trimmed, $FF padded to 16 bytes past the end, no CRC
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned short crc16(unsigned short c, unsigned char b)
{
    int i;
    c ^= b << 8;
    for (i = 0; i < 8; i++)
        c = (c & 0x8000) ? (c << 1) ^ 0x1021 : c << 1;
    return c;
}

static unsigned long be32(const unsigned char *p)
{
    return (unsigned long)p[0] << 24 | (unsigned long)p[1] << 16 | p[2] << 8 | p[3];
}

int main(int argc, char **argv)
{
    unsigned char h[28], *img;
    unsigned short crc[8] = { 0 };
    unsigned long len, plen = 0, size, end, i;
    const char *prg = NULL;
    int banks, trim = 0;
    FILE *f;

    if (argc > 2 && !strcmp(argv[1], "-p")) {
        prg = argv[2];
        argc -= 2;
        argv += 2;
    }
    if (argc > 1 && !strcmp(argv[1], "-t")) {
        trim = 1;
        argc--;
        argv++;
    }
    banks = argc > 4 ? atoi(argv[4]) : 1;

    if (argc < 4 || argc > 5 || banks < 1 || banks > 8) {
        fprintf(stderr, "usage: romimg [-p prg] [-t] abs img size [banks]\n");
        return 2;
    }
    if (!(f = fopen(argv[1], "rb")) || fread(h, 1, 28, f) != 28 || h[0] != 0x60 || h[1] != 0x1b) {
        fprintf(stderr, "romimg: %s is not an aln -a output\n", argv[1]);
        return 1;
    }
    len = be32(h + 2) + be32(h + 6);
    size = strtoul(argv[3], NULL, 0);
    end = size - 2 * banks;
    if (len > end) {
        fprintf(stderr, "romimg: %lu bytes do not fit in %lu\n", len, size);
        return 1;
    }
    img = malloc(size);
    if (!img || fseek(f, 36, SEEK_SET) || fread(img, 1, len, f) != len) {
        fprintf(stderr, "romimg: can't read %s\n", argv[1]);
        return 1;
    }
    fclose(f);
    if (prg) {
        if (!(f = fopen(prg, "rb")) || fseek(f, 0, SEEK_END) || (plen = ftell(f)) == 0 || len + plen > end ||
            fseek(f, 0, SEEK_SET) || fread(img + len, 1, plen, f) != plen) {
            fprintf(stderr, "romimg: can't add %s\n", prg);
            return 1;
        }
        fclose(f);
        len += plen;
    }
    memset(img + len, 0xff, end - len);
    if (trim) {
        size = (len + 2 + 15) & ~15UL;
    } else {
        for (i = 0; i < end; i++)
            crc[i % banks] = crc16(crc[i % banks], img[i]);
        for (i = 0; i < (unsigned long)banks; i++) {
            img[end + i] = crc[i] >> 8;
            img[end + banks + i] = crc[i];
        }
    }
    if (!(f = fopen(argv[2], "wb")) || fwrite(img, 1, size, f) != size || fclose(f)) {
        fprintf(stderr, "romimg: can't write %s\n", argv[2]);
        return 1;
    }
    return 0;
}
