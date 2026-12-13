@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM This script only prepares files for the UEFI installation USB. It does NOT format a USB or create an ISO.
REM Run on an x64 prep PC with Simplified Chinese Windows 7 AIK + SP1 supplement installed.
REM To include original AIK CD contents, extract the AIK CD into AIKSRC first.
REM For AUTO capture, ImageX and the WinPE base from installed AIK are required.
set "AIKSRC=C:\Win7AIKSource"
set "STAGE=C:\Win7UltraISO_Additions"
set "PEWORK=C:\Win7FactoryPEBuild"
set "PAYLOAD=%~dp0..\Payload"
set "WAIK=%ProgramFiles%\Windows AIK"
if not exist "%WAIK%\Tools\PETools\copype.cmd" set "WAIK=%ProgramFiles(x86)%\Windows AIK"
set "IMGX=%WAIK%\Tools\amd64\imagex.exe"
set "COPYPE=%WAIK%\Tools\PETools\copype.cmd"
REM StartCD.exe is only a launcher; wAIKAMD64.msi can also identify valid AIK media.
set "AIKENTRY="
for %%F in (
 "%AIKSRC%\StartCD.exe"
 "%AIKSRC%\x64\StartCD.exe"
 "%AIKSRC%\wAIKAMD64.msi"
 "%AIKSRC%\x64\wAIKAMD64.msi"
 "%AIKSRC%\amd64\wAIKAMD64.msi"
) do if exist "%%~fF" set "AIKENTRY=%%~fF"
if not defined AIKENTRY goto ERROR_INPUT
echo AIK source evidence: %AIKENTRY%
if not exist "%IMGX%" goto ERROR_INPUT
if not exist "%COPYPE%" goto ERROR_INPUT
if not exist "%PAYLOAD%\Autounattend.xml" goto ERROR_INPUT
if not exist "%PAYLOAD%\PrepareFactoryDisk.cmd" goto ERROR_INPUT
if not exist "%PAYLOAD%\FactoryCapture.cmd" goto ERROR_INPUT
if not exist "%PAYLOAD%\startnet.cmd" goto ERROR_INPUT
if not exist "%PAYLOAD%\ContinueAfterDrivers.ps1" goto ERROR_INPUT
if exist "%STAGE%" (
 echo ERROR: stage directory already exists: %STAGE%
 echo Rename/delete it only after checking contents; rerun.
 exit /b 2
)
if exist "%PEWORK%" (
 echo ERROR: temporary PE build folder already exists: %PEWORK%
 exit /b 3
)
echo [1/5] Creating WinPE 3.1 using installed AIK tools...
call "%COPYPE%" amd64 "%PEWORK%"
if errorlevel 1 goto ERROR_PE
if not exist "%PEWORK%\winpe.wim" goto ERROR_PE
if not exist "%PEWORK%\ISO\boot\boot.sdi" goto ERROR_PE
copy /Y "%PEWORK%\winpe.wim" "%PEWORK%\CapturePE.wim" >nul
if errorlevel 1 goto ERROR_PE
if not exist "%PEWORK%\mount" mkdir "%PEWORK%\mount"
echo [2/5] Embedding ImageX and capture automation in WinPE...
"%IMGX%" /mountrw "%PEWORK%\CapturePE.wim" 1 "%PEWORK%\mount"
if errorlevel 1 goto ERROR_PE
copy /Y "%PAYLOAD%\startnet.cmd" "%PEWORK%\mount\Windows\System32\startnet.cmd" >nul
if errorlevel 1 goto ERROR_MOUNT
copy /Y "%PAYLOAD%\FactoryCapture.cmd" "%PEWORK%\mount\Windows\System32\FactoryCapture.cmd" >nul
if errorlevel 1 goto ERROR_MOUNT
copy /Y "%IMGX%" "%PEWORK%\mount\Windows\System32\imagex.exe" >nul
if errorlevel 1 goto ERROR_MOUNT
"%IMGX%" /unmount /commit "%PEWORK%\mount"
if errorlevel 1 goto ERROR_PE
if not exist "%STAGE%" mkdir "%STAGE%"
echo [3/5] Preparing Windows 7 installer automation files...
copy /Y "%PAYLOAD%\Autounattend.xml" "%STAGE%\Autounattend.xml" >nul
if errorlevel 1 goto ERROR_COPY
copy /Y "%PAYLOAD%\PrepareFactoryDisk.cmd" "%STAGE%\PrepareFactoryDisk.cmd" >nul
if errorlevel 1 goto ERROR_COPY
set "OEM=%STAGE%\sources\$OEM$\$1\FactoryAutomation"
if not exist "%OEM%" mkdir "%OEM%"
for %%F in (AuditStart.cmd AuditInitialize.ps1 Continue_After_Drivers.cmd ContinueAfterDrivers.ps1 OOBE_Unattend.xml) do (
 copy /Y "%PAYLOAD%\%%F" "%OEM%\%%F" >nul
 if errorlevel 1 goto ERROR_COPY
)
copy /Y "%PEWORK%\CapturePE.wim" "%OEM%\CapturePE.wim" >nul
if errorlevel 1 goto ERROR_COPY
copy /Y "%PEWORK%\ISO\boot\boot.sdi" "%OEM%\boot.sdi" >nul
if errorlevel 1 goto ERROR_COPY
REM Marker identifies the prepared installation USB during Setup and audit.
>"%STAGE%\Win7MergedDisc.tag" echo WIN7PRO_ULTRAISO_FACTORY_2026
echo [4/5] Adding extracted AIK CD files as a REAL directory (no AIK.iso)...
robocopy "%AIKSRC%" "%STAGE%\AIK" /E /R:1 /W:1 /NFL /NDL
if errorlevel 8 goto ERROR_COPY
copy /Y "%~dp0..\Docs\README_ZH.txt" "%STAGE%\README_Factory.txt" >nul
if errorlevel 1 goto ERROR_COPY
echo [5/5] DONE: %STAGE%
echo.
echo NOW CREATE A WINDOWS 7 SP1 X64 UEFI FAT32 USB FROM THE ORIGINAL ISO.
echo MERGE ALL CONTENTS OF %STAGE% INTO THE USB ROOT.
echo KEEP ORIGINAL sources\install.wim AND boot.wim AND EFI BOOT FILES.
echo REQUIRED: verify USB root Win7MergedDisc.tag and EFI\BOOT\BOOTX64.EFI.
echo NO USB HAS BEEN FORMATTED AND NO ISO HAS BEEN CREATED BY THIS SCRIPT.
exit /b 0
:ERROR_INPUT
echo ERROR: Windows 7 AIK must be installed on PREP PC, and its extracted CD files must be at %AIKSRC%.
echo Accepted AIK installer: StartCD.exe or wAIKAMD64.msi in root, x64 or amd64.
echo Required: ImageX and WinPE tools from installed Windows 7 AIK; preserve the extracted directory tree.
exit /b 1
:ERROR_MOUNT
echo ERROR: PE WIM is still mounted. Discard mounted image using ImageX /unmount, then inspect.
exit /b 7
:ERROR_PE
echo ERROR: WinPE build failed. Check Windows 7 AIK installation and WIM mount status.
exit /b 8
:ERROR_COPY
echo ERROR: staging file copy failed.
exit /b 9
