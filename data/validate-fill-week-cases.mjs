#!/usr/bin/env node
// Checks data/fill-week-cases.json -- the Fill my week cases every Cook build
// is tested against -- for shape, against the reference (cook/web/fill-week.js
// through fill-week-reference.mjs), and against the checksum the other repos
// pin their copies to.
// Usage: node data/validate-fill-week-cases.mjs [path] [--write-checksum] [--shape-only]
//   (exit 1 on any error; --write-checksum re-writes fill-week-cases.sha256 from
//   a clean run, which is the only way that file is ever written; --shape-only
//   leaves out the reference, for the validator's own tests)
//
// The cases were written by hand, arithmetic in each "why", before any port.
// A case the reference disagrees with is a question about the code or the
// spec, never a reason to rewrite the case to whatever the code says.
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";
import { figures as readFigures, run } from "./fill-week-reference.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "fill-week-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const err = (where, msg) => errors.push(`${where}: ${msg}`);
const shapeOnly = process.argv.includes("--shape-only");

const MIN_CASES = 24;
const SLOTS = ["breakfast", "lunch", "dinner", "snack"];
const STEPS = [0.5, 1, 1.5, 2];
const FIGURES = ["calories", "proteinG", "carbsG", "fatG"];
const COUNTS = ["slotsAsked", "leftNoRecipe", "leftGoalReached", "recipesWithoutMacros", "daysSkipped"];
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const NON_FINITE = new Set(["NaN", "Infinity", "-Infinity"]);
// Every line the spec allows, each singular and plural form named so the
// validator can insist both are pinned somewhere in the file.
const LINES = [
  ["suggested-1", /^Suggested 1 meal for 1 day\.$/],
  ["suggested-n", /^Suggested ([2-9]|[1-9]\d+) meals for ([1-9]\d*) days?\.$/],
  ["nothing-planned", /^Nothing to suggest: every meal you picked is already planned\.$/],
  ["nothing", /^Nothing to suggest\.$/],
  ["no-recipe-1", /^1 meal left empty: no recipe was left for it\.$/],
  ["no-recipe-n", /^([2-9]|[1-9]\d+) meals left empty: no recipe was left for them\.$/],
  ["goal-1", /^1 meal left empty: its day already reaches the calorie goal\.$/],
  ["goal-n", /^([2-9]|[1-9]\d+) meals left empty: their days already reach the calorie goal\.$/],
  ["macros-1", /^1 recipe has no macros, so it was not used\.$/],
  ["macros-n", /^([2-9]|[1-9]\d+) recipes have no macros, so they were not used\.$/],
  ["skipped-1", /^1 day before today was skipped\.$/],
  ["skipped-n", /^([2-9]|[1-9]\d+) days before today were skipped\.$/],
];
const BANNED = /best|optimal|perfect|balanced|match|%/i;

const isFigure = (v) => (typeof v === "number" && Number.isFinite(v)) || NON_FINITE.has(v);
const figuresOk = (f) => f === null || (typeof f === "object" && !Array.isArray(f)
  && FIGURES.every((k) => isFigure(f[k])) && Object.keys(f).every((k) => FIGURES.includes(k)));
const hasNutrition = (f) => f != null && FIGURES.some((k) => {
  const v = readFigures(f)[k];
  return Number.isFinite(v) && v !== 0;
});

if (typeof data.about !== "string" || !data.about) err("about", "must say what the file is");
const cases = Array.isArray(data.cases) ? data.cases : [];
if (!Array.isArray(data.cases)) err("cases", "must be an array");
if (cases.length < MIN_CASES) err("cases", `must hold at least ${MIN_CASES}, holds ${cases.length}`);

const ids = new Set();
const formsSeen = new Set();
cases.forEach((c, i) => {
  const where = `cases[${i}] ${c?.id ?? ""}`;
  if (typeof c?.id !== "string" || !c.id) return err(where, "id must be a non-empty string");
  if (ids.has(c.id)) err(where, "duplicate id");
  ids.add(c.id);
  if (typeof c.why !== "string" || !c.why.trim()) err(where, "why must give the arithmetic");
  if (typeof c.today !== "string" || !DAY.test(c.today)) err(where, "today must be a day key");
  if (!Array.isArray(c.days) || !c.days.length || !c.days.every((d) => typeof d === "string" && DAY.test(d))) {
    return err(where, "days must be a non-empty array of day keys");
  }
  if (!Array.isArray(c.slots)) return err(where, "slots must be an array");
  for (const s of c.slots) if (!SLOTS.includes(s)) err(where, `slot "${s}" is not breakfast, lunch, dinner or snack`);
  if (!figuresOk(c.goal)) err(where, "goal must be figures or null");
  if (c.chip !== null && typeof c.chip !== "string") err(where, "chip must be a string or null");
  if (!Array.isArray(c.recipes)) return err(where, "recipes must be an array");
  const recipeIds = new Set();
  for (const r of c.recipes) {
    if (typeof r?.id !== "string" || typeof r.name !== "string") { err(where, "a recipe needs a string id and name"); continue; }
    if (recipeIds.has(r.id)) err(where, `recipe id "${r.id}" twice`);
    recipeIds.add(r.id);
    if (!figuresOk(r.perServing)) err(where, `recipe "${r.id}": perServing must be figures or null`);
    if (!Array.isArray(r.tags) || !r.tags.every((t) => typeof t === "string")) err(where, `recipe "${r.id}": tags must be strings`);
  }
  if (!Array.isArray(c.planned)) return err(where, "planned must be an array");
  for (const p of c.planned) {
    if (typeof p?.day !== "string" || !DAY.test(p.day)) err(where, "a planned meal needs a day key");
    if (!SLOTS.includes(p?.slot)) err(where, `planned slot "${p?.slot}" is not breakfast, lunch, dinner or snack`);
    if (typeof p?.recipeId !== "string") err(where, "a planned meal needs a recipeId");
    if (!figuresOk(p?.figures)) err(where, "planned figures must be figures or null");
  }

  const e = c.expect;
  if (!e || !Array.isArray(e.picks) || !Array.isArray(e.summary) || typeof e.counts !== "object") {
    return err(where, "expect must hold picks, counts and summary");
  }
  for (const p of e.picks) {
    if (!c.days.includes(p.day)) err(where, `pick on ${p.day}, not one of the days`);
    else if (p.day < c.today) err(where, `pick on ${p.day}, a day before today`);
    if (!c.slots.includes(p.slot)) err(where, `pick for "${p.slot}", not a chosen slot`);
    const recipe = c.recipes.find((r) => r.id === p.recipeId);
    if (!recipe) err(where, `pick of "${p.recipeId}", not a recipe`);
    else if (!hasNutrition(recipe.perServing)) err(where, `pick of "${p.recipeId}", a recipe without macros`);
    if (!STEPS.includes(p.servings)) err(where, `pick at ${p.servings} servings, not 0.5, 1, 1.5 or 2`);
  }
  for (const k of COUNTS) {
    if (!Number.isInteger(e.counts[k]) || e.counts[k] < 0) err(where, `counts.${k} must be a whole number`);
  }
  for (const line of e.summary) {
    const form = LINES.find(([, re]) => re.test(line));
    if (!form) err(where, `summary line ${JSON.stringify(line)} is not one the spec allows`);
    else formsSeen.add(form[0]);
    if (BANNED.test(line)) err(where, `summary line ${JSON.stringify(line)} grades`);
  }

  if (!shapeOnly) {
    const got = run(c);
    const counts = Object.fromEntries(COUNTS.map((k) => [k, got.result[k]]));
    if (!isDeepStrictEqual(got.result.picks, e.picks)) {
      err(where, `picks are ${JSON.stringify(e.picks)}, cook/web/fill-week.js gives ${JSON.stringify(got.result.picks)}`);
    }
    if (!isDeepStrictEqual(counts, e.counts)) {
      err(where, `counts are ${JSON.stringify(e.counts)}, cook/web/fill-week.js gives ${JSON.stringify(counts)}`);
    }
    if (!isDeepStrictEqual(got.summary, e.summary)) {
      err(where, `summary is ${JSON.stringify(e.summary)}, cook/web/fill-week.js gives ${JSON.stringify(got.summary)}`);
    }
  }
});
if (cases.length >= MIN_CASES) {
  for (const [name] of LINES) if (!formsSeen.has(name)) err("cases", `no case pins the summary form "${name}"`);
}

console.log(`${cases.length} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
