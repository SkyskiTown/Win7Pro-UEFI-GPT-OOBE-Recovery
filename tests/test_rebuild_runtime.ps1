# Execute production helper functions against disposable fixtures only.
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$lines=Get-Content -LiteralPath (Join-Path $root 'current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd')
$i=[Array]::IndexOf($lines,'# POWERSHELL_PAYLOAD')
if($i -lt 0){throw 'Embedded payload missing'}
$body=$lines[($i+1)..($lines.Length-1)] -join [Environment]::NewLine
$tok=$null;$err=$null
$ast=[System.Management.Automation.Language.Parser]::ParseInput($body,[ref]$tok,[ref]$err)
if($err.Count){throw ($err | Out-String)}
foreach($name in @('Assert-PreparationHost','Require-File','Assert-NoLinks','Invoke-Native','Inspect-PE','Read-WimHeader','Hash-File','Same-File','Get-IsoWimCandidates','Get-ProfessionalWimIndex')){
    $f=@($ast.EndBlock.Statements | Where-Object {$_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -eq $name})
    if($f.Count -ne 1){throw "Missing production function: $name"}
    . ([ScriptBlock]::Create($f[0].Extent.Text))
}
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('win7-rebuild-test-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$logDir=Join-Path $fixture 'logs'
[void][IO.Directory]::CreateDirectory($logDir)
$script:count=0
function Check($name,[scriptblock]$test){& $test;$script:count++;Write-Host ('PASS: '+$name)}
function Must($v,$message){if(!$v){throw $message}}
function Must-Throw([scriptblock]$test,$pattern){
    try{& $test | Out-Null}catch{if($_.Exception.Message -notmatch $pattern){throw};return}
    throw ('Expected exception: '+$pattern)
}
function New-Wim($path,[uint32]$index=1,[uint64]$offset=208,[uint64]$size=16,[uint64]$raw=16,[uint32]$images=1,[uint16]$part=1,[uint16]$parts=1){
    $h=New-Object byte[] 512
    [byte[]]$magic=77,83,87,73,77,0,0,0
    [Array]::Copy($magic,0,$h,0,8)
    [Array]::Copy([BitConverter]::GetBytes([uint32]208),0,$h,8,4)
    [Array]::Copy([BitConverter]::GetBytes($part),0,$h,40,2)
    [Array]::Copy([BitConverter]::GetBytes($parts),0,$h,42,2)
    [Array]::Copy([BitConverter]::GetBytes($images),0,$h,44,4)
    [Array]::Copy([BitConverter]::GetBytes($size),0,$h,96,8)
    [Array]::Copy([BitConverter]::GetBytes($offset),0,$h,104,8)
    [Array]::Copy([BitConverter]::GetBytes($raw),0,$h,112,8)
    [Array]::Copy([BitConverter]::GetBytes($index),0,$h,120,4)
    [IO.File]::WriteAllBytes($path,$h)
}
$wim=Join-Path $fixture 'test.wim'
$junction=Join-Path $fixture 'links\junction'
try{
    Check 'Win11 23H2 preparation host accepted' {Assert-PreparationHost ([pscustomobject]@{Version='10.0.22631';ProductType=1;OSArchitecture='64-bit'}) 8 'AMD64'}
    Check 'Win11 24H2 preparation host accepted' {Assert-PreparationHost ([pscustomobject]@{Version='10.0.26100';ProductType=1;OSArchitecture='64-bit'}) 8 'AMD64'}
    Check 'Win10 preparation host refused' {Must-Throw {Assert-PreparationHost ([pscustomobject]@{Version='10.0.19045';ProductType=1;OSArchitecture='64-bit'}) 8 'AMD64'} 'requires Windows 11 x64'}
    Check 'Windows Server preparation host refused' {Must-Throw {Assert-PreparationHost ([pscustomobject]@{Version='10.0.26100';ProductType=3;OSArchitecture='64-bit'}) 8 'AMD64'} 'requires Windows 11 x64'}
    Check 'Win7 is target, not preparation host' {Must-Throw {Assert-PreparationHost ([pscustomobject]@{Version='6.1.7601';ProductType=1;OSArchitecture='64-bit'}) 8 'AMD64'} 'requires Windows 11 x64'}
    Check '32-bit and ARM64 PowerShell refused' {Must-Throw {Assert-PreparationHost ([pscustomobject]@{Version='10.0.22631';ProductType=1;OSArchitecture='64-bit'}) 4 'x86'} 'requires Windows 11 x64';Must-Throw {Assert-PreparationHost ([pscustomobject]@{Version='10.0.22631';ProductType=1;OSArchitecture='64-bit'}) 8 'ARM64'} 'requires Windows 11 x64'}
    Check 'valid WIM header' {New-Wim $wim;Must (Read-WimHeader $wim) 'Expected valid'}
    Check 'boot index zero rejected' {New-Wim $wim -index 0;Must (!(Read-WimHeader $wim)) 'Index zero accepted'}
    Check 'index two rejected' {New-Wim $wim -index 2;Must (!(Read-WimHeader $wim)) 'Index two accepted'}
    Check 'metadata before header rejected' {New-Wim $wim -offset 100;Must (!(Read-WimHeader $wim)) 'Bad offset accepted'}
    Check 'metadata past end rejected' {New-Wim $wim -offset 511 -size 2;Must (!(Read-WimHeader $wim)) 'Bad range accepted'}
    Check 'metadata at end rejected' {New-Wim $wim -offset 512;Must (!(Read-WimHeader $wim)) 'Bad offset accepted'}
    Check 'empty metadata rejected' {New-Wim $wim -size 0;Must (!(Read-WimHeader $wim)) 'Empty metadata accepted'}
    Check 'zero raw size rejected' {New-Wim $wim -raw 0;Must (!(Read-WimHeader $wim)) 'Zero raw size accepted'}
    Check 'resource flags masked' {New-Wim $wim -size ([uint64]72057594037927952);Must (Read-WimHeader $wim) 'Flags not masked'}
    Check 'split WIM rejected' {New-Wim $wim -parts 2;Must-Throw {Read-WimHeader $wim} 'standalone single-image'}
    Check 'non-first part rejected' {New-Wim $wim -part 2;Must-Throw {Read-WimHeader $wim} 'standalone single-image'}
    Check 'multiple images rejected' {New-Wim $wim -images 2;Must-Throw {Read-WimHeader $wim} 'standalone single-image'}
    Check 'truncated WIM rejected' {[IO.File]::WriteAllBytes($wim,[byte[]](1,2));Must-Throw {Read-WimHeader $wim} 'Invalid WIM'}
    Check 'wrong magic rejected' {[IO.File]::WriteAllBytes($wim,(New-Object byte[] 512));Must-Throw {Read-WimHeader $wim} 'Invalid WIM'}
    Check 'missing file rejected' {Must-Throw {Require-File (Join-Path $fixture 'missing')} 'Missing file'}
    Check 'empty file rejected' {[IO.File]::WriteAllBytes($wim,(New-Object byte[] 0));Must-Throw {Require-File $wim} 'Empty file'}
    Check 'identical hashes pass' {[IO.File]::WriteAllText($wim,'abc');$copy=Join-Path $fixture 'copy';[IO.File]::WriteAllText($copy,'abc');Same-File $wim $copy}
    Check 'different hashes fail' {[IO.File]::WriteAllText($wim,'abc');$copy=Join-Path $fixture 'copy';[IO.File]::WriteAllText($copy,'abd');Must-Throw {Same-File $wim $copy} 'Copied file differs'}
    Check 'file instead of directory refused' {Must-Throw {Assert-NoLinks $wim} 'Unsafe directory'}
    Check 'normal and missing dirs accepted' {Assert-NoLinks $logDir;Assert-NoLinks (Join-Path $fixture 'missing-dir')}
    Check 'native success logged' {$out=Invoke-Native $env:ComSpec @('/d','/c','echo fixture-ok') 'native-ok';Must ($out -match 'fixture-ok') 'No output'}
    Check 'native failure propagated' {Must-Throw {Invoke-Native $env:ComSpec @('/d','/c','exit /b 7') 'native-fail'} 'exit code 7'}
    $linkRoot=Split-Path -Parent $junction
    $protected=Join-Path $fixture 'protected'
    [void][IO.Directory]::CreateDirectory($linkRoot)
    [void][IO.Directory]::CreateDirectory($protected)
    [IO.File]::WriteAllText((Join-Path $protected 'sentinel'),'keep')
    & $env:ComSpec /d /c ('mklink /J "'+$junction+'" "'+$protected+'"') | Out-Host
    if($LASTEXITCODE -ne 0){throw 'Could not create fixture junction'}
    Check 'nested junction refused' {Must-Throw {Assert-NoLinks $linkRoot} 'Reparse point found';Must (Test-Path (Join-Path $protected 'sentinel')) 'Protected file lost'}
    Check 'root junction refused' {Must-Throw {Assert-NoLinks $junction} 'Unsafe directory'}
    & $env:ComSpec /d /c ('rmdir "'+$junction+'"') | Out-Host
    if($LASTEXITCODE -ne 0){throw 'Fixture junction removal failed'}
    # Simulate Storage Get-Volume's real System.Char DriveLetter and a WIM on that volume.
    function Test-Path {
        param([string]$LiteralPath,[string]$PathType)
        if($LiteralPath -eq 'Q:\sources\install.wim'){return $true}
        if($LiteralPath -eq 'Y:\sources\install.swm'){return $true}
        if($LiteralPath -match '^[YZ]:\\sources\\install(?:1)?\.(wim|swm)$'){return $false}
        throw ('Unexpected path in ISO fixture: '+$LiteralPath)
    }
    try{
        Check 'ISO char drive letter produces valid WIM path' {
            $v=New-Object PSObject -Property @{DriveLetter=[char]'Q'}
            $paths=@(Get-IsoWimCandidates @($v))
            Must ($paths.Count -eq 1 -and $paths[0] -eq 'Q:\sources\install.wim') 'Incorrect ISO path'
        }
        Check 'ISO split WIM first segment accepted' {
            $v=New-Object PSObject -Property @{DriveLetter=[char]'Y'}
            $paths=@(Get-IsoWimCandidates @($v))
            Must ($paths.Count -eq 1 -and $paths[0] -eq 'Y:\sources\install.swm') 'Split WIM not detected'
        }
        Check 'ISO missing or unassigned drive letter ignored' {
            $v=New-Object PSObject -Property @{DriveLetter=[char]'Z'}
            $blank=New-Object PSObject -Property @{DriveLetter=$null}
            Must (@(Get-IsoWimCandidates @($v,$blank)).Count -eq 0) 'Unexpected WIM'
        }
    }finally{Remove-Item Function:\Test-Path}
    # Mock native metadata only; run original Inspect-PE and guard predicates.
    function Invoke-Native($exe,[string[]]$arguments,$name){
        if($name -eq 'native-aik'){
            $script:nativeCalls++
            if($script:nativeFailure){throw 'Native AIK fixture failed, exit code 7'}
            return $script:fakeNativeAIK
        }
        if($name -eq 'original-win7-list'){
            $script:listingCalls++
            return $script:mockListing
        }
        if($name -match '^original-win7-info(?:-(\d+))?$'){
            $script:infoArguments=@($arguments)
            if($Matches[1]){return $script:mockInfoByIndex[[int]$Matches[1]]}
            return $script:mockInfo
        }
        return $script:fakeNative
    }
    $dism='MOCK-NOT-EXECUTED'
    New-Wim $wim
    $valid=@('Version : 6.1.7601','Architecture : x64','Installation : WindowsPE','WIM Bootable : No') -join [Environment]::NewLine
    Check 'PE 3.1 x64 accepted' {$script:fakeNative=$valid;$null=Inspect-PE $wim 'mock'}
    Check 'PE 3.0 rejected' {$script:fakeNative=$valid.Replace('7601','7600');Must-Throw {Inspect-PE $wim 'mock'} 'Not Windows PE'}
    Check 'PE x86 rejected' {$script:fakeNative=$valid.Replace('x64','x86');Must-Throw {Inspect-PE $wim 'mock'} 'Not Windows PE'}
    Check 'non-PE rejected' {$script:fakeNative=$valid.Replace('WindowsPE','Client');Must-Throw {Inspect-PE $wim 'mock'} 'Not Windows PE'}
    # Reproduce the real zh-CN DISM metadata without relying on source-file encoding.
    $script:listingCalls=0
    $cnName='Windows 7 '+[char]0x4E13+[char]0x4E1A+[char]0x7248
    $script:mockInfo=@('Index : 1',('Name : '+$cnName),'Version : 6.1.7601','Architecture : x64','Edition : Professional','ServicePack Build : 28116','ServicePack Level : 1','Installation : Client') -join [Environment]::NewLine
    $validInfo=$script:mockInfo
    Check 'exported Chinese WIM queried by numeric index 1 only' {
        Must ((Get-ProfessionalWimIndex $wim $true) -eq 1) 'Wrong index'
        Must ($script:listingCalls -eq 0) 'Unexpected enumeration'
        Must ($script:infoArguments -contains '/Index:1') 'Numeric selector missing'
        Must (!($script:infoArguments -match '^/Name:')) 'Name selector used'
    }
    Check 'English display name accepted too' {
        $script:mockInfo=$validInfo.Replace($cnName,'Windows 7 PROFESSIONAL')
        Must ((Get-ProfessionalWimIndex $wim $true) -eq 1) 'Wrong index'
    }
    Check 'ordinary WIM selects Professional by metadata not localized names' {
        $script:mockListing=@('Index : 1','Name : Other','Index : 3',('Name : '+$cnName)) -join [Environment]::NewLine
        $script:mockInfoByIndex=@{1=$validInfo.Replace('Edition : Professional','Edition : HomePremium');3=$validInfo.Replace('Index : 1','Index : 3')}
        Must ((Get-ProfessionalWimIndex $wim $false) -eq 3) 'Wrong Professional index'
        Must ($script:infoArguments -contains '/Index:3') 'Wrong selector'
    }
    Check 'ambiguous Professional indexes rejected' {
        $script:mockListing=@('Index : 1','Name : First','Index : 2','Name : Second') -join [Environment]::NewLine
        $script:mockInfoByIndex=@{1=$validInfo;2=$validInfo.Replace('Index : 1','Index : 2')}
        Must-Throw {Get-ProfessionalWimIndex $wim $false} 'exactly one'
    }
    Check 'wrong edition architecture service pack and installation rejected' {
        foreach($pair in @(@('Edition : Professional','Edition : Ultimate'),@('x64','x86'),@('6.1.7601','6.1.7600'),@('ServicePack Level : 1','ServicePack Level : 0'),@('Installation : Client','Installation : WindowsPE'))){
            $script:mockInfo=$validInfo.Replace($pair[0],$pair[1])
            Must-Throw {Get-ProfessionalWimIndex $wim $true} 'exactly one'
        }
    }
    Check 'unexpected returned index rejected' {
        $script:mockInfo=$validInfo.Replace('Index : 1','Index : 2')
        Must-Throw {Get-ProfessionalWimIndex $wim $true} 'unexpected Professional image index'
    }
    # Extract only the guard and deletion loop, never the actual build entrypoint.
    $a=$body.IndexOf('$mounts=Invoke-Native')
    $b=$body.IndexOf('    Set-Location -LiteralPath',$a)
    $c=$body.IndexOf("    Write-Host '[2/7]",$b)
    $d=$body.IndexOf('    $drive=New-Object',$c)
    Must ($a -ge 0 -and $b -gt $a -and $c -gt $b -and $d -gt $c) 'Production anchors changed'
    $gate=[ScriptBlock]::Create($body.Substring($a,$b-$a))
    $cleanup=[ScriptBlock]::Create($body.Substring($c,$d-$c))
    $stage=Join-Path $fixture 'stage';$work=Join-Path $fixture 'work';$oldBackups=Join-Path $fixture 'backups'
    $nativeCheck=Join-Path $fixture 'native-fixture.ps1'
    $script:nativeCalls=0
    $script:nativeFailure=$false
    $script:fakeNativeAIK='WIN7_NATIVE_AIK_FIXTURE_COMPLETE'
    $originalSelf=$env:REBUILD_SELF
    $env:REBUILD_SELF=Join-Path $fixture 'outside.cmd'
    try{
        foreach($p in @($stage,$work,$oldBackups)){[void][IO.Directory]::CreateDirectory($p);[IO.File]::WriteAllText((Join-Path $p 'sentinel'),'old')}
        Check 'registered mount stops cleanup' {$script:fakeNative='Mounted images: 1';Must-Throw {& $gate} 'mounted image may exist';foreach($p in @($stage,$work,$oldBackups)){Must (Test-Path (Join-Path $p 'sentinel')) 'Premature deletion'}}
        Check 'unknown mount output fails closed' {$script:fakeNative='Unknown output';Must-Throw {& $gate} 'mounted image may exist'}
        Check 'native AIK missing success marker stops cleanup' {
            $script:fakeNative='No mounted images found.'
            $script:fakeNativeAIK='Incomplete test'
            try{Must-Throw {& $gate} 'Native AIK verification did not complete'}finally{$script:fakeNativeAIK='WIN7_NATIVE_AIK_FIXTURE_COMPLETE'}
            foreach($p in @($stage,$work,$oldBackups)){Must (Test-Path (Join-Path $p 'sentinel')) 'Premature deletion'}
        }
        Check 'native AIK nonzero exit stops cleanup' {
            $script:fakeNative='No mounted images found.'
            $script:nativeFailure=$true
            try{Must-Throw {& $gate} 'exit code 7'}finally{$script:nativeFailure=$false}
            foreach($p in @($stage,$work,$oldBackups)){Must (Test-Path (Join-Path $p 'sentinel')) 'Premature deletion'}
        }
        Check 'script inside target refused' {$script:fakeNative='No mounted images found.';$old=$env:REBUILD_SELF;try{$env:REBUILD_SELF=Join-Path $stage 'script.cmd';Must-Throw {& $gate} 'Move this script'}finally{$env:REBUILD_SELF=$old}}
        Check 'cleanup only fixture targets and repeat safe' {
            $script:fakeNative='No mounted images found.'
            $before=$script:nativeCalls
            . $gate
            Must ($script:nativeCalls -eq ($before+1)) 'Native AIK gate not executed'
            Must ($targets.Count -eq 3) 'Wrong target count'
            foreach($t in $targets){Must ($t.StartsWith($fixture+'\',[StringComparison]::OrdinalIgnoreCase)) 'Unsafe fixture path'}
            & $cleanup
            foreach($p in $targets){Must (!(Test-Path $p)) 'Cleanup incomplete'}
            Must (Test-Path (Join-Path $protected 'sentinel')) 'Protected sentinel lost'
            & $cleanup
        }
    }finally{$env:REBUILD_SELF=$originalSelf}
    Write-Host ("PASS: $script:count runtime checks (synthetic files; actual Windows 7 and AIK not tested)")
}finally{
    if(Test-Path -LiteralPath $junction){& $env:ComSpec /d /c ('rmdir "'+$junction+'"') | Out-Host;if($LASTEXITCODE -ne 0){throw 'Refusing recursive cleanup with remaining junction'}}
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
