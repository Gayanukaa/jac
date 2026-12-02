#!/usr/bin/env bash
# Usage: test_install_sh.sh [jac]; tests install.sh against a local mirror.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
installer="${here}/install.sh"
root="$(mktemp -d)"
server_pid=""
failures=0
last_out=""

cleanup() {
    [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null
    rm -rf "$root"
}
trap cleanup EXIT

check() {
    if [[ "$1" == 0 ]]; then
        echo "PASS  $2"
    else
        echo "FAIL  $2"
        printf '%s\n' "$last_out"
        failures=$((failures + 1))
    fi
}

ok() { "$@" >/dev/null 2>&1 && echo 0 || echo 1; }

case "$(uname -s)" in
    Linux*) os=linux ;;
    Darwin*) os=macos ;;
    *) echo "unsupported OS for this test: $(uname -s)"; exit 1 ;;
esac
case "$(uname -m)" in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) echo "unsupported arch: $(uname -m)"; exit 1 ;;
esac

ver=9.9.9
asset="jac-${ver}-${os}-${arch}"
mirror="${root}/mirror"
mkdir -p "${mirror}/api/releases/tags" "${mirror}/download/v${ver}" \
    "${mirror}/download/v0.0.1" "${mirror}/download/v0.0.3"
# Set before any jac runs, so its runtime cache stays in the scratch home.
export HOME="${root}/home"
mkdir -p "$HOME"
# Outside the checkout, so its jac.toml cannot put jac in dev mode.
cd "$root"

if [[ $# -ge 1 ]]; then
    cp "$1" "${mirror}/download/v${ver}/${asset}"
    ver_want="$("$1" --version 2>/dev/null | grep -oE 'jac [0-9]+\.[0-9]+\.[0-9]+' | head -n1)"
else
    printf '#!/bin/sh\necho "jac %s"\n' "$ver" > "${mirror}/download/v${ver}/${asset}"
    ver_want="jac ${ver}"
fi
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | awk '{print $1}'; }
printf '%s  %s\n' "$(sha "${mirror}/download/v${ver}/${asset}")" "$asset" > "${mirror}/download/v${ver}/${asset}.sha256"
printf 'not jac\n' > "${mirror}/download/v0.0.1/${asset}"
printf '%064d  %s\n' 0 "$asset" > "${mirror}/download/v0.0.1/${asset}.sha256"
printf '#!/bin/sh\necho "jac 0.0.3"\n' > "${mirror}/download/v0.0.3/${asset}"

release() {
    local tag="$1"; shift
    local names="" n
    for n in "$@"; do names="${names}${names:+,}{\"name\": \"${n}\"}"; done
    printf '{"tag_name": "%s", "assets": [%s]}\n' "$tag" "$names"
}
other="jac-${ver}-plan9-mips"
release "v${ver}" "$asset" "${asset}.sha256" "$other" > "${mirror}/api/releases/latest"
release "v${ver}" "$asset" "${asset}.sha256" "$other" > "${mirror}/api/releases/tags/v${ver}"
release v0.0.1 "$asset" "${asset}.sha256" > "${mirror}/api/releases/tags/v0.0.1"
release v0.0.2 "$other" > "${mirror}/api/releases/tags/v0.0.2"
release v0.0.3 "$asset" > "${mirror}/api/releases/tags/v0.0.3"

# Serves the mirror and logs any request that carries a token.
python3 - "$mirror" "${root}/port" <<'EOF' &
import http.server, sys, functools
root, port_file = sys.argv[1], sys.argv[2]
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        if self.headers.get("Authorization"):
            with open(root + "/auth-seen.txt", "a") as f: f.write(self.path + "\n")
        super().do_GET()
s = http.server.HTTPServer(("127.0.0.1", 0), functools.partial(H, directory=root))
open(port_file, "w").write(str(s.server_port))
s.serve_forever()
EOF
server_pid=$!
for _ in $(seq 100); do [[ -s "${root}/port" ]] && break; sleep 0.1; done
[[ -s "${root}/port" ]] || { echo "mirror server did not start"; exit 1; }
base="http://127.0.0.1:$(cat "${root}/port")"
echo "mirror: ${base} -> ${mirror}"

export PATH="${HOME}/.local/bin:${PATH}"
export JAC_INSTALL_API_URL="${base}/api" JAC_INSTALL_DOWNLOAD_URL="${base}/download"
export GITHUB_TOKEN=not-a-real-token
unset GH_TOKEN JAC_INSTALL_REPO
bin="${HOME}/.local/bin/jac"
marker="${HOME}/.local/bin/.jac-install"

run() { last_out="$(bash "$installer" "$@" 2>&1)"; rc=$?; }

run --help
check "$(ok test "$rc" = 0 -a -n "$(grep -F 'JAC_INSTALL_REPO' <<<"$last_out")")" "--help exits 0 and documents JAC_INSTALL_REPO"
run --bogus
check "$(ok test "$rc" != 0)" "unknown option exits non-zero"
JAC_INSTALL_REPO=someone/jac-fork run --help
check "$(ok grep -qF 'someone/jac-fork/main/scripts/install.sh' <<<"$last_out")" "JAC_INSTALL_REPO names the fork"
JAC_INSTALL_REPO='not a repo' run
check "$(ok test "$rc" != 0 -a -n "$(grep -F 'must be owner/name' <<<"$last_out")")" "bad JAC_INSTALL_REPO fails"

run
check "$(ok test "$rc" = 0)" "install latest exits 0"
check "$(ok grep -qF 'Checksum verified' <<<"$last_out")" "checksum verified"
check "$(ok test -x "$bin")" "jac installed and executable"
check "$(ok test "$(cat "$marker" 2>/dev/null)" = installed-by-jaseci-labs-install-script)" "marker written"
check "$(ok test "$("$bin" --version 2>/dev/null | grep -oE 'jac [0-9.]+' | head -n1)" = "$ver_want")" "installed jac --version"

run --version "v${ver}"
check "$(ok test "$rc" = 0 -a -n "$(grep -F "release v${ver}" <<<"$last_out")")" "--version v${ver} pins the release"

before="$(sha "$bin")"
run --version 0.0.1
check "$(ok test "$rc" != 0 -a -n "$(grep -F 'Checksum verification failed' <<<"$last_out")")" "bad sha256 fails"
check "$(ok test "$(sha "$bin")" = "$before")" "bad sha256 leaves jac alone"

run --version 0.0.2
check "$(ok test "$rc" != 0 -a -n "$(grep -F "ships no jac binary for ${os}-${arch}" <<<"$last_out")")" "missing platform asset fails"
run --version 8.8.8
check "$(ok test "$rc" != 0 -a -n "$(grep -F 'Failed to query GitHub API for release v8.8.8' <<<"$last_out")")" "unknown tag fails"
run --version 0.0.3
check "$(ok test "$rc" = 0 -a -n "$(grep -F 'Checksum file not available' <<<"$last_out")")" "no sha256 warns and installs"

run --uninstall
check "$(ok test "$rc" = 0 -a -n "$(grep -F 'Jac has been uninstalled' <<<"$last_out")")" "uninstall exits 0"
check "$(ok test ! -e "$bin" -a ! -e "$marker")" "uninstall removed jac and marker"
run --uninstall
check "$(ok grep -qF 'No Jac installation found' <<<"$last_out")" "second uninstall is a no-op"
check "$(ok test ! -e "${mirror}/auth-seen.txt")" "GITHUB_TOKEN never sent to the mirror"

echo "failures: ${failures}"
[[ $failures -eq 0 ]]
