"""Windows tar extraction closes files on floor threads; this pins it to CPython.
The fixture renames the extracted tree at once, which fails while a file is open."""

import io;
import os;
import shutil;
import sys;
import tarfile;
import tempfile;
import from pathlib { Path }
import from tests.support { na_run, same_lines, sv_run }

glob FIXTURES = str(Path(__file__).resolve().parent / "fixtures"),
     STAMP: int = 1700000000;


def _entry(tf: tarfile.TarFile, name: str, kind: bytes, data: bytes, link: str) {
    ti = tarfile.TarInfo(name);
    ti.type = kind;
    ti.mtime = STAMP;
    ti.mode = 0o755 if kind == tarfile.DIRTYPE else 0o644;
    ti.linkname = link;
    ti.size = len(data);
    tf.addfile(ti, io.BytesIO(data) if data else None);
}


"""400 files in 10 folders, then an overwrite and two hard links, one of them
replacing a file whose close may still be queued."""
def _archive(path: str) {
    with tarfile.open(path, "w", format=tarfile.USTAR_FORMAT) as tf {
        for d in range(10) {
            _entry(tf, f"d{d}", tarfile.DIRTYPE, b"", "");
            for i in range(40) {
                line = f"d{d}/f{i:03}\n";
                _entry(
                    tf, f"d{d}/f{i:03}", tarfile.REGTYPE, (line * (i + 1)).encode(), ""
                );
            }
        }
        _entry(tf, "d1/f000", tarfile.REGTYPE, b"replaced\n", "");
        _entry(tf, "d0/link", tarfile.LNKTYPE, b"", "d0/f001");
        _entry(tf, "d2/f000", tarfile.LNKTYPE, b"", "d0/f002");
    }
}


test "windows tarfile extraction leaves no file open and answers what CPython answers" {
    if sys.platform != "win32" {
        testskip("only the Windows floor closes extracted files on threads");
    } else {
        work = tempfile.mkdtemp(prefix="jac_tar_win_");
        src = os.path.join(FIXTURES, "tarfile_probe_windows.jac");
        try {
            archive = os.path.join(work, "probe.tar");
            _archive(archive);
            os.environ["JAC_TAR_PROBE"] = archive;
            os.environ["JAC_TAR_PROBE_DIR"] = os.path.join(work, "sv");
            os.makedirs(os.environ["JAC_TAR_PROBE_DIR"]);
            (sv_out, _sv_err) = sv_run(src);
            os.environ["JAC_TAR_PROBE_DIR"] = os.path.join(work, "na");
            os.makedirs(os.environ["JAC_TAR_PROBE_DIR"]);
            (na_out, _na_err) = na_run(src);
            same_lines(sv_out, na_out, "tarfile");
            assert "renamed True" in na_out;
            assert len(na_out.splitlines()) == 412;
        } finally {
            os.environ.pop("JAC_TAR_PROBE", None);
            os.environ.pop("JAC_TAR_PROBE_DIR", None);
            shutil.rmtree(work, ignore_errors=True);
        }
    }
}
