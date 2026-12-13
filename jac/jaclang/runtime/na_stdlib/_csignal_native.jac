import from c { def signal(signum: i32, handler: int) -> int;  }
import from c { def `raise(signum: i32) -> i32;  }

glob _fn_handlers: dict[int, Callable[[int, any], None]] = {};

def _trampoline(signum: i32);

def:pub sig_install_fn(signum: int, handler: Callable[[int, any], None]) -> int;

def:pub sig_install_addr(signum: int, handler: int) -> int;

def:pub sig_kill_self(signum: int) -> int;
