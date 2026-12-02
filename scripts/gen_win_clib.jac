"""Regenerate win_zlib.ll or win_bz2.ll from zlib 1.3.1 or bzip2 1.0.8 sources.
Usage: jac run scripts/gen_win_clib.jac zlib|bz2 <source dir> (CC defaults to zig cc)"""

import hashlib;
import os;
import re;
import shlex;
import subprocess;
import sys;
import tempfile;
import from pathlib { Path }
import jaclang.compiler.backends.native.llvm.binding as llvm;

glob ROOT: Path = Path(__file__).resolve().parent.parent,
     NATIVE: Path = ROOT / "jac" / "jaclang" / "compiler" / "backends" / "native";

"""One library: pinned version and sources, units, defines and its public API."""
obj ClibSpec {
    has version: str,
        source_sha256: str,
        version_file: str,
        version_re: str,
        units: list[str],
        defines: list[str],
        api_file: str,
        api_re: str,
        output: str,
        notice: str;
}

glob LIBS: dict[str, ClibSpec] = {
         "zlib": ClibSpec(
             version="1.3.1",
             source_sha256="08a5d963b4babd2d2a95b29305f586d0615fc1cf25e6f2bdddcf70a66114cb03",
             version_file="zlib.h",
             version_re=r'#define ZLIB_VERSION "([^"]+)"',
             units=[
                 "adler32.c",
                 "compress.c",
                 "crc32.c",
                 "deflate.c",
                 "inflate.c",
                 "inftrees.c",
                 "inffast.c",
                 "trees.c",
                 "zutil.c"
             ],
             defines=[],
             api_file="zlib.h",
             api_re=r"ZEXPORT(?:VA)?\s+(\w+)\s*\(",
             output="win_zlib.ll",
             notice="zlib 1.3.1, (C) 1995-2024 Jean-loup Gailly and Mark Adler, zlib License"
         ),
         "bz2": ClibSpec(
             version="1.0.8",
             source_sha256="06b9af5e67324604401e98e087eddd429becd22d77e94caaab73edde2e6b51f3",
             version_file="bzlib_private.h",
             version_re=r'#define BZ_VERSION\s+"([0-9.]+)',
             units=[],
             defines=["BZ_NO_STDIO"],
             api_file="bzlib.h",
             api_re=r"BZ_API\((BZ2_\w+)\)",
             output="win_bz2.ll",
             notice="bzip2 1.0.8, (C) 1996-2019 Julian R Seward, bzip2 License"
         )
     };

"""Function attributes that record the generating compiler's target defaults."""
glob DROPPED_ATTRIBUTES: list[str] = [
         "target-cpu",
         "target-features",
         "tune-cpu",
         "stack-protector-buffer-size",
         "min-legal-vector-width",
         "no-trapping-math",
         "frame-pointer"
     ];

"""Declarations the libraries need from the hosted C headers, all in ucrtbase."""
glob SHIM_HEADERS: dict[str, str] = {
         "string.h": "#include <stddef.h>\n"
             + "void *memcpy(void *, const void *, size_t);\n"
             + "void *memmove(void *, const void *, size_t);\n"
             + "void *memset(void *, int, size_t);\n"
             + "int memcmp(const void *, const void *, size_t);\n"
             + "size_t strlen(const char *);\n",
         "stdlib.h": "#include <stddef.h>\n"
             + "void *malloc(size_t);\n"
             + "void *calloc(size_t, size_t);\n"
             + "void free(void *);\n"
             + "void abort(void);\n",
         "windows.h": "#define WINAPI\n"
     };

"""The release version a source tree's header names."""
def source_version(src: Path, spec: ClibSpec) -> str {
    text = (src / spec.version_file).read_text(encoding="utf-8", errors="replace");
    found: list[str] = re.findall(spec.version_re, text);
    return found[0] if found else "";
}

"""sha256 over the top-level .c and .h files of a source tree, by name."""
def source_digest(src: Path) -> str {
    digest = hashlib.sha256();
    files = {p.name: p for p in list(src.glob("*.c")) + list(src.glob("*.h"))};
    for name in sorted(files) {
        path = files[name];
        digest.update(path.name.encode("utf-8") + b"\x00" + path.read_bytes());
    }
    return digest.hexdigest();
}

"""One C file as the C compiler's LLVM IR text."""
def compile_unit(source: Path, src: Path, defines: list[str], inc: Path) -> str {
    compiler = shlex.split(os.environ.get("CC", "zig cc"));
    out = inc.parent / (source.stem + ".ll");
    command = compiler
        + [
            "-target",
            "x86_64-windows-msvc",
            "-ffreestanding",
            "-nostdlibinc",
            "-isystem",
            str(inc),
            "-I",
            str(src),
            "-fno-stack-protector",
            "-Os",
            "-g0",
            "-S",
            "-emit-llvm",
            "-o",
            str(out)
        ]
        + [f"-D{d}" for d in defines]
        + [str(source)];
    done = subprocess.run(command, capture_output=True, text=True);
    if done.returncode != 0 {
        sys.exit(done.stderr);
    }
    for line in done.stderr.splitlines() {
        if "argument unused" not in line {
            print(line, file=sys.stderr);
        }
    }
    return out.read_text(encoding="utf-8");
}

"""Every unit linked into one module whose only external definitions are the API."""
def build_module(src: Path, spec: ClibSpec, api: set[str]) -> str {
    units = [src / u for u in spec.units]
        or [NATIVE / spec.output.replace(".ll", ".c")];
    with tempfile.TemporaryDirectory() as scratch {
        inc = Path(scratch) / "inc";
        inc.mkdir();
        for (name, text) in SHIM_HEADERS.items() {
            (inc / name).write_text(text, encoding="utf-8");
        }
        module = llvm.parse_assembly(compile_unit(units[0], src, spec.defines, inc));
        for unit in units[1:] {
            module.link_in(
                llvm.parse_assembly(compile_unit(unit, src, spec.defines, inc))
            );
        }
    }
    for value in list(module.functions) + list(module.global_variables) {
        if value.is_declaration or value.name in api {
            continue;
        }
        if value.linkage == llvm.Linkage.external {
            value.linkage = "internal";
        }
    }
    module.verify();
    return str(module);
}

"""The IR without its module header, metadata and target-specific attributes."""
def clean(ir: str) -> str {
    lines: list[str] = [];
    for raw in ir.splitlines() {
        line = raw;
        if line.startswith(("; ModuleID", "source_filename", "target ", "!")) {
            continue;
        }
        if line.startswith("; Function Attrs") {
            continue;
        }
        line = re.sub(r", ![A-Za-z_.]+ !\d+", "", line);
        if line.startswith("attributes #") {
            for name in DROPPED_ATTRIBUTES {
                line = re.sub(' "' + re.escape(name) + '"="[^"]*"', "", line);
            }
        }
        lines.append(line.rstrip());
    }
    text = "\n".join(lines);
    return re.sub(r"\n{3,}", "\n\n", text).strip() + "\n";
}

with entry {
    if len(sys.argv) < 3 or sys.argv[-2] not in LIBS {
        sys.exit("usage: jac run scripts/gen_win_clib.jac zlib|bz2 <source dir>");
    }
    spec = LIBS[sys.argv[-2]];
    src = Path(sys.argv[-1]).resolve();
    found = source_version(src, spec);
    if found != spec.version {
        sys.exit(f"{sys.argv[-2]} {found!r} at {src}; this script pins {spec.version}");
    }
    tree = source_digest(src);
    if tree != spec.source_sha256 {
        sys.exit(
            f"{src} sources hash to {tree}; this script pins {spec.source_sha256}"
        );
    }
    header_text = (src / spec.api_file).read_text(encoding="utf-8", errors="replace");
    api: set[str] = set(re.findall(spec.api_re, header_text));
    ir = clean(build_module(src, spec, api));
    header = f"; Generated by scripts/gen_win_clib.jac from {spec.notice}. Do not edit.\n";
    output = NATIVE / spec.output;
    output.write_text(header + ir, encoding="utf-8", newline="\n");
    names = re.findall(r"^define (?!internal|private)[^@]*@(\w+)\(", ir, re.M);
    declared = sorted(
        name
        for name in re.findall(r"^declare [^@]*@([\w.]+)\(", ir, re.M)
        if not name.startswith("llvm.")
    );
    digest = hashlib.sha256((header + ir).encode("utf-8")).hexdigest();
    print(
        f"wrote {output.relative_to(ROOT)}: {len(ir.splitlines())} lines of IR, "
        f"{len(names)} API definitions, imports {declared}"
    );
    print(f"set the {spec.output} sha256 in native_link.jac WIN_IR_FLOORS to {digest}");
}
