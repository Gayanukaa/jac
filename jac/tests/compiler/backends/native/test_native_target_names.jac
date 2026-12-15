"""A Windows release name (windows-x86_64, windows-aarch64) maps to its triple.
An unknown windows-* name is refused in one line before anything compiles."""

import os;
import shutil;
import struct;
import subprocess;
import tempfile;
import from pathlib { Path }
import from tests.support { jac_command, TESTS_DIR }
import from jaclang.compiler.target_spec { target_spec, triple_osarch }

glob PE_SMOKE = os.path.join(
         TESTS_DIR, "compiler", "backends", "native", "fixtures", "pe_smoke.jac"
     );

"""Run `jac build <src> --native <extra>` with `cwd` as the working directory."""
def _build(src: str, cwd: str, extra: list[str]) -> subprocess.CompletedProcess {
    return subprocess.run(
        jac_command("build", src, "--native", *extra),
        cwd=cwd,
        capture_output=True,
        text=True,
        timeout=900
    );
}

"""True when the file at `path` starts with the MZ and PE signatures."""
def _is_pe(path: str) -> bool {
    raw = Path(path).read_bytes();
    e_lfanew = struct.unpack_from("<I", raw, 0x3C)[0];
    return raw[:2] == b"MZ" and raw[e_lfanew:e_lfanew + 4] == b"PE\x00\x00";
}

test "an osarch name on the command line builds for its release triple" {
    with tempfile.TemporaryDirectory() as work {
        out = os.path.join(work, "pe_smoke.exe");
        built = _build(
            PE_SMOKE, work, ["--target-triple", "windows-x86_64", "-o", out]
        );
        assert built.returncode == 0 , built.stdout[-800:] + built.stderr[-800:];
        assert "target=x86_64-pc-windows-msvc" in built.stdout , built.stdout[-800:];
        assert f"Run with: {out}" in built.stdout , built.stdout[-800:];
        assert _is_pe(out);
    }
}

test "windows-aarch64 is the arm64 PE target an arm64 Windows host resolves to" {
    spec = target_spec("windows-aarch64");
    assert spec.triple == "aarch64-pc-windows-msvc";
    assert (spec.object_format, spec.shared_suffix) == ("pe", ".dll");
    assert triple_osarch("win32-ARM64") == "windows-aarch64";
    assert target_spec("aarch64-pc-windows-msvc").osarch == "windows-aarch64";
}

test "an osarch name in jac.toml picks the target and the .exe name" {
    with tempfile.TemporaryDirectory() as work {
        src = os.path.join(work, "pe_smoke.jac");
        shutil.copyfile(PE_SMOKE, src);
        Path(work, "jac.toml").write_text('[native]\ntarget = "windows-x86_64"\n');
        built = _build(src, work, []);
        assert built.returncode == 0 , built.stdout[-800:] + built.stderr[-800:];
        # cmd.exe does not run ./pe_smoke.exe
        assert "Run with: .\\pe_smoke.exe" in built.stdout , built.stdout[-800:];
        assert _is_pe(os.path.join(work, "pe_smoke.exe"));
    }
}

test "an unknown windows-* target is one error naming the windows names" {
    with tempfile.TemporaryDirectory() as work {
        built = _build(
            PE_SMOKE,
            work,
            ["--target-triple", "windows-arm99", "-o", os.path.join(work, "x.exe")]
        );
        text = built.stdout + built.stderr;
        assert built.returncode == 1 , text[-800:];
        assert "Traceback" not in text , text[-800:];
        assert "Unknown native target 'windows-arm99'" in text , text[-800:];
        assert "windows-x86_64" in text , text[-800:];
        assert not os.path.exists(os.path.join(work, "x.exe"));
    }
}
