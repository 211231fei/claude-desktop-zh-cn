#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');
const vm = require('vm');

function argValue(args, name) {
  const index = args.indexOf(name);
  return index !== -1 ? args[index + 1] : null;
}

const args = process.argv.slice(2);
const webviewPath = argValue(args, '--webview');
const stringsPath = argValue(args, '--strings');
const backupPath = argValue(args, '--backup');
const action = argValue(args, '--action') || 'apply';

if (!webviewPath || !fs.existsSync(webviewPath)) {
  console.error('Usage: node tools/vscode-webview-zh.js --webview <index.js> --strings <map.json> [--backup <file>] [--action apply|restore]');
  process.exit(2);
}

const stringsFile = stringsPath || path.join(__dirname, 'webview-strings.zh-CN.json');
const strings = JSON.parse(fs.readFileSync(stringsFile, 'utf8'));
const original = fs.readFileSync(webviewPath, 'utf8');

if (action === 'restore') {
  if (!backupPath || !fs.existsSync(backupPath)) {
    console.error('No backup file provided or backup does not exist.');
    process.exit(3);
  }
  fs.copyFileSync(backupPath, webviewPath);
  console.log(`Restored ${webviewPath} from ${backupPath}`);
  process.exit(0);
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

let output = original;
const replaced = [];
for (const [en, zh] of Object.entries(strings)) {
  if (en === zh) {
    continue;
  }
  const pattern = new RegExp(`(["'\`])(${escapeRegExp(en)})\\1`, 'g');
  const before = output;
  output = output.replace(pattern, (match, quote) => `${quote}${zh}${quote}`);
  const count = (before.match(pattern) || []).length;
  if (count > 0) {
    replaced.push(`${en} -> ${zh} (${count})`);
  }
}

if (backupPath && !fs.existsSync(backupPath)) {
  fs.mkdirSync(path.dirname(backupPath), { recursive: true });
  fs.copyFileSync(webviewPath, backupPath);
  console.log(`Backup saved to ${backupPath}`);
}

fs.writeFileSync(webviewPath, output, 'utf8');

try {
  new vm.Script(output, { filename: webviewPath });
} catch (error) {
  if (backupPath && fs.existsSync(backupPath)) {
    fs.copyFileSync(backupPath, webviewPath);
  }
  console.error('Syntax check failed; original webview restored.');
  console.error(error.message);
  process.exit(1);
}

console.log(`Patched ${webviewPath}`);
for (const line of replaced) {
  console.log(`  ${line}`);
}
console.log(`Total replacements: ${replaced.length}`);
