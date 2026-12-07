"""The Windows arm64 JIT: LLVM's small code model, so a frame over 4 KiB probes
with `bl __chkstk`, and the contiguous memory manager every 64-bit arm host uses."""
import os;
import types;
import from typing { cast }
import from unittest.mock { MagicMock, patch }
import from jaclang.compiler.backends.native.link_plan {
    ArtifactKind,
    LinkPlan,
    _target_machine
}
import jaclang.compiler.backends.native.llvm.binding as llvm;
import from jaclang.compiler.backends.native.llvm.binding { ffi }

glob BIG_FRAME_IR: str = """
declare void @use(ptr)

define void @big() {
  %buf = alloca [8192 x i8], align 16
  call void @use(ptr %buf)
  ret void
}
""";

def _jit_tm(triple: str, os_name: str) -> llvm.TargetMachine {
    plan = cast(
        LinkPlan,
        types.SimpleNamespace(
            options=types.SimpleNamespace(native_target=triple, native_debug=False)
        )
    );
    with patch.object(os, "name", os_name) {
        return _target_machine(plan, ArtifactKind.JIT);
    }
}

test "the windows-aarch64 jit probes a large frame with bl __chkstk" {
    tm = _jit_tm("aarch64-pc-windows-msvc", "nt");
    assert tm.triple == "aarch64-pc-windows-msvc-elf";
    asm = str(tm.emit_assembly(llvm.parse_assembly(BIG_FRAME_IR)));
    assert "bl\t__chkstk" in asm , asm;
    assert len(tm.emit_object(llvm.parse_assembly(BIG_FRAME_IR))) > 0;
}

test "the x86_64 windows and linux jits keep the jitdefault target machine" {
    assert _jit_tm("x86_64-pc-windows-msvc", "nt").triple
        == "x86_64-pc-windows-msvc-elf";
    assert _jit_tm("aarch64-unknown-linux-gnu", "posix").triple
        == "aarch64-unknown-linux-gnu";
}

test "a wasm target machine made on a windows host emits wasm, not elf" {
    llvm.initialize_all_targets();
    llvm.initialize_all_asmprinters();
    with patch.object(os, "name", "nt") {
        tm = llvm.Target.from_triple("wasm32-unknown-unknown").create_target_machine(
            opt=2
        );
    }
    assert tm.triple == "wasm32-unknown-unknown" , tm.triple;
    wasm = tm.emit_object(llvm.parse_assembly("define i32 @f() {\n  ret i32 3\n}\n"));
    assert wasm[:4] == b"\x00asm" , wasm[:4];
}

test "windows ARM64 jits through the contiguous memory manager like arm64 and aarch64" {
    for (machine, want) in [
        ("ARM64", True),
        ("arm64", True),
        ("aarch64", True),
        ("AMD64", False),
        ("x86_64", False)
    ] {
        create = MagicMock(side_effect=LookupError);
        with patch("platform.machine", return_value=machine), patch.object(
            ffi.lib, "LLVMPY_CreateMCJITCompiler", create
        ) {
            raised = False;
            try {
                llvm.create_mcjit_compiler(None, None);
            } except LookupError {
                raised = True;
            }
            assert raised;
        }
        assert create.call_args.args[2] is want , machine;
    }
}
