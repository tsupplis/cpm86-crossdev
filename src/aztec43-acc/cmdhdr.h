/*
 * Header checks and flags of a CP/M-86 command (.cmd) file.
 *
 * ln does not set the flag byte, so acc ORs the bits a program needs into
 * the linked product, in the private workspace, before publishing it.  The
 * bits are listed in the cpm86-cmdtools README ("Flags (offset 7Fh)").
 */
#ifndef CMDHDR_H
#define CMDHDR_H

/*
 * Reject a DATA group larger than one segment, even when FLAGS is zero.
 * OR FLAGS into header byte 7Fh of PATH, keeping the other bits.
 * Returns 0 after a diagnostic on failure.
 */
int cmdhdr_set_flags(const char *path, int flags);

/*
 * Make the data origin of the overlay symbol table PATH (.rsm) even: header
 * words at 0Ch (data size) and 0Eh (udata size), little endian.  When their
 * sum is odd the udata size is incremented, so overlays start their data on
 * a word boundary.  Fails (0, after a diagnostic) if PATH is unreadable, too
 * short, or its udata size cannot grow.
 */
int cmdhdr_align_rsm(const char *path);

#endif
