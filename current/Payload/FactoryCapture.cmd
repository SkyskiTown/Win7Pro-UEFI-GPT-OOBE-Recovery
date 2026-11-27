@echo off
setlocal EnableExtensions
REM Built into WinPE boot.wim. This runs automatically on the ONE-TIME RAMDISK boot.
if not exist X:\Windows\System32\imagex.exe goto FAIL
REM W: and R: must be free in PE; if not, fail rather than guessing.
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
diskpart /s X:\MapFactory.txt > X:\MapFactory.log
if errorlevel 1 goto FAIL
if not exist W:\Windows\System32\config\SYSTEM goto FAIL
if not exist R:\FACTORYREC.marker goto FAIL
findstr /C:"WIN7PRO_FACTORYREC_V1" R:\FACTORYREC.marker >nul
if errorlevel 1 goto FAIL
if not exist R:\RecoveryImage\install.wim goto FAIL
if not exist R:\Recovery\WindowsRE\Winre.wim goto FAIL
if exist R:\RecoveryImage\install.new.wim goto FAIL
if exist R:\RecoveryImage\install.stock.wim goto FAIL
if not exist R:\Logs mkdir R:\Logs
echo Starting offline capture > R:\Logs\capture.log
X:\Windows\System32\imagex.exe /capture W:\ R:\RecoveryImage\install.new.wim "Windows 7 Professional SP1 Driver OOBE Factory" /compress maximum /verify >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
X:\Windows\System32\imagex.exe /info R:\RecoveryImage\install.new.wim >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
move R:\RecoveryImage\install.wim R:\RecoveryImage\install.stock.wim >> R:\Logs\capture.log
if errorlevel 1 goto FAIL
move R:\RecoveryImage\install.new.wim R:\RecoveryImage\install.wim >> R:\Logs\capture.log
if errorlevel 1 (
 move R:\RecoveryImage\install.stock.wim R:\RecoveryImage\install.wim
 goto FAIL
)
if not exist R:\RecoveryImage\install.wim goto FAIL
REM The following changes type/attributes only after image passes verification.
(
echo select disk 0
echo select partition 4
echo set id=de94bba4-06d1-4d40-a16a-bfd50179d6ac override
echo gpt attributes=0x8000000000000001
echo exit
) > X:\HideFactory.txt
diskpart /s X:\HideFactory.txt >> R:\Logs\capture.log 2>&1
if errorlevel 1 goto FAIL
(
echo select disk 0
echo select partition 4
echo detail partition
echo exit
) > X:\VerifyFactory.txt
diskpart /s X:\VerifyFactory.txt > R:\Logs\verify-hide.log
findstr /i /c:"de94bba4-06d1-4d40-a16a-bfd50179d6ac" R:\Logs\verify-hide.log >nul
if errorlevel 1 goto FAIL
findstr /i /c:"8000000000000001" R:\Logs\verify-hide.log >nul
if errorlevel 1 goto FAIL
REM Keep boot configuration in place for Windows Recovery, preserve factory image.
echo SUCCESS > R:\Logs\factory-capture-success.txt
echo Factory image captured successfully. Rebooting into Windows OOBE.
wpeutil reboot
exit /b 0
:FAIL
echo.
echo ============================================================
echo ERROR: Factory capture STOPPED. Will NOT reboot automatically.
echo No factory restore operation was attempted on Windows partition.
echo Inspect X:\MapFactory.log and R:\Logs\capture.log if accessible.
echo Press a key to open command prompt for diagnosis.
echo ============================================================
pause
cmd.exe
exit /b 1
