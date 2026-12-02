"""PE fixture: zstd decompression, which a Windows link must take from
win_zstd.ll rather than import from a zstd.dll Windows does not ship."""

import from compression.zstd { decompress }

glob frame = b"(\xb5/\xfd \x1b\xd9\x00\x00hello from zstd on windows\n";

with entry {
    print(decompress(frame).decode().strip());
}
