import os;

with entry {
    for path in [
        "",
        "a~b",
        "~",
        "~/",
        "~\\",
        "~/x",
        "~\\x",
        "~\\Documents\\f.txt",
        "~jacprobe",
        "~jacprobe\\a",
        "~other",
        "~other/x",
        "~other\\x"
    ] {
        print(path + "|" + os.path.expanduser(path));
    }
}
