@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Runs only in Windows Setup PE. Disk 0 WILL BE ERASED.
if /i not "%SystemDrive%"=="X:" exit /b 1
if not exist "%~dp0Win7MergedDisc.tag" goto FAIL
if not exist "%~dp0sources\install.wim" goto FAIL
if exist X:\FactoryDisk.started goto FAIL
wpeutil UpdateBootInfo >nul 2>&1
if errorlevel 1 goto FAIL
reg query HKLM\SYSTEM\CurrentControlSet\Control /v PEFirmwareType | findstr /i /r "REG_DWORD *0x2$" >nul
if errorlevel 1 goto FAIL
REM One internal disk only; disconnect all other disks before booting this DVD.
REM Do not use NOERR. A failed command must not proceed to OS installation.
>X:\FactoryDisk.started echo STARTED
(
 echo select disk 0
 echo clean
 echo convert gpt
 echo create partition efi size=100
 echo format quick fs=fat32 label=System
 echo create partition msr size=128
 echo create partition primary
 echo format quick fs=ntfs label=Windows
 echo shrink desired=32768 minimum=32768
 echo create partition primary size=32768
 echo format quick fs=ntfs label=FACTORYREC
 echo list partition
)>X:\FactoryDisk.txt
diskpart /s X:\FactoryDisk.txt >X:\FactoryDisk.log 2>&1
if errorlevel 1 goto FAIL
type X:\FactoryDisk.log
>X:\FactoryDisk.ready echo READY
exit /b 0
:FAIL
echo ERROR: Factory disk preparation failed. Do not continue Windows Setup.
echo Review X:\FactoryDisk.log using Shift+F10. Reboot only after inspecting the disk.
pause
goto FAIL
