// cook/web/copy-name.js, loaded as the apps load it: a classic script setting
// window.LiftCopyName. Every case in data/copy-name-cases.json.
// Run: node --test cook/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const window = {};
vm.runInNewContext(readFileSync(join(here, "copy-name.js"), "utf8"), { window });
const C = window.LiftCopyName;
const fixture = JSON.parse(readFileSync(join(here, "..", "..", "data", "copy-name-cases.json"), "utf8"));

test("testEveryFixtureCase", () => {
  for (const c of fixture.cases) assert.equal(C.next(c.name, c.existing), c.expect, c.id);
});

test("nonStringsInExistingAreIgnored", () => {
  assert.equal(C.next("Chili", [null, 3, "Chili copy"]), "Chili copy 2");
  assert.equal(C.next("Chili", undefined), "Chili copy");
});

test("aLongRunOfCopiesKeepsCounting", () => {
  const existing = ["Chili", "Chili copy", ...Array.from({ length: 10 }, (_, i) => `Chili copy ${i + 2}`)];
  assert.equal(C.next("Chili copy 11", existing), "Chili copy 12");
});
