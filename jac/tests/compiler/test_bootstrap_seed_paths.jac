"""A seed module stays in the jac0 tier however the sys.path root spells its
separators; zig build hands Windows a root like D:\\a/b/jac."""

import os;
import from pathlib { Path }
import jaclang.meta_importer as meta_importer;

def _slashed(path: str) -> str {
    # On POSIX this is the same string; on Windows it mixes / into the path.
    pkg = meta_importer.JacMetaImporter._jaclang_dir;
    return pkg + path[len(pkg):].replace(os.sep, "/");
}

test "a seed file spelled with forward slashes is still bootstrap" {
    importer = meta_importer.JacMetaImporter();
    runtime = str(Path(importer._jaclang_dir) / "runtime" / "runtime.jac");
    assert importer._is_bootstrap_jac(runtime) , runtime;
    assert importer._is_bootstrap_jac(_slashed(runtime)) , _slashed(runtime);
}

test "a file under a seed directory spelled with forward slashes is bootstrap" {
    importer = meta_importer.JacMetaImporter();
    seed_dir = importer._seed_dirs[0];
    probe = os.path.join(seed_dir, "probe.jac");
    assert importer._is_bootstrap_jac(probe) , probe;
    assert importer._is_bootstrap_jac(_slashed(probe)) , _slashed(probe);
}

test "a non-seed file spelled with forward slashes is not bootstrap" {
    importer = meta_importer.JacMetaImporter();
    other = str(Path(importer._jaclang_dir) / "cli" / "commands" / "x.jac");
    assert not importer._is_bootstrap_jac(_slashed(other)) , other;
}
