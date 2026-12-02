// The shared photo-import files: every one pinned by ocr-files.sha256, the
// preparation numbers exactly preparation.json's keys, and every hand-worked
// vector well formed. Run: node --test ocr/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { manifest } from "./write-checksum.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const json = (name) => JSON.parse(readFileSync(join(here, name), "utf8"));

test("every file is listed in ocr-files.sha256, and nothing else is", () => {
  assert.equal(readFileSync(join(here, "ocr-files.sha256"), "utf8"), manifest(here));
});

test("preparation.json has exactly the recipe's numbers", () => {
  assert.deepEqual(json("preparation.json"), {
    lumaWeights: [0.299, 0.587, 0.114],
    invertBelowMean: 127.5,
    minShortSidePx: 1200,
    maxLongSidePx: 3000,
    stripAspect: 2.5,
    stripOverlapPx: 100,
    stretchLowPercentile: 1,
    stretchHighPercentile: 99,
  });
});

test("every preparation vector is well formed", () => {
  const c = json("preparation-cases.json");
  assert.deepEqual(Object.keys(c).sort(), ["about", "gray", "invert", "scale", "stretch"]);
  const byte = (v) => Number.isInteger(v) && v >= 0 && v <= 255;
  for (const g of c.gray) assert.ok(g.rgb.length === 3 && g.rgb.every(byte) && byte(g.gray), JSON.stringify(g));
  for (const i of c.invert) assert.ok(i.gray.every(byte) && typeof i.inverts === "boolean", JSON.stringify(i));
  for (const s of c.scale) {
    assert.ok([s.w, s.h, s.outW, s.outH].every((v) => Number.isInteger(v) && v > 0), JSON.stringify(s));
    assert.equal(s.strips[0][0], 0);
    assert.equal(s.strips.at(-1)[1], s.outH);
    for (let k = 1; k < s.strips.length; k++) assert.ok(s.strips[k][0] < s.strips[k - 1][1], "strips overlap");
  }
  for (const s of c.stretch) {
    assert.ok(s.gray.every(byte));
    if (s.out) assert.ok(s.out.length === s.gray.length && s.out.every(byte));
    else assert.ok(s.picked.length === s.pickedOut.length && s.pickedOut.every(byte));
  }
  const sizes = c.scale.map((s) => `${s.w}x${s.h}`);
  for (const want of ["600x400", "1170x2532", "4000x3000", "1170x6000"]) assert.ok(sizes.includes(want), want);
  assert.ok(c.invert.some((i) => i.gray.every((g) => g === 127) && i.inverts));
  assert.ok(c.invert.some((i) => i.gray.every((g) => g === 128) && !i.inverts));
});

test("the pictures are the recipe they say", () => {
  const recipe = readFileSync(join(here, "fixtures", "recipe.txt"), "utf8").trim().split("\n");
  const tall = readFileSync(join(here, "fixtures", "tall.txt"), "utf8").trim().split("\n");
  assert.deepEqual(tall, [...recipe, ...recipe, ...recipe]);
});
