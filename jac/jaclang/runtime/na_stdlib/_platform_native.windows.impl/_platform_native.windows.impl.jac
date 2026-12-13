impl plat_uname_ok -> bool {
    __mem_store_i32(_PLAT_OSV, i32(284));
    return RtlGetVersion(_PLAT_OSV) == 0;
}

impl _c_str(address: int) -> str {
    length = strlen(address);
    copied = b"\x00" * int(length);
    memcpy(copied, address, length);
    return copied.decode();
}

impl _env(name: str) -> str {
    address = getenv(name);
    if address == 0 {
        return "";
    }
    return _c_str(address);
}

impl _osv(offset: int) -> int {
    return int(__mem_load_i32(_PLAT_OSV + offset));
}

impl plat_sysname -> str {
    return "Windows";
}

impl plat_nodename -> str {
    buf = malloc(1284);
    __mem_store_i32(buf + 512, i32(256));
    name = "";
    if GetComputerNameExW(i32(5), buf, buf + 512) != 0 {
        written = WideCharToMultiByte(
            i32(65001), i32(0), buf, i32(-1), buf + 516, i32(768), 0, 0
        );
        if written > 0 {
            name = _c_str(buf + 516);
        }
    }
    free(buf);
    return name;
}

impl plat_release -> str {
    key = _osv(4) * 100000000 + _osv(8) * 1000000 + _osv(12);
    client = int(__mem_load_i8(_PLAT_OSV + 282)) == 1;
    for (floor, name) in (_PLAT_CLIENT if client else _PLAT_SERVER) {
        if floor <= key {
            return name;
        }
    }
    return "";
}

impl plat_version -> str {
    return str(_osv(4)) + "." + str(_osv(8)) + "." + str(_osv(12));
}

impl plat_machine -> str {
    return _env("PROCESSOR_ARCHITEW6432") or _env("PROCESSOR_ARCHITECTURE");
}

impl plat_uname_p -> str {
    return _env("PROCESSOR_IDENTIFIER") or plat_machine();
}

impl plat_libc_name -> str {
    return "";
}

impl plat_libc_version -> str {
    return "";
}

impl plat_arch_bits -> str {
    return "64bit";
}

impl plat_arch_linkage -> str {
    return "WindowsPE";
}

impl plat_macos_release -> str {
    return "";
}
