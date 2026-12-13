impl _trampoline(signum: i32) {
    signal(signum, _trampoline);
    num = int(signum);
    if num in _fn_handlers {
        _fn_handlers[num](num, None);
    }
}

impl sig_install_fn(signum: int, handler: Callable[[int, any], None]) -> int {
    _fn_handlers[signum] = handler;
    old = signal(i32(signum), _trampoline);
    if old == -1 {
        del _fn_handlers[signum];
    }
    return old;
}

impl sig_install_addr(signum: int, handler: int) -> int {
    if signum in _fn_handlers {
        del _fn_handlers[signum];
    }
    return signal(i32(signum), handler);
}

impl sig_kill_self(signum: int) -> int {
    return `raise(i32(signum));
}
