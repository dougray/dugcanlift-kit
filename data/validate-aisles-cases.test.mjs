// Unit tests for validate-aisles-cases.mjs. The validator is a script, so each
// case writes a whole small table to a temp file and runs it, which is also
// how a curator uses it. The curated file is checked last, as itself.
//
//   node --test data/*.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const DIR = mkdtempSync(join(tmpdir(), "aisles-validate-"));
let n = 0;

const AISLES = ["produce", "meat", "dairy", "bakery", "frozen", "canned", "pantry", "spices", "drinks", "other"];
const TITLES = ["Produce", "Meat & seafood", "Dairy & eggs", "Bakery", "Frozen", "Canned & jarred", "Pantry",
  "Spices", "Drinks", "Other"];

// A table that passes the shape checks: ten made-up names per aisle, ten added
// lines, and a noItem line ingredient-lines.json lists as unparsed. Each test
// below changes exactly one thing. Names are invented ("zz produce 3") so no
// reference table could match them; these tests check the validator's shape
// rules, and the reference is turned off for them with --shape-only.
function table(change = (t) => t) {
  const cases = [];
  for (const a of AISLES) for (let i = 0; i < 10; i++) cases.push({ input: `zz ${a} ${i}`, kind: "name", aisle: a });
  for (let i = 0; i < 10; i++) cases.push({ input: `zz added ${i}`, kind: "added", aisle: "other", reads: null });
  cases.push({ input: "Salt to taste", kind: "noItem", aisle: "other" });
  for (let i = 0; i < 50; i++) cases.push({ input: `zz more ${i}`, kind: "name", aisle: "other" });
  return change({
    about: "test",
    aisles: [...AISLES],
    titles: [...TITLES],
    cannedUnits: ["can", "cans", "jar", "jars", "tin", "tins"],
    cases,
  });
}

function run(data, ...flags) {
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(data));
  const r = spawnSync(process.execPath, [join(HERE, "validate-aisles-cases.mjs"), path, "--shape-only", ...flags],
    { encoding: "utf8" });
  return { code: r.status, out: (r.stdout ?? "") + (r.stderr ?? "") };
}

const fails = (data, pattern) => {
  const r = run(data);
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, pattern);
};

test("the base table passes, so every failure below is the one thing changed", () => {
  const r = run(table());
  assert.equal(r.code, 0, r.out);
});

test("an aisle that is not one of the ten fails", () => {
  fails(table((t) => { t.cases[0].aisle = "deli"; return t; }), /aisle "deli" is not one of the ten/);
});

test("the aisles must be the ten ids, in display order", () => {
  fails(table((t) => { t.aisles = [...AISLES].reverse(); return t; }), /aisles: must be/);
});

test("the titles must be the approved headings, in display order", () => {
  fails(table((t) => { t.titles[6] = "Pantry (dry goods, oils, sauces, baking)"; return t; }), /titles: must be/);
});

test("a duplicate case fails", () => {
  fails(table((t) => { t.cases.push({ ...t.cases[0] }); return t; }), /duplicate/);
});

test("the same name with and without a unit is two cases, not a duplicate", () => {
  const r = run(table((t) => {
    t.cases.push({ input: "zz tomatoes", kind: "name", aisle: "produce" });
    t.cases.push({ input: "zz tomatoes", kind: "name", unit: "can", aisle: "canned" });
    return t;
  }));
  assert.equal(r.code, 0, r.out);
});

test("an unknown kind fails", () => {
  fails(table((t) => { t.cases[0].kind = "label"; return t; }), /kind "label"/);
});

test("a noItem case that is not other fails", () => {
  fails(table((t) => { t.cases.find((c) => c.kind === "noItem").aisle = "spices"; return t; }),
    /noItem .* must be "other"/);
});

test("a noItem line the parser table does not list as unparsed fails", () => {
  fails(table((t) => { t.cases.find((c) => c.kind === "noItem").input = "2 eggs"; return t; }),
    /not an unparsed line in ingredient-lines\.json/);
});

test("a can or jar unit case that is not canned fails", () => {
  fails(table((t) => { t.cases.push({ input: "zz salsa", kind: "name", unit: "jar", aisle: "pantry" }); return t; }),
    /unit "jar" .* must be "canned"/);
});

test("an added case whose reading has a can unit must be canned too", () => {
  fails(table((t) => {
    t.cases.push({ input: "zz Beans, 2 cans", kind: "added", aisle: "pantry", reads: { item: "zz Beans", unit: "cans" } });
    return t;
  }), /unit "cans" .* must be "canned"/);
});

test("an added case must say what it reads", () => {
  fails(table((t) => { delete t.cases.find((c) => c.kind === "added").reads; return t; }), /reads/);
});

test("an added case that reads nothing must be other", () => {
  fails(table((t) => { t.cases.find((c) => c.kind === "added").aisle = "produce"; return t; }),
    /reads nothing, so .* must be "other"/);
});

test("a unit on a noItem or added case fails: an added case's unit is in its reading", () => {
  fails(table((t) => { t.cases.find((c) => c.kind === "added").unit = "can"; return t; }), /no "unit"/);
});

test("fewer than 160 cases fails", () => {
  fails(table((t) => { t.cases = t.cases.slice(0, 159); return t; }), /at least 160/);
});

test("fewer than ten cases for an aisle fails", () => {
  fails(table((t) => { t.cases = t.cases.filter((c) => c.input !== "zz bakery 0"); return t; }),
    /bakery has 9 cases/);
});

test("fewer than ten added cases fails", () => {
  fails(table((t) => { t.cases = t.cases.filter((c) => c.input !== "zz added 0"); return t; }), /9 added cases/);
});

test("a stale checksum fails, and --write-checksum is refused while anything else fails", () => {
  const data = table();
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(data));
  writeFileSync(path.replace(/\.json$/, ".sha256"), "0".repeat(64) + "\n");
  const r = spawnSync(process.execPath, [join(HERE, "validate-aisles-cases.mjs"), path, "--shape-only"], { encoding: "utf8" });
  assert.equal(r.status, 1);
  assert.match(r.stdout, /stale/);
  const bad = { ...data, aisles: [] };
  writeFileSync(path, JSON.stringify(bad));
  const w = spawnSync(process.execPath, [join(HERE, "validate-aisles-cases.mjs"), path, "--shape-only", "--write-checksum"],
    { encoding: "utf8" });
  assert.equal(w.status, 1);
  assert.match(w.stdout, /REFUSED/);
  assert.equal(readFileSync(path.replace(/\.json$/, ".sha256"), "utf8"), "0".repeat(64) + "\n");
});

test("the curated file passes, checksum included", () => {
  const r = spawnSync(process.execPath, [join(HERE, "validate-aisles-cases.mjs")], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
