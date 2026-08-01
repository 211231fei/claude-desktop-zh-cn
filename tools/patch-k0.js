#!/usr/bin/env node
'use strict';

const fs = require('fs');

function argValue(args, name) {
  const index = args.indexOf(name);
  return index !== -1 ? args[index + 1] : null;
}

const file = argValue(process.argv.slice(2), '--file');
if (!file) {
  console.error('Usage: node tools/patch-k0.js --file <path-to-c6eedc03a-CsEFTfjy.js>');
  process.exit(2);
}

let text = fs.readFileSync(file, 'utf8');
const OLD =
  'k0=["en-US","de-DE","fr-FR","ko-KR","ja-JP","es-419","es-ES","it-IT","hi-IN","pt-BR","id-ID"]';
const NEW =
  'k0=["en-US","de-DE","fr-FR","ko-KR","ja-JP","es-419","es-ES","it-IT","hi-IN","pt-BR","id-ID","zh-CN"]';

if (text.includes(NEW)) {
  console.log('k0 already includes zh-CN');
  process.exit(0);
}

if (text.includes(OLD)) {
  text = text.replace(OLD, NEW);
} else {
  const match = text.match(/k0=\[([^\]]*)\]/);
  if (!match) {
    const generic = text.match(/\["en-US"(?:,"[^"]*")*\]/);
    if (!generic) {
      console.error('Could not find k0 locale array in JS file.');
      process.exit(1);
    }
    if (!generic[0].includes('"zh-CN"')) {
      text = text.replace(generic[0], generic[0].replace(/\]$/, ',"zh-CN"]'));
    }
  } else if (!match[1].includes('"zh-CN"')) {
    text = text.replace(/k0=\[([^\]]*)\]/, `k0=[$1,"zh-CN"]`);
  }
}

fs.writeFileSync(file, text);
console.log('Patched k0 to include zh-CN');
