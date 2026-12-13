"""Windows congruence probe: `import subprocess` must answer what CPython answers.
Uses cmd, findstr and ping; prints no exception messages, as their text differs."""

import from subprocess {
    PIPE,
    STDOUT,
    DEVNULL,
    run,
    call,
    check_call,
    check_output,
    Popen,
    CalledProcessError,
    TimeoutExpired
}

glob EMPTY_ENV: dict[str, str] = {},
     BIG_INPUT: str = ("x" * 99 + "\n") * 5000;

with entry {
    cp = run(["cmd", "/c", "echo hello"], capture_output=True, text=True);
    o1: str = str(cp.stdout);
    print("rc=" + str(cp.returncode) + " out=" + o1.strip());

    cp2 = run("echo via-shell", shell=True, capture_output=True, text=True);
    o2: str = str(cp2.stdout);
    print("rc2=" + str(cp2.returncode) + " out2=" + o2.strip());

    cp3 = run(
        ["cmd", "/c", "echo out& echo err 1>&2& exit /b 3"],
        capture_output=True,
        text=True
    );
    o3: str = str(cp3.stdout);
    e3: str = str(cp3.stderr);
    print("rc3=" + str(cp3.returncode) + " o3=" + o3.strip() + " e3=" + e3.strip());

    cp4 = run(["findstr", "d"], capture_output=True, text=True, input="stdin-data");
    o4: str = str(cp4.stdout);
    print("rc4=" + str(cp4.returncode) + " o4=" + o4.strip());

    cp5 = run(
        ["cmd", "/c", "echo o& echo e 1>&2"], stdout=PIPE, stderr=STDOUT, text=True
    );
    o5: str = str(cp5.stdout);
    print("merge=" + o5.strip().replace("\n", ","));

    cp5b = run(["cmd", "/c", "echo o& echo e 1>&2"], stdout=PIPE, stderr=STDOUT);
    o5b: bytes = cp5b.stdout;
    print("merge-bytes=" + o5b.decode().replace("\r", "<CR>").replace("\n", "<LF>"));

    cp6 = run(
        "echo %PROBE_V%",
        shell=True,
        env={"PROBE_V": "envval"},
        capture_output=True,
        text=True
    );
    o6: str = str(cp6.stdout);
    print("env=" + o6.strip());

    cp7 = run(["cmd", "/c", "cd"], capture_output=True, text=True, cwd="C:\\Windows");
    o7: str = str(cp7.stdout);
    print("cwd=" + o7.strip());

    cp8 = run(["cmd", "/c", "echo gone"], stdout=DEVNULL, stderr=DEVNULL);
    print("devnull rc=" + str(cp8.returncode) + " out-none=" + str(cp8.stdout is None));

    print("call=" + str(call(["cmd", "/c", "exit /b 0"])));

    out = check_output(["cmd", "/c", "echo ck"], text=True);
    os_: str = str(out);
    print("cko=" + os_.strip());

    try {
        check_call(["cmd", "/c", "exit /b 1"]);
        print("cce-missed");
    } except CalledProcessError as cpe {
        print("cce-raised alias=" + str(cpe.stdout is cpe.output));
    }

    cpok = run(["cmd", "/c", "exit /b 0"], capture_output=True);
    cpok.check_returncode();
    print("crc-ok");

    print("neg-rc=" + str(run(["cmd", "/c", "exit /b -1"]).returncode));

    try {
        run(["ping", "-n", "30", "127.0.0.1"], stdout=DEVNULL, timeout=0.2);
        print("te-missed");
    } except TimeoutExpired {
        print("te-raised");
    }

    p = Popen(args=["ping", "-n", "30", "127.0.0.1"], stdout=DEVNULL);
    p.terminate();
    prc = p.`wait();
    p.kill();
    print("term-rc=" + str(prc) + " after=" + str(p.returncode));

    p2 = Popen(args=["cmd", "/c", "echo popen-out"], stdout=PIPE, text=True);
    (po, pe) = p2.communicate();
    pos: str = str(po);
    print("popen-out=" + pos.strip() + " err-none=" + str(pe is None));

    try {
        run(["C:\\nonexistent-jac-probe-binary.exe"], capture_output=True);
        print("fnf-missed");
    } except FileNotFoundError {
        print("fnf-raised");
    }

    try {
        run(["C:\\Windows"]);
        print("perm-missed");
    } except PermissionError {
        print("perm-raised");
    }

    cp9 = run(
        ["cmd", "/c", "echo H[%USERPROFILE%]"],
        env=EMPTY_ENV,
        capture_output=True,
        text=True
    );
    o9: str = str(cp9.stdout);
    print("emptyenv=" + o9.strip());

    cpq = run(
        ["cmd", "/c", "echo", "a b", "q\"x", "t\\\\", "e\\\"f", ""],
        capture_output=True,
        text=True
    );
    oq: str = str(cpq.stdout);
    print("quote=" + oq.strip());

    cpl = run(["cmd", "/c", "echo", "x"], shell=True, capture_output=True, text=True);
    ol: str = str(cpl.stdout);
    print("shell-list=" + ol.strip());

    cpt = run(["findstr", "x"], input="ax\nbx\r\ncx", capture_output=True, text=True);
    print("text-in=" + str(cpt.stdout).replace("\n", "|"));

    cpb = run(["findstr", "x"], input=b"ax\nbx\r\ncx", capture_output=True);
    ob: bytes = cpb.stdout;
    print("bytes-in=" + ob.decode().replace("\r", "<CR>").replace("\n", "<LF>"));

    cpg = run(["findstr", "x"], input=BIG_INPUT, capture_output=True, text=True);
    og: str = str(cpg.stdout);
    print("big=" + str(len(og)) + " rc=" + str(cpg.returncode));

    p3 = Popen(args=["findstr", "x"], stdin=PIPE, stdout=PIPE, text=True);
    (po3, _pe3) = p3.communicate();
    po3s: str = str(po3);
    print("cat-len=" + str(len(po3s)) + " pid-pos=" + str(p3.pid > 0));

    try {
        run(["cmd", "/c", "exit /b 0"], stdin=PIPE, input="x");
        print("ve-stdin-missed");
    } except ValueError {
        print("ve-stdin-raised");
    }

    try {
        run(["cmd", "/c", "exit /b 0"], capture_output=True, stdout=PIPE);
        print("ve-capture-missed");
    } except ValueError {
        print("ve-capture-raised");
    }

    try {
        run([]);
        print("empty-args-missed");
    } except OSError {
        print("empty-args-raised");
    }

    print("done");
}
