"""Windows tar extraction closes files on floor threads and skips no-op chmods.
Pinned to CPython; renaming the tree at once fails while a file is still open."""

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


"""A read-only and a writable file; the tar filter keeps their modes."""
def _modes_archive(path: str) {
    with tarfile.open(path, "w", format=tarfile.USTAR_FORMAT) as tf {
        for (name, mode) in [("locked", 0o444), ("open", 0o644)] {
            ti = tarfile.TarInfo(name);
            ti.mtime = STAMP;
            ti.mode = mode;
            ti.size = 3;
            tf.addfile(ti, io.BytesIO(b"ab\n"));
        }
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
            modes = os.path.join(work, "modes.tar");
            _modes_archive(modes);
            os.environ["JAC_TAR_PROBE"] = archive;
            os.environ["JAC_TAR_PROBE_MODES"] = modes;
            os.environ["JAC_TAR_PROBE_DIR"] = os.path.join(work, "sv");
            os.makedirs(os.environ["JAC_TAR_PROBE_DIR"]);
            (sv_out, _sv_err) = sv_run(src);
            os.environ["JAC_TAR_PROBE_DIR"] = os.path.join(work, "na");
            os.makedirs(os.environ["JAC_TAR_PROBE_DIR"]);
            (na_out, _na_err) = na_run(src);
            same_lines(sv_out, na_out, "tarfile");
            assert "renamed True" in na_out;
            assert len(na_out.splitlines()) == 414;
            assert "m locked False" in na_out and "m open True" in na_out;
        } finally {
            os.environ.pop("JAC_TAR_PROBE", None);
            os.environ.pop("JAC_TAR_PROBE_DIR", None);
            os.environ.pop("JAC_TAR_PROBE_MODES", None);
            for (folder, _, names) in os.walk(work) {
                for name in names {
                    os.chmod(os.path.join(folder, name), 0o644);
                }
            }
            shutil.rmtree(work, ignore_errors=True);
        }
    }
}
