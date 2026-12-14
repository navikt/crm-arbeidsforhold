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
Assert-True (($help -join "`n") -match 'Usage: create-scratch-org') 'help shows the compatibility wrapper usage'
Assert-True (($help -join "`n") -notmatch 'org create|org replace') 'help does not create or replace an org'

foreach ($helpArgument in @('help', '--help')) {
    $output = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath $helpArgument 2>&1)
    Assert-True ($LASTEXITCODE -eq 0 -and ($output -join "`n") -match 'Usage: create-scratch-org') "$helpArgument shows compatibility help"
}

$refresh = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath --refresh-dependency-sources --dry-run --no-color 2>&1)
Assert-True ($LASTEXITCODE -eq 0 -and ($refresh -join "`n") -match 'dependencies\.refresh \(dry run\)') 'refresh dry-run plans dependency refresh'
Assert-True (($refresh -join "`n") -notmatch 'org\.create|org\.delete|packages\.install') 'refresh dry-run does not plan org or package mutations'

$fixture = Join-Path ([System.IO.Path]::GetTempPath()) "sf-project æøå $([guid]::NewGuid())"
$fixtureCreated = $false
try {
    [void](New-Item -ItemType Directory -Path $fixture)
    $fixtureCreated = $true
    [void](New-Item -ItemType Directory -Path (Join-Path $fixture 'force-app'))
    [void](New-Item -ItemType Directory -Path (Join-Path $fixture 'dependency'))
    '{"packageDirectories":[{"path":"force-app","dependencies":[{"package":"dependency"}]},{"path":"dependency"}]}' |
        Set-Content -LiteralPath (Join-Path $fixture 'sfdx-project.json') -Encoding utf8 -NoNewline
    $fixtureRefresh = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath --refresh-dependency-sources --dry-run --no-color --project-dir $fixture 2>&1)
    $fixtureText = $fixtureRefresh -join "`n"
    Assert-True ($LASTEXITCODE -eq 0 -and $fixtureText -match 'Would retrieve dependency') 'refresh handles a project path with spaces and non-ASCII characters'
    Assert-True ($fixtureText -notmatch 'org\.create|org\.delete|packages\.install' -and -not $fixtureText.Contains([char]27)) 'fixture refresh stays offline and contains no ANSI escapes'

    if ($IsWindows) {
        $batch = Join-Path (Split-Path -Parent $PSScriptRoot) 'create-scratch-org.bat'
        $batchRefresh = @(& $env:ComSpec /d /c "`"$batch`" --refresh-dependency-sources --dry-run --no-color --project-dir `"$fixture`"" 2>&1)
        $batchText = $batchRefresh -join "`n"
        Assert-True ($LASTEXITCODE -eq 0 -and $batchText -match 'Would retrieve dependency') 'CMD refresh handles a project path with spaces and non-ASCII characters'
        Assert-True ($batchText -notmatch 'org\.create|org\.delete|packages\.install') 'CMD refresh does not plan org or package mutations'
    }
}
finally {
    if ($fixtureCreated) {
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}

$unknown = @(& $PowerShellPath -NoLogo -NoProfile -File $ScriptPath --unsupported-option 2>&1)
$unknownExitCode = $LASTEXITCODE
Assert-True ($unknownExitCode -ne 0) 'unknown legacy arguments fail explicitly'
Assert-True (($unknown -join "`n") -match 'Unknown legacy option') 'unknown option error is visible'

if ($IsWindows) {
    $batch = Join-Path (Split-Path -Parent $PSScriptRoot) 'create-scratch-org.bat'
    $batchHelp = @(& $env:ComSpec /d /c "`"$batch`" --help" 2>&1)
    Assert-True ($LASTEXITCODE -eq 0 -and ($batchHelp -join "`n") -match 'Usage: create-scratch-org') 'CMD batch entry point shows compatibility help'
    $batchUnknown = @(& $env:ComSpec /d /c "`"$batch`" --unsupported-option" 2>&1)
    Assert-True ($LASTEXITCODE -ne 0 -and ($batchUnknown -join "`n") -match 'Unknown legacy option') 'CMD batch entry point propagates failure'

    $npmOutput = @(& npm.cmd run scratch-org -- --help 2>&1)
    Assert-True ($LASTEXITCODE -eq 0 -and ($npmOutput -join "`n") -match 'Usage: create-scratch-org') 'npm entry point shows compatibility help'
}

Write-Host "Passed: $Passed"
