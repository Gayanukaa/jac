impl _lo32(buf: bytes) -> int {
    return int.from_bytes(buf[0:4], "little");
}

impl _lo64(buf: bytes) -> int {
    return int.from_bytes(buf[0:8], "little");
}

impl _wide(data: bytes) -> int {
    count = 0;
    if len(data) > 0 {
        count = int(
            MultiByteToWideChar(u32(_CP_UTF8), u32(0), data, i32(len(data)), 0, i32(0))
        );
    }
    buf = calloc(count + 1, 2);
    if count > 0 {
        MultiByteToWideChar(
            u32(_CP_UTF8), u32(0), data, i32(len(data)), buf, i32(count)
        );
    }
    return buf;
}

impl wp_pipe -> list[int] {
    read_end = b"\x00" * 8;
    write_end = b"\x00" * 8;
    if CreatePipe(read_end, write_end, 0, u32(_PIPE_SIZE)) == 0 {
        return [int(GetLastError()), -1, -1];
    }
    return [0, _lo64(read_end), _lo64(write_end)];
}

impl wp_close(handle: int) -> int {
    return int(CloseHandle(handle));
}

impl wp_std(which: int) -> int {
    handle = GetStdHandle(i32(-10 - which));
    return 0 if handle == -1 else handle;
}

impl wp_osfhandle(fd: int) -> int {
    return _get_osfhandle(i32(fd));
}

impl wp_devnull -> int {
    name = _wide(b"NUL");
    handle = CreateFileW(
        name,
        u32(_GENERIC_READ_WRITE),
        u32(_FILE_SHARE_READ_WRITE),
        0,
        u32(_OPEN_EXISTING),
        u32(0),
        0
    );
    free(name);
    return handle;
}

impl wp_si_new -> int {
    si = calloc(1, _SIEX_SIZE);
    __mem_store_i32(si, i32(_SI_SIZE));
    return si;
}

impl wp_si_set(si: int, slot: int, source: int) -> int {
    flags = int(__mem_load_i32(si + _SI_FLAGS));
    __mem_store_i32(si + _SI_FLAGS, i32(flags | _STARTF_USESTDHANDLES));
    if source == 0 {
        return 0;
    }
    if source == -1 {
        return _ERROR_INVALID_HANDLE;
    }
    target = b"\x00" * 8;
    me = GetCurrentProcess();
    if DuplicateHandle(
        me, source, me, target, u32(0), i32(1), u32(_DUPLICATE_SAME_ACCESS)
    )
        == 0 {
        return int(GetLastError());
    }
    __mem_store_i64(si + _SI_STD + slot * 8, _lo64(target));
    return 0;
}

impl wp_si_hide(si: int) {
    flags = int(__mem_load_i32(si + _SI_FLAGS));
    __mem_store_i32(si + _SI_FLAGS, i32(flags | _STARTF_USESHOWWINDOW));
}

impl wp_si_free(si: int) {
    slot = 0;
    while slot < 3 {
        handle = __mem_load_i64(si + _SI_STD + slot * 8);
        if handle != 0 {
            CloseHandle(handle);
        }
        slot += 1;
    }
    free(si);
}

impl wp_spawn(
    application: str,
    command: str,
    environment: bytes,
    has_environment: bool,
    directory: str,
    si: int
) -> list[int] {
    app_w = _wide(application.encode()) if application != "" else 0;
    command_w = _wide(command.encode());
    env_w = _wide(environment) if has_environment else 0;
    directory_w = _wide(directory.encode()) if directory != "" else 0;
    flags = _CREATE_UNICODE_ENVIRONMENT;
    inherit = 0;
    handles = calloc(3, 8);
    count = 0;
    slot = 0;
    while slot < 3 {
        handle = __mem_load_i64(si + _SI_STD + slot * 8);
        if handle != 0 {
            __mem_store_i64(handles + count * 8, handle);
            count += 1;
        }
        slot += 1;
    }
    attrs = 0;
    if count > 0 {
        size = b"\x00" * 8;
        InitializeProcThreadAttributeList(0, u32(1), u32(0), size);
        attrs = calloc(1, _lo64(size));
        InitializeProcThreadAttributeList(attrs, u32(1), u32(0), size);
        UpdateProcThreadAttribute(
            attrs, u32(0), u64(_HANDLE_LIST), handles, u64(count * 8), 0, 0
        );
        __mem_store_i64(si + _SI_ATTRS, attrs);
        __mem_store_i32(si, i32(_SIEX_SIZE));
        flags = flags | _EXTENDED_STARTUPINFO_PRESENT;
        inherit = 1;
    }
    info = calloc(1, 24);
    ok = CreateProcessW(
        app_w, command_w, 0, 0, i32(inherit), u32(flags), env_w, directory_w, si, info
    );
    out = [int(GetLastError()), -1, 0];
    if ok != 0 {
        CloseHandle(__mem_load_i64(info + 8));
        out = [0, int(__mem_load_i32(info + 16)), __mem_load_i64(info)];
    }
    if attrs != 0 {
        DeleteProcThreadAttributeList(attrs);
        free(attrs);
    }
    free(info);
    free(handles);
    for buf in [app_w, command_w, env_w, directory_w] {
        if buf != 0 {
            free(buf);
        }
    }
    return out;
}

impl wp_avail(pipe: int) -> int {
    available = b"\x00" * 8;
    if PeekNamedPipe(pipe, 0, u32(0), 0, available, 0) == 0 {
        return -1;
    }
    return _lo32(available);
}

impl wp_read(pipe: int, size: int) -> bytes {
    buf = b"\x00" * size;
    got = b"\x00" * 8;
    if ReadFile(pipe, buf, u32(size), got, 0) == 0 {
        return b"";
    }
    return buf[:_lo32(got)];
}

impl wp_nowait(pipe: int) -> int {
    return int(SetNamedPipeHandleState(pipe, b"\x01\x00\x00\x00", 0, 0));
}

impl wp_write(pipe: int, data: bytes) -> int {
    put = b"\x00" * 8;
    if WriteFile(pipe, data, u32(len(data)), put, 0) == 0 {
        return -1;
    }
    return _lo32(put);
}

impl wp_wait(process: int, milliseconds: int) -> int {
    limit = milliseconds if milliseconds >= 0 else _INFINITE;
    if WaitForSingleObject(process, u32(limit)) != 0 {
        return -1;
    }
    return wp_exit_code(process);
}

impl wp_exit_code(process: int) -> int {
    code = b"\x00" * 8;
    GetExitCodeProcess(process, code);
    return _lo32(code);
}

impl wp_terminate(process: int) -> int {
    if TerminateProcess(process, u32(1)) != 0 {
        return 0;
    }
    return int(GetLastError());
}

impl wp_now_ms -> int {
    return int(GetTickCount64());
}

impl wp_sleep(milliseconds: int) {
    Sleep(u32(milliseconds));
}
