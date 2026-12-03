// The Train validators: each passes its curated file, and each refuses a case
// the reference disagrees with (one expectation changed in a temp copy).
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
const DIR = mkdtempSync(join(tmpdir(), "train-validate-"));
const run = (script, ...args) => spawnSync(process.execPath, [join(HERE, script), ...args], { encoding: "utf8" });
const read = (name) => JSON.parse(readFileSync(join(HERE, name), "utf8"));

for (const script of ["validate-warmup-cases.mjs", "validate-deload-cases.mjs", "validate-personal-bests-cases.mjs",
  "validate-effort-cases.mjs", "validate-splits.mjs", "validate-tape-sites.mjs"]) {
  test(`${script} passes the curated file, checksum included`, () => {
    const r = run(script);
    assert.equal(r.status, 0, r.stdout + r.stderr);
  });
}

const refuses = (script, name, change, pattern) => {
  const data = read(name);
  change(data);
  const path = join(DIR, name);
  writeFileSync(path, JSON.stringify(data));
  const r = run(script, path);
  assert.equal(r.status, 1, r.stdout);
  assert.match(r.stdout, pattern);
};

test("a warm-up case the rule disagrees with is refused", () => {
  refuses("validate-warmup-cases.mjs", "warmup-cases.json", (d) => { d.cases[0].expect.steps[1].weight = 95; }, /the rule gives/);
});
test("a deload weight the rule disagrees with is refused", () => {
  refuses("validate-deload-cases.mjs", "deload-cases.json", (d) => { d.weight.find((w) => w.id === "10-by-5").expect = null; }, /the rule gives 5/);
});
test("a deload line that says deload is refused", () => {
  refuses("validate-deload-cases.mjs", "deload-cases.json",
    (d) => { d.suggestion.find((c) => c.expect).expect.lines[1] = "Time to deload."; }, /never "deload"/);
});
test("a record the rule disagrees with is refused", () => {
  refuses("validate-personal-bests-cases.mjs", "personal-bests-cases.json", (d) => { d.cases[0].expect = [{ title: "x", lines: ["Heaviest: 1 lb (was 0 lb)"] }]; }, /the rule gives/);
});
test("an effort text the rule disagrees with is refused", () => {
  refuses("validate-effort-cases.mjs", "effort-cases.json", (d) => { d.display.find((c) => c.rpe === 7.3 && c.scale === "rir").text = "2.7000000000000002"; }, /the rule gives/);
});
test("a tape site out of order is refused", () => {
  refuses("validate-tape-sites.mjs", "tape-sites.json", (d) => { d.sites.reverse(); }, /the spec's row/);
});
