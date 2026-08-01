#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

function argValue(args, name) {
  const index = args.indexOf(name);
  return index !== -1 ? args[index + 1] : null;
}

const args = process.argv.slice(2);
const packagePath = argValue(args, '--package');
const locale = argValue(args, '--locale') || 'zh-CN';

if (!packagePath || !fs.existsSync(packagePath)) {
  console.error('Usage: node tools/vscode-nls.js --package <path-to-package.json> [--locale zh-CN]');
  process.exit(2);
}

const scriptDir = __dirname;
const translationFile = path.join(scriptDir, `vscode-nls.${locale}.json`);
const translations = fs.existsSync(translationFile)
  ? JSON.parse(fs.readFileSync(translationFile, 'utf8'))
  : {};

const pkg = JSON.parse(fs.readFileSync(packagePath, 'utf8'));
const strings = new Set();

function add(value) {
  if (typeof value === 'string' && value.trim()) {
    strings.add(value);
  }
}

add(pkg.displayName);
add(pkg.description);

const contributes = pkg.contributes || {};

for (const command of contributes.commands || []) {
  add(command.title);
  add(command.category);
}

for (const values of Object.values(contributes.viewsContainers || {})) {
  for (const view of values || []) {
    add(view.title);
  }
}

for (const values of Object.values(contributes.views || {})) {
  for (const view of values || []) {
    add(view.name);
  }
}

const configuration = contributes.configuration || {};
add(configuration.title);
for (const prop of Object.values(configuration.properties || {})) {
  add(prop.description);
  add(prop.markdownDescription);
  for (const item of prop.enumDescriptions || []) {
    add(item);
  }
}

for (const walkthrough of contributes.walkthroughs || []) {
  add(walkthrough.title);
  add(walkthrough.description);
  for (const step of walkthrough.steps || []) {
    add(step.title);
    add(step.description);
  }
}

const nls = {};
let missing = 0;
for (const key of strings) {
  nls[key] = translations[key] || key;
  if (!translations[key]) {
    missing++;
  }
}

const target = path.join(path.dirname(packagePath), `package.nls.${locale}.json`);
fs.writeFileSync(target, JSON.stringify(nls, null, 2) + '\n', 'utf8');
console.log(`Wrote ${target} (${Object.keys(nls).length} strings, ${missing} kept in English)`);
