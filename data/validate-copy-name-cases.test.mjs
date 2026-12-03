// Unit tests for validate-copy-name-cases.mjs, in the style of the other
// validators' tests: a whole small file per test, the curated file last.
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
const SCRIPT = join(HERE, "validate-copy-name-cases.mjs");
const DIR = mkdtempSync(join(tmpdir(), "copy-name-validate-"));
let n = 0;

const curated = () => JSON.parse(readFileSync(join(HERE, "copy-name-cases.json"), "utf8"));

function run(data, ...flags) {
  const path = join(DIR, `t${n++}.json`);
  writeFileSync(path, JSON.stringify(data));
  const r = spawnSync(process.execPath, [SCRIPT, path, ...flags], { encoding: "utf8" });
  return { code: r.status, out: (r.stdout ?? "") + (r.stderr ?? "") };
}
const fails = (data, pattern, ...flags) => {
  const r = run(data, ...flags);
  assert.equal(r.code, 1, r.out);
  assert.match(r.out, pattern);
};

test("the curated cases pass the shape checks", () => {
  const r = run(curated(), "--shape-only");
  assert.equal(r.code, 0, r.out);
});

test("an answer that is already taken fails", () => {
  fails((() => { const t = curated(); t.cases[0].existing.push("turkey CHILI copy"); return t; })(), /already taken/, "--shape-only");
});

test("an answer not ending in copy or copy N fails", () => {
  fails((() => { const t = curated(); t.cases[0].expect = "Turkey chili (2)"; return t; })(), /must end/, "--shape-only");
});

test("copy 1 is never an answer", () => {
  fails((() => { const t = curated(); t.cases[0].expect = "Turkey chili copy 1"; return t; })(), /must end/, "--shape-only");
});

test("fewer than 16 cases fails", () => {
  fails((() => { const t = curated(); t.cases = t.cases.slice(0, 15); return t; })(), /at least 16/, "--shape-only");
});

test("the reference refuses a case it disagrees with", () => {
  fails((() => { const t = curated(); t.cases.find((c) => c.id === "copying-a-copy").expect = "Chili copy copy"; return t; })(),
    /cook\/web\/copy-name\.js gives "Chili copy 2"/);
});

test("the curated file passes, reference and checksum included", () => {
  const r = spawnSync(process.execPath, [SCRIPT], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
