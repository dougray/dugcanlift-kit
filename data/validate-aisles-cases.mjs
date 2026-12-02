#!/usr/bin/env node
// Checks data/aisles-cases.json -- the shopping-list aisle cases every Cook
// build is tested against -- for shape, and against the checksum the other
// repos pin their copies to.
// Usage: node data/validate-aisles-cases.mjs [path] [--write-checksum] [--shape-only]
//   (exit 1 on any error; --write-checksum re-writes aisles-cases.sha256 from a
//   clean run, which is the only way that file is ever written; --shape-only
//   leaves out the reference matcher, for the validator's own tests)
//
// The cases were written by hand before any matcher existed. A case the
// matcher disagrees with is a question about the table, never a reason to
// rewrite the case to whatever the code says.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { aisleFor } from "./aisle-reference.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const CURATED = join(HERE, "aisles-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const err = (where, msg) => errors.push(`${where}: ${msg}`);

const AISLES = ["produce", "meat", "dairy", "bakery", "frozen", "canned", "pantry", "spices", "drinks", "other"];
// The approved headings (2026-11-30), in display order. "Pantry" is shown
// without the spec's parenthesis.
const TITLES = ["Produce", "Meat & seafood", "Dairy & eggs", "Bakery", "Frozen", "Canned & jarred", "Pantry",
  "Spices", "Drinks", "Other"];
const CANNED_UNITS = ["can", "cans", "jar", "jars", "tin", "tins"];
const KINDS = new Set(["name", "note", "noItem", "added"]);
const MIN_CASES = 160;
const MIN_PER_AISLE = 10;
const MIN_ADDED = 10;
const shapeOnly = process.argv.includes("--shape-only");
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

if (typeof data.about !== "string" || !data.about) err("about", "must say what the file is");
if (!same(data.aisles, AISLES)) err("aisles", `must be ${JSON.stringify(AISLES)}`);
if (!same(data.titles, TITLES)) err("titles", `must be ${JSON.stringify(TITLES)}`);
if (!same(data.cannedUnits, CANNED_UNITS)) err("cannedUnits", `must be ${JSON.stringify(CANNED_UNITS)}`);

// A noItem line must be one the shared parser table says does not parse, so
// the claim "no item" is checked rather than asserted.
const parserTable = JSON.parse(readFileSync(join(HERE, "ingredient-lines.json"), "utf8"));
const unparsedLines = new Set(parserTable.cases.filter((c) => c.unparsed === true).map((c) => c.line));

const cases = Array.isArray(data.cases) ? data.cases : [];
if (!Array.isArray(data.cases)) err("cases", "must be an array");
if (cases.length < MIN_CASES) err("cases", `must hold at least ${MIN_CASES}, holds ${cases.length}`);

const seen = new Set();
const perAisle = Object.fromEntries(AISLES.map((a) => [a, 0]));
let added = 0;
cases.forEach((c, i) => {
  const where = `cases[${i}] ${JSON.stringify(c?.input)}`;
  if (typeof c?.input !== "string" || !c.input.trim()) return err(where, "input must be a non-empty string");
  if (!KINDS.has(c.kind)) return err(where, `kind "${c.kind}" is not one of name, note, noItem, added`);
  if (!AISLES.includes(c.aisle)) return err(where, `aisle "${c.aisle}" is not one of the ten`);
  if (c.note !== undefined && typeof c.note !== "string") err(where, "note must be a string");
  const allowed = new Set(["input", "kind", "aisle", "note", ...(c.kind === "added" ? ["reads"] : []),
    ...(c.kind === "name" || c.kind === "note" ? ["unit"] : [])]);
  for (const k of Object.keys(c)) {
    if (!allowed.has(k)) err(where, k === "unit" ? `a ${c.kind} case has no "unit"` : `unknown key "${k}"`);
  }
  const key = JSON.stringify([c.kind, c.input, c.unit ?? null]);
  if (seen.has(key)) err(where, "duplicate (same kind, input and unit)");
  seen.add(key);
  perAisle[c.aisle] += 1;

  const cannedBy = (unit, label) => {
    if (unit !== undefined && typeof unit !== "string") err(where, `${label} must be a string`);
    if (CANNED_UNITS.includes(unit) && c.aisle !== "canned") {
      err(where, `unit "${unit}" is a can or jar, so the aisle must be "canned"`);
    }
  };
  if (c.kind === "name" || c.kind === "note") cannedBy(c.unit, "unit");
  if (c.kind === "noItem") {
    if (c.aisle !== "other") err(where, `a noItem line has no item, so its aisle must be "other"`);
    if (!unparsedLines.has(c.input)) err(where, "is not an unparsed line in ingredient-lines.json");
  }
  if (c.kind === "added") {
    added += 1;
    if (!("reads" in c)) return err(where, `an added case must give "reads": the item and unit its text reads as, or null`);
    if (c.reads === null) {
      if (c.aisle !== "other") err(where, `reads nothing, so its aisle must be "other"`);
    } else if (typeof c.reads !== "object" || typeof c.reads.item !== "string" || !c.reads.item.trim()
      || Object.keys(c.reads).some((k) => k !== "item" && k !== "unit")) {
      err(where, `reads must be null or { item, unit? } with a non-empty item`);
    } else {
      cannedBy(c.reads.unit, "reads.unit");
    }
  }
});
// The reference rule (cook/web/aisles.js) over every case it can run: names,
// notes, and what an added line reads as. noItem lines need a parser, which
// this repo's node code does not have; each build's own tests run them.
if (!shapeOnly) {
  cases.forEach((c, i) => {
    if (!c || !KINDS.has(c.kind) || c.kind === "noItem") return;
    if (c.kind === "added" && !(c.reads && typeof c.reads.item === "string")) return;
    const got = c.kind === "added" ? aisleFor(c.reads.item, c.reads.unit) : aisleFor(c.input, c.unit);
    if (got !== c.aisle) {
      err(`cases[${i}] ${JSON.stringify(c.input)}`, `the case says "${c.aisle}", cook/web/aisles.js gives "${got}"`
        + " (change the table, never the case)");
    }
  });
}
for (const a of AISLES) {
  if (perAisle[a] < MIN_PER_AISLE) err("cases", `${a} has ${perAisle[a]} cases; every aisle needs at least ${MIN_PER_AISLE}`);
}
if (added < MIN_ADDED) err("cases", `${added} added cases; at least ${MIN_ADDED} are needed`);

console.log(`${cases.length} cases (${AISLES.map((a) => `${a} ${perAisle[a]}`).join(", ")}; added ${added})`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
