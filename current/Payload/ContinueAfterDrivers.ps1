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
$parts=@(Get-WmiObject Win32_DiskPartition -Filter 'DiskIndex=0' | Sort-Object StartingOffset)
if($parts.Count -ne 4){Fail 'Expected 4 GPT partitions.'}
if($parts[3].Size -lt 30GB){Fail 'Recovery partition is too small.'}
if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'){Fail 'Windows component servicing reboot pending.'}
if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'){Fail 'Windows Update reboot pending.'}
$bootInfo=(& bcdedit.exe /enum '{current}' /v | Out-String)
if($LASTEXITCODE -ne 0 -or $bootInfo -notmatch 'winload\.efi'){Fail 'Current Windows boot entry is not UEFI winload.efi.'}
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
    $output=(& $bd @argsList 2>&1 | Out-String)
    Add-Content ($log+'\bcdedit.log') (($argsList -join ' ')+'`r`n'+$output)
    if($LASTEXITCODE -ne 0){Fail ('BCD failed: '+($argsList -join ' ')+' '+$output)}
}
& $bd /enum $id > $null 2>&1
if($LASTEXITCODE -eq 0){Fail 'Existing capture BCD entry requires inspection.'}
& $bd /enum $ram > $null 2>&1
if($LASTEXITCODE -eq 0){Fail 'Existing capture RAMDisk BCD options require inspection.'}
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
