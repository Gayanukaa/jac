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

# Sets out to the command's output and prints it; fails on a nonzero exit.
run() {
  local rc=0
  out="$("$@" 2>&1 | tr -d '\r')" || rc=$?
  printf '%s\n' "$out"
  [ "$rc" -eq 0 ] || { echo "::error::exit $rc: $*"; exit 1; }
}

echo "== --version"
run "$BIN" --version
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
run env JAC_NA_DEBUG=1 "$BIN" run args.jac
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
run env JAC_NA_DEBUG=1 "$BIN" run clib.jac
if grep -q 'did not lower' <<<"$out"; then
  echo "::error::clib.jac fell back from the JIT"; exit 1
fi
expect "zlib True" "$out"
expect "bz2 True" "$out"

cat > varargs.jac <<'EOF'
import from msvcrt {
    def sprintf(buf: ptr[u8], fmt: ptr[u8], *args: any) -> i32;
    def malloc(n: i64) -> ptr[u8];
    def free(p: ptr[u8]) -> None;
}
with entry {
    buf = malloc(128);
    n = sprintf(buf, ptr[u8]("%.2f|%d|%.1f|%s"), 2.5, i32(7), f32(-1.5), "jac");
    view = buf.view(int(n));
    print("varargs", "".join([chr(int(view[i])) for i in range(int(n))]));
    free(buf);
}
EOF

# Windows ARM64 passes variadic floats in integer registers, not FP ones.
echo "== variadic C call, python backend"
run "$BIN" run --backend python varargs.jac
expect "varargs 2.50|7|-1.5|jac" "$out"
echo "== variadic C call, native backend"
run "$BIN" run --backend native varargs.jac
expect "varargs 2.50|7|-1.5|jac" "$out"

cat > stdio.jac <<'EOF'
import from c {
    def printf(fmt: str, *args: any) -> i32;
    def fflush(stream: i64) -> i32;
    def snprintf(buf: ptr[u8], n: i64, fmt: ptr[u8], *args: any) -> i32;
    def sscanf(text: str, fmt: str, *args: any) -> i32;
    def malloc(n: i64) -> ptr[u8];
    def free(p: ptr[u8]) -> None;
}
with entry {
    printf("printf %.2f|%d|%s\n", 0.125, i32(-7), "jac");
    fflush(0);
    buf = malloc(64);
    n = snprintf(buf, 64, ptr[u8]("%lld|%.1f"), i64(1) << 40, f32(1.5));
    view = buf.view(int(n));
    print("snprintf", "".join([chr(int(view[i])) for i in range(int(n))]));
    free(buf);
    x: i32 = 0;
    sscanf("42", "%d", &mut x);
    print("sscanf", x);
}
EOF

# ucrtbase.dll exports no printf, snprintf or sscanf; each tier supplies them.
for backend in python native; do
  echo "== C formatted stdio, $backend backend"
  run "$BIN" run --backend "$backend" stdio.jac
  expect "printf 0.12|-7|jac" "$out"
  expect "snprintf 1099511627776|1.5" "$out"
  expect "sscanf 42" "$out"
done

cat > hello.jac <<'EOF'
with entry {
    print("hello from jac on windows");
    print(f"sum = {sum([1, 2, 3, 4])}");
}
EOF

echo "== build --native hello.jac"
run "$BIN" build hello.jac --native -o hello.exe
run ./hello.exe
expect "hello from jac on windows" "$out"
expect "sum = 10" "$out"

cat > argv.jac <<'EOF'
import sys;

with entry {
    print("argv", "|".join(sys.argv[1:]));
}
EOF

# The CRT's narrow argv uses the ANSI code page; jac must see UTF-8.
echo "== non-ASCII arguments"
run "$BIN" -c "import sys; print('launcher', '|'.join(sys.argv[1:]))" "²" "日本"
expect "launcher ²|日本" "$out"
run "$BIN" build argv.jac --native -o argv.exe
run ./argv.exe "²" "日本"
expect "argv ²|日本" "$out"
run "$BIN" run argv.jac "²" "日本"
expect "argv ²|日本" "$out"

cat > capture.jac <<'EOF'
import os, subprocess, sys, tempfile;

with entry {
    sink = tempfile.TemporaryFile();
    saved = os.dup(1);
    os.dup2(sink.fileno(), 1);
    subprocess.call([sys.executable, "-c", "print(42)"]);
    os.dup2(saved, 1);
    sink.seek(0);
    print("captured", sink.read().decode().strip());
    subprocess.call([sys.executable, "-c", "print(43)"]);
}
EOF

# Test runners dup2 over fd 1; children must inherit the new handle.
echo "== child output under an fd 1 capture"
run "$BIN" run capture.jac
expect "captured 42" "$out"
expect "43" "$out"

cat > ylib.jac <<'EOF'
def:pub y1(x: i32) -> i32 {
    return x * 3;
}
EOF
cat > yuser.jac <<'EOF'
import from "libylib.dll" {
    def y1(x: i32) -> i32;
}
with entry {
    print("y1", y1(i32(14)));
}
EOF

# ucrtbase spells y1 as _y1; a user DLL's y1 must keep its own name.
echo "== native-lib export that shares a CRT name"
run "$BIN" build --native ylib.jac --lib
run "$BIN" build --native yuser.jac -o yuser.exe
run ./yuser.exe
expect "y1 42" "$out"
run "$BIN" run --backend native yuser.jac
expect "y1 42" "$out"

cat > busy.jac <<'EOF'
import from "kernel32.dll" {
    def Sleep(ms: u32) -> None;
}
with entry {
    Sleep(u32(60000));
}
EOF
printf 'with entry {\n    print("rebuilt");\n}\n' > rebuilt.jac

# Windows refuses to overwrite a running exe, so the link moves it aside.
echo "== rebuild over a running exe"
run "$BIN" build --native busy.jac -o busy.exe
./busy.exe >/dev/null 2>&1 &
busy=$!
sleep 3
run "$BIN" build --native rebuilt.jac -o busy.exe
run ./busy.exe
expect "rebuilt" "$out"
[ -f .busy.exe.old.0 ] || { echo "::error::busy.exe was not moved aside"; exit 1; }
taskkill //F //IM busy.exe >/dev/null 2>&1 || true
wait "$busy" 2>/dev/null || true

# cmd and PowerShell launch a built app only if its name ends in .exe.
echo "== native-binary app build"
run "$BIN" create --kind native-binary nbapp
(
  cd nbapp
  run "$BIN" build
  run ./dist/main.exe
  expect "Hello from nbapp!" "$out"
)

# Probes every artifact, so it reaches the toolchain host mapping.
echo "== native status"
run "$BIN" native status

echo "== check"
"$BIN" check hello.jac args.jac

cd /
rm -rf "$WORK"
echo "win_smoke.sh: all passed"
