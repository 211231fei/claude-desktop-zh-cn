#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const PAIRS = [
  ['workspace/source/en-US.json', 'dist/resources/zh-CN.json', 'resources'],
  ['workspace/source/i18n/en-US.json', 'dist/i18n/zh-CN.json', 'web-ui'],
  ['workspace/source/i18n-dynamic/en-US.json', 'dist/i18n/dynamic/zh-CN.json', 'dynamic']
];

function readJson(rel) {
  const full = path.join(ROOT, rel);
  if (!fs.existsSync(full)) {
    console.error(`Missing file: ${rel}`);
    process.exit(1);
  }
  return JSON.parse(fs.readFileSync(full, 'utf8'));
}

function placeholderNames(value) {
  const names = new Set();
  let depth = 0;
  let i = 0;
  while (i < value.length) {
    const ch = value[i];
    if (ch === '{') {
      depth++;
      const match = /^\{([A-Za-z_][A-Za-z0-9_]*)(?:,|})/.exec(value.slice(i));
      if (match && depth === 1) {
        names.add(match[1]);
      }
      i++;
    } else if (ch === '}') {
      depth = Math.max(0, depth - 1);
      i++;
    } else {
      i++;
    }
  }
  return names;
}

function comparePlaceholders(source, target) {
  const a = placeholderNames(source);
  const b = placeholderNames(target);
  const missing = [...a].filter((name) => !b.has(name));
  const extra = [...b].filter((name) => !a.has(name));
  return { missing, extra };
}

let failed = false;

for (const [srcRel, tgtRel, label] of PAIRS) {
  const src = readJson(srcRel);
  const tgt = readJson(tgtRel);
  const srcKeys = Object.keys(src);
  const tgtKeys = new Set(Object.keys(tgt));
  const missingKeys = srcKeys.filter((key) => !tgtKeys.has(key));
  const extraKeys = [...tgtKeys].filter((key) => !(key in src));

  if (missingKeys.length || extraKeys.length) {
    failed = true;
    console.error(
      `[${label}] key mismatch: missing=${missingKeys.length} extra=${extraKeys.length}`
    );
    if (missingKeys.length) console.error(`  missing sample: ${missingKeys.slice(0, 5).join(', ')}`);
    if (extraKeys.length) console.error(`  extra sample: ${extraKeys.slice(0, 5).join(', ')}`);
  }

  let emptyCount = 0;
  let placeholderIssues = 0;
  for (const key of srcKeys) {
    const value = tgt[key];
    if (typeof value !== 'string' || value.trim() === '') {
      emptyCount++;
      failed = true;
      continue;
    }
    const { missing, extra } = comparePlaceholders(src[key], value);
    if (missing.length || extra.length) {
      placeholderIssues++;
      failed = true;
      if (placeholderIssues <= 3) {
        console.error(
          `[${label}] placeholder issue for key ${key}: missing=${missing.join(',')} extra=${extra.join(',')}`
        );
      }
    }
  }

  console.log(
    `[${label}] keys=${srcKeys.length} empty=${emptyCount} placeholderIssues=${placeholderIssues}`
  );
}

const overridesPath = path.join(ROOT, 'dist/i18n/zh-CN.overrides.json');
if (!fs.existsSync(overridesPath)) {
  console.error('Missing dist/i18n/zh-CN.overrides.json');
  failed = true;
} else {
  const overrides = JSON.parse(fs.readFileSync(overridesPath, 'utf8'));
  if (Object.keys(overrides).length !== 0) {
    console.error('zh-CN.overrides.json should be an empty object for now');
    failed = true;
  }
}

if (failed) {
  console.error('Validation failed.');
  process.exit(1);
}
console.log('Validation passed.');
