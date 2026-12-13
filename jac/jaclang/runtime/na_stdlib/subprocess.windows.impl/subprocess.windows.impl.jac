impl CalledProcessError.postinit {
    if self.stdout is None {
        self.stdout = self.output;
    }
}

impl TimeoutExpired.postinit {
    if self.stdout is None {
        self.stdout = self.output;
    }
}

impl CompletedProcess.check_returncode {
    if self.returncode != 0 {
        raise CalledProcessError(
            returncode=self.returncode,
            cmd=self.args,
            output=self.stdout,
            stderr=self.stderr
        );
    }
}

impl _to_bytes(data: any, text: bool) -> bytes {
    if isinstance(data, bytes) {
        return data;
    }
    if isinstance(data, bytearray) {
        return bytes(data);
    }
    if isinstance(data, str) and text {
        return data.replace("\n", "\r\n").encode();
    }
    raise TypeError("a bytes-like object is required");
}

impl _millis(timeout: (int | float | None)) -> int {
    if isinstance(timeout, int) {
        return max(0, timeout * 1000);
    }
    if isinstance(timeout, float) {
        return max(0, int(timeout * 1000));
    }
    return -1;
}

impl _deadline_ms(timeout: (int | float | None)) -> int {
    if timeout is None {
        return -1;
    }
    return wp_now_ms() + _millis(timeout);
}

impl _raise_winerror(code: int, operation: str) {
    message = "[WinError " + str(code) + "] " + operation;
    if code == 2 or code == 3 {
        raise FileNotFoundError(message);
    }
    if code == 5 {
        raise PermissionError(message);
    }
    raise OSError(message);
}

impl _list2cmdline(seq: list[str]) -> str {
    result = "";
    first = True;
    for arg in seq {
        if not first {
            result += " ";
        }
        first = False;
        needquote = " " in arg or "\t" in arg or arg == "";
        if needquote {
            result += "\"";
        }
        slashes = 0;
        for c in arg {
            if c == "\\" {
                slashes += 1;
            } elif c == "\"" {
                result += "\\" * (slashes * 2) + "\\\"";
                slashes = 0;
            } else {
                result += "\\" * slashes + c;
                slashes = 0;
            }
        }
        result += "\\" * slashes;
        if needquote {
            result += "\\" * slashes + "\"";
        }
    }
    return result;
}

impl _env_block(env: dict[str, str]) -> bytes {
    keys: list[str] = [];
    for k in env {
        if "=" in k[1:] {
            raise ValueError("illegal environment variable name");
        }
        i = len(keys);
        while i > 0 and keys[i - 1].upper() > k.upper() {
            i -= 1;
        }
        keys.insert(i, k);
    }
    block = bytearray();
    for k in keys {
        block.extend((k + "=" + env[k]).encode());
        block.extend(b"\x00");
    }
    block.extend(b"\x00");
    return bytes(block);
}

impl _set_slot(si: int, slot: int, spec: (int | None), pipe_end: int) -> int {
    if pipe_end >= 0 {
        return wp_si_set(si, slot, pipe_end);
    }
    if spec is None {
        return wp_si_set(si, slot, wp_std(slot));
    }
    if spec == DEVNULL {
        nul = wp_devnull();
        rc = wp_si_set(si, slot, nul);
        if nul != -1 {
            wp_close(nul);
        }
        return rc;
    }
    if spec < 0 {
        return _ERROR_INVALID_HANDLE;
    }
    return wp_si_set(si, slot, wp_osfhandle(spec));
}

impl _wait_pid(pid: int, milliseconds: int) -> int {
    if pid not in _processes {
        return -2;
    }
    handle = _processes[pid];
    code = wp_wait(handle, milliseconds);
    if code >= 0 {
        wp_close(handle);
        _processes.pop(pid);
    }
    return code;
}

impl Popen.postinit {
    command = "";
    if isinstance(self.args, str) {
        command = self.args;
    } else {
        command = _list2cmdline(self.args);
    }
    application = "";
    if self.shell {
        comspec = os.getenv("ComSpec") or "";
        if comspec == "" {
            comspec = (os.getenv("SystemRoot") or "") + "\\System32\\cmd.exe";
            if not os.path.isabs(comspec) {
                raise FileNotFoundError(
                    "shell not found: neither %ComSpec% nor %SystemRoot% is set"
                );
            }
        }
        if os.path.isabs(comspec) {
            application = comspec;
        }
        command = comspec + " /c \"" + command + "\"";
    }
    r_in: list[int] = [0, -1, -1];
    r_out: list[int] = [0, -1, -1];
    r_err: list[int] = [0, -1, -1];
    if self.stdin == PIPE {
        r_in = wp_pipe();
    }
    if self.stdout == PIPE {
        r_out = wp_pipe();
    }
    if self.stderr == PIPE {
        r_err = wp_pipe();
    }
    in_pipe = [r_in[1], r_in[2]];
    out_pipe = [r_out[1], r_out[2]];
    err_pipe = [r_err[1], r_err[2]];
    r = [r_in[0] or r_out[0] or r_err[0], -1, 0];
    if r[0] == 0 {
        si = wp_si_new();
        r[0] = self._fa_stdio(si, in_pipe, out_pipe, err_pipe);
        if self.shell {
            wp_si_hide(si);
        }
        if r[0] == 0 {
            e = self.env;
            block = b"" if e is None else _env_block(e);
            r = wp_spawn(
                application, command, block, e is not None, self.cwd or "", si
            );
        }
        wp_si_free(si);
    }
    if r[0] != 0 {
        for pair in [in_pipe, out_pipe, err_pipe] {
            for h in pair {
                if h >= 0 {
                    wp_close(h);
                }
            }
        }
        _raise_winerror(r[0], "CreateProcess: " + command);
    }
    self.pid = r[1];
    _processes[r[1]] = r[2];
    if in_pipe[0] >= 0 {
        wp_close(in_pipe[0]);
        self._stdin_w = in_pipe[1];
    }
    if out_pipe[1] >= 0 {
        wp_close(out_pipe[1]);
        self._stdout_r = out_pipe[0];
    }
    if err_pipe[1] >= 0 {
        wp_close(err_pipe[1]);
        self._stderr_r = err_pipe[0];
    }
}

impl Popen._fa_stdio(
    fa: int, in_pipe: list[int], out_pipe: list[int], err_pipe: list[int]
) -> int {
    if self.stdin is None and self.stdout is None and self.stderr is None {
        return 0;
    }
    rc = _set_slot(fa, 0, self.stdin, in_pipe[0]);
    if rc == 0 {
        rc = _set_slot(fa, 1, self.stdout, out_pipe[1]);
    }
    if rc == 0 {
        if self.stderr == STDOUT {
            rc = _set_slot(fa, 2, self.stdout, out_pipe[1]);
        } else {
            rc = _set_slot(fa, 2, self.stderr, err_pipe[1]);
        }
    }
    return rc;
}

impl Popen._render(data: bytes) -> any {
    if self.text {
        return data.decode().replace("\r\n", "\n").replace("\r", "\n");
    }
    return data;
}

impl Popen._reap(options: int) -> int {
    return _wait_pid(self.pid, 0 if options == _WNOHANG else -1);
}

impl Popen.poll -> any {
    if self.returncode is not None {
        return self.returncode;
    }
    if self.pid < 0 {
        return None;
    }
    code = self._reap(_WNOHANG);
    if code >= 0 {
        self.returncode = code;
    } elif code == -2 {
        self.returncode = 0;
    }
    return self.returncode;
}

impl Popen.`wait(timeout: (int | float | None) = None) -> int {
    if self.returncode is not None {
        return self.returncode;
    }
    code = _wait_pid(self.pid, _millis(timeout));
    if code == -1 {
        raise TimeoutExpired(cmd=self.args, timeout=timeout);
    }
    self.returncode = code if code >= 0 else 0;
    return self.returncode;
}

impl Popen._raise_timeout(timeout: (int | float | None), out: bytes, err: bytes) {
    raise TimeoutExpired(
        cmd=self.args,
        timeout=timeout,
        output=self._render(out),
        stderr=self._render(err)
    );
}

impl Popen.communicate(
    input: any = None, timeout: (int | float | None) = None
) -> tuple[(any, any)] {
    deadline_ms = _deadline_ms(timeout);
    has_out = self._stdout_r >= 0;
    has_err = self._stderr_r >= 0;
    out_acc = bytearray();
    err_acc = bytearray();
    in_data: bytes = b"";
    if input is not None and self._stdin_w >= 0 {
        in_data = _to_bytes(input, self.text);
    }
    in_off = 0;
    if self._stdin_w >= 0 {
        if len(in_data) == 0 {
            wp_close(self._stdin_w);
            self._stdin_w = -1;
        } else {
            wp_nowait(self._stdin_w);
        }
    }
    idle = 0;
    while self._stdout_r >= 0 or self._stderr_r >= 0 or self._stdin_w >= 0 {
        busy = False;
        if self._stdin_w >= 0 {
            n = wp_write(self._stdin_w, in_data[in_off:in_off + _WRITE_CHUNK]);
            if n != 0 {
                busy = True;
            }
            if n > 0 {
                in_off += n;
            }
            if n < 0 or in_off >= len(in_data) {
                wp_close(self._stdin_w);
                self._stdin_w = -1;
            }
        }
        if self._stdout_r >= 0 {
            ready = wp_avail(self._stdout_r);
            if ready < 0 {
                wp_close(self._stdout_r);
                self._stdout_r = -1;
                busy = True;
            } elif ready > 0 {
                out_acc.extend(wp_read(self._stdout_r, min(ready, _READ_CHUNK)));
                busy = True;
            }
        }
        if self._stderr_r >= 0 {
            ready = wp_avail(self._stderr_r);
            if ready < 0 {
                wp_close(self._stderr_r);
                self._stderr_r = -1;
                busy = True;
            } elif ready > 0 {
                err_acc.extend(wp_read(self._stderr_r, min(ready, _READ_CHUNK)));
                busy = True;
            }
        }
        if deadline_ms >= 0 and wp_now_ms() >= deadline_ms {
            self._raise_timeout(timeout, bytes(out_acc), bytes(err_acc));
        }
        if busy {
            idle = 0;
        } else {
            idle += 1;
            wp_sleep(0 if idle < _IDLE_SPINS else 1);
        }
    }
    out_v: any = None;
    err_v: any = None;
    if has_out {
        out_v = self._render(bytes(out_acc));
    }
    if has_err {
        err_v = self._render(bytes(err_acc));
    }
    if deadline_ms >= 0 {
        rem = deadline_ms - wp_now_ms();
        if rem <= 0 {
            self._raise_timeout(timeout, bytes(out_acc), bytes(err_acc));
        }
        try {
            self.`wait(rem / 1000.0);
        } except TimeoutExpired {
            self._raise_timeout(timeout, bytes(out_acc), bytes(err_acc));
        }
    } else {
        self.`wait();
    }
    return (out_v, err_v);
}

impl Popen.kill {
    self.terminate();
}

impl Popen.terminate {
    if self.returncode is not None or self.pid not in _processes {
        return;
    }
    handle = _processes[self.pid];
    err = wp_terminate(handle);
    if err != 0 {
        code = wp_exit_code(handle);
        if code == _STILL_ACTIVE {
            _raise_winerror(err, "TerminateProcess");
        }
        self.returncode = code;
    }
}

impl run(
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
) -> CompletedProcess {
    if stdin is not None and input is not None {
        raise ValueError("stdin and input arguments may not both be used.");
    }
    if capture_output and (stdout is not None or stderr is not None) {
        raise ValueError(
            "stdout and stderr arguments may not be used with capture_output."
        );
    }
    if input is not None and stdin is None {
        stdin = PIPE;
    }
    if capture_output {
        if stdout is None {
            stdout = PIPE;
        }
        if stderr is None {
            stderr = PIPE;
        }
    }
    p = Popen(
        args=args,
        stdin=stdin,
        stdout=stdout,
        stderr=stderr,
        text=text,
        cwd=cwd,
        env=env,
        shell=shell
    );
    o: any = None;
    e: any = None;
    try {
        (o, e) = p.communicate(input, timeout);
    } except TimeoutExpired as te {
        p.kill();
        p.`wait();
        raise te;
    }
    prc = p.returncode;
    if not isinstance(prc, int) {
        prc = -1;
    }
    cp = CompletedProcess(args=args, returncode=prc, stdout=o, stderr=e);
    if check {
        cp.check_returncode();
    }
    return cp;
}

impl call(
    args: (str | list[str]),
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> int {
    cp = run(args, timeout=timeout, cwd=cwd, env=env, shell=shell);
    return cp.returncode;
}

impl check_call(
    args: (str | list[str]),
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> int {
    cp = run(args, timeout=timeout, cwd=cwd, env=env, shell=shell, check=True);
    return cp.returncode;
}

impl check_output(
    args: (str | list[str]),
    text: bool = False,
    timeout: (int | float | None) = None,
    cwd: (str | None) = None,
    env: (dict[str, str] | None) = None,
    shell: bool = False
) -> any {
    cp = run(
        args,
        capture_output=True,
        text=text,
        check=True,
        timeout=timeout,
        cwd=cwd,
        env=env,
        shell=shell
    );
    return cp.stdout;
}
