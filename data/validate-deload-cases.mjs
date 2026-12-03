#!/usr/bin/env node
// Checks data/deload-cases.json against deload-reference.mjs and its checksum.
// Usage: node data/validate-deload-cases.mjs [path] [--write-checksum]
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { line, sets, suggestion, weight } from "./deload-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "deload-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const ids = new Set();
const seen = (id, where) => { if (ids.has(id)) errors.push(`${where}: duplicate id`); ids.add(id); };
for (const c of data.suggestion ?? []) {
  const where = `suggestion.${c.id}`;
  seen(c.id, where);
  if (!DAY.test(c.today)) errors.push(`${where}: today must be a day key`);
  for (const k of ["lastDeloadEnd", "snoozedUntil"]) if (c[k] !== null && !DAY.test(c[k])) errors.push(`${where}: ${k} must be a day key or null`);
  for (const l of c.lifts ?? []) {
    const keys = l.sessions.map((s) => s.dayKey);
    if (!keys.every((k) => DAY.test(k))) errors.push(`${where}: ${l.name}: sessions need day keys`);
    if (keys.some((k, i) => i > 0 && keys[i - 1] < k)) errors.push(`${where}: ${l.name}: sessions must be newest first`);
  }
  const got = suggestion(c.lifts, c.today, c.lastDeloadEnd, c.snoozedUntil);
  if (!isDeepStrictEqual(got, c.expect)) errors.push(`${where}: expect is ${JSON.stringify(c.expect)}, the rule gives ${JSON.stringify(got)}`);
  for (const s of c.expect?.lines ?? []) if (/deload/i.test(s)) errors.push(`${where}: the words say "lighter week", never "deload"`);
}
for (const c of data.weight ?? []) {
  seen(`weight.${c.id}`, `weight.${c.id}`);
  const got = weight(c.top, c.step);
  if (got !== c.expect) errors.push(`weight.${c.id}: expect ${c.expect}, the rule gives ${got}`);
}
for (const c of data.sets ?? []) if (sets(c.straight) !== c.expect) errors.push(`sets ${c.straight}: expect ${c.expect}, the rule gives ${sets(c.straight)}`);
for (const c of data.line ?? []) {
  const got = line(c.weight, c.from, c.sets, c.reps, c.unit);
  if (got !== c.expect) errors.push(`line ${c.expect}: the rule gives ${got}`);
}
const need = ["no-stall", "two-of-four", "two-of-five-is-under-half", "four-names", "ties-at-0.01", "a-lighter-week-ended-27-days-ago", "a-lighter-week-ended-28-days-ago"];
for (const id of need) if (!ids.has(id)) errors.push(`suggestion: the spec's case ${id} is missing`);
console.log(`${data.suggestion?.length ?? 0} suggestion, ${data.weight?.length ?? 0} weight, ${data.sets?.length ?? 0} sets, ${data.line?.length ?? 0} line cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
