"""`jac run` on Windows: the JIT entry runs the floor init, and MCJIT binds
CRT names through the PE linker's rules. Runs on any host."""
import ctypes;
import os;
import sys;
import tempfile;
import types;
import from unittest.mock { patch }
import from jaclang.compiler.backends.native.link_glue {
    GlueSpec,
    GlueUnit,
    entry_preamble_ir
}
import from jaclang.compiler.backends.native.link_plan { build_link_plan, jit_engine }
import from jaclang.compiler.backends.native.win_floor {
    win_import_dll,
    win_import_name
}
import from jaclang.compiler.driver.compile_options { CompileOptions }
import from jaclang.compiler.driver.program { JacProgram }

glob FLOOR_INIT: str = "  call void @__jac_win_floor_init()";

def _spec(platform: str, triple: str, shared: bool = False) -> GlueSpec {
    unit = GlueUnit(prefix="m", init_symbol="m__init", entry_symbol="m__entry");
    return GlueSpec(
        units=[unit], root_index=0, shared=shared, platform=platform, triple=triple
    );
}

def _body(ir: str) -> list[str] {
    return ir.split("entry:\n", 1)[1].split("\n");
}

test "a windows jit entry calls the floor init before anything else" {
    for triple in ["x86_64-pc-windows-msvc", "aarch64-pc-windows-msvc"] {
        ir = entry_preamble_ir(_spec("jit", triple));
        assert _body(ir)[0] == FLOOR_INIT , (triple, ir);
        assert ir.count(FLOOR_INIT) == 1 , ir;
    }
}

test "a linux or macos jit entry has no floor init" {
    for triple in ["x86_64-unknown-linux-gnu", "aarch64-apple-darwin"] {
        ir = entry_preamble_ir(_spec("jit", triple));
        assert "__jac_win_floor_init" not in ir , (triple, ir);
    }
}

test "a shared pe still calls the floor init from its init" {
    ir = entry_preamble_ir(_spec("pe", "x86_64-pc-windows-msvc", shared=True));
    assert _body(ir)[0] == FLOOR_INIT , ir;
    elf = entry_preamble_ir(_spec("elf", "x86_64-unknown-linux-gnu", shared=True));
    assert "__jac_win_floor_init" not in elf , elf;
}

test "jit import names map like the pe linker's" {
    assert win_import_dll("__ucrt_fopen", None) == "ucrtbase.dll";
    assert win_import_name("__ucrt_fopen") == "fopen";
    assert win_import_name("strdup") == "_strdup";
    assert win_import_name("malloc") == "malloc";
    assert win_import_dll("__chkstk", None) == "kernel32.dll";
    assert win_import_dll("fopen", "libc.so") == "ucrtbase.dll";
    assert win_import_dll("fopen", "c.dll") == "ucrtbase.dll";
    assert win_import_dll("zf", "C:\\deps\\zlib1.dll") == "zlib1.dll";
}

def _host_crt -> any {
    return ctypes.CDLL("ucrtbase") if sys.platform == "win32" else ctypes.CDLL(None);
}

class _FakeDll {
    def init(self: _FakeDll, path: str, seen: list[tuple[str, str]]) {
        self.path = path;
        self.seen = seen;
        self.crt = _host_crt();
    }

    def __getattr__(self: _FakeDll, name: str) -> any {
        self.seen.append((self.path, name));
        if name == "malloc" {
            raise AttributeError(name);
        }
        return getattr(self.crt, name);
    }
}

test "a win32 jit binds mapped crt names and leaves undeclared misses unbound" {
    src = os.path.join(tempfile.mkdtemp(prefix="jac-winjit-"), "main.jac");
    with open(src, "w") as f {
        f.write('with entry { print("a", 1); }\n');
    }
    opts = CompileOptions(
        aot_mode=True, default_codespace='native', skip_native_engine=True
    );
    prog = JacProgram();
    prog.options = opts;
    prog.compile(file_path=src, options=opts);
    assert not prog.errors_had , [str(e) for e in prog.errors_had];
    plan = build_link_plan(prog, [src], opts);

    mapped: dict[str, str] = {};
    def record_name(name: str) -> str {
        mapped[name] = win_import_name(name);
        return mapped[name];
    }
    seen: list[tuple[str, str]] = [];
    def fake_load(lib_path: str) -> any {
        return _FakeDll(lib_path, seen);
    }
    win_sys = types.ModuleType("sys");
    win_sys.__dict__.update(sys.__dict__);
    win_sys.platform = "win32";
    mod = "jaclang.compiler.backends.native";
    with patch(f"{mod}.link_plan.sys", win_sys), patch(
        f"{mod}.link_plan.load_jit_library", side_effect=fake_load
    ), patch(f"{mod}.win_floor.win_import_name", side_effect=record_name) {
        engine = jit_engine(plan);
    }
    assert engine is not None;
    assert mapped , "the win32 branch mapped no import";
    assert seen , "no CRT name was looked up";
    for (path, name) in seen {
        assert path in ("ucrtbase.dll", "kernel32.dll") , (path, name);
        assert name in mapped.values() , (name, mapped);
    }
    assert ("ucrtbase.dll", "malloc") in seen , seen;
}
