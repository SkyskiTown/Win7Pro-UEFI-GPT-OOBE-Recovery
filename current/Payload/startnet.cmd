@echo off
wpeinit
if errorlevel 1 goto FAIL
call X:\Windows\System32\FactoryCapture.cmd
exit /b %errorlevel%
:FAIL
echo WPEINIT FAILED. Capture was not started. Inspect X:\Windows\System32\wpeinit.log.
exit /b 1
