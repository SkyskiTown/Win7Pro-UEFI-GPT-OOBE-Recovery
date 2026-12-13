@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "EXTRACT_SELF=%~f0"
set "EXTRACT_ROOT=%~dp0"
if not "%~1"=="" set "EXTRACT_ROOT=%~1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -Command "$s=Get-Content -LiteralPath $env:EXTRACT_SELF; $i=[Array]::IndexOf($s,'# POWERSHELL_PAYLOAD'); if($i -lt 0){exit 1}; & ([ScriptBlock]::Create(($s[($i+1)..($s.Length-1)] -join [Environment]::NewLine)))"
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
# POWERSHELL_PAYLOAD
$ErrorActionPreference='Stop'
try {
    $root=(Get-Item -LiteralPath $env:EXTRACT_ROOT).FullName
    if(!(Test-Path -LiteralPath $root -PathType Container)){throw 'Choose a folder, not a file.'}
    $output=Join-Path $root 'Drivers'
    if(Test-Path -LiteralPath $output){
        $item=Get-Item -LiteralPath $output -Force
        if(!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Drivers exists but is not a normal directory.'}
    }else{
        [void][IO.Directory]::CreateDirectory($output)
    }
    $tar=Join-Path $env:SystemRoot 'System32\tar.exe'
    $expand=Join-Path $env:SystemRoot 'System32\expand.exe'
    $archives=@(Get-ChildItem -LiteralPath $root -File | Where-Object {
        $_.Name -match '(?i)\.(zip|rar|7z|cab)$|\.(7z|zip)\.001$'
    } | Sort-Object Name)
    Write-Host ('Source: '+$root)
    Write-Host ('Destination: '+$output)
    if(!$archives.Count){Write-Host 'No supported archives found.';exit 0}
    $ok=0;$skip=0;$fail=0
    $log=Join-Path $output ('Extract_Drivers_'+(Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,6)+'.log')
    function Report([string]$message){Write-Host $message; Add-Content -LiteralPath $log -Value $message -Encoding UTF8}
    Report 'Windows native extraction: tar.exe (ZIP/RAR/7Z), expand.exe (CAB).'
    Report ('Archives: '+$archives.Count)
    foreach($f in $archives){
        if($f.Name -match '(?i)\.part\d+\.rar$|\.(7z|zip)\.001$' -or
            ($f.Extension -ieq '.rar' -and (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($f.FullName,'.r00')))) -or
            ($f.Extension -ieq '.zip' -and (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($f.FullName,'.z01'))))){
            Report ('SKIP: '+$f.Name+' (multi-volume archive not supported by this script)');$skip++;continue
        }
        $name=$f.BaseName
        if(!$name -or $name -eq '.' -or $name -eq '..'){Report ('FAIL: invalid folder name: '+$f.Name);$fail++;continue}
        $dest=Join-Path $output $name
        if(Test-Path -LiteralPath $dest){Report ('SKIP: '+$f.Name+' (destination already exists)');$skip++;continue}
        $temp=Join-Path $output ('.extract_'+[Guid]::NewGuid().ToString('N'))
        try{
            [void][IO.Directory]::CreateDirectory($temp)
            Report ('EXTRACT: '+$f.Name)
            if($f.Extension -ieq '.cab'){
                $exe=$expand
                $arguments=@('-F:*',$f.FullName,$temp)
            }else{
                $exe=$tar
                $arguments=@('-xf',$f.FullName,'-C',$temp)
            }
            if(!(Test-Path -LiteralPath $exe -PathType Leaf)){throw ('Native extraction tool missing: '+$exe)}
            # Keep native stderr in the log and use the real process exit code.
            $previous=$ErrorActionPreference
            try{
                $ErrorActionPreference='Continue'
                & $exe @arguments 2>&1 | ForEach-Object { Add-Content -LiteralPath $log -Value ([string]$_) -Encoding UTF8 -ErrorAction Stop }
                $rc=$LASTEXITCODE
            }finally{$ErrorActionPreference=$previous}
            if($rc -ne 0){throw ((Split-Path -Leaf $exe)+' exit code '+$rc)}
            if(@(Get-ChildItem -LiteralPath $temp -Force).Count -eq 0){throw 'No extracted files found.'}
            if(Test-Path -LiteralPath $dest){throw 'Destination appeared during extraction; refusing to overwrite.'}
            [IO.Directory]::Move($temp,$dest)
            Report ('OK: '+$name);$ok++
        }catch{
            Report ('FAIL: '+$f.Name+' - '+$_.Exception.Message);$fail++
        }finally{
            if(Test-Path -LiteralPath $temp){
                try{Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction Stop}
                catch{Report ('WARNING: temporary folder could not be removed: '+$temp)}
            }
        }
    }
    Report ('RESULT: success='+$ok+' skipped='+$skip+' failed='+$fail)
    Write-Host ('Log: '+$log)
    if($fail){exit 1};exit 0
}catch{Write-Host ('ERROR: '+$_.Exception.Message);exit 1}
