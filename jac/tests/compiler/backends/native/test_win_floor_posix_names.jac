"""The Windows floor defines the POSIX names ucrtbase.dll and kernel32.dll lack: pread
(launcher), chmod, utime, link, symlink (tar), sched_yield (re), getdelim, BSD sockets."""
import re;
import from jaclang.compiler.backends.native.win_floor {
    win_import_dll,
    win_import_name
}
import from jaclang.compiler.backends.native.win_floor_ir {
    WIN_FLOOR_IR,
    WIN_FLOOR_KERNEL32
}

glob POSIX_NAMES: list[str] = [
         "pread",
         "chmod",
         "utime",
         "link",
         "symlink",
         "sched_yield",
         "malloc_usable_size",
         "getdelim",
         "socket",
         "__connect",
         "send",
         "recv",
         "shutdown",
         "getaddrinfo",
         "freeaddrinfo",
         "gai_strerror"
     ];

test "the floor IR defines each POSIX name the runtime imports" {
    defined = set(re.findall(r"^define [^@]*@(\w+)\(", WIN_FLOOR_IR, re.M));
    missing = [
        name
        for name in POSIX_NAMES
        if name not in defined
    ];
    assert not missing , f"win_floor_ir.jac does not define {missing}";
}

test "the floor's new Win32 calls import from kernel32" {
    for name in [
        "ReadFile",
        "CreateFileW",
        "SetFileTime",
        "CreateHardLinkW",
        "CreateSymbolicLinkW",
        "LoadLibraryExW",
        "SwitchToThread",
        "CreateIoCompletionPort",
        "PostQueuedCompletionStatus",
        "GetQueuedCompletionStatus",
        "WaitForMultipleObjects",
        "GetCurrentThreadId"
    ] {
        assert name in WIN_FLOOR_KERNEL32 , name;
        assert win_import_dll(name, None) == "kernel32.dll" , name;
    }
}

test "the floor's socket calls import from ws2_32, and close alone imports none" {
    names = set(re.findall(r"^declare [^@]*@__ws2_(\w+)\(", WIN_FLOOR_IR, re.M));
    assert names
        == {
            "socket",
            "connect",
            "send",
            "recv",
            "shutdown",
            "closesocket",
            "getaddrinfo",
            "freeaddrinfo",
            "WSAStartup",
            "WSAGetLastError"
        } , names;
    for name in names {
        assert win_import_dll("__ws2_" + name, None) == "ws2_32.dll" , name;
        assert win_import_name("__ws2_" + name, "ws2_32.dll") == name , name;
    }
    close = re.search(r"^define [^@]*@close\(.*?^\}", WIN_FLOOR_IR, re.M | re.S);
    assert close and "@_close(" in close.group(0);
    assert "@__ws2_" not in close.group(0) , "every image that closes a file would import ws2_32.dll";
}

test "dlopen loads through LoadLibraryExW" {
    assert "LoadLibraryW" not in WIN_FLOOR_KERNEL32;
    assert re.search(r"call ptr @LoadLibraryExW\(", WIN_FLOOR_IR);
}

test "sqlite3 imports bind to the system winsqlite3.dll" {
    assert win_import_dll("sqlite3_open", "sqlite3.dll") == "winsqlite3.dll";
    assert win_import_dll("sqlite3_open", "SQLite3.dll") == "winsqlite3.dll";
    assert win_import_dll("ZSTD_isError", "zstd.dll") == "zstd.dll";
}
