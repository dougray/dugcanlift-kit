#!/usr/bin/env node
// Checks data/splits.json (the starter routines LIFT web, LIFT iPhone and LIFT
// Android bundle) and data/split-picks-cases.json against split-picks-reference.mjs,
// and both checksums. Exercise names are checked against exercises.db by the
// Swift kit's StarterSplitLibraryTests.
// Usage: node data/validate-splits.mjs [--write-checksum]
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { checkAndReport } from "./fixture-checksum.mjs";
import { fitting, splits } from "./split-picks-reference.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const writeChecksum = process.argv.includes("--write-checksum");
const load = (name) => { const path = join(HERE, name); const bytes = readFileSync(path); return { path, bytes, data: JSON.parse(bytes.toString("utf8")) }; };
const file = load("splits.json");
const picks = load("split-picks-cases.json");
const fileErrors = [];
const caseErrors = [];

const s = file.data;
if (s.v !== 1) fileErrors.push("v must stay 1");
const folders = new Set();
for (const r of s.routines ?? []) {
  if (typeof r.folder !== "string" || !r.folder) fileErrors.push(`routine ${r.name}: every routine has a folder`);
  folders.add(r.folder);
  if (!Array.isArray(r.exercises) || !r.exercises.length) fileErrors.push(`${r.folder} / ${r.name}: no exercises`);
  for (const e of r.exercises ?? []) {
    if (typeof e.name !== "string" || !e.name || typeof e.equipment !== "string") fileErrors.push(`${r.folder} / ${r.name}: an exercise needs a name and an equipment string`);
    if (!Number.isInteger(e.sets) || e.sets < 1) fileErrors.push(`${r.folder} / ${r.name} / ${e.name}: sets`);
    if ((e.reps == null) === (e.durationSec == null)) fileErrors.push(`${r.folder} / ${r.name} / ${e.name}: reps or durationSec, one of them`);
  }
}
const listed = new Set();
for (const sp of s.splits ?? []) {
  if (!folders.has(sp.folder)) fileErrors.push(`splits: ${sp.folder} has no routines`);
  if (listed.has(sp.folder)) fileErrors.push(`splits: ${sp.folder} twice`);
  listed.add(sp.folder);
  const [a, b] = sp.days ?? [];
  if (!Number.isInteger(a) || !Number.isInteger(b) || a < 2 || b > 6 || a > b) fileErrors.push(`splits: ${sp.folder}: days must be a range within 2-6`);
}
const GYMS = { full: [], home: ["cable", "machine"], dumbbells: ["barbell", "cable", "machine"], bodyweight: ["barbell", "dumbbell", "cable", "machine"] };
const list = splits(s);
for (const [gym, notOwned] of Object.entries(GYMS)) {
  for (let days = 2; days <= 6; days++) {
    if (!fitting(list, days, notOwned).length) fileErrors.push(`coverage: the ${gym} gym gets no split for ${days} days a week`);
  }
}
for (const c of picks.data.cases ?? []) {
  if (c.gym in GYMS && !isDeepStrictEqual(c.notOwned, GYMS[c.gym])) caseErrors.push(`cases.${c.id}: notOwned is not the ${c.gym} gym's`);
  const got = fitting(list, c.days, c.notOwned).map((x) => x.folder);
  if (!isDeepStrictEqual(got, c.expect)) caseErrors.push(`cases.${c.id}: expect ${JSON.stringify(c.expect)}, the rule gives ${JSON.stringify(got)}`);
}
console.log(`splits.json: ${s.routines?.length ?? 0} routines in ${folders.size} folders, ${list.length} strength splits`);
const a = checkAndReport({ path: file.path, bytes: file.bytes, errors: fileErrors, writeChecksum, curated: true });
console.log(`split-picks-cases.json: ${picks.data.cases?.length ?? 0} cases`);
const b = checkAndReport({ path: picks.path, bytes: picks.bytes, errors: caseErrors, writeChecksum, curated: true });
process.exit(a || b);
