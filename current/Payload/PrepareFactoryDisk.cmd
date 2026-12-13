@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Runs only in Windows Setup PE. Disk 0 WILL BE ERASED.
if /i not "%SystemDrive%"=="X:" exit /b 1
if not exist "%~dp0Win7MergedDisc.tag" goto FAIL
if not exist "%~dp0sources\install.wim" goto FAIL
if exist X:\FactoryDisk.started goto FAIL
REM Win7 Setup records actual firmware detection in its Panther log.
REM Do not depend on the newer PEFirmwareType registry value.
if not exist X:\Windows\Panther\setupact.log goto FAIL
findstr /i /l /c:"Callback_BootEnvironmentDetect: Detected boot environment: BIOS" X:\Windows\Panther\setupact.log >nul
if not errorlevel 1 goto FAIL
if errorlevel 2 goto FAIL
findstr /i /l /c:"Callback_BootEnvironmentDetect: Detected boot environment: UEFI" X:\Windows\Panther\setupact.log >nul
if errorlevel 1 goto FAIL
REM Check physical disk enumeration BEFORE any destructive operation.
> X:\FactoryDiskPreflight.txt echo list disk
diskpart /s X:\FactoryDiskPreflight.txt > X:\FactoryDiskPreflight.log 2>&1
if errorlevel 1 goto FAIL
set "DISKCOUNT=0"
set "DISKNUMBER="
for /f "tokens=1,2,3" %%A in ('findstr /r /c:"^ *[^ ][^ ]*  *[0-9][0-9]*  " /c:"^ *[*]  *[^ ][^ ]*  *[0-9][0-9]*  " X:\FactoryDiskPreflight.log') do (
 set /a DISKCOUNT+=1
 if "%%A"=="*" (set "DISKNUMBER=%%C") else (set "DISKNUMBER=%%B")
)
if not "%DISKCOUNT%"=="1" goto FAIL
if not "%DISKNUMBER%"=="0" goto FAIL
> X:\FactoryDiskDetail.txt echo select disk 0
>> X:\FactoryDiskDetail.txt echo detail disk
diskpart /s X:\FactoryDiskDetail.txt > X:\FactoryDiskDetail.log 2>&1
if errorlevel 1 goto FAIL
REM Only accept known internal storage bus types (English/Chinese output values).
findstr /i /r /c:": *ATA *$" /c:": *SATA *$" /c:": *SCSI *$" /c:": *RAID *$" /c:": *SAS *$" /c:": *IDE *$" X:\FactoryDiskDetail.log >nul
if errorlevel 1 goto FAIL
REM One internal disk only; disconnect all other disks before booting this DVD.
REM Do not use NOERR. A failed command must not proceed to OS installation.
>X:\FactoryDisk.started echo STARTED
if errorlevel 1 goto FAIL
if not exist X:\FactoryDisk.started goto FAIL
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
if errorlevel 1 goto FAIL
if not exist X:\FactoryDisk.ready goto FAIL
exit /b 0
:FAIL
echo ERROR: Factory disk preparation failed. Do not continue Windows Setup.
echo Review X:\FactoryDiskPreflight.log, X:\FactoryDiskDetail.log and X:\FactoryDisk.log.
echo Reboot only after inspecting the disk.
pause
goto FAIL
