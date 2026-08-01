#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
let packageRoot = process.argv[2] || '';

try {
  if (!packageRoot) {
    const base = 'C:\\Program Files\\WindowsApps';
    const dirs = fs
      .readdirSync(base)
      .filter((name) => name.startsWith('Claude_'))
      .sort();
    if (dirs.length === 0) {
      throw new Error('No Claude package found');
    }
    packageRoot = path.join(base, dirs[dirs.length - 1]);
  }

  const res = path.join(packageRoot, 'app', 'resources');
  const main = path.join(res, 'zh-CN.json');
  const web = path.join(res, 'ion-dist', 'i18n', 'zh-CN.json');
  const dyn = path.join(res, 'ion-dist', 'i18n', 'dynamic', 'zh-CN.json');

  const countKeys = (file) => Object.keys(JSON.parse(fs.readFileSync(file, 'utf8'))).length;

  const assetsRoot = path.join(res, 'ion-dist', 'assets');
  const jsFiles = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (entry.isFile() && entry.name.endsWith('.js')) {
        jsFiles.push(full);
      }
    }
  };
  walk(assetsRoot);

  const localeJs = jsFiles.filter((file) => {
    try {
      return fs.readFileSync(file, 'utf8').includes('"zh-CN"');
    } catch {
      return false;
    }
  });
  const shared = jsFiles.find((file) => path.basename(file) === 'shared-1-3-6x7RKF.js');
  const sharedHasZh = shared
    ? fs.readFileSync(shared, 'utf8').includes('pu=["en-US","de-DE","fr-FR","ko-KR","ja-JP","es-419","es-ES","it-IT","hi-IN","pt-BR","id-ID","zh-CN"]')
    : false;

  const result = {
    PackageRoot: packageRoot,
    MainKeys: countKeys(main),
    WebKeys: countKeys(web),
    DynamicKeys: countKeys(dyn),
    SharedHasZhCN: sharedHasZh,
    SharedFile: shared ? path.basename(shared) : null,
    LocaleJsFiles: localeJs.map((file) => path.basename(file))
  };

  const out = path.join(root, 'workspace', 'verify-installed.json');
  fs.writeFileSync(out, JSON.stringify(result, null, 2), 'utf8');
  console.log(`Verification written to ${out}`);
} catch (error) {
  const out = path.join(root, 'workspace', 'verify-error.txt');
  fs.writeFileSync(out, error.stack || error.message, 'utf8');
  console.error(error.message);
  process.exit(1);
}
