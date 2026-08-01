param(
  [string]$PackageRoot = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $PackageRoot) {
  $PackageRoot = (Get-ChildItem 'C:\Program Files\WindowsApps' -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}

if (-not $PackageRoot -or -not (Test-Path "$PackageRoot\app\resources\ion-dist\i18n")) {
  throw 'Claude package resources not found.'
}

$src = "$PackageRoot\app\resources"
$dst = "$root\workspace\source"
New-Item -ItemType Directory -Force -Path "$dst\i18n", "$dst\i18n-dynamic", "$dst\assets" | Out-Null

function Copy-Bytes([string]$from, [string]$to) {
  [System.IO.File]::WriteAllBytes($to, [System.IO.File]::ReadAllBytes($from))
}

Copy-Bytes "$src\en-US.json" "$dst\en-US.json"
Copy-Bytes "$src\ion-dist\i18n\en-US.json" "$dst\i18n\en-US.json"
Copy-Bytes "$src\ion-dist\i18n\dynamic\en-US.json" "$dst\i18n-dynamic\en-US.json"

$js = Get-ChildItem "$src\ion-dist\assets\v1" -Filter 'c6eedc03a-*.js' -ErrorAction SilentlyContinue |
  Select-Object -First 1
if ($js) {
  Copy-Bytes $js.FullName "$dst\assets\$($js.Name)"
}

Write-Host "Snapshot saved to $dst"
