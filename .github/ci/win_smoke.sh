#!/usr/bin/env bash
# Usage: win_smoke.sh <jac.exe>; smoke-tests a Windows jac from Git Bash.
set -euo pipefail
[ "$#" -eq 1 ] || { echo "usage: win_smoke.sh <jac.exe>" >&2; exit 2; }
BIN="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
[ -f "$BIN" ] || { echo "no binary at $BIN" >&2; exit 2; }
WORK="$(mktemp -d)"
# Outside the checkout, so a jac.toml cannot put the binary in dev mode.
cd "$WORK"

expect() {
  local want="$1" got="$2"
  if grep -qxF -- "$want" <<<"$got"; then echo "ok: $want"; return 0; fi
  echo "::error::missing line: $want"
  return 1
}

echo "== --version"
out="$("$BIN" --version 2>&1 | tr -d '\r')"
printf '%s\n' "$out"
grep -qE '[0-9]+\.[0-9]+\.[0-9]+' <<<"$out"

cat > args.jac <<'EOF'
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
EOF

# jac run regressions: multi-arg print and try/raise under the JIT.
echo "== run args.jac"
out="$(JAC_NA_DEBUG=1 "$BIN" run args.jac 2>&1 | tr -d '\r')"
printf '%s\n' "$out"
grep -q '^\[jit\]' <<<"$out" || { echo "::error::jac run did not use the JIT"; exit 1; }
expect "args 1 2.5 True None [1, 2] x" "$out"
expect "caught boom" "$out"
expect "caught bad 3" "$out"
expect "finally" "$out"

cat > clib.jac <<'EOF'
import zlib;
import bz2;

with entry {
    data = b"jac on windows " * 20;
    print("zlib", zlib.decompress(zlib.compress(data)) == data);
    print("bz2", bz2.decompress(bz2.compress(data)) == data);
}
EOF

# zlib and bz2 have no Windows DLL; the JIT must link their IR floors.
echo "== run clib.jac"
out="$("$BIN" run clib.jac 2>&1 | tr -d '\r')"
printf '%s\n' "$out"
if grep -q 'did not lower' <<<"$out"; then
  echo "::error::clib.jac fell back from the JIT"; exit 1
fi
expect "zlib True" "$out"
expect "bz2 True" "$out"

cat > hello.jac <<'EOF'
with entry {
    print("hello from jac on windows");
    print(f"sum = {sum([1, 2, 3, 4])}");
}
EOF

echo "== build --native hello.jac"
"$BIN" build hello.jac --native -o hello.exe
out="$(./hello.exe | tr -d '\r')"
printf '%s\n' "$out"
expect "hello from jac on windows" "$out"
expect "sum = 10" "$out"

echo "== check"
"$BIN" check hello.jac args.jac

cd /
rm -rf "$WORK"
echo "win_smoke.sh: all passed"
