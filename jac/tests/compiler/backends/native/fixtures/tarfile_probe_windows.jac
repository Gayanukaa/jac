"""Windows congruence probe: tarfile extraction leaves no file open and keeps modes.
Extracts JAC_TAR_PROBE, renames and lists it, then JAC_TAR_PROBE_MODES (tar filter)."""

import os;
import tarfile;


def _env(name: str) -> str {
    v = os.getenv(name);
    if v is None {
        return "";
    }
    return v;
}


def _list(base: str, rel: str) {
    here = base;
    if rel != "" {
        here = os.path.join(base, rel);
    }
    for name in sorted(os.listdir(here)) {
        sub = name;
        if rel != "" {
            sub = rel + "/" + name;
        }
        full = os.path.join(base, sub);
        stamp = str(int(os.path.getmtime(full)));
        if os.path.isdir(full) {
            print("d " + sub + " " + stamp);
            _list(base, sub);
        } else {
            f = open(full, "rb");
            data = f.read();
            f.close();
            text = data.decode().replace("\n", "|");
            print("f " + sub + " " + str(len(data)) + " " + stamp + " " + text);
        }
    }
}


with entry {
    work = _env("JAC_TAR_PROBE_DIR");
    dest = os.path.join(work, "out");
    moved = os.path.join(work, "moved");
    tf = tarfile.open(name=_env("JAC_TAR_PROBE"));
    tf.extractall(dest);
    tf.close();
    os.rename(dest, moved);
    print("renamed " + str(os.path.isdir(moved)));
    _list(moved, "");
    modes = os.path.join(work, "modes");
    tm = tarfile.open(name=_env("JAC_TAR_PROBE_MODES"));
    tm.extractall(modes, filter="tar");
    tm.close();
    for name in sorted(os.listdir(modes)) {
        writable = True;
        try {
            g = open(os.path.join(modes, name), "ab");
            g.close();
        } except Exception {
            writable = False;
        }
        print("m " + name + " " + str(writable));
    }
}
