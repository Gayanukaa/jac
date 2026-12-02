import from c { def rand_s(out: int) -> i32;  }
import from c { def malloc(size: int) -> int;  }
import from c { def free(p: int);  }
import from c { def memcpy(dst: bytes, src: int, n: u64) -> int;  }


def:pub csprng_bytes(n: int) -> bytes;
