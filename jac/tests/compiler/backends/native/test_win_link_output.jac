"""A Windows link over an output that a running program or loaded DLL holds."""
import os;
import sys;
import tempfile;
import types;
import from unittest.mock { patch }
import from jaclang.compiler.backends.native.native_link {
    NativeLinkJob,
    _win_replace_output,
    link_native
}

glob MOD: str = "jaclang.compiler.backends.native.native_link",
     real_replace: Callable[[str, str], None] = os.replace;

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

def _held_while_running(final: str) -> Callable[[str, str], None] {
    aside = os.path.join(os.path.dirname(final), f".{os.path.basename(final)}.old.0");
    def replace(src: str, dst: str) {
        if dst == final and os.path.isfile(final) and not os.path.exists(aside) {
            raise PermissionError(13, "Access is denied", dst);
        }
        real_replace(src, dst);
    }
    return replace;
}

test "an in-use output moves aside and a later link clears the leftover" {
    with tempfile.TemporaryDirectory() as d {
        final = os.path.join(d, "app.exe");
        staged = os.path.join(d, ".app.exe.7.lld");
        aside = os.path.join(d, ".app.exe.old.0");
        _write(final, "v1");
        _write(staged, "v2");
        with patch("os.replace", side_effect=_held_while_running(final)) {
            _win_replace_output(staged, final);
        }
        assert _read(final) == "v2";
        assert _read(aside) == "v1";
        _write(staged, "v3");
        _win_replace_output(staged, final);
        assert _read(final) == "v3";
        assert not os.path.exists(aside);
    }
}

test "a locked staged file or a directory output keeps what was there" {
    with tempfile.TemporaryDirectory() as d {
        final = os.path.join(d, "app.exe");
        staged = os.path.join(d, ".app.exe.7.lld");
        _write(final, "v1");
        _write(staged, "v2");
        def staged_locked(src: str, dst: str) {
            if src == staged {
                raise PermissionError(13, "Access is denied", src);
            }
            real_replace(src, dst);
        }
        with patch("os.replace", side_effect=staged_locked) {
            try {
                _win_replace_output(staged, final);
                assert False , "a locked staged file must fail the link";
            } except PermissionError {}
        }
        assert _read(final) == "v1";
        assert sorted(os.listdir(d)) == [".app.exe.7.lld", "app.exe"];
        folder = os.path.join(d, "dist");
        os.mkdir(folder);
        def into_folder(src: str, dst: str) {
            if dst == folder {
                raise PermissionError(13, "Access is denied", dst);
            }
            real_replace(src, dst);
        }
        with patch("os.replace", side_effect=into_folder) {
            try {
                _win_replace_output(staged, folder);
                assert False , "a directory output must fail the link";
            } except PermissionError {}
        }
        assert os.path.isdir(folder);
        assert not [
            n
            for n in os.listdir(d)
            if n.startswith(".dist.old.")
        ];
    }
}

test "link_native on a win32 host takes the aside path for an in-use output" {
    with tempfile.TemporaryDirectory() as d {
        final = os.path.join(d, "app.exe");
        _write(final, "v1");
        def fake_pe(job: NativeLinkJob, _work: str) -> list[str] {
            _write(job.output_path, "v2");
            return [];
        }
        win_sys = types.ModuleType("sys");
        win_sys.__dict__.update(sys.__dict__);
        win_sys.platform = "win32";
        with patch(f"{MOD}.sys", win_sys), patch(
            f"{MOD}._link_pe", side_effect=fake_pe
        ), patch("os.replace", side_effect=_held_while_running(final)) {
            link_native(
                NativeLinkJob(
                    platform="pe", triple="x86_64-pc-windows-msvc", output_path=final
                )
            );
        }
        assert _read(final) == "v2";
        assert _read(os.path.join(d, ".app.exe.old.0")) == "v1";
    }
}
