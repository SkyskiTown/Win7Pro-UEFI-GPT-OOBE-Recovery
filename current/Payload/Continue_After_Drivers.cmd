@echo off
setlocal
cd /d C:\FactoryAutomation
if not exist C:\FactoryAutomation\Logs mkdir C:\FactoryAutomation\Logs
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\FactoryAutomation\ContinueAfterDrivers.ps1" > "C:\FactoryAutomation\Logs\continue-console.txt" 2>&1
set "RC=%errorlevel%"
if not "%RC%"=="0" (
 echo Operation stopped. Error code: %RC%
 type C:\FactoryAutomation\Logs\continue-console.txt
 pause
 exit /b %RC%
)
exit /b 0
