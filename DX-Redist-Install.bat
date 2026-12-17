@echo off
setlocal EnableDelayedExpansion
title DirectX End-User Runtime - Jun 2010 (Silent Installer)

rem ============================================================
rem  DX-Redist-Install.bat
rem  Downloads DirectX Redist Jun 2010 from this repo's GitHub
rem  Release and installs it silently.
rem  Prefers aria2c (multi-connection) when installed;
rem  falls back to curl, BITS, then Invoke-WebRequest.
rem  Works on Windows 10 and Windows 11. Self-elevates.
rem  Requires ~300 MB free disk space.
rem ============================================================

set "ZIPNAME=DirectX-Redist-Jun-2010.zip"
set "BASE=https://github.com/ureachcomputerldu/windows-scripts/releases/download/redist"
set "URL=%BASE%/%ZIPNAME%"

set "WORK=%TEMP%\DXRedistInstall"
set "ZIP=%WORK%\%ZIPNAME%"
set "EXTRACT=%WORK%\extracted"
set "DL_OK="
set "NOPAUSE="
if /i "%~1"=="-q" set "NOPAUSE=1"

rem ---------- Self-elevate ----------
net session >nul 2>&1
if not errorlevel 1 goto :ELEVATED
if /i "%~1"=="-q" (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '-q' -Verb RunAs"
) else (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
)
exit /b
:ELEVATED

if not exist "%WORK%" mkdir "%WORK%"

rem ---------- Preflight: disk space (~400 MB needed) ----------
powershell -NoProfile -Command "try { $f=(Get-PSDrive -Name $env:SystemDrive.Substring(0,1)).Free; if ($f -and ($f -lt 400MB)) { exit 1 } } catch { }; exit 0" >nul 2>&1
if errorlevel 1 (
    echo.
    echo ERROR: Not enough free disk space - about 400 MB required.
    call :Pause
    exit /b 1
)

rem ---------- Download (aria2c -> curl -> BITS -> IWR) ----------
echo.
echo === Downloading DirectX Redist Jun 2010 ===
echo   Source: github.com/ureachcomputerldu/windows-scripts/releases
call :TryDownload "%URL%"

if not defined DL_OK goto :DL_FAIL
echo.
echo Download OK: %ZIP%
goto :EXTRACT

:DL_FAIL
echo.
echo ERROR: Download failed with every available method.
if exist "%WORK%\lasterr.txt" (
    echo.
    echo --- Last error ---
    type "%WORK%\lasterr.txt"
)
if exist "%WORK%\aria2.log" (
    echo.
    echo --- aria2c log (tail) ---
    powershell -NoProfile -Command "Get-Content '%WORK%\aria2.log' -Tail 8"
)
echo.
echo NOTE: Check your internet connection. If you are behind a
echo proxy/firewall, allow github.com and *.githubusercontent.com.
call :Pause
exit /b 1

rem ---------- Extract ----------
:EXTRACT
echo.
echo === Extracting ===
if exist "%EXTRACT%" rmdir /s /q "%EXTRACT%"
mkdir "%EXTRACT%"

tar -xf "%ZIP%" -C "%EXTRACT%" >nul 2>&1
if errorlevel 1 (
    echo tar failed - trying PowerShell Expand-Archive...
    powershell -NoProfile -Command "Expand-Archive -LiteralPath '%ZIP%' -DestinationPath '%EXTRACT%' -Force" >nul 2>&1
)
if errorlevel 1 goto :EXTRACT_FAIL

if not exist "%EXTRACT%\DXSETUP.exe" if not exist "%EXTRACT%\*install.bat" goto :EXTRACT_FAIL
goto :INSTALL

:EXTRACT_FAIL
echo.
echo ERROR: Extraction failed or archive is incomplete.
echo The downloaded file was kept at:
echo   %ZIP%
call :Pause
exit /b 1

rem ---------- Install ----------
:INSTALL
echo.
echo === Installing DirectX components - this may take a few minutes ===
set "INSTALLED="

rem DXSETUP exit codes: 0 = success, 3010 = success + reboot required
if exist "%EXTRACT%\DXSETUP.exe" (
    "%EXTRACT%\DXSETUP.exe" /silent
    set "DXRC=!errorlevel!"
    if "!DXRC!"=="0" set "INSTALLED=1"
    if "!DXRC!"=="3010" set "INSTALLED=1"
)
if not defined INSTALLED (
    set "IBAT="
    for %%F in ("%EXTRACT%\*install.bat") do if not defined IBAT if exist "%%F" set "IBAT=%%F"
    if defined IBAT (
        call "%IBAT%"
        set "IBRC=!errorlevel!"
        if "!IBRC!"=="0" set "INSTALLED=1"
        if "!IBRC!"=="3010" set "INSTALLED=1"
    )
)

if not defined INSTALLED (
    echo.
    echo ERROR: DirectX setup failed.
    echo Files kept for inspection at:
    echo   %EXTRACT%
    call :Pause
    exit /b 1
)

rem ---------- Cleanup ----------
del /q "%ZIP%" >nul 2>&1
rmdir /s /q "%EXTRACT%" >nul 2>&1
rmdir /q "%WORK%" >nul 2>&1

rem ---------- Verify ----------
set "VERIFIED="
if exist "%SystemRoot%\System32\d3dx9_43.dll" set "VERIFIED=1"
if exist "%SystemRoot%\SysWOW64\d3dx9_43.dll" set "VERIFIED=1"

echo.
echo ============================================================
if defined VERIFIED (
    echo  DirectX End-User Runtime Jun 2010 installed - VERIFIED.
) else (
    echo  Setup reported success but d3dx9_43.dll was not found.
    echo  A REBOOT is likely required - check again after restarting.
)
echo ============================================================
call :Pause
exit /b 0

:Pause
if defined NOPAUSE exit /b 0
pause
exit /b 0

rem ============================================================
rem  SUBROUTINES
rem ============================================================

:TryDownload
rem %1 = URL. Tries each download method in order; first valid zip wins.
if exist "%ZIP%" del /q "%ZIP%"
if exist "%ZIP%.aria2" del /q "%ZIP%.aria2"

rem --- Method 1: aria2c - 16 connections, resume, fastest when installed ---
set "ARIA2="
where aria2c.exe >nul 2>&1 && set "ARIA2=aria2c.exe"
if not defined ARIA2 if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\aria2c.exe" set "ARIA2=%LOCALAPPDATA%\Microsoft\WinGet\Links\aria2c.exe"
if defined ARIA2 (
    echo   Trying aria2c - 16 connections...
    "!ARIA2!" -x16 -s16 -k1M -c --file-allocation=none --summary-interval=0 --max-tries=3 --retry-wait=2 --connect-timeout=15 --timeout=60 -d "%WORK%" -o "%ZIPNAME%" "%~1" >"%WORK%\aria2.log" 2>&1
    if not errorlevel 1 goto :DL_VALIDATE
    echo   aria2c failed - falling back...
)

rem --- Method 2: curl (built into Windows 10 1803+) ---
if exist "%SystemRoot%\System32\curl.exe" (
    echo   Trying curl...
    "%SystemRoot%\System32\curl.exe" -sS -f -L --connect-timeout 15 --speed-limit 1024 --speed-time 30 --retry 3 --retry-delay 2 -o "%ZIP%" "%~1" >nul 2>"%WORK%\lasterr.txt"
    if not errorlevel 1 goto :DL_VALIDATE
)

rem --- Method 3: BITS ---
echo   Trying BITS...
powershell -NoProfile -Command "try { Start-BitsTransfer -Source '%~1' -Destination '%ZIP%' -ErrorAction Stop } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }" >nul 2>&1
if not errorlevel 1 goto :DL_VALIDATE

rem --- Method 4: Invoke-WebRequest (slow but works nearly everywhere) ---
echo   Trying Invoke-WebRequest...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%~1' -OutFile '%ZIP%' -UseBasicParsing -TimeoutSec 600 -MaximumRedirection 5 } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }" >nul 2>&1
if not errorlevel 1 goto :DL_VALIDATE

echo   All download methods failed.
exit /b 1

:DL_VALIDATE
call :ValidateZip
if errorlevel 1 (
    echo   Downloaded file failed validation - corrupt or incomplete.
    del /q "%ZIP%" >nul 2>&1
    del /q "%ZIP%.aria2" >nul 2>&1
    exit /b 1
)
set "DL_OK=1"
echo   Download complete.
exit /b 0

:ValidateZip
if not exist "%ZIP%" exit /b 1
for %%F in ("%ZIP%") do set "ZSIZE=%%~zF"
if %ZSIZE% LSS 50000000 exit /b 1
powershell -NoProfile -Command "try { Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[IO.Compression.ZipFile]::OpenRead('%ZIP%'); if ($z.Entries.Count -lt 10) { $z.Dispose(); exit 1 }; $z.Dispose(); exit 0 } catch { exit 1 }" >nul 2>&1
exit /b %errorlevel%
