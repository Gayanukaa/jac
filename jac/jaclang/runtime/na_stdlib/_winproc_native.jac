import from c { def _get_osfhandle(fd: i32) -> int;  }
import from c { def calloc(count: int, size: int) -> int;  }
import from c { def free(p: int);  }
import from kernel32 { def GetLastError -> u32;  }
import from kernel32 { def CloseHandle(handle: int) -> i32;  }
import from kernel32 { def GetCurrentProcess -> int;  }
import from kernel32 { def GetStdHandle(which: i32) -> int;  }
import from kernel32 {
    def CreatePipe(
        read_end: bytes, write_end: bytes, attributes: int, size: u32
    ) -> i32;
}
import from kernel32 {
    def DuplicateHandle(
        source_process: int,
        source: int,
        target_process: int,
        target: bytes,
        access: u32,
        inherit: i32,
        options: u32
    ) -> i32;
}
import from kernel32 {
    def CreateFileW(
        name: int,
        access: u32,
        share: u32,
        attributes: int,
        disposition: u32,
        flags: u32,
        template: int
    ) -> int;
}
import from kernel32 {
    def MultiByteToWideChar(
        codepage: u32, flags: u32, text: bytes, length: i32, wide: int, wide_length: i32
    ) -> i32;
}
import from kernel32 {
    def InitializeProcThreadAttributeList(
        attribute_list: int, count: u32, flags: u32, size: bytes
    ) -> i32;
}
import from kernel32 {
    def UpdateProcThreadAttribute(
        attribute_list: int,
        flags: u32,
        attribute: u64,
        value: int,
        size: u64,
        previous: int,
        returned: int
    ) -> i32;
}
import from kernel32 { def DeleteProcThreadAttributeList(attribute_list: int);  }
import from kernel32 {
    def CreateProcessW(
        application: int,
        command: int,
        process_attributes: int,
        thread_attributes: int,
        inherit: i32,
        flags: u32,
        environment: int,
        directory: int,
        startup: int,
        info: int
    ) -> i32;
}
import from kernel32 {
    def PeekNamedPipe(
        pipe: int, buffer: int, size: u32, got: int, available: bytes, left: int
    ) -> i32;
}
import from kernel32 {
    def ReadFile(
        file: int, buffer: bytes, size: u32, got: bytes, overlapped: int
    ) -> i32;
}
import from kernel32 {
    def WriteFile(
        file: int, buffer: bytes, size: u32, put: bytes, overlapped: int
    ) -> i32;
}
import from kernel32 {
    def SetNamedPipeHandleState(
        pipe: int, mode: bytes, count: int, timeout: int
    ) -> i32;
}
import from kernel32 {
    def WaitForSingleObject(handle: int, milliseconds: u32) -> u32;
}
import from kernel32 { def GetExitCodeProcess(process: int, code: bytes) -> i32;  }
import from kernel32 { def TerminateProcess(process: int, code: u32) -> i32;  }
import from kernel32 { def GetTickCount64 -> u64;  }
import from kernel32 { def Sleep(milliseconds: u32);  }

glob _CP_UTF8: int = 65001,
     _PIPE_SIZE: int = 65536,
     _SI_SIZE: int = 104,
     _SIEX_SIZE: int = 112,
     _SI_FLAGS: int = 60,
     _SI_STD: int = 80,
     _SI_ATTRS: int = 104,
     _STARTF_USESHOWWINDOW: int = 1,
     _STARTF_USESTDHANDLES: int = 256,
     _DUPLICATE_SAME_ACCESS: int = 2,
     _ERROR_INVALID_HANDLE: int = 6,
     _GENERIC_READ_WRITE: int = 3221225472,
     _FILE_SHARE_READ_WRITE: int = 3,
     _OPEN_EXISTING: int = 3,
     _HANDLE_LIST: int = 131074,
     _CREATE_UNICODE_ENVIRONMENT: int = 1024,
     _EXTENDED_STARTUPINFO_PRESENT: int = 524288,
     _INFINITE: int = 4294967295;

def _lo32(buf: bytes) -> int;

def _lo64(buf: bytes) -> int;

def _wide(data: bytes) -> int;

def:pub wp_pipe -> list[int];

def:pub wp_close(handle: int) -> int;

def:pub wp_std(which: int) -> int;

def:pub wp_osfhandle(fd: int) -> int;

def:pub wp_devnull -> int;

def:pub wp_si_new -> int;

def:pub wp_si_set(si: int, slot: int, source: int) -> int;

def:pub wp_si_hide(si: int);

def:pub wp_si_free(si: int);

def:pub wp_spawn(
    application: str,
    command: str,
    environment: bytes,
    has_environment: bool,
    directory: str,
    si: int
) -> list[int];

def:pub wp_avail(pipe: int) -> int;

def:pub wp_read(pipe: int, size: int) -> bytes;

def:pub wp_nowait(pipe: int) -> int;

def:pub wp_write(pipe: int, data: bytes) -> int;

def:pub wp_wait(process: int, milliseconds: int) -> int;

def:pub wp_exit_code(process: int) -> int;

def:pub wp_terminate(process: int) -> int;

def:pub wp_now_ms -> int;

def:pub wp_sleep(milliseconds: int);
