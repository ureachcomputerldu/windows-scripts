# winget.ps1 - Installs winget (if missing) and a set of applications.
# Works on Windows 10 and Windows 11. Self-elevates if needed.
# Run:  powershell -NoProfile -ExecutionPolicy Bypass -File .\winget.ps1
#       powershell -NoProfile -ExecutionPolicy Bypass -File .\winget.ps1 -DryRun

param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
$WingetVersion = '1.30.320'

$packages = @(
    'Google.Chrome',
    'Microsoft.DotNet.DesktopRuntime.6',
    'Microsoft.DotNet.DesktopRuntime.10',
    'Microsoft.DotNet.DesktopRuntime.9',
    'Microsoft.DotNet.DesktopRuntime.8',
    'Microsoft.VCRedist.2015+.x64',
    'Microsoft.VCRedist.2015+.x86',
    'Microsoft.WindowsTerminal',
    'Microsoft.PowerShell',
    'VideoLAN.VLC',
    '7zip.7zip',
    'voidtools.Everything.Lite',
    'aria2.aria2',
    'DucFabulous.UltraViewer',
    'Gyan.FFmpeg',
    'FastCopy.FastCopy',
    'LocalSend.LocalSend'
)

function Test-IsAdmin {
    return ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-WingetCommand {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $candidate) { return $candidate }
    return $null
}

function Install-Winget {
    param([string]$Version)

    $packageUrl = "https://github.com/microsoft/winget-cli/releases/download/v$Version/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle"
    $licenseUrl = "https://github.com/microsoft/winget-cli/releases/download/v$Version/e53e159d00e04f729cc2180cffd1c02e_License1.xml"
    $tempDir = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
    $package = Join-Path $tempDir 'AppInstaller.msixbundle'
    $license = Join-Path $tempDir 'License.xml'

    try {
        New-Item -ItemType Directory -Path $tempDir | Out-Null
        Invoke-WebRequest -Uri $packageUrl -OutFile $package
        Invoke-WebRequest -Uri $licenseUrl -OutFile $license
        Add-AppxProvisionedPackage -Online -PackagePath $package -LicensePath $license | Out-Null
        # Also register for the current user so winget works without sign-out.
        try { Add-AppxPackage -Path $package -ErrorAction Stop } catch { }
    }
    finally {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------- Self-elevate ----------
$scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
if (-not $DryRun -and -not (Test-IsAdmin)) {
    Write-Host 'Requesting administrator privileges...' -ForegroundColor Yellow
    Start-Process powershell -Verb RunAs -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$scriptPath`""
    )
    exit
}

# ---------- Locate winget ----------
$winget = Get-WingetCommand
if (-not $winget -and $DryRun) {
    $winget = 'winget.exe'
    Write-Host 'DRY RUN: winget not found - would install Windows Package Manager.' -ForegroundColor Yellow
}
if (-not $winget) {
    Write-Host 'winget not found - installing Windows Package Manager...' -ForegroundColor Cyan
    Install-Winget -Version $WingetVersion

    # Provisioned packages can take a moment to register for the current user.
    $deadline = (Get-Date).AddMinutes(2)
    while ((Get-Date) -lt $deadline) {
        $winget = Get-WingetCommand
        if ($winget) { break }
        Start-Sleep -Seconds 5
    }
    if (-not $winget) {
        throw 'winget.exe was not found after provisioning. Sign out and back in, then re-run this script.'
    }
}
Write-Host "Using winget: $winget" -ForegroundColor Cyan

# ---------- Install packages ----------
$installed = @()
$failed = @()

foreach ($pkg in $packages) {
    Write-Host "`n=== Installing $pkg ===" -ForegroundColor Cyan
    if ($DryRun) {
        Write-Host "[DRY RUN] & $winget install --id $pkg --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" -ForegroundColor DarkGray
        $installed += $pkg
        continue
    }
    try {
        & $winget install --id $pkg --exact --source winget --silent `
            --accept-package-agreements --accept-source-agreements `
            --disable-interactivity 2>&1 | ForEach-Object { Write-Host $_ }
        $code = $LASTEXITCODE
    }
    catch {
        Write-Warning "winget failed to launch for ${pkg}: $($_.Exception.Message)"
        $code = -1
    }

    if ($code -eq 0) {
        $installed += $pkg
        continue
    }

    # Non-zero exit: verify whether the package is actually already installed.
    $alreadyInstalled = $false
    try {
        $null = & $winget list --id $pkg --exact --accept-source-agreements 2>&1
        if ($LASTEXITCODE -eq 0) { $alreadyInstalled = $true }
    }
    catch { }

    if ($alreadyInstalled) {
        Write-Host "$pkg is already installed - treating as success." -ForegroundColor Yellow
        $installed += $pkg
    }
    else {
        Write-Warning "FAILED ($code): $pkg"
        $failed += $pkg
    }
}

# ---------- Summary ----------
Write-Host "`n================ SUMMARY ================" -ForegroundColor Cyan
Write-Host "Succeeded ($($installed.Count)): $($installed -join ', ')"
if ($failed.Count -gt 0) {
    Write-Host "Failed ($($failed.Count)): $($failed -join ', ')" -ForegroundColor Red
    throw "$($failed.Count) package(s) failed to install. Review the output above."
}
Write-Host 'All packages installed successfully.' -ForegroundColor Green
