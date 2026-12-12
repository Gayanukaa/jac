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
        "a/b\\c"
    ] {
        print(path + "|" + os.path.dirname(path) + "|" + os.path.basename(path));
    }
}
