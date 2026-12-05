#!/usr/bin/env node
// Checks data/tape-sites.json (the 13 tape sites: order, label, wire code,
// backup name, and the inch conversions) and its checksum.
// Usage: node data/validate-tape-sites.mjs [path] [--write-checksum]
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { roundText } from "./dough-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "tape-sites.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const SPEC = [["neck", "Neck", "n"], ["shoulders", "Shoulders", "sh"], ["chest", "Chest", "ch"], ["waist", "Waist", "wa"], ["hips", "Hips", "hi"],
  ["leftArm", "Left arm", "la"], ["rightArm", "Right arm", "ra"], ["leftForearm", "Left forearm", "lf"], ["rightForearm", "Right forearm", "rf"],
  ["leftThigh", "Left thigh", "lt"], ["rightThigh", "Right thigh", "rt"], ["leftCalf", "Left calf", "lc"], ["rightCalf", "Right calf", "rc"]];
const sites = data.sites ?? [];
if (sites.length !== SPEC.length) errors.push(`sites: ${SPEC.length} in the spec, ${sites.length} here`);
SPEC.forEach(([backup, label, wire], i) => {
  const s = sites[i] ?? {};
  if (s.backup !== backup || s.label !== label || s.wire !== wire) errors.push(`sites[${i}]: the spec's row is ${backup} / ${label} / ${wire}`);
});
for (const c of data.conversions ?? []) {
  const got = Number(roundText(c.centimeters / 2.54, 2));
  if (got !== c.inches) errors.push(`conversions ${c.centimeters} cm: expect ${c.inches} in, the rule gives ${got}`);
}
console.log(`${sites.length} sites, ${data.conversions?.length ?? 0} conversions`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
