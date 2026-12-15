"""`jac test --collect_only` lists a file the cwd has no relative path to.
On Windows os.path.relpath raises ValueError when the two are on different drives."""
import io;
import os;
import shutil;
import tempfile;
import from contextlib { redirect_stdout }
import from pathlib { Path }
import from unittest.mock { patch }
import from jaclang.testing.test_runner { EXIT_OK, run_tests }

test "collect-only prints the full path of a file on another drive" {
    base = Path(tempfile.mkdtemp(prefix="jac-collect-"));
    (base / "test_probe.jac").write_text('test "ok" {\n    assert True;\n}\n');
    other_drive = ValueError("path is on mount 'D:', start on mount 'C:'");
    out = io.StringIO();
    try {
        with patch.object(os.path, "relpath", side_effect=other_drive) {
            with redirect_stdout(out) {
                rc = run_tests(paths=[str(base)], collect_only=True);
            }
        }
    } finally {
        shutil.rmtree(base, ignore_errors=True);
    }
    listed = out.getvalue().splitlines();
    assert rc == EXIT_OK , out.getvalue();
    assert os.path.isabs(listed[0]) , out.getvalue();
    assert listed[0].endswith("test_probe.jac") , out.getvalue();
    assert listed[-1] == "1 test file collected" , out.getvalue();
}
