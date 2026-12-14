param([switch]$RequireWindows)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ne 7) { throw 'Run this harness with PowerShell 7 LTS (pwsh).' }
if ($RequireWindows -and -not $IsWindows) { throw '-RequireWindows must run on Windows; skipping Windows coverage is not allowed.' }

$ScriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'create-scratch-org.ps1'
$PowerShellPath = (Get-Process -Id $PID).Path
$Passed = 0

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
    $script:Passed++
    Write-Host "PASS: $Message"
}

$help = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath -Help 2>&1)
$helpExitCode = $LASTEXITCODE
Assert-True ($helpExitCode -eq 0) 'legacy help delegates successfully to sf-project'
Assert-True (($help -join "`n") -match 'Usage: sf-project') 'help shows the canonical CLI usage'
Assert-True (($help -join "`n") -notmatch 'org create|org replace') 'help does not create or replace an org'

$unknown = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath --unsupported-option 2>&1)
$unknownExitCode = $LASTEXITCODE
Assert-True ($unknownExitCode -ne 0) 'unknown legacy arguments fail explicitly'
Assert-True (($unknown -join "`n") -match 'Unknown legacy option') 'unknown option error is visible'

Write-Host "Passed: $Passed"
