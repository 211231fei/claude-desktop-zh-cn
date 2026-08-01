param(
  [string]$PackageRoot = ''
)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $PSScriptRoot
$node = (Get-Command node.exe -ErrorAction Stop).Source
$js = Join-Path $PSScriptRoot 'verify-installed.js'
$args = @("`"$js`"")
if ($PackageRoot) {
  $args += "`"$PackageRoot`""
}

$p = Start-Process $node -Verb RunAs -Wait -PassThru -WindowStyle Hidden -ArgumentList $args
if ($p.ExitCode -ne 0) {
  $err = Join-Path $scriptDir 'workspace\verify-error.txt'
  if (Test-Path -LiteralPath $err) {
    Get-Content -LiteralPath $err -Encoding UTF8
  }
  exit $p.ExitCode
}
