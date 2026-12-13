@echo off
setlocal EnableExtensions DisableDelayedExpansion
REM This script only prepares files for ULTRAISO. It does NOT create an ISO.
REM Run on an x64 prep PC with Simplified Chinese Windows 7 AIK + SP1 supplement installed.
REM To include original AIK CD contents, extract the AIK CD into AIKSRC first.
REM For AUTO capture, ImageX and the WinPE base from installed AIK are required.
set "AIKSRC=C:\Win7AIKSource"
set "STAGE=C:\Win7UltraISO_Additions"
set "PEWORK=C:\Win7FactoryPEBuild"
set "PAYLOAD=%~dp0..\Payload"
if not defined WIN7_NATIVE_TOOLS goto ERROR_NATIVE
if not exist "%WIN7_NATIVE_TOOLS%\findstr.exe" goto ERROR_NATIVE
if not exist "%WIN7_NATIVE_TOOLS%\fc.exe" goto ERROR_NATIVE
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
REM WinPE 3.1 omits some standard Windows console utilities.
REM Use only Windows 7 AMD64 files extracted by 03, never the Windows 11 host binaries.
robocopy "%WIN7_NATIVE_TOOLS%" "%PEWORK%\mount\Windows\System32" /E /R:1 /W:1 /NFL /NDL
if errorlevel 8 goto ERROR_MOUNT
"%IMGX%" /unmount /commit "%PEWORK%\mount"
if errorlevel 1 goto ERROR_PE
if not exist "%STAGE%" mkdir "%STAGE%"
robocopy "%WIN7_NATIVE_TOOLS%" "%STAGE%\FactoryNative" /E /R:1 /W:1 /NFL /NDL
if errorlevel 8 goto ERROR_COPY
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
copy /Y "%IMGX%" "%OEM%\imagex.exe" >nul
if errorlevel 1 goto ERROR_COPY
copy /Y "%PEWORK%\CapturePE.wim" "%OEM%\CapturePE.wim" >nul
if errorlevel 1 goto ERROR_COPY
copy /Y "%PEWORK%\ISO\boot\boot.sdi" "%OEM%\boot.sdi" >nul
if errorlevel 1 goto ERROR_COPY
REM Marker verifies the exact prepared ISO is still inserted during audit stage.
>"%STAGE%\Win7MergedDisc.tag" echo WIN7PRO_ULTRAISO_FACTORY_2026
echo [4/5] Adding extracted AIK CD files as a REAL directory (no AIK.iso)...
robocopy "%AIKSRC%" "%STAGE%\AIK" /E /R:1 /W:1 /NFL /NDL
if errorlevel 8 goto ERROR_COPY
copy /Y "%~dp0..\Docs\README_ZH.txt" "%STAGE%\README_Factory.txt" >nul
if errorlevel 1 goto ERROR_COPY
echo [5/5] DONE: %STAGE%
echo.
echo NOW OPEN THE ORIGINAL BOOTABLE WINDOWS 7 X64 ISO IN ULTRAISO.
echo ADD ALL CONTENTS OF %STAGE% TO THE CORRESPONDING ISO ROOT PATHS.
echo MERGE sources FOLDER; DO NOT DELETE/REPLACE EXISTING Windows sources FILES.
echo SAVE AS A NEW ISO IN ULTRAISO; VERIFY UEFI BOOT ENTRY AND DVD DL CAPACITY.
echo REQUIRED: Verify root Win7MergedDisc.tag is present in the finished UltraISO image.
echo REQUIRED: Verify original ISO EFI/UEFI boot image and sources/install.wim or all install*.swm remain intact.
echo NO ISO HAS BEEN CREATED BY THIS SCRIPT.
exit /b 0
:ERROR_NATIVE
echo ERROR: Windows 7 native tools not supplied. Run 03 and select the source ISO.
exit /b 10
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
