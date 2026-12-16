/* zstd 1.5.7 compressor and decompressor for PE links that compress. */
/* Settings follow zstd's build/single_file_libs/zstd-in.c, one thread. */
/* The decoder settings match win_zstd.c. */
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
#define HUF_FORCE_DECOMPRESS_X1
#define ZSTD_FORCE_DECOMPRESS_SEQUENCES_SHORT
#define ZSTD_DEPS_NEED_MALLOC
#define ZSTD_DEPS_NEED_MATH64
#include "common/zstd_deps.h"

/* cpuid is x86 asm and this IR also links for aarch64; BMI2 is off anyway. */
#include "common/mem.h"
#include <intrin.h>
#pragma push_macro("__x86_64__")
#pragma push_macro("_M_X64")
#undef __x86_64__
#undef _M_X64
#include "common/cpu.h"
#pragma pop_macro("_M_X64")
#pragma pop_macro("__x86_64__")

#include "common/debug.c"
#include "common/entropy_common.c"
#include "common/error_private.c"
#include "common/fse_decompress.c"
#include "common/zstd_common.c"

#include "compress/fse_compress.c"
#include "compress/hist.c"
#include "compress/huf_compress.c"
#include "compress/zstd_compress_literals.c"
#include "compress/zstd_compress_sequences.c"
#include "compress/zstd_compress_superblock.c"
#include "compress/zstd_preSplit.c"
#include "compress/zstd_compress.c"
#include "compress/zstd_double_fast.c"
#include "compress/zstd_fast.c"
#include "compress/zstd_lazy.c"
#include "compress/zstd_ldm.c"
#include "compress/zstd_opt.c"

#include "decompress/huf_decompress.c"
#include "decompress/zstd_ddict.c"
#include "decompress/zstd_decompress.c"
#include "decompress/zstd_decompress_block.c"
