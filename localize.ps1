param(
  [ValidateSet('auto', 'desktop', 'vscode', 'cli', 'all')]
  [string]$Channel = 'auto',
  [string]$SourceDir = (Join-Path $PSScriptRoot 'dist'),
  [switch]$Restore,
  [switch]$ExperimentalWebview,
  [switch]$SkipStop,
  [switch]$NoRelaunch,
  [switch]$DryRun,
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

function Test-Admin {
  $principal = New-Object Security.Principal.WindowsPrincipal(
    [Security.Principal.WindowsIdentity]::GetCurrent()
  )
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Desktop {
  Write-Step 'Desktop channel'
  if ($DryRun) {
    Write-Step '[dry-run] would run repatch.ps1 and asar patch'
    return
  }

  $repatch = Join-Path $root 'repatch.ps1'
  $repatchArgs = @(
    '-NoProfile',
    '-ExecutionPolicy', 'Bypass',
    '-File', $repatch,
    '-SourceDir', $SourceDir,
    '-NoRelaunch'
  )
  if ($Restore) {
    $repatchArgs += '-Restore'
  }
  if ($SkipStop) {
    $repatchArgs += '-SkipStop'
  }
  & powershell.exe $repatchArgs
  if ($LASTEXITCODE -ne 0) {
    throw 'repatch.ps1 failed'
  }

  Invoke-DesktopAsar
}

function Get-AsarCandidates {
  $list = @()
  $bases = @(
    (Join-Path $env:LOCALAPPDATA 'AnthropicClaude'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Claude'),
    (Join-Path $env:LOCALAPPDATA 'Claude'),
    (Join-Path $env:ProgramFiles 'Claude')
  )
  foreach ($base in $bases) {
    if (-not (Test-Path $base)) {
      continue
    }
    foreach ($appDir in (Get-ChildItem $base -Directory -Filter 'app-*' -ErrorAction SilentlyContinue)) {
      $list += Join-Path $appDir.FullName 'resources\app.asar'
      $list += Join-Path $appDir.FullName 'app.asar'
    }
    $list += Join-Path $base 'resources\app.asar'
    $list += Join-Path $base 'app.asar'
  }
  return @($list | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)
}

function Invoke-DesktopAsar {
  $asars = Get-AsarCandidates
  if (-not $asars) {
    Write-Step 'No Squirrel/asar-based desktop install found.'
    return
  }
  foreach ($asar in $asars) {
    Write-Step "Asar desktop: $asar"
    if ($DryRun) {
      Write-Step '[dry-run] would call tools/asar-apply.js'
      continue
    }
    $action = if ($Restore) { 'restore' } else { 'apply' }
    $backupDir = Join-Path $root 'workspace\backup\asar'
    & node.exe (Join-Path $root 'tools\asar-apply.js') `
      --asar $asar `
      --action $action `
      --source $SourceDir `
      --backup-dir $backupDir
    if ($LASTEXITCODE -ne 0) {
      throw "asar-apply failed for $asar"
    }
  }
}

function Get-VSCodeExtensionDirs {
  $roots = @(
    (Join-Path $env:USERPROFILE '.vscode\extensions'),
    (Join-Path $env:USERPROFILE '.vscode-insiders\extensions'),
    (Join-Path $env:USERPROFILE '.vscode-oss\extensions'),
    (Join-Path $env:USERPROFILE '.cursor\extensions'),
    (Join-Path $env:USERPROFILE '.windsurf\extensions')
  )
  $dirs = @()
  foreach ($r in $roots) {
    if (Test-Path $r) {
      $dirs += Get-ChildItem $r -Directory -Filter 'anthropic.claude-code-*' -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName }
    }
  }
  return @($dirs | Select-Object -Unique)
}

function Invoke-VSCode {
  Write-Step 'VS Code channel'
  $extDirs = Get-VSCodeExtensionDirs
  if (-not $extDirs) {
    Write-Step 'No Claude Code VS Code extension found.'
    return
  }
  foreach ($dir in $extDirs) {
    $pkg = Join-Path $dir 'package.json'
    if (-not (Test-Path $pkg)) {
      continue
    }
    $extName = Split-Path $dir -Leaf
    $nlsFile = Join-Path $dir 'package.nls.zh-cn.json'
    $webview = Join-Path $dir 'webview\index.js'
    $webviewBackup = Join-Path (Join-Path $root 'workspace\backup\vscode') "$extName\webview-index.js"
    Write-Step "VS Code extension: $dir"

    if ($Restore) {
      if (Test-Path $nlsFile) {
        Remove-Item -LiteralPath $nlsFile -Force
        Write-Step "Removed $nlsFile"
      }
      if ($ExperimentalWebview -and (Test-Path $webviewBackup) -and (Test-Path $webview)) {
        Copy-Bytes $webviewBackup $webview
        Write-Step "Restored webview $webview"
      }
      continue
    }

    if ($DryRun) {
      Write-Step "[dry-run] would write $nlsFile"
      continue
    }

    & node.exe (Join-Path $root 'tools\vscode-nls.js') --package $pkg --locale zh-CN
    if ($LASTEXITCODE -ne 0) {
      throw "vscode-nls failed for $pkg"
    }

    if ($ExperimentalWebview -and (Test-Path $webview)) {
      New-Item -ItemType Directory -Force -Path (Split-Path $webviewBackup -Parent) | Out-Null
      if (-not (Test-Path $webviewBackup)) {
        Copy-Bytes $webview $webviewBackup
      }
      & node.exe (Join-Path $root 'tools\vscode-webview-zh.js') `
        --webview $webview `
        --strings (Join-Path $root 'tools\webview-strings.zh-CN.json') `
        --backup $webviewBackup `
        --action apply
      if ($LASTEXITCODE -ne 0) {
        throw "webview patch failed for $webview"
      }
    }
  }
}

function Invoke-Cli {
  Write-Step 'CLI channel'
  $cmd = Get-Command claude -ErrorAction SilentlyContinue
  if (-not $cmd) {
    Write-Step 'Claude Code CLI not found on PATH.'
    return
  }
  Write-Step "Claude Code CLI: $($cmd.Source)"
  Write-Step 'CLI 2.1.x has no built-in zh-CN locale resources; use bin\claude-zh.cmd as a future-proof launcher.'
}

$isAdminNow = Test-Admin
if ($isAdminNow -and $LogFile) {
  New-Item -ItemType Directory -Force -Path (Split-Path $LogFile -Parent) | Out-Null
  try {
    Start-Transcript -Path $LogFile -Force | Out-Null
  } catch {
    Write-Step "日志记录不可用，继续执行：$($_.Exception.Message)"
  }
}

try {

$needsAdmin = ($Channel -in @('auto', 'all', 'desktop')) -and -not $Restore -and -not $DryRun
if ($needsAdmin -and -not $isAdminNow) {
  if ($NoRelaunch) {
    throw 'Administrator privileges are required for the desktop channel.'
  }
  Write-Step '正在请求管理员权限，请在 UAC 弹窗中点击“是”...'
  $relaunchArgs = @(
    '-NoProfile',
    '-ExecutionPolicy', 'Bypass',
    '-File', "`"$PSCommandPath`"",
    '-Channel', $Channel,
    '-SourceDir', "`"$SourceDir`"",
    '-LogFile', "`"$LogFile`"",
    '-NoRelaunch'
  )
  if ($Restore) {
    $relaunchArgs += '-Restore'
  }
  if ($ExperimentalWebview) {
    $relaunchArgs += '-ExperimentalWebview'
  }
  if ($SkipStop) {
    $relaunchArgs += '-SkipStop'
  }
  if ($DryRun) {
    $relaunchArgs += '-DryRun'
  }
  try {
    $proc = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList $relaunchArgs -Wait -PassThru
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

$channels = switch ($Channel) {
  'auto' { @('desktop', 'vscode', 'cli') }
  'all' { @('desktop', 'vscode', 'cli') }
  default { @($Channel) }
}

foreach ($ch in $channels) {
  switch ($ch) {
    'desktop' { Invoke-Desktop }
    'vscode' { Invoke-VSCode }
    'cli' { Invoke-Cli }
  }
}

Write-Step 'All requested channels processed.'

} finally {
  if ($isAdminNow -and $LogFile) {
    Stop-Transcript -ErrorAction SilentlyContinue | Out-Null
  }
}
