@echo off
setlocal EnableDelayedExpansion
title winget - Install Apps
cd /d "%~dp0"

rem -dryrun : preview only, no admin needed, installs nothing
if /i "%~1"=="-dryrun" set "DRYRUN=1"

rem ============================================================
rem  winget.bat - Installs winget (if missing) and a set of apps
rem  Works on Windows 10 and Windows 11. Self-elevates.
rem ============================================================

rem ---------- Self-elevate ----------
net session >nul 2>&1
if not errorlevel 1 goto :ELEVATED
if defined DRYRUN goto :ELEVATED
echo Requesting administrator privileges...
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
exit /b
:ELEVATED

rem ---------- Locate winget ----------
set "WINGET="
where winget.exe >nul 2>&1 && set "WINGET=winget.exe"
if not defined WINGET (
    if exist "%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe" set "WINGET=%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe"
)

rem ---------- Install winget if missing ----------
if defined DRYRUN set "WINGET=winget.exe" & goto :WINGET_LOCATED
if defined WINGET goto :WINGET_LOCATED
echo winget not found - installing Windows Package Manager...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; $t=Join-Path $env:TEMP ([guid]::NewGuid().ToString()); New-Item -ItemType Directory -Path $t | Out-Null; try { Invoke-WebRequest -Uri 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle' -OutFile (Join-Path $t 'AppInstaller.msixbundle'); Invoke-WebRequest -Uri 'https://github.com/microsoft/winget-cli/releases/download/v1.30.320/e53e159d00e04f729cc2180cffd1c02e_License1.xml' -OutFile (Join-Path $t 'License.xml'); Add-AppxProvisionedPackage -Online -PackagePath (Join-Path $t 'AppInstaller.msixbundle') -LicensePath (Join-Path $t 'License.xml') | Out-Null; try { Add-AppxPackage -Path (Join-Path $t 'AppInstaller.msixbundle') -ErrorAction Stop } catch { } } finally { Remove-Item -Path $t -Recurse -Force -ErrorAction SilentlyContinue }"
if errorlevel 1 goto :PROVISIONFAIL
:WINGET_LOCATED

rem ---------- Wait for winget to register (up to ~2 min) ----------
if defined DRYRUN goto :WINGETREADY
set /a TRIES=0
:WAITWINGET
if defined WINGET goto :WINGETREADY
if !TRIES! geq 24 goto :WINGETFAIL
ping -n 6 127.0.0.1 >nul
set /a TRIES+=1
where winget.exe >nul 2>&1 && set "WINGET=winget.exe"
if not defined WINGET if exist "%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe" set "WINGET=%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe"
goto :WAITWINGET

:WINGETFAIL
echo.
echo ERROR: winget.exe was provisioned but is not available yet.
echo Sign out and back in, then run this script again.
pause
exit /b 1

:WINGETREADY
echo.
echo Using winget: !WINGET!

rem ---------- Package list ----------
set "PKGS=Google.Chrome Microsoft.DotNet.DesktopRuntime.6 Microsoft.DotNet.DesktopRuntime.10 Microsoft.DotNet.DesktopRuntime.9 Microsoft.DotNet.DesktopRuntime.8 Microsoft.VCRedist.2015+.x64 Microsoft.VCRedist.2015+.x86 Microsoft.WindowsTerminal Microsoft.PowerShell VideoLAN.VLC 7zip.7zip voidtools.Everything.Lite aria2.aria2 DucFabulous.UltraViewer Gyan.FFmpeg FastCopy.FastCopy LocalSend.LocalSend"

set "OKCOUNT=0"
set "FAILED="

for %%P in (%PKGS%) do (
    echo.
    echo === Installing %%P ===
    if defined DRYRUN (
        echo [DRY RUN] "%WINGET%" install --id %%P --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
        set /a OKCOUNT+=1
    ) else (
    "%WINGET%" install --id %%P --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    set "RC=!errorlevel!"
    if "!RC!"=="0" (
        set /a OKCOUNT+=1
    ) else (
        "%WINGET%" list --id %%P --exact --accept-source-agreements >nul 2>&1
        if !errorlevel! equ 0 (
            echo %%P is already installed - OK
            set /a OKCOUNT+=1
        ) else (
            echo FAILED ^(!RC!^) : %%P
            set "FAILED=!FAILED! %%P"
        )
    )
    )
)

rem ---------- Summary ----------
echo.
echo ============ SUMMARY ============
echo Succeeded: !OKCOUNT!
if defined FAILED (
    echo Failed:!FAILED!
    echo.
    echo One or more packages failed. Review the output above.
    pause
    exit /b 1
)
echo All packages installed successfully.
pause
exit /b 0

:PROVISIONFAIL
echo.
echo ERROR: Failed to install winget.
pause
exit /b 1
