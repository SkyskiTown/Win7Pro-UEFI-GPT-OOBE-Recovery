# Run on the preparation computer. Requires Git + GitHub CLI (gh) authenticated as SkyskiTown.
# This generates a *new* private monorepo from GitHub private source repos, without rewriting either original.
param(
    [string]$DestinationRepository='SkyskiTown/Win7Pro-MCE-HDHRProxy-Factory',
    [string]$WorkingParent=$env:TEMP
)
$ErrorActionPreference='Stop'
function Stop-With($message) { throw $message }
function Run-Tool([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if($LASTEXITCODE -ne 0) { Stop-With ("Command failed: " + $exe + ' ' + ($arguments -join ' ')) }
}
if (-not (Get-Command gh.exe -ErrorAction SilentlyContinue)) { Stop-With 'Install and authenticate GitHub CLI (gh) on this preparation PC.' }
if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) { Stop-With 'Install Git for Windows on the preparation PC.' }
if ($DestinationRepository -notmatch '^[a-zA-Z0-9-]+/[a-zA-Z0-9_.-]+$') { Stop-With 'Invalid owner/repository name.' }
if ($DestinationRepository.Split('/')[0] -ne 'SkyskiTown') { Stop-With 'Refusing a destination outside the authorized SkyskiTown account.' }
Run-Tool 'gh.exe' @('auth','status')
# A non-existing destination is expected. 'gh repo create' will safely fail if it already exists.
$working=Join-Path $WorkingParent ('Win7-HDHRProxy-Integration-'+[Guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $working -Force
$winSource=Join-Path $working 'src-win7'
$hdhrSource=Join-Path $working 'src-hdhr'
$combined=Join-Path $working 'repo'
$null=New-Item -ItemType Directory -Path $combined
Write-Host 'Cloning the two accessible private GitHub projects...'
Run-Tool 'gh.exe' @('repo','clone','SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery',$winSource,'--','--depth','1','--branch','main')
$kit=Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceLock=Join-Path $kit 'HDHRProxy_SOURCE.txt'
if(-not (Test-Path -LiteralPath $sourceLock)){Stop-With 'Missing canonical HDHRProxy_SOURCE.txt.'}
$settings=@{}
foreach($line in [IO.File]::ReadAllLines($sourceLock)) {
    if($line -match '^([A-Za-z]+)=(.+)
$winSha=(& git.exe -C $winSource rev-parse HEAD).Trim()
$hdhrSha=(& git.exe -C $hdhrSource rev-parse HEAD).Trim()
if($hdhrSha -ne $settings.Commit) {
    Stop-With ("HDHRProxy source has changed! Expected " + $settings.Commit + ", got " + $hdhrSha +
        ". Update BOTH projects and CI before making a new installation DVD.")
}
if($LASTEXITCODE -ne 0) { Stop-With 'Failed to identify source commit SHA.' }
# Robocopy error codes 0..7 signify success or minor copy differences.
function Copy-Tree([string]$src,[string]$dst) {
    $null=New-Item -ItemType Directory -Path $dst -Force
    & robocopy.exe $src $dst /E /XD '.git' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if($LASTEXITCODE -ge 8){Stop-With "Robocopy failed: $src"}
}
Copy-Tree $winSource (Join-Path $combined 'Windows7')
Copy-Tree $hdhrSource (Join-Path $combined 'HDHRProxy')
$kit=Split-Path -Parent $MyInvocation.MyCommand.Path
Copy-Tree (Join-Path $kit 'build') (Join-Path $combined 'build')
Copy-Tree (Join-Path $kit 'integration') (Join-Path $combined 'integration')
Copy-Tree (Join-Path $kit 'tests') (Join-Path $combined 'tests-integration')
Copy-Tree (Join-Path $kit '.github') (Join-Path $combined '.github')
$null=New-Item -ItemType Directory -Path (Join-Path $combined 'offline-assets') -Force
Copy-Item (Join-Path $kit 'offline-assets\README.md') (Join-Path $combined 'offline-assets\README.md')
Copy-Item $sourceLock (Join-Path $combined 'HDHRProxy_SOURCE.txt')
Copy-Item (Join-Path $kit 'README.md') (Join-Path $combined 'README.md')
Copy-Item (Join-Path $kit 'README.txt') (Join-Path $combined 'README.txt')
Copy-Item (Join-Path $kit '.gitignore') (Join-Path $combined '.gitignore')
$lock = @(
    'Windows 7 source: SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery',
    'Windows 7 commit: '+$winSha,
    'HDHRProxy source: SkyskiTown/HDHRProxyWMC-IPTV-Enhanced',
    'HDHRProxy branch: '+$settings.Branch,
    'HDHRProxy commit: '+$hdhrSha,
    'Integration date: 2026-11-27'
) -join "`r`n"
[IO.File]::WriteAllText((Join-Path $combined 'SOURCES.lock'),$lock,(New-Object Text.UTF8Encoding($false)))
# This is the ONLY action that creates/pushes a remote. It is PRIVATE by construction.
Run-Tool 'git.exe' @('-C',$combined,'init','-b','main')
Run-Tool 'git.exe' @('-C',$combined,'add','-A')
$staged = (& git.exe -C $combined status --porcelain) -join "`n"
if (-not $staged) { Stop-With 'Nothing was staged. Will not create an empty repository.' }
# Respect the user's Git identity when configured. Fall back to generic local-only identity.
$name=(& git.exe -C $combined config user.name 2>$null)
if(-not $name) { Run-Tool 'git.exe' @('-C',$combined,'config','user.name','Win7 Factory Integration') }
$mail=(& git.exe -C $combined config user.email 2>$null)
if(-not $mail) { Run-Tool 'git.exe' @('-C',$combined,'config','user.email','factory-integration@users.noreply.github.com') }
Run-Tool 'git.exe' @('-C',$combined,'commit','-m','Import Windows 7 factory deployment and HDHRProxy with Win7 installer integration')
Write-Host ('Creating PRIVATE GitHub repository: '+$DestinationRepository)
Run-Tool 'gh.exe' @('repo','create',$DestinationRepository,'--private','--description','Windows 7 MCE factory recovery + HDHRProxy bundled offline deployment','--source',$combined,'--remote','origin','--push')
$private=(& gh.exe repo view $DestinationRepository --json isPrivate --jq '.isPrivate').Trim()
if($LASTEXITCODE -ne 0 -or $private -ne 'true') { Stop-With 'Destination visibility was not verified as private; review immediately.' }
Write-Host ('SUCCESS: https://github.com/'+$DestinationRepository)
Write-Host ('Local checkout: '+$combined)
Write-Host 'Original projects have not been modified.'){$settings[$matches[1]]=$matches[2].Trim()}
}
if($settings.Repository -ne 'SkyskiTown/HDHRProxyWMC-IPTV-Enhanced' -or
   $settings.Branch -ne 'compat/windows-7' -or
   $settings.Commit -notmatch '^[a-f0-9]{40}
$winSha=(& git.exe -C $winSource rev-parse HEAD).Trim()
$hdhrSha=(& git.exe -C $hdhrSource rev-parse HEAD).Trim()
if($LASTEXITCODE -ne 0) { Stop-With 'Failed to identify source commit SHA.' }
# Robocopy error codes 0..7 signify success or minor copy differences.
function Copy-Tree([string]$src,[string]$dst) {
    $null=New-Item -ItemType Directory -Path $dst -Force
    & robocopy.exe $src $dst /E /XD '.git' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if($LASTEXITCODE -ge 8){Stop-With "Robocopy failed: $src"}
}
Copy-Tree $winSource (Join-Path $combined 'Windows7')
Copy-Tree $hdhrSource (Join-Path $combined 'HDHRProxy')
$kit=Split-Path -Parent $MyInvocation.MyCommand.Path
Copy-Tree (Join-Path $kit 'build') (Join-Path $combined 'build')
Copy-Tree (Join-Path $kit 'integration') (Join-Path $combined 'integration')
Copy-Tree (Join-Path $kit 'tests') (Join-Path $combined 'tests-integration')
Copy-Tree (Join-Path $kit '.github') (Join-Path $combined '.github')
$null=New-Item -ItemType Directory -Path (Join-Path $combined 'offline-assets') -Force
Copy-Item (Join-Path $kit 'offline-assets\README.md') (Join-Path $combined 'offline-assets\README.md')
Copy-Item (Join-Path $kit 'README.md') (Join-Path $combined 'README.md')
Copy-Item (Join-Path $kit 'README.txt') (Join-Path $combined 'README.txt')
Copy-Item (Join-Path $kit '.gitignore') (Join-Path $combined '.gitignore')
$lock = @(
    'Windows 7 source: SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery',
    'Windows 7 commit: '+$winSha,
    'HDHRProxy source: SkyskiTown/HDHRProxyWMC-IPTV-Enhanced',
    'HDHRProxy branch: fix/win7-python38-validation',
    'HDHRProxy commit: '+$hdhrSha,
    'Integration date: 2026-11-27'
) -join "`r`n"
[IO.File]::WriteAllText((Join-Path $combined 'SOURCES.lock'),$lock,(New-Object Text.UTF8Encoding($false)))
# This is the ONLY action that creates/pushes a remote. It is PRIVATE by construction.
Run-Tool 'git.exe' @('-C',$combined,'init','-b','main')
Run-Tool 'git.exe' @('-C',$combined,'add','-A')
$staged = (& git.exe -C $combined status --porcelain) -join "`n"
if (-not $staged) { Stop-With 'Nothing was staged. Will not create an empty repository.' }
# Respect the user's Git identity when configured. Fall back to generic local-only identity.
$name=(& git.exe -C $combined config user.name 2>$null)
if(-not $name) { Run-Tool 'git.exe' @('-C',$combined,'config','user.name','Win7 Factory Integration') }
$mail=(& git.exe -C $combined config user.email 2>$null)
if(-not $mail) { Run-Tool 'git.exe' @('-C',$combined,'config','user.email','factory-integration@users.noreply.github.com') }
Run-Tool 'git.exe' @('-C',$combined,'commit','-m','Import Windows 7 factory deployment and HDHRProxy with Win7 installer integration')
Write-Host ('Creating PRIVATE GitHub repository: '+$DestinationRepository)
Run-Tool 'gh.exe' @('repo','create',$DestinationRepository,'--private','--description','Windows 7 MCE factory recovery + HDHRProxy bundled offline deployment','--source',$combined,'--remote','origin','--push')
$private=(& gh.exe repo view $DestinationRepository --json isPrivate --jq '.isPrivate').Trim()
if($LASTEXITCODE -ne 0 -or $private -ne 'true') { Stop-With 'Destination visibility was not verified as private; review immediately.' }
Write-Host ('SUCCESS: https://github.com/'+$DestinationRepository)
Write-Host ('Local checkout: '+$combined)
Write-Host 'Original projects have not been modified.') {
    Stop-With 'Invalid canonical HDHRProxy source lock.'
}
Run-Tool 'gh.exe' @('repo','clone',$settings.Repository,$hdhrSource,'--','--depth','1','--branch',$settings.Branch)
$winSha=(& git.exe -C $winSource rev-parse HEAD).Trim()
$hdhrSha=(& git.exe -C $hdhrSource rev-parse HEAD).Trim()
if($LASTEXITCODE -ne 0) { Stop-With 'Failed to identify source commit SHA.' }
# Robocopy error codes 0..7 signify success or minor copy differences.
function Copy-Tree([string]$src,[string]$dst) {
    $null=New-Item -ItemType Directory -Path $dst -Force
    & robocopy.exe $src $dst /E /XD '.git' /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if($LASTEXITCODE -ge 8){Stop-With "Robocopy failed: $src"}
}
Copy-Tree $winSource (Join-Path $combined 'Windows7')
Copy-Tree $hdhrSource (Join-Path $combined 'HDHRProxy')
$kit=Split-Path -Parent $MyInvocation.MyCommand.Path
Copy-Tree (Join-Path $kit 'build') (Join-Path $combined 'build')
Copy-Tree (Join-Path $kit 'integration') (Join-Path $combined 'integration')
Copy-Tree (Join-Path $kit 'tests') (Join-Path $combined 'tests-integration')
Copy-Tree (Join-Path $kit '.github') (Join-Path $combined '.github')
$null=New-Item -ItemType Directory -Path (Join-Path $combined 'offline-assets') -Force
Copy-Item (Join-Path $kit 'offline-assets\README.md') (Join-Path $combined 'offline-assets\README.md')
Copy-Item (Join-Path $kit 'README.md') (Join-Path $combined 'README.md')
Copy-Item (Join-Path $kit 'README.txt') (Join-Path $combined 'README.txt')
Copy-Item (Join-Path $kit '.gitignore') (Join-Path $combined '.gitignore')
$lock = @(
    'Windows 7 source: SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery',
    'Windows 7 commit: '+$winSha,
    'HDHRProxy source: SkyskiTown/HDHRProxyWMC-IPTV-Enhanced',
    'HDHRProxy branch: fix/win7-python38-validation',
    'HDHRProxy commit: '+$hdhrSha,
    'Integration date: 2026-11-27'
) -join "`r`n"
[IO.File]::WriteAllText((Join-Path $combined 'SOURCES.lock'),$lock,(New-Object Text.UTF8Encoding($false)))
# This is the ONLY action that creates/pushes a remote. It is PRIVATE by construction.
Run-Tool 'git.exe' @('-C',$combined,'init','-b','main')
Run-Tool 'git.exe' @('-C',$combined,'add','-A')
$staged = (& git.exe -C $combined status --porcelain) -join "`n"
if (-not $staged) { Stop-With 'Nothing was staged. Will not create an empty repository.' }
# Respect the user's Git identity when configured. Fall back to generic local-only identity.
$name=(& git.exe -C $combined config user.name 2>$null)
if(-not $name) { Run-Tool 'git.exe' @('-C',$combined,'config','user.name','Win7 Factory Integration') }
$mail=(& git.exe -C $combined config user.email 2>$null)
if(-not $mail) { Run-Tool 'git.exe' @('-C',$combined,'config','user.email','factory-integration@users.noreply.github.com') }
Run-Tool 'git.exe' @('-C',$combined,'commit','-m','Import Windows 7 factory deployment and HDHRProxy with Win7 installer integration')
Write-Host ('Creating PRIVATE GitHub repository: '+$DestinationRepository)
Run-Tool 'gh.exe' @('repo','create',$DestinationRepository,'--private','--description','Windows 7 MCE factory recovery + HDHRProxy bundled offline deployment','--source',$combined,'--remote','origin','--push')
$private=(& gh.exe repo view $DestinationRepository --json isPrivate --jq '.isPrivate').Trim()
if($LASTEXITCODE -ne 0 -or $private -ne 'true') { Stop-With 'Destination visibility was not verified as private; review immediately.' }
Write-Host ('SUCCESS: https://github.com/'+$DestinationRepository)
Write-Host ('Local checkout: '+$combined)
Write-Host 'Original projects have not been modified.'