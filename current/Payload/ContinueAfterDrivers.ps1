$ErrorActionPreference='Stop'
function Fail($s){Write-Host ('FAILED: '+$s); throw $s}
$root='C:\FactoryAutomation';$log=$root+'\Logs'
if(!(Test-Path ($log+'\audit.ready'))){Fail 'Audit preparation incomplete. No Sysprep started.'}
if((Test-Path ($root+'\TH67FullDrivers.required')) -and !(Test-Path ($log+'\TH67Drivers\all-drivers.done'))){Fail 'TH67 full driver deployment incomplete; no Sysprep started.'}
if(!(Test-Path 'R:\FACTORYREC.marker')){Fail 'Recovery marker missing.'}
if(!(Test-Path 'R:\FactoryTools\CapturePE.wim')){Fail 'CapturePE.wim missing.'}
if(!(Test-Path 'R:\FactoryTools\boot.sdi')){Fail 'Capture boot.sdi missing.'}
if(!(Test-Path 'R:\RecoveryImage\install.wim')){Fail 'Temporary install.wim missing.'}
if(!(Test-Path ($root+'\OOBE_Unattend.xml'))){Fail 'OOBE response file missing.'}
if(Test-Path ($log+'\sealed.flag')){Fail 'This system has already been sealed; refuse a second Sysprep run.'}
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
if((Get-PartitionDetail 4) -notmatch '(?m)^\s*\*?\s*(?:Volume|卷)\s+\d+\s+R\s'){Fail 'R: is not Disk 0 partition 4.'}
$parts=@(Get-WmiObject Win32_DiskPartition -Filter 'DiskIndex=0' | Sort-Object StartingOffset)
if($parts.Count -lt 2 -or $parts[$parts.Count-1].Size -ne 32GB){Fail 'Recovery partition size mismatch.'}
if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'){Fail 'Windows component servicing reboot pending.'}
if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'){Fail 'Windows Update reboot pending.'}
$bootInfo=(& bcdedit.exe /enum '{current}' /v | Out-String)
if($LASTEXITCODE -ne 0 -or $bootInfo -notmatch 'winload\.efi'){Fail 'Current Windows boot entry is not UEFI winload.efi.'}
function Assert-NativeRecoveryInfo([string]$info){
    if($info -notmatch '(?im)^[ \t]*(?:Windows RE enabled|已启用 Windows RE)[ \t]*[:：][ \t]*1[ \t]*\r?
$nativeInfo=(& reagentc.exe /info | Out-String)
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File ($log+'\reagentc-before-seal.txt')
if($nativeRc -ne 0){Fail 'REAgentC info failed; no Sysprep started.'}
Assert-NativeRecoveryInfo $nativeInfo
$oobe=$root+'\OOBE_Unattend.xml'
Write-Host 'Sealing Windows to OOBE using Sysprep /quit. This does NOT generalize the device.'
$p=Start-Process -FilePath 'C:\Windows\System32\Sysprep\Sysprep.exe' -ArgumentList @('/oobe','/quit',('/unattend:'+$oobe)) -Wait -PassThru
if($p.ExitCode -ne 0){Fail ('Sysprep exited with code '+$p.ExitCode+'; see Sysprep\Panther.')}
[System.IO.File]::WriteAllText(($log+'\sealed.flag'),'SYSPREP_OOBE_COMPLETED')
# Private BCD RAM disk options. Never edit the shared {ramdiskoptions} used by WinRE.
$id='{eb190ba4-56db-439c-99e8-25a904b932e6}'
$ram='{b2646418-46d1-44f6-9792-151a6427f211}'
$bd='C:\Windows\System32\bcdedit.exe'
function BCD([string[]]$argsList){
    $previous=$ErrorActionPreference
    try{$ErrorActionPreference='Continue';$output=(& $bd @argsList 2>&1 | Out-String);$rc=$LASTEXITCODE}finally{$ErrorActionPreference=$previous}
    Add-Content ($log+'\bcdedit.log') (($argsList -join ' ')+[Environment]::NewLine+$output)
    if($rc -ne 0){Fail ('BCD failed: '+($argsList -join ' ')+' '+$output)}
}
$previous=$ErrorActionPreference
try{
    $ErrorActionPreference='Continue'
    & $bd /enum $id > $null 2>&1
    $idRc=$LASTEXITCODE
    & $bd /enum $ram > $null 2>&1
    $ramRc=$LASTEXITCODE
}finally{$ErrorActionPreference=$previous}
if($idRc -eq 0 -or $ramRc -eq 0){Fail 'Existing capture BCD entry requires inspection.'}
BCD @('/create',$ram,'/d','Factory Capture RAMDisk Options','/device')
BCD @('/set',$ram,'ramdisksdidevice','partition=R:')
BCD @('/set',$ram,'ramdisksdipath','\FactoryTools\boot.sdi')
BCD @('/create',$id,'/d','One-time Factory Capture','/application','osloader')
BCD @('/set',$id,'device',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'osdevice',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'path','\Windows\System32\winload.efi')
BCD @('/set',$id,'systemroot','\Windows')
BCD @('/set',$id,'winpe','yes')
BCD @('/set',$id,'detecthal','yes')
BCD @('/bootsequence',$id)
Write-Host 'One-time CapturePE boot configured. Rebooting now.'
& shutdown.exe /r /t 0
if($LASTEXITCODE -ne 0){Fail 'Explicit reboot failed; BCD bootsequence is set and must be inspected.'}
){throw 'Windows 7 RE is not enabled.'}
    if($info -notmatch '(?im)^[ \t]*(?:Setup enabled|已启用安装程序)[ \t]*[:：][ \t]*1[ \t]*\r?
$nativeInfo=(& reagentc.exe /info | Out-String)
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File ($log+'\reagentc-before-seal.txt')
if($nativeRc -ne 0 -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){Fail 'Native recovery registration missing or changed; no Sysprep started.'}
$oobe=$root+'\OOBE_Unattend.xml'
Write-Host 'Sealing Windows to OOBE using Sysprep /quit. This does NOT generalize the device.'
$p=Start-Process -FilePath 'C:\Windows\System32\Sysprep\Sysprep.exe' -ArgumentList @('/oobe','/quit',('/unattend:'+$oobe)) -Wait -PassThru
if($p.ExitCode -ne 0){Fail ('Sysprep exited with code '+$p.ExitCode+'; see Sysprep\Panther.')}
[System.IO.File]::WriteAllText(($log+'\sealed.flag'),'SYSPREP_OOBE_COMPLETED')
# Private BCD RAM disk options. Never edit the shared {ramdiskoptions} used by WinRE.
$id='{eb190ba4-56db-439c-99e8-25a904b932e6}'
$ram='{b2646418-46d1-44f6-9792-151a6427f211}'
$bd='C:\Windows\System32\bcdedit.exe'
function BCD([string[]]$argsList){
    $previous=$ErrorActionPreference
    try{$ErrorActionPreference='Continue';$output=(& $bd @argsList 2>&1 | Out-String);$rc=$LASTEXITCODE}finally{$ErrorActionPreference=$previous}
    Add-Content ($log+'\bcdedit.log') (($argsList -join ' ')+[Environment]::NewLine+$output)
    if($rc -ne 0){Fail ('BCD failed: '+($argsList -join ' ')+' '+$output)}
}
$previous=$ErrorActionPreference
try{
    $ErrorActionPreference='Continue'
    & $bd /enum $id > $null 2>&1
    $idRc=$LASTEXITCODE
    & $bd /enum $ram > $null 2>&1
    $ramRc=$LASTEXITCODE
}finally{$ErrorActionPreference=$previous}
if($idRc -eq 0 -or $ramRc -eq 0){Fail 'Existing capture BCD entry requires inspection.'}
BCD @('/create',$ram,'/d','Factory Capture RAMDisk Options','/device')
BCD @('/set',$ram,'ramdisksdidevice','partition=R:')
BCD @('/set',$ram,'ramdisksdipath','\FactoryTools\boot.sdi')
BCD @('/create',$id,'/d','One-time Factory Capture','/application','osloader')
BCD @('/set',$id,'device',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'osdevice',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'path','\Windows\System32\winload.efi')
BCD @('/set',$id,'systemroot','\Windows')
BCD @('/set',$id,'winpe','yes')
BCD @('/set',$id,'detecthal','yes')
BCD @('/bootsequence',$id)
Write-Host 'One-time CapturePE boot configured. Rebooting now.'
& shutdown.exe /r /t 0
if($LASTEXITCODE -ne 0){Fail 'Explicit reboot failed; BCD bootsequence is set and must be inspected.'}
){throw 'Windows 7 native reinstall is not enabled.'}
    if($info -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $info -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){throw 'Native RE or OS image is not registered on partition 4.'}
}
# Recheck native recovery location after manual driver installation and reboots.
$nativeInfo=(& reagentc.exe /info | Out-String)
$nativeRc=$LASTEXITCODE
$nativeInfo | Out-File ($log+'\reagentc-before-seal.txt')
if($nativeRc -ne 0 -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\RecoveryImage(?:\\|\s|$)' -or $nativeInfo -notmatch '\\device\\harddisk0\\partition4\\Recovery(?:\\|\s|$)'){Fail 'Native recovery registration missing or changed; no Sysprep started.'}
$oobe=$root+'\OOBE_Unattend.xml'
Write-Host 'Sealing Windows to OOBE using Sysprep /quit. This does NOT generalize the device.'
$p=Start-Process -FilePath 'C:\Windows\System32\Sysprep\Sysprep.exe' -ArgumentList @('/oobe','/quit',('/unattend:'+$oobe)) -Wait -PassThru
if($p.ExitCode -ne 0){Fail ('Sysprep exited with code '+$p.ExitCode+'; see Sysprep\Panther.')}
[System.IO.File]::WriteAllText(($log+'\sealed.flag'),'SYSPREP_OOBE_COMPLETED')
# Private BCD RAM disk options. Never edit the shared {ramdiskoptions} used by WinRE.
$id='{eb190ba4-56db-439c-99e8-25a904b932e6}'
$ram='{b2646418-46d1-44f6-9792-151a6427f211}'
$bd='C:\Windows\System32\bcdedit.exe'
function BCD([string[]]$argsList){
    $previous=$ErrorActionPreference
    try{$ErrorActionPreference='Continue';$output=(& $bd @argsList 2>&1 | Out-String);$rc=$LASTEXITCODE}finally{$ErrorActionPreference=$previous}
    Add-Content ($log+'\bcdedit.log') (($argsList -join ' ')+[Environment]::NewLine+$output)
    if($rc -ne 0){Fail ('BCD failed: '+($argsList -join ' ')+' '+$output)}
}
$previous=$ErrorActionPreference
try{
    $ErrorActionPreference='Continue'
    & $bd /enum $id > $null 2>&1
    $idRc=$LASTEXITCODE
    & $bd /enum $ram > $null 2>&1
    $ramRc=$LASTEXITCODE
}finally{$ErrorActionPreference=$previous}
if($idRc -eq 0 -or $ramRc -eq 0){Fail 'Existing capture BCD entry requires inspection.'}
BCD @('/create',$ram,'/d','Factory Capture RAMDisk Options','/device')
BCD @('/set',$ram,'ramdisksdidevice','partition=R:')
BCD @('/set',$ram,'ramdisksdipath','\FactoryTools\boot.sdi')
BCD @('/create',$id,'/d','One-time Factory Capture','/application','osloader')
BCD @('/set',$id,'device',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'osdevice',('ramdisk=[R:]\FactoryTools\CapturePE.wim,'+$ram))
BCD @('/set',$id,'path','\Windows\System32\winload.efi')
BCD @('/set',$id,'systemroot','\Windows')
BCD @('/set',$id,'winpe','yes')
BCD @('/set',$id,'detecthal','yes')
BCD @('/bootsequence',$id)
Write-Host 'One-time CapturePE boot configured. Rebooting now.'
& shutdown.exe /r /t 0
if($LASTEXITCODE -ne 0){Fail 'Explicit reboot failed; BCD bootsequence is set and must be inspected.'}
