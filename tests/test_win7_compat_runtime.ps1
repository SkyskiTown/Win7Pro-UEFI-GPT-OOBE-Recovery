# Non-destructive execution of original gate code on synthetic logs.
# No real DiskPart, REAgentC, Sysprep or Windows installation is invoked.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('win7-compat-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$log=$fixture
$count=0
function Check($name,[scriptblock]$test){& $test;$script:count++;Write-Host ('PASS: '+$name)}
function Must-Throw([scriptblock]$test){
    try{& $test | Out-Null}catch{return}
    throw 'Expected refusal'
}
try{
    # Test the exact production CMD firmware gate and disk-count logic.
    # Only extract read-only findstr/for/set/if lines; use fixture paths instead of X:.
    $cmd=Get-Content (Join-Path $root 'current\Payload\PrepareFactoryDisk.cmd') -Raw
    $cmd=$cmd.Replace([string][char]13,'')
    $a=$cmd.IndexOf('if not exist X:\Windows\Panther\setupact.log')
    $b=$cmd.IndexOf('REM Check physical disk enumeration',$a)
    $c=$cmd.IndexOf('set "DISKCOUNT=0"')
    $d=$cmd.IndexOf('> X:\FactoryDiskDetail.txt',$c)
    if($a -lt 0 -or $b -le $a -or $c -lt 0 -or $d -le $c){throw 'Missing production anchors'}
    $gate=$cmd.Substring($a,$b-$a)+$cmd.Substring($c,$d-$c)
    $gate=$gate.Replace('X:\Windows\Panther\setupact.log','"%~dp0setupact.log"').Replace('X:\FactoryDiskPreflight.log','"%~dp0disks.log"')
    # The FOR /F command uses its single-quoted command with a quoted filename.
    $gatePath=Join-Path $fixture 'gate.cmd'
    [IO.File]::WriteAllText($gatePath,("@echo off"+[Environment]::NewLine+$gate+[Environment]::NewLine+"exit /b 0"+[Environment]::NewLine+":FAIL"+[Environment]::NewLine+"exit /b 17"+[Environment]::NewLine),[Text.Encoding]::ASCII)
    function Gate($firmware,$disks,[int]$expected){
        $p=Join-Path $fixture 'setupact.log'
        if(Test-Path $p){Remove-Item $p -Force}
        if($firmware -ne 'MISSING'){[IO.File]::WriteAllText($p,$firmware,[Text.Encoding]::ASCII)}
        [IO.File]::WriteAllText((Join-Path $fixture 'disks.log'),$disks,[Text.Encoding]::Default)
        & $env:ComSpec /d /c $gatePath
        if($LASTEXITCODE -ne $expected){throw ('Unexpected gate result: '+$LASTEXITCODE+' expected '+$expected)}
    }
    $uefi='Callback_BootEnvironmentDetect: Detected boot environment: UEFI'
    $bios='Callback_BootEnvironmentDetect: Detected boot environment: BIOS'
    $one='  Disk 0    Online    128 GB    0 B'
    $two=$one+[Environment]::NewLine+'  Disk 1    Online    64 GB    0 B'
    Check 'UEFI internal plus USB candidate accepted' {Gate $uefi $two 0}
    Check 'UEFI single disk refused' {Gate $uefi $one 17}
    Check 'BIOS refused' {Gate $bios $one 17}
    Check 'ambiguous firmware refused' {Gate ($uefi+[Environment]::NewLine+$bios) $one 17}
    Check 'missing firmware log refused' {Gate 'MISSING' $one 17}
    Check 'missing UEFI evidence refused' {Gate 'unrelated log' $one 17}
    Check 'three disks refused' {Gate $uefi ($two+[Environment]::NewLine+'  Disk 2    Online    128 GB    0 B') 17}
    Check 'wrong disk pair refused' {Gate $uefi ($two.Replace('Disk 1','Disk 2')) 17}
    Check 'nonzero disk refused' {Gate $uefi ($one.Replace('Disk 0','Disk 1')) 17}
    Check 'no disk refused' {Gate $uefi 'Disk ###  Status  Size' 17}
    # Parse and execute only the original read-only PowerShell functions.
    # Substitute a function named diskpart.exe returning synthetic command output.
    $files=@('AuditInitialize.ps1','ContinueAfterDrivers.ps1')
    $types=@('c12a7328-f81f-11d2-ba4b-00a0c93ec93b','e3c9e316-0b5c-4db8-817d-f92df00215ae','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7','ebd0a0a2-b9e5-4433-87c0-68b6b72699c7')
    function diskpart.exe{
        $request=Get-Content -LiteralPath $args[1] | Out-String
        $global:LASTEXITCODE=0
        if($request -match 'list partition'){return $script:rows}
        if($request -notmatch 'select partition (\d+)'){throw 'Unexpected mock command'}
        $n=[int]$Matches[1]
        if($script:badType -eq $n){return 'wrong GPT type'}
        $letter='R'
        if($n -eq 3){$letter=$script:osLetter}
        return ($types[$n-1]+[Environment]::NewLine+'* '+$script:volumeWord+' 2 '+$letter+' Windows NTFS Partition')
    }
    foreach($file in $files){
        $tok=$null;$err=$null
        $ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root ('current\Payload\'+$file)),[ref]$tok,[ref]$err)
        if($err.Count){throw ($err | Out-String)}
        foreach($name in @('Get-PartitionDetail','Assert-FactoryLayout')){
            $fn=@($ast.EndBlock.Statements | Where-Object {$_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq $name})
            if($fn.Count -ne 1){throw ('Missing '+$name)}
            . ([ScriptBlock]::Create($fn[0].Extent.Text))
        }
        $script:badType=0;$script:osLetter='C';$script:volumeWord='Volume'
        $script:rows=(1..4 | ForEach-Object {'  Partition '+$_+'    Primary    100 MB    1024 KB'}) -join [Environment]::NewLine
        $normal=$script:rows
        Check "$file English GPT valid" {Assert-FactoryLayout}
        $script:rows=$normal.Replace('Partition','分区');$script:volumeWord='卷'
        Check "$file Chinese GPT valid" {Assert-FactoryLayout}
        $script:rows=$normal+[Environment]::NewLine+'  Partition 5 Primary 100 MB 1024 KB'
        Check "$file extra partition refused" {Must-Throw {Assert-FactoryLayout}}
        $script:rows=$normal.Replace('Partition 2','Partition 9')
        Check "$file wrong numbering refused" {Must-Throw {Assert-FactoryLayout}}
        $script:rows=$normal;$script:badType=2
        Check "$file invalid MSR refused" {Must-Throw {Assert-FactoryLayout}}
        $script:badType=0;$script:osLetter='D'
        Check "$file incorrect Windows mapping refused" {Must-Throw {Assert-FactoryLayout}}
    }
    # Validate actual Windows 7 numeric fields, not Win8+ Enabled strings.
    $nativePath='\\?\GLOBALROOT\device\harddisk0\partition4\'
    $good=("Windows RE enabled: 1","Setup enabled: 1",("WinRE.WIM directory: "+$nativePath+'Recovery\WindowsRE'),("Setup Files: "+$nativePath+'RecoveryImage')) -join [Environment]::NewLine
    $zh=$good.Replace('Windows RE enabled','已启用 Windows RE').Replace('Setup enabled','已启用安装程序')
    foreach($file in $files){
        $tok=$null;$err=$null
        $ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root ('current\Payload\'+$file)),[ref]$tok,[ref]$err)
        if($err.Count){throw ($err | Out-String)}
        $fn=@($ast.EndBlock.Statements | Where-Object {$_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq 'Assert-NativeRecoveryInfo'})
        if($fn.Count -ne 1){throw 'Missing recovery validator'}
        . ([ScriptBlock]::Create($fn[0].Extent.Text))
        Check "$file native recovery enabled" {Assert-NativeRecoveryInfo $good}
        Check "$file Chinese numeric flags accepted" {Assert-NativeRecoveryInfo $zh}
        Check "$file disabled RE refused" {Must-Throw {Assert-NativeRecoveryInfo ($good.Replace('Windows RE enabled: 1','Windows RE enabled: 0'))}}
        Check "$file disabled reinstall refused" {Must-Throw {Assert-NativeRecoveryInfo ($good.Replace('Setup enabled: 1','Setup enabled: 0'))}}
        Check "$file wrong disk refused" {Must-Throw {Assert-NativeRecoveryInfo ($good.Replace('harddisk0','harddisk1'))}}
        Check "$file wrong partition refused" {Must-Throw {Assert-NativeRecoveryInfo ($good.Replace('partition4','partition40'))}}
        Check "$file wrong image folder refused" {Must-Throw {Assert-NativeRecoveryInfo ($good.Replace('RecoveryImage','RecoveryImageBackup'))}}
    }
    # Execute original CMD path validator, on synthetic REAgentC reports only.
    $source=Get-Content (Join-Path $root 'current\Payload\FactoryCapture.cmd') -Raw
    $a=$source.IndexOf(":CHECKNATIVE"+[char]13+[char]10)
    if($a -lt 0){$a=$source.IndexOf(":CHECKNATIVE"+[char]10)}
    $b=$source.IndexOf(':FAIL',$a)
    if($a -lt 0 -or $b -le $a){throw 'Missing native CMD validator'}
    $validator=Join-Path $fixture 'native.cmd'
    [IO.File]::WriteAllText($validator,("@echo off"+[Environment]::NewLine+$source.Substring($a,$b-$a)),[Text.Encoding]::ASCII)
    function Test-NativeCmd($info,[int]$expected){
        $p=Join-Path $fixture 'native.txt'
        [IO.File]::WriteAllText($p,$info,[Text.Encoding]::ASCII)
        & $env:ComSpec /d /c $validator $p
        if($LASTEXITCODE -ne $expected){throw ('Unexpected native path result: '+$LASTEXITCODE+'; expected '+$expected+'; report: '+($info -replace '[\r\n]+',' | '))}
    }
    Check 'CMD native paths accepted' {Test-NativeCmd $good 0}
    Check 'CMD wrong disk refused' {Test-NativeCmd ($good.Replace('harddisk0','harddisk1')) 1}
    Check 'CMD wrong partition refused' {Test-NativeCmd ($good.Replace('partition4','partition40')) 1}
    Check 'CMD similarly named image path refused' {Test-NativeCmd ($good.Replace('RecoveryImage','RecoveryImageBackup')) 1}
    Check 'CMD missing WinRE path refused' {Test-NativeCmd ("Setup Files: "+$nativePath+'RecoveryImage') 1}
    Check 'CMD image directory with trailing slash accepted' {Test-NativeCmd ($good+'\') 0}
    Check 'CMD image directory with trailing spaces accepted' {Test-NativeCmd ($good+'   ') 0}
    Check 'CMD wrong WinRE directory refused' {Test-NativeCmd ($good.Replace('Recovery\WindowsRE','RecoveryBackup\WindowsRE')) 1}
    Check 'CMD image suffix separated by space refused' {Test-NativeCmd ($good+' Backup') 1}
    Check 'CMD case-insensitive paths accepted' {Test-NativeCmd ($good.ToUpperInvariant()) 0}
    Write-Host ("PASS: "+$count+" compatibility gate checks using fixtures (not actual Win7)")
}finally{Remove-Item -LiteralPath $fixture -Recurse -Force}
