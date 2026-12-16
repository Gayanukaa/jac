impl triple_arch_of(triple: str) -> str {
    head = triple.split("-", 1)[0].lower();
    if head in ("arm64", "aarch64") {
        return "aarch64";
    }
    if head in ("amd64", "x86_64", "x64") {
        return "x86_64";
    }
    return head;
}

impl floor_lib_dir(triple: str) -> (str | None) {
    found = resolve(f"c-floor@{osarch(triple)}").found;
    return found.path if found is not None else None;
}

impl musl_lib_dir(triple: str) -> (str | None) {
    found = resolve(f"musl@{osarch(triple)}").found;
    return found.path if found is not None else None;
}

impl clib_to_archive_name(clib_path: str) -> str {
    return os.path.basename(clib_path).split(".")[0] + ".a";
}

impl floor_archives(clib_paths: list[str], triple: str) -> tuple[list[str], set[str]] {
    archives: list[str] = [];
    handled: set[str] = set();
    tl = triple.lower();
    if not clib_paths or any(w in tl for w in ("windows", "win32", "msvc", "mingw")) {
        return (archives, handled);
    }
    lib_dir = floor_lib_dir(triple);
    if lib_dir is None {
        return (archives, handled);
    }
    for clib_path in clib_paths {
        archive = os.path.join(lib_dir, clib_to_archive_name(clib_path));
        if not os.path.isfile(archive) {
            continue;
        }
        if archive not in archives {
            archives.append(archive);
        }
        handled.add(clib_path);
    }
    return (archives, handled);
}

impl musl_runtime(triple: str) -> (tuple[list[str], list[str]] | None) {
    lib_dir = musl_lib_dir(triple);
    if lib_dir is None or not os.path.isfile(os.path.join(lib_dir, "libc.a")) {
        return None;
    }
    if not os.path.isfile(os.path.join(lib_dir, "crt1.o")) {
        return None;
    }
    crt = [
        os.path.join(lib_dir, name)
        for name in MUSL_CRT
        if os.path.isfile(os.path.join(lib_dir, name))
    ];
    archives = [
        os.path.join(lib_dir, name)
        for name in MUSL_ARCHIVES
        if os.path.isfile(os.path.join(lib_dir, name))
    ];
    return (crt, archives);
}

impl outline_atomics_archive(triple: str) -> (str | None) {
    if triple_arch_of(triple) != "aarch64" or "linux" not in triple {
        return None;
    }
    lib_dir = musl_lib_dir(triple);
    if lib_dir is None {
        return None;
    }
    path = os.path.join(lib_dir, "libclang_rt.atomics.a");
    return path if os.path.isfile(path) else None;
}

impl elf_runtime_soname(name: str) -> str {
    import ctypes.util;
    import re;
    matched = re.fullmatch(r"lib([^/]+)\.so", name);
    if matched is None {
        return name;
    }
    try {
        found = ctypes.util.find_library(matched.group(1));
    } except Exception {
        return name;
    }
    if found and "/" not in found and found.startswith(name + ".") {
        return found;
    }
    return name;
}

impl clib_needed_libs(
    needed_libs: list[str],
    clib_paths: list[str],
    floor_handled: set[str],
    host_elf: bool = False
) -> dict[str, str] {
    lib_norm: dict[str, str] = {};
    for lib_path in clib_paths {
        if lib_path in floor_handled {
            continue;
        }
        needed = lib_path;
        if (not os.path.isabs(lib_path))
            and (not lib_path.startswith("$"))
            and (not lib_path.startswith("@"))
            and ("/" in lib_path or "\\" in lib_path) {
            needed = os.path.basename(lib_path);
        }
        base = os.path.basename(needed);
        if base == "libc.so" {
            needed = "libc.so.6";
        } elif base == "libm.so" {
            needed = "libm.so.6";
        } elif base in ["libc.dylib", "libm.dylib"] {
            needed = MACHO_SYSTEM_DYLIB;
        } elif host_elf and needed == base {
            needed = elf_runtime_soname(base);
        }
        if needed not in needed_libs {
            needed_libs.append(needed);
        }
        lib_norm[lib_path] = needed;
    }
    return lib_norm;
}

impl clib_symbol_lib_map(
    clib_symbol_lib: dict[str, str],
    floor_handled: set[str],
    lib_norm: dict[str, str],
    shared: bool,
    is_macos: bool
) -> dict[str, str] {
    symbol_lib_map: dict[str, str] = {};
    for (sym, raw) in clib_symbol_lib.items() {
        if raw in floor_handled {
            continue;
        }
        if shared and is_macos {
            symbol_lib_map[sym] = "@process";
        } else {
            symbol_lib_map[sym] = lib_norm.get(raw, raw);
        }
    }
    return symbol_lib_map;
}

impl _run_lld(args: list[str], what: str) -> list[str] {
    (code, text) = llvm.lld_link(args);
    if code != 0 {
        raise NativeLinkError(f"{what} link failed:\n{text.strip()}");
    }
    return [
        line
        for line in text.splitlines()
        if "warning:" in line
    ];
}

impl _write_objects(work: str, objects: list[bytes], suffix: str) -> list[str] {
    paths: list[str] = [];
    for (i, blob) in enumerate(objects) {
        path = os.path.join(work, f"input{i}{suffix}");
        with open(path, "wb") as f {
            f.write(blob);
        }
        paths.append(path);
    }
    return paths;
}

impl _undefined_symbols(objects: list[bytes]) -> list[str] {
    defined: set[str] = set();
    undefined: set[str] = set();
    for blob in objects {
        (d, u) = llvm.object_symbols(blob);
        defined |= d;
        undefined |= u;
    }
    return sorted(undefined - defined);
}

impl link_native(job: NativeLinkJob) -> list[str] {
    final = job.output_path;
    directory = os.path.dirname(os.path.abspath(final)) or ".";
    os.makedirs(directory, exist_ok=True);
    if not job.soname {
        job.soname = os.path.basename(final);
    }
    staged = os.path.join(directory, f".{os.path.basename(final)}.{os.getpid()}.lld");
    work = tempfile.mkdtemp(prefix="jac-link-");
    job.output_path = staged;
    try {
        if job.platform == "elf" {
            warnings = _link_elf(job, work);
        } elif job.platform == "macho" {
            warnings = _link_macho(job, work);
        } elif job.platform == "pe" {
            warnings = _link_pe(job, work);
        } else {
            raise NativeLinkError(f"no native linker for the {job.platform} format");
        }
        os.chmod(staged, 0o755);
        if sys.platform == "win32" {
            _win_replace_output(staged, final);
        } else {
            os.replace(staged, final);
        }
    } finally {
        job.output_path = final;
        shutil.rmtree(work, ignore_errors=True);
        if os.path.exists(staged) {
            os.unlink(staged);
        }
    }
    return warnings;
}

impl _win_replace_output(staged: str, final: str) {
    directory = os.path.dirname(os.path.abspath(final));
    prefix = f".{os.path.basename(final)}.old.";
    for name in os.listdir(directory) {
        if name.startswith(prefix) and name[len(prefix):].isdigit() {
            try {
                os.unlink(os.path.join(directory, name));
            } except OSError {}
        }
    }
    try {
        os.replace(staged, final);
    } except PermissionError {
        if not os.path.isfile(final) {
            raise;
        }
        n = 0;
        while os.path.exists(os.path.join(directory, f"{prefix}{n}")) {
            n += 1;
        }
        aside = os.path.join(directory, f"{prefix}{n}");
        os.replace(final, aside);
        try {
            os.replace(staged, final);
        } except OSError {
            os.replace(aside, final);
            raise;
        }
    }
}

impl _elf_interpreter(triple: str) -> str {
    candidates = ELF_INTERPRETERS.get(triple_arch_of(triple), []);
    for path in candidates {
        if os.path.exists(path) {
            return path;
        }
    }
    return candidates[0] if candidates else "";
}

impl _empty_object(work: str, triple: str) -> str {
    path = os.path.join(work, "empty.o");
    if not os.path.exists(path) {
        llvm.initialize_all_targets();
        llvm.initialize_all_asmprinters();
        llvm.initialize_all_asmparsers();
        target = llvm.Target.from_triple(triple);
        tm = target.create_target_machine(reloc="pic");
        module = llvm.parse_assembly(f'target triple = "{triple}"\n');
        with open(path, "wb") as f {
            f.write(tm.emit_object(module));
        }
    }
    return path;
}

impl _elf_stub_library(work: str, triple: str, soname: str, index: int) -> str {
    stub = os.path.join(work, f"stub{index}.so");
    _run_lld(
        [
            "ld.lld",
            "-shared",
            "-soname",
            soname,
            "--build-id=none",
            "-o",
            stub,
            _empty_object(work, triple)
        ],
        "stub library"
    );
    return stub;
}

impl _link_elf(job: NativeLinkJob, work: str) -> list[str] {
    inputs = _write_objects(work, job.objects, ".o");
    args = [
        "ld.lld",
        "-o",
        job.output_path,
        "--build-id=none",
        "-z",
        "noexecstack",
        "--hash-style=both"
    ];
    if job.static_musl {
        crt = [
            p
            for p in job.crt_objects
            if os.path.basename(p) != "crtn.o"
        ];
        crtn = [
            p
            for p in job.crt_objects
            if os.path.basename(p) == "crtn.o"
        ];
        args += ["-static", "--warn-unresolved-symbols"];
        args += crt + inputs + job.archives + crtn;
        return _run_lld(args, "static ELF");
    }
    args += ["-rpath", "$ORIGIN", "--enable-new-dtags"];
    if job.shared {
        args += ["-shared", "-soname", job.soname, "-Bsymbolic"];
        script = os.path.join(work, "exports.map");
        with open(script, "w") as f {
            f.write("{\n  global:\n");
            for sym in job.export_symbols {
                f.write(f'    "{sym}";\n');
            }
            f.write("  local: *;\n};\n");
        }
        args += ["--version-script", script];
    } else {
        args += [
            "-pie",
            "--dynamic-linker",
            _elf_interpreter(job.triple),
            "-z",
            "undefs",
            "-z",
            "dynamic-undefined-weak"
        ];
    }
    args.append("--no-as-needed");
    system = [
        lib
        for lib in job.needed_libs
        if os.path.basename(lib) in ELF_SYSTEM_LIBS
    ];
    ordered = [
        lib
        for lib in job.needed_libs
        if lib not in system
    ]
        + system;
    index = 0;
    for lib in ordered {
        args.append(_elf_stub_library(work, job.triple, lib, index));
        index += 1;
    }
    args += inputs + job.archives;
    return _run_lld(args, "shared ELF" if job.shared else "ELF");
}

impl _macho_version(triple: str, arch: str) -> str {
    import re;
    matched = re.search(r"macosx?(\d+(?:\.\d+)?)", triple.lower());
    if matched is not None {
        version = matched.group(1);
        return version if "." in version else version + ".0";
    }
    return MACHO_MIN_VERSION.get(arch, "11.0");
}

impl _tbd(path: str, install_name: str, target: str, symbols: list[str]) {
    lines = [
        "--- !tapi-tbd",
        "tbd-version: 4",
        f"targets: [ {target} ]",
        f"install-name: '{install_name}'",
        "current-version: 1"
    ];
    if symbols {
        quoted = ", ".join(f"'{s}'" for s in symbols);
        lines += [
            "exports:",
            f"  - targets: [ {target} ]",
            f"    symbols: [ {quoted} ]"
        ];
    }
    lines.append("...");
    with open(path, "w") as f {
        f.write("\n".join(lines) + "\n");
    }
}

impl _macho_install_name(lib: str) -> str {
    if lib.startswith("/") or lib.startswith("@") {
        return lib;
    }
    return f"@loader_path/{lib}";
}

impl macho_stub_symbols(
    job: NativeLinkJob, undefined: list[str]
) -> dict[str, list[str]] {
    by_lib: dict[str, list[str]] = {};
    for lib in [MACHO_SYSTEM_DYLIB] + job.needed_libs {
        by_lib.setdefault(_macho_install_name(lib), []);
    }
    if job.shared {
        return by_lib;
    }
    for sym in undefined {
        bare = sym[1:] if sym.startswith("_") else sym;
        if bare in job.archive_symbols {
            continue;
        }
        lib = job.symbol_lib_map.get(bare, MACHO_SYSTEM_DYLIB);
        if lib == "@process" {
            continue;
        }
        by_lib.setdefault(_macho_install_name(lib), []).append(sym);
    }
    return by_lib;
}

impl _link_macho(job: NativeLinkJob, work: str) -> list[str] {
    arch = MACHO_ARCH.get(triple_arch_of(job.triple), "arm64");
    version = _macho_version(job.triple, arch);
    target = f"{arch}-macos";
    inputs = _write_objects(work, job.objects, ".o");
    args = [
        "ld64.lld",
        "-arch",
        arch,
        "-platform_version",
        "macos",
        version,
        version,
        "-o",
        job.output_path,
        "-rpath",
        "@loader_path",
        "-undefined",
        "dynamic_lookup"
    ];
    if job.shared {
        args += ["-dylib", "-install_name", f"@rpath/{job.soname}"];
        for sym in job.export_symbols {
            args += ["-exported_symbol", "_" + sym];
        }
    }
    by_lib = macho_stub_symbols(job, _undefined_symbols(job.objects));
    index = 0;
    for lib in by_lib {
        stub = os.path.join(work, f"stub{index}.tbd");
        _tbd(stub, lib, target, by_lib[lib]);
        args.append(stub);
        index += 1;
    }
    args += inputs + job.archives;
    return _run_lld(args, "Mach-O dylib" if job.shared else "Mach-O");
}

impl _win_ir_file(file: str, pin: str) -> str {
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), file);
    with open(path, encoding="utf-8") as f {
        ir = f.read();
    }
    digest = hashlib.sha256(ir.encode("utf-8")).hexdigest();
    if digest != pin {
        raise NativeLinkError(
            f"{file} sha256 is {digest}, expected {pin} (WIN_IR_FLOORS); "
                + "update the pin when regenerating it"
        );
    }
    return ir;
}

impl win_ir(dll: str) -> str {
    (file, pin) = WIN_IR_FLOORS[dll][0];
    return _win_ir_file(file, pin);
}

impl win_ir_for(dll: str, names: set[str]) -> str {
    missing: list[str] = [];
    for (file, pin) in WIN_IR_FLOORS[dll] {
        ir = _win_ir_file(file, pin);
        missing = sorted(names - win_ir_names(ir));
        if not missing {
            return ir;
        }
    }
    raise NativeLinkError(
        f"the Windows {dll[:-4]} floor lacks {', '.join(missing)}; "
            + f"no system DLL provides {dll}"
    );
}

impl win_ir_names(ir: str) -> set[str] {
    return set(re.findall(r"^define (?!internal|private)[^@]*@(\w+)\(", ir, re.M));
}

impl win_zstd_ir -> str {
    return win_ir("zstd.dll");
}

impl win_zstd_names(ir: str) -> set[str] {
    return {
        name
        for name in win_ir_names(ir)
        if name.startswith("ZSTD_")
    };
}

impl win_ir_object(ir: str, tm: TargetMachine, kind: str) -> bytes {
    digest = hashlib.sha256(ir.encode("utf-8")).hexdigest();
    key = hashlib.sha256(f"{digest}\x1f{tm.triple}\x1f{kind}".encode()).hexdigest();
    path = os.path.join(str(get_jir_cache_dir()), "winfloor", key[:32] + ".o");
    try {
        with open(path, "rb") as f {
            return f.read();
        }
    } except OSError {}
    module = llvm.parse_assembly(ir);
    module.triple = tm.triple;
    module.data_layout = str(tm.target_data);
    image = tm.emit_object(module);
    try {
        atomic_write(path, image);
    } except OSError {}
    return image;
}

impl _pe_objects(job: NativeLinkJob, crt: str) -> list[bytes] {
    wanted: dict[str, set[str]] = {};
    for sym in _undefined_symbols(job.objects) {
        name = sym[len("__imp_"):] if sym.startswith("__imp_") else sym;
        dll = win_import_dll(name, job.symbol_lib_map.get(name), crt).lower();
        if dll in WIN_IR_FLOORS {
            wanted.setdefault(dll, set()).add(name);
        }
    }
    objects = list(job.objects);
    if not wanted {
        return objects;
    }
    llvm.initialize_all_targets();
    llvm.initialize_all_asmprinters();
    tm = llvm.Target.from_triple(job.triple).create_target_machine(
        reloc="pic", codemodel="small"
    );
    for dll in sorted(wanted) {
        objects.append(win_ir_object(win_ir_for(dll, wanted[dll]), tm, "pe"));
    }
    return objects;
}

impl _pe_check_deferred(job: NativeLinkJob, by_dll: dict[str, list[str]]) {
    beside = os.path.dirname(os.path.abspath(job.output_path));
    present = {
        name.lower()
        for name in (os.listdir(beside) if os.path.isdir(beside) else [])
        if os.path.isfile(os.path.join(beside, name))
    };
    missing = [
        dll
        for dll in sorted(by_dll)
        if dll.lower() in WIN_DEFERRED_FLOOR_DLLS and dll.lower() not in present
    ];
    if missing {
        names = ", ".join(missing);
        raise NativeLinkError(
            f"no Windows floor yet for {names}; neither Windows nor jac ships "
                + "them; to link anyway, put a build exporting the same C API "
                + f"under exactly these names ({names}) in {beside}, beside the "
                + "output; OpenSSL 3 ships as libssl-3-x64.dll and "
                + "libcrypto-3-x64.dll, so rename those copies"
        );
    }
}

impl win_ucrt_exports -> set[str] {
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), WIN_UCRT_EXPORTS);
    with open(path, encoding="ascii") as f {
        return set(f.read().split());
    }
}

impl _pe_imported_names(image: bytes, dll: str) -> list[str] {
    pe = struct.unpack_from("<I", image, 0x3C)[0];
    opt = pe + 24;
    table = opt + struct.unpack_from("<H", image, pe + 20)[0];
    sections = [
        struct.unpack_from("<IIII", image, table + 40 * i + 8)
        for i in range(struct.unpack_from("<H", image, pe + 6)[0])
    ];
    def at(rva: int) -> int {
        for (vsize, vaddr, rawsize, rawptr) in sections {
            if vaddr <= rva < vaddr + max(vsize, rawsize) {
                return rawptr + rva - vaddr;
            }
        }
        raise NativeLinkError(f"import table address {hex(rva)} is in no section");
    }
    def text(rva: int) -> str {
        start = at(rva);
        return image[start:image.index(b"\x00", start)].decode("ascii");
    }
    names: list[str] = [];
    directory = struct.unpack_from("<I", image, opt + 120)[0];
    row = at(directory) if directory else 0;
    while directory {
        (lookup, _stamp, _chain, name, thunks) = struct.unpack_from(
            "<IIIII", image, row
        );
        if name == 0 {
            break;
        }
        if text(name).lower() == dll {
            slot = at(lookup or thunks);
            value = struct.unpack_from("<Q", image, slot)[0];
            while value {
                if not (value >> 63) {
                    names.append(text((value & 0x7FFFFFFF) + 2));
                }
                slot += 8;
                value = struct.unpack_from("<Q", image, slot)[0];
            }
        }
        row += 20;
    }
    return names;
}

impl _pe_check_crt(image_path: str) {
    with open(image_path, "rb") as f {
        image = f.read();
    }
    exports = win_ucrt_exports();
    missing = sorted(
        name
        for name in _pe_imported_names(image, WIN_CRT_DLL)
        if name not in exports
    );
    if missing {
        raise NativeLinkError(
            f"{WIN_CRT_DLL} exports no {', '.join(missing)}, so the image "
                + "could not load; Windows has no such C function and jac has "
                + "no Windows floor for it yet"
        );
    }
}

impl pe_manifest_res -> bytes {
    xml = PE_EXE_MANIFEST.encode("ascii");
    head = "<IIHHHHIHHII";
    return struct.pack(head, 0, 32, 0xFFFF, 0, 0xFFFF, 0, 0, 0, 0, 0, 0)
        + struct.pack(head, len(xml), 32, 0xFFFF, 24, 0xFFFF, 1, 0, 0x30, 0x409, 0, 0)
        + xml
        + bytes(-len(xml) % 4);
}

impl _link_pe(job: NativeLinkJob, work: str) -> list[str] {
    arch = triple_arch_of(job.triple);
    machine = PE_MACHINE.get(arch);
    if machine is None {
        raise NativeLinkError(f"no PE target for {arch}");
    }
    crt = job.needed_libs[0] if job.needed_libs else "";
    objects = _pe_objects(job, crt);
    inputs = _write_objects(work, objects, ".obj");
    out = os.path.join(work, job.soname) if job.shared else job.output_path;
    args = [
        "lld-link",
        f"/out:{out}",
        f"/machine:{PE_LINK_MACHINE[arch]}",
        "/nodefaultlib",
        "/subsystem:console",
        "/Brepro",
        "/debug:symtab" if env_symmap_requested() else "/debug:none",
        "/opt:ref"
    ];
    export_lib = os.path.join(work, "export.lib");
    if job.shared {
        args += ["/dll", f"/entry:{PE_DLL_ENTRY}", f"/implib:{export_lib}"];
        for sym in job.export_symbols {
            args.append(f"/export:{sym}");
        }
    } else {
        args.append(f"/entry:{PE_EXE_ENTRY}");
        manifest = os.path.join(work, "manifest.res");
        with open(manifest, "wb") as f {
            f.write(pe_manifest_res());
        }
        args.append(manifest);
    }
    by_dll: dict[str, list[str]] = {};
    for sym in _undefined_symbols(objects) {
        name = sym[len("__imp_"):] if sym.startswith("__imp_") else sym;
        dll = win_import_dll(name, job.symbol_lib_map.get(name), crt);
        if name not in by_dll.setdefault(dll, []) {
            by_dll[dll].append(name);
        }
    }
    _pe_check_deferred(job, by_dll);
    index = 0;
    for dll in sorted(by_dll) {
        names = by_dll[dll];
        implib = os.path.join(work, f"import{index}.lib");
        llvm.write_import_library(
            dll, implib, machine, names, [win_import_name(n, dll) for n in names]
        );
        args.append(implib);
        index += 1;
    }
    args += inputs + job.archives;
    warnings = _run_lld(args, "PE DLL" if job.shared else "PE");
    _pe_check_crt(out);
    if out != job.output_path {
        shutil.move(out, job.output_path);
    }
    if job.import_lib {
        shutil.move(export_lib, job.import_lib);
    }
    return warnings;
}

impl link_wasm_module(job: WasmLinkJob) {
    work = tempfile.mkdtemp(prefix="jac-wasm-link-");
    try {
        inputs = _write_objects(work, job.objects, ".o");
        allow_file = "";
        if job.allowed_imports is not None {
            allow_file = os.path.join(work, "imports.txt");
            write_allowed_imports(allow_file, job.allowed_imports);
        }
        _run_lld(
            ["wasm-ld"]
                + wasm_ld_args(job.output_path, inputs, job.export_funcs, allow_file),
            "wasm"
        );
    } finally {
        shutil.rmtree(work, ignore_errors=True);
    }
}

impl write_symbol_map(output_path: str) {
    with open(output_path, "rb") as f {
        image = f.read();
    }
    rows = sorted(llvm.image_symbol_addresses(image), key=lambda (kv) { kv[1]; });
    text = "".join(f"{name} 0x{address:016x}\n" for (name, address) in rows);
    atomic_write(output_path + ".symmap", text.encode("utf-8"));
}
