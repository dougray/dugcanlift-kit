// cook/web/fill-week.js, loaded as the apps load it: classic scripts setting
// window.LiftRecipeTags and window.LiftFillWeek, tags.js first. Every case in
// data/fill-week-cases.json, plus the rules no case states alone.
// Run: node --test cook/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const window = {};
const context = vm.createContext({ window });
for (const name of ["tags.js", "fill-week.js"]) vm.runInContext(readFileSync(join(here, name), "utf8"), context);
const F = window.LiftFillWeek;
const plain = (v) => JSON.parse(JSON.stringify(v));
const fixture = JSON.parse(readFileSync(join(here, "..", "..", "data", "fill-week-cases.json"), "utf8"));
const number = (v) => (typeof v === "string" ? Number(v) : v);
const figures = (f) => (f == null ? f
  : { calories: number(f.calories), proteinG: number(f.proteinG), carbsG: number(f.carbsG), fatG: number(f.fatG) });

test("testEveryFixtureCase", () => {
  for (const c of fixture.cases) {
    const result = F.suggest({
      today: c.today, days: c.days, slots: c.slots, goal: figures(c.goal), chip: c.chip,
      recipes: c.recipes.map((r) => ({ ...r, perServing: figures(r.perServing) })),
      planned: c.planned.map((p) => ({ ...p, figures: figures(p.figures) })),
    });
    const { picks, ...counts } = plain(result);
    assert.deepEqual(picks, c.expect.picks, c.id);
    assert.deepEqual(counts, c.expect.counts, c.id);
    assert.deepEqual(plain(F.summary(result)), c.expect.summary, c.id);
  }
});

test("theConstantsAreTheSpecs", () => {
  assert.deepEqual(plain(F.MEAL_WORDS), ["breakfast", "lunch", "dinner", "snack"]);
  assert.deepEqual(plain(F.SERVING_STEPS), [0.5, 1, 1.5, 2]);
  assert.equal(F.MAX_USES_PER_WEEK, 2);
});

test("mealTagsAreTheMealWordsIgnoringCase", () => {
  assert.deepEqual(plain(F.mealTags([" Dinner ", "quick", "SNACK", "dinner", "brunch"])), ["dinner", "snack"]);
  assert.deepEqual(plain(F.mealTags([])), []);
});

test("testARecipeWithoutMacrosIsNeverPicked", () => {
  const recipe = (id, f) => ({ id, name: id, perServing: f, tags: [] });
  const result = F.suggest({
    today: "2026-12-07", days: ["2026-12-07", "2026-12-08"], slots: ["breakfast", "lunch", "dinner", "snack"],
    goal: { calories: 2000, proteinG: 150, carbsG: 200, fatG: 60 }, chip: null,
    recipes: [recipe("none", null), recipe("zero", { calories: 0, proteinG: 0, carbsG: 0, fatG: 0 }),
      recipe("one", { calories: 500, proteinG: 30, carbsG: 50, fatG: 20 })],
    planned: [],
  });
  assert.ok(result.picks.every((p) => p.recipeId === "one"));
  assert.equal(result.recipesWithoutMacros, 2);
});

test("testFillWordsNeverGrade", () => {
  const banned = /best|optimal|perfect|balanced|match|%/i;
  const counts = [0, 1, 2];
  for (const a of counts) for (const b of counts) for (const c of counts) for (const d of counts) {
    const lines = F.summary({ picks: a ? [{ day: "d", slot: "dinner", recipeId: "r", servings: 1 }] : [],
      slotsAsked: b, leftNoRecipe: b, leftGoalReached: c, recipesWithoutMacros: d, daysSkipped: c });
    for (const line of lines) assert.doesNotMatch(line, banned, line);
  }
});

test("theInputIsNotChanged", () => {
  const c = fixture.cases.find((x) => x.id === "a-three-slot-day-re-targets");
  const request = { ...c, goal: figures(c.goal), recipes: c.recipes.map((r) => ({ ...r })), planned: [] };
  const before = JSON.stringify(request);
  F.suggest(request);
  assert.equal(JSON.stringify(request), before);
});
