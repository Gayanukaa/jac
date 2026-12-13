impl _check_signum(signum: int) {
    if signum < 1 or signum >= NSIG {
        raise ValueError("signal number out of range");
    }
}

impl _sig_dfl_impl(signum: int, frame: any) {}

impl _sig_ign_impl(signum: int, frame: any) {}

impl default_int_handler(signalnum: int, frame: any) {
    raise KeyboardInterrupt();
}

impl signal(signalnum: int, handler: Callable[[int, any], None]) -> any {
    if signalnum not in valid_signals() {
        raise ValueError("invalid signal value");
    }
    prev = getsignal(signalnum);
    if handler is SIG_DFL {
        old = sig_install_addr(signalnum, 0);
    } elif handler is SIG_IGN {
        old = sig_install_addr(signalnum, 1);
    } else {
        old = sig_install_fn(signalnum, handler);
    }
    if old == -1 {
        raise_errno(last_errno());
    }
    _shadow[signalnum] = handler;
    return prev;
}

impl getsignal(signalnum: int) -> any {
    _check_signum(signalnum);
    if signalnum in _shadow {
        return _shadow[signalnum];
    }
    if signalnum in valid_signals() {
        return SIG_DFL;
    }
    return None;
}

impl raise_signal(signalnum: int) {
    if signalnum != _SIGABRT_COMPAT and signalnum not in valid_signals() {
        raise_errno(_EINVAL);
    }
    rc = sig_kill_self(signalnum);
    if rc != 0 {
        raise_errno(last_errno());
    }
}

impl strsignal(signalnum: int) -> (str | None) {
    _check_signum(signalnum);
    if signalnum in _SIG_DESCR {
        return _SIG_DESCR[signalnum];
    }
    return None;
}

impl valid_signals -> list[int] {
    return [SIGINT, SIGILL, SIGFPE, SIGSEGV, SIGTERM, SIGBREAK, SIGABRT];
}
