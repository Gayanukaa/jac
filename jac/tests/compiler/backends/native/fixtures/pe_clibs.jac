"""PE fixture: zlib, gzip, bz2, zstd and secrets in one program; a Windows link
takes them from the IR floors and rand_s, so it imports only system DLLs."""

import bz2;
import gzip;
import zlib;
import from compression.zstd { compress, decompress }
import from secrets { token_hex }

glob frame = b"(\xb5/\xfd \x1b\xd9\x00\x00hello from zstd on windows\n",
     data = b"hello world " * 100;

with entry {
    print(zlib.adler32(b"hello"), zlib.crc32(b"hello"));
    print(
        len(gzip.decompress(gzip.compress(data))),
        zlib.decompress(zlib.compress(data)) == data
    );
    print(bz2.decompress(bz2.compress(data)) == data);
    print(decompress(frame).decode().strip());
    print("zstd", len(compress(data)) < len(data), decompress(compress(data)) == data);
    print(len(token_hex(8)), len(token_hex(3)));
}
