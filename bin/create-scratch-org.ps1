$ErrorActionPreference = 'Stop'
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    [Console]::Error.WriteLine('Node.js 22 or newer is required to run sf-project.')
    exit 127
}

$launcher = Join-Path $PSScriptRoot 'create-scratch-org.js'
& $node.Source $launcher @args
exit $LASTEXITCODE
