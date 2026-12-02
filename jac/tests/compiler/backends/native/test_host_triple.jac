"""A MinGW host triple (the Windows llvm slice default) reads as its MSVC twin."""

import jaclang.compiler.backends.native.llvm.binding as llvm;

test "mingw host triples map to pc-windows-msvc" {
    cases = {
        "x86_64-w64-windows-gnu": "x86_64-pc-windows-msvc",
        "x86_64-pc-windows-gnu": "x86_64-pc-windows-msvc",
        "x86_64-w64-mingw32": "x86_64-pc-windows-msvc",
        "aarch64-w64-windows-gnu": "aarch64-pc-windows-msvc",
        "aarch64-w64-mingw32": "aarch64-pc-windows-msvc"
    };
    for (got, want) in cases.items() {
        assert llvm.msvc_host_triple(got) == want , got;
    }
}

test "non-mingw host triples pass through unchanged" {
    for triple in [
        "x86_64-pc-windows-msvc",
        "aarch64-pc-windows-msvc",
        "x86_64-unknown-linux-gnu",
        "aarch64-unknown-linux-musl",
        "arm64-apple-darwin24.0.0",
        "i686-w64-windows-gnu"
    ] {
        assert llvm.msvc_host_triple(triple) == triple , triple;
    }
}

test "the default triple is never a mingw triple" {
    triple = str(llvm.get_default_triple());
    assert llvm.msvc_host_triple(triple) == triple , triple;
}
