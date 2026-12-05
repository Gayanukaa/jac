"""The Windows JIT target machine. arm64 keeps LLVM's small code model, so a
frame over 4 KiB probes the stack with `bl __chkstk` that the ELF writer takes."""
import os;
import types;
import from typing { cast }
import from unittest.mock { patch }
import from jaclang.compiler.backends.native.link_plan {
    ArtifactKind,
    LinkPlan,
    _target_machine
}
import jaclang.compiler.backends.native.llvm.binding as llvm;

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
