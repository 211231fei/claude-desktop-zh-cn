#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHANNEL="auto"
ACTION="apply"
EXPERIMENTAL=0
DRY=0
RESIGN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -c|--channel) CHANNEL="$2"; shift 2 ;;
    --restore) ACTION="restore"; shift ;;
    --experimental-webview) EXPERIMENTAL=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --resign) RESIGN=1; shift ;;
    *) shift ;;
  esac
done

log() {
  printf '\033[36m[汉化] %s\033[0m\n' "$*"
}

if [[ "$CHANNEL" == "auto" || "$CHANNEL" == "all" ]]; then
  CHANNELS=(desktop vscode cli)
elif [[ "$CHANNEL" == "desktop" || "$CHANNEL" == "vscode" || "$CHANNEL" == "cli" ]]; then
  CHANNELS=("$CHANNEL")
else
  echo "Unknown channel: $CHANNEL" >&2
  exit 2
fi

find_asars() {
  local candidates=(
    "/Applications/Claude.app/Contents/Resources/app.asar"
    "$HOME/Applications/Claude.app/Contents/Resources/app.asar"
  )
  local c
  for c in "${candidates[@]}"; do
    if [[ -f "$c" ]]; then
      echo "$c"
    fi
  done
  find "$HOME/Applications" "/Applications" -maxdepth 4 -name app.asar -path '*Claude.app*' 2>/dev/null || true
}

patch_desktop() {
  log "Desktop channel"
  if ! command -v node >/dev/null 2>&1; then
    echo "Node.js is required for the asar patch. Install Node, then run: npm install" >&2
    exit 3
  fi
  local asars
  asars="$(find_asars | sort -u)"
  if [[ -z "$asars" ]]; then
    log "No Claude Desktop app.asar found."
    return
  fi
  while IFS= read -r asar; do
    log "Asar desktop: $asar"
    if [[ "$DRY" == 1 ]]; then
      log "[dry-run] would patch $asar"
      continue
    fi
    node "$ROOT/tools/asar-apply.js" \
      --asar "$asar" \
      --action "$ACTION" \
      --source "$ROOT/dist" \
      --backup-dir "$ROOT/workspace/backup/asar"
    if [[ "$RESIGN" == 1 ]] && command -v codesign >/dev/null 2>&1; then
      local app="${asar%/Contents/Resources/app.asar}.app"
      codesign --force --deep --sign - "$app" || echo "Warning: codesign failed; app may not launch without re-signing." >&2
    fi
  done <<< "$asars"
}

patch_vscode() {
  log "VS Code channel"
  local roots=(
    "$HOME/.vscode/extensions"
    "$HOME/.vscode-insiders/extensions"
    "$HOME/.vscode-oss/extensions"
    "$HOME/.cursor/extensions"
    "$HOME/.windsurf/extensions"
  )
  local dirs=()
  local r
  for r in "${roots[@]}"; do
    if [[ -d "$r" ]]; then
      while IFS= read -r d; do
        dirs+=("$d")
      done < <(find "$r" -maxdepth 1 -type d -name 'anthropic.claude-code-*' 2>/dev/null || true)
    fi
  done
  if [[ ${#dirs[@]} -eq 0 ]]; then
    log "No Claude Code VS Code extension found."
    return
  fi
  local dir
  for dir in "${dirs[@]}"; do
    local pkg="$dir/package.json"
    [[ -f "$pkg" ]] || continue
    local ext
    ext="$(basename "$dir")"
    local nls="$dir/package.nls.zh-cn.json"
    local webview="$dir/webview/index.js"
    local backup="$ROOT/workspace/backup/vscode/$ext/webview-index.js"
    log "VS Code extension: $dir"
    if [[ "$ACTION" == "restore" ]]; then
      if [[ -f "$nls" ]]; then
        rm -f "$nls"
        log "Removed $nls"
      fi
      if [[ "$EXPERIMENTAL" == 1 && -f "$backup" && -f "$webview" ]]; then
        cp "$backup" "$webview"
        log "Restored webview $webview"
      fi
      continue
    fi
    if [[ "$DRY" == 1 ]]; then
      log "[dry-run] would write $nls"
      continue
    fi
    node "$ROOT/tools/vscode-nls.js" --package "$pkg" --locale zh-CN
    if [[ "$EXPERIMENTAL" == 1 && -f "$webview" ]]; then
      mkdir -p "$(dirname "$backup")"
      [[ -f "$backup" ]] || cp "$webview" "$backup"
      node "$ROOT/tools/vscode-webview-zh.js" \
        --webview "$webview" \
        --strings "$ROOT/tools/webview-strings.zh-CN.json" \
        --backup "$backup" \
        --action apply
    fi
  done
}

patch_cli() {
  log "CLI channel"
  local cli
  cli="$(command -v claude || true)"
  if [[ -z "$cli" ]]; then
    log "Claude Code CLI not found on PATH."
    return
  fi
  log "Claude Code CLI: $cli"
  log "CLI 2.1.x has no built-in zh-CN locale resources; use bin/claude-zh as a future-proof launcher."
}

for ch in "${CHANNELS[@]}"; do
  case "$ch" in
    desktop) patch_desktop ;;
    vscode) patch_vscode ;;
    cli) patch_cli ;;
  esac
done

log "All requested channels processed."
