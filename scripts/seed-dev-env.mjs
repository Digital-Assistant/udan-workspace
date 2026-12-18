#!/usr/bin/env node
// Seed the local-stack settings of the Client and the SDK (environments/local.env).
//
// Usage: node scripts/seed-dev-env.mjs [client|sdk ...]    (default: both)
//
// Per repository:
//   - skip with a log line when the repository folder or its example file is missing;
//   - create environments/local.env from the example file when it is absent;
//   - for each local-stack key: set it when it is missing or empty; never change a value that is already set.
// A second run changes no file. Node only (no shell tools), so it behaves the same on Linux, macOS and WSL 2.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const API = 'http://localhost:11081/api';
const KEYCLOAK = 'http://localhost:8080';

const TARGETS = {
  client: {
    dir: 'Digital_Assistant_Client',
    schema: 'env.example',
    values: {
      baseTestURL: API,
      keycloakTestUrl: KEYCLOAK,
      keycloakRealm: 'UDAN-Plugin',
      keycloakClientId: 'udan-extension',
      keycloakPublicClientId: 'udan-extension',
    },
  },
  sdk: {
    dir: 'Digital-Assistant-SDK',
    schema: 'local.env.example',
    values: {
      baseTestURL: API,
      keycloakTestUrl: KEYCLOAK,
    },
  },
};

const ASSIGNMENT = /^(\s*(?:export\s+)?)([A-Za-z_][A-Za-z0-9_]*)(\s*=\s*)(.*)$/;

// isEmptyValue: true for no value, or only a pair of quotes, or only a comment.
function isEmptyValue(raw) {
  const v = raw.trim();
  return v === '' || v === '""' || v === "''" || v.startsWith('#');
}

function seedTarget(name) {
  const t = TARGETS[name];
  const repo = path.join(ROOT, t.dir);
  const envDir = path.join(repo, 'environments');
  const schema = path.join(envDir, t.schema);
  const local = path.join(envDir, 'local.env');

  if (!fs.existsSync(repo) || !fs.statSync(repo).isDirectory()) {
    console.log(`seed-dev-env: ${name}: ${t.dir} not found, skipped.`);
    return;
  }
  if (!fs.existsSync(schema)) {
    console.log(`seed-dev-env: ${name}: ${path.join(t.dir, 'environments', t.schema)} not found, skipped.`);
    return;
  }

  let created = false;
  if (!fs.existsSync(local)) {
    fs.copyFileSync(schema, local);
    created = true;
  }

  const original = fs.readFileSync(local, 'utf8');
  const eol = original.includes('\r\n') ? '\r\n' : '\n';
  const lines = original.split(/\r?\n/);
  // A final newline gives a trailing empty element; drop it and add it back on write.
  const hadFinalNewline = lines.length > 0 && lines[lines.length - 1] === '';
  if (hadFinalNewline) lines.pop();

  const seen = new Set();
  const set = [];
  const out = lines.map((line) => {
    const m = ASSIGNMENT.exec(line);
    if (!m) return line;
    const key = m[2];
    if (!(key in t.values)) return line;
    if (seen.has(key)) return line;
    seen.add(key);
    if (!isEmptyValue(m[4])) return line;
    set.push(key);
    return `${m[1]}${key}${m[3]}${t.values[key]}`;
  });

  for (const [key, value] of Object.entries(t.values)) {
    if (seen.has(key)) continue;
    out.push(`${key}=${value}`);
    set.push(key);
  }

  const next = out.join(eol) + (out.length > 0 && (hadFinalNewline || set.length > 0 || created) ? eol : '');
  if (next !== original) fs.writeFileSync(local, next);

  const where = path.join(t.dir, 'environments', 'local.env');
  const made = created ? 'created, ' : '';
  console.log(`seed-dev-env: ${name}: ${where} ${made}${set.length > 0 ? `set ${set.join(', ')}` : 'already complete'}.`);
}

const args = process.argv.slice(2);
const names = args.length > 0 ? args : Object.keys(TARGETS);
for (const name of names) {
  if (!Object.hasOwn(TARGETS, name)) {
    console.error(`seed-dev-env: unknown target '${name}' (use client or sdk).`);
    process.exitCode = 2;
    continue;
  }
  seedTarget(name);
}
