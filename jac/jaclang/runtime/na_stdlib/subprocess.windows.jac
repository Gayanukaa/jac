import os;
import from ._winproc_native {
    wp_pipe,
    wp_close,
    wp_std,
    wp_osfhandle,
    wp_devnull,
    wp_si_new,
    wp_si_set,
    wp_si_hide,
    wp_si_free,
    wp_spawn,
    wp_avail,
    wp_read,
    wp_nowait,
    wp_write,
    wp_wait,
    wp_exit_code,
    wp_terminate,
    wp_now_ms,
    wp_sleep
}

glob:pub PIPE: int = -1,
     STDOUT: int = -2,
     DEVNULL: int = -3;

glob _WNOHANG: int = 1,
     _STILL_ACTIVE: int = 259,
     _ERROR_INVALID_HANDLE: int = 6,
     _WRITE_CHUNK: int = 4096,
     _READ_CHUNK: int = 65536,
     _IDLE_SPINS: int = 64,
     _processes: dict[int, int] = {};

obj:pub SubprocessError(Exception) {}

obj:pub CalledProcessError(SubprocessError) {
    has returncode: int = 0,
        cmd: any = None,
        output: any = None,
        stderr: any = None,
        stdout: any = None;

    def postinit;
}

obj:pub TimeoutExpired(SubprocessError) {
    has cmd: any = None,
        timeout: any = None,
        output: any = None,
        stderr: any = None,
        stdout: any = None;

    def postinit;
}

obj:pub CompletedProcess {
    has args: any = None,
        returncode: int = 0,
        stdout: any = None,
        stderr: any = None;

    def check_returncode;
}

def _to_bytes(data: any, text: bool) -> bytes;

def _millis(timeout: (int | float | None)) -> int;

def _deadline_ms(timeout: (int | float | None)) -> int;

def _raise_winerror(code: int, operation: str);

def _list2cmdline(seq: list[str]) -> str;

def _env_block(env: dict[str, str]) -> bytes;

def _set_slot(si: int, slot: int, spec: (int | None), pipe_end: int) -> int;

def _wait_pid(pid: int, milliseconds: int) -> int;

obj:pub Popen {
    has args: (str | list[str]) = "",
        stdin: (int | None) = None,
        stdout: (int | None) = None,
        stderr: (int | None) = None,
        text: bool = False,
        cwd: (str | None) = None,
        env: (dict[str, str] | None) = None,
        shell: bool = False,
        returncode: (int | None) = None,
        pid: int = -1,
        _stdin_w: int = -1,
        _stdout_r: int = -1,
        _stderr_r: int = -1;

    def postinit;
    def _fa_stdio(
        fa: int, in_pipe: list[int], out_pipe: list[int], err_pipe: list[int]
    ) -> int;

    def _render(data: bytes) -> any;
    def _reap(options: int) -> int;
    def poll -> any;
    def `wait(timeout: (int | float | None) = None) -> int;
    def _raise_timeout(timeout: (int | float | None), out: bytes, err: bytes);
    def communicate(
        input: any = None, timeout: (int | float | None) = None
    ) -> tuple[(any, any)];

    def kill;
    def terminate;
}

def:pub run(
    args: (str | list[str]),
    capture_output: bool = False,
    text: bool = False,
    check: bool = False,
    input: any = None,
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False,
    stdin: (int | None) = None,
    stdout: (int | None) = None,
    stderr: (int | None) = None
) -> CompletedProcess;

def:pub call(
    args: (str | list[str]),
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> int;

def:pub check_call(
    args: (str | list[str]),
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> int;

def:pub check_output(
    args: (str | list[str]),
    text: bool = False,
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> any;
