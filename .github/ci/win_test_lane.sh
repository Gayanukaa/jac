#!/usr/bin/env bash
# Usage, from jac/: FILES=... FILTER=... win_test_lane.sh <lane> <jobs>
set -uo pipefail

lane="$1"
jobs="$2"
[ "$jobs" = auto ] && jobs="$(nproc)"
# Tests this lane leaves out on Windows, one per line with the reason.
skips="$(cd "$(dirname "$0")" && pwd)/win_test_skips.txt"
out="${WIN_TEST_LOGS:-${RUNNER_TEMP:-/tmp}/win-test-logs}/$lane"
mkdir -p "$out"
: > "$out/results.txt"

# Parallel first runs would race to unpack the runtime.
jac --version || exit 1
# Linux runners reuse a system Postgres; fetch ours before any test prints it.
jac native build postgres

# The filter for one file: the lane's own, minus that file's skipped tests.
file_filter() {
  local f="$1" words=()
  local path word _reason
  while read -r path word _reason; do
    case "$path" in '' | '#'*) continue ;; esac
    [ "$path" = "$f" ] && words+=("$word")
  done < "$skips"
  local w expr=""
  for w in ${words[@]+"${words[@]}"}; do
    [ "$w" = "*" ] && { echo "*"; return; }
    expr="${expr:+$expr or }$w"
  done
  if [ -n "$expr" ] && [ -n "${FILTER:-}" ]; then
    echo "($FILTER) and not ($expr)"
  elif [ -n "$expr" ]; then
    echo "not ($expr)"
  else
    echo "${FILTER:-}"
  fi
}

run_one() {
  local f="$1" filter log rc start status
  filter="$(file_filter "$f")"
  log="$out/$(echo "$f" | tr '/' '_').log"
  if [ "$filter" = "*" ]; then
    echo "SKIP 0 $f" >> "$out/results.txt"
    return
  fi
  start=$(date +%s)
  # A hung server test must not stall the lane.
  timeout 900 jac test "$f" ${filter:+-f "$filter"} > "$log" 2>&1
  rc=$?
  case "$rc" in
    0) status=PASS ;;
    5) status=NONE ;;
    124) status=TIMEOUT ;;
    *) status=FAIL ;;
  esac
  echo "$status $(($(date +%s) - start)) $f" >> "$out/results.txt"
  echo "$status $f ($rc)"
}
export -f file_filter run_one
export out skips FILTER

# One jac process per file: on Windows `jac test` runs all files inline.
printf '%s\n' "$FILES" | tr -s '[:blank:]' '\n' | grep -v '^$' |
  xargs -P "$jobs" -I{} bash -c 'run_one "$1"' _ {}

echo
echo "== $lane: $(grep -c '^PASS' "$out/results.txt") pass," \
  "$(grep -c '^SKIP' "$out/results.txt") skipped," \
  "$(grep -c '^NONE' "$out/results.txt") with every test skipped," \
  "$(grep -cE '^(FAIL|TIMEOUT)' "$out/results.txt") failed"
bad=0
while read -r status _secs f; do
  case "$status" in FAIL | TIMEOUT) ;; *) continue ;; esac
  bad=1
  echo "::group::$status $f"
  tail -60 "$out/$(echo "$f" | tr '/' '_').log"
  echo "::endgroup::"
done < "$out/results.txt"
exit "$bad"
