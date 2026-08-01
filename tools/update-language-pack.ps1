param(
  [string]$LogFile = (Join-Path $PSScriptRoot '..\workspace\last-run.log'),
  [switch]$NoRelaunch
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Write-Step([string]$message) {
  Write-Host "[更新] $message" -ForegroundColor Cyan
}

$principal = New-Object Security.Principal.WindowsPrincipal(
  [Security.Principal.WindowsIdentity]::GetCurrent()
)
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
  if ($NoRelaunch) {
    throw 'Administrator privileges are required.'
  }
  Write-Step '正在请求管理员权限，请在 UAC 弹窗中点击“是”...'
  $args = @(
    '-NoProfile',
    '-ExecutionPolicy', 'Bypass',
    '-File', "`"$PSCommandPath`"",
    '-LogFile', "`"$LogFile`"",
    '-NoRelaunch'
  )
  try {
    $proc = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $args -Wait -PassThru
  } catch {
    Write-Host "UAC 启动失败：$($_.Exception.Message)" -ForegroundColor Red
    exit 1
  }
  if (Test-Path $LogFile) {
    Get-Content -LiteralPath $LogFile -Encoding UTF8 -Tail 40
  }
  exit $proc.ExitCode
}

if ($LogFile) {
  New-Item -ItemType Directory -Force -Path (Split-Path $LogFile -Parent) | Out-Null
  try {
    Start-Transcript -Path $LogFile -Force | Out-Null
  } catch {
    Write-Step "日志记录不可用，继续执行：$($_.Exception.Message)"
  }
}

Write-Step 'Step 1/4: 快照当前版本英文基线'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'snapshot-any-version.ps1')
if ($LASTEXITCODE -ne 0) {
  throw 'Snapshot failed'
}

Write-Step 'Step 2/4: 增量翻译缺失文案'
& node.exe (Join-Path $root 'tools\translate.js')
if ($LASTEXITCODE -ne 0) {
  throw 'Translation failed'
}

Write-Step 'Step 3/4: 校验语言包'
& node.exe (Join-Path $root 'tools\validate.js')
if ($LASTEXITCODE -ne 0) {
  throw 'Validation failed'
}

Write-Step 'Step 4/4: 写入安装目录并修补白名单'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'repatch.ps1') -NoRelaunch
if ($LASTEXITCODE -ne 0) {
  throw 'Repatch failed'
}

if ($LogFile) {
  Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
}
Write-Step '更新完成，请重启 Claude。'
