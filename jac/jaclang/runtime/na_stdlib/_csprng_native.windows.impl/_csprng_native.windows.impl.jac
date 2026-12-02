impl csprng_bytes(n: int) -> bytes {
    if n < 0 {
        raise ValueError("negative argument not allowed");
    }
    if n > 2147483647 {
        raise OverflowError("Python int too large to convert to C int");
    }
    if n == 0 {
        return b"";
    }
    size = (n + 3) & ~3;
    buf = malloc(size);
    if buf == 0 {
        raise MemoryError("csprng buffer allocation failed");
    }
    i = 0;
    while i < size {
        if rand_s(buf + i) != 0 {
            free(buf);
            raise ValueError("rand_s failed (CSPRNG entropy unavailable)");
        }
        i += 4;
    }
    out = b"\x00" * n;
    memcpy(out, buf, u64(n));
    free(buf);
    return out;
}
