import hashlib;
import os;
import re;
import shutil;
import struct;
import sys;
import tempfile;

glob ELF_INTERPRETERS: dict[str, list[str]] = {
         "x86_64": [
             "/lib64/ld-linux-x86-64.so.2",
             "/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2"
         ],
         "aarch64": [
             "/lib/ld-linux-aarch64.so.1",
             "/lib/aarch64-linux-gnu/ld-linux-aarch64.so.1"
         ]
     },
     MACHO_ARCH: dict[str, str] = {
         "aarch64": "arm64",
         "arm64": "arm64",
         "x86_64": "x86_64"
     },
     MACHO_MIN_VERSION: dict[str, str] = {"arm64": "11.0", "x86_64": "10.15"},
     ELF_SYSTEM_LIBS: tuple[str, ...] = (
         "libc.so.6",
         "libm.so.6",
         "libdl.so.2",
         "libpthread.so.0",
         "librt.so.1"
     ),
     MACHO_SYSTEM_DYLIB: str = "/usr/lib/libSystem.B.dylib",
     PE_MACHINE: dict[str, int] = {"x86_64": 0x8664, "aarch64": 0xAA64},
     PE_LINK_MACHINE: dict[str, str] = {"x86_64": "x64", "aarch64": "arm64"},
     PE_EXE_ENTRY: str = "_jac_win_start",
     PE_DLL_ENTRY: str = "__jac_dll_main",
     WIN_UCRT_EXPORTS: str = "win_ucrt_exports.txt",
     PE_EXE_MANIFEST: str = (
         '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
         + '<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">\n'
         + '<compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">\n'
         + '<application>\n'
         + '<supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>\n'
         + '</application>\n'
         + '</compatibility>\n'
         + '<application xmlns="urn:schemas-microsoft-com:asm.v3">\n'
         + '<windowsSettings>\n'
         + '<activeCodePage xmlns="http://schemas.microsoft.com/SMI/2019/WindowsSettings">'
         + 'UTF-8</activeCodePage>\n'
         + '<longPathAware xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">'
         + 'true</longPathAware>\n'
         + '</windowsSettings>\n'
         + '</application>\n'
         + '</assembly>\n'
     ),
     WIN_IR_FLOORS: dict[str, tuple[tuple[str, str], ...]] = {
         "zstd.dll": (
             (
                 "win_zstd.ll",
                 "90fd4d9e51f5c00c73634e0f7d8647eb58e65362f650ddc6be3d7190a0648177"
             ),
             (
                 "win_zstd_full.ll",
                 "62f0a7f9a3cdb6489fed7bad58ab5030e1c0f374c643729127d254c9c4e4f6d4"
             )
         ),
         "z.dll": (
             (
                 "win_zlib.ll",
                 "f7103a6138e9ffa425dd22830128ccbe52fe25f829cb106b6eb52fbb57db8088"
             ),

         ),
         "bz2.dll": (
             (
                 "win_bz2.ll",
                 "21f336b30698c9b7d7d07b7cf2a2f400f158b38c0f341457ed84d1675581966a"
             ),

         )
     },
     WIN_DEFERRED_FLOOR_DLLS: tuple[str, ...] = (
         "ssl.dll",
         "crypto.dll",
         "lzma.dll",
         "expat.dll",
         "mpdec.dll"
     ),
     MUSL_CRT: tuple[str, ...] = ("crt1.o", "crti.o", "crtn.o"),
     MUSL_ARCHIVES: tuple[str, ...] = (
         "libc.a",
         "libzigc.a",
         "libcompiler_rt.a",
         "libmusl_compat.a"
     );

class NativeLinkError(RuntimeError) {}

obj NativeLinkJob {
    has platform: str,
        triple: str,
        output_path: str,
        shared: bool = False,
        soname: str = "",
        objects: list[bytes] = [],
        archives: list[str] = [],
        crt_objects: list[str] = [],
        needed_libs: list[str] = [],
        symbol_lib_map: dict[str, str] = {},
        export_symbols: list[str] = [],
        import_lib: str = "",
        archive_symbols: set[str] = set(),
        static_musl: bool = False;
}

obj WasmLinkJob {
    has objects: list[bytes],
        output_path: str,
        export_funcs: list[str] = [],
        allowed_imports: (list[str] | None) = None;
}

def triple_arch_of(triple: str) -> str;

def floor_lib_dir(triple: str) -> (str | None);

def musl_lib_dir(triple: str) -> (str | None);

def clib_to_archive_name(clib_path: str) -> str;

def floor_archives(clib_paths: list[str], triple: str) -> tuple[list[str], set[str]];

def musl_runtime(triple: str) -> (tuple[list[str], list[str]] | None);

def outline_atomics_archive(triple: str) -> (str | None);

def elf_runtime_soname(name: str) -> str;

def clib_needed_libs(
    needed_libs: list[str],
    clib_paths: list[str],
    floor_handled: set[str],
    host_elf: bool = False
) -> dict[str, str];

def clib_symbol_lib_map(
    clib_symbol_lib: dict[str, str],
    floor_handled: set[str],
    lib_norm: dict[str, str],
    shared: bool,
    is_macos: bool
) -> dict[str, str];

def _run_lld(args: list[str], what: str) -> list[str];

def _write_objects(work: str, objects: list[bytes], suffix: str) -> list[str];

def _undefined_symbols(objects: list[bytes]) -> list[str];

def link_native(job: NativeLinkJob) -> list[str];

def _win_replace_output(staged: str, final: str);

def _elf_interpreter(triple: str) -> str;

def _empty_object(work: str, triple: str) -> str;

def _elf_stub_library(work: str, triple: str, soname: str, index: int) -> str;

def _link_elf(job: NativeLinkJob, work: str) -> list[str];

def _macho_version(triple: str, arch: str) -> str;

def _tbd(path: str, install_name: str, target: str, symbols: list[str]);

def _macho_install_name(lib: str) -> str;

def macho_stub_symbols(
    job: NativeLinkJob, undefined: list[str]
) -> dict[str, list[str]];

def _link_macho(job: NativeLinkJob, work: str) -> list[str];

def _win_ir_file(file: str, pin: str) -> str;

def win_ir(dll: str) -> str;

def win_ir_for(dll: str, names: set[str]) -> str;

def win_ir_names(ir: str) -> set[str];

def win_zstd_ir -> str;

def win_zstd_names(ir: str) -> set[str];

def win_ir_object(ir: str, tm: TargetMachine, kind: str) -> bytes;

def _pe_check_deferred(job: NativeLinkJob, by_dll: dict[str, list[str]]);

def _pe_objects(job: NativeLinkJob, crt: str) -> list[bytes];

def win_ucrt_exports -> set[str];

def _pe_imported_names(image: bytes, dll: str) -> list[str];

def _pe_check_crt(image_path: str);

def pe_manifest_res -> bytes;

def _link_pe(job: NativeLinkJob, work: str) -> list[str];

def link_wasm_module(job: WasmLinkJob);

def write_symbol_map(output_path: str);
