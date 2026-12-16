@echo off
setlocal EnableDelayedExpansion
title Visual C++ Runtimes All-in-One - Silent Installer

rem ============================================================
rem  VCRedist-Install.bat
rem  Downloads Visual C++ Runtimes All-in-One (Nov 2026) from
rem  TechPowerUp mirrors (closest first) and installs silently.
rem  Works on Windows 10 and Windows 11. Self-elevates.
rem  Requires ~400 MB free disk space.
rem  Usage: VCRedist-Install.bat [-q]    (-q = no pause prompts)
rem ============================================================

set "ZIPNAME=Visual-C-Runtimes-All-in-One-Nov-2026.zip"
set "URLS=https://sg1-dl.techpowerup.com/files/Olh48AMt7wG0vRdANB_jyg/1797446485/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://nl1-dl.techpowerup.com/files/u5qzuvXZve_wR1-eH1MvRQ/1797446652/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://uk1-dl.techpowerup.com/files/aqi8osz8-9i-UvESVR5p6A/1797446654/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://uk3-dl.techpowerup.com/files/wpkYIW9xegcKEaBddk_-9Q/1797446656/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://de1-dl.techpowerup.com/files/hJ9nXRqVInp4Qk-u-3OfbA/1797446658/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://uk2-dl.techpowerup.com/files/sIaVd-TQgXYIDQ9-Z5QY4w/1797446661/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://us7-dl.techpowerup.com/files/0Fa32PwmU2nE4vln9mKAUg/1797446665/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://us6-dl.techpowerup.com/files/JUMuEOP25JuLuArFH2FbPA/1797446669/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://us2-dl.techpowerup.com/files/pHulob4PG6AwQhH6GQrB7A/1797446673/Visual-C-Runtimes-All-in-One-Nov-2026.zip https://us4-dl.techpowerup.com/files/juA07egkMGYxfyugpS8qyA/1797446676/Visual-C-Runtimes-All-in-One-Nov-2026.zip"

set "WORK=%TEMP%\VCRedistInstall"
set "ZIP=%WORK%\%ZIPNAME%"
set "EXTRACT=%WORK%\extracted"
set "DL_OK="
set "NOPAUSE="
if /i "%~1"=="-q" set "NOPAUSE=1"

rem ---------- Architecture detection (same logic as install_all.bat) ----------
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
echo === Downloading Visual C++ Runtimes All-in-One ===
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

if not exist "%EXTRACT%\install_all.bat" goto :EXTRACT_FAIL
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
echo === Installing Visual C++ Runtimes - this may take several minutes ===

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

rem ---------- Fallback: package's own installer if nothing ran ----------
rem NOTE: install_all.bat ends with bare 'exit' - must run in child cmd
if %RAN%==0 (
    echo No runtime executables found - trying install_all.bat...
    cmd /c ""%EXTRACT%\install_all.bat""
    if not errorlevel 1 (
        set "OK=1"
        set "RAN=1"
    )
)

rem ---------- Summary ----------
echo.
echo ============ INSTALL SUMMARY ============
echo Succeeded: !OK!   Failed: !FAILED!
if defined FAILED (
    echo.
    echo WARNING: Some runtimes failed - see output above.
    echo !FAILED! | findstr /i "2005" >nul
    if not errorlevel 1 (
        echo   NOTE: vcredist2005 failing is a known Windows 11 24H2
        echo   issue. Reboot and retry, or run install_all.bat manually.
    )
    call :Pause
    exit /b 1
)
if "%RAN%"=="0" (
    echo.
    echo WARNING: No runtimes were installed by the custom installer.
    call :Pause
    exit /b 1
)

rem ---------- Cleanup ----------
del /q "%ZIP%" >nul 2>&1
rmdir /s /q "%EXTRACT%" >nul 2>&1
rmdir /q "%WORK%" >nul 2>&1

rem ---------- Verify ----------
set "VERIFIED="
if exist "%SystemRoot%\System32\vcruntime140.dll" set "VERIFIED=1"
if exist "%SystemRoot%\SysWOW64\vcruntime140.dll" set "VERIFIED=1"

echo.
echo ============================================================
if defined VERIFIED (
    echo  Visual C++ Runtimes installed - VERIFIED.
) else (
    echo  Installers reported success but vcruntime140.dll was
    echo  not found. A REBOOT may be required - check afterwards.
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

:InstallOne
rem %1 = exe name, %2 = switches, %3 = arch (x86/x64)
if /i "%~3"=="x64" if not "%IS_X64%"=="1" exit /b 0
set "EXE=%EXTRACT%\%~1"
if not exist "%EXE%" (
    echo   SKIP %~1 - file not found
    exit /b 0
)
set /a RAN+=1
echo   Installing %~1 %~2
"%EXE%" %~2 >nul 2>&1
set "RC=!errorlevel!"
if "!RC!"=="0" goto :IOK
if "!RC!"=="1638" goto :IOK
if "!RC!"=="3010" goto :IOK
echo   FAILED %~1 exit=!RC!
set "FAILED=!FAILED! %~1"
goto :IOEND
:IOK
set /a OK+=1
:IOEND
exit /b 0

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
