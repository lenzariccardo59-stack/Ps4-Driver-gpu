@echo off
setlocal EnableExtensions
title PS4 GPU - Automatic Stage 8

rem --- administrator rights ---
fltmc >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator rights...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
    exit /b
)

set "CLASSKEY=HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"
set "STAGE="

for /f "tokens=3" %%A in ('reg query "%CLASSKEY%" /s /v Ps4GpuStage 2^>nul ^| findstr /i /r /c:"^[ ]*Ps4GpuStage[ ]*REG_DWORD"') do set "STAGE=%%A"

if not defined STAGE (
    echo [ERROR] ps4gpu driver not installed or Ps4GpuStage key not found.
    echo Run install.cmd as administrator first and reboot.
    goto :end_error
)

if /i "%STAGE%"=="0x8" goto :already8

echo Current stage: %STAGE% - setting stage 8...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-stage.ps1" -Stage 8
if errorlevel 1 (
    echo [ERROR] set-stage.ps1 did not complete successfully.
    goto :end_error
)

set "STAGE="
for /f "tokens=3" %%A in ('reg query "%CLASSKEY%" /s /v Ps4GpuStage 2^>nul ^| findstr /i /r /c:"^[ ]*Ps4GpuStage[ ]*REG_DWORD"') do set "STAGE=%%A"
if /i not "%STAGE%"=="0x8" (
    echo [ERROR] Stage 8 was not set: current value %STAGE%.
    echo Check set-stage.log in this folder.
    goto :end_error
)

echo(
echo [OK] Stage 8 set.
echo TWO reboots are required:
echo   1^) FIRST reboot: arms the full WDDM table
echo   2^) SECOND reboot: activates the full WDDM table
echo After the second reboot check the UART: "ps4gpu: liverpool: started, FULL WDDM TABLE".
echo If the screen stays black: boot into Safe Mode and run uninstall.cmd.
goto :end_ok

:already8
echo [OK] Stage 8 is ALREADY set in the registry ^(Ps4GpuStage = 8^).
reg query "HKLM\SYSTEM\CurrentControlSet\Services\ps4gpu\SharedState\StateV2\Generations" /s /v Ps4GpuFullTableArm >nul 2>&1
if errorlevel 1 (
    echo [INFO] Full WDDM table not armed yet: do the FIRST reboot.
) else (
    echo [INFO] Full WDDM table armed/active: if you have not done so yet, do the SECOND reboot.
)
reg query "HKLM\SYSTEM\CurrentControlSet\Services\ps4gpu\SharedState\StateV2\Generations" /s /v Ps4GpuStageTrying >nul 2>&1
if not errorlevel 1 (
    echo [WARNING] Found a Ps4GpuStageTrying attempt record: if the driver stayed at stage 0, run set-stage.cmd 8.
)
goto :end_ok

:end_ok
echo(
pause
exit /b 0

:end_error
echo(
pause
exit /b 1