/* zstd 1.5.7 decompressor for PE links; scripts/gen_win_zstd.jac reads it. */
/* Settings follow zstd's build/single_file_libs/zstddeclib-in.c. */
/* Error strings stay in, so ZSTD_getErrorName still names the error. */
#define DEBUGLEVEL 0
#define MEM_MODULE
#define XXH_NAMESPACE ZSTD_
#define XXH_PRIVATE_API
#define XXH_INLINE_ALL
#define ZSTD_LEGACY_SUPPORT 0
#define ZSTD_TRACE 0
#define ZSTD_DISABLE_ASM 1
/* BMI2 variants need per-function target features the IR cleanup drops. */
#define DYNAMIC_BMI2 0
/* One Huffman and one sequence decoder: about a third less IR text. */
#define HUF_FORCE_DECOMPRESS_X1
#define ZSTD_FORCE_DECOMPRESS_SEQUENCES_SHORT
#define ZSTD_DEPS_NEED_MALLOC
#include "common/zstd_deps.h"

#include "common/debug.c"
#include "common/entropy_common.c"
#include "common/error_private.c"
#include "common/fse_decompress.c"
#include "common/zstd_common.c"

#include "decompress/huf_decompress.c"
#include "decompress/zstd_ddict.c"
#include "decompress/zstd_decompress.c"
#include "decompress/zstd_decompress_block.c"
