"""A child tied by tie_to_this_process ends when this process's job handle closes.
That handle closes when this process exits, however it is ended."""

import subprocess;
import sys;
import from jaclang.cli.workpool { _CHILD_JOB, tie_to_this_process }

test "a tied child ends when the job handle closes on windows" {
    if sys.platform != "win32" {
        testskip("kill-on-close job objects are a Windows mechanism");
    }
    child = subprocess.Popen(
        ["ping", "-n", "60", "127.0.0.1"], stdout=subprocess.DEVNULL
    );
    try {
        tie_to_this_process(child);
        job = _CHILD_JOB.pop("job", 0);
        assert job , "no kill-on-close job was created";
        import ctypes;
        getattr(ctypes.windll.kernel32, "CloseHandle")(ctypes.c_void_p(job));
        assert child.`wait(timeout=10) is not None;
    } finally {
        if child.poll() is None {
            child.kill();
        }
        child.`wait();
    }
}
