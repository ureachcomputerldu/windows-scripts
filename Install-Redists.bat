@echo off
setlocal EnableDelayedExpansion
title Runtime Bundles Installer - VC++ Runtimes + DirectX

rem ============================================================
rem  Install-Redists.bat
rem  One-click installer for BOTH redistributable bundles:
rem    Phase 1: Visual C++ Runtimes All-in-One (2005-2022, x86+x64)
rem    Phase 2: DirectX End-User Runtime Jun 2010
rem  Downloads sequentially from this repo's GitHub Release,
rem  installs sequentially, verifies, cleans up after each phase.
rem  Per-file download order: aria2c (16 conn, live progress)
rem  -> curl -> BITS -> Invoke-WebRequest.
rem  Works on Windows 10/11 Home/Pro, any version. Self-elevates.
rem  Requires ~500 MB free disk space.
rem  Usage: Install-Redists.bat [-q]    (-q = no pause prompts)
rem ============================================================

set "WORK=%TEMP%\RedistInstallAll"
set "EXTRACT=%WORK%\extracted"
set "NOPAUSE="
if /i "%~1"=="-q" set "NOPAUSE=1"

set "RELEASE=https://github.com/ureachcomputerldu/windows-scripts/releases/download/redist"

rem ---------- Architecture detection ----------
set "IS_X64=0"
if /i "%PROCESSOR_ARCHITECTURE%"=="AMD64" set "IS_X64=1"
if /i "%PROCESSOR_ARCHITEW6432%"=="AMD64" set "IS_X64=1"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "IS_X64=1"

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

rem ---------- Preflight: disk space ----------
powershell -NoProfile -Command "try { $f=(Get-PSDrive -Name $env:SystemDrive.Substring(0,1)).Free; if ($f -and ($f -lt 500MB)) { exit 1 } } catch { }; exit 0" >nul 2>&1
if errorlevel 1 (
    echo.
    echo ERROR: Not enough free disk space - about 500 MB required.
    call :Pause
    exit /b 1
)

set "VC_FAIL="
set "DX_FAIL="
set "REBOOT_NOTE="

rem ============================================================
rem  PHASE 1 - Visual C++ Runtimes
rem ============================================================
echo.
echo ############################################################
echo #  PHASE 1 of 2 - Visual C++ Runtimes (2005-2022)          #
echo ############################################################

set "ZIPNAME=Visual-C-Runtimes-All-in-One-Nov-2026.zip"
set "URL=%RELEASE%/%ZIPNAME%"
set "ZIP=%WORK%\%ZIPNAME%"
set "EXPECT=install_all.bat"

echo.
echo [1/4] Downloading %ZIPNAME% ...
call :DownloadZip
if errorlevel 1 (
    echo.
    echo   [FAIL] Visual C++ download failed - see errors above.
    set "VC_FAIL=1"
    goto :VC_CLEAN
)
echo   Download OK.

echo.
echo [2/4] Extracting ...
call :ExtractZip
if errorlevel 1 (
    echo.
    echo   [FAIL] Visual C++ extraction failed - archive corrupt.
    set "VC_FAIL=1"
    goto :VC_CLEAN
)

echo.
echo [3/4] Installing runtimes - this may take several minutes ...
call :InstallVC
if errorlevel 1 set "VC_FAIL=1"
if defined REBOOT_PENDING set "REBOOT_NOTE=1"

:VC_CLEAN
echo.
echo [4/4] Cleaning up phase 1 files ...
del /q "%ZIP%" >nul 2>&1
if exist "%ZIP%.aria2" del /q "%ZIP%.aria2" >nul 2>&1
if exist "%EXTRACT%" rmdir /s /q "%EXTRACT%" >nul 2>&1

rem ============================================================
rem  PHASE 2 - DirectX End-User Runtime Jun 2010
rem ============================================================
echo.
echo ############################################################
echo #  PHASE 2 of 2 - DirectX End-User Runtime (Jun 2010)      #
echo ############################################################

set "ZIPNAME=DirectX-Redist-Jun-2010.zip"
set "URL=%RELEASE%/%ZIPNAME%"
set "ZIP=%WORK%\%ZIPNAME%"
set "EXPECT=DXSETUP.exe"

echo.
echo [1/4] Downloading %ZIPNAME% ...
call :DownloadZip
if errorlevel 1 (
    echo.
    echo   [FAIL] DirectX download failed - see errors above.
    set "DX_FAIL=1"
    goto :DX_CLEAN
)
echo   Download OK.

echo.
echo [2/4] Extracting ...
call :ExtractZip
if not defined DX_MARKER if exist "%EXTRACT%\*install.bat" set "DX_MARKER=1"
if not defined DX_MARKER if not exist "%EXTRACT%\DXSETUP.exe" (
    echo.
    echo   [FAIL] DirectX extraction failed - expected files missing.
    set "DX_FAIL=1"
    goto :DX_CLEAN
)

echo.
echo [3/4] Installing DirectX components - this may take a few minutes ...
call :InstallDX
if errorlevel 1 set "DX_FAIL=1"
if defined REBOOT_PENDING set "REBOOT_NOTE=1"

:DX_CLEAN
echo.
echo [4/4] Cleaning up phase 2 files ...
del /q "%ZIP%" >nul 2>&1
if exist "%ZIP%.aria2" del /q "%ZIP%.aria2" >nul 2>&1
if exist "%EXTRACT%" rmdir /s /q "%EXTRACT%" >nul 2>&1

rem ============================================================
rem  FINAL SUMMARY
rem ============================================================
echo.
echo ############################################################
echo #                    FINAL SUMMARY                         #
echo ############################################################

call :VerifyVC
call :VerifyDX

if defined VC_FAIL (echo   Visual C++ Runtimes : FAILED) else (echo   Visual C++ Runtimes : OK)
if defined DX_FAIL (echo   DirectX Jun 2010       : FAILED) else (echo   DirectX Jun 2010       : OK)

if defined REBOOT_NOTE (
    echo.
    echo NOTE: A REBOOT is required to complete installation.
)

echo ############################################################

if defined VC_FAIL set "ANYFAIL=1"
if defined DX_FAIL set "ANYFAIL=1"
if defined ANYFAIL (
    echo.
    echo One or more phases failed - see output above.
    call :Pause
    exit /b 1
)

rmdir /q "%WORK%" >nul 2>&1
echo.
echo All runtimes installed successfully.
call :Pause
exit /b 0

rem ============================================================
rem  SUBROUTINES
rem ============================================================

:Pause
if defined NOPAUSE exit /b 0
pause
exit /b 0

rem ---------- Download: aria2c -> curl -> BITS -> IWR ----------
:DownloadZip
if exist "%ZIP%" del /q "%ZIP%"
if exist "%ZIP%.aria2" del /q "%ZIP%.aria2"

rem --- aria2c: 16 connections, resume, live progress ---
set "ARIA2="
where aria2c.exe >nul 2>&1 && set "ARIA2=aria2c.exe"
if not defined ARIA2 if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\aria2c.exe" set "ARIA2=%LOCALAPPDATA%\Microsoft\WinGet\Links\aria2c.exe"
if defined ARIA2 (
    echo   Trying aria2c - 16 connections...
    "!ARIA2!" -x16 -s16 -k1M -c --file-allocation=none --summary-interval=10 --console-log-level=warn --max-tries=3 --retry-wait=2 --connect-timeout=15 --timeout=60 --lowest-speed-limit=1K -d "%WORK%" -o "%ZIPNAME%" "%URL%"
    if not errorlevel 1 goto :DL_VALIDATE
    echo   aria2c failed - falling back...
)

rem --- curl: built into Windows 10 1803+, live progress meter ---
if exist "%SystemRoot%\System32\curl.exe" (
    echo   Trying curl...
    "%SystemRoot%\System32\curl.exe" -f -L --connect-timeout 15 --speed-limit 1024 --speed-time 30 --retry 3 --retry-delay 2 -o "%ZIP%" "%URL%"
    if not errorlevel 1 goto :DL_VALIDATE
)

rem --- BITS: shows transfer percentage ---
echo   Trying BITS...
powershell -NoProfile -Command "try { Start-BitsTransfer -Source '%URL%' -Destination '%ZIP%' -ErrorAction Stop } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }"
if not errorlevel 1 goto :DL_VALIDATE

rem --- Invoke-WebRequest: slowest, no progress display ---
echo   Trying Invoke-WebRequest - this is the slowest method, please wait...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%URL%' -OutFile '%ZIP%' -UseBasicParsing -TimeoutSec 600 -MaximumRedirection 5 } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }" >nul 2>&1
if not errorlevel 1 goto :DL_VALIDATE

echo   All download methods failed.
if exist "%WORK%\lasterr.txt" (
    echo.
    echo --- Last error ---
    type "%WORK%\lasterr.txt"
)
echo NOTE: Check your internet connection. If you are behind a
echo proxy/firewall, allow github.com and *.githubusercontent.com.
exit /b 1

:DL_VALIDATE
call :ValidateZip
if errorlevel 1 (
    echo   Downloaded file failed validation - corrupt or incomplete.
    del /q "%ZIP%" >nul 2>&1
    if exist "%ZIP%.aria2" del /q "%ZIP%.aria2" >nul 2>&1
    exit /b 1
)
exit /b 0

:ValidateZip
if not exist "%ZIP%" exit /b 1
for %%F in ("%ZIP%") do set "ZSIZE=%%~zF"
if %ZSIZE% LSS 50000000 exit /b 1
powershell -NoProfile -Command "try { Add-Type -AssemblyName System.IO.Compression.FileSystem; $z=[IO.Compression.ZipFile]::OpenRead('%ZIP%'); if ($z.Entries.Count -lt 10) { $z.Dispose(); exit 1 }; $z.Dispose(); exit 0 } catch { exit 1 }" >nul 2>&1
exit /b %errorlevel%

rem ---------- Extract + marker check ----------
:ExtractZip
if exist "%EXTRACT%" rmdir /s /q "%EXTRACT%"
mkdir "%EXTRACT%"

tar -xf "%ZIP%" -C "%EXTRACT%" >nul 2>&1
if errorlevel 1 (
    echo   tar failed - trying PowerShell Expand-Archive...
    powershell -NoProfile -Command "Expand-Archive -LiteralPath '%ZIP%' -DestinationPath '%EXTRACT%' -Force" >nul 2>&1
)
if errorlevel 1 exit /b 1

rem Marker check: EXPECT file, or any *install.bat for DirectX
if exist "%EXTRACT%\%EXPECT%" exit /b 0
set "DX_MARKER="
for %%F in ("%EXTRACT%\*install.bat") do if exist "%%F" set "DX_MARKER=1"
if defined DX_MARKER exit /b 0
exit /b 1

rem ---------- Phase 1 install: Visual C++ runtimes ----------
:InstallVC
set "OK=0"
set "FAILED="
set "RAN=0"

call :InstallOne "vcredist2005_x86.exe" "/q" "x86"
call :InstallOne "vcredist2005_x64.exe" "/q" "x64"
call :InstallOne "vcredist2008_x86.exe" "/q" "x86"
call :InstallOne "vcredist2008_x64.exe" "/q" "x64"
call :InstallOne "vcredist2010_x86.exe" "/quiet /norestart" "x86"
call :InstallOne "vcredist2010_x64.exe" "/quiet /norestart" "x64"
call :InstallOne "vcredist2012_x86.exe" "/quiet /norestart" "x86"
call :InstallOne "vcredist2012_x64.exe" "/quiet /norestart" "x64"
call :InstallOne "vcredist2013_x86.exe" "/quiet /norestart" "x86"
call :InstallOne "vcredist2013_x64.exe" "/quiet /norestart" "x64"
call :InstallOne "vcredist_v14.x86.exe" "/quiet /norestart" "x86"
call :InstallOne "vcredist_v14.x64.exe" "/quiet /norestart" "x64"

rem Fallback: package's own installer if nothing ran
rem NOTE: install_all.bat ends with bare 'exit' - must run in child cmd
if %RAN%==0 (
    echo   No runtime executables found - trying install_all.bat...
    cmd /c ""%EXTRACT%\install_all.bat""
    if not errorlevel 1 (
        set "OK=1"
        set "RAN=1"
    )
)

echo.
echo   --- VC++ summary: !OK! succeeded ---
if defined FAILED echo   --- VC++ failures:!FAILED! ---
if defined FAILED (
    echo !FAILED! | findstr /i "2005" >nul
    if not errorlevel 1 (
        echo   NOTE: vcredist2005 failing is a known Windows 11 24H2
        echo   issue. Reboot and retry, or run install_all.bat manually.
    )
)
if "%RAN%"=="0" exit /b 1
if defined FAILED exit /b 1
exit /b 0

:InstallOne
rem %1 = exe name, %2 = switches, %3 = arch (x86/x64)
if /i "%~3"=="x64" if not "%IS_X64%"=="1" exit /b 0
set "EXE=%EXTRACT%\%~1"
if not exist "%EXE%" (
    echo     SKIP %~1 - file not found
    exit /b 0
)
set /a RAN+=1
echo     Installing %~1 %~2
"%EXE%" %~2 >nul 2>&1
set "RC=!errorlevel!"
if "!RC!"=="0" goto :IOK
if "!RC!"=="1638" goto :IOK
if "!RC!"=="3010" (
    set "REBOOT_PENDING=1"
    goto :IOK
)
echo     FAILED %~1 exit=!RC!
set "FAILED=!FAILED! %~1"
goto :IOEND
:IOK
set /a OK+=1
:IOEND
exit /b 0

rem ---------- Phase 2 install: DirectX ----------
:InstallDX
set "INSTALLED="

rem DXSETUP exit codes: 0 = success, 3010 = success + reboot required
if exist "%EXTRACT%\DXSETUP.exe" (
    "%EXTRACT%\DXSETUP.exe" /silent
    set "DXRC=!errorlevel!"
    if "!DXRC!"=="0" set "INSTALLED=1"
    if "!DXRC!"=="3010" (
        set "INSTALLED=1"
        set "REBOOT_PENDING=1"
    )
)
if not defined INSTALLED (
    set "IBAT="
    for %%F in ("%EXTRACT%\*install.bat") do if not defined IBAT if exist "%%F" set "IBAT=%%F"
    if defined IBAT (
        call "%IBAT%"
        set "IBRC=!errorlevel!"
        if "!IBRC!"=="0" set "INSTALLED=1"
        if "!IBRC!"=="3010" (
            set "INSTALLED=1"
            set "REBOOT_PENDING=1"
        )
    )
)

if not defined INSTALLED (
    echo.
    echo   [FAIL] DirectX setup failed - extracted files removed on cleanup.
    exit /b 1
)
exit /b 0

rem ---------- Verification ----------
:VerifyVC
set "VC_OK="
if exist "%SystemRoot%\System32\vcruntime140.dll" set "VC_OK=1"
if exist "%SystemRoot%\SysWOW64\vcruntime140.dll" set "VC_OK=1"
if defined VC_OK echo   [verify] vcruntime140.dll found.
if not defined VC_OK echo   [verify] vcruntime140.dll NOT found - reboot may be required.
exit /b 0

:VerifyDX
set "DX_OK="
if exist "%SystemRoot%\System32\d3dx9_43.dll" set "DX_OK=1"
if exist "%SystemRoot%\SysWOW64\d3dx9_43.dll" set "DX_OK=1"
if defined DX_OK echo   [verify] d3dx9_43.dll found.
if not defined DX_OK echo   [verify] d3dx9_43.dll NOT found - reboot likely required.
exit /b 0
