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
import from jaclang.compiler.backends.native.link_plan {
    build_link_plan,
    jit_engine,
    jit_win_floors,
    load_jit_library
}
import jaclang.compiler.backends.native.llvm.binding as llvm;
import from jaclang.compiler.backends.native.win_floor {
    win_floor_ir,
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
    assert win_import_name("__ucrt_fopen", "ucrtbase.dll") == "fopen";
    assert win_import_name("strdup", "ucrtbase.dll") == "_strdup";
    assert win_import_name("malloc", "ucrtbase.dll") == "malloc";
    assert win_import_dll("__chkstk", None) == "kernel32.dll";
    assert win_import_dll("fopen", "libc.so") == "ucrtbase.dll";
    assert win_import_dll("fopen", "c.dll") == "ucrtbase.dll";
    assert win_import_dll("zf", "C:\\deps\\zlib1.dll") == "zlib1.dll";
}

test "a win32 jit binds ssl.dll and crypto.dll to the runtime's OpenSSL" {
    if sys.platform != "win32" {
        testskip("the runtime's OpenSSL DLLs exist only on Windows");
    }
    for stem in ("ssl", "crypto") {
        name = os.path.basename(load_jit_library(f"{stem}.dll")._name).lower();
        assert name.startswith(f"lib{stem}-") , name;
    }
}

test "only ucrtbase imports take the crt's spelling of a posix name" {
    assert win_import_name("read", "ucrtbase.dll") == "_read";
    assert win_import_name("read", "UCRTBASE.DLL") == "_read";
    assert win_import_name("read", "libmylib.dll") == "read";
    assert win_import_name("time", "kernel32.dll") == "time";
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

def _plan_for(code: str) -> any {
    src = os.path.join(tempfile.mkdtemp(prefix="jac-winjit-"), "main.jac");
    with open(src, "w") as f {
        f.write(code);
    }
    opts = CompileOptions(
        aot_mode=True, default_codespace='native', skip_native_engine=True
    );
    prog = JacProgram();
    prog.options = opts;
    prog.compile(file_path=src, options=opts);
    assert not prog.errors_had , [str(e) for e in prog.errors_had];
    return build_link_plan(prog, [src], opts);
}

def _win32_sys -> any {
    win_sys = types.ModuleType("sys");
    win_sys.__dict__.update(sys.__dict__);
    win_sys.platform = "win32";
    return win_sys;
}

test "a win32 jit binds mapped crt names and leaves undeclared misses unbound" {
    plan = _plan_for('with entry { print("a", 1); }\n');

    mapped: dict[str, str] = {};
    def record_name(name: str, dll: str) -> str {
        mapped[name] = win_import_name(name, dll);
        return mapped[name];
    }
    seen: list[tuple[str, str]] = [];
    def fake_load(lib_path: str) -> any {
        return _FakeDll(lib_path, seen);
    }
    mod = "jaclang.compiler.backends.native";
    with patch(f"{mod}.link_plan.sys", _win32_sys()), patch(
        f"{mod}.link_plan.load_jit_library", side_effect=fake_load
    ), patch(f"{mod}.win_floor.win_import_name", side_effect=record_name) {
        engine = jit_engine(plan);
    }
    assert engine is not None;
    assert mapped , "the win32 branch mapped no import";
    assert seen , "no CRT name was looked up";
    for (path, name) in seen {
        assert path in ("ucrtbase.dll", "kernel32.dll", "ws2_32.dll") , (path, name);
        assert name in mapped.values() , (name, mapped);
    }
    assert ("ucrtbase.dll", "malloc") in seen , seen;
}

test "a win32 jit runs the floor init before any function it hands out" {
    plan = _plan_for('with entry { print("a", 1); }\n');
    def fake_load(lib_path: str) -> any {
        return _FakeDll(lib_path, []);
    }
    mod = "jaclang.compiler.backends.native";
    with patch(f"{mod}.link_plan.sys", _win32_sys()), patch(
        f"{mod}.link_plan.load_jit_library", side_effect=fake_load
    ) {
        engine = jit_engine(plan);
    }
    # A host call looks a function up directly and never runs jac_entry.
    inits = engine.static_init_symbols;
    assert inits[0] == "__jac_win_floor_init" , inits;
}

test "a win32 jit loads a c library from its declared absolute path" {
    dll = os.path.join(tempfile.mkdtemp(prefix="jac-winjit-"), "libadd3.dll");
    dll = dll.replace("\\", "/");
    decl = f'import from "{dll}" {{\n    def add3(x: i64) -> i64;\n}}\n';
    plan = _plan_for(decl + 'with entry { print(add3(i64(4))); }\n');
    loaded: list[str] = [];
    def fake_load(lib_path: str) -> any {
        loaded.append(lib_path);
        return types.SimpleNamespace(add3=_host_crt().labs);
    }
    mod = "jaclang.compiler.backends.native";
    with patch(f"{mod}.link_plan.sys", _win32_sys()), patch(
        f"{mod}.link_plan.load_jit_library", side_effect=fake_load
    ) {
        jit_engine(plan);
    }
    assert dll in loaded , loaded;
}

test "a win32 jit loads the zlib and bz2 floors as cached objects, not dlls" {
    bz2_args = "ptr null, ptr null, ptr null, i32 0, i32 0, i32 0, i32 0";
    ir = "\n".join(
        [
            "declare i32 @compress2(ptr, ptr, ptr, i64, i32)",
            "declare i32 @BZ2_bzBuffToBuffCompress(ptr, ptr, ptr, i32, i32, i32, i32)",
            "declare ptr @malloc(i64)",
            "define void @use() {",
            "  %a = call i32 @compress2(ptr null, ptr null, ptr null, i64 0, i32 0)",
            f"  %b = call i32 @BZ2_bzBuffToBuffCompress({bz2_args})",
            "  %c = call ptr @malloc(i64 1)",
            "  ret void",
            "}"
        ]
    );
    module = llvm.parse_assembly(ir);
    module.triple = "x86_64-pc-windows-msvc";
    libs = {"compress2": "z.dll", "BZ2_bzBuffToBuffCompress": "bz2.dll"};
    plan: any = types.SimpleNamespace(
        clib_symbol_lib=lambda -> dict[str, str] { return libs; }
    );
    llvm.initialize_all_targets();
    llvm.initialize_all_asmprinters();
    tm = llvm.Target.from_triple(module.triple).create_target_machine(jit=True);
    with tempfile.TemporaryDirectory() as cache {
        with patch(
            "jaclang.compiler.driver.jir.get_jir_cache_dir", return_value=cache
        ) {
            floors = jit_win_floors(plan, module, tm);
            again = jit_win_floors(plan, module, tm);
        }
        assert sorted(floors) == ["bz2.dll", "z.dll"] , sorted(floors);
        assert all(floors[d] and floors[d] == again[d] for d in floors);
        assert len(os.listdir(os.path.join(cache, "winfloor"))) == 2;
    }
}

test "an aarch64 pe floor carries arm64 setjmp, longjmp and __chkstk, and assembles" {
    arm = win_floor_ir("aarch64-pc-windows-msvc");
    assert "stp x19, x20, [x0, #0]" in arm and "movq" not in arm;
    assert "__chkstk:" in arm
        and "__chkstk:" not in win_floor_ir("x86_64-pc-windows-msvc");
    assert "movq %rbx, 0(%rcx)" in win_floor_ir("x86_64-pc-windows-msvc");
    llvm.initialize_all_targets();
    llvm.initialize_all_asmprinters();
    module = llvm.parse_assembly(arm);
    module.triple = "aarch64-pc-windows-msvc";
    tm = llvm.Target.from_triple(module.triple).create_target_machine();
    assert len(tm.emit_object(module)) > 0;
}
