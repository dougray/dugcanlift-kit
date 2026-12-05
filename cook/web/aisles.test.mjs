// cook/web/aisles.js, loaded as the apps load it: a classic script setting
// window.LiftAisles. Run: node --test cook/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";
import { manifest } from "../write-checksum.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const window = {};
vm.runInNewContext(readFileSync(join(here, "aisles.js"), "utf8"), { window });
const A = window.LiftAisles;
const fixture = JSON.parse(readFileSync(join(here, "..", "..", "data", "aisles-cases.json"), "utf8"));
const COUNT = "\u0000count";
// vm values come from another realm; compare their contents.
const plain = (v) => (v === undefined ? v : JSON.parse(JSON.stringify(v)));

// Just enough of IngredientParser for the fixture's added lines: a leading
// whole or decimal number, then a known unit or a count. The apps pass their
// real parser; this stands in for it here, where there is none.
const UNITS = new Set(["g", "kg", "mg", "ml", "l", "tsp", "tbsp", "cup", "cups", "oz", "lb", "lbs",
  "clove", "cloves", "slice", "slices", "scoop", "scoops", "can", "cans", "pinch", "handful"]);
function parse(raw) {
  const m = /^ *(\d+(?:\.\d+)?)(?: +|$)(.*)$/.exec(raw);
  if (!m) return { rawText: raw };
  let rest = m[2];
  let unit = COUNT;
  const first = rest.split(" ")[0];
  if (UNITS.has(first.toLowerCase())) { unit = first.toLowerCase(); rest = rest.slice(first.length); }
  const item = rest.trim();
  return item ? { rawText: raw, qty: Number(m[1]), unit, item } : { rawText: raw };
}

test("every fixture case", () => {
  for (const c of fixture.cases) {
    if (c.kind === "name" || c.kind === "note") {
      assert.equal(A.aisleFor(c.input, c.unit), c.aisle, JSON.stringify(c));
    } else if (c.kind === "added") {
      assert.deepEqual(plain(A.addedItem(c.input, parse)), c.reads, JSON.stringify(c));
      assert.equal(A.aisleForAddedText(c.input, parse), c.aisle, JSON.stringify(c));
    } else if (c.kind === "noItem") {
      // No parsed item: the line's ingredient carries none.
      assert.equal(A.aisleForLine(c.input.toLowerCase(), [{ rawText: c.input }]), "other");
    }
  }
});

test("the ids, headings and can units are the fixture's", () => {
  assert.deepEqual(plain(A.ORDER), fixture.aisles);
  assert.deepEqual(plain(A.ORDER.map((a) => A.TITLES[a])), fixture.titles);
  assert.deepEqual(plain(A.CANNED_UNITS), fixture.cannedUnits);
});

test("aCanUnitIsCanned", () => {
  assert.equal(A.aisleFor("(14 oz) tomatoes", "can"), "canned");
  assert.equal(A.aisleFor("tomatoes", "CANS"), "canned");
  assert.equal(A.aisleFor("tomatoes"), "produce");
  assert.equal(A.aisleForLine("tomatoes", [{ item: "tomatoes", unit: COUNT }, { item: "tomatoes", unit: "can" }]),
    "canned");
});

test("anAddedItemWithNoParsedItemIsOther", () => {
  assert.equal(A.aisleForAddedText("paper towels", parse), "other");
  assert.equal(A.aisleForAddedText("milk", parse), "other");
  assert.equal(A.aisleForAddedText("Salt, to taste", parse), "other");
  assert.equal(A.aisleForAddedText(", 2 cups", parse), "other");
});

test("addedTextIsParsedThenMatched", () => {
  assert.deepEqual(plain(A.addedItem("2 lemons", parse)), { item: "lemons", unit: COUNT });
  assert.deepEqual(plain(A.addedItem("Chicken thigh, 600 g", parse)), { item: "Chicken thigh", unit: "g" });
  assert.equal(A.aisleForAddedText("Chicken thigh, 600 g", parse), "meat");
});

test("addedAndDerivedOfOneNameShareAnAisle", () => {
  const derived = A.aisleForLine("chicken thigh", [{ item: "chicken thigh", unit: "g" }]);
  assert.equal(derived, "meat");
  assert.equal(A.aisleForAddedText("Chicken thigh, 600 g", parse), derived);
});

test("a line with no parsed item is other, whatever its text says", () => {
  assert.equal(A.aisleForLine("salt to taste", [{ rawText: "Salt to taste" }]), "other");
  assert.equal(A.aisleForLine("salt", []), "other");
});

test("most words wins, and a tie goes to the phrase that starts latest", () => {
  assert.equal(A.aisleFor("coconut milk"), "canned");
  assert.equal(A.aisleFor("chicken stock"), "canned");
  assert.equal(A.aisleFor("stock chicken"), "meat");
});

test("group keeps incoming order within an aisle and drops empty aisles", () => {
  const lines = [
    { name: "b milk", aisle: "dairy" }, { name: "a salt", aisle: "spices" },
    { name: "c eggs", aisle: "dairy" }, { name: "d nope", aisle: "deli" },
  ];
  assert.deepEqual(plain(A.group(lines).map((g) => [g.aisle, g.title, g.lines.map((l) => l.name)])), [
    ["dairy", "Dairy & eggs", ["b milk", "c eggs"]],
    ["spices", "Spices", ["a salt"]],
    ["other", "Other", ["d nope"]],
  ]);
  assert.deepEqual(plain(A.group([])), []);
});

test("the table: NFC, lowercase, single-spaced letter-or-digit words, a real aisle each", () => {
  for (const [phrase, aisle] of Object.entries(A.TABLE)) {
    assert.equal(phrase, phrase.normalize("NFC"), phrase);
    assert.deepEqual(plain(A.words(phrase)), phrase.split(" "), phrase);
    assert.ok(A.ORDER.includes(aisle) && aisle !== "other", phrase);
  }
});

test("no two phrases of different aisles can match the same words", () => {
  const forms = (w) => new Set([w, `${w}s`, `${w}es`]);
  const entries = Object.entries(A.TABLE).map(([p, a]) => [p.split(" "), a, p]);
  for (let i = 0; i < entries.length; i++) {
    for (let j = i + 1; j < entries.length; j++) {
      const [x, ax, px] = entries[i];
      const [y, ay, py] = entries[j];
      if (ax === ay || x.length !== y.length) continue;
      const clash = x.every((w, k) => [...forms(w)].some((f) => forms(y[k]).has(f)));
      assert.ok(!clash, `"${px}" (${ax}) and "${py}" (${ay}) match the same words`);
    }
  }
});

test("the files are listed in cook-files.sha256", () => {
  assert.equal(readFileSync(join(here, "cook-files.sha256"), "utf8"), manifest(here));
});
