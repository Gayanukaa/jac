"""The fused launcher's cache-root rule agrees with cache_paths.get_cache_home.
Each row runs both rules under one environment and platform id."""

import ntpath;
import os;
import types;
import from pathlib { PurePosixPath, PureWindowsPath }
import from unittest.mock { patch }
import jaclang.jac0core.cache_paths as cache_paths;
import from jaclang.runtime.na_stdlib._cache_platform { cache_home_rule }

glob PLATFORMS: dict[str, int] = {"linux": 0, "darwin": 1, "win32": 2},
     WIN_USER: str = "C:\\Users\\u",
     WIN_LOCAL: str = "C:\\Users\\u\\AppData\\Local",
     ROWS: list[tuple[str, dict[str, str]]] = [
         ("linux", {"HOME": "/home/u"}),
         ("linux", {"HOME": "/home/u", "XDG_CACHE_HOME": "/x"}),
         ("linux", {"HOME": "/home/u", "XDG_CACHE_HOME": " /x "}),
         ("linux", {"HOME": "/home/u", "JAC_CACHE_HOME": "/j", "XDG_CACHE_HOME": "/x"}),
         ("linux", {"HOME": "/home/u", "JAC_CACHE_HOME": "~/j"}),
         ("linux", {"HOME": "/home/u", "JAC_CACHE_HOME": "~"}),
         ("linux", {"HOME": "/home/u", "JAC_CACHE_HOME": "  "}),
         ("darwin", {"HOME": "/Users/u"}),
         ("darwin", {"HOME": "/Users/u", "XDG_CACHE_HOME": "/x"}),
         ("darwin", {"HOME": "/Users/u", "JAC_CACHE_HOME": "~/j"}),
         (
             "win32",
             {"HOME": "/ignored", "LOCALAPPDATA": WIN_LOCAL, "USERPROFILE": WIN_USER}
         ),
         ("win32", {"HOME": "/ignored", "USERPROFILE": WIN_USER}),
         ("win32", {"LOCALAPPDATA": WIN_LOCAL, "XDG_CACHE_HOME": "D:\\x"}),
         ("win32", {"JAC_CACHE_HOME": "D:\\j", "LOCALAPPDATA": WIN_LOCAL}),
         ("win32", {"JAC_CACHE_HOME": "~/j", "USERPROFILE": WIN_USER, "HOME": "/no"}),
         ("win32", {"JAC_CACHE_HOME": "~\\j", "USERPROFILE": WIN_USER}),

     ];

"""PureWindowsPath plus the home() lookup WindowsPath makes through ntpath."""
class WinPath(PureWindowsPath) {
    @classmethod
    def home(cls: type) -> PureWindowsPath {
        return cls(ntpath.expanduser("~"));
    }
}

"""Python-side rule: get_cache_home with sys.platform and the path flavor faked."""
def python_rule(plat: str, env: dict[str, str]) -> str {
    fake_sys = types.SimpleNamespace(platform=plat);
    with patch.dict(os.environ, env, clear=True) {
        with patch.object(cache_paths, "sys", fake_sys) {
            if plat != "win32" {
                return str(cache_paths.get_cache_home());
            }
            fake_os = types.SimpleNamespace(environ=os.environ, path=ntpath);
            with patch.multiple(cache_paths, os=fake_os, Path=WinPath) {
                return str(cache_paths.get_cache_home());
            }
        }
    }
}

def native_rule(plat: str, env: dict[str, str]) -> str {
    return cache_home_rule(
        PLATFORMS[plat],
        env.get("JAC_CACHE_HOME", ""),
        env.get("XDG_CACHE_HOME", ""),
        env.get("HOME", ""),
        env.get("LOCALAPPDATA", ""),
        env.get("USERPROFILE", "")
    );
}

test "the native cache-root rule matches cache_paths on every platform" {
    for (plat, env) in ROWS {
        flavor = PureWindowsPath if plat == "win32" else PurePosixPath;
        want = flavor(python_rule(plat, env));
        got = flavor(native_rule(plat, env));
        assert got == want , f"{plat} {env}: native {got} != python {want}";
    }
}

test "windows never reads HOME and has no uid segment" {
    got = native_rule("win32", {"HOME": "/home/u", "USERPROFILE": WIN_USER});
    assert PureWindowsPath(got)
        == PureWindowsPath(WIN_USER + "\\AppData\\Local\\jac\\cache");
    assert native_rule("win32", {"HOME": "/home/u"}) == "";
}
