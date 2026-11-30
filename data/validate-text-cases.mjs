#!/usr/bin/env node
// Checks data/recipe-text-cases.json and data/shopping-text-cases.json -- the
// Share/Print text every build is tested against -- against the reference rules
// in cook-text-reference.mjs, and against the checksums the other repos pin.
// The texts are written by hand; this refuses one the rules disagree with.
// Usage: node data/validate-text-cases.mjs [recipe|shopping] [--write-checksum]
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { COUNT_UNIT, recipeText, shoppingText } from "./cook-text-reference.mjs";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const only = process.argv.slice(2).find((a) => a === "recipe" || a === "shopping");
if (only) process.argv.splice(process.argv.indexOf(only), 1);
let code = 0;

for (const kind of ["recipe", "shopping"]) {
  if (only && only !== kind) continue;
  const curated = join(here, `${kind}-text-cases.json`);
  const { path, bytes, data, writeChecksum } = readFixture(curated);
  const errors = [];
  const seen = new Set();
  if (kind === "shopping" && data.countUnit !== COUNT_UNIT) errors.push("countUnit: must be NUL followed by \"count\"");
  for (const c of data.cases ?? []) {
    const where = `${kind}.${c.id}`;
    if (seen.has(c.id)) errors.push(`${where}: duplicate id`);
    seen.add(c.id);
    if (typeof c.text !== "string" || c.text.endsWith("\n")) errors.push(`${where}: text must be a string with no trailing newline`);
    let want;
    try {
      want = kind === "recipe" ? recipeText(c) : shoppingText(c);
    } catch (e) {
      errors.push(`${where}: ${e.message}`);
      continue;
    }
    if (want !== c.text) errors.push(`${where}: text is ${JSON.stringify(c.text)}, the rules give ${JSON.stringify(want)}`);
  }
  console.log(`${kind}: ${data.cases?.length ?? 0} cases`);
  code |= checkAndReport({ path, bytes, errors, writeChecksum, curated: path === curated });
}
process.exit(code);
