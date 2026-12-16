import os;

with entry {
    for path in [
        "C:\\Windows\\System32\\cmd.exe",
        "C:\\",
        "C:foo",
        "\\\\server\\share\\x",
        "\\\\server\\share",
        "\\\\?\\UNC\\server\\share\\x",
        "\\foo",
        "foo\\",
        "a/b\\c",
        "C:\\dir.x\\file",
        "a.b\\c",
        "C:\\a\\.hidden",
        "a/b.c\\d.tar.gz"
    ] {
        (stem, ext) = os.path.splitext(path);
        print(
            "|".join([path, os.path.dirname(path), os.path.basename(path), stem, ext])
        );
    }
}
