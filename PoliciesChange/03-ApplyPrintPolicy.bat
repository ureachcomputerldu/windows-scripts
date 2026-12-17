@echo off
setlocal EnableDelayedExpansion
title Apply Print/RPC Policy - Windows 10/11

rem ============================================================
rem  Applies local equivalents of the multi-branch print GPO:
rem   1. SMB signing "always" disabled (client + server)
rem   2. Print RPC outbound -> named pipes, auth=Default
rem   3. Print RPC inbound -> named pipes + TCP, Negotiate
rem   4. Spooler accepts client connections + printer browsing
rem   5. Insecure guest logons + guest-logon auditing (24H2+)
rem   6. Function Discovery services -> Automatic + started
rem  Self-elevates. Usage:  03-ApplyPrintPolicy.bat [-q]
rem ============================================================

set "QUIET="
if /i "%~1"=="-q" set "QUIET=1"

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

set "OK=0"
set "FAIL=0"
set "SVC=0"

echo.
echo  Applying print/RPC policy settings...
echo.

rem ---------- helper: reg add, count result ----------
rem (inline calls below; !errorlevel! checked per call)

rem ============ 1. SMB signing "always" -> Disabled ============
echo  [1/6] SMB signing (always) -^> Disabled

reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] client signing failed)

reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v RequireSecuritySignature /t REG_DWORD /d 0 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] server signing failed)

rem ============ 2+3. Print RPC policies ============
echo  [2/6] Print RPC -^> named pipes out, pipes+TCP in

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v RpcUseNamedPipeProtocol /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] RpcUseNamedPipeProtocol failed)

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v RpcAuthentication /t REG_DWORD /d 0 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] RpcAuthentication failed)

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v RpcProtocols /t REG_DWORD /d 7 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] RpcProtocols failed)

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v ForceKerberosForRpc /t REG_DWORD /d 0 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] ForceKerberosForRpc failed)

rem ============ 4. Spooler accepts client connections ============
echo  [3/6] Spooler accepts client connections

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers" /v RegisterSpoolerRemoteRpcEndPoint /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] RegisterSpoolerRemoteRpcEndPoint failed)

rem printer browsing: announce shared printers to browse masters
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers" /v ServerThread /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] ServerThread failed)

rem spooler must restart for this setting
net stop spooler >nul 2>&1
net start spooler >nul 2>&1
if !errorlevel! equ 0 (echo     [+] Print Spooler restarted) else (echo     [!] Spooler restart failed - reboot may be needed)

rem ============ 5. Insecure guest logons + auditing ============
echo  [4/6] Insecure guest logons + auditing

reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v AllowInsecureGuestAuth /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] AllowInsecureGuestAuth failed)

rem policy-overlay copy so gpedit.msc shows the setting as configured
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\LanmanWorkstation" /v AllowInsecureGuestAuth /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] AllowInsecureGuestAuth policy key failed)

reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\LanmanWorkstation" /v AuditInsecureGuestLogon /t REG_DWORD /d 1 /f >nul 2>&1
if !errorlevel! equ 0 (set /a OK+=1) else (set /a FAIL+=1 & echo     [!] AuditInsecureGuestLogon failed ^(ignored pre-24H2^))

rem ============ 6. Function Discovery services ============
echo  [5/6] Function Discovery services -^> Automatic

for %%S in (FDResPub fdPHost SSDPSRV upnphost) do (
    sc config %%S start= auto >nul 2>&1
    if !errorlevel! equ 0 (
        net start %%S >nul 2>&1
        set /a SVC+=1
        echo     [+] %%S auto+started
    ) else (
        echo     [-] %%S not present or failed - skipped
    )
)

rem ============ apply + verify ============
echo  [6/6] Applying policy + verifying

gpupdate /force >nul 2>&1

set "VFAIL=0"

rem verify SMB signing off
reg query "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v RequireSecuritySignature 2>nul | findstr /i "0x0" >nul || set /a VFAIL+=1
reg query "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v RequireSecuritySignature 2>nul | findstr /i "0x0" >nul || set /a VFAIL+=1

rem verify guest auth on
reg query "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" /v AllowInsecureGuestAuth 2>nul | findstr /i "0x1" >nul || set /a VFAIL+=1
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows\LanmanWorkstation" /v AllowInsecureGuestAuth 2>nul | findstr /i "0x1" >nul || set /a VFAIL+=1

rem verify print RPC values
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v RpcUseNamedPipeProtocol 2>nul | findstr /i "0x1" >nul || set /a VFAIL+=1
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC" /v RpcProtocols 2>nul | findstr /i "0x7" >nul || set /a VFAIL+=1
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers" /v RegisterSpoolerRemoteRpcEndPoint 2>nul | findstr /i "0x1" >nul || set /a VFAIL+=1
reg query "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Printers" /v ServerThread 2>nul | findstr /i "0x1" >nul || set /a VFAIL+=1

echo.
echo ============ SUMMARY ============
echo   Registry writes : %OK% ok / %FAIL% failed
echo   Services set    : %SVC% / 4
echo   Verify checks   : %VFAIL% failed
echo ===============================

if "%FAIL%" gtr "0" (
    echo.
    echo [!] Some writes failed - check you ran as administrator.
)
if "%VFAIL%" gtr "0" (
    echo.
    echo [!] Some verification checks failed. A reboot may be required
    echo     for all settings to take effect.
) else (
    echo.
    echo [+] All checks passed. Settings are live after gpupdate.
)
echo.
echo Note: do NOT apply signing changes on domain controllers.
set "RC=0"
if "%FAIL%" gtr "0" set "RC=1"
if "%VFAIL%" gtr "0" set "RC=1"
if not defined QUIET pause
exit /b %RC%
