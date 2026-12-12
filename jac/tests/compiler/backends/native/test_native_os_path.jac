"""Native os.path members must report real file-system state on the host."""

import from tests.support { jac_command, native_build_fails, program_ir }

import os;
import re;
import subprocess;
import tempfile;
import from pathlib { Path }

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

test "os path dirname and basename split backslash, drive and unc paths like the host os.path" {
    rows = [
        line.split("|")
        for line in _nacompile_run("os_path_nt_split.jac").rstrip("\n").split("\n")
    ];
    wrong = [
        f"{path!r}: native {(head, tail)!r}, host {os.path.split(path)!r}"
        for (path, head, tail) in rows
        if (head, tail) != os.path.split(path)
    ];
    assert len(rows) == 9 and not wrong , "\n".join(wrong) or str(rows);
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
