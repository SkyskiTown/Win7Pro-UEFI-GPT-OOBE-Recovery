# Read-only legacy-engine verification. Run with powershell.exe -Version 2.
# No installation, disk changes, BCD, Sysprep or WIM mounting is performed.
$ErrorActionPreference='Stop'
try{
if($PSVersionTable.PSVersion.Major -ne 2){
    Write-Host ('NOT VERIFIED: expected PowerShell 2.0; actual '+$PSVersionTable.PSVersion)
    exit 77
}
Write-Host ('PowerShell engine: '+$PSVersionTable.PSVersion+'; CLR: '+[Environment]::Version)
if([Environment]::Version.Major -ne 2){throw 'Expected .NET CLR 2.0/3.5 runtime for Windows 7 baseline.'}
$root=Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$files=@('current\Payload\AuditInitialize.ps1','current\Payload\ContinueAfterDrivers.ps1','current\Payload\Install_TH67_Drivers.ps1')
$all=@()
foreach($name in $files){
    $text=[IO.File]::ReadAllText((Join-Path $root $name))
    $null=[ScriptBlock]::Create($text)
    $errors=$null
    $null=[System.Management.Automation.PSParser]::Tokenize($text,[ref]$errors)
    if(@($errors | Where-Object {$_ -ne $null}).Count -ne 0){throw ('PowerShell 2.0 parser errors: '+$name)}
    $all+=,$text
    Write-Host ('PASS: PowerShell 2.0 parse '+$name)
}
$lines=Get-Content -LiteralPath (Join-Path $root 'current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd')
$i=[Array]::IndexOf($lines,'# POWERSHELL_PAYLOAD')
if($i -lt 0){throw 'Missing embedded PowerShell'}
$body=$lines[($i+1)..($lines.Length-1)] -join [Environment]::NewLine
$null=[ScriptBlock]::Create($body)
Write-Host 'PASS: PowerShell 2.0 parse embedded rebuild script'
$nativeSource=[IO.File]::ReadAllText((Join-Path $root 'tests\test_native_aik_win7.ps1'))
$null=[ScriptBlock]::Create($nativeSource)
Write-Host 'PASS: PowerShell 2.0 parse native AIK fixture test'
# Check actual cmdlet parameter metadata from this version.
$requirements=@(
 'Get-Content:LiteralPath','Add-Content:LiteralPath,Encoding','Set-Content:LiteralPath,Encoding',
 'Get-Item:LiteralPath,Force','Get-ChildItem:LiteralPath,Force,Recurse','Test-Path:LiteralPath,PathType',
 'Remove-Item:LiteralPath,Recurse,Force','Set-Location:LiteralPath','Start-Process:FilePath,ArgumentList,Wait,PassThru,RedirectStandardOutput,WorkingDirectory',
 'ConvertFrom-Csv:InputObject','Export-Csv:NoTypeInformation,Encoding','Get-WmiObject:Filter',
 'Out-File:Encoding','Copy-Item:Force','New-Item:ItemType,Force'
)
$missing=@()
foreach($entry in $requirements){
    $parts=$entry.Split(':')
    $cmd=Get-Command $parts[0] -CommandType Cmdlet
    foreach($parameter in $parts[1].Split(',')){
        if(!$cmd.Parameters.ContainsKey($parameter)){$missing+=($parts[0]+':'+$parameter);Write-Host ('FAIL: missing parameter '+$parts[0]+':'+$parameter)}
    }
    Write-Host ('PASS: cmdlet metadata '+$entry)
}
if($missing.Count -gt 0){throw ('Missing legacy cmdlet parameters: '+($missing -join ', '))}
# Extract top-level functions by their exact closing brace (no modern AST API).
function Load-Function([string]$text,[string]$name){
    $match=[regex]::Match($text,('(?ms)^function '+[regex]::Escape($name)+'\b[^\r\n]*\r?\n.*?^\}'))
    if(!$match.Success){throw ('Missing original function '+$name)}
    return [ScriptBlock]::Create($match.Value)
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('win7-ps2-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$logDir=$fixture
try{
    foreach($name in @('Require-File','Hash-File','Same-File','Assert-NoLinks','Invoke-Native')){
        . (Load-Function $body $name)
    }
    $a=Join-Path $fixture 'a.txt';$b=Join-Path $fixture 'b.txt'
    [IO.File]::WriteAllText($a,'abc',[Text.Encoding]::ASCII)
    [IO.File]::WriteAllText($b,'abc',[Text.Encoding]::ASCII)
    if((Hash-File $a) -ne 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'){throw 'SHA-256 mismatch'}
    Same-File $a $b
    Assert-NoLinks $fixture
    $out=Invoke-Native $env:ComSpec @('/d','/c','echo ps2-native-ok') 'native-success'
    if($out -notmatch 'ps2-native-ok'){throw 'Native output capture failed'}
    $failed=$false
    try{$null=Invoke-Native $env:ComSpec @('/d','/c','exit /b 7') 'native-failure'}catch{$failed=$_.Exception.Message -match 'exit code 7'}
    if(!$failed){throw 'Native nonzero exit code not propagated'}
    Write-Host 'PASS: production rebuild helpers on legacy CLR'
    $report=('Windows RE enabled: 1','Setup enabled: 1','WinRE.WIM directory: \\?\GLOBALROOT\device\harddisk0\partition4\Recovery\WindowsRE','Setup Files: \\?\GLOBALROOT\device\harddisk0\partition4\RecoveryImage') -join [Environment]::NewLine
    for($j=0;$j -lt 2;$j++){
        . (Load-Function $all[$j] 'Assert-NativeRecoveryInfo')
        Assert-NativeRecoveryInfo $report
        $failed=$false
        try{Assert-NativeRecoveryInfo ($report.Replace('partition4','partition40'))}catch{$failed=$true}
        if(!$failed){throw 'Wrong native recovery partition accepted'}
        Write-Host ('PASS: legacy recovery validator '+$files[$j])
    }
    . (Load-Function $all[2] 'Hash-File')
    if((Hash-File $a) -ne 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD'){throw 'Driver hash helper failed'}
    Write-Host 'PASS: legacy driver hash helper'
    $csv=Join-Path $fixture 'driver[fixture].csv'
    [IO.File]::WriteAllText($csv,('Id,Arguments'+[Environment]::NewLine+'test,"/s /v"'),[Text.Encoding]::UTF8)
    $rows=@(ConvertFrom-Csv -InputObject ([IO.File]::ReadAllText($csv)))
    if($rows.Count -ne 1 -or $rows[0].Id -ne 'test' -or $rows[0].Arguments -ne '/s /v'){throw 'Legacy CSV literal filename read failed'}
    Write-Host 'PASS: legacy CSV literal filename and quoted field'
}finally{Remove-Item -LiteralPath $fixture -Recurse -Force}
Write-Host 'PASS: PowerShell 2.0 syntax, cmdlet metadata and selected production helpers. NOT a full Windows 7 installation test.'
Write-Output 'WIN7_PS2_CHECKS_COMPLETE'
exit 0
}catch{
    Write-Host ('FAIL: '+$_.Exception.Message)
    exit 1
}
