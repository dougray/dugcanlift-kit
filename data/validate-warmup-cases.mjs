#!/usr/bin/env node
// Checks data/warmup-cases.json against warmup-reference.mjs and its checksum.
// Usage: node data/validate-warmup-cases.mjs [path] [--write-checksum]
// The cases were written by hand. A case the reference disagrees with is a
// question about the rule, never a reason to rewrite the case.
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { line, roundDownFor, sets } from "./warmup-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "warmup-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const ids = new Set();
const cases = data.cases ?? [];
if (cases.length < 11) errors.push(`cases: at least 11, holds ${cases.length}`);
for (const c of cases) {
  const where = `cases.${c.id}`;
  if (ids.has(c.id)) errors.push(`${where}: duplicate id`);
  ids.add(c.id);
  if (!["lb", "kg"].includes(c.unit)) errors.push(`${where}: unit must be lb or kg`);
  if (typeof c.why !== "string" || !c.why) errors.push(`${where}: why must give the arithmetic`);
  const g = c.gym ?? {};
  const kinds = ["plates", "dumbbells", "step"].filter((k) => k in g);
  if (kinds.length !== 1) { errors.push(`${where}: gym must be {plates, bar}, {dumbbells} or {step}`); continue; }
  if ("plates" in g && typeof g.bar !== "number") errors.push(`${where}: a plate gym needs a bar`);
  for (const s of c.expect?.steps ?? []) {
    if (!(s.weight > 0) || !Number.isInteger(s.reps)) errors.push(`${where}: a step needs a weight above 0 and whole reps`);
    if (s.weight >= c.working) errors.push(`${where}: a step at ${s.weight} is not below the working weight`);
  }
  const steps = sets(c.working, "plates" in g ? g.bar : null, roundDownFor(g));
  if (!isDeepStrictEqual(steps, c.expect?.steps)) errors.push(`${where}: steps are ${JSON.stringify(c.expect?.steps)}, the rule gives ${JSON.stringify(steps)}`);
  const l = line(steps, c.working, c.unit);
  if (l !== c.expect?.line) errors.push(`${where}: line is ${JSON.stringify(c.expect?.line)}, the rule gives ${JSON.stringify(l)}`);
}
console.log(`${cases.length} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
