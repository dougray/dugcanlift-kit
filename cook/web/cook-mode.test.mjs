// cook/web/cook-mode.js, loaded as the apps load it: a classic script setting
// window.LiftCookMode. The test names are the Swift and Kotlin kits'.
// Run: node --test cook/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const source = readFileSync(join(here, "cook-mode.js"), "utf8");
const load = (window = {}) => { vm.runInNewContext(source, { window, Promise }); return window.LiftCookMode; };
const C = load();
const COUNT = "\u0000count";
const settle = () => new Promise((r) => setTimeout(r, 0));

test("stepLabel", () => {
  const s = C.create(["Boil", "Drain", "Serve"], 4);
  assert.equal(C.stepLabel(s), "Step 1 of 3");
  assert.equal(C.stepLabel(C.next(s)), "Step 2 of 3");
  assert.equal(C.step(C.next(s)), "Drain");
});

test("nextStopsAtTheLastStep", () => {
  let s = C.create(["a", "b"], 1);
  assert.equal(C.canGoBack(s), false);
  s = C.next(s);
  assert.equal(C.canGoNext(s), false);
  assert.equal(C.next(s).index, 1);
  assert.equal(C.back(C.back(s)).index, 0);
});

test("blankStepsAreDropped", () => {
  const s = C.create(["", "  \n", "Mix", " "], 2);
  assert.deepEqual(s.steps, ["Mix"]);
  assert.equal(C.stepLabel(s), "Step 1 of 1");
});

test("noSteps", () => {
  const s = C.create([], 2);
  assert.equal(C.hasSteps(s), false);
  assert.equal(C.step(s), null);
  assert.equal(C.NO_STEPS, "This recipe has no steps yet.");
});

test("zeroServingsRecipeScalesAsOne", () => {
  for (const own of [0, undefined, null, -2, NaN, 0.0001, 0.0009]) {
    const s = C.create(["a"], own);
    assert.equal(s.servings, 1);
    assert.equal(C.factor(s), 1);
    assert.deepEqual(C.ingredientLines(C.stepServings(s, 1), [{ rawText: "2 cups rice", qty: 2, unit: "cups", item: "rice" }]),
      ["4 cups rice"]);
  }
});

test("aBlankServingsRecipeScalesAsOne", () => {
  // What Recipe(servings: 0) stores on iPhone, read back.
  const s = C.stepServings(C.create(["a"], 0.0001), 1);
  assert.equal(s.servings, 2);
  assert.deepEqual(C.ingredientLines(s, [{ rawText: "2 cups rice", qty: 2, unit: "cups", item: "rice" }]),
    ["4 cups rice"]);
  assert.equal(C.create(["a"], 0.5).recipeServings, 0.5);
  assert.equal(C.LEAST_RECIPE_SERVINGS, 0.001);
});

test("servingsStepByOneWithAFloorOfOne", () => {
  let s = C.create(["a"], 2);
  assert.equal(s.servings, 2);
  s = C.stepServings(C.stepServings(C.stepServings(s, -1), -1), -1);
  assert.equal(s.servings, 1);
  assert.equal(C.stepServings(s, 1).servings, 2);
});

test("scaledLines", () => {
  const s = C.stepServings(C.stepServings(C.create(["a"], 4), -1), -1);
  assert.equal(s.servings, 2);
  assert.deepEqual(C.ingredientLines(s, [
    { rawText: "4 cups rice", qty: 4, unit: "cups", item: "rice" },
    { rawText: "2 eggs", qty: 2, unit: COUNT, item: "eggs" },
    { rawText: "2 lemons", qty: 2, unit: "", item: "lemons" },
    { rawText: "Salt to taste" },
    { rawText: "1 cup oats", qty: 1, unit: "cup", item: "oats" },
  ]), ["2 cups rice", "1 eggs", "1 lemons", "Salt to taste", "0.5 cup oats"]);
  const third = C.stepServings(C.stepServings(C.create(["a"], 3), -1), -1);
  assert.deepEqual(C.ingredientLines(third, [{ rawText: "1 cup rice", qty: 1, unit: "cup", item: "rice" }]),
    ["0.333333 cup rice"]);
});

test("stepTextNeverScales", () => {
  const s = C.stepServings(C.create(["Add 2 cups rice and 400 g chicken"], 2), 2);
  assert.equal(C.step(s), "Add 2 cups rice and 400 g chicken");
});

test("trimmed is CookFormat.trimmed", () => {
  assert.deepEqual([4, 2.5, 0.125, 1 / 3, 1234567.5, 0.00001, -0].map(C.trimmed),
    ["4", "2.5", "0.125", "0.333333", "1.23457e+06", "1e-05", "0"]);
});

function fakeScreen() {
  const listeners = {};
  const requests = [];
  const doc = {
    visibilityState: "visible",
    addEventListener: (t, f) => { (listeners[t] ||= []).push(f); },
    fire: (t) => (listeners[t] || []).forEach((f) => f()),
  };
  const nav = {
    wakeLock: {
      request: (type) => {
        const l = { type, released: false, on: [], addEventListener: (t, f) => l.on.push(f),
          release: () => { l.released = true; l.on.forEach((f) => f()); } };
        requests.push(l);
        return Promise.resolve(l);
      },
    },
  };
  return { doc, nav, requests };
}

test("the screen is held while open and released on close", async () => {
  const { doc, nav, requests } = fakeScreen();
  const hold = C.screenHold(nav, doc);
  hold.hold();
  await settle();
  assert.equal(requests.length, 1);
  assert.equal(requests[0].type, "screen");
  hold.release();
  assert.equal(requests[0].released, true);
  assert.equal(hold.held, false);
});

test("the hold is asked for again when the page comes back", async () => {
  const { doc, nav, requests } = fakeScreen();
  const hold = C.screenHold(nav, doc);
  hold.hold();
  await settle();
  doc.visibilityState = "hidden";
  requests[0].release(); // the browser lets go of a hidden page's lock
  doc.fire("visibilitychange");
  await settle();
  assert.equal(requests.length, 1);
  doc.visibilityState = "visible";
  doc.fire("visibilitychange");
  await settle();
  assert.equal(requests.length, 2);
  hold.release();
  doc.fire("visibilitychange");
  await settle();
  assert.equal(requests.length, 2);
});

test("a release before the lock arrives lets the lock go", async () => {
  const { doc, nav, requests } = fakeScreen();
  const hold = C.screenHold(nav, doc);
  hold.hold();
  hold.release();
  await settle();
  assert.equal(requests[0].released, true);
});

test("without the API the hold does nothing and throws nothing", () => {
  const hold = C.screenHold({}, undefined);
  hold.hold();
  hold.release();
  assert.ok(load({}).screen);
});

test("the words are the spec's", () => {
  assert.match(source, /This recipe has no steps yet\./);
  assert.match(source, /'Step ' \+ \(s\.index \+ 1\) \+ ' of '/);
});
