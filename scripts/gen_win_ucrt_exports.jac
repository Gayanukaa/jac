"""Regenerate win_ucrt_exports.txt, the names a Windows link may import from ucrtbase.dll.
Usage: jac run scripts/gen_win_ucrt_exports.jac <x64 ucrtbase.dll> (oldest supported)."""

import struct;
import sys;
import from pathlib { Path }

glob OUTPUT: Path = (
         Path(__file__).resolve().parent.parent
         / "jac"
         / "jaclang"
         / "compiler"
         / "backends"
         / "native"
         / "win_ucrt_exports.txt"
     );

"""The names in a PE image's export directory."""
def export_names(raw: bytes) -> list[str] {
    pe = struct.unpack_from("<I", raw, 0x3C)[0];
    opt = pe + 24;
    table = opt + struct.unpack_from("<H", raw, pe + 20)[0];
    sections = [
        struct.unpack_from("<IIII", raw, table + i * 40 + 8)
        for i in range(struct.unpack_from("<H", raw, pe + 6)[0])
    ];
    def at(rva: int) -> int {
        for (vsize, vaddr, rawsize, rawptr) in sections {
            if vaddr <= rva < vaddr + max(vsize, rawsize) {
                return rawptr + rva - vaddr;
            }
        }
        raise ValueError(f"rva {hex(rva)} lies in no section");
    }
    # Data directory 0 of a PE32+ optional header is the export table.
    directory = at(struct.unpack_from("<I", raw, opt + 112)[0]);
    count = struct.unpack_from("<I", raw, directory + 24)[0];
    pointers = at(struct.unpack_from("<I", raw, directory + 32)[0]);
    names: list[str] = [];
    for i in range(count) {
        start = at(struct.unpack_from("<I", raw, pointers + 4 * i)[0]);
        names.append(raw[start:raw.index(b"\x00", start)].decode("ascii"));
    }
    return names;
}

with entry {
    if len(sys.argv) != 2 {
        print("usage: jac run scripts/gen_win_ucrt_exports.jac <ucrtbase.dll>");
        sys.exit(2);
    }
    names = sorted(export_names(Path(sys.argv[1]).read_bytes()));
    OUTPUT.write_bytes(("\n".join(names) + "\n").encode("ascii"));
    print(f"{len(names)} names written to {OUTPUT}");
}
