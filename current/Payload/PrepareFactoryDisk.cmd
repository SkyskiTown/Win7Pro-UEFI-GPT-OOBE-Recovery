@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM Runs only in Windows Setup PE. Disk 0 WILL BE ERASED.
if /i not "%SystemDrive%"=="X:" exit /b 1
if not exist "%~dp0Win7MergedDisc.tag" goto FAIL
REM Accept a complete WIM or the first part of a split WIM.
if exist "%~dp0sources\install.wim" (
 if exist "%~dp0sources\install*.swm" goto FAIL
) else (
 if not exist "%~dp0sources\install.swm" if not exist "%~dp0sources\install1.swm" goto FAIL
 if not exist "%~dp0sources\install2.swm" goto FAIL
)
if exist X:\FactoryDisk.started goto FAIL
REM Setup PE may also omit FINDSTR; use the exact native Windows 7 tool on this DVD.
set "FINDSTR=%~dp0FactoryNative\findstr.exe"
if not exist "%FINDSTR%" goto FAIL
> X:\FactoryFindstrProbe.txt echo WIN7_FACTORY_FINDSTR_PROBE
"%FINDSTR%" /l /x /c:"WIN7_FACTORY_FINDSTR_PROBE" X:\FactoryFindstrProbe.txt >nul
if errorlevel 1 goto FAIL
"%FINDSTR%" /l /x /c:"NOT_THE_PROBE" X:\FactoryFindstrProbe.txt >nul
if not errorlevel 1 goto FAIL
if errorlevel 2 goto FAIL
REM Win7 Setup records actual firmware detection in its Panther log.
REM Do not depend on the newer PEFirmwareType registry value.
if not exist X:\Windows\Panther\setupact.log goto FAIL
"%FINDSTR%" /i /l /c:"Callback_BootEnvironmentDetect: Detected boot environment: BIOS" X:\Windows\Panther\setupact.log >nul
if not errorlevel 1 goto FAIL
if errorlevel 2 goto FAIL
"%FINDSTR%" /i /l /c:"Callback_BootEnvironmentDetect: Detected boot environment: UEFI" X:\Windows\Panther\setupact.log >nul
if errorlevel 1 goto FAIL
REM Check physical disk enumeration BEFORE any destructive operation.
> X:\FactoryDiskPreflight.txt echo list disk
diskpart /s X:\FactoryDiskPreflight.txt > X:\FactoryDiskPreflight.log 2>&1
if errorlevel 1 goto FAIL
set "DISKCOUNT=0"
set "DISKNUMBER="
"%FINDSTR%" /r /c:"^ *[^ ][^ ]*  *[0-9][0-9]*  " /c:"^ *[*]  *[^ ][^ ]*  *[0-9][0-9]*  " X:\FactoryDiskPreflight.log > X:\FactoryDiskRows.txt
if errorlevel 1 goto FAIL
for /f "usebackq tokens=1,2,3" %%A in ("X:\FactoryDiskRows.txt") do (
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
"%FINDSTR%" /i /r /c:": *ATA *$" /c:": *SATA *$" /c:": *SCSI *$" /c:": *RAID *$" /c:": *SAS *$" /c:": *IDE *$" X:\FactoryDiskDetail.log >nul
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
