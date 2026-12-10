@echo off
setlocal
set "ROOT=C:\FactoryAutomation"
if not exist "%ROOT%\Logs" mkdir "%ROOT%\Logs"
if not exist "%ROOT%\AuditInitialize.ps1" exit /b 3
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\AuditInitialize.ps1" > "%ROOT%\Logs\audit-console.txt" 2>&1
set "RC=%errorlevel%"
if not "%RC%"=="0" (
 echo [FAILED] Automatic audit initialization failed. Error code %RC%.
 echo Read C:\FactoryAutomation\Logs\audit-console.txt
 echo Driver deployment and continuation are blocked until fixed.
 if not exist "%ROOT%\TH67FullDrivers.required" pause
)
if not "%RC%"=="0" exit /b 3
if not exist "%ROOT%\TH67FullDrivers.required" exit /b 0
if not exist "%ROOT%\Install_TH67_Drivers.ps1" exit /b 3
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\Install_TH67_Drivers.ps1" >> "%ROOT%\Logs\th67-console.txt" 2>&1
exit /b %errorlevel%
