# Verify Windows 7 AIK tools on the Windows 11 x64 preparation host, not on the deployment target.
# Only captures and applies a small temporary directory; does not install,
# mount a system WIM, edit BCD, register REAgentC, partition or format a disk.
$ErrorActionPreference='Stop'
$fixture=$null
function Require-File([string]$p){
    if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw ('Missing file: '+$p)}
    if((Get-Item -LiteralPath $p).Length -le 0){throw ('Empty file: '+$p)}
}
function Run-Tool([string]$exe,[string[]]$arguments,[string]$name){
    $old=$ErrorActionPreference
    try{
        $ErrorActionPreference='Continue'
        $output=(& $exe @arguments 2>&1 | Out-String)
        $rc=$LASTEXITCODE
    }finally{$ErrorActionPreference=$old}
    [IO.File]::WriteAllText((Join-Path $fixture ($name+'.txt')),$output,[Text.Encoding]::UTF8)
    Write-Host $output
    if($rc -ne 0){throw ($name+' failed (exit '+$rc+')')}
    return $output
}
function Hash-File([string]$path){
    Require-File $path
    $sha=[Security.Cryptography.SHA256]::Create()
    $stream=[IO.File]::OpenRead($path)
    try{return [BitConverter]::ToString($sha.ComputeHash($stream))}finally{$stream.Dispose();$sha.Clear()}
}
try{
function Assert-PreparationHost($os,[int]$pointerSize,[string]$architecture){
    $version=[version]$os.Version
    if($version.Major -ne 10 -or $version.Build -lt 22000 -or $os.ProductType -ne 1 -or $os.OSArchitecture -notmatch '64' -or $pointerSize -ne 8 -or $architecture -ne 'AMD64'){
        throw 'Preparation requires Windows 11 x64 client with native AMD64 PowerShell. The deployment target is Windows 7 SP1 x64.'
    }
}
    $os=Get-WmiObject Win32_OperatingSystem
    Assert-PreparationHost $os ([IntPtr]::Size) $env:PROCESSOR_ARCHITECTURE
    if($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -lt 1){throw 'Run with the Windows 11 built-in Windows PowerShell 5.1.'}
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    $principal=New-Object Security.Principal.WindowsPrincipal($identity)
    if(!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){throw 'Run from elevated PowerShell.'}
    $repo=Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
    $aik=Join-Path $env:ProgramFiles 'Windows AIK'
    if(!(Test-Path (Join-Path $aik 'Tools\PETools\copype.cmd'))){
        $pfx86=[Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
        if(!$pfx86){throw 'Installed AIK not found.'}
        $aik=Join-Path $pfx86 'Windows AIK'
    }
    $imagex=Join-Path $aik 'Tools\amd64\imagex.exe'
    $base=Join-Path $aik 'Tools\PETools\amd64\winpe.wim'
    $dism=Join-Path $env:SystemRoot 'System32\dism.exe'
    foreach($p in @($imagex,$base,$dism,(Join-Path $aik 'Tools\PETools\copype.cmd'))){Require-File $p}
    $version=(Get-Item -LiteralPath $imagex).VersionInfo
    if($version.FileMajorPart -ne 6 -or $version.FileMinorPart -ne 1){throw 'Expected original Windows 7 AIK ImageX 6.1.'}
    $fixture=Join-Path ([IO.Path]::GetTempPath()) ('Win7NativeAIK-'+[Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($fixture)
    Write-Host ('Native logs and test files: '+$fixture)
    Write-Host ('OS: '+$os.Version+'; PS: '+$PSVersionTable.PSVersion+'; CLR: '+[Environment]::Version+'; ImageX: '+$version.FileVersion)
    $info=Run-Tool $dism @('/English','/Get-WimInfo',('/WimFile:'+$base),'/Index:1') 'base-pe'
    if($info -notmatch '(?m)^\s*Version\s*:\s*6\.1\.7601\s*$' -or $info -notmatch '(?m)^\s*Architecture\s*:\s*x64\s*$' -or $info -notmatch '(?m)^\s*Installation\s*:\s*WindowsPE\s*$'){throw 'Installed PE base is not WinPE 3.1 x64.'}
    $src=Join-Path $fixture 'source'
    $dst=Join-Path $fixture 'applied'
    $excluded=Join-Path $src 'FactoryAutomation'
    foreach($p in @($src,$dst,$excluded,(Join-Path $src 'Data'))){[void][IO.Directory]::CreateDirectory($p)}
    $file=Join-Path $src 'Data\keep.txt'
    [IO.File]::WriteAllText($file,'native ImageX verification',[Text.Encoding]::UTF8)
    [IO.File]::WriteAllText((Join-Path $excluded 'exclude.txt'),'temporary payload',[Text.Encoding]::ASCII)
    # Reuse the exact INI emitted by production FactoryCapture.cmd, not a separate approximation.
    $cap=Join-Path $repo 'current\Payload\FactoryCapture.cmd'
    Require-File $cap
    $lines=@([IO.File]::ReadAllLines($cap) | ForEach-Object {$_.Trim()})
    $first=[Array]::IndexOf($lines,'echo [ExclusionList]')
    $last=[Array]::IndexOf($lines,') > X:\FactoryCapture.ini')
    if($first -lt 0 -or $last -le $first){throw 'Production ImageX INI not found.'}
    $iniLines=@()
    for($i=$first;$i -lt $last;$i++){
        if(!$lines[$i].StartsWith('echo ')){throw 'Unexpected INI generator line.'}
        $iniLines+=($lines[$i].Substring(5))
    }
    $ini=Join-Path $fixture 'wimscript.ini'
    [IO.File]::WriteAllLines($ini,[string[]]$iniLines,[Text.Encoding]::ASCII)
    $wim=Join-Path $fixture 'fixture.wim'
    $null=Run-Tool $imagex @('/capture',$src,$wim,'Windows 7 PROFESSIONAL','Windows 7 Professional SP1 Driver OOBE Factory','/flags','Professional','/compress','maximum','/verify','/check','/config',$ini) 'capture'
    Require-File $wim
    $null=Run-Tool $imagex @('/info',$wim) 'imagex-info'
    $null=Run-Tool $imagex @('/apply',$wim,'1',$dst,'/verify','/check') 'apply'
    if((Hash-File $file) -ne (Hash-File (Join-Path $dst 'Data\keep.txt'))){throw 'Native ImageX round-trip file mismatch.'}
    if(Test-Path -LiteralPath (Join-Path $dst 'FactoryAutomation')){throw 'Production WIM exclusion did not work.'}
    Write-Host 'PASS: Win7 native DISM PE metadata; AIK ImageX capture, info, apply, SHA-256 round trip and production exclusion.'
    [IO.File]::WriteAllText((Join-Path $fixture 'result.txt'),'WIN7_NATIVE_AIK_FIXTURE_COMPLETE',[Text.Encoding]::ASCII)
    Write-Output 'WIN7_NATIVE_AIK_FIXTURE_COMPLETE'
    Write-Host 'This does not validate WinPE boot, offline REAgentC, WSIM or full installation/recovery.'
    exit 0
}catch{
    Write-Host ('FAIL: '+$_.Exception.Message)
    if($fixture){Write-Host ('Preserved test files and logs: '+$fixture)}
    exit 1
}
