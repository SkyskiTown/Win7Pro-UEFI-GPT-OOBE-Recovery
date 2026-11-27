@echo off
setlocal EnableExtensions
set "STAGE=C:\Win7UltraISO_Additions"
if not exist "%STAGE%\Autounattend.xml" goto FAIL
if not exist "%STAGE%\Win7MergedDisc.tag" goto FAIL
if not exist "%STAGE%\AIK\StartCD.exe" if not exist "%STAGE%\AIK\x64\StartCD.exe" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\CapturePE.wim" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\boot.sdi" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\AuditInitialize.ps1" goto FAIL
if not exist "%STAGE%\sources\$OEM$\$1\FactoryAutomation\ContinueAfterDrivers.ps1" goto FAIL
for %%F in ("%STAGE%\sources\$OEM$\$1\FactoryAutomation\CapturePE.wim") do if %%~zF EQU 0 goto FAIL
echo PASS: Staging files are present.
echo This does NOT verify the Windows 7 source WIM, DVD size or UEFI optical boot catalog.
echo Open the original Windows 7 ISO in UltraISO and MERGE these files.
echo Confirm original sources\install.wim, UEFI El Torito entry and Win7MergedDisc.tag.
exit /b 0
:FAIL
echo FAIL: Staging is incomplete. Do NOT burn the ISO.
exit /b 1
