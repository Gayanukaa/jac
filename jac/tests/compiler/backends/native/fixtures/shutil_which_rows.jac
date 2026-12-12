import shutil;

with entry {
    for name in [
        "sh",
        "cmd",
        "cmd.exe",
        "C:\\Windows\\System32\\cmd",
        "/bin/sh",
        "definitely_not_a_command_xyz_123"
    ] {
        found = shutil.which(name);
        if found is None {
            print(name + "|");
        } else {
            print(name + "|" + found);
        }
    }
}
