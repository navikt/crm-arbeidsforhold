param(
    [string]$ProjectDir = (Get-Location).Path,
    [string]$TargetOrg = 'crm-arbeidsforhold',
    [string]$PackageId,
    [string]$InstallationKey,
    [double]$MinCoverage = 75,
    [switch]$SkipInstall,
    [switch]$SkipDeploy,
    [switch]$TestRunAll,
    [string]$TestClass = 'AAREG_ApplicationDecisionControllerTest',
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    [Console]::Error.WriteLine('Node.js 22 or newer is required to run sf-project.')
    exit 127
}

$cliPath = Join-Path $PSScriptRoot '../tools/salesforce-project-cli/dist/cli.js'
if (-not (Test-Path -LiteralPath $cliPath)) {
    [Console]::Error.WriteLine('Build tools/salesforce-project-cli before running the coverage check.')
    exit 127
}

$arguments = @(
    $cliPath,
    'coverage',
    'check',
    '--project-dir',
    $ProjectDir,
    '--target-org',
    $TargetOrg,
    '--minimum-coverage',
    $MinCoverage.ToString([Globalization.CultureInfo]::InvariantCulture)
)
if ($PackageId) { $arguments += @('--package-id', $PackageId) }
if ($TestRunAll) { $arguments += '--run-all' }
elseif ($TestClass) { $arguments += @('--test-class', $TestClass) }
if ($SkipInstall) { $arguments += '--skip-install' }
if ($SkipDeploy) { $arguments += '--skip-deploy' }
if ($DryRun) { $arguments += '--dry-run' }

$keyEnvironmentVariable = 'PACKAGE_INSTALL_KEY'
$configurationFile = Join-Path $ProjectDir 'sf-project.config.json'
if (Test-Path -LiteralPath $configurationFile) {
    $configuration = Get-Content -LiteralPath $configurationFile -Raw | ConvertFrom-Json
    if ($configuration.packageInstallKeyEnvironmentVariable) {
        $keyEnvironmentVariable = [string]$configuration.packageInstallKeyEnvironmentVariable
    }
}

$previousKey = [Environment]::GetEnvironmentVariable($keyEnvironmentVariable, 'Process')
if ($InstallationKey) {
    [Environment]::SetEnvironmentVariable($keyEnvironmentVariable, $InstallationKey, 'Process')
}
try {
    & $node.Source @arguments
    $exitCode = $LASTEXITCODE
}
finally {
    if ($InstallationKey) {
        [Environment]::SetEnvironmentVariable($keyEnvironmentVariable, $previousKey, 'Process')
    }
}
exit $exitCode
