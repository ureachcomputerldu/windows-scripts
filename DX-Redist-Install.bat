@echo off
setlocal EnableDelayedExpansion
title DirectX End-User Runtime - Jun 2010 (Silent Installer)

rem ============================================================
rem  DX-Redist-Install.bat
rem  Downloads DirectX Redist Jun 2010 from TechPowerUp mirrors
rem  (closest first) and installs it silently.
rem  Works on Windows 10 and Windows 11. Self-elevates.
rem  Requires ~300 MB free disk space.
rem ============================================================

set "ZIPNAME=DirectX-Redist-Jun-2010.zip"
set "URLS=https://sg1-dl.techpowerup.com/files/3skUnfoEmDk0cG2fkhGi6w/1797445216/DirectX-Redist-Jun-2010.zip https://de1-dl.techpowerup.com/files/VZrieaCOQrY8qTHGgVX88Q/1797445238/DirectX-Redist-Jun-2010.zip https://uk1-dl.techpowerup.com/files/yQ_e8mcYzeV5wa-EVVVTEg/1797445240/DirectX-Redist-Jun-2010.zip https://uk2-dl.techpowerup.com/files/EeZVlN2eNUuqidcyp6Nn1g/1797445243/DirectX-Redist-Jun-2010.zip https://nl1-dl.techpowerup.com/files/hJMvP0ujNi8bcLW7at0B9Q/1797445245/DirectX-Redist-Jun-2010.zip https://us2-dl.techpowerup.com/files/9PaMr-K-Il32hryITsWEtw/1797445253/DirectX-Redist-Jun-2010.zip https://us1-dl.techpowerup.com/files/oq8-ufr8AsUeolDDWXAClQ/1797445256/DirectX-Redist-Jun-2010.zip https://us4-dl.techpowerup.com/files/YjY_vnLh0pFlYZechUAj2w/1797445260/DirectX-Redist-Jun-2010.zip https://us9-dl.techpowerup.com/files/nknzvRxOg3qXHkKSrcGyWw/1797445262/DirectX-Redist-Jun-2010.zip"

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

rem ---------- Download with mirror failover ----------
echo.
echo === Downloading DirectX Redist Jun 2010 ===
for %%U in (%URLS%) do if not defined DL_OK call :TryDownload "%%U"

if not defined DL_OK goto :DL_FAIL
echo.
echo Download OK: %ZIP%
goto :EXTRACT

:DL_FAIL
echo.
echo ERROR: All download mirrors failed.
if exist "%WORK%\lasterr.txt" (
    echo.
    echo --- Last error ---
    type "%WORK%\lasterr.txt"
)
echo.
echo NOTE: TechPowerUp links expire after some time. If this file sat
echo around, get fresh links from techpowerup.com and update URLS above.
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
echo.
echo Trying mirror:
echo   %~1
if exist "%ZIP%" del /q "%ZIP%"

if not exist "%SystemRoot%\System32\curl.exe" goto :DL_BITS
"%SystemRoot%\System32\curl.exe" -sS -f -L --connect-timeout 15 --speed-limit 1024 --speed-time 30 --retry 3 --retry-delay 2 -A "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" -e "https://www.techpowerup.com/" -o "%ZIP%" "%~1" >nul 2>"%WORK%\lasterr.txt"
if not errorlevel 1 goto :DL_DONE

:DL_BITS
powershell -NoProfile -Command "try { Start-BitsTransfer -Source '%~1' -Destination '%ZIP%' -ErrorAction Stop } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }" >nul 2>&1
if not errorlevel 1 goto :DL_DONE

:DL_IWR
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%~1' -OutFile '%ZIP%' -UseBasicParsing -TimeoutSec 120 -MaximumRedirection 5 } catch { $_.Exception.Message | Out-File -FilePath '%WORK%\lasterr.txt' -Encoding ascii; exit 1 }" >nul 2>&1

:DL_DONE

if errorlevel 1 (
    echo   Download failed - trying next mirror...
    exit /b 1
)
call :ValidateZip
if errorlevel 1 (
    echo   Downloaded file is invalid - trying next mirror...
    del /q "%ZIP%" >nul 2>&1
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
