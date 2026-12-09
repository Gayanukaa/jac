"""On Windows the embedded cluster must not join the console of the jac process
that starts it, or a Ctrl+C there stops it for every other jac process."""

import os;
import shutil;
import sys;
import tempfile;
import from jaclang.data.pgembed { PgRuntime }

test "the windows cluster runs outside the console of the process that started it" {
    if sys.platform != "win32" {
        testskip("console control events are Windows-only");
    }
    import ctypes;
    pids = (ctypes.c_ulong * 1024)();
    members = getattr(ctypes.windll.kernel32, "GetConsoleProcessList");
    if not members(pids, 1024) {
        testskip("this process has no console to share");
    }
    base = tempfile.mkdtemp(prefix="jac-pgcon-");
    data_dir = os.path.join(base, "pg", "main");
    rt = PgRuntime(data_dir=data_dir, database="postgres");
    rt.ensure();
    try {
        with open(os.path.join(data_dir, "postmaster.pid")) as f {
            postmaster = int(f.readline().strip());
        }
        count = int(members(pids, 1024));
        assert postmaster not in list(pids)[:count] , (
            "the postmaster shares this process's console, so Ctrl+C here stops it"
        );
    } finally {
        rt.stop();
        shutil.rmtree(base, ignore_errors=True);
    }
}
