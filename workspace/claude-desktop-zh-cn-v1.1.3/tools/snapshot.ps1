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

$js = $null
foreach ($assetRoot in @("$src\ion-dist\assets\v1", "$src\ion-dist\assets")) {
  if (-not (Test-Path $assetRoot)) {
    continue
  }
  $js = Get-ChildItem $assetRoot -Recurse -Filter '*.js' -ErrorAction SilentlyContinue |
    Where-Object {
      try {
        $text = [System.IO.File]::ReadAllText($_.FullName)
        $text.Contains('k0=["en-US"') -or
          $text.Contains('"en-US","de-DE","fr-FR","ko-KR","ja-JP"') -or
          [regex]::IsMatch($text, '\["en-US"(?:,\s*"[^"]*")*\]')
      } catch {
        $false
      }
    } |
    Select-Object -First 1
  if ($js) {
    break
  }
}
if ($js) {
  Copy-Bytes $js.FullName "$dst\assets\$($js.Name)"
}

Write-Host "Snapshot saved to $dst"
