# Tests scripts/install.ps1 end to end against a local fake release mirror.
[CmdletBinding()]
param(
    [string]$Binary = '',
    [string[]]$Shells = @('powershell', 'pwsh'),
    [int]$ServeMinutes = 0
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $PSScriptRoot 'install.ps1'
if (-not $Binary) { $Binary = Join-Path $repoRoot 'jac\zig-out\bin\jac.exe' }
if (-not (Test-Path -LiteralPath $Binary)) { throw "No jac.exe to serve: $Binary" }

$script:failures = 0
$script:lastOut = ''
function Assert-Jac([bool]$Ok, [string]$What) {
    if ($Ok) { Write-Output "PASS  $What" }
    else { Write-Output "FAIL  $What"; Write-Output $script:lastOut; $script:failures++ }
}

function Invoke-Shell([string]$Shell, [string[]]$ShellArgs) {
    # 5.1 turns redirected native stderr into a terminating error under Stop.
    $ErrorActionPreference = 'Continue'
    $out = & $Shell -NoProfile -ExecutionPolicy Bypass @ShellArgs 2>&1 | Out-String
    $script:lastOut = $out
    [pscustomobject]@{ Code = $LASTEXITCODE; Out = $out }
}

function Get-JacVersion([string]$Exe) {
    # A first run narrates setup on stderr, fatal under Stop on 5.1.
    $ErrorActionPreference = 'Continue'
    (& $Exe --version 2>&1 | Out-String).Trim()
}

function Write-Release([string]$Dir, [string]$Tag, [string[]]$Assets) {
    # size as the GitHub API gives it, for files the mirror really serves.
    $assetObjs = @($Assets | ForEach-Object {
            $o = @{ name = $_ }
            $f = Join-Path $mirror "download\$Tag\$_"
            if (Test-Path -LiteralPath $f) { $o.size = (Get-Item -LiteralPath $f).Length }
            $o
        })
    $json = @{ tag_name = $Tag; assets = $assetObjs } | ConvertTo-Json -Depth 4
    [IO.File]::WriteAllText($Dir, $json)
}

$realKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
$noExpand = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
$realPathBefore = [string]$realKey.GetValue('Path', '', $noExpand)
$realKey.Close()

$root = Join-Path ([IO.Path]::GetTempPath()) ('jac-ps1-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $root | Out-Null
# Outside the checkout, so its jac.toml cannot put jac in dev mode.
Push-Location -LiteralPath $root

$verLine = Get-JacVersion $Binary
if ($verLine -notmatch 'jac (\d+\.\d+\.\d+)') { throw "Cannot read a version from: $verLine" }
$ver = $Matches[1]
Write-Output "binary: $Binary ($verLine)"

$mirror = Join-Path $root 'mirror'
$lad = Join-Path $root 'localappdata'
# The installer's own detection, so an Arm64 host is served -Binary as aarch64.
$arch = (& powershell -NoProfile -ExecutionPolicy Bypass -Command ". '$installer'; Get-JacArch" | Out-String).Trim()
if ($arch -notin @('x86_64', 'aarch64')) { throw "Get-JacArch gave: $arch" }
$other = @{ x86_64 = 'aarch64'; aarch64 = 'x86_64' }[$arch]
Write-Output "arch: $arch"
$asset = "jac-$ver-windows-$arch"
$otherAsset = "jac-$ver-windows-$other"
$names = @($asset, "$asset.sha256", "jac-$ver-linux-x86_64")
New-Item -ItemType Directory -Force -Path "$mirror\api\releases\tags", "$mirror\download\v$ver", "$mirror\download\v0.0.1", "$mirror\download\v0.0.3", "$mirror\download\v0.0.4", $lad | Out-Null
Copy-Item -LiteralPath $Binary -Destination "$mirror\download\v$ver\$asset"
$sum = (Get-FileHash -LiteralPath $Binary -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$mirror\download\v$ver\$asset.sha256", "$sum  $asset`n")
[IO.File]::WriteAllText("$mirror\download\v0.0.1\$asset", 'not jac')
[IO.File]::WriteAllText("$mirror\download\v0.0.1\$asset.sha256", ('0' * 64) + "  $asset`n")
# No .sha256; a small system exe stands in for jac so the download is quick.
Copy-Item -LiteralPath "$env:SystemRoot\System32\findstr.exe" -Destination "$mirror\download\v0.0.3\$asset"
# Only the other arch's asset; a stand-in, since only its selection is tested.
Copy-Item -LiteralPath "$env:SystemRoot\System32\findstr.exe" -Destination "$mirror\download\v0.0.4\$otherAsset"
$otherSum = (Get-FileHash -LiteralPath "$mirror\download\v0.0.4\$otherAsset" -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$mirror\download\v0.0.4\$otherAsset.sha256", "$otherSum  $otherAsset`n")
Write-Release "$mirror\api\releases\latest" "v$ver" $names
Write-Release "$mirror\api\releases\tags\v$ver" "v$ver" $names
Write-Release "$mirror\api\releases\tags\v0.0.1" 'v0.0.1' $names
Write-Release "$mirror\api\releases\tags\v0.0.2" 'v0.0.2' @("jac-$ver-linux-x86_64")
Write-Release "$mirror\api\releases\tags\v0.0.3" 'v0.0.3' @($asset)
Write-Release "$mirror\api\releases\tags\v0.0.4" 'v0.0.4' @($otherAsset, "$otherAsset.sha256")

# Raw TCP keeps the server free of HttpListener URL ACLs (no admin needed).
$serverPs1 = Join-Path $root 'server.ps1'
$portFile = Join-Path $root 'port.txt'
@'
param([string]$Root, [string]$PortFile)
$l = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback, 0)
$l.Start()
[IO.File]::WriteAllText($PortFile, [string]$l.LocalEndpoint.Port)
while ($true) {
    $c = $l.AcceptTcpClient()
    try {
        $s = $c.GetStream()
        $r = New-Object IO.StreamReader ($s, [Text.Encoding]::ASCII, $false, 1)
        $req = $r.ReadLine()
        while ($h = $r.ReadLine()) {
            if ($h -match '^Authorization:') { [IO.File]::AppendAllText("$Root\auth-seen.txt", "$req`n") }
        }
        $rel = (($req -split ' ')[1] -split '\?')[0].TrimStart('/') -replace '/', '\'
        $file = Join-Path $Root $rel
        $reset = $false
        if (Test-Path -LiteralPath "$file.flaky") {
            # The sidecar holds how many more requests for the file to reset.
            $left = [int][IO.File]::ReadAllText("$file.flaky")
            if ($left -gt 0) { $reset = $true; [IO.File]::WriteAllText("$file.flaky", [string]($left - 1)) }
        }
        if ($rel -and (Test-Path -LiteralPath $file -PathType Leaf)) {
            $type = 'application/octet-stream'
            if ($rel.StartsWith('api\')) { $type = 'application/json' }
            $len = (Get-Item -LiteralPath $file).Length
            $head = "HTTP/1.0 200 OK`r`nContent-Type: $type`r`nContent-Length: $len`r`nConnection: close`r`n`r`n"
            $hb = [Text.Encoding]::ASCII.GetBytes($head)
            $s.Write($hb, 0, $hb.Length)
            if ($reset) {
                # Reset mid-body, after headers, so the client cannot retry it.
                $s.Write((New-Object byte[] 16), 0, 16)
                $s.Flush()
                $c.Client.LingerState = New-Object Net.Sockets.LingerOption ($true, 0)
            } else {
                $f = [IO.File]::OpenRead($file)
                try { $f.CopyTo($s) } finally { $f.Close() }
            }
        } else {
            $hb = [Text.Encoding]::ASCII.GetBytes("HTTP/1.0 404 Not Found`r`nContent-Length: 0`r`nConnection: close`r`n`r`n")
            $s.Write($hb, 0, $hb.Length)
        }
        $s.Flush()
    } catch { } finally { $c.Close() }
}
'@ | Set-Content -LiteralPath $serverPs1 -Encoding ASCII
# One quoted string: Start-Process does not quote array items with spaces.
$serverArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$serverPs1`" `"$mirror`" `"$portFile`""
$server = Start-Process -FilePath powershell -PassThru -WindowStyle Hidden -ArgumentList $serverArgs
$deadline = (Get-Date).AddSeconds(60)
while (-not (Test-Path -LiteralPath $portFile) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
if (-not (Test-Path -LiteralPath $portFile)) {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    Pop-Location
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    throw 'mirror server did not start'
}
$port = (Get-Content -LiteralPath $portFile -Raw).Trim()
$base = "http://127.0.0.1:$port"
Write-Output "mirror: $base -> $mirror"

if ($ServeMinutes -gt 0) {
    # Serve only: a real install runs install.ps1 in a shell that sets these.
    Write-Output "`$env:JAC_INSTALL_API_URL = '$base/api'"
    Write-Output "`$env:JAC_INSTALL_DOWNLOAD_URL = '$base/download'"
    Wait-Process -Id $server.Id -Timeout ($ServeMinutes * 60) -ErrorAction SilentlyContinue
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    Pop-Location
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    return
}

$saved = @{}
$testKey = 'Software\jac-install-ps1-test-' + [guid]::NewGuid().ToString('N')
$envs = @{
    LOCALAPPDATA = $lad
    JAC_INSTALL_API_URL = "$base/api"
    JAC_INSTALL_DOWNLOAD_URL = "$base/download"
    JAC_INSTALL_PATH_KEY = $testKey
    GITHUB_TOKEN = 'not-a-real-token'
    GH_TOKEN = $null
    JAC_INSTALL_REPO = $null
    GITHUB_PATH = $null
    JAC_CACHE_HOME = $null
}
foreach ($k in $envs.Keys) {
    $saved[$k] = [Environment]::GetEnvironmentVariable($k)
    [Environment]::SetEnvironmentVariable($k, $envs[$k])
}

$dir = Join-Path $lad 'Programs\jac\bin'
$exe = Join-Path $dir 'jac.exe'
$marker = Join-Path $dir '.jac-install'
# An odd user PATH: the installer may add and remove only its own entry.
$seedPath = '%USERPROFILE%\tools;;C:\x;'
function Get-TestPathText {
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($testKey)
    if (-not $k) { return '' }
    try { [string]$k.GetValue('Path', '', $noExpand) } finally { $k.Close() }
}
function Get-TestPathEntry { @((Get-TestPathText) -split ';' | Where-Object { $_ }) }
function Get-TestPathKind {
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($testKey)
    try { [string]$k.GetValueKind('Path') } finally { $k.Close() }
}

try {
    foreach ($sh in $Shells) {
        if (-not (Get-Command $sh -ErrorAction SilentlyContinue)) { Write-Output "SKIP  $sh not found"; continue }
        Write-Output "== $sh"
        $r = Invoke-Shell $sh @('-File', $installer, '-Help')
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match '-Version V') "$sh -Help exits 0"
        $r = Invoke-Shell $sh @('-File', $installer, '-Bogus')
        Assert-Jac ($r.Code -ne 0) "$sh unknown option exits non-zero"
        [Environment]::SetEnvironmentVariable('JAC_INSTALL_REPO', 'someone/jac-fork')
        $r = Invoke-Shell $sh @('-File', $installer, '-Help')
        Assert-Jac ($r.Out -match 'someone/jac-fork/main/scripts/install.ps1') "$sh JAC_INSTALL_REPO names the fork"
        [Environment]::SetEnvironmentVariable('JAC_INSTALL_REPO', 'not a repo')
        $r = Invoke-Shell $sh @('-File', $installer)
        [Environment]::SetEnvironmentVariable('JAC_INSTALL_REPO', $null)
        Assert-Jac ($r.Code -ne 0 -and $r.Out -match 'JAC_INSTALL_REPO must be owner/name') "$sh bad JAC_INSTALL_REPO fails"

        $k = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($testKey)
        # REG_SZ, as SetEnvironmentVariable writes it: the kind must survive.
        $k.SetValue('Path', $seedPath, [Microsoft.Win32.RegistryValueKind]::String)
        $k.Close()
        $r = Invoke-Shell $sh @('-File', $installer)
        Assert-Jac ($r.Code -eq 0) "$sh -File install exits 0"
        Assert-Jac ($r.Out -match 'Checksum verified') "$sh checksum verified"
        Assert-Jac (Test-Path -LiteralPath $exe) "$sh jac.exe installed"
        $mb = [IO.File]::ReadAllBytes($marker)
        $want = [Text.Encoding]::ASCII.GetBytes("installed-by-jaseci-labs-install-script`n")
        Assert-Jac ([Convert]::ToBase64String($mb) -eq [Convert]::ToBase64String($want)) "$sh marker is exact ASCII"
        $parts = Get-TestPathEntry
        Assert-Jac (@($parts | Where-Object { $_ -eq $dir }).Count -eq 1) "$sh PATH entry added once"
        Assert-Jac ((Get-TestPathText) -ceq "$dir;$seedPath") "$sh install only prepends to PATH"
        Assert-Jac ((Get-TestPathKind) -eq 'String') "$sh install keeps PATH as REG_SZ"
        $v = Get-JacVersion $exe
        Assert-Jac ($LASTEXITCODE -eq 0 -and $v -match [regex]::Escape($ver)) "$sh installed jac.exe --version"

        # iex shares the caller's scope; no double quotes, a 5.1 host strips them.
        $cmd = 'function f { [CmdletBinding()] param([switch]$Help, [string]$Version = ''keep'') ' +
        "Invoke-Expression (Get-Content -Raw -LiteralPath '$installer'); " +
        '(''caller Version='' + $Version + '' Help='' + $Help) }; f -Help'
        $r = Invoke-Shell $sh @('-Command', $cmd)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'installed successfully') "$sh iex reinstall over a present jac.exe"
        Assert-Jac ($r.Out -match 'caller Version=keep Help=True') "$sh iex leaves caller params alone"
        Assert-Jac (@(Get-TestPathEntry | Where-Object { $_ -eq $dir }).Count -eq 1) "$sh PATH entry not duplicated"

        $cmd = "& ([scriptblock]::Create((Get-Content -Raw -LiteralPath '$installer'))) -Version v$ver"
        $r = Invoke-Shell $sh @('-Command', $cmd)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match "release v$ver") "$sh scriptblock form with -Version v$ver"

        # A fresh cache makes the launcher narrate its first run on stderr.
        [Environment]::SetEnvironmentVariable('JAC_CACHE_HOME', (Join-Path $root "c-$sh"))
        $cmd = ". '$installer'; Invoke-JacInstaller 2>&1 | Out-String"
        $r = Invoke-Shell $sh @('-Command', $cmd)
        [Environment]::SetEnvironmentVariable('JAC_CACHE_HOME', $null)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'first run, performing one-time setup') "$sh first run under in-session 2>&1 is non-fatal"

        $before = (Get-FileHash -LiteralPath $exe).Hash
        $r = Invoke-Shell $sh @('-File', $installer, '-Version', '0.0.1')
        Assert-Jac ($r.Code -ne 0 -and $r.Out -match 'Checksum verification failed') "$sh bad sha256 fails"
        Assert-Jac ((Get-FileHash -LiteralPath $exe).Hash -eq $before) "$sh bad sha256 leaves jac.exe alone"

        $r = Invoke-Shell $sh @('-File', $installer, '-Version', '0.0.2')
        Assert-Jac ($r.Code -ne 0 -and $r.Out -match "ships no jac binary for windows-$arch") "$sh missing asset fails"
        $r = Invoke-Shell $sh @('-File', $installer, '-Version', '9.9.9')
        Assert-Jac ($r.Code -ne 0 -and $r.Out -match 'Failed to query GitHub API for release v9.9.9') "$sh unknown tag fails"

        $ghPath = Join-Path $root 'github_path.txt'
        [Environment]::SetEnvironmentVariable('GITHUB_PATH', $ghPath)
        [IO.File]::WriteAllText("$mirror\download\v0.0.3\$asset.flaky", '1')
        $r = Invoke-Shell $sh @('-File', $installer, '-Version', '0.0.3')
        [Environment]::SetEnvironmentVariable('GITHUB_PATH', $null)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'Checksum file not available' -and $r.Out -match 'installed successfully') "$sh no sha256 warns and installs"
        Assert-Jac ($r.Out -match 'Download interrupted; retrying') "$sh a reset download is retried"
        Assert-Jac ((Test-Path -LiteralPath $ghPath) -and @(Get-Content -LiteralPath $ghPath) -contains $dir) "$sh GITHUB_PATH gets the install dir"
        Remove-Item -LiteralPath $ghPath -Force -ErrorAction SilentlyContinue

        $cmd = ". '$installer'; function Get-JacArch { '$other' }; Invoke-JacInstaller"
        $r = Invoke-Shell $sh @('-Command', $cmd)
        Assert-Jac ($r.Code -ne 0 -and $r.Out -match "ships no jac binary for windows-$other") "$sh $other asks for windows-$other and fails"
        $cmd = ". '$installer'; function Get-JacArch { '$other' }; Invoke-JacInstaller -Version 0.0.4"
        $r = Invoke-Shell $sh @('-Command', $cmd)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match "Downloading $otherAsset" -and $r.Out -match 'Checksum verified') "$sh $other installs the windows-$other asset"

        $r = Invoke-Shell $sh @('-File', $installer, '-Uninstall')
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'Jac has been uninstalled') "$sh uninstall exits 0"
        Assert-Jac (-not (Test-Path -LiteralPath $exe) -and -not (Test-Path -LiteralPath $marker)) "$sh uninstall removed jac.exe and marker"
        Assert-Jac (@(Get-TestPathEntry | Where-Object { $_ -eq $dir }).Count -eq 0) "$sh uninstall removed PATH entry"
        Assert-Jac ((Get-TestPathText) -ceq $seedPath) "$sh uninstall left the rest of PATH as written"
        Assert-Jac ((Get-TestPathKind) -eq 'String') "$sh uninstall keeps PATH as REG_SZ"
        Assert-Jac (-not (Test-Path -LiteralPath (Split-Path -Parent $dir))) "$sh uninstall removed its empty folders"
        $r = Invoke-Shell $sh @('-File', $installer, '-Uninstall')
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'No Jac installation found') "$sh second uninstall is a no-op"
        Assert-Jac (-not (Test-Path -LiteralPath "$mirror\auth-seen.txt")) "$sh GITHUB_TOKEN never sent to the mirror"

        # The test key skips the broadcast, so send one here: it writes nothing.
        $cmd = "`$ErrorActionPreference = 'Stop'; . '$installer'; Send-JacEnvironmentChange; 'sent'"
        $r = Invoke-Shell $sh @('-Command', $cmd)
        Assert-Jac ($r.Code -eq 0 -and $r.Out -match 'sent') "$sh environment change broadcast runs"
    }
} finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($testKey, $false)
    $realKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    $realPathAfter = [string]$realKey.GetValue('Path', '', $noExpand)
    $realKey.Close()
    Assert-Jac ($realPathAfter -eq $realPathBefore) 'real user PATH untouched'
    Pop-Location
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output "failures: $script:failures"
if ($script:failures) { exit 1 }
