# Runs on preparation PC with Windows PowerShell 5.1. Target Win7 runs PowerShell 2.0.
# It does NOT create any ISO; UltraISO is solely responsible for editing and burning the original Windows 7 disc.
$ErrorActionPreference='Stop'
function Fail([string]$m){throw $m}
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$assets=Join-Path $repo 'offline-assets'
$stage='C:\Win7UltraISO_Additions'
$windows7=Join-Path $repo 'Windows7'
$hdhr=Join-Path $repo 'HDHRProxy'
$integration=Join-Path $repo 'integration'
$builder=Join-Path $windows7 'current\Build\00_Prepare_Files_For_UltraISO.cmd'
foreach($path in @($builder,(Join-Path $hdhr 'main.py'),(Join-Path $hdhr 'hdhr_proxy\config.py'),(Join-Path $integration 'Install-HDHRProxy-Win7.ps1'))){
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){Fail ('Missing source file: '+$path)}
}
foreach($name in @('python-3.8.10-amd64.exe','ffmpeg.exe','ffprobe.exe','config.json')){
    if(!(Test-Path -LiteralPath (Join-Path $assets $name) -PathType Leaf)){Fail ('Offline installation asset missing: offline-assets\'+$name)}
}
if(Test-Path -LiteralPath $stage){Fail ('Previous staging directory exists. Review before moving it: '+$stage)}
# Validate config without printing secrets. The local config is never committed to GitHub.
$cfg=Get-Content -LiteralPath (Join-Path $assets 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$url=[string]$cfg.m3u_url
$playlist=[string]$cfg.m3u_file
if([string]::IsNullOrWhiteSpace($url)){
    if([string]::IsNullOrWhiteSpace($playlist)){Fail 'config.json must supply a nonempty m3u_url or m3u_file.'}
    if($playlist -replace '\\','/' -ne 'playlists/channels.m3u'){Fail 'Use m3u_file=playlists/channels.m3u for offline local playlist deployment.'}
    if(!(Test-Path (Join-Path $assets 'channels.m3u') -PathType Leaf)){Fail 'Missing offline-assets\channels.m3u for local M3U configuration.'}
}
if(Test-Path (Join-Path $hdhr 'config.json')){Fail 'The private config must NOT be stored in the HDHRProxy source tree.'}
# Prevent using an obsolete or diverged HDHRProxy snapshot in the DVD.
$sourceLock=Join-Path $repo 'HDHRProxy_SOURCE.txt'
$combineLock=Join-Path $repo 'SOURCES.lock'
if(!(Test-Path -LiteralPath $sourceLock) -or !(Test-Path -LiteralPath $combineLock)){
    Fail 'Missing source-lock files; use the canonical integrated repository.'
}
$sourceLines=[IO.File]::ReadAllLines($sourceLock)
if(!($sourceLines -contains 'Repository=SkyskiTown/HDHRProxyWMC-IPTV-Enhanced') -or
   !($sourceLines -contains 'Branch=compat/windows-7')){
    Fail 'Unexpected HDHRProxy source repository or branch.'
}
$commitLines=@($sourceLines | Where-Object { $_.StartsWith('Commit=') })
if($commitLines.Count -ne 1){Fail 'Source lock must contain exactly one Commit entry.'}
$commitValue=$commitLines[0].Substring(7)
if($commitValue -notmatch '^[0-9a-f]{40}$'){Fail 'Invalid pinned source commit SHA.'}
$combined=[IO.File]::ReadAllText($combineLock)
if(!$combined.Contains('HDHRProxy commit: '+$commitValue) -or
   !$combined.Contains('HDHRProxy branch: compat/windows-7')){
    Fail 'HDHRProxy source pin mismatch. Rebuild the monorepo from the canonical source.'
}
foreach($win7File in @('installer\win7_tasks.ps1','win7_job.py','win7_preflight.py','tests\test_win7_compat.py')){
    if(!(Test-Path -LiteralPath (Join-Path $hdhr $win7File))){
        Fail ('Missing unified Windows 7 source module: '+$win7File)
    }
}
# Reject older checkout which lacks the Python 3.8 compatibility patch.
$mxfn=Join-Path $hdhr 'epg\mxf_names.py'
if(!(Test-Path $mxfn)){Fail 'HDHRProxy EPG source is incomplete.'}
if([IO.File]::ReadAllText($mxfn).Contains('.removeprefix(')){Fail 'HDHRProxy is missing the Windows 7 Python 3.8 compatibility patch. Use compat/windows-7.'}
Write-Host '[1/4] Preparing original Windows 7 + AIK files with the existing builder...'
& cmd.exe /d /c ('"'+$builder+'"')
if($LASTEXITCODE -ne 0){Fail ('Original Win7 staging builder failed with exit code '+$LASTEXITCODE)}
$oem=Join-Path $stage 'sources\$OEM$\$1'
$destSoftware=Join-Path $oem 'HDHRProxy'
$destFactory=Join-Path $oem 'FactoryAutomation'
if(!(Test-Path (Join-Path $destFactory 'AuditInitialize.ps1'))){Fail 'Base Windows7 build lacks AuditInitialize.ps1.'}
Write-Host '[2/4] Staging the full HDHRProxy source (without Git metadata) into C:\HDHRProxy...'
$null=New-Item -ItemType Directory -Path $destSoftware -Force
& robocopy.exe $hdhr $destSoftware /E /XD '.git' '.github' '__pycache__' /XF 'config.json' '*.log' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
if($LASTEXITCODE -ge 8){Fail ('Copying HDHRProxy failed with robocopy code '+$LASTEXITCODE)}
Copy-Item (Join-Path $assets 'config.json') (Join-Path $destSoftware 'config.json') -Force
if([string]::IsNullOrWhiteSpace($url)){
    $null=New-Item -ItemType Directory -Path (Join-Path $destSoftware 'playlists') -Force
    Copy-Item (Join-Path $assets 'channels.m3u') (Join-Path $destSoftware 'playlists\channels.m3u') -Force
}
Write-Host '[3/4] Adding offline dependencies and Win7-compatible installer...'
$third=Join-Path $destFactory 'ThirdParty'
$null=New-Item -ItemType Directory -Path $third -Force
foreach($name in @('python-3.8.10-amd64.exe','ffmpeg.exe','ffprobe.exe')){Copy-Item (Join-Path $assets $name) (Join-Path $third $name) -Force}
if(Test-Path (Join-Path $assets 'Windows6.1-KB3063858-x64.msu')){Copy-Item (Join-Path $assets 'Windows6.1-KB3063858-x64.msu') (Join-Path $third 'Windows6.1-KB3063858-x64.msu') -Force}
foreach($name in @('Install-HDHRProxy-Win7.ps1','Validate-HDHRProxy-Core-Win7.py','Launch-HDHRProxy-Win7.vbs')){Copy-Item (Join-Path $integration $name) (Join-Path $destFactory $name) -Force}
# Win7 Python 3.8 is installed without modifying PATH, so use dedicated Win7 batch wrappers.
$control=@'
@echo off
setlocal EnableExtensions
set "PYTHON=C:\Program Files\Python38\python.exe"
if not exist "%PYTHON%" (echo Python 3.8 missing. & exit /b 2)
if /I "%~n0"=="stop" goto STOP
if /I "%~n0"=="enable_auto_epg" goto ENABLE
if /I "%~n0"=="disable_auto_epg" goto DISABLE
echo Unsupported Win7 control name.
exit /b 1
:STOP
"%PYTHON%" "%~dp0stop_runtime.py"
exit /b %errorlevel%
:ENABLE
"%PYTHON%" "%~dp0auto_epg.py" initialize
exit /b %errorlevel%
:DISABLE
"%PYTHON%" "%~dp0auto_epg.py" disable
exit /b %errorlevel%
'@
$control=$control -replace "`n","`r`n"
foreach($item in @(@('stop.cmd',$destSoftware),@('enable_auto_epg.cmd',(Join-Path $destSoftware 'epg')),@('disable_auto_epg.cmd',(Join-Path $destSoftware 'epg')))) {
    [IO.File]::WriteAllText((Join-Path $item[1] $item[0]),$control,(New-Object Text.ASCIIEncoding))
}

# Replaces only the *staged* AuditStart.cmd. Original Windows7 Git repo is not altered.
$auditStart=@'
@echo off
setlocal EnableExtensions
set "ROOT=C:\FactoryAutomation"
if not exist "%ROOT%\Logs" mkdir "%ROOT%\Logs"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\AuditInitialize.ps1" > "%ROOT%\Logs\audit-console.txt" 2>&1
if errorlevel 1 goto ERROR_AUDIT
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\Install-HDHRProxy-Win7.ps1" > "%ROOT%\Logs\hdhr-install-console.txt" 2>&1
if errorlevel 1 goto ERROR_HDHR
exit /b 0
:ERROR_AUDIT
echo Windows 7 factory recovery initialization failed. Read C:\FactoryAutomation\Logs\audit-console.txt
pause
exit /b 1
:ERROR_HDHR
echo HDHRProxy automatic installation failed. Read C:\FactoryAutomation\Logs\hdhr-install-console.txt
pause
exit /b 2
'@
[IO.File]::WriteAllText((Join-Path $destFactory 'AuditStart.cmd'),($auditStart -replace "`n","`r`n"),(New-Object Text.ASCIIEncoding))
$continuePath=Join-Path $destFactory 'ContinueAfterDrivers.ps1'
$txt=[IO.File]::ReadAllText($continuePath)
$needle="if(!(Test-Path (`$log+'\audit.ready')))"
$inject="if(!(Test-Path 'C:\HDHRProxy\.win7-unified-installed')){Fail 'HDHRProxy unified runtime was not installed successfully during audit. Stop before Sysprep.'}`r`n"
if(!$txt.Contains($needle)){Fail 'Unexpected Windows7 continuation format; aborting instead of making an unsafe edit.'}
$txt=$txt.Replace($needle,$inject+$needle)
[IO.File]::WriteAllText($continuePath,$txt,(New-Object System.Text.UTF8Encoding($true)))
Write-Host '[4/4] Performing staging consistency checks...'
foreach($f in @(
    (Join-Path $stage 'Win7MergedDisc.tag'),
    (Join-Path $stage 'Autounattend.xml'),
    (Join-Path $destFactory 'AuditStart.cmd'),
    (Join-Path $destFactory 'Install-HDHRProxy-Win7.ps1'),
    (Join-Path $destFactory 'ThirdParty\python-3.8.10-amd64.exe'),
    (Join-Path $destSoftware 'config.json'),
    (Join-Path $destSoftware 'main.py'),
    (Join-Path $destFactory 'CapturePE.wim'),
    (Join-Path $destSoftware 'unified_runtime.py'),
    (Join-Path $destSoftware 'epg\auto_epg.py'),
    (Join-Path $destSoftware 'epg\mapping_1959.csv'))){
    if(!(Test-Path -LiteralPath $f -PathType Leaf)){Fail ('Missing staged file: '+$f)}
}
Write-Host 'READY: use UltraISO to OPEN ORIGINAL Win7 x64 UEFI ISO, MERGE everything from C:\Win7UltraISO_Additions and SAVE AS a new ISO.'
Write-Host 'Do not replace the original sources directory. Check DVD DL size and UEFI El Torito entry.'
Write-Host 'IMPORTANT: config.json and any M3U subscription URL are now inside the DVD; store the DVD securely.'){$pin[$matches[1]]=$matches[2].Trim()}
}
$combined=[IO.File]::ReadAllText($combineLock)
if($pin.Repository -ne 'SkyskiTown/HDHRProxyWMC-IPTV-Enhanced' -or
   $pin.Branch -ne 'compat/windows-7' -or
   $pin.Commit -notmatch '^[a-f0-9]{40}
if(!(Test-Path $mxfn)){Fail 'HDHRProxy EPG source is incomplete.'}
if([IO.File]::ReadAllText($mxfn).Contains('.removeprefix(')){Fail 'HDHRProxy is missing the Windows 7 Python 3.8 compatibility patch. Use fix/win7-python38-validation.'}
Write-Host '[1/4] Preparing original Windows 7 + AIK files with the existing builder...'
& cmd.exe /d /c ('"'+$builder+'"')
if($LASTEXITCODE -ne 0){Fail ('Original Win7 staging builder failed with exit code '+$LASTEXITCODE)}
$oem=Join-Path $stage 'sources\$OEM$\$1'
$destSoftware=Join-Path $oem 'HDHRProxy'
$destFactory=Join-Path $oem 'FactoryAutomation'
if(!(Test-Path (Join-Path $destFactory 'AuditInitialize.ps1'))){Fail 'Base Windows7 build lacks AuditInitialize.ps1.'}
Write-Host '[2/4] Staging the full HDHRProxy source (without Git metadata) into C:\HDHRProxy...'
$null=New-Item -ItemType Directory -Path $destSoftware -Force
& robocopy.exe $hdhr $destSoftware /E /XD '.git' '.github' '__pycache__' /XF 'config.json' '*.log' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
if($LASTEXITCODE -ge 8){Fail ('Copying HDHRProxy failed with robocopy code '+$LASTEXITCODE)}
Copy-Item (Join-Path $assets 'config.json') (Join-Path $destSoftware 'config.json') -Force
if([string]::IsNullOrWhiteSpace($url)){
    $null=New-Item -ItemType Directory -Path (Join-Path $destSoftware 'playlists') -Force
    Copy-Item (Join-Path $assets 'channels.m3u') (Join-Path $destSoftware 'playlists\channels.m3u') -Force
}
Write-Host '[3/4] Adding offline dependencies and Win7-compatible installer...'
$third=Join-Path $destFactory 'ThirdParty'
$null=New-Item -ItemType Directory -Path $third -Force
foreach($name in @('python-3.8.10-amd64.exe','ffmpeg.exe','ffprobe.exe')){Copy-Item (Join-Path $assets $name) (Join-Path $third $name) -Force}
if(Test-Path (Join-Path $assets 'Windows6.1-KB3063858-x64.msu')){Copy-Item (Join-Path $assets 'Windows6.1-KB3063858-x64.msu') (Join-Path $third 'Windows6.1-KB3063858-x64.msu') -Force}
foreach($name in @('Install-HDHRProxy-Win7.ps1','Validate-HDHRProxy-Core-Win7.py','Launch-HDHRProxy-Win7.vbs')){Copy-Item (Join-Path $integration $name) (Join-Path $destFactory $name) -Force}
# Win7 Python 3.8 is installed without modifying PATH, so use dedicated Win7 batch wrappers.
$control=@'
@echo off
setlocal EnableExtensions
set "PYTHON=C:\Program Files\Python38\python.exe"
if not exist "%PYTHON%" (echo Python 3.8 missing. & exit /b 2)
if /I "%~n0"=="stop" goto STOP
if /I "%~n0"=="enable_auto_epg" goto ENABLE
if /I "%~n0"=="disable_auto_epg" goto DISABLE
echo Unsupported Win7 control name.
exit /b 1
:STOP
"%PYTHON%" "%~dp0stop_runtime.py"
exit /b %errorlevel%
:ENABLE
"%PYTHON%" "%~dp0auto_epg.py" initialize
exit /b %errorlevel%
:DISABLE
"%PYTHON%" "%~dp0auto_epg.py" disable
exit /b %errorlevel%
'@
$control=$control -replace "`n","`r`n"
foreach($item in @(@('stop.cmd',$destSoftware),@('enable_auto_epg.cmd',(Join-Path $destSoftware 'epg')),@('disable_auto_epg.cmd',(Join-Path $destSoftware 'epg')))) {
    [IO.File]::WriteAllText((Join-Path $item[1] $item[0]),$control,(New-Object Text.ASCIIEncoding))
}

# Replaces only the *staged* AuditStart.cmd. Original Windows7 Git repo is not altered.
$auditStart=@'
@echo off
setlocal EnableExtensions
set "ROOT=C:\FactoryAutomation"
if not exist "%ROOT%\Logs" mkdir "%ROOT%\Logs"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\AuditInitialize.ps1" > "%ROOT%\Logs\audit-console.txt" 2>&1
if errorlevel 1 goto ERROR_AUDIT
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\Install-HDHRProxy-Win7.ps1" > "%ROOT%\Logs\hdhr-install-console.txt" 2>&1
if errorlevel 1 goto ERROR_HDHR
exit /b 0
:ERROR_AUDIT
echo Windows 7 factory recovery initialization failed. Read C:\FactoryAutomation\Logs\audit-console.txt
pause
exit /b 1
:ERROR_HDHR
echo HDHRProxy automatic installation failed. Read C:\FactoryAutomation\Logs\hdhr-install-console.txt
pause
exit /b 2
'@
[IO.File]::WriteAllText((Join-Path $destFactory 'AuditStart.cmd'),($auditStart -replace "`n","`r`n"),(New-Object Text.ASCIIEncoding))
$continuePath=Join-Path $destFactory 'ContinueAfterDrivers.ps1'
$txt=[IO.File]::ReadAllText($continuePath)
$needle="if(!(Test-Path (`$log+'\audit.ready')))"
$inject="if(!(Test-Path 'C:\HDHRProxy\.win7-unified-installed')){Fail 'HDHRProxy unified runtime was not installed successfully during audit. Stop before Sysprep.'}`r`n"
if(!$txt.Contains($needle)){Fail 'Unexpected Windows7 continuation format; aborting instead of making an unsafe edit.'}
$txt=$txt.Replace($needle,$inject+$needle)
[IO.File]::WriteAllText($continuePath,$txt,(New-Object System.Text.UTF8Encoding($true)))
Write-Host '[4/4] Performing staging consistency checks...'
foreach($f in @(
    (Join-Path $stage 'Win7MergedDisc.tag'),
    (Join-Path $stage 'Autounattend.xml'),
    (Join-Path $destFactory 'AuditStart.cmd'),
    (Join-Path $destFactory 'Install-HDHRProxy-Win7.ps1'),
    (Join-Path $destFactory 'ThirdParty\python-3.8.10-amd64.exe'),
    (Join-Path $destSoftware 'config.json'),
    (Join-Path $destSoftware 'main.py'),
    (Join-Path $destFactory 'CapturePE.wim'),
    (Join-Path $destSoftware 'unified_runtime.py'),
    (Join-Path $destSoftware 'epg\auto_epg.py'),
    (Join-Path $destSoftware 'epg\mapping_1959.csv'))){
    if(!(Test-Path -LiteralPath $f -PathType Leaf)){Fail ('Missing staged file: '+$f)}
}
Write-Host 'READY: use UltraISO to OPEN ORIGINAL Win7 x64 UEFI ISO, MERGE everything from C:\Win7UltraISO_Additions and SAVE AS a new ISO.'
Write-Host 'Do not replace the original sources directory. Check DVD DL size and UEFI El Torito entry.'
Write-Host 'IMPORTANT: config.json and any M3U subscription URL are now inside the DVD; store the DVD securely.' -or
   !$combined.Contains('HDHRProxy commit: '+$pin.Commit) -or
   !$combined.Contains('HDHRProxy branch: '+$pin.Branch)){
    Fail 'HDHRProxy source pin mismatch. Rebuild the monorepo from the canonical source.'
}
foreach($win7File in @('installer\win7_tasks.ps1','win7_job.py','win7_preflight.py','tests\test_win7_compat.py')){
    if(!(Test-Path -LiteralPath (Join-Path $hdhr $win7File))){Fail ('Missing unified Windows 7 source module: '+$win7File)}
}
# Reject older checkout which lacks the Python 3.8 compatibility patch.
$mxfn=Join-Path $hdhr 'epg\mxf_names.py'
if(!(Test-Path $mxfn)){Fail 'HDHRProxy EPG source is incomplete.'}
if([IO.File]::ReadAllText($mxfn).Contains('.removeprefix(')){Fail 'HDHRProxy is missing the Windows 7 Python 3.8 compatibility patch. Use fix/win7-python38-validation.'}
Write-Host '[1/4] Preparing original Windows 7 + AIK files with the existing builder...'
& cmd.exe /d /c ('"'+$builder+'"')
if($LASTEXITCODE -ne 0){Fail ('Original Win7 staging builder failed with exit code '+$LASTEXITCODE)}
$oem=Join-Path $stage 'sources\$OEM$\$1'
$destSoftware=Join-Path $oem 'HDHRProxy'
$destFactory=Join-Path $oem 'FactoryAutomation'
if(!(Test-Path (Join-Path $destFactory 'AuditInitialize.ps1'))){Fail 'Base Windows7 build lacks AuditInitialize.ps1.'}
Write-Host '[2/4] Staging the full HDHRProxy source (without Git metadata) into C:\HDHRProxy...'
$null=New-Item -ItemType Directory -Path $destSoftware -Force
& robocopy.exe $hdhr $destSoftware /E /XD '.git' '.github' '__pycache__' /XF 'config.json' '*.log' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
if($LASTEXITCODE -ge 8){Fail ('Copying HDHRProxy failed with robocopy code '+$LASTEXITCODE)}
Copy-Item (Join-Path $assets 'config.json') (Join-Path $destSoftware 'config.json') -Force
if([string]::IsNullOrWhiteSpace($url)){
    $null=New-Item -ItemType Directory -Path (Join-Path $destSoftware 'playlists') -Force
    Copy-Item (Join-Path $assets 'channels.m3u') (Join-Path $destSoftware 'playlists\channels.m3u') -Force
}
Write-Host '[3/4] Adding offline dependencies and Win7-compatible installer...'
$third=Join-Path $destFactory 'ThirdParty'
$null=New-Item -ItemType Directory -Path $third -Force
foreach($name in @('python-3.8.10-amd64.exe','ffmpeg.exe','ffprobe.exe')){Copy-Item (Join-Path $assets $name) (Join-Path $third $name) -Force}
if(Test-Path (Join-Path $assets 'Windows6.1-KB3063858-x64.msu')){Copy-Item (Join-Path $assets 'Windows6.1-KB3063858-x64.msu') (Join-Path $third 'Windows6.1-KB3063858-x64.msu') -Force}
foreach($name in @('Install-HDHRProxy-Win7.ps1','Validate-HDHRProxy-Core-Win7.py','Launch-HDHRProxy-Win7.vbs')){Copy-Item (Join-Path $integration $name) (Join-Path $destFactory $name) -Force}
# Win7 Python 3.8 is installed without modifying PATH, so use dedicated Win7 batch wrappers.
$control=@'
@echo off
setlocal EnableExtensions
set "PYTHON=C:\Program Files\Python38\python.exe"
if not exist "%PYTHON%" (echo Python 3.8 missing. & exit /b 2)
if /I "%~n0"=="stop" goto STOP
if /I "%~n0"=="enable_auto_epg" goto ENABLE
if /I "%~n0"=="disable_auto_epg" goto DISABLE
echo Unsupported Win7 control name.
exit /b 1
:STOP
"%PYTHON%" "%~dp0stop_runtime.py"
exit /b %errorlevel%
:ENABLE
"%PYTHON%" "%~dp0auto_epg.py" initialize
exit /b %errorlevel%
:DISABLE
"%PYTHON%" "%~dp0auto_epg.py" disable
exit /b %errorlevel%
'@
$control=$control -replace "`n","`r`n"
foreach($item in @(@('stop.cmd',$destSoftware),@('enable_auto_epg.cmd',(Join-Path $destSoftware 'epg')),@('disable_auto_epg.cmd',(Join-Path $destSoftware 'epg')))) {
    [IO.File]::WriteAllText((Join-Path $item[1] $item[0]),$control,(New-Object Text.ASCIIEncoding))
}

# Replaces only the *staged* AuditStart.cmd. Original Windows7 Git repo is not altered.
$auditStart=@'
@echo off
setlocal EnableExtensions
set "ROOT=C:\FactoryAutomation"
if not exist "%ROOT%\Logs" mkdir "%ROOT%\Logs"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\AuditInitialize.ps1" > "%ROOT%\Logs\audit-console.txt" 2>&1
if errorlevel 1 goto ERROR_AUDIT
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%\Install-HDHRProxy-Win7.ps1" > "%ROOT%\Logs\hdhr-install-console.txt" 2>&1
if errorlevel 1 goto ERROR_HDHR
exit /b 0
:ERROR_AUDIT
echo Windows 7 factory recovery initialization failed. Read C:\FactoryAutomation\Logs\audit-console.txt
pause
exit /b 1
:ERROR_HDHR
echo HDHRProxy automatic installation failed. Read C:\FactoryAutomation\Logs\hdhr-install-console.txt
pause
exit /b 2
'@
[IO.File]::WriteAllText((Join-Path $destFactory 'AuditStart.cmd'),($auditStart -replace "`n","`r`n"),(New-Object Text.ASCIIEncoding))
$continuePath=Join-Path $destFactory 'ContinueAfterDrivers.ps1'
$txt=[IO.File]::ReadAllText($continuePath)
$needle="if(!(Test-Path (`$log+'\audit.ready')))"
$inject="if(!(Test-Path 'C:\HDHRProxy\.win7-unified-installed')){Fail 'HDHRProxy unified runtime was not installed successfully during audit. Stop before Sysprep.'}`r`n"
if(!$txt.Contains($needle)){Fail 'Unexpected Windows7 continuation format; aborting instead of making an unsafe edit.'}
$txt=$txt.Replace($needle,$inject+$needle)
[IO.File]::WriteAllText($continuePath,$txt,(New-Object System.Text.UTF8Encoding($true)))
Write-Host '[4/4] Performing staging consistency checks...'
foreach($f in @(
    (Join-Path $stage 'Win7MergedDisc.tag'),
    (Join-Path $stage 'Autounattend.xml'),
    (Join-Path $destFactory 'AuditStart.cmd'),
    (Join-Path $destFactory 'Install-HDHRProxy-Win7.ps1'),
    (Join-Path $destFactory 'ThirdParty\python-3.8.10-amd64.exe'),
    (Join-Path $destSoftware 'config.json'),
    (Join-Path $destSoftware 'main.py'),
    (Join-Path $destFactory 'CapturePE.wim'),
    (Join-Path $destSoftware 'unified_runtime.py'),
    (Join-Path $destSoftware 'epg\auto_epg.py'),
    (Join-Path $destSoftware 'epg\mapping_1959.csv'))){
    if(!(Test-Path -LiteralPath $f -PathType Leaf)){Fail ('Missing staged file: '+$f)}
}
Write-Host 'READY: use UltraISO to OPEN ORIGINAL Win7 x64 UEFI ISO, MERGE everything from C:\Win7UltraISO_Additions and SAVE AS a new ISO.'
Write-Host 'Do not replace the original sources directory. Check DVD DL size and UEFI El Torito entry.'
Write-Host 'IMPORTANT: config.json and any M3U subscription URL are now inside the DVD; store the DVD securely.'