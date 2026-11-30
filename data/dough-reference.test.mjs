import assert from "node:assert/strict";
import { test } from "node:test";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import * as dough from "./dough-reference.mjs";

const data = JSON.parse(readFileSync(join(dirname(fileURLToPath(import.meta.url)), "dough-cases.json"), "utf8"));
const spec = { style: "neapolitan", pieces: 6, pieceGrams: 425, yeastType: "instant", fermentation: "sameDay", percents: null };

// The spec's worked example (section 2), from the numbers worked by hand there,
// not from this file's own output.
test("the spec's worked example, unrounded", () => {
  const [flour, water, salt, yeast] = dough.rows(data, spec);
  assert.equal(Math.round(flour.grams * 100) / 100, 1544.52);
  assert.equal(Math.round(water.grams * 100) / 100, 957.60);
  assert.equal(Math.round(salt.grams * 100) / 100, 43.25);
  assert.equal(Math.round(yeast.grams * 100) / 100, 4.63);
});

test("the spec's worked example, shown", () => {
  assert.deepEqual(dough.rows(data, spec).map((r) => dough.amountText(r.grams, "g", r.isYeast)),
    ["1,545 g", "958 g", "43 g", "4.6 g"]);
  assert.deepEqual(dough.rows(data, spec).map((r) => dough.percentText(r.percent, r.isYeast)),
    ["100%", "62%", "2.8%", "0.3%"]);
  assert.equal(dough.summary(data, spec, "g"), "6 pieces · 425 g each · 2,550 g of dough");
  assert.equal(dough.recipeTitle(data, spec, "g"), "Neapolitan dough, 6 × 425 g");
  assert.deepEqual(dough.recipeLines(data, spec),
    ["1545 g bread flour", "958 g water", "43 g salt", "4.6 g instant dry yeast"]);
});

test("rounding is half away from zero on the shortest decimal string", () => {
  assert.equal(dough.roundText(1.005, 2), "1.01"); // the binary value is 1.00499999...
  assert.equal(dough.roundText(2.5, 0), "3");
  assert.equal(dough.roundText(0.075, 2), "0.08");
  assert.equal(dough.roundText(0.44999999999999996, 2), "0.45");
  assert.equal(dough.roundText(62, 1), "62");
  assert.equal(dough.roundText(0, 1), "0");
  assert.equal(dough.roundText(1e-7, 2), "0");
  assert.equal(dough.roundText(-2.5, 0), "-3");
});

test("digits are grouped with a comma", () => {
  assert.equal(dough.grouped("1545"), "1,545");
  assert.equal(dough.grouped("2550.6"), "2,550.6");
  assert.equal(dough.grouped("999"), "999");
  assert.equal(dough.grouped("1234567"), "1,234,567");
});

test("ounces show two decimals and never a false zero", () => {
  assert.equal(dough.amountText(4.6, "oz", true), "0.16 oz");
  assert.equal(dough.amountText(0.1, "oz", true), "<0.01 oz");
  assert.equal(dough.amountText(0, "oz", true), "0 oz");
  assert.equal(dough.amountText(14 * dough.GRAMS_PER_OUNCE, "oz", false), "14 oz");
});

test("yeast type and fermentation move flour and water but not the total", () => {
  const fresh = { ...spec, yeastType: "fresh", fermentation: "overnight" };
  const a = dough.rows(data, spec), b = dough.rows(data, fresh);
  const sum = (rs) => rs.reduce((t, r) => t + r.grams, 0);
  assert.ok(Math.abs(sum(a) - 2550) < 1e-9);
  assert.ok(Math.abs(sum(b) - 2550) < 1e-9);
  assert.ok(b[0].grams < a[0].grams, "more yeast takes a little flour");
  assert.equal(b[3].percent, 0.3 * 3 * 0.5);
});

test("each pizza style's default piece weight is its diameter suggestion", () => {
  for (const s of data.styles.filter((s) => s.pizza)) {
    assert.equal(dough.suggestedPieceGrams(s, s.defaultDiameter), s.defaultPieceGrams, s.id);
  }
});
