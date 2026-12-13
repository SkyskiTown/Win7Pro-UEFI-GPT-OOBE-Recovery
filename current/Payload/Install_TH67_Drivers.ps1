param([switch]$ValidateOnly,[string]$PackPath)
$ErrorActionPreference='Stop'
$root='C:\FactoryAutomation'
$log=Join-Path $root 'Logs\TH67Drivers'
$ids=@('01_Chipset','02_Intel_ME','03_Intel_RST','04_Renesas_USB3','05_Realtek_LAN','06_Realtek_Audio','07_Intel_Graphics','08_ITE_CIR')
function Hash-File([string]$path){
    $h=[Security.Cryptography.SHA256]::Create()
    $f=[IO.File]::OpenRead($path)
    try { return [BitConverter]::ToString($h.ComputeHash($f)).Replace('-','') }
    finally { $f.Dispose();$h.Clear() }
}
function Get-Pack([string]$dir){
    $dir=[IO.Path]::GetFullPath($dir).TrimEnd('\')
    $manifest=Join-Path $dir 'DriverManifest.csv'
    if(!(Test-Path -LiteralPath $manifest -PathType Leaf)){throw 'Missing DriverManifest.csv; obtain and review every original package first.'}
    $rows=@(ConvertFrom-Csv -InputObject ([IO.File]::ReadAllText($manifest)))
    if($rows.Count -ne $ids.Count){throw 'Expected all eight driver categories in order.'}
    for($i=0;$i -lt $ids.Count;$i++){
        $r=$rows[$i]
        if($r.Id -cne $ids[$i] -or $r.Reviewed -cne 'YES'){throw ('Unreviewed or unordered category: '+$ids[$i])}
        if([string]::IsNullOrEmpty($r.Installer) -or [string]::IsNullOrEmpty($r.Arguments) -or [string]::IsNullOrEmpty($r.Evidence) -or $r.SHA256 -notmatch '^[0-9a-fA-F]{64}$'){throw ('Incomplete manifest: '+$r.Id)}
        if($r.RebootAfter -ne 'YES' -and $r.RebootAfter -ne 'NO'){throw ('RebootAfter must be YES or NO: '+$r.Id)}
        if($r.Installer -notmatch ('^'+[regex]::Escape($r.Id)+'\\[^:]+\.((exe)|(msi))$')){throw ('Installer must be an EXE or MSI in its own package directory: '+$r.Id)}
        $full=[IO.Path]::GetFullPath((Join-Path $dir $r.Installer))
        if(!$full.StartsWith(($dir+'\'+$r.Id+'\'),[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe installer path'}
        if(!(Test-Path -LiteralPath $full -PathType Leaf)){throw ('Missing installer: '+$full)}
        if((Hash-File $full) -ne $r.SHA256){throw ('Installer SHA256 mismatch: '+$r.Id)}
        if(@('03_Intel_RST','07_Intel_Graphics','08_ITE_CIR') -contains $r.Id -and [string]::IsNullOrEmpty($r.HardwareIdRegex)){throw ('Hardware ID condition required: '+$r.Id)}
        if($r.HardwareIdRegex){$null=[regex]$r.HardwareIdRegex}
        if($r.Arguments -match '(?i)(/forcerestart|REBOOT=Force|/restart\b)'){throw ('Forced restart forbidden: '+$r.Id)}
        if($full -match '\.msi$' -and ($r.Arguments -notmatch '(?i)(/qn\b|/quiet\b)' -or $r.Arguments -notmatch '(?i)(/norestart\b|REBOOT=ReallySuppress)')){throw ('MSI must be silent and suppress restart: '+$r.Id)}
    }
    return $rows
}
try{
    if($ValidateOnly){$null=Get-Pack $PackPath;Write-Host 'PASS: reviewed driver manifest and installer hashes';exit 0}
    if(!(Test-Path (Join-Path $root 'TH67FullDrivers.required'))){exit 0}
    if(!(Test-Path (Join-Path $root 'Logs\audit.ready'))){throw 'Audit preparation is incomplete.'}
    $os=Get-WmiObject Win32_OperatingSystem
    if($os.Version -ne '6.1.7601' -or $os.OSArchitecture -notmatch '64' -or $os.ProductType -ne 1){throw 'Requires Windows 7 SP1 x64.'}
    $board=Get-WmiObject Win32_BaseBoard
    if($board.Product -notmatch '^TH67\+\s*$'){throw 'Wrong motherboard; TH67+ required.'}
    if($board.Version -match '^\s*(?:VER\.?\s*)?6\.\d+\s*$' -and $board.Version -notmatch '6\.1\s*$'){throw 'Reported PCB revision is not 6.1.'}
    # Some firmware does not report PCB revision; physical 6.1 confirmation is mandatory at build time.
    $setup=Get-ItemProperty 'HKLM:\SYSTEM\Setup'
    if($setup.AuditInProgress -ne 1){throw 'Audit Mode required.'}
    [void][IO.Directory]::CreateDirectory($log)
    $media=@([IO.DriveInfo]::GetDrives() | Where-Object {$_.DriveType -eq 'CDRom' -and $_.IsReady -and (Test-Path ($_.Name+'Win7MergedDisc.tag')) -and (Test-Path ($_.Name+'TH67Drivers\DriverManifest.csv'))})
    if($media.Count -ne 1){throw 'Exactly one prepared driver DVD required.'}
    $PackPath=$media[0].Name+'TH67Drivers'
    $rows=@(Get-Pack $PackPath)
    $manifestHash=Hash-File (Join-Path $PackPath 'DriverManifest.csv')
    $bound=Join-Path $log 'manifest.sha256'
    if(Test-Path $bound){if((Get-Content $bound | Select-Object -First 1) -ne $manifestHash){throw 'Manifest changed since deployment started.'}}
    else{[IO.File]::WriteAllText($bound,$manifestHash)}
    $pending=Join-Path $log 'reboot.pending'
    $boot=[string]$os.LastBootUpTime
    if(Test-Path $pending){if((Get-Content $pending | Select-Object -First 1) -eq $boot){exit 2};Remove-Item $pending -Force}
    foreach($r in $rows){
        $hardware=@(Get-WmiObject Win32_PnPEntity | ForEach-Object {$_.HardwareID})
        $done=Join-Path $log ($r.Id+'.done')
        $running=Join-Path $log ($r.Id+'.running')
        if(Test-Path $running){throw ('Interrupted or failed package; inspect before retrying: '+$r.Id)}
        if(Test-Path $done){continue}
        if($r.HardwareIdRegex -and !(@($hardware | Where-Object {$_ -match $r.HardwareIdRegex}).Count)){
            [IO.File]::WriteAllText($done,'NOT_APPLICABLE: hardware ID absent')
            continue
        }
        # Copy the full original package to a writable scratch directory; never install from a partial INF-only copy.
        $cache=Join-Path $root 'TH67DriverScratch'
        $local=Join-Path $cache $r.Id
        if(Test-Path $local){throw ('Stale package scratch directory; inspect before retry: '+$local)}
        [void][IO.Directory]::CreateDirectory($local)
        [IO.File]::WriteAllText($running,('START '+(Get-Date -Format o)))
        & robocopy.exe (Join-Path $PackPath $r.Id) $local /E /R:1 /W:1 /XJ /NFL /NDL
        if($LASTEXITCODE -ge 8){throw ('Package copy failed: '+$r.Id)}
        $exe=Join-Path $cache $r.Installer
        if((Hash-File $exe) -ne $r.SHA256){throw ('Local installer hash mismatch: '+$r.Id)}
        $work=Split-Path -Parent $exe
        $argsLine=$r.Arguments
        if($exe -match '\.msi$'){$argsLine='/i "'+$exe+'" '+$argsLine;$exe=Join-Path $env:SystemRoot 'System32\msiexec.exe'}
        $proc=Start-Process -FilePath $exe -ArgumentList $argsLine -WorkingDirectory $work -Wait -PassThru
        $rc=$proc.ExitCode
        Add-Content -LiteralPath (Join-Path $log 'install.log') -Value ($r.Id+' exit='+$rc)
        if($rc -ne 0 -and $rc -ne 3010){throw ('Installer failure or unexpected restart: '+$r.Id+' / '+$rc)}
        [IO.File]::WriteAllText($done,('INSTALLED: '+$rc))
        Remove-Item $local -Recurse -Force
        Remove-Item $running -Force
        if($rc -eq 3010 -or $r.RebootAfter -eq 'YES'){[IO.File]::WriteAllText($pending,$boot);exit 2}
    }
    Get-WmiObject Win32_PnPEntity | Select-Object Name,PNPDeviceID,ConfigManagerErrorCode | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $log 'devices.csv')
    $problems=@(Get-WmiObject Win32_PnPEntity | Where-Object {$_.ConfigManagerErrorCode -ne 0 -and $_.ConfigManagerErrorCode -ne 22})
    if($problems.Count){throw 'Device errors remain; inspect devices.csv before sealing.'}
    $cache=Join-Path $root 'TH67DriverScratch'
    if(Test-Path $cache){if(@(Get-ChildItem -LiteralPath $cache -Force).Count){throw 'Driver scratch files remain; inspect before sealing.'};Remove-Item -LiteralPath $cache -Force}
    [IO.File]::WriteAllText((Join-Path $log 'all-drivers.done'),'ALL APPLICABLE INSTALLERS COMPLETED; REVIEW CONTROLS AND HARDWARE')
    exit 0
}catch{Write-Host ('TH67 driver deployment FAILED: '+$_.Exception.Message);exit 3}
