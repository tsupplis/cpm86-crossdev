/*
 * CP/M-86 command header checks and flags.  See cmdhdr.h.
 */
#include "acc.h"
#include "cmdhdr.h"

/* Aztec's fopen has no "b" modes and its stdio is raw: "r+" updates in place. */
#ifdef ACC_DOS
#define UPDATE_MODE "r+"
#else
#define UPDATE_MODE "r+b"
#endif

/* Byte 7Fh of the 128-byte header holds the flags (not in CP/M-86 1.x). */
#define FLAGS_OFFSET 0x7FL

#define GROUP_SIZE 9
#define DATA_GROUP 2
#define SEGMENT_PARAGRAPHS 0x1000U

static unsigned int get_word(const unsigned char *p)
{
    return (unsigned int)p[0] | ((unsigned int)p[1] << 8);
}

int cmdhdr_set_flags(const char *path, int flags)
{
    FILE *stream;
    unsigned char header[128];
    const unsigned char *group;
    int i;

    stream = fopen(path, UPDATE_MODE);
    if (stream == 0)
        return fail("cannot open command file", path);
    if (fread(header, 1, sizeof(header), stream) != sizeof(header) ||
        header[0] < 1 || header[0] > 9) {
        fclose(stream);
        return fail("not a CP/M-86 command file", path);
    }
    /* Check LEN, MIN and MAX in paragraphs.  Converting to bytes would
     * wrap on the DOS host, and ln can exceed one segment even by default. */
    for (i = 0; i < 8; ++i) {
        group = header + i * GROUP_SIZE;
        if (group[0] == 0)
            break;
        if (group[0] == DATA_GROUP &&
            (get_word(group + 1) > SEGMENT_PARAGRAPHS ||
             get_word(group + 5) > SEGMENT_PARAGRAPHS ||
             get_word(group + 7) > SEGMENT_PARAGRAPHS)) {
            fclose(stream);
            return fail("CMD DATA exceeds 64 KiB", path);
        }
    }
    if (flags != 0 && (fseek(stream, FLAGS_OFFSET, 0) != 0 ||
                       fputc(header[FLAGS_OFFSET] | flags, stream) == EOF)) {
        fclose(stream);
        return fail("cannot set command file flags", path);
    }
    if (fclose(stream) != 0)
        return fail("cannot close command file", path);
    return 1;
}

/* Offsets of the data and udata sizes in the header of an .rsm file. */
#define RSM_DATA_OFFSET 0x0CL
#define RSM_UDATA_OFFSET 0x0EL

int cmdhdr_align_rsm(const char *path)
{
    FILE *stream;
    unsigned int data;
    unsigned int udata;
    int b[4];
    int i;

    stream = fopen(path, UPDATE_MODE);
    if (stream == 0)
        return fail("cannot open symbol table", path);
    if (fseek(stream, RSM_DATA_OFFSET, 0) != 0) {
        fclose(stream);
        return fail("not an overlay symbol table", path);
    }
    for (i = 0; i < 4; ++i) {
        b[i] = fgetc(stream);
        if (b[i] == EOF) {
            fclose(stream);
            return fail("not an overlay symbol table", path);
        }
    }
    data = (unsigned int)b[0] | ((unsigned int)b[1] << 8);
    udata = (unsigned int)b[2] | ((unsigned int)b[3] << 8);
    /* The sum is odd exactly when the low bits differ. */
    if (((data ^ udata) & 1) != 0) {
        if (udata == 0xFFFFU) {
            fclose(stream);
            return fail("overlay data origin cannot be aligned", path);
        }
        ++udata;
        if (fseek(stream, RSM_UDATA_OFFSET, 0) != 0 ||
            fputc((int)(udata & 0xFF), stream) == EOF ||
            fputc((int)((udata >> 8) & 0xFF), stream) == EOF) {
            fclose(stream);
            return fail("cannot align the overlay symbol table", path);
        }
    }
    if (fclose(stream) != 0)
        return fail("cannot close symbol table", path);
    return 1;
}
