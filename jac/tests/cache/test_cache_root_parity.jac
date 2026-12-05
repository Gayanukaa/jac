"""The launcher's Windows cache-root rule agrees with cache_paths.get_cache_home.
Each row runs both rules under one environment with sys.platform faked to win32."""

import ntpath;
import os;
import types;
import from pathlib { PureWindowsPath }
import from unittest.mock { patch }
import jaclang.jac0core.cache_paths as cache_paths;
import from jaclang.runtime.na_stdlib._cache_platform { windows_cache_home }

glob WIN_USER: str = "C:\\Users\\u",
     WIN_LOCAL: str = "C:\\Users\\u\\AppData\\Local",
     ROWS: list[dict[str, str]] = [
         {"HOME": "/ignored", "LOCALAPPDATA": WIN_LOCAL, "USERPROFILE": WIN_USER},
         {"HOME": "/ignored", "USERPROFILE": WIN_USER},
         {"LOCALAPPDATA": WIN_LOCAL, "XDG_CACHE_HOME": "D:\\x"},
         {"LOCALAPPDATA": WIN_LOCAL, "XDG_CACHE_HOME": " D:\\x "},
         {"JAC_CACHE_HOME": "D:\\j", "LOCALAPPDATA": WIN_LOCAL},
         {"JAC_CACHE_HOME": "~/j", "USERPROFILE": WIN_USER, "HOME": "/no"},
         {"JAC_CACHE_HOME": "~\\j", "USERPROFILE": WIN_USER},
         {"JAC_CACHE_HOME": "~", "USERPROFILE": WIN_USER},
         {"JAC_CACHE_HOME": "  ", "LOCALAPPDATA": WIN_LOCAL},

     ];

"""PureWindowsPath plus the home() lookup WindowsPath makes through ntpath."""
class WinPath(PureWindowsPath) {
    @classmethod
    def home(cls: type) -> PureWindowsPath {
        return cls(ntpath.expanduser("~"));
    }
}

"""Python-side rule: get_cache_home with sys.platform and the path flavor faked."""
def python_rule(env: dict[str, str]) -> str {
    fake_sys = types.SimpleNamespace(platform="win32");
    with patch.dict(os.environ, env, clear=True) {
        fake_os = types.SimpleNamespace(environ=os.environ, path=ntpath);
        with patch.multiple(cache_paths, sys=fake_sys, os=fake_os, Path=WinPath) {
            return str(cache_paths.get_cache_home());
        }
    }
}

def native_rule(env: dict[str, str]) -> str {
    return windows_cache_home(
        env.get("JAC_CACHE_HOME", ""),
        env.get("XDG_CACHE_HOME", ""),
        env.get("LOCALAPPDATA", ""),
        env.get("USERPROFILE", "")
    );
}

test "the native windows cache-root rule matches cache_paths on win32" {
    for env in ROWS {
        want = PureWindowsPath(python_rule(env));
        got = PureWindowsPath(native_rule(env));
        assert got == want , f"win32 {env}: native {got} != python {want}";
    }
}

test "the windows rule ignores HOME and needs LOCALAPPDATA or USERPROFILE" {
    got = native_rule({"HOME": "/home/u", "USERPROFILE": WIN_USER});
    assert PureWindowsPath(got)
        == PureWindowsPath(WIN_USER + "\\AppData\\Local\\jac\\cache");
    assert native_rule({"HOME": "/home/u"}) == "";
}
