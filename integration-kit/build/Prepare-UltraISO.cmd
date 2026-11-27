@echo off
setlocal
set "HERE=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%HERE%Prepare-UltraISO.ps1"
set "RC=%errorlevel%"
if not "%RC%"=="0" pause
exit /b %RC%