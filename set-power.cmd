@echo off
rem set-power N: sets the ps4gpu thermal profile (asks for administrator rights). See set-power.ps1.
rem 0 = prudent (default), 1 = performance, 2 = silent
if "%~1"=="" (echo usage: set-power N   with N = 0 prudent, 1 performance, 2 silent & exit /b 1)
net session >nul 2>&1 || (powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath \"%~f0\" -ArgumentList \"%~1\"" & exit /b)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-power.ps1" -Mode %~1
pause
