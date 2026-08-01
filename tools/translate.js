#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const CONFIG_PATH = process.env.TRANSLATE_CONFIG || path.join(ROOT, 'translate.config.json');
const config = JSON.parse(fs.readFileSync(CONFIG_PATH, 'utf8'));
const apiKey = config.apiKey || process.env.TRANSLATE_API_KEY || '';
const mock = process.argv.includes('--mock');
const glossary = JSON.parse(fs.readFileSync(path.join(ROOT, 'tools/glossary.json'), 'utf8'));

function argValue(name) {
  const index = process.argv.indexOf(name);
  return index !== -1 ? process.argv[index + 1] : null;
}

const only = argValue('--only');
const maxKeys = Math.max(0, parseInt(argValue('--maxKeys') || '0', 10) || 0);

if (!mock && !apiKey) {
  console.error(
    'No API key found. Fill translate.config.json (or set TRANSLATE_API_KEY), or run with --mock to copy English as placeholders.'
  );
  process.exit(2);
}

const JOBS = [
  {
    name: 'resources',
    src: 'workspace/source/en-US.json',
    out: 'dist/resources/zh-CN.json'
  },
  {
    name: 'web-ui',
    src: 'workspace/source/i18n/en-US.json',
    out: 'dist/i18n/zh-CN.json'
  },
  {
    name: 'dynamic',
    src: 'workspace/source/i18n-dynamic/en-US.json',
    out: 'dist/i18n/dynamic/zh-CN.json'
  }
];

const glossaryText = Object.entries(glossary)
  .map(([en, zh]) => `${en} -> ${zh}`)
  .join('\n');

const SYSTEM_PROMPT = [
  'You translate desktop application UI text from English to Simplified Chinese.',
  'Return ONLY a valid JSON object. Every key must be exactly unchanged.',
  'Preserve all {placeholders}, ICU plural syntax like {count, plural, one {...} other {...}}, HTML tags, markdown, \\n, and escaped quotes.',
  'Do not translate product and technical names: Claude, Claude Code, Anthropic, MCP, API, Skills, Cowork, Artifacts, Workspace, Slack, GitHub.',
  'Use this glossary when the term appears in context:',
  glossaryText,
  'Use natural Simplified Chinese. Prefer concise button text; prefer "你" in casual UI and "您" in formal dialogs.',
  'Keep brand casing such as Code, Pro, Max, Enterprise, Free, Sonnet, Haiku, Opus unchanged.'
].join('\n');

function delay(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function buildUrl() {
  let base = String(config.baseUrl || '').trim().replace(/\/+$/, '');
  if (!base) {
    throw new Error('Set baseUrl in translate.config.json, e.g. https://api.openai.com/v1');
  }
  if (/\/chat\/completions$/i.test(base)) {
    return base;
  }
  return `${base}/chat/completions`;
}

function parseJson(content) {
  let text = String(content || '').trim();
  const fence = text.match(/```(?:json)?\s*([\s\S]*?)\s*```/);
  if (fence) {
    text = fence[1].trim();
  }
  const start = text.indexOf('{');
  const end = text.lastIndexOf('}');
  if (start !== -1 && end > start) {
    text = text.slice(start, end + 1);
  }
  return JSON.parse(text);
}

async function post(body, useJsonMode) {
  const headers = { 'Content-Type': 'application/json' };
  if (apiKey) {
    headers.Authorization = `Bearer ${apiKey}`;
  }
  if (useJsonMode) {
    body.response_format = { type: 'json_object' };
  }
  const res = await fetch(buildUrl(), {
    method: 'POST',
    headers,
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(config.timeoutMs || 120000)
  });
  const text = await res.text();
  if (!res.ok) {
    const err = new Error(`HTTP ${res.status}: ${text.slice(0, 500)}`);
    err.status = res.status;
    err.body = text;
    throw err;
  }
  return JSON.parse(text);
}

async function callModel(batch) {
  const body = {
    model: config.model || 'gpt-4o-mini',
    temperature: 0.2,
    ...(config.maxTokens ? { max_tokens: config.maxTokens } : {}),
    messages: [
      { role: 'system', content: SYSTEM_PROMPT },
      {
        role: 'user',
        content:
          'Translate this UI string object from English to Simplified Chinese. ' +
          'Keep every key exactly as-is. Return only valid JSON.\n\n' +
          JSON.stringify(batch)
      }
    ]
  };

  const maxRetries = config.maxRetries || 3;
  for (let attempt = 0; attempt <= maxRetries; attempt++) {
    try {
      const data = await post(body, config.jsonMode !== false);
      const content = data.choices?.[0]?.message?.content;
      if (!content) {
        throw new Error('Model returned an empty response');
      }
      const result = parseJson(content);
      const missing = Object.keys(batch).filter((key) => !(key in result));
      if (missing.length > 0) {
        throw new Error(`Response missing ${missing.length} keys`);
      }
      return result;
    } catch (err) {
      if (err.status === 400 && config.jsonMode !== false) {
        config.jsonMode = false;
      }
      if (attempt === maxRetries) {
        throw err;
      }
      await delay(1000 * (attempt + 1) + Math.random() * 500);
    }
  }
}

function makeBatches(entries, size) {
  const batches = [];
  for (let i = 0; i < entries.length; i += size) {
    batches.push(entries.slice(i, i + size));
  }
  return batches;
}

async function mapLimit(items, limit, fn) {
  const results = new Array(items.length);
  let next = 0;
  async function worker() {
    while (next < items.length) {
      const index = next++;
      results[index] = await fn(items[index], index);
    }
  }
  const workers = Array.from(
    { length: Math.max(1, Math.min(limit, items.length)) },
    () => worker()
  );
  await Promise.all(workers);
  return results;
}

async function translateEntries(entries, depth = 0) {
  if (entries.length === 0) {
    return {};
  }
  try {
    return await callModel(Object.fromEntries(entries));
  } catch (err) {
    if (entries.length === 1 || depth >= 4) {
      throw err;
    }
    const mid = Math.ceil(entries.length / 2);
    const [left, right] = await Promise.all([
      translateEntries(entries.slice(0, mid), depth + 1),
      translateEntries(entries.slice(mid), depth + 1)
    ]);
    return { ...left, ...right };
  }
}

async function translateJob(job) {
  const srcPath = path.join(ROOT, job.src);
  const outPath = path.join(ROOT, job.out);
  const partialPath = `${outPath}.partial.json`;
  fs.mkdirSync(path.dirname(outPath), { recursive: true });

  const src = JSON.parse(fs.readFileSync(srcPath, 'utf8'));
  let partial = fs.existsSync(partialPath)
    ? JSON.parse(fs.readFileSync(partialPath, 'utf8'))
    : {};
  if (Object.keys(partial).length === 0 && fs.existsSync(outPath)) {
    partial = JSON.parse(fs.readFileSync(outPath, 'utf8'));
  }
  for (const key of Object.keys(partial)) {
    if (!(key in src)) {
      delete partial[key];
    }
  }
  const keys = Object.keys(src);
  const pending = keys.filter(
    (key) => !(key in partial) || partial[key] == null || String(partial[key]).trim() === ''
  );
  const work = maxKeys > 0 ? pending.slice(0, maxKeys) : pending;
  const target = { ...partial };

  if (mock) {
    for (const key of work) {
      target[key] = src[key];
    }
    fs.writeFileSync(partialPath, JSON.stringify(target, null, 2));
    fs.writeFileSync(outPath, JSON.stringify(target, null, 2));
    console.log(`[${job.name}] mock: copied ${work.length} English values`);
    return;
  }

  const batches = makeBatches(
    work.map((key) => [key, src[key]]),
    config.batchSize || 40
  );
  console.log(`[${job.name}] total=${keys.length} pending=${pending.length} work=${work.length} batches=${batches.length}`);

  let done = 0;
  await mapLimit(batches, config.concurrency || 4, async (batch) => {
    const result = await translateEntries(batch);
    for (const [key, value] of Object.entries(result)) {
      target[key] = value;
    }
    done += batch.length;
    fs.writeFileSync(partialPath, JSON.stringify(target, null, 2));
    console.log(`[${job.name}] ${done}/${work.length}`);
  });

  fs.writeFileSync(outPath, JSON.stringify(target, null, 2));
  console.log(`[${job.name}] done: ${Object.keys(target).length} keys`);
}

async function main() {
  const jobs = only ? JOBS.filter((job) => job.name === only) : JOBS;
  if (jobs.length === 0) {
    throw new Error(`Unknown --only value: ${only}`);
  }
  for (const job of jobs) {
    await translateJob(job);
  }
  const overridesPath = path.join(ROOT, 'dist/i18n/zh-CN.overrides.json');
  fs.mkdirSync(path.dirname(overridesPath), { recursive: true });
  fs.writeFileSync(overridesPath, JSON.stringify({}, null, 2));
  console.log('Wrote dist/i18n/zh-CN.overrides.json');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
