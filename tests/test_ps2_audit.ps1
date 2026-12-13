# Actual PS2 engine, isolated files and simulated native system calls.
# Never call real DiskPart, WMI, REAgentC or Sysprep.
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 2){exit 77}
$repo=Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$original=[IO.File]::ReadAllText((Join-Path $repo 'current\Payload\AuditInitialize.ps1'))
function Replace-Checked([string]$text,[string]$old,[string]$new){
    if(!$text.Contains($old)){throw ('Missing production anchor: '+$old)}
    return $text.Replace($old,$new)
}
function Assert($condition,[string]$message){if(!$condition){throw $message}}
function Event([string]$name){$script:events+=,$name}
function Get-FixtureMedia{
    if($script:scenario -eq 'missing_dvd'){return}
    New-Object PSObject -Property @{DriveType=[IO.DriveType]::CDRom;IsReady=$true;Name=($script:fixture+'\dvd\')}
}
function Get-FixturePartitionObject([int64]$size,[int64]$offset,$links){
    $p=New-Object PSObject -Property @{Size=$size;StartingOffset=$offset;Links=@($links | Where-Object {$_ -ne $null})}
    $p | Add-Member -MemberType ScriptMethod -Name GetRelated -Value {param($type) return $this.Links}
    return $p
}
function Get-FixtureWmi([string]$Class,[string]$Filter){
    switch($Class){
        'Win32_OperatingSystem'{
            $version='6.1.7601';if($script:scenario -eq 'wrong_os'){$version='10.0.19045'}
            New-Object PSObject -Property @{Version=$version;OSArchitecture='64-bit';ProductType=1}
        }
        'Win32_DiskDrive'{
            if($script:scenario -eq 'missing_disk'){return}
            $interface='IDE';if($script:scenario -eq 'usb_disk'){$interface='USB'}
            New-Object PSObject -Property @{Index=0;InterfaceType=$interface}
            if(!$Filter -and $script:scenario -eq 'multiple_disks'){New-Object PSObject -Property @{Index=1;InterfaceType='IDE'}}
        }
        'Win32_DiskPartition'{
            $win=New-Object PSObject -Property @{DeviceID='C:'}
            $r=$null
            if($script:recoveryLetter){
                $label='FACTORYREC';if($script:scenario -eq 'wrong_label'){$label='OTHER'}
                $r=New-Object PSObject -Property @{DeviceID=($script:recoveryLetter+':');VolumeName=$label;FileSystem='NTFS'}
            }
            $size=32GB;if($script:scenario -eq 'wrong_size'){$size=16GB}
            $offset=229MB;if($script:scenario -eq 'unaligned'){$offset+=512}
            Get-FixturePartitionObject 100MB 1MB $null
            # MSR intentionally absent from WMI: DiskPart still reports all four.
            Get-FixturePartitionObject 80GB $offset $win
            Get-FixturePartitionObject $size 82GB $r
        }
        'Win32_LogicalDisk'{
            if($Filter -eq "DeviceID='C:'"){
                New-Object PSObject -Property @{DeviceID='C:';DriveType=3;Size=80GB}
            }elseif($Filter -eq "DeviceID='R:'"){
                if($script:scenario -eq 'occupied_r'){New-Object PSObject -Property @{DeviceID='R:';FreeSpace=20GB}}
                elseif($script:recoveryLetter -eq 'R'){
                    $free=20GB;if($script:scenario -eq 'no_space'){$free=400MB}
                    New-Object PSObject -Property @{DeviceID='R:';FreeSpace=$free}
                }
            }else{throw ('Unexpected logical disk filter '+$Filter)}
        }
        default{throw ('Unexpected WMI class '+$Class)}
    }
}
function Invoke-FixtureDiskpart{
    $request=[IO.File]::ReadAllText($args[1])
    $global:LASTEXITCODE=0
    if($request -match 'list partition'){
        $n=4;if($script:scenario -eq 'bad_layout'){$n=3}
        return ((1..$n | ForEach-Object {'Partition '+$_+' Primary 100 MB 1024 KB'}) -join [Environment]::NewLine)
    }
    if($request -notmatch 'select partition (\d+)'){throw 'Unexpected DiskPart query'}
    $n=[int]$Matches[1]
    $types=@('c12a7328-f81f-11d2-ba4b-00a0c93ec93b','e3c9e316-0b5c-4db8-817d-f92df00215ae','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7')
    $letter=$script:recoveryLetter
    if($n -eq 3){$letter='C'}
    return ($types[$n-1]+[Environment]::NewLine+'* Volume 2 '+$letter+' Windows NTFS Partition')
}
function Invoke-FixtureMap([string]$FilePath,[string]$ArgumentList,[switch]$Wait,[switch]$PassThru,[string]$RedirectStandardOutput){
    Event 'map'
    $rc=0
    if($script:scenario -eq 'map_failure'){$rc=7}
    else{
        $script:recoveryLetter='R'
        [void][IO.Directory]::CreateDirectory(($script:fixture+'\r'))
    }
    return (New-Object PSObject -Property @{ExitCode=$rc})
}
function Invoke-FixtureReagentc{
    $step=$args[0].TrimStart('/')
    Event $step
    $global:LASTEXITCODE=0
    if($script:scenario -eq ('fail_'+$step)){$global:LASTEXITCODE=7;return 'mock error'}
    if($step -eq 'info'){
        $report=('Windows RE enabled: 1','Setup enabled: 1','WinRE.WIM directory: \\?\GLOBALROOT\device\harddisk0\partition4\Recovery\WindowsRE','Setup Files: \\?\GLOBALROOT\device\harddisk0\partition4\RecoveryImage') -join [Environment]::NewLine
        if($script:scenario -eq 'bad_native_path'){$report=$report.Replace('partition4','partition40')}
        return $report
    }
    return 'mock ok'
}
function Write-WimFixture($path,[int]$part,[int]$total,[int64]$length){
    $header=New-Object byte[] 208
    [Array]::Copy([byte[]](0x4D,0x53,0x57,0x49,0x4D,0,0,0),$header,8)
    [Array]::Copy([BitConverter]::GetBytes([uint16]$part),0,$header,40,2)
    [Array]::Copy([BitConverter]::GetBytes([uint16]$total),0,$header,42,2)
    [Array]::Copy([BitConverter]::GetBytes([uint32]1),0,$header,44,4)
    $file=[IO.File]::Create($path)
    try{$file.Write($header,0,$header.Length);$file.SetLength($length)}finally{$file.Dispose()}
}
function Invoke-FixtureImagex{
    $global:LASTEXITCODE=0
    if($args[0] -eq '/ref'){
        Event 'export'
        if($script:scenario -eq 'split_export_failure'){$global:LASTEXITCODE=7;return 'mock export failure'}
        if($args[2] -ne '/check' -or $args[3] -ne '/export' -or $args[5] -ne 'Windows 7 PROFESSIONAL'){throw 'Incorrect ImageX split export arguments'}
        Write-WimFixture $args[6] 1 1 101MB
        return 'mock export complete'
    }
    if($args[0] -eq '/info'){return 'mock info'}
    throw 'Unexpected ImageX invocation'
}
function Write-Fixture([string]$relative,[string]$content){
    $p=Join-Path $script:fixture $relative
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($p))
    [IO.File]::WriteAllText($p,$content)
}
function Run-Case([string]$scenario,[string]$expected){
    $script:scenario=$scenario
    $script:events=@()
    $script:recoveryLetter=''
    $script:fixture=Join-Path ([IO.Path]::GetTempPath()) ('win7-audit-'+[Guid]::NewGuid().ToString('N'))
    try{
        [void][IO.Directory]::CreateDirectory(($script:fixture+'\profile'))
        if($scenario -eq 'existing_r' -or $scenario -eq 'wrong_label'){$script:recoveryLetter='R';[void][IO.Directory]::CreateDirectory(($script:fixture+'\r'))}
        if($scenario -eq 'remap'){$script:recoveryLetter='D'}
        foreach($rel in @('c\FactoryAutomation\Continue_After_Drivers.cmd','c\FactoryAutomation\CapturePE.wim','c\FactoryAutomation\boot.sdi','c\FactoryAutomation\imagex.exe','c\Windows\System32\Sysprep\Sysprep.exe','dvd\Win7MergedDisc.tag')){
            Write-Fixture $rel 'fixture'
        }
        if($scenario -ne 'missing_winre'){
            $rel='c\Windows\System32\Recovery\Winre.wim'
            if($scenario -eq 'alternate_winre'){$rel='c\Recovery\GUID\Winre.wim'}
            Write-Fixture $rel 'native winre'
        }
        if($scenario -eq 'missing_payload'){Remove-Item (Join-Path $script:fixture 'c\FactoryAutomation\CapturePE.wim')}
        $dvd=Join-Path $script:fixture 'dvd\sources\install.wim'
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dvd))
        if($scenario -match '^split'){
            Write-WimFixture (Join-Path (Split-Path -Parent $dvd) 'install.swm') 1 2 51MB
            if($scenario -ne 'split_missing_part'){Write-WimFixture (Join-Path (Split-Path -Parent $dvd) 'install2.swm') 2 2 50MB}
        }else{
            $file=[IO.File]::Create($dvd)
            try{$length=101MB;if($scenario -eq 'small_wim'){$length=10};$file.SetLength($length)}finally{$file.Dispose()}
        }
        $text=$original.Replace('C:\',($script:fixture+'\c\')).Replace('R:\',($script:fixture+'\r\'))
        $text=Replace-Checked $text '$env:USERPROFILE' ("'"+$script:fixture+"\profile'")
        $text=Replace-Checked $text '[System.IO.DriveInfo]::GetDrives()' '(Get-FixtureMedia)'
        $text=Replace-Checked $text 'Get-WmiObject ' 'Get-FixtureWmi '
        $text=Replace-Checked $text '& diskpart.exe ' '& Invoke-FixtureDiskpart '
        $text=Replace-Checked $text '& reagentc.exe ' '& Invoke-FixtureReagentc '
        $text=Replace-Checked $text '& $imagex ' '& Invoke-FixtureImagex '
        $text=Replace-Checked $text 'Start-Process -FilePath ' 'Invoke-FixtureMap -FilePath '
        $text=Replace-Checked $text 'Start-Sleep -Seconds 2' 'Write-Host "fixture: no wait"'
        if($text -match '(?im)(?:&\s+(?:diskpart|reagentc)\.exe\b|^\s*Start-Process\b|Get-WmiObject\b|DriveInfo\]::GetDrives)'){throw 'Unmocked system operation'}
        $program=[ScriptBlock]::Create($text)
        $failure=''
        try{& $program | Out-Null}catch{$failure=$_.Exception.Message}
        $ready=Join-Path $script:fixture 'c\FactoryAutomation\Logs\audit.ready'
        if($expected){
            Assert ($failure -match $expected) ('Unexpected failure '+$scenario+': '+$failure)
            Assert (!(Test-Path $ready)) 'audit.ready created after failure'
            if($scenario -notmatch '^(map_failure|no_space|fail_|bad_native_path|split_export_failure)'){
                Assert (!($script:events -contains 'map')) 'Unsafe partition mapping'
                Assert (!($script:events -contains 'setreimage')) 'Unsafe recovery registration'
            }
        }else{
            Assert (!$failure) ('Unexpected failure '+$scenario+': '+$failure)
            Assert (Test-Path $ready) 'Missing audit.ready'
            Assert (([IO.File]::ReadAllText((Join-Path $script:fixture 'r\Recovery\WindowsRE\Winre.wim'))) -eq 'native winre') 'WinRE copy mismatch'
            Assert ((Get-Item (Join-Path $script:fixture 'r\RecoveryImage\install.wim')).Length -eq 101MB) 'WIM copy mismatch'
            Assert (@(Get-ChildItem (Join-Path $script:fixture 'profile\Desktop')).Count -eq 1) 'Missing desktop continuation'
            $sequence='map,disable,setreimage,setosimage,enable,info'
            if($scenario -eq 'split'){$sequence='map,export,disable,setreimage,setosimage,enable,info'}
            if($scenario -eq 'existing_r'){$sequence='disable,setreimage,setosimage,enable,info'}
            Assert (($script:events -join ',') -eq $sequence) 'Unexpected registration order'
        }
        Write-Host ('PASS: PS2 audit '+$scenario)
    }finally{Remove-Item -LiteralPath $script:fixture -Recurse -Force}
}
try{
    Run-Case 'success' ''
    Run-Case 'split' ''
    Run-Case 'split_missing_part' 'Incomplete SWM set'
    Run-Case 'split_export_failure' 'SWM export failed'
    Run-Case 'existing_r' ''
    Run-Case 'remap' ''
    Run-Case 'alternate_winre' ''
    Run-Case 'missing_payload' 'CapturePE.wim missing'
    Run-Case 'missing_winre' 'Winre.wim not found'
    Run-Case 'missing_dvd' 'Prepared Windows 7 DVD'
    Run-Case 'small_wim' 'unexpectedly small'
    Run-Case 'wrong_os' 'Requires Windows 7 SP1'
    Run-Case 'missing_disk' 'Disk 0 not found'
    Run-Case 'usb_disk' 'USB device'
    Run-Case 'multiple_disks' 'exactly one physical disk'
    Run-Case 'bad_layout' 'Expected 4 pre-created'
    Run-Case 'unaligned' 'not aligned'
    Run-Case 'wrong_size' 'not the pre-created 32 GiB'
    Run-Case 'wrong_label' 'label or filesystem mismatch'
    Run-Case 'occupied_r' 'R: is occupied'
    Run-Case 'map_failure' 'DiskPart map-recovery returned'
    Run-Case 'no_space' 'Insufficient recovery space'
    Run-Case 'fail_setreimage' 'setreimage failed'
    Run-Case 'fail_setosimage' 'setosimage failed'
    Run-Case 'fail_enable' 'enable failed'
    Run-Case 'fail_info' 'info failed'
    Run-Case 'bad_native_path' 'not registered'
    Write-Output 'WIN7_PS2_AUDIT_COMPLETE'
    exit 0
}catch{Write-Host ('FAIL: '+$_.Exception.Message);exit 1}
