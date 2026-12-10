# Parse scripts on Windows PowerShell 5.1 without executing their contents.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$paths = @(
    (Join-Path $root 'current\Payload\AuditInitialize.ps1'),
    (Join-Path $root 'current\Payload\ContinueAfterDrivers.ps1'),
    (Join-Path $root 'current\Payload\Install_TH67_Drivers.ps1')
)
foreach ($p in $paths) {
    $tok = $null
    $errs = $null
    [System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tok, [ref]$errs) | Out-Null
    if ($errs.Count -gt 0) {
        foreach ($e in $errs) { Write-Host "ERROR: $p $($e.Message) at $($e.Extent.StartLineNumber)" }
        exit 1
    }
    Write-Host "PASS PowerShell parse: $p"
}
Write-Host "PowerShell parser is 5.1 (not Windows 7's 2.0); no destructive scripts were executed."
