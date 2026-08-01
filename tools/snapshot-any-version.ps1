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

$hits = Get-ChildItem "$src\ion-dist\assets" -Recurse -Filter '*.js' -ErrorAction SilentlyContinue |
  Where-Object {
    try {
      $text = [System.IO.File]::ReadAllText($_.FullName)
      $text.Contains('k0=["en-US"') -or
        $text.Contains('"en-US","de-DE","fr-FR","ko-KR","ja-JP"') -or
        [regex]::IsMatch($text, '\["en-US"(?:,\s*"[^"]*")*\]')
    } catch {
      $false
    }
  }

foreach ($hit in $hits) {
  $rel = $hit.FullName.Substring($src.Length + 1).Replace('\', '-').Replace('/', '-')
  Copy-Bytes $hit.FullName "$dst\assets\$rel"
}

$summary = @{
  PackageRoot = $PackageRoot
  Timestamp   = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
  AssetFiles  = @($hits | ForEach-Object { $_.FullName })
} | ConvertTo-Json

[System.IO.File]::WriteAllText(
  "$dst\snapshot-summary.json",
  $summary,
  (New-Object System.Text.UTF8Encoding $true)
)

Write-Host "Snapshot saved to $dst"
Write-Host "Locale JS files found: $($hits.Count)"
