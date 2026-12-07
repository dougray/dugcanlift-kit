// cook/web/tags.js, loaded as the apps load it: a classic script setting
// window.LiftRecipeTags. The test names are the Swift and Kotlin kits'.
// Run: node --test cook/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const window = {};
vm.runInNewContext(readFileSync(join(here, "tags.js"), "utf8"), { window });
const T = window.LiftRecipeTags;
// vm arrays come from another realm; compare their contents.
const eq = (a, b) => assert.deepEqual(JSON.parse(JSON.stringify(a)), b);

test("normalizeDropsBlankAndTrims", () => {
  eq(T.normalize(["  dinner\n", " ", "Dinner", "meal prep"]), ["dinner", "meal prep"]);
  eq(T.normalize([" quick﻿", "\t"]), ["quick"]);
});

test("normalizeNeverCuts", () => {
  const long = "a".repeat(60);
  eq(T.normalize([long]), [long]);
  assert.equal(T.EDITOR_MAX_LENGTH, 40);
});

test("restoreUnionsIgnoringCase", () => {
  eq(T.union(["Dinner"], ["dinner", "meal prep"]), ["Dinner", "meal prep"]);
  eq(T.union([], ["a"]), ["a"]);
  eq(T.union(["a"], []), ["a"]);
});

test("lenientDropsNonStrings", () => {
  eq(T.lenient(["a", 3, null, "b"]), ["a", "b"]);
  eq(T.lenient("a"), []);
  eq(T.lenient(undefined), []);
  eq(T.lenient({ 0: "a" }), []);
});

test("chipsMostUsedFirst", () => {
  eq(T.chips([["dinner"], ["Dinner", "quick"], ["dinner"]]), ["dinner", "quick"]);
});

test("chipSpellingTiesByCodePoint", () => {
  eq(T.chips([["Dinner"], ["dinner"]]), ["Dinner"]);
  eq(T.chips([["b"], ["a"], ["B"]]), ["B", "a"]);
});

test("chipOrderTiesByCodePointNotCodeUnit", () => {
  // U+FF21 is one code unit; U+1F600 is two, starting 0xD83D. By code point
  // the fullwidth A comes first; by UTF-16 code unit it would not.
  eq(T.chips([["\u{1F600}"], ["Ａ"]]), ["Ａ", "\u{1F600}"]);
});

test("aRecipeCountsATagOnce", () => {
  eq(T.chips([["a", "A"], ["b"], ["b"]]), ["b", "a"]);
});

test("matchesIgnoresCaseAndNullIsAll", () => {
  assert.equal(T.matches(["Dinner"], "dinner"), true);
  assert.equal(T.matches(["Dinner"], "quick"), false);
  assert.equal(T.matches([], null), true);
});

test("aVanishedTagFallsBackToAll", () => {
  assert.equal(T.selection("quick", ["dinner"]), null);
  assert.equal(T.selection("dinner", ["Dinner", "quick"]), "Dinner");
  assert.equal(T.selection(null, ["dinner"]), null);
});

test("suggestionsSkipTagsAlreadyOnTheRecipe", () => {
  eq(T.suggestions("din", ["Dinner"], ["dinner", "late dinner", "quick"]), ["late dinner"]);
  eq(T.suggestions(" ", ["quick"], ["dinner", "quick"]), ["dinner"]);
});

test("the words are the spec's", () => {
  // "Tags", "Add tag" and "All" are the screens' own; the chip list holds no All.
  eq(T.chips([["All"]]), ["All"]);
});
