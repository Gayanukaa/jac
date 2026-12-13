import from ._csignal_native { sig_install_fn, sig_install_addr, sig_kill_self }
import from ._errno_native { last_errno, raise_errno }

glob:pub SIGINT: int = 2,
     SIGILL: int = 4,
     SIGFPE: int = 8,
     SIGSEGV: int = 11,
     SIGTERM: int = 15,
     SIGBREAK: int = 21,
     SIGABRT: int = 22,
     NSIG: int = 23,
     CTRL_C_EVENT: int = 0,
     CTRL_BREAK_EVENT: int = 1;

glob _SIGABRT_COMPAT: int = 6,
     _EINVAL: int = 22,
     _shadow: dict[int, Callable[[int, any], None]] = {};

def _check_signum(signum: int);

def _sig_dfl_impl(signum: int, frame: any);

def _sig_ign_impl(signum: int, frame: any);

glob:pub SIG_DFL: Callable[[int, any], None] = _sig_dfl_impl,
     SIG_IGN: Callable[[int, any], None] = _sig_ign_impl;

def:pub default_int_handler(signalnum: int, frame: any);

def:pub signal(signalnum: int, handler: Callable[[int, any], None]) -> any;

def:pub getsignal(signalnum: int) -> any;

def:pub raise_signal(signalnum: int);

glob _SIG_DESCR: dict[int, str] = {
         2: "Interrupt",
         4: "Illegal instruction",
         8: "Floating-point exception",
         11: "Segmentation fault",
         15: "Terminated",
         22: "Aborted"
     };

def:pub strsignal(signalnum: int) -> (str | None);

def:pub valid_signals -> list[int];
