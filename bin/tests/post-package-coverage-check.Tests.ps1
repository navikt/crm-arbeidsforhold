param([switch]$RequireWindows)

$ErrorActionPreference = 'Stop'
if ($PSVersionTable.PSVersion.Major -ne 7) { throw 'Run this harness with PowerShell 7 LTS (pwsh).' }
if ($RequireWindows -and -not $IsWindows) { throw '-RequireWindows must run on Windows; skipping Windows coverage is not allowed.' }

$ScriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'post-package-coverage-check.ps1'
$PowerShellPath = (Get-Process -Id $PID).Path
$WorkDirectory = Join-Path ([IO.Path]::GetTempPath()) ('coverage-tests-' + [guid]::NewGuid().ToString('N'))
$ProjectDirectory = Join-Path $WorkDirectory 'project with spaces'
$Passed = 0

function Assert-True {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw "FAIL: $Message" }
    $script:Passed++
    Write-Host "PASS: $Message"
}

function Invoke-Scenario {
    param([string[]]$Options)
    $arguments = @('-NoLogo', '-NoProfile', '-File', $ScriptPath, '-ProjectDir', $ProjectDirectory) + $Options
    $output = @(& $PowerShellPath @arguments 2>&1)
    return [pscustomobject]@{
        ExitCode = $LASTEXITCODE
        Output = $output -join "`n"
    }
}

try {
    New-Item -ItemType Directory -Path $ProjectDirectory | Out-Null
    @{
        packageDirectories = @(@{ path = 'force-app' })
    } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $ProjectDirectory 'sfdx-project.json')
    @{
        schemaVersion = 1
        coverage = @{
            minimumPercent = 75
            testClass = 'Configured_Test'
            classNamePattern = 'AAREG_%'
        }
        packageInstallKeyEnvironmentVariable = 'PACKAGE_INSTALL_KEY'
    } | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $ProjectDirectory 'sf-project.config.json')

    $secret = 'offline-installation-key'
    $result = Invoke-Scenario @(
        '-TargetOrg', 'offline-scratch',
        '-MinCoverage', '82',
        '-TestClass', 'Custom Test Class',
        '-SkipInstall',
        '-SkipDeploy',
        '-InstallationKey', $secret,
        '-DryRun'
    )
    Assert-True ($result.ExitCode -eq 0) "dry-run delegates successfully: $($result.Output)"
    Assert-True ($result.Output -match 'Would run Apex test Custom Test Class') 'test class override is forwarded as one value'
    Assert-True ($result.Output -match 'Would query aggregate Apex coverage') 'coverage query is included in the plan'
    Assert-True ($result.Output -notmatch 'Would install package|Would deploy force-app') 'skip switches suppress install and deploy'
    Assert-True (-not $result.Output.Contains($secret)) 'installation key is not printed'

    $result = Invoke-Scenario @('-TestRunAll', '-SkipInstall', '-SkipDeploy', '-DryRun')
    Assert-True ($result.ExitCode -eq 0) 'run-all dry-run succeeds without contacting Salesforce'
    Assert-True ($result.Output -match 'Would run all Apex tests') 'run-all option reaches sf-project'

    Write-Host "Passed: $Passed"
}
finally {
    if (Test-Path -LiteralPath $WorkDirectory) {
        Remove-Item -LiteralPath $WorkDirectory -Recurse -Force
    }
}
