# Windows 7 SP1 x64, PowerShell 2.0. Installs bundled HDHRProxy + unified EPG runtime.
# Executes automatically in Audit Mode after recovery preparation. No user prompts.
$ErrorActionPreference = 'Stop'
function Fail([string]$message) { throw ('HDHRProxy Win7: ' + $message) }
$root = 'C:\HDHRProxy'
$factory = 'C:\FactoryAutomation'
$logs = Join-Path $factory 'Logs'
$assets = Join-Path $factory 'ThirdParty'
$pythonHome = 'C:\Program Files\Python38'
$python = Join-Path $pythonHome 'python.exe'
$pythonw = Join-Path $pythonHome 'pythonw.exe'
$marker = Join-Path $root '.win7-unified-installed'
$taskName = 'TH67 HDHRProxy Unified Runtime'
$taskFile = Join-Path $factory 'HDHRProxy-Win7-Task.xml'
if (!(Test-Path $logs)) { [void](New-Item -ItemType Directory -Path $logs -Force) }
if (!(Test-Path (Join-Path $logs 'audit.ready'))) { Fail 'Recovery initialisation is incomplete.' }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Fail 'Must run elevated.' }
$os = Get-WmiObject Win32_OperatingSystem
if (!$os -or $os.Version -notmatch '^6\.1\.' -or $os.OSArchitecture -notmatch '64') { Fail 'Requires Windows 7 x64.' }
$required = @('main.py', 'unified_runtime.py', 'runtime_common.py', 'epg_schedule.py', 'epg\auto_epg.py', 'epg\mxf_names.py', 'epg\mapping_1959.csv', 'config.json')
foreach ($p in $required) { if (!(Test-Path (Join-Path $root $p))) { Fail ('Required project file is missing: ' + $p) } }
foreach ($p in @('python-3.8.10-amd64.exe', 'ffmpeg.exe', 'ffprobe.exe', 'ndp48-x86-x64-allos-enu.exe', 'epg123Setup_v1.8.4.3.exe')) {
    if (!(Test-Path (Join-Path $assets $p))) { Fail ('Offline dependency is missing: ' + $p) }
}
# One pinned baseline for both repositories. Win7 uses its native PowerShell 2.0.
if ($PSVersionTable.PSVersion.Major -lt 2) { Fail 'Requires Windows PowerShell 2.0.' }
$netKey = 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full'
$net = Get-ItemProperty -LiteralPath $netKey -ErrorAction SilentlyContinue
if (!$net -or [int]$net.Release -lt 528040) {
    Write-Host 'Installing offline .NET Framework 4.8.'
    $netSetup = Join-Path $assets 'ndp48-x86-x64-allos-enu.exe'
    $netProcess = Start-Process -FilePath $netSetup -ArgumentList @('/q','/norestart') -Wait -PassThru
    if ($netProcess.ExitCode -eq 3010) { Fail '.NET 4.8 requires restart. Reboot into Audit Mode, then run AuditStart.cmd again.' }
    if ($netProcess.ExitCode -ne 0) { Fail ('The .NET 4.8 installer failed: '+$netProcess.ExitCode+'. Check Windows 7 SHA-2 prerequisites.') }
    $net = Get-ItemProperty -LiteralPath $netKey -ErrorAction SilentlyContinue
    if (!$net -or [int]$net.Release -lt 528040) { Fail '.NET 4.8 version check failed.' }
}
$epgClient = $null
$epgRoots = @($env:ProgramFiles, [Environment]::GetEnvironmentVariable('ProgramFiles(x86)'))
foreach ($folder in $epgRoots) {
    if ($folder) {
        $candidate = Join-Path $folder 'epg123\epg123Client.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { $epgClient = $candidate; break }
    }
}
if (!$epgClient) {
    Write-Host 'Installing EPG123 1.8.4.3 Client Only.'
    $epgSetup = Join-Path $assets 'epg123Setup_v1.8.4.3.exe'
    $epgResult = Start-Process -FilePath $epgSetup -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/SP-','/TYPE=client') -Wait -PassThru
    if ($epgResult.ExitCode -ne 0) { Fail ('EPG123 Client Only setup failed: '+$epgResult.ExitCode) }
    foreach ($folder in $epgRoots) {
        if ($folder) {
            $candidate = Join-Path $folder 'epg123\epg123Client.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $epgClient = $candidate; break }
        }
    }
    if (!$epgClient) { Fail 'EPG123 Client Only executable missing after installation.' }
}
$epgInfo = (Get-Item -LiteralPath $epgClient).VersionInfo
$epgProduct = [string]$epgInfo.ProductVersion
$epgFile = [string]$epgInfo.FileVersion
if ($epgProduct -notmatch '^1\.8\.4\.3(?:\.|$)' -and $epgFile -notmatch '^1\.8\.4\.3(?:\.|$)') {
    Fail ('Cannot confirm pinned EPG123 1.8.4.3 version: '+$epgProduct+' / '+$epgFile)
}

# Idempotent during repeated Audit logons: avoid reinstalling or rewriting the task.
if (Test-Path $marker) {
    foreach ($p in @($python, $pythonw, (Join-Path $root 'ffmpeg.exe'), (Join-Path $root 'ffprobe.exe'))) {
        if (!(Test-Path $p)) { Fail ('Installation marker exists but runtime file is missing: ' + $p) }
    }
    & schtasks.exe /query /tn $taskName > (Join-Path $logs 'hdhr-task-existing.log') 2>&1
    if ($LASTEXITCODE -ne 0) { Fail 'Installation marker exists but scheduled task is missing.' }
    Write-Host 'OK: HDHRProxy unified runtime already installed and verified; preserving existing state.'
    exit 0
}
# Optional offline Windows 7 loader update (KB3063858 supersedes KB2533623).
# It may be required for the official Python 3.8 installation to start.
$kb = Join-Path $assets 'Windows6.1-KB3063858-x64.msu'
if (!(Test-Path $python) -and (Test-Path $kb)) {
    Write-Host 'Applying supplied Windows 7 loader update.'
    $update = Start-Process -FilePath 'C:\Windows\System32\wusa.exe' -ArgumentList @('"' + $kb + '"', '/quiet', '/norestart') -Wait -PassThru
    if ($update.ExitCode -eq 3010) {
        Write-Host 'Reboot required before installing Python. Audit initialization will resume on next Audit logon.'
        & shutdown.exe /r /t 15
        exit 3010
    }
    if ($update.ExitCode -ne 0 -and $update.ExitCode -ne 2359302) { Fail ('Windows update failed: ' + $update.ExitCode) }
}
if (!(Test-Path $python)) {
    $installer = Join-Path $assets 'python-3.8.10-amd64.exe'
    Write-Host 'Installing Python 3.8.10 x64 silently.'
    $args = @('/quiet', 'InstallAllUsers=1', 'Include_pip=0', 'Include_test=0', 'PrependPath=0', ('TargetDir="' + $pythonHome + '"'))
    $process = Start-Process -FilePath $installer -ArgumentList $args -Wait -PassThru
    if ($process.ExitCode -eq 3010) { Fail 'Python requires a restart. Restart in Audit Mode, then rerun audit setup.' }
    if ($process.ExitCode -ne 0) { Fail ('Python installer failed with code ' + $process.ExitCode) }
}
if (!(Test-Path $python) -or !(Test-Path $pythonw)) { Fail 'Python runtime is incomplete.' }
& $python -c 'import sys; assert sys.version_info[:3] == (3, 8, 10)'
if ($LASTEXITCODE -ne 0) { Fail 'Expected the official Python 3.8.10 runtime.' }
foreach ($p in @('ffmpeg.exe', 'ffprobe.exe')) {
    $src = Join-Path $assets $p
    $dst = Join-Path $root $p
    Copy-Item -LiteralPath $src -Destination $dst -Force
    $srcHash = [System.Security.Cryptography.SHA256]::Create()
    try {
        $srcStream = [System.IO.File]::OpenRead($src)
        try { $s = [BitConverter]::ToString($srcHash.ComputeHash($srcStream)) } finally { $srcStream.Dispose() }
        $dstStream = [System.IO.File]::OpenRead($dst)
        try { $d = [BitConverter]::ToString($srcHash.ComputeHash($dstStream)) } finally { $dstStream.Dispose() }
        if ($s -ne $d) { Fail ('Binary checksum mismatch: ' + $p) }
    } finally { $srcHash.Dispose() }
    $result = Start-Process -FilePath $dst -ArgumentList '-version' -Wait -PassThru -RedirectStandardOutput (Join-Path $logs ($p + '.version.txt')) -RedirectStandardError (Join-Path $logs ($p + '.stderr.txt'))
    if ($result.ExitCode -ne 0) { Fail ($p + ' could not execute on this Windows 7 installation.') }
}
# Verify that the FFmpeg/FFprobe 7.0.1 pair can encode on this Win7 OS.
if (!(Test-Path (Join-Path $root 'win7_preflight.py'))) { Fail 'FFmpeg version/codec preflight module missing.' }
& $python (Join-Path $root 'win7_preflight.py') (Join-Path $root 'ffmpeg.exe') (Join-Path $root 'ffprobe.exe')
if ($LASTEXITCODE -ne 0) { Fail 'FFmpeg/FFprobe 7.0.1 codec smoke test failed on this Windows 7 system.' }
Write-Host 'Compiling and validating the complete proxy and EPG Python 3.8 code.'
& $python -m compileall -q $root
if ($LASTEXITCODE -ne 0) { Fail 'Python 3.8 compileall failed.' }
& $python (Join-Path $factory 'Validate-HDHRProxy-Core-Win7.py')
if ($LASTEXITCODE -ne 0) { Fail 'HDHRProxy core/configuration preflight failed.' }
if (!(Test-Path (Join-Path $factory 'Launch-HDHRProxy-Win7.vbs'))) { Fail 'Launcher missing.' }
Copy-Item -LiteralPath (Join-Path $factory 'Launch-HDHRProxy-Win7.vbs') -Destination (Join-Path $root 'Launch-HDHRProxy-Win7.vbs') -Force
# Win7 supports Task Scheduler 2.0 / schtasks.exe, but not Windows 8 ScheduledTasks PowerShell cmdlets.
# Group principal S-1-5-32-544 allows any administrator's FIRST real OOBE login,
# without retaining the temporary Audit Administrator account in the task.
# Launcher checks ImageState==IMAGE_STATE_COMPLETE, preventing Audit launch.
$taskTemplate = @'
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>Win7 HDHRProxy unified proxy and EPG runtime (after OOBE).</Description></RegistrationInfo>
  <Triggers><LogonTrigger><Enabled>true</Enabled></LogonTrigger></Triggers>
  <Principals><Principal id="Author"><GroupId>S-1-5-32-544</GroupId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>false</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author"><Exec>
    <Command>C:\Windows\System32\wscript.exe</Command>
    <Arguments>//B "C:\HDHRProxy\Launch-HDHRProxy-Win7.vbs"</Arguments>
    <WorkingDirectory>C:\HDHRProxy</WorkingDirectory>
  </Exec></Actions>
</Task>
'@
[System.IO.File]::WriteAllText($taskFile, $taskTemplate.Trim(), [System.Text.Encoding]::Unicode)
& schtasks.exe /query /tn $taskName 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) { Fail 'An existing unified runtime task exists. Refusing to overwrite without inspection.' }
& schtasks.exe /create /tn $taskName /xml $taskFile /f > (Join-Path $logs 'hdhr-schtasks-register.log') 2>&1
if ($LASTEXITCODE -ne 0) { Fail 'Windows 7 Task Scheduler refused the task XML.' }
& schtasks.exe /query /tn $taskName > (Join-Path $logs 'hdhr-schtasks-query.log') 2>&1
if ($LASTEXITCODE -ne 0) { Fail 'Registered unified runtime task is missing.' }
# EPG approval rules, original mapping data, MCE state and user-owned configuration remain untouched.
# Unified runtime checks proxy readiness BEFORE running any EPG work.
[System.IO.File]::WriteAllText($marker, 'WIN7_HDHRPROXY_UNIFIED_INSTALLED;EPG_APPROVAL_STATE_PRESERVED')
[System.IO.File]::WriteAllText((Join-Path $logs 'hdhr-install.ready'), 'UNIFIED_READY')
Write-Host 'OK: HDHRProxy + EPG Python 3.8 code deployed. Startup task uses Windows 7 Task Scheduler.'
Write-Host 'NOTE: EPG auto-import remains gated by the original project approval and MCE readiness rules.'