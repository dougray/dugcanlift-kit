// ocr/web/photo-text.js, loaded as the apps load it: a classic script setting
// window.LiftPhotoText. The join cases are the Swift and Kotlin kits'; the
// preparation cases are ocr/preparation-cases.json, worked by hand.
// Run: node --test ocr/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const source = readFileSync(join(here, "photo-text.js"), "utf8");
const window = {};
vm.runInNewContext(source, { window, Uint8ClampedArray, Promise });
const P = window.LiftPhotoText;
const plain = (v) => JSON.parse(JSON.stringify(v));
const prep = JSON.parse(readFileSync(join(here, "..", "preparation.json"), "utf8"));
const cases = JSON.parse(readFileSync(join(here, "..", "preparation-cases.json"), "utf8"));

test("the constants are preparation.json's", () => {
  assert.deepEqual(plain(P.constants), prep);
});

test("gray, every vector", () => {
  for (const c of cases.gray) assert.equal(P.gray([...c.rgb, 255])[0], c.gray, JSON.stringify(c));
});

test("invert, every vector", () => {
  for (const c of cases.invert) assert.equal(P.shouldInvert(c.gray), c.inverts, JSON.stringify(c));
});

test("scale and strips, every vector", () => {
  for (const c of cases.scale) {
    assert.deepEqual(plain(P.scaledSize(c.w, c.h)), [c.outW, c.outH], JSON.stringify(c));
    assert.deepEqual(plain(P.strips(c.w, c.h)), c.strips, JSON.stringify(c));
  }
});

test("stretch, every vector", () => {
  for (const c of cases.stretch) {
    const out = Array.from(P.stretch(Uint8ClampedArray.from(c.gray)));
    if (c.out) assert.deepEqual(out, c.out, JSON.stringify(c.gray));
    else assert.deepEqual(c.picked.map((i) => out[i]), c.pickedOut);
  }
});

test("prepare: a dark picture is inverted, scaled up and stretched, in one strip", () => {
  const w = 300, h = 200;
  const data = new Uint8ClampedArray(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const v = i % 7 === 0 ? 230 : 20; // light text on dark
    data.set([v, v, v, 255], i * 4);
  }
  const strips = P.prepare({ width: w, height: h, data });
  assert.equal(strips.length, 1);
  assert.equal(strips[0].width, 1800);
  assert.equal(strips[0].height, 1200);
  const values = Array.from(strips[0].data);
  assert.equal(values.reduce((a, b) => Math.max(a, b), 0), 255);
  assert.equal(values.reduce((a, b) => Math.min(a, b), 255), 0);
  // Mostly background, and the background is now light.
  assert.ok(values.filter((v) => v > 127).length > values.length / 2);
});

test("prepare: a tall picture comes back in strips that cover it", () => {
  const w = 117, h = 600; // scaled to 1200 x 6154
  const data = new Uint8ClampedArray(w * h * 4).fill(255);
  const strips = P.prepare({ width: w, height: h, data });
  assert.deepEqual(plain(strips.map((s) => [s.width, s.height])), [[1200, 3000], [1200, 3000], [1200, 354]]);
});

test("testLinesAreTrimmedAndBlocksSeparatedByABlankLine", () => {
  assert.equal(P.join([[["  2 eggs ", ""], ["Mix well"]]]), "2 eggs\n\nMix well");
});

test("testPicturesJoinInOrder", () => {
  assert.equal(P.join([[["Pancakes", "Serves 2"]], [["2 eggs"], ["Whisk"]]]), "Pancakes\nServes 2\n\n2 eggs\n\nWhisk");
});

test("onlyAllEmptyIsAFailure", () => {
  assert.equal(P.join([[[" "]], [["Serves 4"]]]), "Serves 4");
  assert.equal(P.join([[[""]], []]), "");
  assert.equal(P.join([]), "");
});

test("aTallScreenshotIsReadInStrips", () => {
  assert.deepEqual(plain(P.joinStrips([[["a", "b"]], [["b", "c"]]])), [["a", "b", "c"]]);
  assert.deepEqual(plain(P.joinStrips([[["a"]], [["c"]]])), [["a"], ["c"]]);
  assert.deepEqual(plain(P.joinStrips([[["a", "b "]], [[" b"], ["c"]]])), [["a", "b"], ["c"]]);
  assert.deepEqual(plain(P.joinStrips([[["a"]], [[""]], [["a"]]])), [["a"]]);
});

test("testWordAccuracy", () => {
  const ten = "one two three four five six seven eight nine ten";
  assert.equal(P.wordAccuracy(ten, ten), 1);
  assert.ok(Math.abs(P.wordAccuracy(ten, ten.replace("six", "sx")) - 0.9) < 1e-12);
  assert.equal(P.wordAccuracy("Mix Well", "mix\nwell"), 1);
  assert.equal(P.wordAccuracy("a b", "x y z w v"), 0);
  assert.equal(P.wordAccuracy("", ""), 1);
});

test("the reader is asked for from this site only", () => {
  const o = plain(P.workerOptions("/lift/ocr/"));
  for (const k of ["workerPath", "corePath", "langPath"]) assert.ok(o[k].startsWith("/lift/ocr/"), k);
  assert.equal(o.workerBlobURL, false);
  assert.equal(o.cacheMethod, "none");
  assert.doesNotMatch(source, /https?:/);
  assert.doesNotMatch(source, /jsdelivr|unpkg|cdnjs/i);
  assert.equal(P.configure({ base: "/coach/ocr/" }).base, "/coach/ocr/");
});

test("a Tesseract result's blocks become lines", () => {
  const result = { data: { blocks: [
    { paragraphs: [{ lines: [{ text: "Pancakes\n" }, { text: "Serves 2" }] }] },
    { paragraphs: [{ lines: [{ text: "2 eggs" }] }, { lines: [{ text: "1 cup milk" }] }] },
  ] } };
  assert.deepEqual(plain(P.blocksOf(result)), [["Pancakes\n", "Serves 2"], ["2 eggs", "1 cup milk"]]);
  assert.deepEqual(plain(P.blocksOf({ data: {} })), []);
  assert.equal(P.join([P.blocksOf(result)]), "Pancakes\nServes 2\n\n2 eggs\n1 cup milk");
});

test("the words are the spec's, and none is here: the screens own them", () => {
  assert.doesNotMatch(source, /Reading the photo|Couldn't read|Check the numbers/);
});
