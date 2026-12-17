#!/usr/bin/env bash
# Usage: win_stall_watch.sh <minutes> <marker> &; ends a zig build that stalls.
set -u
[ "$#" -eq 2 ] || { echo "usage: win_stall_watch.sh <minutes> <marker>" >&2; exit 2; }

# Every descendant of `zig build`, whatever its name (build.exe, fetch_pbs).
TREE='
$all = @(Get-CimInstance Win32_Process)
$root = $all | Where-Object {
  $_.Name -eq "zig.exe" -and $_.CommandLine -like "* build --summary all*"
} | Select-Object -First 1
if (-not $root) { exit 3 }
$ids = @{ [int]$root.ProcessId = $true }
do {
  $added = 0
  foreach ($p in $all) {
    if ($ids.ContainsKey([int]$p.ParentProcessId) -and
        -not $ids.ContainsKey([int]$p.ProcessId)) {
      $ids[[int]$p.ProcessId] = $true; $added++
    }
  }
} while ($added)
$tree = @($all | Where-Object { $ids.ContainsKey([int]$_.ProcessId) })
switch ($env:STALL_MODE) {
  "cpu" {
    $t = 0; foreach ($p in $tree) { $t += $p.UserModeTime + $p.KernelModeTime }
    "$([math]::Floor($t / 1e7)) $(($tree.ProcessId | Sort-Object) -join ",")"
  }
  "show" {
    $tree | Sort-Object ProcessId | Format-Table -AutoSize ProcessId,
      ParentProcessId, Name,
      @{ n = "UserS"; e = { [math]::Round($_.UserModeTime / 1e7) } },
      @{ n = "KernelS"; e = { [math]::Round($_.KernelModeTime / 1e7) } },
      CommandLine | Out-String -Width 400
    foreach ($p in $tree) {
      $g = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue
      if (-not $g) { continue }
      $states = $g.Threads | Group-Object {
        if ("$($_.ThreadState)" -eq "Wait") { "Wait/$($_.WaitReason)" }
        else { "$($_.ThreadState)" }
      } | ForEach-Object { "$($_.Name) x$($_.Count)" }
      "$($p.Name) $($p.ProcessId) threads: $($states -join ", ")"
    }
  }
  "kill" { taskkill.exe /T /F /PID $root.ProcessId }
}'

tree() { STALL_MODE="$1" powershell.exe -NoProfile -Command "$TREE"; }

# Exited workers leave the CPU sum, so a changed process tree is progress.
quiet=0 start= pids=
while sleep 60; do
  now=$(tree cpu) || exit 0
  now=${now//$'\r'/}
  cpu=${now%% *}
  # Green builds always burn CPU; the stalled one sat at a flat 27 s.
  if [ -z "$start" ] || [ "${now#* }" != "$pids" ] || [ $((cpu - start)) -ge 5 ]; then
    start=$cpu pids=${now#* } quiet=0
  else
    quiet=$((quiet + 1))
  fi
  [ "$quiet" -ge "$1" ] && break
done

echo "::warning::zig build burned no CPU for $1 min; its process tree:"
tree show
touch "$2"
tree kill
