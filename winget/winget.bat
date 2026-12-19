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
set "PKGS=Google.Chrome Microsoft.DotNet.DesktopRuntime.6 Microsoft.DotNet.DesktopRuntime.10 Microsoft.DotNet.DesktopRuntime.9 Microsoft.DotNet.DesktopRuntime.8 Microsoft.VCRedist.2015+.x64 Microsoft.VCRedist.2015+.x86 Microsoft.WindowsTerminal Microsoft.PowerShell VideoLAN.VLC 7zip.7zip voidtools.Everything.Lite aria2.aria2 DucFabulous.UltraViewer FastCopy.FastCopy LocalSend.LocalSend Fastfetch-cli.Fastfetch"

set "OKCOUNT=0"
set "FAILED="
set "USERSCOPE="

for %%P in (%PKGS%) do call :InstallPkg %%P

rem ---------- Unelevated retry for user-scope (portable) packages ----------
if defined USERSCOPE call :RetryUserScope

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

rem ============================================================
rem  Installs one package. %1 = package id.
rem  Uses %errorlevel% on its own line so it expands fresh
rem  (would be stale inside a parenthesized for-body).
rem ============================================================
:InstallPkg
set "P=%~1"
echo.
echo === Installing %P% ===
if defined DRYRUN (
    echo [DRY RUN] "%WINGET%" install --id %P% --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    set /a OKCOUNT+=1
    exit /b 0
)
"%WINGET%" install --id %P% --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
set "RC=%errorlevel%"
if "%RC%"=="0" (
    set /a OKCOUNT+=1
    exit /b 0
)
"%WINGET%" list --id %P% --exact --accept-source-agreements >nul 2>&1
if not errorlevel 1 (
    echo %P% is already installed - OK
    set /a OKCOUNT+=1
    exit /b 0
)
if "%RC%"=="-1978335107" (
    rem 0x8A15007D - user-scope portable pkg blocked when elevated; retry unelevated later
    echo %P% needs user scope - will retry without elevation...
    set "USERSCOPE=%USERSCOPE% %P%"
) else (
    echo FAILED ^(%RC%^) : %P%
    set "FAILED=%FAILED% %P%"
)
exit /b 0

rem ============================================================
rem  Retries packages winget refuses to install elevated
rem  (user-scope portable installs - error 0x8A15007D).
rem  Runs winget as the normal user via a limited-rights
rem  scheduled task, then merges results into the summary.
rem ============================================================
:RetryUserScope
echo.
echo === Retrying user-scope packages without elevation ===

set "PKGFILE=%TEMP%\wg-user-scope-pkgs.txt"
set "RESULT=%TEMP%\wg-user-scope-result.txt"
set "DONE=%TEMP%\wg-user-scope.done"
set "HELPER=%TEMP%\wg-user-scope-retry.ps1"
del /q "%PKGFILE%" "%RESULT%" "%DONE%" "%HELPER%" >nul 2>&1

rem Package list, one per line
> "%PKGFILE%" (
    for %%P in (%USERSCOPE%) do echo %%P
)

rem Non-elevated helper script (scheduled task runs it as the user)
>  "%HELPER%" echo $wg = '%WINGET%'
>> "%HELPER%" echo $pkgs = Get-Content '%PKGFILE%'
>> "%HELPER%" echo $res = '%RESULT%'
>> "%HELPER%" echo $dn = '%DONE%'
>> "%HELPER%" echo foreach ($p in $pkgs) {
>> "%HELPER%" echo   ^& $wg install --id $p --exact --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity *^> "$env:TEMP\wglog-$p.txt"
>> "%HELPER%" echo   "$p=$LASTEXITCODE" ^| Out-File $res -Append -Encoding ascii
>> "%HELPER%" echo }
>> "%HELPER%" echo "done" ^| Out-File $dn -Encoding ascii

for %%I in ("%HELPER%") do set "HS=%%~sI"

schtasks /create /tn "WingetUserScopeRetry" /tr "powershell -NoProfile -ExecutionPolicy Bypass -File %HS%" /sc once /st 00:00 /rl LIMITED /f >nul 2>&1
if errorlevel 1 goto :USG_MANUAL
schtasks /run /tn "WingetUserScopeRetry" >nul 2>&1

set /a WTRY=0
:USG_WAIT
if exist "%DONE%" goto :USG_PARSE
if !WTRY! geq 1200 goto :USG_TIMEOUT
ping -n 2 127.0.0.1 >nul
set /a WTRY+=1
goto :USG_WAIT

:USG_TIMEOUT
echo.
echo WARNING: unelevated retry timed out.
echo Run these manually from a normal ^(non-admin^) terminal:
for %%P in (%USERSCOPE%) do (
    echo   winget install --id %%P --exact --source winget
    set "FAILED=!FAILED! %%P"
)
goto :USG_CLEAN

:USG_PARSE
echo.
echo === Unelevated retry results ===
for /f "usebackq tokens=1,2 delims==" %%A in ("%RESULT%") do (
    if "%%B"=="0" (
        echo %%A installed OK - user scope
        set /a OKCOUNT+=1
    ) else (
        echo FAILED user-scope ^(%%B^) : %%A
        set "FAILED=!FAILED! %%A"
    )
)

:USG_CLEAN
schtasks /delete /tn "WingetUserScopeRetry" /f >nul 2>&1
del /q "%PKGFILE%" "%RESULT%" "%DONE%" "%HELPER%" "%TEMP%\wglog-*.txt" >nul 2>&1
exit /b 0

:USG_MANUAL
echo.
echo WARNING: could not schedule unelevated retry.
echo Run these manually from a normal ^(non-admin^) terminal:
for %%P in (%USERSCOPE%) do (
    echo   winget install --id %%P --exact --source winget
    set "FAILED=!FAILED! %%P"
)
del /q "%PKGFILE%" "%RESULT%" "%DONE%" "%HELPER%" >nul 2>&1
exit /b 0

:PROVISIONFAIL
echo.
echo ERROR: Failed to install winget.
pause
exit /b 1
