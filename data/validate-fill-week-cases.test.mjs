// Unit tests for validate-fill-week-cases.mjs. Each test writes a whole small
// file to a temp folder and runs the validator on it, as a curator would; the
// curated file is checked last, as itself.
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
const SCRIPT = join(HERE, "validate-fill-week-cases.mjs");
const DIR = mkdtempSync(join(tmpdir(), "fill-week-validate-"));
let n = 0;

// The curated file passes the shape checks, so each test changes one thing in it.
const curated = () => JSON.parse(readFileSync(join(HERE, "fill-week-cases.json"), "utf8"));

function run(data, ...flags) {
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(data));
  const r = spawnSync(process.execPath, [SCRIPT, path, "--shape-only", ...flags], { encoding: "utf8" });
  return { code: r.status, out: (r.stdout ?? "") + (r.stderr ?? "") };
}

const fails = (data, pattern) => {
  const r = run(data);
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, pattern);
};
const first = (t) => t.cases.find((c) => c.id === "closer-recipe-wins");

test("the curated cases pass the shape checks, so every failure below is the one thing changed", () => {
  const r = run(curated());
  assert.equal(r.code, 0, r.out);
});

test("an unknown slot word fails", () => {
  fails((() => { const t = curated(); first(t).slots = ["supper"]; return t; })(), /slot "supper"/);
});

test("an unknown slot on a planned meal fails", () => {
  fails((() => { const t = curated(); t.cases.find((c) => c.planned.length).planned[0].slot = "brunch"; return t; })(),
    /planned slot "brunch"/);
});

test("a pick on a day before today fails", () => {
  fails((() => { const t = curated(); first(t).today = "2026-12-08"; return t; })(), /a day before today/);
});

test("a pick of a recipe without macros fails", () => {
  fails((() => { const t = curated(); first(t).recipes[0].perServing = null; return t; })(), /a recipe without macros/);
});

test("a pick of an all-zero recipe fails too", () => {
  fails((() => {
    const t = curated();
    first(t).recipes[0].perServing = { calories: 0, proteinG: 0, carbsG: 0, fatG: "NaN" };
    return t;
  })(), /a recipe without macros/);
});

test("servings outside 0.5, 1, 1.5 and 2 fail", () => {
  fails((() => { const t = curated(); first(t).expect.picks[0].servings = 3; return t; })(), /3 servings/);
});

test("a summary line the spec does not allow fails", () => {
  fails((() => { const t = curated(); first(t).expect.summary = ["Suggested 1 meals for 1 days."]; return t; })(),
    /is not one the spec allows/);
});

test("a summary line that grades fails", () => {
  fails((() => { const t = curated(); first(t).expect.summary.push("Nothing to suggest."); first(t).expect.summary[1] = "Best week: 100%"; return t; })(),
    /grades/);
});

test("a figure that is neither a number nor NaN or Infinity fails", () => {
  fails((() => { const t = curated(); first(t).recipes[0].perServing.calories = "lots"; return t; })(), /perServing must be figures/);
});

test("fewer than 24 cases fails", () => {
  fails((() => { const t = curated(); t.cases = t.cases.slice(0, 23); return t; })(), /at least 24/);
});

test("a summary form no case pins fails", () => {
  fails((() => { const t = curated(); t.cases = t.cases.filter((c) => c.id !== "two-days-before-today"); return t; })(),
    /summary form "skipped-n"/);
});

test("a case without its arithmetic fails", () => {
  fails((() => { const t = curated(); delete first(t).why; return t; })(), /why must give the arithmetic/);
});

test("the reference refuses a case it disagrees with", () => {
  const t = curated();
  first(t).expect.picks[0].recipeId = "bravo";
  first(t).expect.picks[0].servings = 1.5;
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(t));
  const r = spawnSync(process.execPath, [SCRIPT, path], { encoding: "utf8" });
  assert.equal(r.status, 1);
  assert.match(r.stdout, /cook\/web\/fill-week\.js gives/);
});

test("a stale checksum fails, and --write-checksum is refused while anything else fails", () => {
  const data = curated();
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(data));
  writeFileSync(path.replace(/\.json$/, ".sha256"), "0".repeat(64) + "\n");
  const r = spawnSync(process.execPath, [SCRIPT, path, "--shape-only"], { encoding: "utf8" });
  assert.equal(r.status, 1);
  assert.match(r.stdout, /stale/);
  first(data).slots = ["supper"];
  writeFileSync(path, JSON.stringify(data));
  const w = spawnSync(process.execPath, [SCRIPT, path, "--shape-only", "--write-checksum"], { encoding: "utf8" });
  assert.equal(w.status, 1);
  assert.match(w.stdout, /REFUSED/);
  assert.equal(readFileSync(path.replace(/\.json$/, ".sha256"), "utf8"), "0".repeat(64) + "\n");
});

test("the curated file passes, reference and checksum included", () => {
  const r = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
