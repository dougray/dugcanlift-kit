#!/usr/bin/env node
// Checks data/copy-name-cases.json -- a duplicate's name, the cases every build
// is tested against -- for shape, against the reference (cook/web/copy-name.js
// through copy-name-reference.mjs), and against the checksum the other repos
// pin their copies to.
// Usage: node data/validate-copy-name-cases.mjs [path] [--write-checksum] [--shape-only]
//   (exit 1 on any error; --write-checksum re-writes copy-name-cases.sha256 from
//   a clean run, the only way that file is ever written; --shape-only leaves
//   out the reference, for the validator's own tests)
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { next } from "./copy-name-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "copy-name-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const err = (where, msg) => errors.push(`${where}: ${msg}`);
const shapeOnly = process.argv.includes("--shape-only");
const MIN_CASES = 16;
const COPY = / copy(?: [1-9][0-9]*)?$/;

if (typeof data.about !== "string" || !data.about) err("about", "must say what the file is");
const cases = Array.isArray(data.cases) ? data.cases : [];
if (!Array.isArray(data.cases)) err("cases", "must be an array");
if (cases.length < MIN_CASES) err("cases", `must hold at least ${MIN_CASES}, holds ${cases.length}`);
const ids = new Set();
cases.forEach((c, i) => {
  const where = `cases[${i}] ${c?.id ?? ""}`;
  if (typeof c?.id !== "string" || !c.id) return err(where, "id must be a non-empty string");
  if (ids.has(c.id)) err(where, "duplicate id");
  ids.add(c.id);
  if (typeof c.name !== "string") return err(where, "name must be a string");
  if (!Array.isArray(c.existing) || !c.existing.every((e) => typeof e === "string")) return err(where, "existing must be strings");
  if (typeof c.expect !== "string") return err(where, "expect must be a string");
  // What every answer looks like: lowercase " copy", then nothing or " N" from 2.
  if (!COPY.test(c.expect) || / copy 1$/.test(c.expect)) err(where, `expect ${JSON.stringify(c.expect)} must end " copy" or " copy N" (N from 2)`);
  const taken = new Set(c.existing.map((e) => e.trim().toLowerCase()));
  if (taken.has(c.expect.toLowerCase())) err(where, `expect ${JSON.stringify(c.expect)} is already taken`);
  if (!shapeOnly) {
    const got = next(c.name, c.existing);
    if (got !== c.expect) err(where, `the case says ${JSON.stringify(c.expect)}, cook/web/copy-name.js gives ${JSON.stringify(got)}`);
  }
});
console.log(`${cases.length} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
