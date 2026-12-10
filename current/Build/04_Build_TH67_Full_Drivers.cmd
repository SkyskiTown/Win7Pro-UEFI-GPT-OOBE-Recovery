@echo off
setlocal EnableExtensions
REM Use only after physically confirming TH67+ PCB Ver. 6.1.
set "TH67_FULL_DRIVERS=1"
call "%~dp003_Rebuild_And_Verify_Win7_Deployment.cmd"
exit /b %errorlevel%
