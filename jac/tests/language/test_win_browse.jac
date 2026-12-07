"""`jac browse` on Windows: finding Chrome, and liveness, where os.kill(pid, 0) sends
CTRL_C_EVENT, which only reaches processes on the caller's console."""
import os;
import subprocess;
import sys;
import tempfile;
import from pathlib { Path }
import from unittest.mock { patch }
import from jaclang.cli.browser_engine { _find_chrome_windows, _pid_alive }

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

test "windows takes an installed chrome, else the newest playwright chromium, else none" {
    base = Path(tempfile.mkdtemp(prefix="jac-winchrome-"));
    pw = base / "ms-playwright";
    env = {
        "PATH": str(base),
        "PROGRAMFILES": str(base / "pf"),
        "PROGRAMFILES(X86)": str(base / "pf86"),
        "LOCALAPPDATA": str(base)
    };
    with patch.dict(os.environ, env) {
        os.environ.pop("PLAYWRIGHT_BROWSERS_PATH", None);
        assert _find_chrome_windows() is None;
        for rel in [
            "chromium-1169/chrome-win/chrome.exe",
            "chromium-1255/chrome-win64/chrome.exe",
            "chromium_headless_shell-1255/chrome-headless-shell-win64/chrome-headless-shell.exe"
        ] {
            (pw / rel).parent.mkdir(parents=True);
            (pw / rel).touch();
        }
        newest = pw / "chromium-1255/chrome-win64/chrome.exe";
        assert _find_chrome_windows() == str(newest);
        chrome = base / "pf/Google/Chrome/Application/chrome.exe";
        chrome.parent.mkdir(parents=True);
        chrome.touch();
        assert _find_chrome_windows() == str(chrome);
    }
}
