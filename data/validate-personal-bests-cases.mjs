#!/usr/bin/env node
// Checks data/personal-bests-cases.json against personal-bests-reference.mjs
// and its checksum. Usage: node data/validate-personal-bests-cases.mjs [path] [--write-checksum]
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { results } from "./personal-bests-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "personal-bests-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const ids = new Set();
const LINE = /^(Heaviest: [\d.]+ (lb|kg) \(was [\d.]+ (lb|kg)\)|Most reps( at [\d.]+ (lb|kg))?: \d+ \(was \d+\)|Most volume: [\d,]+ (lb|kg) \(was [\d,]+ (lb|kg)\))$/;
for (const c of data.cases ?? []) {
  const where = `cases.${c.id}`;
  if (ids.has(c.id)) errors.push(`${where}: duplicate id`);
  ids.add(c.id);
  if (!["lb", "kg"].includes(c.unit)) errors.push(`${where}: unit must be lb or kg`);
  for (const r of c.expect ?? []) for (const l of r.lines) if (!LINE.test(l)) errors.push(`${where}: line ${JSON.stringify(l)} is not one the spec allows`);
  const got = results(c.lifts, c.unit);
  if (!isDeepStrictEqual(got, c.expect)) errors.push(`${where}: expect is ${JSON.stringify(c.expect)}, the rule gives ${JSON.stringify(got)}`);
}
console.log(`${data.cases?.length ?? 0} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
