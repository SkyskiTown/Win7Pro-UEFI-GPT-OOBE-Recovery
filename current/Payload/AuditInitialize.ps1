$ErrorActionPreference='Stop'
$root='C:\FactoryAutomation'
$log=Join-Path $root 'Logs'
New-Item $log -ItemType Directory -ErrorAction SilentlyContinue | Out-Null
function Stop-Stage($message){ Write-Host ('FATAL: '+$message); throw $message }
function Invoke-Diskpart([string]$commands,[string]$name){
    $script=Join-Path $log ($name+'.txt'); $out=Join-Path $log ($name+'.log')
    [System.IO.File]::WriteAllText($script,$commands,[System.Text.Encoding]::ASCII)
    $p=Start-Process -FilePath "$env:SystemRoot\System32\diskpart.exe" -ArgumentList ('/s "'+$script+'"') -Wait -PassThru -RedirectStandardOutput $out
    if($p.ExitCode -ne 0){Stop-Stage ('DiskPart '+$name+' returned '+$p.ExitCode)}
}
$desktop=Join-Path $env:USERPROFILE 'Desktop'
if(!(Test-Path $desktop)){New-Item -ItemType Directory $desktop | Out-Null}
# Desktop Chinese name is written as a UTF-16 script so it is not damaged by CMD code pages.
Copy-Item "$root\Continue_After_Drivers.cmd" (Join-Path $desktop '驱动安装完成后继续.cmd') -Force
if(Test-Path "$root\Logs\audit.ready") {
    if(!(Test-Path 'R:\FACTORYREC.marker') -or !(Test-Path 'R:\RecoveryImage\install.wim')){Stop-Stage 'audit.ready exists but recovery payload is missing.'}
    Write-Host 'Audit preparation already completed.';exit 0
}
if(!(Test-Path "$root\CapturePE.wim")){ Stop-Stage 'Custom CapturePE.wim missing from the installed payload.' }
if(!(Test-Path "$root\boot.sdi")){ Stop-Stage 'boot.sdi missing from the installed payload.' }
# Windows 7 may store Winre.wim under System32\Recovery or C:\Recovery\{GUID}.
$winre='C:\Windows\System32\Recovery\Winre.wim'
if(!(Test-Path $winre)){
    $found=@(Get-ChildItem 'C:\Recovery' -Filter 'Winre.wim' -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { !$_.PSIsContainer })
    if($found.Count -eq 1){$winre=$found[0].FullName}
}
if(!(Test-Path $winre)){Stop-Stage 'Windows 7 Winre.wim not found. Stopping before disk changes.'}
# Find and validate the prepared optical disc before preparing recovery files.
$media=$null
foreach($d in [System.IO.DriveInfo]::GetDrives()){
    if($d.DriveType -eq [System.IO.DriveType]::CDRom -and $d.IsReady -and
       (Test-Path ($d.Name+'Win7MergedDisc.tag')) -and
       (Test-Path ($d.Name+'sources\install.wim'))){$media=$d.Name;break}
}
if(!$media){Stop-Stage 'Prepared Windows 7 DVD with Win7MergedDisc.tag and sources\install.wim not found. No disk changes made.'}
$src=$media+'sources\install.wim'
if((Get-Item $src).Length -lt 100MB){Stop-Stage 'DVD install.wim is unexpectedly small; aborting.'}
$sys=Get-WmiObject Win32_OperatingSystem
if($sys.OSArchitecture -notmatch '64'){Stop-Stage 'Requires 64-bit Windows.'}
$disk=Get-WmiObject Win32_DiskDrive -Filter 'Index=0'
if(!$disk){Stop-Stage 'Disk 0 not found.'}
if($disk.InterfaceType -eq 'USB'){Stop-Stage 'Disk 0 appears to be a USB device.'}
$disks=@(Get-WmiObject Win32_DiskDrive)
if($disks.Count -ne 1){Stop-Stage 'Expected exactly one physical disk. Disconnect other disks and review before continuing.'}
# DiskPart sees the MSR even when Win32_DiskPartition omits it.
function Get-PartitionDetail([int]$number){
    $inputFile=Join-Path $log ('partition-'+$number+'.txt')
    [IO.File]::WriteAllText($inputFile,("select disk 0`r`nselect partition "+$number+"`r`ndetail partition`r`n"),[Text.Encoding]::ASCII)
    $result=(& diskpart.exe /s $inputFile | Out-String)
    $rc=$LASTEXITCODE
    $result | Out-File (Join-Path $log ('partition-'+$number+'.log'))
    if($rc -ne 0){throw ('DiskPart detail failed: '+$number)}
    return $result
}
function Assert-FactoryLayout{
    $inputFile=Join-Path $log 'partition-list.txt'
    [IO.File]::WriteAllText($inputFile,"select disk 0`r`nlist partition`r`n",[Text.Encoding]::ASCII)
    $result=(& diskpart.exe /s $inputFile | Out-String)
    $rc=$LASTEXITCODE
    $result | Out-File (Join-Path $log 'partition-list.log')
    $rows=[regex]::Matches($result,'(?m)^\s*\*?\s*(?:Partition|分区)\s+(\d+)\s+[^\r\n]+')
    if($rc -ne 0 -or $rows.Count -ne 4){throw 'Expected 4 pre-created GPT partitions (DiskPart).'}
    for($i=0;$i -lt 4;$i++){if([int]$rows[$i].Groups[1].Value -ne ($i+1)){throw 'Unexpected partition number.'}}
    $types=@('c12a7328-f81f-11d2-ba4b-00a0c93ec93b','e3c9e316-0b5c-4db8-817d-f92df00215ae','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7')
    for($i=1;$i -le 4;$i++){
        $detail=Get-PartitionDetail $i
        if($detail -notmatch $types[$i-1]){throw ('Unexpected GPT partition type: '+$i)}
        if($i -eq 3 -and $detail -notmatch '(?m)^\s*\*?\s*(?:Volume|卷)\s+\d+\s+C\s'){throw 'C: is not Disk 0 partition 3.'}
    }
}
Assert-FactoryLayout
$parts=@(Get-WmiObject Win32_DiskPartition -Filter 'DiskIndex=0' | Sort-Object StartingOffset)
if($parts.Count -lt 2){Stop-Stage 'WMI data partitions missing.'}
foreach($p in $parts){if(([int64]$p.StartingOffset % 1048576) -ne 0){Stop-Stage 'A partition is not aligned on a 1 MiB boundary.'}}
$c=Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='C:'"
if(!$c -or $c.DriveType -ne 3){Stop-Stage 'C: is not a local fixed Windows drive.'}
if([int64]$c.Size -lt 68GB){Stop-Stage 'C: too small for this 32 GiB recovery layout.'}
if(!(Test-Path 'C:\Windows\System32\Sysprep\Sysprep.exe')){Stop-Stage 'Windows audit installation not recognized.'}
$recovery=$parts[$parts.Count-1]
$windows=$parts[$parts.Count-2]
if($recovery.Size -ne 32GB){Stop-Stage 'Partition 4 is not the pre-created 32 GiB Recovery partition.'}
$cLinks=@($windows.GetRelated('Win32_LogicalDisk'))
if($cLinks.Count -ne 1 -or $cLinks[0].DeviceID -ne 'C:'){Stop-Stage 'C: is not Disk 0 partition 3.'}
$rLinks=@($recovery.GetRelated('Win32_LogicalDisk'))
if($rLinks.Count -gt 1){Stop-Stage 'Unexpected multiple drive letters on partition 4.'}
if($rLinks.Count -eq 1){
    if($rLinks[0].VolumeName -ne 'FACTORYREC' -or $rLinks[0].FileSystem -ne 'NTFS'){Stop-Stage 'Partition 4 label or filesystem mismatch.'}
    if($rLinks[0].DeviceID -ne 'R:'){
        if((Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='R:'") -or (Test-Path 'R:\')){Stop-Stage 'R: is occupied by another volume.'}
        $oldLetter=$rLinks[0].DeviceID.Substring(0,1)
        Invoke-Diskpart ("select disk 0`r`nselect partition 4`r`nremove letter=$oldLetter`r`nassign letter=R`r`n") 'map-recovery'
    }
}else{
    if((Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='R:'") -or (Test-Path 'R:\')){Stop-Stage 'R: is occupied by another volume.'}
    Invoke-Diskpart "select disk 0`r`nselect partition 4`r`nassign letter=R`r`n" 'map-recovery'
}
Start-Sleep -Seconds 2
$parts=@(Get-WmiObject Win32_DiskPartition -Filter 'DiskIndex=0' | Sort-Object StartingOffset)
Assert-FactoryLayout
$recovery=$parts[$parts.Count-1]
if((Get-PartitionDetail 4) -notmatch '(?m)^\s*\*?\s*(?:Volume|卷)\s+\d+\s+R\s'){Stop-Stage 'R: is not Disk 0 partition 4.'}
$rLinks=@($recovery.GetRelated('Win32_LogicalDisk'))
if($rLinks.Count -ne 1 -or $rLinks[0].DeviceID -ne 'R:' -or $rLinks[0].VolumeName -ne 'FACTORYREC' -or $rLinks[0].FileSystem -ne 'NTFS' -or !(Test-Path 'R:\')){Stop-Stage 'R: is not the expected pre-created Recovery volume.'}
Write-Host 'Using pre-created Recovery partition; no resize or format performed.'
New-Item 'R:\Recovery\WindowsRE' -ItemType Directory -Force | Out-Null
New-Item 'R:\RecoveryImage' -ItemType Directory -Force | Out-Null
New-Item 'R:\FactoryTools' -ItemType Directory -Force | Out-Null
[System.IO.File]::WriteAllText('R:\FACTORYREC.marker','WIN7PRO_FACTORYREC_V1')
Copy-Item $winre 'R:\Recovery\WindowsRE\Winre.wim' -Force
Copy-Item "$root\CapturePE.wim" 'R:\FactoryTools\CapturePE.wim' -Force
# Capture PE owns its SDI; Windows RE may move its own files on enable.
Copy-Item "$root\boot.sdi" 'R:\FactoryTools\boot.sdi' -Force
# Windows 7 reagentc registration uses WinRE and OS image folder paths.
# A temporary original install.wim is needed before offline factory image capture.
if([int64](Get-Item $src).Length -ge ([int64](Get-WmiObject Win32_LogicalDisk -Filter "DeviceID='R:'").FreeSpace-500MB)) {Stop-Stage 'Insufficient recovery space for stock install.wim.'}
Copy-Item $src 'R:\RecoveryImage\install.wim' -Force
if((Get-Item 'R:\RecoveryImage\install.wim').Length -ne (Get-Item $src).Length){Stop-Stage 'Original install.wim copy length mismatch.'}
# A pre-existing RE registration can prevent relocation. Disable first if it is enabled.
$previous=$ErrorActionPreference
try{$ErrorActionPreference='Continue';& reagentc.exe /disable 2>&1 | Out-File (Join-Path $log 'reagentc-disable.txt')}finally{$ErrorActionPreference=$previous}
& reagentc.exe /setreimage /path R:\Recovery\WindowsRE
if($LASTEXITCODE -ne 0){Stop-Stage 'reagentc /setreimage failed.'}
& reagentc.exe /setosimage /path R:\RecoveryImage
if($LASTEXITCODE -ne 0){Stop-Stage 'reagentc /setosimage failed; verify Windows 7 reagentc syntax.'}
& reagentc.exe /enable
if($LASTEXITCODE -ne 0){Stop-Stage 'reagentc /enable failed.'}
function Assert-NativeRecoveryInfo([string]$info){
    if($info -notmatch '(?im)^[ \t]*(?:Windows RE enabled|已启用 Windows RE)[ \t]*[:：][ \t]*1[ \t]*\r?
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File (Join-Path $log 'reagentc.txt')
if($nativeRc -ne 0){Stop-Stage 'reagentc /info failed.'}
Assert-NativeRecoveryInfo $nativeInfo
[System.IO.File]::WriteAllText((Join-Path $log 'audit.ready'),'READY')
Write-Host 'READY. Install all drivers, reboot in Audit Mode as required, then run desktop continuation batch.'
){throw 'Windows 7 RE is not enabled.'}
    if($info -notmatch '(?im)^[ \t]*(?:Setup enabled|已启用安装程序)[ \t]*[:：][ \t]*1[ \t]*\r?
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File (Join-Path $log 'reagentc.txt')
if($nativeRc -ne 0){Stop-Stage 'reagentc /info failed.'}
if($nativeInfo -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){Stop-Stage 'Native RE or OS image is not registered on partition 4; inspect reagentc.txt.'}
[System.IO.File]::WriteAllText((Join-Path $log 'audit.ready'),'READY')
Write-Host 'READY. Install all drivers, reboot in Audit Mode as required, then run desktop continuation batch.'
){throw 'Windows 7 native reinstall is not enabled.'}
    if($info -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $info -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){throw 'Native RE or OS image is not registered on partition 4.'}
}
$nativeInfo=(& reagentc.exe /info | Out-String)
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File (Join-Path $log 'reagentc.txt')
if($nativeRc -ne 0){Stop-Stage 'reagentc /info failed.'}
if($nativeInfo -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){Stop-Stage 'Native RE or OS image is not registered on partition 4; inspect reagentc.txt.'}
[System.IO.File]::WriteAllText((Join-Path $log 'audit.ready'),'READY')
Write-Host 'READY. Install all drivers, reboot in Audit Mode as required, then run desktop continuation batch.'
