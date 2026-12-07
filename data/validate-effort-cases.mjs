#!/usr/bin/env node
// Checks data/effort-cases.json against effort-reference.mjs and its checksum.
// Usage: node data/validate-effort-cases.mjs [path] [--write-checksum]
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { inline, label, labeled, rpe, text } from "./effort-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "effort-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
for (const s of ["rpe", "rir"]) if (data.labels?.[s] !== label(s)) errors.push(`labels.${s}: the rule gives ${label(s)}`);
for (const c of data.display ?? []) {
  const where = `display ${c.rpe} ${c.scale}`;
  if (!["rpe", "rir"].includes(c.scale)) errors.push(`${where}: scale must be rpe or rir`);
  for (const [k, f] of [["text", text], ["inline", inline], ["labeled", labeled]]) {
    const got = f(c.rpe, c.scale);
    if (got !== c[k]) errors.push(`${where}: ${k} is ${JSON.stringify(c[k])}, the rule gives ${JSON.stringify(got)}`);
  }
}
for (const c of data.typed ?? []) {
  const got = rpe(c.typed, c.scale);
  if (got !== c.expect) errors.push(`typed ${c.typed} ${c.scale}: expect ${c.expect}, the rule gives ${got}`);
}
console.log(`${data.display?.length ?? 0} display, ${data.typed?.length ?? 0} typed cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
