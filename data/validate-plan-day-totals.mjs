#!/usr/bin/env node
// Checks data/plan-day-totals-cases.json -- the planned-day totals every build
// is tested against -- against plan-day-totals-reference.mjs and the checksum
// the other repos pin their copies to.
// Usage: node data/validate-plan-day-totals.mjs [path] [--write-checksum]
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { isDeepStrictEqual } from "node:util";
import { lines } from "./plan-day-totals-reference.mjs";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "plan-day-totals-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const FIGURES = ["calories", "proteinG", "carbsG", "fatG"];
const figures = (x) => x === null || (typeof x === "object" && FIGURES.every((k) => typeof x[k] === "number"));
const seen = new Set();
for (const c of data.cases ?? []) {
  const where = `cases.${c.id}`;
  if (seen.has(c.id)) errors.push(`${where}: duplicate id`);
  seen.add(c.id);
  if (!Array.isArray(c.meals) || !c.meals.every(figures)) errors.push(`${where}: meals must be figures or null`);
  if (!figures(c.goal)) errors.push(`${where}: goal must be figures or null`);
  if (!Array.isArray(c.lines) || ![0, 2].includes(c.lines.length)) { errors.push(`${where}: lines must hold 0 or 2 strings`); continue; }
  const want = lines(c.meals, c.goal);
  if (!isDeepStrictEqual(c.lines, want)) errors.push(`${where}: lines are ${JSON.stringify(c.lines)}, the rules give ${JSON.stringify(want)}`);
}
const spec = (data.cases ?? []).find((c) => c.id === "spec-example");
if (spec?.lines?.[0] !== "1640 of 1748 kcal") errors.push("cases.spec-example: must read 1640 of 1748 kcal, as the spec states");
console.log(`${data.cases?.length ?? 0} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
