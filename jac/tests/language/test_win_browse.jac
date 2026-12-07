"""`jac browse` liveness. On Windows os.kill(pid, 0) sends CTRL_C_EVENT, which only
reaches processes on the caller's console, so it cannot see a windowless Chrome."""
import os;
import subprocess;
import sys;
import from jaclang.cli.browser_engine { _pid_alive }

test "a windowless child counts as alive until it exits" {
    flags = subprocess.DETACHED_PROCESS if os.name == "nt" else 0;
    child = subprocess.Popen(
        [sys.executable, "-c", "import time; time.sleep(60)"], creationflags=flags
    );
    try {
        assert _pid_alive(child.pid);
    } finally {
        child.kill();
        child.wait();
    }
    assert not _pid_alive(child.pid);
}
