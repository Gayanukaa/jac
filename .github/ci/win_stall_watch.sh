#!/usr/bin/env bash
# Usage: win_stall_watch.sh <minutes> &; snapshots build processes if still up.
set -u
[ "$#" -eq 1 ] || { echo "usage: win_stall_watch.sh <minutes>" >&2; exit 2; }
deadline=$(( $(date +%s) + $1 * 60 ))
while [ "$(date +%s)" -lt "$deadline" ]; do sleep 20; done

snap() {
  powershell.exe -NoProfile -Command '
    Get-CimInstance Win32_Process |
      Where-Object { $_.Name -match "^(zig|python|jac|bash)" } |
      Sort-Object ProcessId |
      Format-Table -AutoSize ProcessId, ParentProcessId, Name,
        @{ n = "UserS"; e = { [math]::Round($_.UserModeTime / 1e7) } },
        @{ n = "KernelS"; e = { [math]::Round($_.KernelModeTime / 1e7) } },
        CommandLine |
      Out-String -Width 400'
}

echo "::warning::build still running after $1 min; process snapshot 1 of 2"
snap
sleep 60
# Rising CPU seconds between the snapshots means a spin; flat means blocked.
echo "process snapshot 2 of 2, 60 s later"
snap
