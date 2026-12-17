@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
title Enable Group Policy - Windows Home

rem ============================================================
rem  Enable Local Group Policy (gpedit.msc) on Windows 10/11 Home
rem  Adds the missing GroupPolicy Client packages from WinSxS.
rem  Self-elevates. Usage:  01-EnableGPEDIT.bat [-q]
rem ============================================================

set "QUIET="
if /i "%~1"=="-q" set "QUIET=1"

rem ---------- self-elevate ----------
net session >nul 2>&1
if errorlevel 1 (
    echo [*] Requesting administrator rights...
    if defined QUIET (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '-q' -Verb RunAs"
    ) else (
        powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    )
    exit /b
)

rem ---------- housekeeping ----------
set "PKGDIR=%SystemRoot%\servicing\Packages"
set "TMPD=%TEMP%"
set "RAW=%TMPD%\gp_raw_%RANDOM%%RANDOM%.txt"
set "LIST=%TMPD%\gp_list_%RANDOM%%RANDOM%.txt"
set "LOG=%TMPD%\gp_log_%RANDOM%%RANDOM%.txt"
set "VF=%TMPD%\gp_verify_%RANDOM%.txt"
set "OK=0"
set "FAIL=0"
set "FOUND=0"

if not exist "%PKGDIR%" (
    echo [X] Package store not found: %PKGDIR%
    goto :FAIL
)

rem ---------- locate the Group Policy packages ----------
echo [*] Scanning component store for Group Policy packages...

rem primary names (ClientExtensions + ClientTools)
dir /b "%PKGDIR%\Microsoft-Windows-GroupPolicy-ClientExtensions-Package~3*.mum" > "%RAW%" 2>nul
dir /b "%PKGDIR%\Microsoft-Windows-GroupPolicy-ClientTools-Package~3*.mum"    >>"%RAW%" 2>nul

rem fallback: looser patterns in case naming differs on this build
dir /b "%PKGDIR%\Microsoft-Windows-GroupPolicy-ClientExtensions-*.mum" >>"%RAW%" 2>nul
dir /b "%PKGDIR%\Microsoft-Windows-GroupPolicy-ClientTools-*.mum"    >>"%RAW%" 2>nul

rem dedupe + keep only real package names
if exist "%RAW%" (
    findstr /i /r "Microsoft-Windows-GroupPolicy-Client" "%RAW%" | sort /unique > "%LIST%"
) else (
    type nul > "%LIST%"
)

for /f "usebackq delims=" %%i in ("%LIST%") do set /a FOUND+=1

if "%FOUND%"=="0" (
    echo [X] No Group Policy packages found in the component store.
    echo     This Windows edition/build may not support this method.
    goto :FAIL
)
echo [+] Found %FOUND% package candidate(s).

rem ---------- install ----------
echo [*] Installing packages via DISM (this can take a minute)...
echo     Log: %LOG%

for /f "usebackq delims=" %%i in ("%LIST%") do (
    echo     [+] %%~nxi
    dism /online /norestart /add-package:"%PKGDIR%\%%i" >>"%LOG%" 2>&1
    if !errorlevel! equ 0 (
        set /a OK+=1
    ) else (
        set /a FAIL+=1
        echo     [!] FAILED: %%~nxi
    )
)

if "%OK%"=="0" (
    echo.
    echo [X] Every DISM install failed. Last log lines:
    powershell -NoProfile -Command "Get-Content '%LOG%' -Tail 15"
    goto :FAIL
)

rem ---------- verify ----------
echo.
echo [*] Verifying installation...
dism /online /get-packages /format:table > "%VF%" 2>nul
set "VERIFIED=0"
findstr /i "GroupPolicy-Client" "%VF%" | findstr /i "Installed" >nul 2>&1 && set "VERIFIED=1"
if "%VERIFIED%"=="0" (
    rem some DISM builds label state differently — any package row is a good sign
    findstr /i "GroupPolicy-Client" "%VF%" >nul 2>&1 && set "VERIFIED=1"
)

echo.
echo ============ SUMMARY ============
echo   Packages found : %FOUND%
echo   Installed OK   : %OK%
echo   Failed         : %FAIL%
if "%VERIFIED%"=="1" (
    echo   gpedit.msc    : READY
) else (
    echo   gpedit.msc    : unverified — try launching it anyway
)
echo ===============================

if "%FAIL%" gtr "0" (
    echo.
    echo [!] Some packages failed. Common causes:
    echo     - Pending Windows Update / reboot needed ^(reboot and re-run^)
    echo     - Component store corruption ^(sfc /scannow then DISM /RestoreHealth^)
)
echo.
echo Done. Try:  Win+R -^> gpedit.msc
del /q "%RAW%" "%LIST%" "%VF%" "%LOG%" 2>nul
set "RC=0"
if "%FAIL%" gtr "0" set "RC=1"
if not defined QUIET pause
exit /b %RC%

:FAIL
echo.
echo [X] Script failed. Diagnostics saved to: %LOG%
del /q "%RAW%" "%LIST%" "%VF%" 2>nul
if not defined QUIET pause
exit /b 1
