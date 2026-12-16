# Jac installer for Windows, the PowerShell twin of install.sh. Run -Help.
# Prefixed names: under iex this block runs in the caller's scope.
[CmdletBinding()]
param(
    [Alias('Version')][string]$JacInstallVersion = '',
    [Alias('Uninstall')][switch]$JacInstallUninstall,
    [Alias('Help')][switch]$JacInstallHelp
)

function Get-JacRepo {
    $repo = $env:JAC_INSTALL_REPO
    if (-not $repo) { return 'jaseci-labs/jaseci' }
    if ($repo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') {
        throw "JAC_INSTALL_REPO must be owner/name, got: $repo"
    }
    $repo
}
function Get-JacMarkerName { '.jac-install' }
function Get-JacMarkerValue { 'installed-by-jaseci-labs-install-script' }

# Overrides so a mirror can stand in for GitHub.
function Get-JacApiBase {
    if ($env:JAC_INSTALL_API_URL) { return $env:JAC_INSTALL_API_URL.TrimEnd('/') }
    "https://api.github.com/repos/$(Get-JacRepo)"
}

function Get-JacDownloadBase {
    if ($env:JAC_INSTALL_DOWNLOAD_URL) { return $env:JAC_INSTALL_DOWNLOAD_URL.TrimEnd('/') }
    "https://github.com/$(Get-JacRepo)/releases/download"
}

# Test-only: an HKCU subkey that stands in for HKCU\Environment.
function Get-JacPathKeyName {
    if ($env:JAC_INSTALL_PATH_KEY) { return $env:JAC_INSTALL_PATH_KEY }
    'Environment'
}

# Show-* verb: PSAvoidUsingWriteHost does not apply to Show-* functions.
function Show-JacInfo([string]$Message) {
    Write-Host '[jac]' -ForegroundColor Blue -NoNewline
    Write-Host " $Message"
}

function Show-JacStderr([string]$Message, [ConsoleColor]$Color) {
    $old = [Console]::ForegroundColor
    try {
        [Console]::ForegroundColor = $Color
        [Console]::Error.Write('[jac]')
    } finally { [Console]::ForegroundColor = $old }
    [Console]::Error.WriteLine(" $Message")
}

function Show-JacWarning([string]$Message) { Show-JacStderr $Message ([ConsoleColor]::Yellow) }
function Show-JacError([string]$Message) { Show-JacStderr $Message ([ConsoleColor]::Red) }

function Show-JacUsage {
    $url = "https://raw.githubusercontent.com/$(Get-JacRepo)/main/scripts/install.ps1"
    @"
Jac Programming Language Installer (Windows)

Downloads the self-contained native 'jac.exe' (bundled runtime; no Python,
pip, or uv needed) and puts it on your user PATH.

USAGE:
    powershell -ExecutionPolicy ByPass -c "irm $url | iex"
    & ([scriptblock]::Create((irm $url))) [OPTIONS]

OPTIONS:
    -Version V    Install a specific release version (e.g., 2.3.1)
    -Uninstall    Remove Jac installation
    -Help         Print this help message

ENVIRONMENT:
    JAC_INSTALL_REPO   Install from owner/name's releases (default jaseci-labs/jaseci)
    GITHUB_TOKEN       Authenticates GitHub API calls (GH_TOKEN also works)

Installs to %LOCALAPPDATA%\Programs\jac\bin.
"@ | Write-Output
}

function Get-JacInstallDir {
    if (-not $env:LOCALAPPDATA) { throw 'LOCALAPPDATA is not set; cannot choose an install directory.' }
    Join-Path $env:LOCALAPPDATA 'Programs\jac\bin'
}

function Get-JacArch {
    # HKLM value first: a process under emulation sees an emulated arch in env.
    $native = $null
    try {
        $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
        $native = (Get-ItemProperty -LiteralPath $key -Name PROCESSOR_ARCHITECTURE -ErrorAction Stop).PROCESSOR_ARCHITECTURE
    } catch { $native = $null }
    if (-not $native) { $native = $env:PROCESSOR_ARCHITEW6432 }
    if (-not $native) { $native = $env:PROCESSOR_ARCHITECTURE }
    switch ($native) {
        'AMD64' { return 'x86_64' }
        'ARM64' { return 'aarch64' }
        default { throw "Unsupported architecture: $native" }
    }
}

function Initialize-JacTlsProtocol {
    $proto = [Net.ServicePointManager]::SecurityProtocol
    # OR-ing Tls12 into SystemDefault (0) would pin TLS 1.2 only, so skip it.
    if ($proto -ne [Net.SecurityProtocolType]::SystemDefault) {
        [Net.ServicePointManager]::SecurityProtocol = $proto -bor [Net.SecurityProtocolType]::Tls12
    }
}

function Invoke-JacApi([string]$Path) {
    $headers = @{}
    $token = $env:GITHUB_TOKEN
    if (-not $token) { $token = $env:GH_TOKEN }
    $base = Get-JacApiBase
    # Only the GitHub API gets the token, never downloads or a mirror.
    if ($token -and $base.StartsWith('https://api.github.com/')) { $headers['Authorization'] = "Bearer $token" }
    Invoke-RestMethod -Uri "$base/$Path" -Headers $headers -UserAgent 'jac-install-ps1' -UseBasicParsing
}

function Get-JacLatestVersion {
    try { $release = Invoke-JacApi 'releases/latest' }
    catch {
        throw "Failed to query GitHub API for latest release.`nCheck your internet connection or specify a version with -Version."
    }
    $tag = [string]$release.tag_name
    if ($tag -notmatch '^v.') {
        throw "Could not determine latest version from GitHub Releases.`nPlease specify a version with -Version."
    }
    $tag.Substring(1)
}

function Resolve-JacRelease([string]$Version) {
    try { $release = Invoke-JacApi "releases/tags/v$Version" }
    catch { throw "Failed to query GitHub API for release v$Version." }
    $names = @($release.assets | ForEach-Object { [string]$_.name })
    $sizes = @{}
    foreach ($a in @($release.assets)) {
        $p = $a.PSObject.Properties['size']
        if ($p) { $sizes[[string]$a.name] = [long]$p.Value }
    }
    $assetVersion = $null
    foreach ($n in $names) {
        if ($n -match '^jac-(\d+\.\d+\.\d+)') { $assetVersion = $Matches[1]; break }
    }
    if (-not $assetVersion) {
        throw "Could not determine the jac binary version from release v$Version assets.`nThe native binary may not have been built yet for this release."
    }
    [pscustomobject]@{ AssetVersion = $assetVersion; Assets = $names; Sizes = $sizes }
}

function Save-JacFile([string]$Uri, [string]$OutFile, [long]$Size = 0) {
    # Function scope; 5.1's progress bar slows downloads about tenfold.
    $ProgressPreference = 'SilentlyContinue'
    $attempt = 1
    while ($true) {
        try {
            Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
            # 5.1 can save a cut-off body without an error, so check the size.
            if ($Size -gt 0 -and (Get-Item -LiteralPath $OutFile).Length -ne $Size) { throw 'Download incomplete.' }
            return
        } catch {
            # Retry resets and short files; an HTTP error (404) has a Response.
            $resp = $_.Exception.PSObject.Properties['Response']
            if ($attempt -ge 5 -or ($resp -and $resp.Value)) { throw }
            Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
            Show-JacWarning "Download interrupted; retrying ($attempt of 4)..."
            Start-Sleep -Seconds $attempt
            $attempt++
        }
    }
}

function Test-JacSha256([string]$File, [string]$SidecarFile) {
    $expected = ((Get-Content -LiteralPath $SidecarFile -Raw).Trim() -split '\s+')[0]
    $actual = (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($expected -ne $actual) {
        throw "Checksum verification failed!`n  Expected: $expected`n  Got:      $actual"
    }
}

function Open-JacPathKey {
    [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey((Get-JacPathKeyName))
}

function Get-JacUserPathText {
    $key = Open-JacPathKey
    try {
        # Raw value keeps %VAR% entries unexpanded when written back.
        $opt = [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
        [string]$key.GetValue('Path', '', $opt)
    } finally { $key.Close() }
}

function Write-JacUserPathText([string]$Text) {
    $key = Open-JacPathKey
    try {
        $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        # Keep a REG_SZ PATH as REG_SZ, so its %VAR% text never starts to expand.
        $sz = [Microsoft.Win32.RegistryValueKind]::String
        if ($key.GetValueNames() -contains 'Path' -and $key.GetValueKind('Path') -eq $sz) { $kind = $sz }
        $key.SetValue('Path', $Text, $kind)
    } finally { $key.Close() }
    if ((Get-JacPathKeyName) -eq 'Environment') { Send-JacEnvironmentChange }
}

function Send-JacEnvironmentChange {
    # As bun and Scoop do: .NET's own broadcast waits 1 s on each hung window.
    if (-not ('JacInstall.User32' -as [type])) {
        Add-Type -Namespace JacInstall -Name User32 -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam,
    string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
    }
    $result = [UIntPtr]::Zero
    # HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG, 1 s a window.
    $null = [JacInstall.User32]::SendMessageTimeout([IntPtr]0xffff, 0x1a, [UIntPtr]::Zero,
        'Environment', 2, 1000, [ref]$result)
}

function Test-JacSameDir([string]$A, [string]$B) {
    $A.TrimEnd('\') -eq $B.TrimEnd('\')
}

function Add-JacUserPath([string]$Dir) {
    $text = Get-JacUserPathText
    foreach ($p in ($text -split ';')) { if ($p -and (Test-JacSameDir $p $Dir)) { return $false } }
    # Prepend only: the rest of the value stays exactly as the user wrote it.
    Write-JacUserPathText $(if ($text) { "$Dir;$text" } else { $Dir })
    $true
}

function Clear-JacUserPathEntry([string]$Dir) {
    $parts = @((Get-JacUserPathText) -split ';')
    $kept = @($parts | Where-Object { -not ($_ -and (Test-JacSameDir $_ $Dir)) })
    if ($kept.Count -eq $parts.Count) { return $false }
    Write-JacUserPathText ($kept -join ';')
    $true
}

function Clear-JacOldBinary([string]$Dir) {
    Get-ChildItem -LiteralPath $Dir -Filter 'jac.exe.old*' -ErrorAction SilentlyContinue |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

function Move-JacAside([string]$Exe) {
    # A running exe cannot be overwritten or deleted, but it can be renamed.
    $aside = "$Exe.old"
    $n = 1
    while (Test-Path -LiteralPath $aside) {
        Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
        if (-not (Test-Path -LiteralPath $aside)) { break }
        $aside = "$Exe.old.$n"
        $n++
    }
    Move-Item -LiteralPath $Exe -Destination $aside
    Remove-Item -LiteralPath $aside -Force -ErrorAction SilentlyContinue
}

function Invoke-JacFirstRun([string]$Exe) {
    # Non-fatal like install.sh's 'jac || true'; 5.1 can raise on stderr.
    $ErrorActionPreference = 'Continue'
    # No stderr redirect: the launcher narrates its first-run extract there.
    try { & $Exe } catch { Show-JacWarning "First-run setup reported: $_" }
}

function Install-Jac([string]$Version) {
    $platform = "windows-$(Get-JacArch)"
    Show-JacInfo "Detected platform: $platform"
    Initialize-JacTlsProtocol

    if (-not $Version) {
        Show-JacInfo 'Fetching latest version...'
        $Version = Get-JacLatestVersion
        Show-JacInfo "Latest release: $Version"
    }

    Show-JacInfo "Resolving jac binary version for release v$Version..."
    $rel = Resolve-JacRelease $Version
    Show-JacInfo "jac binary version: $($rel.AssetVersion)"

    $asset = "jac-$($rel.AssetVersion)-$platform"
    if ($rel.Assets -notcontains $asset) {
        throw "Release v$Version ships no jac binary for $platform.`nPick a release that has one: https://github.com/$(Get-JacRepo)/releases"
    }

    $url = "$(Get-JacDownloadBase)/v$Version/$asset"
    $dir = Get-JacInstallDir
    $exe = Join-Path $dir 'jac.exe'
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('jac-install-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        $bin = Join-Path $tmp $asset
        Show-JacInfo "Downloading $asset..."
        try { Save-JacFile -Uri $url -OutFile $bin -Size ([long]$rel.Sizes[$asset]) }
        catch {
            throw "Failed to download: $url`nRelease v$Version does list this asset, so this is most likely a`nnetwork problem or a transient GitHub outage. Try again in a moment."
        }

        $sidecar = "$bin.sha256"
        $haveSum = $true
        try { Save-JacFile "$url.sha256" $sidecar } catch { $haveSum = $false }
        if ($haveSum) {
            Show-JacInfo 'Verifying checksum...'
            Test-JacSha256 $bin $sidecar
            Show-JacInfo 'Checksum verified.'
        } else {
            Show-JacWarning 'Checksum file not available, skipping verification.'
        }

        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Clear-JacOldBinary $dir
        if (Test-Path -LiteralPath $exe) { Move-JacAside $exe }
        Move-Item -LiteralPath $bin -Destination $exe
        # ASCII with LF; 5.1's '>' writes UTF-16 and self-update would refuse.
        $marker = Join-Path $dir (Get-JacMarkerName)
        [IO.File]::WriteAllText($marker, "$(Get-JacMarkerValue)`n", [Text.Encoding]::ASCII)
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }

    if (Add-JacUserPath $dir) { Show-JacInfo "Added $dir to your user PATH." }
    if ($env:GITHUB_PATH) { [IO.File]::AppendAllText($env:GITHUB_PATH, "$dir`n") }
    $inSession = $false
    foreach ($p in ($env:Path -split ';')) { if ($p -and (Test-JacSameDir $p $dir)) { $inSession = $true } }
    if (-not $inSession) { $env:Path = "$dir;$env:Path" }

    $others = @(Get-Command jac -All -CommandType Application -ErrorAction SilentlyContinue |
            Where-Object { -not (Test-JacSameDir (Split-Path $_.Source) $dir) })
    foreach ($o in $others) {
        Show-JacWarning "Another jac is on PATH at $($o.Source); it may shadow this one."
    }

    Show-JacInfo ''
    Show-JacInfo 'Jac installed successfully!'
    Show-JacInfo ''
    Show-JacInfo 'Performing initial setup, this may take a moment...'
    Invoke-JacFirstRun $exe
    Show-JacInfo ''
    Show-JacInfo "Installed to $exe."
    Show-JacInfo 'Open a new terminal, or run this in an open one:'
    Show-JacInfo "  `$env:Path = `"$dir;`$env:Path`""
}

function Uninstall-Jac {
    $dir = Get-JacInstallDir
    $exe = Join-Path $dir 'jac.exe'
    $removed = $false
    if (Test-Path -LiteralPath $exe) {
        Show-JacInfo "Removing $exe..."
        try { Remove-Item -LiteralPath $exe -Force }
        catch { throw "Could not remove $exe. Close any running jac and try again." }
        $removed = $true
    }
    Remove-Item -LiteralPath (Join-Path $dir (Get-JacMarkerName)) -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $dir) { Clear-JacOldBinary $dir }
    # Programs\jac\bin, then Programs\jac; a folder holding anything stays.
    foreach ($d in @($dir, (Split-Path -Parent $dir))) {
        if ((Test-Path -LiteralPath $d) -and -not @(Get-ChildItem -LiteralPath $d -Force).Count) {
            Remove-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue
        }
    }
    if (Clear-JacUserPathEntry $dir) { Show-JacInfo "Removed $dir from your user PATH." }
    if ($removed) { Show-JacInfo 'Jac has been uninstalled.' }
    else { Show-JacWarning 'No Jac installation found.' }
}

function Invoke-JacInstaller {
    [CmdletBinding()]
    param([string]$Version = '', [switch]$Uninstall, [switch]$Help)
    # Function scope: these preferences do not leak into an iex caller.
    $ErrorActionPreference = 'Stop'
    if ($Help) { Show-JacUsage; return }
    try {
        $null = Get-JacRepo
        if ($Uninstall) { Uninstall-Jac; return }
        Install-Jac ($Version -replace '^v', '')
    } catch {
        foreach ($line in ($_.Exception.Message -split "`n")) { Show-JacError $line }
        # throw, never exit: exit would close an iex caller's window.
        throw 'The Jac installer failed; see the [jac] lines above.'
    }
}

# Skip only when this file is dot-sourced, so tests can load the functions.
if (-not (($MyInvocation.InvocationName -eq '.') -and $PSCommandPath)) {
    # Named, not @PSBoundParameters: under iex that holds the caller's params.
    Invoke-JacInstaller -Version $JacInstallVersion -Uninstall:$JacInstallUninstall -Help:$JacInstallHelp
}
