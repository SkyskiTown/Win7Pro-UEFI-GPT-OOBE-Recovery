@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Offline capture only, not a restore program. Runs in WinPE 3.1.
if not exist X:\Windows\System32\imagex.exe goto FAIL
if exist W:\ goto FAIL
if exist R:\ goto FAIL
if exist S:\ goto FAIL
REM Installation USB must have been removed before sealing. Recheck before mapping.
> X:\CaptureDiskPreflight.txt echo list disk
diskpart /s X:\CaptureDiskPreflight.txt > X:\CaptureDiskPreflight.log 2>&1
if errorlevel 1 goto FAIL
set "CAPDISKCOUNT=0"
set "CAPDISK0="
for /f "tokens=1,2,3" %%A in ('findstr /r /c:"^ *[^ ][^ ]*  *[0-9][0-9]*  " /c:"^ *[*]  *[^ ][^ ]*  *[0-9][0-9]*  " X:\CaptureDiskPreflight.log') do (
 set /a CAPDISKCOUNT+=1
 if "%%A"=="*" (
  if "%%C"=="0" set "CAPDISK0=1"
 ) else (
  if "%%B"=="0" set "CAPDISK0=1"
 )
)
if not "%CAPDISKCOUNT%"=="1" goto FAIL
if not defined CAPDISK0 goto FAIL
(
echo select disk 0
echo select partition 1
echo assign letter=S
echo select partition 3
echo assign letter=W
echo select partition 4
echo assign letter=R
echo exit
) > X:\MapFactory.txt
diskpart /s X:\MapFactory.txt > X:\MapFactory.log 2>&1
if errorlevel 1 goto FAIL
if not exist S:\EFI\Microsoft\Boot\BCD goto FAIL
if not exist W:\Windows\System32\config\SYSTEM goto FAIL
if not exist R:\FACTORYREC.marker goto FAIL
findstr /C:"WIN7PRO_FACTORYREC_V1" R:\FACTORYREC.marker >nul
if errorlevel 1 goto FAIL
if not exist R:\RecoveryImage\install.wim goto FAIL
REM Win7 REAgentC can move Winre.wim into a GUID subdirectory.
dir /a:-d /s /b R:\Recovery\Winre.wim > X:\NativeWinRE.txt 2>nul
if errorlevel 1 goto FAIL
if not exist W:\Windows\System32\reagentc.exe goto FAIL
if not exist X:\Windows\System32\bcdedit.exe goto FAIL
if not exist X:\Windows\System32\fc.exe goto FAIL
if not exist W:\FactoryAutomation\Logs\sealed.flag goto FAIL
if not exist R:\FactoryTools\CapturePE.wim goto FAIL
if exist R:\RecoveryImage\install.new.wim goto FAIL
if exist R:\RecoveryImage\install.stock.wim goto FAIL
if not exist R:\Logs mkdir R:\Logs
if not exist R:\Logs goto FAIL
if exist W:\Windows\Panther\Unattend.xml echo Capturing previously prepared Windows OOBE state. > R:\Logs\capture.log
if not exist R:\Logs\capture.log echo Starting offline capture. > R:\Logs\capture.log
REM Validate the offline registration BEFORE capture; do not capture a system missing its native paths.
W:\Windows\System32\reagentc.exe /info /target W:\Windows > R:\Logs\reagentc-before-capture.txt 2>&1
if errorlevel 1 goto FAIL
call :CHECKNATIVE R:\Logs\reagentc-before-capture.txt
if errorlevel 1 goto FAIL
REM Exclude the deployed temporary payload without overriding normal WIM exclusions.
REM Use a root-relative exclusion so the restored system has no FactoryAutomation folder.
(
echo [ExclusionList]
echo \FactoryAutomation
echo \$ntfs.log
echo \pagefile.sys
echo \hiberfil.sys
echo "\System Volume Information"
echo \$Recycle.Bin
echo \RECYCLER
echo \Windows\CSC
echo [CompressionExclusionList]
echo *.mp3
echo *.zip
echo *.cab
echo \Windows\inf\*.pnf
echo *.wim
) > X:\FactoryCapture.ini
REM ImageX captures the Windows partition offline; later REAgentC updates its recovery registration.
X:\Windows\System32\imagex.exe /capture W:\ R:\RecoveryImage\install.new.wim "Windows 7 PROFESSIONAL" "Windows 7 Professional SP1 Driver OOBE Factory" /flags "Professional" /compress maximum /verify /check /config X:\FactoryCapture.ini >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
X:\Windows\System32\imagex.exe /info R:\RecoveryImage\install.new.wim >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
move R:\RecoveryImage\install.wim R:\RecoveryImage\install.stock.wim >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
move R:\RecoveryImage\install.new.wim R:\RecoveryImage\install.wim >> R:\Logs\capture.log 2>&1
if errorlevel 1 (
 move R:\RecoveryImage\install.stock.wim R:\RecoveryImage\install.wim >> R:\Logs\capture.log 2>&1
 goto FAIL
)
if not exist R:\RecoveryImage\install.wim goto FAIL
REM Register the FINAL image using Windows 7's own REAgentC (not modern /index syntax).
REM Offline /target changes the installed Windows, not the temporary capture PE.
W:\Windows\System32\reagentc.exe /setosimage /path R:\RecoveryImage /target W:\Windows > R:\Logs\reagentc-final-register.txt 2>&1
if errorlevel 1 goto FAIL
W:\Windows\System32\reagentc.exe /info /target W:\Windows > R:\Logs\reagentc-final-info.txt 2>&1
if errorlevel 1 goto FAIL
call :CHECKNATIVE R:\Logs\reagentc-final-info.txt
if errorlevel 1 goto FAIL
REM Success image is in place. A stock WIM is redundant (original USB holds it).
del /f /q R:\RecoveryImage\install.stock.wim >> R:\Logs\capture.log 2>&1
if exist R:\RecoveryImage\install.stock.wim goto FAIL
REM Remove ONLY the private capture loader and its RAMDisk options from the target ESP.
REM Never delete {ramdiskoptions}, recoverysequence, bootmgr, or the native WinRE loader.
set "BCDSTORE=S:\EFI\Microsoft\Boot\BCD"
set "CAPTUREID={eb190ba4-56db-439c-99e8-25a904b932e6}"
set "CAPTURERAM={b2646418-46d1-44f6-9792-151a6427f211}"
bcdedit /store "%BCDSTORE%" /enum %CAPTUREID% /v > X:\CaptureLoader.txt 2>&1
if errorlevel 1 goto FAIL
findstr /i /l /c:"\FactoryTools\CapturePE.wim" X:\CaptureLoader.txt >nul
if errorlevel 1 goto FAIL
bcdedit /store "%BCDSTORE%" /enum %CAPTURERAM% /v > X:\CaptureRam.txt 2>&1
if errorlevel 1 goto FAIL
findstr /i /l /c:"\FactoryTools\boot.sdi" X:\CaptureRam.txt >nul
if errorlevel 1 goto FAIL
bcdedit /store "%BCDSTORE%" /delete %CAPTUREID% /cleanup > R:\Logs\capture-bcd-cleanup.txt 2>&1
if errorlevel 1 goto FAIL
bcdedit /store "%BCDSTORE%" /delete %CAPTURERAM% /cleanup >> R:\Logs\capture-bcd-cleanup.txt 2>&1
if errorlevel 1 goto FAIL
bcdedit /store "%BCDSTORE%" /enum all /v > R:\Logs\bcd-after-cleanup.txt 2>&1
if errorlevel 1 goto FAIL
findstr /i /l /c:"%CAPTUREID%" /c:"%CAPTURERAM%" R:\Logs\bcd-after-cleanup.txt >nul
if not errorlevel 1 goto FAIL
if errorlevel 2 goto FAIL
REM The capture PE is running from X: RAM. Only remove known temporary files.
del /f /q R:\FactoryTools\CapturePE.wim R:\FactoryTools\boot.sdi >> R:\Logs\capture.log 2>&1
if exist R:\FactoryTools\CapturePE.wim goto FAIL
if exist R:\FactoryTools\boot.sdi goto FAIL
rd R:\FactoryTools >> R:\Logs\capture.log 2>&1
if exist R:\FactoryTools\ goto FAIL
REM The copied deployment payload is excluded from the WIM. Remove bulky temporary duplicates
REM from the original Windows installation as well; keep its scripts/logs for diagnostics.
del /f /q W:\FactoryAutomation\CapturePE.wim W:\FactoryAutomation\boot.sdi >> R:\Logs\capture.log 2>&1
if exist W:\FactoryAutomation\CapturePE.wim goto FAIL
if exist W:\FactoryAutomation\boot.sdi goto FAIL
REM Preserve diagnostics on Windows, not on the final hidden Recovery partition.
if not exist W:\FactoryAutomation\Logs\FinalCapture mkdir W:\FactoryAutomation\Logs\FinalCapture
if not exist W:\FactoryAutomation\Logs\FinalCapture\ goto FAIL
REM Save status BEFORE GPT hidden attributes make R: inaccessible.
> R:\Logs\factory-capture-success.txt echo CAPTURE_VERIFIED_PENDING_HIDE
copy /y R:\Logs\* W:\FactoryAutomation\Logs\FinalCapture\ > X:\CopyFactoryLogs.txt 2>&1
if errorlevel 1 goto FAIL
REM Delete only our known log files after copies exist and compare byte-for-byte.
for %%F in (capture.log reagentc-before-capture.txt reagentc-final-register.txt reagentc-final-info.txt capture-bcd-cleanup.txt bcd-after-cleanup.txt factory-capture-success.txt) do (
 if not exist W:\FactoryAutomation\Logs\FinalCapture\%%F goto FAIL
 fc /b R:\Logs\%%F W:\FactoryAutomation\Logs\FinalCapture\%%F >nul
 if errorlevel 1 goto FAIL
 del /f /q R:\Logs\%%F
 if exist R:\Logs\%%F goto FAIL
)
rd R:\Logs
if exist R:\Logs\ goto FAIL
REM The marker was only needed to identify the capture partition.
del /f /q R:\FACTORYREC.marker
if exist R:\FACTORYREC.marker goto FAIL
(
echo select disk 0
echo select partition 1
echo remove letter=S
echo select partition 4
echo remove letter=R
echo set id=de94bba4-06d1-4d40-a16a-bfd50179d6ac override
echo gpt attributes=0x8000000000000001
echo exit
) > X:\HideFactory.txt
diskpart /s X:\HideFactory.txt > X:\HideFactory.log 2>&1
if errorlevel 1 goto FAIL
(
echo select disk 0
echo select partition 4
echo detail partition
echo exit
) > X:\VerifyFactory.txt
diskpart /s X:\VerifyFactory.txt > X:\VerifyFactory.log 2>&1
if errorlevel 1 goto FAIL
findstr /i /c:"de94bba4-06d1-4d40-a16a-bfd50179d6ac" X:\VerifyFactory.log >nul
if errorlevel 1 goto FAIL
findstr /i /c:"8000000000000001" X:\VerifyFactory.log >nul
if errorlevel 1 goto FAIL
copy /y X:\HideFactory.log W:\FactoryAutomation\Logs\FinalCapture\HideFactory.log >nul
if errorlevel 1 goto FAIL
copy /y X:\VerifyFactory.log W:\FactoryAutomation\Logs\FinalCapture\VerifyFactory.log >nul
if errorlevel 1 goto FAIL
echo Factory image captured and Recovery hidden. Rebooting to OOBE.
wpeutil reboot
if errorlevel 1 goto FAIL
exit /b 0
:CHECKNATIVE
REM Match directory components using CMD literal substitution, not FINDSTR regex escapes.
setlocal EnableDelayedExpansion
set "NATIVE_RE="
set "NATIVE_OS="
if not exist "%~1" (endlocal & exit /b 1)
for /f "usebackq tokens=*" %%L in ("%~1") do (
 set "LINE=%%L"
 if /i not "!LINE:\device\harddisk0\partition4\Recovery\=!"=="!LINE!" set "NATIVE_RE=1"
 if /i not "!LINE:\device\harddisk0\partition4\RecoveryImage=!"=="!LINE!" (
  set "TAIL=!LINE:*\device\harddisk0\partition4\RecoveryImage=!"
  if "!TAIL!"=="" set "NATIVE_OS=1"
  if "!TAIL:~0,1!"=="\" set "NATIVE_OS=1"
  REM FOR /F does not yield a token for an all-space string.
  REM Compare the suffix after removing spaces without another FOR loop.
  if "!TAIL: =!"=="" set "NATIVE_OS=1"
 )
)
if not defined NATIVE_RE (endlocal & exit /b 1)
if not defined NATIVE_OS (endlocal & exit /b 1)
endlocal & exit /b 0
:FAIL
echo.
echo ============================================================
echo FACTORY CAPTURE STOPPED. Automatic reboot is disabled.
echo No restoration/format of the Windows system volume was attempted.
echo Inspect X:\MapFactory.log, X:\HideFactory.log and R:\Logs\capture.log.
echo Also inspect R:\Logs or W:\FactoryAutomation\Logs\FinalCapture.
echo If cleanup has started, do not rerun capture without inspecting the existing BCD and files.
echo If hidden partition changed, inspect with DiskPart before repeating.
echo ============================================================
pause
cmd.exe
exit /b 1
