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
    'Fastfetch-cli.Fastfetch',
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

function Invoke-UserScopeRetry {
    param([string[]]$Pkgs, [string]$Wg)

    Write-Host "`n=== Retrying user-scope packages without elevation ===" -ForegroundColor Cyan
    $tmp = $env:TEMP
    $pkgFile = Join-Path $tmp 'wg-user-scope-pkgs.txt'
    $result  = Join-Path $tmp 'wg-user-scope-result.txt'
    $done    = Join-Path $tmp 'wg-user-scope.done'
    $helper  = Join-Path $tmp 'wg-user-scope-retry.ps1'
    Remove-Item $pkgFile, $result, $done, $helper -Force -ErrorAction SilentlyContinue
    $Pkgs | Set-Content -Path $pkgFile -Encoding ascii

    # Helper runs winget as the normal (non-elevated) user.
    $body = @'
$wg = '__WG__'
$pkgs = Get-Content '__PKGFILE__'
$res = '__RESULT__'
$dn = '__DONE__'
foreach ($p in $pkgs) {
  & $wg install --id $p --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity *> "$env:TEMP\wglog-$p.txt"
  "$p=$LASTEXITCODE" | Out-File $res -Append -Encoding ascii
}
"done" | Out-File $dn -Encoding ascii
'@
    $body = $body.Replace('__WG__', $Wg).Replace('__PKGFILE__', $pkgFile).Replace('__RESULT__', $result).Replace('__DONE__', $done)
    Set-Content -Path $helper -Value $body -Encoding ascii

    $fso = New-Object -ComObject Scripting.FileSystemObject
    $short = $fso.GetFile($helper).ShortPath

    schtasks /create /tn WingetUserScopeRetry /tr "powershell -NoProfile -ExecutionPolicy Bypass -File $short" /sc once /st 00:00 /rl LIMITED /f | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning 'Could not schedule unelevated retry - install these manually from a normal terminal:'
        $Pkgs | ForEach-Object { Write-Host "  winget install --id $_ --exact --source winget" }
        $script:failed += $Pkgs
        return
    }
    schtasks /run /tn WingetUserScopeRetry | Out-Null

    $deadline = (Get-Date).AddMinutes(20)
    while (-not (Test-Path $done) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 2 }
    schtasks /delete /tn WingetUserScopeRetry /f | Out-Null

    if (-not (Test-Path $done)) {
        Write-Warning 'Unelevated retry timed out - install these manually from a normal terminal:'
        $Pkgs | ForEach-Object { Write-Host "  winget install --id $_ --exact --source winget" }
        $script:failed += $Pkgs
    } else {
        Write-Host "`n=== Unelevated retry results ===" -ForegroundColor Cyan
        Get-Content $result | ForEach-Object {
            if ($_ -match '^([^=]+)=(-?\d+)$') {
                if ($Matches[2] -eq '0') {
                    Write-Host "$($Matches[1]) installed OK - user scope" -ForegroundColor Green
                    $script:installed += $Matches[1]
                } else {
                    Write-Warning "FAILED user-scope ($($Matches[2])): $($Matches[1])"
                    $script:failed += $Matches[1]
                }
            }
        }
    }
    Remove-Item $pkgFile, $result, $done, $helper, (Join-Path $tmp 'wglog-*.txt') -Force -ErrorAction SilentlyContinue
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
$userScopeFailed = @()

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
        if ($code -eq -1978335107) {
            # 0x8A15007D - user-scope portable pkg blocked when elevated; retry unelevated later
            Write-Host "$pkg needs user scope - will retry without elevation..." -ForegroundColor Yellow
            $userScopeFailed += $pkg
        } else {
            Write-Warning "FAILED ($code): $pkg"
            $failed += $pkg
        }
    }
}

# ---------- Unelevated retry for user-scope (portable) packages ----------
if ($userScopeFailed.Count -gt 0) {
    Invoke-UserScopeRetry -Pkgs $userScopeFailed -Wg $winget
}

# ---------- Summary ----------
Write-Host "`n================ SUMMARY ================" -ForegroundColor Cyan
Write-Host "Succeeded ($($installed.Count)): $($installed -join ', ')"
if ($failed.Count -gt 0) {
    Write-Host "Failed ($($failed.Count)): $($failed -join ', ')" -ForegroundColor Red
    throw "$($failed.Count) package(s) failed to install. Review the output above."
}
Write-Host 'All packages installed successfully.' -ForegroundColor Green
