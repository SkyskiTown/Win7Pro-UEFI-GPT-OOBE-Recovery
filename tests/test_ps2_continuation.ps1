# Full continuation control flow on genuine PS2, with filesystem fixtures and mock system commands.
# Never executes DiskPart, WMI queries, Sysprep, REAgentC, BCDEdit or shutdown.
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion.Major -ne 2){exit 77}
$repo=Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$source=[IO.File]::ReadAllText((Join-Path $repo 'current\Payload\ContinueAfterDrivers.ps1'))
function Replace-Once([string]$text,[string]$old,[string]$new){
    if(!$text.Contains($old)){throw ('Production anchor missing: '+$old)}
    return $text.Replace($old,$new)
}
try{
    $source=Replace-Once $source '$root=''C:\FactoryAutomation''' '$root=$script:fixture+''\windows'''
    foreach($name in @('FACTORYREC.marker','FactoryTools\CapturePE.wim','FactoryTools\boot.sdi','RecoveryImage\install.wim')){
        $source=Replace-Once $source ("Test-Path 'R:\"+$name+"'") ('Test-Path ($script:fixture+''\recovery\'+$name+''')')
    }
    $source=Replace-Once $source "Test-Path 'HKLM:" "Test-FixtureRegistry 'HKLM:"
    $source=Replace-Once $source '& diskpart.exe ' '& Invoke-FixtureDiskpart '
    $source=Replace-Once $source 'Get-WmiObject Win32_DiskDrive' 'Get-FixtureDisks Win32_DiskDrive'
    $source=Replace-Once $source 'Get-WmiObject Win32_DiskPartition' 'Get-FixturePartition Win32_DiskPartition'
    $source=Replace-Once $source '& bcdedit.exe ' '& Invoke-FixtureBCD '
    $source=Replace-Once $source '& reagentc.exe ' '& Invoke-FixtureRecovery '
    $source=Replace-Once $source 'Start-Process -FilePath ' 'Invoke-FixtureSysprep -FilePath '
    $source=Replace-Once $source '$bd=''C:\Windows\System32\bcdedit.exe''' '$bd=''Invoke-FixtureBCD'''
    $source=Replace-Once $source '& shutdown.exe ' '& Invoke-FixtureShutdown '
    if($source -match '(?im)(?:&\s+(?:diskpart|bcdedit|reagentc|shutdown)\.exe\b|^\s*Start-Process\b|Get-WmiObject\b)'){throw 'Unmocked system operation detected'}
    $program=[ScriptBlock]::Create($source)
    function Event([string]$name){$script:events+=,$name}
    function Assert($ok,[string]$message){if(!$ok){throw $message}}
    function Test-FixtureRegistry([string]$key){
        return ($script:scenario -eq 'pending' -and $key -match 'RebootPending')
    }
    function Invoke-FixtureDiskpart{
        $request=[IO.File]::ReadAllText($args[1])
        $global:LASTEXITCODE=0
        if($script:scenario -eq 'diskpart_failure'){$global:LASTEXITCODE=7;return 'mock failure'}
        if($request -match 'list partition'){
            return ((1..4 | ForEach-Object {'Partition '+$_+' Primary 100 MB 1024 KB'}) -join [Environment]::NewLine)
        }
        if($request -notmatch 'select partition (\d+)'){throw 'Unexpected mock DiskPart request'}
        $n=[int]$Matches[1]
        $types=@('c12a7328-f81f-11d2-ba4b-00a0c93ec93b','e3c9e316-0b5c-4db8-817d-f92df00215ae','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7')
        $letter='R'
        if($n -eq 3){$letter='C'}
        if($script:scenario -eq 'wrong_letter' -and $n -eq 4){$letter='D'}
        return ($types[$n-1]+[Environment]::NewLine+'* Volume 2 '+$letter+' Windows NTFS Partition')
    }
    function Get-FixtureDisks{
        New-Object PSObject -Property @{Index=0;InterfaceType='IDE';PNPDeviceID='IDE\fixture'}
        if($script:scenario -eq 'usb_still_inserted'){New-Object PSObject -Property @{Index=1;InterfaceType='USB';PNPDeviceID='USBSTOR\fixture'}}
    }
    function Get-FixturePartition{
        $size=32GB
        if($script:scenario -eq 'wrong_size'){$size=16GB}
        # Intentionally omit MSR from WMI, as can happen on the original OS.
        New-Object PSObject -Property @{StartingOffset=1MB;Size=100MB}
        New-Object PSObject -Property @{StartingOffset=229MB;Size=80GB}
        New-Object PSObject -Property @{StartingOffset=82GB;Size=$size}
    }
    function Invoke-FixtureRecovery{
        Event 'reagentc'
        $global:LASTEXITCODE=0
        $report=('Windows RE enabled: 1','Setup enabled: 1','WinRE.WIM directory: \\?\GLOBALROOT\device\harddisk0\partition4\Recovery\WindowsRE','Setup Files: \\?\GLOBALROOT\device\harddisk0\partition4\RecoveryImage') -join [Environment]::NewLine
        if($script:scenario -eq 'wrong_recovery'){$report=$report.Replace('partition4','partition40')}
        if($script:scenario -eq 'reagentc_failure'){$global:LASTEXITCODE=7}
        return $report
    }
    function Invoke-FixtureSysprep([string]$FilePath,[string[]]$ArgumentList,[switch]$Wait,[switch]$PassThru){
        Event 'sysprep'
        Assert ($ArgumentList -contains '/oobe') 'Missing OOBE argument'
        Assert ($ArgumentList -contains '/quit') 'Missing quit argument'
        Assert (!($ArgumentList -contains '/generalize')) 'Unexpected generalize'
        $rc=0
        if($script:scenario -eq 'sysprep_failure'){$rc=7}
        return (New-Object PSObject -Property @{ExitCode=$rc})
    }
    function Invoke-FixtureBCD{
        $global:LASTEXITCODE=0
        if($args[0] -eq '/enum'){
            if($args[1] -eq '{current}'){
                Event 'current'
                if($script:scenario -eq 'bios'){return '\Windows\System32\winload.exe'}
                return '\Windows\System32\winload.efi'
            }
            Event 'enum_private'
            if($script:scenario -ne 'stale_bcd'){$global:LASTEXITCODE=1}
            return
        }
        Assert (Test-Path ($script:fixture+'\windows\Logs\sealed.flag')) 'BCD mutation attempted before sealing'
        Assert (!($args -contains '{ramdiskoptions}')) 'Shared native RAMDisk options touched'
        $script:bcdCount++
        Event ('bcd_'+$script:bcdCount)
        if($script:scenario -eq ('bcd_'+$script:bcdCount)){$global:LASTEXITCODE=7}
        return 'mock BCD'
    }
    function Invoke-FixtureShutdown{
        Event 'reboot'
        $global:LASTEXITCODE=0
        if($script:scenario -eq 'reboot_failure'){$global:LASTEXITCODE=7}
    }
    function Run-Case([string]$scenario,[string]$expectedError){
        $script:scenario=$scenario
        $script:events=@()
        $script:bcdCount=0
        $script:fixture=Join-Path ([IO.Path]::GetTempPath()) ('win7-cont-'+[Guid]::NewGuid().ToString('N'))
        try{
            foreach($rel in @('windows\Logs','recovery\FactoryTools','recovery\RecoveryImage')){
                [void][IO.Directory]::CreateDirectory((Join-Path $script:fixture $rel))
            }
            foreach($rel in @('windows\Logs\audit.ready','windows\OOBE_Unattend.xml','recovery\FACTORYREC.marker','recovery\FactoryTools\CapturePE.wim','recovery\FactoryTools\boot.sdi','recovery\RecoveryImage\install.wim')){
                [IO.File]::WriteAllText((Join-Path $script:fixture $rel),'fixture')
            }
            if($scenario -eq 'missing_ready'){Remove-Item (Join-Path $script:fixture 'windows\Logs\audit.ready')}
            if($scenario -eq 'missing_image'){Remove-Item (Join-Path $script:fixture 'recovery\RecoveryImage\install.wim')}
            if($scenario -eq 'already_sealed'){[IO.File]::WriteAllText((Join-Path $script:fixture 'windows\Logs\sealed.flag'),'fixture')}
            $failure=''
            try{& $program | Out-Null}catch{$failure=$_.Exception.Message}
            if($expectedError){
                Assert ($failure -match $expectedError) ('Wrong failure '+$scenario+': '+$failure)
                if($scenario -ne 'reboot_failure'){Assert (!($script:events -contains 'reboot')) 'Unsafe reboot'}
                if($scenario -notmatch '^(sysprep_failure|bcd_\d+|reboot_failure)$'){
                    Assert (!($script:events -contains 'sysprep')) 'Unsafe Sysprep'
                }
                if($scenario -eq 'sysprep_failure'){Assert ($script:bcdCount -eq 0) 'BCD mutated after failed Sysprep'}
                if($scenario -match '^bcd_(\d+)$'){Assert ($script:bcdCount -eq [int]$Matches[1]) 'BCD did not stop at failure'}
            }else{
                Assert (!$failure) ('Unexpected failure: '+$failure)
                Assert ($script:bcdCount -eq 11) 'Incomplete BCD configuration'
                Assert (($script:events -join ',') -eq 'current,reagentc,enum_private,enum_private,sysprep,bcd_1,bcd_2,bcd_3,bcd_4,bcd_5,bcd_6,bcd_7,bcd_8,bcd_9,bcd_10,bcd_11,reboot') 'Incorrect continuation order'
            }
            Write-Host ('PASS: PS2 continuation '+$scenario)
        }finally{Remove-Item -LiteralPath $script:fixture -Recurse -Force}
    }
    Run-Case 'success' ''
    Run-Case 'missing_ready' 'Audit preparation incomplete'
    Run-Case 'missing_image' 'Temporary install.wim missing'
    Run-Case 'already_sealed' 'already been sealed'
    Run-Case 'usb_still_inserted' 'Remove installation USB'
    Run-Case 'diskpart_failure' 'Expected 4 pre-created'
    Run-Case 'wrong_letter' 'R: is not'
    Run-Case 'wrong_size' 'size mismatch'
    Run-Case 'pending' 'reboot pending'
    Run-Case 'bios' 'not UEFI'
    Run-Case 'wrong_recovery' 'not registered'
    Run-Case 'reagentc_failure' 'info failed'
    Run-Case 'stale_bcd' 'Existing capture BCD'
    Run-Case 'sysprep_failure' 'Sysprep exited'
    for($case=1;$case -le 11;$case++){Run-Case ('bcd_'+$case) 'BCD failed'}
    Run-Case 'reboot_failure' 'Explicit reboot failed'
    Write-Output 'WIN7_PS2_CONTINUATION_COMPLETE'
    exit 0
}catch{
    Write-Host ('FAIL: '+$_.Exception.Message)
    exit 1
}
