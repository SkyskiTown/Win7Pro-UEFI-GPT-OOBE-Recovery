@echo off
setlocal EnableExtensions
REM For a new EMPTY private GitHub repo you created through GitHub UI.
REM Git for Windows and GitHub authentication are required.
where git.exe >nul 2>&1 || (echo ERROR: Git for Windows is required.& pause& exit /b 1)
cd /d "%~dp0"
if not exist README.md (echo ERROR: Run this from the extracted repository root.& pause& exit /b 2)
echo Upload destination: https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery
choice /C YN /M "Continue pushing this archive to the named PRIVATE repo"
if errorlevel 2 exit /b 3
git init -b main
if errorlevel 1 exit /b 4
git add -A
if errorlevel 1 exit /b 5
git -c user.name="Project Backup" -c user.email="backup@localhost" commit -m "Archive Win7 UEFI GPT OOBE recovery project files"
if errorlevel 1 exit /b 6
git remote remove origin >nul 2>&1
git remote add origin https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery.git
if errorlevel 1 exit /b 7
git push -u origin main
if errorlevel 1 (echo ERROR: push failed. Confirm the repo exists, is empty and you are signed in.& pause& exit /b 8)
echo Upload finished. Check repository visibility on GitHub.
pause
