/* bzip2 1.0.8 for PE links; scripts/gen_win_clib.jac reads it. */
/* BZ_NO_STDIO drops the FILE API, so the library calls this on a bad state. */
#include <stdlib.h>
void bz_internal_error(int errcode) { (void)errcode; abort(); }

#include "blocksort.c"
#include "bzlib.c"
#include "compress.c"
#include "crctable.c"
#include "decompress.c"
#include "huffman.c"
#include "randtable.c"
