"""A Windows executable reads its environment as UTF-8, like its paths.
Without activeCodePage in its manifest the C runtime hands it ANSI code page bytes."""
import os;
import sys;
import from pathlib { Path }
import from tests.support { na_run, same_lines, sv_run }

glob FIXTURE = str(
         Path(__file__).resolve().parent / "fixtures" / "environ_probe.jac"
     ),
     TEXT: str = "Müller Žofia 日本";

test "a windows executable reads a non-ASCII environment value as CPython does" {
    if sys.platform != "win32" {
        testskip("only Windows hands a program its environment in a code page");
    } else {
        os.environ["JAC_ENVIRON_PROBE"] = TEXT;
        try {
            (sv_out, _sv_err) = sv_run(FIXTURE);
            (na_out, _na_err) = na_run(FIXTURE);
        } finally {
            os.environ.pop("JAC_ENVIRON_PROBE", None);
        }
        same_lines(sv_out, na_out, "environ");
        assert na_out.splitlines() == [TEXT] , na_out;
    }
}
