#!/usr/bin/env node
/**
 * Fill the gitignored build env files with the local-stack values.
 *
 * Why: `./udan bootstrap` only copies `environments/<example>` to `environments/local.env`
 * when the file is missing. A fresh checkout therefore builds with empty URLs, realm and
 * client id, so the Client cannot sign in and every SDK request is rejected before it is
 * sent. This script fills the local-stack keys when their value is empty and never
 * overwrites a value someone set on purpose.
 *
 * The values are public local-development constants:
 *   - the Server listens on http://localhost:11081 with REST base /api;
 *   - Keycloak listens on http://localhost:8080;
 *   - the extension realm is UDAN-Plugin and its public PKCE client is udan-extension
 *     (infra/keycloak/realms/udan-plugin-realm.json).
 *
 * Usage: node scripts/seed-dev-env.mjs [client|sdk ...]   (default: both)
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

/** Repo, its env schema and the local-stack values for keys that are empty. */
const TARGETS = {
  client: {
    dir: "Digital_Assistant_Client",
    example: "environments/env.example",
    values: {
      baseTestURL: "http://localhost:11081/api",
      keycloakTestUrl: "http://localhost:8080",
      keycloakRealm: "UDAN-Plugin",
      keycloakClientId: "udan-extension",
      keycloakPublicClientId: "udan-extension",
    },
  },
  sdk: {
    dir: "Digital-Assistant-SDK",
    example: "environments/local.env.example",
    values: {
      baseTestURL: "http://localhost:11081/api",
      keycloakTestUrl: "http://localhost:8080",
    },
  },
};

const ASSIGNMENT = /^(\s*(?:export\s+)?)([A-Za-z_][A-Za-z0-9_]*)(\s*=\s*)(.*)$/;

const isEmpty = (raw) => {
  const value = raw.trim();
  return value === "" || value === '""' || value === "''";
};

function schemaKeys(file) {
  const keys = new Set();
  for (const line of fs.readFileSync(file, "utf8").split(/\r?\n/)) {
    const match = ASSIGNMENT.exec(line);
    if (match) keys.add(match[2]);
  }
  return keys;
}

function seed(name) {
  const target = TARGETS[name];
  const repoDir = path.join(ROOT, target.dir);
  const example = path.join(repoDir, target.example);
  const file = path.join(repoDir, "environments", "local.env");

  if (!fs.existsSync(repoDir)) {
    console.log(`seed-dev-env: ${name} is not cloned, skipped`);
    return;
  }
  if (!fs.existsSync(example)) {
    console.warn(`seed-dev-env: ${name} schema ${path.relative(ROOT, example)} not found, skipped`);
    return;
  }

  const schema = schemaKeys(example);
  if (!fs.existsSync(file)) fs.copyFileSync(example, file);

  const lines = fs.readFileSync(file, "utf8").split(/\r?\n/);
  const seen = new Set();
  const set = [];
  const out = lines.map((line) => {
    const match = ASSIGNMENT.exec(line);
    if (!match) return line;
    const key = match[2];
    seen.add(key);
    if (!(key in target.values)) return line;
    if (!isEmpty(match[4])) return line; // keep a real value
    const value = target.values[key];
    if (value === "") return line;
    set.push(key);
    return `${match[1]}${key}=${value}`;
  });

  for (const [key, value] of Object.entries(target.values)) {
    if (seen.has(key) || !schema.has(key) || value === "") continue;
    out.push(`${key}=${value}`);
    set.push(key);
  }

  if (set.length === 0) {
    console.log(`seed-dev-env: ${name}: ${path.relative(ROOT, file)} already has the local-stack values`);
    return;
  }

  let text = out.join("\n");
  if (!text.endsWith("\n")) text += "\n";
  fs.writeFileSync(file, text);
  console.log(`seed-dev-env: ${name}: set ${set.join(", ")} in ${path.relative(ROOT, file)}`);
}

const names = process.argv.slice(2);
for (const name of names.length ? names : Object.keys(TARGETS)) {
  if (!TARGETS[name]) {
    console.error(`seed-dev-env: unknown target "${name}" (known: ${Object.keys(TARGETS).join(", ")})`);
    process.exitCode = 2;
    continue;
  }
  seed(name);
}
