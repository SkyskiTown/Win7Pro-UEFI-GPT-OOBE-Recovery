@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Windows 7 deployment - clean rebuild and verification
set "REBUILD_SELF=%~f0"
fltmc >nul 2>&1
if errorlevel 1 (
    powershell.exe -NoProfile -Command "Start-Process -FilePath $env:REBUILD_SELF -Verb RunAs -ErrorAction Stop"
    if errorlevel 1 (
        echo ERROR: Administrator permission required.
        pause
        exit /b 1
    )
    exit /b 0
)
rem Execute the embedded PowerShell 2.0-compatible payload in this process only.
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$lines=Get-Content -LiteralPath $env:REBUILD_SELF; $i=[Array]::IndexOf($lines,'# POWERSHELL_PAYLOAD'); if($i -lt 0){exit 1}; & ([ScriptBlock]::Create(($lines[($i+1)..($lines.Length-1)] -join [Environment]::NewLine)))"
set "RC=%errorlevel%"
echo.
pause
exit /b %RC%
# POWERSHELL_PAYLOAD
$ErrorActionPreference='Stop'
$stage='C:\Win7UltraISO_Additions'
$work='C:\Win7FactoryPEBuild'
$oldBackups='C:\Win7CapturePE_Backups'
$repo=Split-Path -Parent (Split-Path -Parent $env:REBUILD_SELF)
$project=Split-Path -Parent $repo
$source='C:\Win7AIKSource'
$logRoot='C:\Win7Rebuild_Logs'
$logDir=$null
$mounted=$false
$mountDir=$null
$dism=Join-Path $env:SystemRoot 'System32\dism.exe'
if(Test-Path (Join-Path $env:SystemRoot 'Sysnative\dism.exe')){$dism=Join-Path $env:SystemRoot 'Sysnative\dism.exe'}
function Assert-PreparationHost($os,[int]$pointerSize,[string]$architecture){
    $version=[version]$os.Version
    if($version.Major -ne 10 -or $version.Build -lt 22000 -or $os.ProductType -ne 1 -or $os.OSArchitecture -notmatch '64' -or $pointerSize -ne 8 -or $architecture -ne 'AMD64'){
        throw 'Preparation requires Windows 11 x64 client with native AMD64 PowerShell. The deployment target is Windows 7 SP1 x64.'
    }
}
function Require-File($path){
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw ('Missing file: '+$path)}
    if((Get-Item -LiteralPath $path -Force).Length -le 0){throw ('Empty file: '+$path)}
}
function Assert-NoLinks($path){
    if(!(Test-Path -LiteralPath $path)){return}
    $item=Get-Item -LiteralPath $path -Force
    if(!$item.PSIsContainer -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw ('Unsafe directory or reparse point: '+$path)}
    $pending=New-Object System.Collections.Stack
    $pending.Push($item)
    while($pending.Count -gt 0){
        $d=$pending.Pop()
        foreach($child in (Get-ChildItem -LiteralPath $d.FullName -Force)){
            if(($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw ('Reparse point found; no automatic deletion: '+$child.FullName)}
            if($child.PSIsContainer){$pending.Push($child)}
        }
    }
}
function Invoke-Native($exe,[string[]]$arguments,$name){
    $log=Join-Path $logDir ($name+'.txt')
    $previous=$ErrorActionPreference
    try{
        $ErrorActionPreference='Continue'
        & $exe @arguments 2>&1 | ForEach-Object { $line=$_.ToString(); Write-Host $line; Add-Content -LiteralPath $log -Value $line -Encoding UTF8 }
        $code=$LASTEXITCODE
    }finally{$ErrorActionPreference=$previous}
    if($code -ne 0){throw ($name+' failed, exit code '+$code+'. See '+$log)}
    return (Get-Content -LiteralPath $log | Out-String)
}
function Inspect-PE($file,$name){
    Require-File $file
    $info=Invoke-Native $dism @('/English','/Get-WimInfo',('/WimFile:'+$file),'/Index:1') $name
    if($info -notmatch '(?m)^\s*Version\s*:\s*6\.1\.7601\s*$' -or $info -notmatch '(?m)^\s*Architecture\s*:\s*x64\s*$' -or $info -notmatch '(?m)^\s*Installation\s*:\s*WindowsPE\s*$'){throw ('Not Windows PE 3.1 x64: '+$file)}
    return $info
}
function Read-WimHeader($file){
    $f=[IO.File]::OpenRead($file)
    try{$r=New-Object IO.BinaryReader($f);$h=$r.ReadBytes(208);$len=$f.Length}finally{$f.Dispose()}
    if($h.Length -ne 208 -or [BitConverter]::ToString($h,0,8) -ne '4D-53-57-49-4D-00-00-00'){throw 'Invalid WIM signature/header'}
    $hs=[BitConverter]::ToUInt32($h,8)
    if($hs -lt 208 -or $hs -gt $len -or [BitConverter]::ToUInt16($h,40) -ne 1 -or [BitConverter]::ToUInt16($h,42) -ne 1 -or [BitConverter]::ToUInt32($h,44) -ne 1){throw 'Expected standalone single-image WIM'}
    $idx=[BitConverter]::ToUInt32($h,120)
    $size=[BitConverter]::ToUInt64($h,96) -band [uint64]72057594037927935
    $off=[BitConverter]::ToUInt64($h,104)
    $raw=[BitConverter]::ToUInt64($h,112)
    $valid=($idx -eq 1 -and $size -gt 0 -and $raw -gt 0 -and $off -ge $hs -and $off -lt $len -and $size -le ($len-$off))
    $line=('BootIndex={0}; MetadataOffset={1}; StoredSize={2}; RawSize={3}; FileSize={4}; HeaderRangeValid={5}' -f $idx,$off,$size,$raw,$len,$valid)
    Write-Host $line
    Add-Content -LiteralPath (Join-Path $logDir 'wim-header.txt') -Value $line -Encoding UTF8
    return $valid
}
function Hash-File($path){
    Require-File $path
    $sha=[Security.Cryptography.SHA256]::Create();$f=[IO.File]::OpenRead($path)
    try{return ([BitConverter]::ToString($sha.ComputeHash($f))).Replace('-','')}finally{$f.Dispose();$sha.Clear()}
}
function Same-File($a,$b){
    if((Hash-File $a) -ne (Hash-File $b)){throw ('Copied file differs: '+$b)}
    Write-Host ('PASS: '+$b)
}
function Assert-Win7NativeExe($path){
    Require-File $path
    $v=(Get-Item -LiteralPath $path).VersionInfo
    if($v.FileMajorPart -ne 6 -or $v.FileMinorPart -ne 1){throw ('Not a Windows 7 native binary: '+$path)}
    $stream=[IO.File]::OpenRead($path)
    try{
        $reader=New-Object IO.BinaryReader($stream)
        if($reader.ReadUInt16() -ne 0x5A4D){throw ('Invalid MZ signature: '+$path)}
        $stream.Position=60
        $offset=$reader.ReadUInt32()
        if($offset -gt ($stream.Length-6)){throw ('Invalid PE offset: '+$path)}
        $stream.Position=$offset
        if($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664){throw ('Not an AMD64 executable: '+$path)}
    }finally{$stream.Dispose()}
}
function Get-IsoWimCandidates($volumes){
    foreach($volume in $volumes){
        $letter=[string]$volume.DriveLetter
        if($letter -notmatch '^[A-Za-z]$'){continue}
        $path=('{0}:\sources\install.wim' -f $letter)
        if(Test-Path -LiteralPath $path -PathType Leaf){$path;continue}
        $first=('{0}:\sources\install.swm' -f $letter)
        if(Test-Path -LiteralPath $first -PathType Leaf){$first;continue}
        $first=('{0}:\sources\install1.swm' -f $letter)
        if(Test-Path -LiteralPath $first -PathType Leaf){$first}
    }
}
function Resolve-IsoWim($iso){
    $diagnostic=Join-Path $logDir 'iso-volume.txt'
    for($attempt=1;$attempt -le 20;$attempt++){
        try{
            # Refresh the association after mounting; DriveLetter is a System.Char.
            $diskImage=Get-DiskImage -ImagePath $iso -ErrorAction Stop
            $volumes=@($diskImage | Get-Volume -ErrorAction Stop)
            $letters=@($volumes | ForEach-Object {[string]$_.DriveLetter})
            Add-Content -LiteralPath $diagnostic -Value ('Attempt '+$attempt+'; Attached='+$diskImage.Attached+'; Volume letters='+($letters -join ',')) -Encoding UTF8
            $candidates=@(Get-IsoWimCandidates $volumes)
            if($candidates.Count -eq 1){
                Add-Content -LiteralPath $diagnostic -Value ('Selected '+$candidates[0]) -Encoding UTF8
                return $candidates[0]
            }
            if($candidates.Count -gt 1){throw 'Multiple WIM candidates on this ISO; refusing ambiguous selection.'}
        }catch{
            Add-Content -LiteralPath $diagnostic -Value ($_ | Out-String) -Encoding UTF8
            if($_.Exception.Message -match 'Multiple WIM candidates'){throw}
        }
        if($attempt -lt 20){Start-Sleep -Seconds 1}
    }
    throw ('Cannot locate sources\install.wim or the first install.swm/install1.swm on the selected ISO after 20 attempts. See '+$diagnostic)
}
function Get-SplitWimParts($first){
    $directory=Split-Path -Parent $first
    $files=@(Get-ChildItem -LiteralPath $directory -Filter 'install*.swm' | Where-Object {!$_.PSIsContainer})
    $records=@()
    foreach($file in $files){
        Require-File $file.FullName
        $stream=[IO.File]::OpenRead($file.FullName)
        try{$reader=New-Object IO.BinaryReader($stream);$h=$reader.ReadBytes(208)}finally{$stream.Dispose()}
        if($h.Length -ne 208 -or [BitConverter]::ToString($h,0,8) -ne '4D-53-57-49-4D-00-00-00'){throw ('Invalid SWM header: '+$file.FullName)}
        $part=[BitConverter]::ToUInt16($h,40)
        $total=[BitConverter]::ToUInt16($h,42)
        $guid=[BitConverter]::ToString($h,24,16)
        if($part -lt 1 -or $total -lt 2 -or $part -gt $total){throw ('Invalid SWM part number: '+$file.Name)}
        $expected='install'+$part+'.swm'
        if($part -eq 1){if($file.FullName -ine $first){throw 'Unexpected first SWM part.'}}
        elseif($file.Name -ine $expected){throw ('Unexpected SWM part filename: '+$file.Name)}
        $records+=New-Object PSObject -Property @{Path=$file.FullName;Part=$part;Total=$total;Guid=$guid;Size=$file.Length}
    }
    $records=@($records | Sort-Object Part)
    if($records.Count -lt 2 -or $records.Count -ne $records[0].Total){throw 'Incomplete SWM set.'}
    for($i=0;$i -lt $records.Count;$i++){
        $p=$records[$i]
        if($p.Part -ne ($i+1) -or $p.Total -ne $records.Count -or $p.Guid -ne $records[0].Guid){throw 'SWM set has missing, duplicate or mismatched parts.'}
    }
    return $records
}
function Convert-SplitInstallWim($first,$destination){
    $parts=@(Get-SplitWimParts $first)
    $bytes=[int64]($parts | Measure-Object -Property Size -Sum).Sum
    $free=(New-Object IO.DriveInfo('C')).AvailableFreeSpace
    if($free -lt ($bytes+6GB)){throw 'Insufficient free space on C: for SWM export and build. Free space before retrying.'}
    if(Test-Path -LiteralPath $destination){throw 'Refusing to overwrite an existing exported install.wim.'}
    $pattern=Join-Path (Split-Path -Parent $first) 'install*.swm'
    Write-Host ('SWM parts validated: '+$parts.Count)
    $parts | Format-Table Part,Total,Size,Path -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $logDir 'split-wim-parts.txt') -Encoding UTF8
    # Use the original Windows 7 ImageX, also used during target audit mode.
    $null=Invoke-Native $imagex @('/ref',$pattern,'/check','/export',$first,'Windows 7 PROFESSIONAL',$destination,'Windows 7 PROFESSIONAL') 'export-swm'
    Require-File $destination
    $stream=[IO.File]::OpenRead($destination)
    try{$reader=New-Object IO.BinaryReader($stream);$h=$reader.ReadBytes(208)}finally{$stream.Dispose()}
    if($h.Length -ne 208 -or [BitConverter]::ToString($h,0,8) -ne '4D-53-57-49-4D-00-00-00' -or [BitConverter]::ToUInt16($h,40) -ne 1 -or [BitConverter]::ToUInt16($h,42) -ne 1 -or [BitConverter]::ToUInt32($h,44) -ne 1){throw 'Export did not produce a standalone single-image WIM.'}
    Write-Host 'PASS: SWM exported to standalone Windows 7 Professional install.wim.'
}
function Get-ProfessionalWimIndex($file,[bool]$singleImage){
    # Display names can be localized even with DISM /English.
    if($singleImage){
        $indices=@(1)
    }else{
        $listing=Invoke-Native $dism @('/English','/Get-WimInfo',('/WimFile:'+$file)) 'original-win7-list'
        $indices=@([regex]::Matches($listing,'(?im)^[ \t]*Index[ \t]*:[ \t]*(\d+)[ \t]*\r?$') | ForEach-Object {[int]$_.Groups[1].Value})
        if(!$indices.Count -or @($indices | Sort-Object -Unique).Count -ne $indices.Count -or @($indices | Where-Object {$_ -lt 1}).Count){throw 'Invalid WIM index listing.'}
    }
    $found=@()
    foreach($index in $indices){
        $logName='original-win7-info'
        if(!$singleImage){$logName+='-'+$index}
        $info=Invoke-Native $dism @('/English','/Get-WimInfo',('/WimFile:'+$file),('/Index:'+$index)) $logName
        $match=[regex]::Match($info,'(?im)^[ \t]*Index[ \t]*:[ \t]*(\d+)[ \t]*\r?$')
        if(!$match.Success -or [int]$match.Groups[1].Value -ne $index){throw 'DISM returned an unexpected Professional image index.'}
        if($info -match '(?im)^[ \t]*Version[ \t]*:[ \t]*6\.1\.7601[ \t]*\r?$' -and
           $info -match '(?im)^[ \t]*Architecture[ \t]*:[ \t]*x64[ \t]*\r?$' -and
           $info -match '(?im)^[ \t]*Edition[ \t]*:[ \t]*Professional[ \t]*\r?$' -and
           $info -match '(?im)^[ \t]*ServicePack Level[ \t]*:[ \t]*1[ \t]*\r?$' -and
           $info -match '(?im)^[ \t]*Installation[ \t]*:[ \t]*Client[ \t]*\r?$'){
            $found+=,$index
        }
    }
    if($found.Count -ne 1){throw 'Expected exactly one Windows 7 PROFESSIONAL SP1 x64 Client image by metadata, independent of display name.'}
    return [int]$found[0]
}
function Export-Win7NativeTools($iso,$destination){
    Require-File $iso
    if([IO.Path]::GetExtension($iso) -ine '.iso'){throw 'Select the Windows 7 installation ISO.'}
    $iso=(Get-Item -LiteralPath $iso).FullName
    $ownIso=$false
    $sourceMounted=$false
    $sourceMountAttempted=$false
    $normalized=$null
    $sourceMount=Join-Path $logDir 'OriginalWin7Mount'
    try{
        $diskImage=Get-DiskImage -ImagePath $iso -ErrorAction Stop
        if(!$diskImage.Attached){
            $diskImage=Mount-DiskImage -ImagePath $iso -StorageType ISO -PassThru -ErrorAction Stop
            $ownIso=$true
        }
        Write-Host 'Resolving mounted ISO volume and installation WIM...'
        $original=Resolve-IsoWim $iso
        Write-Host ('Source WIM: '+$original)
        Require-File $original
        if([IO.Path]::GetExtension($original) -ieq '.swm'){
            $normalized=Join-Path $logDir 'install.wim'
            Convert-SplitInstallWim $original $normalized
            $null=Invoke-Native $imagex @('/info',$normalized) 'imagex-exported-win7'
            $original=$normalized
        }
        $index=Get-ProfessionalWimIndex $original ([bool]$normalized)
        [void][IO.Directory]::CreateDirectory($sourceMount)
        $sourceMountAttempted=$true
        $null=Invoke-Native $dism @('/English','/Mount-Wim',('/WimFile:'+$original),('/Index:'+$index),('/MountDir:'+$sourceMount),'/ReadOnly','/CheckIntegrity') 'mount-original-win7'
        $sourceMounted=$true
        $sys=Join-Path $sourceMount 'Windows\System32'
        [void][IO.Directory]::CreateDirectory($destination)
        foreach($tool in @('findstr.exe','fc.exe')){
            $file=Join-Path $sys $tool
            Assert-Win7NativeExe $file
            $copy=Join-Path $destination $tool
            Copy-Item -LiteralPath $file -Destination $copy -Force
            Same-File $file $copy
            foreach($dir in @(Get-ChildItem -LiteralPath $sys | Where-Object {$_.PSIsContainer -and $_.Name -match '^[a-zA-Z]{2,3}-[a-zA-Z0-9-]+$'})){
                $mui=Join-Path $dir.FullName ($tool+'.mui')
                if(Test-Path -LiteralPath $mui -PathType Leaf){
                    $language=Join-Path $destination $dir.Name
                    [void][IO.Directory]::CreateDirectory($language)
                    $muiCopy=Join-Path $language ($tool+'.mui')
                    Copy-Item -LiteralPath $mui -Destination $muiCopy -Force
                    Same-File $mui $muiCopy
                }
            }
        }
        $null=Invoke-Native $dism @('/English','/Unmount-Wim',('/MountDir:'+$sourceMount),'/Discard') 'unmount-original-win7'
        $sourceMounted=$false
        $sourceMountAttempted=$false
        Remove-Item -LiteralPath $sourceMount -Force
        if($normalized -and (Test-Path -LiteralPath $normalized)){
            Remove-Item -LiteralPath $normalized -Force
            Write-Host 'PASS: Temporary merged WIM removed; original SWM parts preserved.'
        }
        Write-Host 'PASS: Windows 7 AMD64 native findstr.exe and fc.exe exported from the selected ISO (with available MUI resources).'
    }finally{
        if($sourceMounted){
            try{$null=Invoke-Native $dism @('/English','/Unmount-Wim',('/MountDir:'+$sourceMount),'/Discard') 'unmount-original-win7-on-failure';$sourceMounted=$false;$sourceMountAttempted=$false}
            catch{Write-Host ('Original WIM unmount failed: '+$_.Exception.Message)}
        }
        # Do not delete a WIM if a mount was attempted but not confirmed released.
        if($normalized -and !$sourceMountAttempted -and (Test-Path -LiteralPath $normalized -PathType Leaf)){
            try{Remove-Item -LiteralPath $normalized -Force -ErrorAction Stop;Write-Host 'Temporary merged WIM removed after failure.'}
            catch{Write-Host ('WARNING: Temporary WIM cleanup failed: '+$_.Exception.Message) -ForegroundColor Yellow}
        }
        if($ownIso -and !$sourceMounted -and !$sourceMountAttempted){
            try{Dismount-DiskImage -ImagePath $iso -ErrorAction Stop | Out-Null}
            catch{
                $message='WARNING: ISO dismount failed: '+$_.Exception.Message
                Write-Host $message -ForegroundColor Yellow
                Add-Content -LiteralPath (Join-Path $logDir 'iso-volume.txt') -Value $message -Encoding UTF8
            }
        }
    }
}
try{
    Assert-PreparationHost (Get-WmiObject Win32_OperatingSystem) ([IntPtr]::Size) $env:PROCESSOR_ARCHITECTURE
    Write-Host '[1/7] Preflight: check source, AIK, payload and mounted images...'
    $prep=Join-Path $repo 'Build\00_Prepare_Files_For_UltraISO.cmd'
    $verify=Join-Path $repo 'Build\01_Verify_Staging_For_UltraISO.cmd'
    $payload=Join-Path $repo 'Payload'
    $docs=Join-Path $repo 'Docs\README_ZH.txt'
    $nativeCheck=Join-Path $project 'tests\test_native_aik.ps1'
    Require-File $prep;Require-File $verify;Require-File $docs;Require-File $dism;Require-File $nativeCheck
    foreach($name in @('Autounattend.xml','PrepareFactoryDisk.cmd','AuditStart.cmd','AuditInitialize.ps1','Continue_After_Drivers.cmd','ContinueAfterDrivers.ps1','OOBE_Unattend.xml','FactoryCapture.cmd','startnet.cmd')){Require-File (Join-Path $payload $name)}
    Assert-NoLinks $source
    $entry=$false
    foreach($name in @('StartCD.exe','x64\StartCD.exe','wAIKAMD64.msi','x64\wAIKAMD64.msi','amd64\wAIKAMD64.msi')){if(Test-Path -LiteralPath (Join-Path $source $name) -PathType Leaf){$entry=$true}}
    if(!$entry){throw 'Extracted full AIK source missing from C:\Win7AIKSource'}
    # Use exactly the same installed AIK selection as the repository build script.
    $aik=Join-Path $env:ProgramFiles 'Windows AIK'
    if(!(Test-Path -LiteralPath (Join-Path $aik 'Tools\PETools\copype.cmd'))){$pfx86=[Environment]::GetEnvironmentVariable('ProgramFiles(x86)');if(!$pfx86){throw 'AIK copype.cmd not found'};$aik=Join-Path $pfx86 'Windows AIK'}
    $imagex=Join-Path $aik 'Tools\amd64\imagex.exe'
    $base=Join-Path $aik 'Tools\PETools\amd64\winpe.wim'
    Require-File $imagex;Require-File $base;Require-File (Join-Path $aik 'Tools\PETools\copype.cmd')
    if(Test-Path -LiteralPath $logRoot){$li=Get-Item -LiteralPath $logRoot -Force;if(!$li.PSIsContainer -or (($li.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)){throw 'Unsafe log directory'}}else{[void][IO.Directory]::CreateDirectory($logRoot)}
    $logDir=Join-Path $logRoot ((Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    [void][IO.Directory]::CreateDirectory($logDir)
    $null=Inspect-PE $base 'base-pe'
    $mounts=Invoke-Native $dism @('/English','/Get-MountedWimInfo') 'mounted-before'
    # Fail closed on any registered mount. Do not clean up unrelated images.
    if($mounts -notmatch '(?im)^\s*No mounted images found\.?\s*$'){throw 'A mounted image may exist. No generated directories have been deleted. See mounted-before.txt.'}
    Write-Host '[1/7] Running native AIK round-trip verification before deleting generated files...'
    $nativePS=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $nativeResult=Invoke-Native $nativePS @('-NoProfile','-ExecutionPolicy','Bypass','-File',$nativeCheck) 'native-aik'
    if($nativeResult -notmatch '(?m)^WIN7_NATIVE_AIK_FIXTURE_COMPLETE\s*$'){throw 'Native AIK verification did not complete. No generated directories have been deleted.'}
    $targets=@($stage,$work,$oldBackups)
    foreach($target in $targets){
        if($env:REBUILD_SELF.StartsWith($target+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Move this script outside the generated directories before running it.'}
        Assert-NoLinks $target
    }
    Set-Location -LiteralPath (Join-Path $repo 'Build')
    Write-Host 'Select the same trusted Windows 7 Professional SP1 x64 ISO that will be edited in UltraISO.'
    $iso=(Read-Host 'Full path to the Windows 7 ISO (paste or drag the file here)').Trim().Trim('"')
    if(!$iso){throw 'No source ISO selected; no generated directories have been deleted.'}
    $toolsDir=Join-Path $logDir 'Win7NativeTools'
    Export-Win7NativeTools $iso $toolsDir
    $env:WIN7_NATIVE_TOOLS=$toolsDir
    Write-Host '[2/7] Removing old generated directories only...'
    foreach($target in $targets){
        if(Test-Path -LiteralPath $target){
            Write-Host ('Deleting '+$target)
            Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
            if(Test-Path -LiteralPath $target){throw ('Deletion incomplete: '+$target)}
        }
    }
    $drive=New-Object IO.DriveInfo('C')
    if($drive.AvailableFreeSpace -lt 6GB){throw 'Less than 6 GiB free on C: after cleanup. Free space before rebuilding.'}
    Write-Host '[3/7] Running repository clean build (AIK / ImageX)...'
    $null=Invoke-Native $prep @() 'build'
    Write-Host '[4/7] Checking staging and comparing critical payload files...'
    $null=Invoke-Native $verify @() 'staging'
    $oem=Join-Path $stage 'sources\$OEM$\$1\FactoryAutomation'
    $wim=Join-Path $oem 'CapturePE.wim'
    Same-File (Join-Path $payload 'Autounattend.xml') (Join-Path $stage 'Autounattend.xml')
    Same-File (Join-Path $payload 'PrepareFactoryDisk.cmd') (Join-Path $stage 'PrepareFactoryDisk.cmd')
    $nativeFiles=@(Get-ChildItem -LiteralPath $toolsDir -Recurse -Force | Where-Object {!$_.PSIsContainer})
    foreach($file in $nativeFiles){
        $rel=$file.FullName.Substring($toolsDir.Length+1)
        Same-File $file.FullName (Join-Path (Join-Path $stage 'FactoryNative') $rel)
    }
    foreach($name in @('AuditStart.cmd','AuditInitialize.ps1','Continue_After_Drivers.cmd','ContinueAfterDrivers.ps1','OOBE_Unattend.xml')){Same-File (Join-Path $payload $name) (Join-Path $oem $name)}
    Same-File (Join-Path $work 'ISO\boot\boot.sdi') (Join-Path $oem 'boot.sdi')
    Same-File (Join-Path $work 'CapturePE.wim') $wim
    Same-File $imagex (Join-Path $oem 'imagex.exe')
    if(Test-Path -LiteralPath (Join-Path $stage 'sources\install.wim')){throw 'Unexpected replacement installation image.'}
    Require-File (Join-Path $stage 'Win7MergedDisc.tag')
    Write-Host 'Checking complete AIK source copy (file names, sizes and SHA-256)...'
    $aikCopy=Join-Path $stage 'AIK'
    Assert-NoLinks $aikCopy
    $srcFiles=@(Get-ChildItem -LiteralPath $source -Recurse -Force | Where-Object {!$_.PSIsContainer})
    $dstFiles=@(Get-ChildItem -LiteralPath $aikCopy -Recurse -Force | Where-Object {!$_.PSIsContainer})
    if($srcFiles.Count -ne $dstFiles.Count){throw 'AIK source and staging file counts differ'}
    foreach($item in $srcFiles){
        $dest=Join-Path $aikCopy ($item.FullName.Substring($source.Length+1))
        if(!(Test-Path -LiteralPath $dest -PathType Leaf)){throw ('Missing AIK copy: '+$dest)}
        if((Get-Item -LiteralPath $dest -Force).Length -ne $item.Length){throw ('AIK size mismatch: '+$dest)}
        if($item.Length -gt 0 -and (Hash-File $item.FullName) -ne (Hash-File $dest)){throw ('AIK hash mismatch: '+$dest)}
    }
    Write-Host ('PASS: AIK copied files verified: '+$srcFiles.Count)
    Write-Host '[5/7] Checking WinPE version, architecture and WIM boot metadata...'
    $info=Inspect-PE $wim 'capture-pe-before'
    if(!(Read-WimHeader $wim)){
        Write-Host 'Setting boot index using ImageX; no raw header editing.'
        $null=Invoke-Native $imagex @('/info',$wim,'1','/boot') 'imagex-boot'
        $info=Inspect-PE $wim 'capture-pe-after'
        if(!(Read-WimHeader $wim)){throw 'WIM boot index or metadata range still invalid. Do not merge.'}
    }
    if($info -notmatch '(?im)^\s*WIM Bootable\s*:\s*Yes\s*$'){Write-Host 'NOTE: DISM did not report Yes; actual boot index and metadata range passed. Real boot is not verified.'}
    Write-Host '[6/7] Mounting capture WIM read-only and verifying internal files...'
    $mountDir=Join-Path $logDir 'ReadOnlyMount'
    [void][IO.Directory]::CreateDirectory($mountDir)
    $null=Invoke-Native $dism @('/English','/Mount-Wim',('/WimFile:'+$wim),'/Index:1',('/MountDir:'+$mountDir),'/ReadOnly','/CheckIntegrity') 'mount-readonly'
    $mounted=$true
    $sys32=Join-Path $mountDir 'Windows\System32'
    Require-File (Join-Path $sys32 'winload.efi')
    Require-File (Join-Path $sys32 'wpeinit.exe')
    Require-File (Join-Path $sys32 'cmd.exe')
    foreach($tool in @('diskpart.exe','bcdedit.exe','findstr.exe','fc.exe','wpeutil.exe','wimgapi.dll')){Require-File (Join-Path $sys32 $tool)}
    foreach($file in $nativeFiles){
        $rel=$file.FullName.Substring($toolsDir.Length+1)
        Same-File $file.FullName (Join-Path $sys32 $rel)
    }
    Same-File (Join-Path $payload 'startnet.cmd') (Join-Path $sys32 'startnet.cmd')
    Same-File (Join-Path $payload 'FactoryCapture.cmd') (Join-Path $sys32 'FactoryCapture.cmd')
    Same-File $imagex (Join-Path $sys32 'imagex.exe')
    $null=Invoke-Native $dism @('/English','/Unmount-Wim',('/MountDir:'+$mountDir),'/Discard') 'unmount-readonly'
    $mounted=$false
    Remove-Item -LiteralPath $mountDir -Force
    Write-Host '[7/7] Final staging check and SHA-256 report...'
    $null=Invoke-Native $verify @() 'staging-final'
    $sha=Hash-File $wim
    Set-Content -LiteralPath (Join-Path $logDir 'capture-pe-sha256.txt') -Value $sha -Encoding ASCII
    Write-Host ('CapturePE SHA-256: '+$sha)
    Write-Host ''
    Write-Host 'PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE.' -ForegroundColor Green
    Write-Host ('Staging: '+$stage)
    Write-Host ('Logs: '+$logDir)
    Write-Host 'Next: open the original Windows 7 SP1 x64 ISO in UltraISO, merge the staging contents (including FactoryNative), save a NEW ISO and test UEFI / capture / recovery in a disposable VM.'
    Write-Host 'Keep all original sources\install.wim or install*.swm files. No replacement installation image is staged.'
    Write-Host 'Actual boot, DVD capacity, original ISO and full recovery are NOT verified.'
    exit 0
}catch{
    $failure=$_
    Write-Host ('FAIL: '+$failure.Exception.Message) -ForegroundColor Red
    if($logDir){
        try{
            $report=@(('FAIL: '+$failure.Exception.Message),($failure | Format-List * -Force | Out-String),$failure.ScriptStackTrace)
            Set-Content -LiteralPath (Join-Path $logDir 'failure.txt') -Value $report -Encoding UTF8
        }catch{Write-Host ('WARNING: Could not write failure.txt: '+$_.Exception.Message)}
    }
    if($mounted){try{$null=Invoke-Native $dism @('/English','/Unmount-Wim',('/MountDir:'+$mountDir),'/Discard') 'unmount-on-failure';$mounted=$false}catch{Write-Host ('Unmount failed: '+$_.Exception.Message)}}
    if($logDir){Write-Host ('Logs: '+$logDir)}
    Write-Host 'Do NOT merge or burn. Preserve the logs. No automatic global WIM cleanup or disk changes were attempted.'
    exit 1
}
