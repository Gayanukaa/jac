"""Congruence probe: `import signal` answers what Windows CPython answers.
Lane-specific lines (the SIGINT default handler) are not printed."""

import from signal {
    signal,
    getsignal,
    raise_signal,
    strsignal,
    valid_signals,
    default_int_handler,
    SIGINT,
    SIGILL,
    SIGFPE,
    SIGSEGV,
    SIGTERM,
    SIGBREAK,
    SIGABRT,
    SIG_DFL,
    SIG_IGN,
    NSIG,
    CTRL_C_EVENT,
    CTRL_BREAK_EVENT
}

glob fired: list[int] = [];

def h(signum: int, frame: any) {
    fired.append(signum);
}

with entry {
    print(
        "ids="
            + str([int(SIGINT), int(SIGILL), int(SIGFPE), int(SIGSEGV), int(SIGTERM)])
    );
    print("ids2=" + str([int(SIGBREAK), int(SIGABRT), int(NSIG)]));
    print("ctrl=" + str([int(CTRL_C_EVENT), int(CTRL_BREAK_EVENT)]));
    print("dih=" + str(default_int_handler is not None));
    print("valid=" + str(sorted([int(s) for s in valid_signals()])));
    for s in range(0, 25) {
        try {
            print("strsignal " + str(s) + " " + str(strsignal(s)));
        } except ValueError as e {
            print("strsignal " + str(s) + " ValueError " + str(e));
        }
    }
    for s in [SIGINT, SIGILL, SIGFPE, SIGSEGV, SIGTERM, SIGBREAK, SIGABRT] {
        signal(s, h);
        print("installed " + str(int(s)) + " " + str(getsignal(s) is h));
        raise_signal(s);
        raise_signal(s);
        print("fired " + str(int(s)) + " " + str(fired));
        fired.clear();
        signal(s, SIG_IGN);
        raise_signal(s);
        print(
            "ign " + str(int(s)) + " " + str(fired) + " " + str(getsignal(s) is SIG_IGN)
        );
        prev = signal(s, SIG_DFL);
        print(
            "dfl "
                + str(int(s))
                + " "
                + str(prev is SIG_IGN)
                + " "
                + str(getsignal(s) is SIG_DFL)
        );
    }
    for s in [0, 1, 3, 23, 100, -1] {
        try {
            raise_signal(s);
            print("raise_signal " + str(s) + " ok");
        } except OSError as e {
            print("raise_signal " + str(s) + " OSError " + str(e));
        }
    }
    for s in [0, 1, 6, 23, -1] {
        try {
            signal(s, h);
            print("signal " + str(s) + " ok");
        } except ValueError as e {
            print("signal " + str(s) + " ValueError " + str(e));
        }
    }
    for s in [0, 23, -1] {
        try {
            getsignal(s);
            print("getsignal " + str(s) + " ok");
        } except ValueError as e {
            print("getsignal " + str(s) + " ValueError " + str(e));
        }
    }
    print("getsignal-1 " + str(getsignal(1) is None));
    print("done");
}
