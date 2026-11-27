@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Offline capture. This script is embedded in WinPE 3.0, running in X: RAM drive.
if not exist X:\Windows\System32\imagex.exe goto FAIL
if exist W:\ goto FAIL
if exist R:\ goto FAIL
(
echo select disk 0
echo select partition 3
echo assign letter=W
echo select partition 4
echo assign letter=R
echo exit
) > X:\MapFactory.txt
diskpart /s X:\MapFactory.txt > X:\MapFactory.log 2>&1
if errorlevel 1 goto FAIL
if not exist W:\Windows\System32\config\SYSTEM goto FAIL
if not exist R:\FACTORYREC.marker goto FAIL
findstr /C:"WIN7PRO_FACTORYREC_V1" R:\FACTORYREC.marker >nul
if errorlevel 1 goto FAIL
if not exist R:\RecoveryImage\install.wim goto FAIL
if not exist R:\Recovery\WindowsRE\Winre.wim goto FAIL
if not exist R:\FactoryTools\CapturePE.wim goto FAIL
if exist R:\RecoveryImage\install.new.wim goto FAIL
if exist R:\RecoveryImage\install.stock.wim goto FAIL
if not exist R:\Logs mkdir R:\Logs
if not exist R:\Logs goto FAIL
if exist W:\Windows\Panther\Unattend.xml echo Capturing previously prepared Windows OOBE state. > R:\Logs\capture.log
if not exist R:\Logs\capture.log echo Starting offline capture. > R:\Logs\capture.log
REM Do not modify Windows partition: ImageX reads it offline.
X:\Windows\System32\imagex.exe /capture W:\ R:\RecoveryImage\install.new.wim "Windows 7 Professional SP1 Driver OOBE Factory" /compress maximum /verify >> R:\Logs\capture.log 2>&1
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
REM Success image is in place. A stock WIM is redundant (original DVD holds it).
del /f /q R:\RecoveryImage\install.stock.wim >> R:\Logs\capture.log 2>&1
REM Save status BEFORE GPT hidden attributes make R: inaccessible.
> R:\Logs\factory-capture-success.txt echo CAPTURE_VERIFIED_PENDING_HIDE
(
echo select disk 0
echo select partition 4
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
echo Factory image captured and Recovery hidden. Rebooting to OOBE.
wpeutil reboot
exit /b 0
:FAIL
echo.
echo ============================================================
echo FACTORY CAPTURE STOPPED. Automatic reboot is disabled.
echo No restoration/format of the Windows system volume was attempted.
echo Inspect X:\MapFactory.log, X:\HideFactory.log and R:\Logs\capture.log.
echo If hidden partition changed, inspect with DiskPart before repeating.
echo ============================================================
pause
cmd.exe
exit /b 1
