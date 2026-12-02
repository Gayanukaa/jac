def fail(n: int) -> int {
    if n > 0 {
        raise RuntimeError(f"bad {n}");
    }
    return n;
}

with entry {
    print("args", 1, 2.5, True, None, [1, 2], "x");
    try {
        raise ValueError("boom");
    } except ValueError as e {
        print("caught", e);
    }
    try {
        fail(3);
    } except RuntimeError as e {
        print("caught", e);
    } finally {
        print("finally");
    }
}
