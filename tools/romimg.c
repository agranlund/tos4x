/*
 * RAVEN: write the text and data of an aln -a output (header $601B) as a TOS image.
 *
 * usage: romimg abs img size [banks]   ROM: fill with $FF to size-2*banks bytes and append
 *                                       the CRC-16 (poly $1021, start 0) startup.s checks, one
 *                                       per chip (byte n is in chip n mod banks), high bytes first
 *        romimg abs img                RAM: text and data only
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
    unsigned long len, size, end, i;
    int banks = argc > 4 ? atoi(argv[4]) : 1;
    FILE *f;

    if (argc < 3 || argc > 5 || banks < 1 || banks > 8) {
        fprintf(stderr, "usage: romimg abs img [size [banks]]\n");
        return 2;
    }
    if (!(f = fopen(argv[1], "rb")) || fread(h, 1, 28, f) != 28 || h[0] != 0x60 || h[1] != 0x1b) {
        fprintf(stderr, "romimg: %s is not an aln -a output\n", argv[1]);
        return 1;
    }
    len = be32(h + 2) + be32(h + 6);
    size = argc > 3 ? strtoul(argv[3], NULL, 0) : len;
    end = argc > 3 ? size - 2 * banks : len;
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
    memset(img + len, 0xff, end - len);
    if (argc > 3) {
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
