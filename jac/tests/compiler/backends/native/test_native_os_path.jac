"""Native os.path members must report real file-system state on the host."""

import from tests.support { jac_command, native_build, native_build_fails, program_ir }

import os;
import re;
import subprocess;
import sys;
import tempfile;
import from pathlib { Path }
import from unittest.mock { patch }

glob FIXTURES = str(Path(__file__).resolve().parent / "fixtures");

def _nacompile_run(fixture: str) -> str {
    src = os.path.join(FIXTURES, fixture);
    out_bin = os.path.join(tempfile.mkdtemp(), "probe.bin");
    comp = subprocess.run(
        jac_command("build", "--native", src, "-o", out_bin),
        capture_output=True,
        text=True,
        timeout=300
    );
    assert comp.returncode == 0 , f"nacompile failed: {comp.stderr[-800:]
        if comp.stderr
        else '(empty)'}";
    env = os.environ.copy();
    env["JAC_NATIVE_OS_PATH_TEST"] = "environment text";
    proc = subprocess.run(
        [out_bin], capture_output=True, text=True, timeout=60, env=env
    );
    assert proc.returncode == 0 , f"binary failed: {proc.stderr[-400:]
        if proc.stderr
        else '(empty)'}";
    return proc.stdout;
}

test "os path isfile and isdir report real file kinds natively" {
    out = _nacompile_run("os_path_probe.jac").strip().split("\n");
    assert out
        == [
            "True",
            "False",
            "True",
            "False",
            "True",
            "False",
            "5",
            "-1",
            "True",
            "jac_ospath_probe.txt",
            "environment text"
        ] , f"os.path probe mismatch: {out}";
}

test "os path dirname keeps the root and drops repeated slashes like posixpath" {
    rows = [
        line.split("|")
        for line in _nacompile_run("os_path_dirname.jac").rstrip("\n").split("\n")
    ];
    wrong = [
        f"{path!r}: native {head!r}, posixpath {os.path.dirname(path)!r}"
        for (path, head) in rows
        if head != os.path.dirname(path)
    ];
    assert len(rows) == 10 and not wrong , "\n".join(wrong) or str(rows);
}

test "os path dirname, basename and splitext split backslash, drive and unc paths like the host os.path" {
    rows = [
        line.split("|")
        for line in _nacompile_run("os_path_nt_split.jac").rstrip("\n").split("\n")
    ];
    wrong = [
        f"{path!r}: native {(head, tail, stem, ext)!r}, host {os.path.split(path)
            + os.path.splitext(path)!r}"
        for (path, head, tail, stem, ext) in rows
        if (head, tail, stem, ext) != os.path.split(path) + os.path.splitext(path)
    ];
    assert len(rows) == 13 and not wrong , "\n".join(wrong) or str(rows);
}

test "os path expanduser expands like the host os.path on windows" {
    if sys.platform != "win32" {
        testskip("ntpath's rule; test_native_expanduser has the POSIX one");
    } else {
        cases: list[dict[str, str | None]] = [
            {},
            {"HOME": "C:\\jac home"},
            {"USERPROFILE": None, "HOMEDRIVE": "C:", "HOMEPATH": "\\Users\\jac probe"},
            {"USERPROFILE": None, "HOMEDRIVE": None, "HOMEPATH": "\\Users\\jac probe"},
            {"USERPROFILE": None, "HOMEPATH": None},
            {"USERPROFILE": "C:\\Users\\jacprobe", "USERNAME": "jacprobe"},
            {"USERPROFILE": "D:\\profiles\\p1", "USERNAME": "jacprobe"},
            {"USERPROFILE": "C:\\Users\\jacprobe", "USERNAME": None},
            {"USERPROFILE": "C:\\Users\\Müller"}
        ];
        with tempfile.TemporaryDirectory() as directory {
            binary = os.path.join(directory, "probe.bin");
            native_build(os.path.join(FIXTURES, "os_path_nt_expanduser.jac"), binary);
            for changes in cases {
                env = dict(os.environ);
                for (name, value) in changes.items() {
                    if value is None {
                        env.pop(name, None);
                    } else {
                        env[name] = value;
                    }
                }
                ran = subprocess.run(
                    [binary], env=env, capture_output=True, text=True, timeout=60
                );
                assert ran.returncode == 0 , ran.stdout + ran.stderr;
                rows = [
                    line.split("|") for line in ran.stdout.rstrip("\n").split("\n")
                ];
                with patch.dict(os.environ, env, clear=True) {
                    wrong = [
                        f"{path!r}: native {got!r}, host {os.path.expanduser(path)!r}"
                        for (path, got) in rows
                        if got != os.path.expanduser(path)
                    ];
                }
                assert len(rows) == 13 and not wrong , f"{changes}: "
                    + ("\n".join(wrong) or str(rows));
            }
        }
    }
}

test "basename and dirname take the / intrinsics on every target but windows" {
    inline: dict[str, list[str]] = {
        "x86_64-unknown-linux-gnu": ["bn", "dn"],
        "aarch64-apple-darwin": ["bn", "dn"],
        "x86_64-pc-windows-msvc": []
    };
    for (triple, want) in inline.items() {
        ir_text = program_ir("os_path_nt_split.jac", triple);
        hits = sorted(set(re.findall(r"%\"?(bn|dn)\.hit", ir_text)));
        assert hits == want , f"{triple}: {hits}";
    }
}

test "unsupported os path members fail the native compile loudly" {
    combined = native_build_fails(os.path.join(FIXTURES, "os_path_unsupported.jac"));
    assert "islink" in combined , f"diagnostic does not name the member: {combined[-400:]}";
}
