"""A Windows link over an output that a running program or loaded DLL holds."""
import os;
import tempfile;
import from unittest.mock { patch }
import from jaclang.compiler.backends.native.native_link { _win_replace_output }

def _write(path: str, text: str) {
    with open(path, "w") as f {
        f.write(text);
    }
}

def _read(path: str) -> str {
    with open(path) as f {
        return f.read();
    }
}

test "an in-use output moves aside and a later link clears the leftover" {
    d = tempfile.mkdtemp(prefix="jac-winout-");
    final = os.path.join(d, "app.exe");
    staged = os.path.join(d, ".app.exe.7.lld");
    aside = os.path.join(d, ".app.exe.old.0");
    real_replace = os.replace;
    def held(src: str, dst: str) {
        if dst == final and os.path.exists(final) and not os.path.exists(aside) {
            raise PermissionError(13, "Access is denied", dst);
        }
        real_replace(src, dst);
    }
    _write(final, "v1");
    _write(staged, "v2");
    with patch("os.replace", side_effect=held) {
        _win_replace_output(staged, final);
    }
    assert _read(final) == "v2";
    assert _read(aside) == "v1";
    _write(staged, "v3");
    _win_replace_output(staged, final);
    assert _read(final) == "v3";
    assert not os.path.exists(aside);
}
