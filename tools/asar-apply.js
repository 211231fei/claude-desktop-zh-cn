#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');
const os = require('os');

function argValue(args, name) {
  const index = args.indexOf(name);
  return index !== -1 ? args[index + 1] : null;
}

const args = process.argv.slice(2);
const asarPath = argValue(args, '--asar');
const action = argValue(args, '--action') || 'apply';
const sourceDir = argValue(args, '--source') || path.join(__dirname, '..', 'dist');
const backupDir = argValue(args, '--backup-dir');

if (!asarPath || !fs.existsSync(asarPath)) {
  console.error('Usage: node tools/asar-apply.js --asar <app.asar> [--action apply|restore] [--source dist] [--backup-dir dir]');
  process.exit(2);
}

let asar;
try {
  asar = require('@electron/asar');
} catch (error) {
  console.error('Missing @electron/asar. Run: npm install');
  process.exit(3);
}

const backupFile = backupDir
  ? path.join(backupDir, path.basename(asarPath) + '.orig')
  : null;

if (action === 'restore') {
  if (!backupFile || !fs.existsSync(backupFile)) {
    console.error('No asar backup found.');
    process.exit(4);
  }
  fs.copyFileSync(backupFile, asarPath);
  console.log(`Restored ${asarPath} from ${backupFile}`);
  process.exit(0);
}

if (backupFile && !fs.existsSync(backupFile)) {
  fs.mkdirSync(path.dirname(backupFile), { recursive: true });
  fs.copyFileSync(asarPath, backupFile);
  console.log(`Backup saved to ${backupFile}`);
}

const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), 'claude-zh-'));
const extractDir = path.join(tmpRoot, 'app');
fs.mkdirSync(extractDir, { recursive: true });

try {
  asar.extractAll(asarPath, extractDir);

  let resourceRoot = null;
  for (const candidate of ['resources', '.']) {
    const candidatePath = path.join(extractDir, candidate);
    if (fs.existsSync(path.join(candidatePath, 'ion-dist', 'i18n'))) {
      resourceRoot = candidatePath;
      break;
    }
  }
  if (!resourceRoot) {
    console.error('Unrecognized app.asar layout: resources/ion-dist/i18n not found.');
    process.exit(5);
  }

  const pairs = [
    { rel: 'resources/zh-CN.json', dest: 'zh-CN.json' },
    { rel: 'i18n/zh-CN.json', dest: path.join('ion-dist', 'i18n', 'zh-CN.json') },
    { rel: 'i18n/zh-CN.overrides.json', dest: path.join('ion-dist', 'i18n', 'zh-CN.overrides.json') },
    { rel: 'i18n/dynamic/zh-CN.json', dest: path.join('ion-dist', 'i18n', 'dynamic', 'zh-CN.json') }
  ];

  for (const pair of pairs) {
    const source = path.join(sourceDir, pair.rel);
    const target = path.join(resourceRoot, pair.dest);
    if (!fs.existsSync(source)) {
      console.error(`Missing source file: ${source}`);
      process.exit(6);
    }
    fs.mkdirSync(path.dirname(target), { recursive: true });
    fs.copyFileSync(source, target);
    console.log(`Copied ${source} -> ${target}`);
  }

  const assetsDir = path.join(resourceRoot, 'ion-dist', 'assets', 'v1');
  let patched = false;
  if (fs.existsSync(assetsDir)) {
    const oldArray = 'k0=["en-US","de-DE","fr-FR","ko-KR","ja-JP","es-419","es-ES","it-IT","hi-IN","pt-BR","id-ID"]';
    const newArray = 'k0=["en-US","de-DE","fr-FR","ko-KR","ja-JP","es-419","es-ES","it-IT","hi-IN","pt-BR","id-ID","zh-CN"]';
    for (const name of fs.readdirSync(assetsDir)) {
      if (!name.endsWith('.js')) {
        continue;
      }
      const file = path.join(assetsDir, name);
      let text = fs.readFileSync(file, 'utf8');
      if (!text.includes('k0=[')) {
        const generic = text.match(/\["en-US"(?:,"[^"]*")*\]/);
        if (generic && !generic[0].includes('"zh-CN"')) {
          text = text.replace(generic[0], generic[0].replace(/\]$/, ',"zh-CN"]'));
          fs.writeFileSync(file, text, 'utf8');
          patched = true;
          console.log(`Patched locale array in ${file}`);
        }
        continue;
      }
      if (text.includes(newArray)) {
        patched = true;
        continue;
      }
      if (text.includes(oldArray)) {
        text = text.replace(oldArray, newArray);
      } else {
        const match = text.match(/k0=\[([^\]]*)\]/);
        if (match && !match[1].includes('"zh-CN"')) {
          text = text.replace(/k0=\[([^\]]*)\]/, `k0=[$1,"zh-CN"]`);
        }
      }
      fs.writeFileSync(file, text, 'utf8');
      patched = true;
      console.log(`Patched k0 in ${file}`);
    }
  }
  if (!patched) {
    console.warn('k0 locale array not found; language files were still copied.');
  }

  const newAsar = path.join(tmpRoot, 'app.asar');
  asar.createPackage(extractDir, newAsar);
  fs.copyFileSync(newAsar, asarPath);
  console.log(`Applied zh-CN language pack to ${asarPath}`);
} finally {
  fs.rmSync(tmpRoot, { recursive: true, force: true });
}
