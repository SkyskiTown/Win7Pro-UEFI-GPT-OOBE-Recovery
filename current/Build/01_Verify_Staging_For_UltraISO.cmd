@echo off
setlocal EnableExtensions
set "STAGE=C:\Win7UltraISO_Additions"
if not exist "%STAGE%\Autounattend.xml" goto FAIL
if not exist "%STAGE%\PrepareFactoryDisk.cmd" goto FAIL
if not exist "%STAGE%\Win7MergedDisc.tag" goto FAIL
for %%F in (findstr.exe fc.exe) do (
 if not exist "%STAGE%\FactoryNative\%%F" goto FAIL
 for %%G in ("%STAGE%\FactoryNative\%%F") do if %%~zG EQU 0 goto FAIL
)
set "AIKENTRY="
for %%F in (
 "%STAGE%\AIK\StartCD.exe"
 "%STAGE%\AIK\x64\StartCD.exe"
 "%STAGE%\AIK\wAIKAMD64.msi"
 "%STAGE%\AIK\x64\wAIKAMD64.msi"
 "%STAGE%\AIK\amd64\wAIKAMD64.msi"
) do if exist "%%~fF" set "AIKENTRY=%%~fF"
if not defined AIKENTRY goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\CapturePE.wim" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\boot.sdi" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\AuditInitialize.ps1" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\ContinueAfterDrivers.ps1" goto FAIL
for %%F in (CapturePE.wim boot.sdi AuditInitialize.ps1 ContinueAfterDrivers.ps1 AuditStart.cmd Continue_After_Drivers.cmd OOBE_Unattend.xml imagex.exe) do (
 if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\%%F" goto FAIL
 for %%G in ("%STAGE%\sources\$OEM$\$1\FactoryAutomation\%%F") do if %%~zG EQU 0 goto FAIL
)
REM Reject obsolete automatic-driver payload from older builds.
if exist "%STAGE%\TH67Drivers" goto FAIL
if exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\TH67FullDrivers.required" goto FAIL
if exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\Install_TH67_Drivers.ps1" goto FAIL
echo PASS: Staging files are present.
echo This does NOT verify the Windows 7 source WIM, DVD size or UEFI optical boot catalog.
echo Open the original Windows 7 ISO in UltraISO and MERGE these files.
echo Confirm original sources\install.wim or all install*.swm, UEFI El Torito entry and Win7MergedDisc.tag.
exit /b 0
:FAIL
echo FAIL: Staging is incomplete. Do NOT burn the ISO.
exit /b 1
