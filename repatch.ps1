param(
  [string]$SourceDir = (Join-Path $PSScriptRoot 'dist'),
  [switch]$Restore,
  [switch]$SkipStop,
  [switch]$NoRelaunch,
  [string]$LogFile = (Join-Path $PSScriptRoot 'workspace\last-run.log')
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

function Write-Step([string]$message) {
  Write-Host "[汉化] $message" -ForegroundColor Cyan
}

function Copy-Bytes([string]$from, [string]$to) {
  [System.IO.File]::WriteAllBytes($to, [System.IO.File]::ReadAllBytes($from))
}

function Grant-Path([string]$path) {
  Write-Step "Granting write access: $path"
  & takeown.exe /F $path /R /D Y 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "takeown failed for $path"
  }
  & icacls.exe $path /grant "Administrators:(OI)(CI)F" /T 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) {
    throw "icacls failed for $path"
  }
}

function Find-PackageRoot {
  $package = Get-ChildItem 'C:\Program Files\WindowsApps' -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $package) {
    throw 'No Claude package found under C:\Program Files\WindowsApps'
  }
  return $package.FullName
}

function Test-LocaleJs([string]$path) {
  try {
    $text = [System.IO.File]::ReadAllText($path)
    return $text.Contains('k0=["en-US"') -or
      $text.Contains('"en-US","de-DE","fr-FR","ko-KR","ja-JP"') -or
      [regex]::IsMatch($text, '\["en-US"(?:,\s*"[^"]*")*\]')
  } catch {
    return $false
  }
}

function Find-Targets([string]$packageRoot) {
  $resources = Join-Path $packageRoot 'app\resources'
  $jsFiles = @()
  foreach ($assetRoot in @("$resources\ion-dist\assets\v1", "$resources\ion-dist\assets")) {
    if (-not (Test-Path $assetRoot)) {
      continue
    }
    $found = @(Get-ChildItem $assetRoot -Recurse -Filter '*.js' -ErrorAction SilentlyContinue |
      Where-Object { Test-LocaleJs $_.FullName })
    if ($found) {
      $jsFiles += $found
    }
  }
  return @{
    Resources = $resources
    Js = @($jsFiles | Sort-Object FullName -Unique)
  }
}

$principal = New-Object Security.Principal.WindowsPrincipal(
  [Security.Principal.WindowsIdentity]::GetCurrent()
)
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
  if ($NoRelaunch) {
    throw 'Administrator privileges are required. Run repatch.ps1 from an elevated PowerShell.'
  }
  Write-Step '正在请求管理员权限，请在 UAC 弹窗中点击“是”...'
  $args = @(
    '-NoProfile',
    '-ExecutionPolicy', 'Bypass',
    '-File', "`"$PSCommandPath`"",
    '-SourceDir', "`"$SourceDir`"",
    '-LogFile', "`"$LogFile`"",
    '-NoRelaunch'
  )
  if ($Restore) {
    $args += '-Restore'
  }
  if ($SkipStop) {
    $args += '-SkipStop'
  }
  try {
    $proc = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $args -Wait -PassThru
  } catch {
    Write-Host "UAC 启动失败：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
  }
  if (Test-Path $LogFile) {
    Write-Step '管理员执行日志：'
    Get-Content -LiteralPath $LogFile -Encoding UTF8 -Tail 30
  }
  Write-Step "管理员进程退出码：$($proc.ExitCode)"
  if ($proc.ExitCode -ne 0) {
    exit $proc.ExitCode
  }
  exit 0
}

if ($isAdmin -and $LogFile) {
  New-Item -ItemType Directory -Force -Path (Split-Path $LogFile -Parent) | Out-Null
  try {
    Start-Transcript -Path $LogFile -Force | Out-Null
  } catch {
    Write-Step "日志记录不可用，继续执行：$($_.Exception.Message)"
  }
}

$packageRoot = Find-PackageRoot
$targets = Find-Targets $packageRoot
$resources = $targets.Resources
$jsFiles = @($targets.Js)

if (-not (Test-Path "$resources\ion-dist\i18n")) {
  throw "Expected ion-dist/i18n under $resources"
}
if ($jsFiles.Count -eq 0) {
  Write-Step '未找到语言白名单 JS，继续复制语言文件；Web UI 可能仍显示英文。'
}

if (-not $SkipStop) {
  $procs = Get-Process -Name 'Claude' -ErrorAction SilentlyContinue
  if ($procs) {
    Write-Step "Stopping Claude ($($procs.Count) process(es))"
    $procs | Stop-Process -Force
    Start-Sleep -Milliseconds 500
  }
}

$backupRoot = Join-Path $root 'workspace\backup'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupDir = Join-Path $backupRoot $stamp

$backupFiles = @(
  @{ Rel = 'resources\zh-CN.json'; Abs = "$resources\zh-CN.json" },
  @{ Rel = 'i18n\zh-CN.json'; Abs = "$resources\ion-dist\i18n\zh-CN.json" },
  @{ Rel = 'i18n\zh-CN.overrides.json'; Abs = "$resources\ion-dist\i18n\zh-CN.overrides.json" },
  @{ Rel = 'i18n\dynamic\zh-CN.json'; Abs = "$resources\ion-dist\i18n\dynamic\zh-CN.json" }
)
for ($i = 0; $i -lt $jsFiles.Count; $i++) {
  $file = $jsFiles[$i]
  $backupFiles += @{ Rel = "assets\$i-$($file.Name)"; Abs = $file.FullName }
}

if ($Restore) {
  $latest = Get-ChildItem $backupRoot -Directory -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $latest) {
    throw 'No backup found under workspace\backup'
  }
  Write-Step "Restoring from $($latest.FullName)"
  Grant-Path $resources
  foreach ($item in $backupFiles) {
    $from = Join-Path $latest.FullName $item.Rel
    if (Test-Path $from) {
      Copy-Bytes $from $item.Abs
      Write-Step "Restored $($item.Rel)"
    }
  }
  Write-Step 'Restore complete. You can now start Claude.'
  exit 0
}

Write-Step "Patching package: $packageRoot"
Grant-Path $resources

$filePairs = @(
  @{ From = Join-Path $SourceDir 'resources\zh-CN.json'; To = "$resources\zh-CN.json" },
  @{ From = Join-Path $SourceDir 'i18n\zh-CN.json'; To = "$resources\ion-dist\i18n\zh-CN.json" },
  @{ From = Join-Path $SourceDir 'i18n\zh-CN.overrides.json'; To = "$resources\ion-dist\i18n\zh-CN.overrides.json" },
  @{ From = Join-Path $SourceDir 'i18n\dynamic\zh-CN.json'; To = "$resources\ion-dist\i18n\dynamic\zh-CN.json" }
)

foreach ($pair in $filePairs) {
  if (-not (Test-Path $pair.From)) {
    throw "Missing source file: $($pair.From)"
  }
}

New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
foreach ($item in $backupFiles) {
  if (Test-Path $item.Abs) {
    $dest = Join-Path $backupDir $item.Rel
    New-Item -ItemType Directory -Force -Path (Split-Path $dest -Parent) | Out-Null
    Copy-Bytes $item.Abs $dest
  }
}
Write-Step "Backup saved to $backupDir"

foreach ($pair in $filePairs) {
  Copy-Bytes $pair.From $pair.To
  Write-Step "Copied $($pair.To)"
}

for ($i = 0; $i -lt $jsFiles.Count; $i++) {
  $file = $jsFiles[$i]
  Write-Step "Patching k0 locale array: $($file.Name)"
  & node.exe (Join-Path $root 'tools\patch-k0.js') --file $file.FullName
  if ($LASTEXITCODE -ne 0) {
    throw 'k0 patch failed'
  }

  $jsText = [System.IO.File]::ReadAllText($file.FullName)
  if (-not $jsText.Contains('"zh-CN"')) {
    throw 'zh-CN was not found in k0 array after patching'
  }
}

$verifyFiles = @(
  "$resources\zh-CN.json",
  "$resources\ion-dist\i18n\zh-CN.json",
  "$resources\ion-dist\i18n\zh-CN.overrides.json",
  "$resources\ion-dist\i18n\dynamic\zh-CN.json"
)
foreach ($file in $verifyFiles) {
  $item = Get-Item $file -ErrorAction Stop
  if ($item.Length -eq 0) {
    throw "Patched file is empty: $file"
  }
}

Write-Step 'Chinese language pack installed successfully.'
Write-Step 'Start Claude to verify. If an update replaces the files, run repatch.ps1 again.'
