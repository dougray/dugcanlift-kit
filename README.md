# LiftKit

Shared Swift code for the DUGCANLIFT apps. Four products:

- **`LiftCore`** — domain models, wire codecs, theme, day keys, `RouteCanvas`.
  No SQLite dependency and no MapLibre, so the LIFT widget extension and
  Coach's share extension can link it.
- **`LiftReference`** — the USDA and exercise reference databases, and the
  GRDB layer over them. Apps only; a widget never opens SQLite.
- **`LiftMapCore`** — offline street maps without a view: tile maths, area
  plans, the one MBTiles store of downloaded areas (GRDB), the local-file
  styles and fonts, and `MapDownload`, the only code in the kit allowed to
  make a request (to OpenFreeMap's tile host, when the person starts a
  download). Apps only.
- **`LiftMap`** — the views: `RouteMap` (the route over downloaded streets,
  or `RouteCanvas` when no area covers it), `StreetsSheet`, `MapsSection`,
  and `MapNetworkGuard`, which apps call once at launch so MapLibre itself
  can reach no server. Depends on MapLibre Native
  (`maplibre-gl-native-distribution`, exactly 6.31.0), iOS only; on a Mac
  `RouteMap` draws the plain line. Apps only.

- **`LiftPhotoText`** — photo import's reader: Apple's Vision
  (`VisionRecipeReader`), on the device, no network, no entitlement. Apps
  only: never a widget, a share extension or a watch. The join rule it ends in,
  `PhotoRecipeText`, is in `LiftCore`.

Which target may link which:

| Target | `LiftCore` | `LiftReference` | `LiftMapCore` | `LiftMap` | `LiftPhotoText` |
|---|---|---|---|---|---|
| LIFT iPhone app, Coach iPhone app | yes | yes | yes | yes | yes |
| LIFT widget extension | yes | never | never | never | never |
| Coach share extension | yes | never | never | never | never |
| LIFT watch app | yes | never | never | never | never |

A widget or a share extension never links a map product: MapLibre is about
8-9 MB, and the store is SQLite, which neither extension opens.

**Maps step back while streets download.** MapLibre reads the MBTiles store
in the same process as the download that writes it, through the same SQLite,
opened read-only and with no busy timeout: a tile read during one of our
commits fails at once, and a read held during our write makes the write fail.
So the store has a write gate and a count of the maps drawing it, both shared
by every `StreetStore` open on the same file. A writer (a download, from
before its area is begun to its last tile; a delete) raises the gate first.
`RouteMap` sees it and draws the plain line, which takes its map view down;
the map view reports itself closed as it goes. The writer waits for the count
of open maps to reach zero (`awaitMapsClosed`, two seconds at most), then
writes. A map asks before it reads (`mapOpened`), under the same lock as the
gate, and is refused while a write is in progress: one that decided to draw
just before the gate rose starts empty, reads nothing, and shows the plain line
until the gate opens. When the gate opens, the maps come back. A map that has stepped back
stops reading the file; MapLibre may keep an idle connection to it, which
holds no lock in DELETE journal mode and is harmless. The store's 5 s busy
timeout and its retry on a lock error stay underneath, for a map that did not
close in time.

Consumed by [`lift-ios`](https://github.com/dougray/dugcanlift-lift-ios) and
[`coach-ios`](https://github.com/dougray/dugcanlift-coach-ios). Both pin a
tag rather than tracking a branch: a change here reaches two shipped apps.

## How the apps consume this

`ocr/` holds photo import's shared files: the preparation recipe Android and the web follow (`PREPARATION.md`, `preparation.json`, hand-worked `preparation-cases.json`), the test pictures (`fixtures/`, drawn once by `make-fixtures.swift`), and `web/photo-text.js`, which LIFT web and Coach web copy; all pinned by `ocr/ocr-files.sha256`, written only by `node ocr/write-checksum.mjs`.

`cook/web/` holds the Cook rules LIFT web and Coach web copy byte for byte (`aisles.js`, `cook-mode.js`, `tags.js`), pinned by `cook/web/cook-files.sha256`, which only `node cook/write-checksum.mjs` writes. `data/aisles-cases.json` is the aisle case table every build is tested against; see `data/README.md`.

`bookmarklet/` holds the "Send to LIFT" / "Send to Coach" recipe bookmarklet and the `r1` recipe-link format every build reads; see `bookmarklet/README.md`.

Both apps pin an **exact tag** — `url:` plus `exactVersion:` in their
`project.yml` — not a range and not a branch.

This replaced a local `path: ../dugcanlift-kit` dependency on 2026-09-12.
The path made editing shared code immediate, but nothing resolved anywhere
else: a fresh clone of either app could not build at all unless this repo
happened to sit beside it under exactly this name. That was verified broken
and then verified fixed, by cloning `coach-ios` into an empty directory with
no sibling package and building it.

**Exact, not a range, because a change here reaches two shipped apps at
once** — and `@Model` types are shared, so a property change here is a
schema change for both, against stores holding real data. Upgrading is a
deliberate one-line edit, never something that happens on a
`swift package update`.

Cutting a release: merge to `main`, then tag and push the tag to both
`origin` and `backup`. Bump the two apps in separate PRs.

## Changelog

### Unreleased — Spanish

Spec: LIFT superproject `docs/superpowers/specs/2026-12-05-languages-design.md`
and its Spanish glossary, which every build translates from.

- **String Catalogs.** LiftCore and LiftMap each carry a `Localizable.xcstrings`
  (`defaultLocalization: "en"`), so LiftCore now has a resource bundle; no new
  dependency. Every word the kit shows, shares or prints reads from it. English
  is byte for byte what it was.
- **Spanish, first pass, every entry Needs Review** until one of Doug's testers
  has read it. 123 keys.
- **`KitLanguage`** follows the app around the kit
  (`Bundle.main.preferredLocalizations`), so the iPhone's per-app Language
  setting reaches the kit's words, and an app with no Spanish of its own never
  shows a Spanish kit line. Tests that compare the kit's English with a fixture
  pin `KitLanguage.pinned = "en"`.
- `DoughStyles.all`, `DoughStyles.steps`, `CookMode.noSteps`,
  `DeloadRule.title`, `RouteCanvas.waitingText` and `accessibilityName` are
  computed rather than stored, so no value keeps the language first asked for.
  Source compatible.
- **Left English:** a saved dough recipe's ingredient words (`IngredientParser`
  reads them back and the aisle table matches them), `CopyName`'s "copy" and
  "Untitled" (a stored name, pinned across three builds), RPE/RIR, unit symbols,
  and the OpenStreetMap attribution.
- To check the catalogs hold every key the code asks for, build with
  `swift build -Xswiftc -emit-localized-strings` and compare the keys in the
  targets' `.stringsdata` files with the catalogs'.

### 1.22.0 — Cook week tools, Train tools

Additive, in two sections.

**Cook.** Spec: LIFT superproject `docs/superpowers/specs/2026-12-02-cook-fill-week-drag-collections-duplicate-design.md`; plan `docs/superpowers/plans/2026-12-02-cook-fill-week-drag-collections-duplicate.md` (K1-K3).

- **`FillWeek`**: `suggest(_:)`, a plain greedy one-pass search from the person's own recipes toward a day's goal (equal share of what is left per empty slot, four figures as a share of the goal, servings 0.5 to 2, once a day and twice a week, meal-word tags steer slots, the chip filters), and `summary(_:)`, the review's lines. It takes plain values (`PlanDayTotals.Figures`), so each app passes the figures day totals already read. Never says best, optimal or a percentage.
- **`CopyName.next(_:existing:)`**: "Turkey chili copy", "Turkey chili copy 2", ignoring case; a copy of a copy is numbered, not "copy copy".
- **`Recipe.duplicated(name:)`** and **`Routine.duplicated(name:)`**: new ids for the record and every row under it, `createdAt` now, every other stored field copied; the routine's returns the old-to-new exercise and set id maps so an app can re-key its side-cars. Methods, not stored properties.
- **`ShoppingList.build(portions:)`**: several recipes at chosen servings as one aggregate, what "Add all to the list" adds; `build(recipe:servings:)` is now one portion of it.
- **`cook/web/`**: `fill-week.js` (`LiftFillWeek`, needs `tags.js`) and `copy-name.js` (`LiftCopyName`), listed in `cook-files.sha256`.
- **`data/fill-week-cases.json`** (34 cases) and **`data/copy-name-cases.json`** (26), hand-written, validated against the web files.

**Train.** Spec: LIFT superproject `docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`; plan `docs/superpowers/plans/2026-12-02-train-from-alpha-progression.md` (K0, K1, K3, K5).

- **`WarmupRamp`**: the bar x 10, then 40/60/80% for 5/3/2, each rounded down to what the gym can make (the caller's `roundDown`), never a repeat; `line` reads "Warmups for 225 lb: 45 x 10 · 90 x 5 · 135 x 3 · 180 x 2".
- **`DeloadRule`**: when to suggest a lighter week (2 or more eligible lifts, at least half of them, with no new best estimated max in 3 sessions; snooze and a 28-day gap), its words, `weight(top:step:)` (about 10% less, to the step), `sets` (half, rounded up) and the next-weight `line`.
- **`PersonalBests`**: heaviest, most reps at a weight, most volume after a workout; warm-ups (`LoggedSet.isWarmup`) and zero-rep sets never read; ties are not records; a first session has none.
- **`Effort`** and **`EffortScale`**: RPE or RIR (10 - RPE) as text, `@8` / `RIR 2`, labels, and the RPE stored from a typed RIR. Storage and every format stay RPE.
- **`StarterSplitPicker`**: the strength splits in `data/splits.json` and those that fit a number of days a week and the equipment not owned; needs derived from the exercises.
- **`TapeSite`**: the 13 tape sites in order, with labels, `tm` wire codes and backup names (the raw value); inches to 0.01.
- **`WireDay.tm`**: SHARE-FORMAT tape, code to inches, read leniently (a malformed `tm` drops only itself; an unknown code or a value not above 0 drops only that entry). Encoded after `o`, omitted when nil.
- **`data/splits.json`** moves here from `dugcanlift-site/lift/` with its checksum: 16 new routines (26 in 12 folders) and a `splits` list; every name checked against `exercises.db`. The copies are LIFT web, LIFT iPhone and LIFT Android.
- **Fixtures** (hand-written, each with a reference and a validator): `warmup-cases.json`, `deload-cases.json`, `personal-bests-cases.json`, `effort-cases.json`, `split-picks-cases.json`, `tape-sites.json`.
- Item 28's "Copy a routine in" uses the Cook section's `Routine.duplicated(name:)` and `CopyName.next(_:existing:)`; nothing new.

**No schema change.**

### 1.21.0 — aisles, Cook mode, tags, photo import

Additive. Spec: LIFT superproject `docs/superpowers/specs/2026-11-11-recipe-features-from-recime-design.md`; plan `docs/superpowers/plans/2026-11-30-recime-features.md` (K1-K3).

- **`ShoppingAisle`**: ten aisles in display order with the approved headings; `aisle(for:unit:)` (a can, jar or tin unit is Canned & jarred; otherwise the longest phrase match, ties to the latest start; no match is Other); `aisle(forKey:ingredients:)` for a derived line; `addedItem(_:)` and `aisle(forAddedText:)` for an added line ("2 lemons", or the "Chicken thigh, 600 g" shape Add ingredients writes); `grouped(_:by:)`. The table is `cook/web/aisles.js`'s, and `ShoppingAisleTests` reads that file to prove it.
- **`ShoppingListLine.aisle`**, stamped by `ShoppingList.build`. The initializer's `aisle:` defaults to `.other`, so every existing call compiles; a test that compares whole lines now sees the aisle.
- **`CookMode`**: step paging, "Step n of m", servings by 1 with a floor of 1, a recipe with 0 servings read as 1, and the Ingredients sheet's scaled lines. Step text never scales.
- **`RecipeTags`**: normalize, lenient backup reading, restore union, chips (most-used, majority spelling, code-point ties), matches, selection, suggestions; `editorMaxLength` 40, and the rule never cuts.
- **`cook/web/`**: the same three rules for LIFT web and Coach web, with `cook-files.sha256`.
- **`PhotoRecipeText`**: the join rule every build's photo import ends in (lines trimmed, blocks and pictures a blank line apart, at most four pictures), `joinStrips` for a tall screenshot read in strips, and `wordAccuracy`, the quality bar.
- **`LiftPhotoText`** (new product, apps only): `VisionRecipeReader`, Vision's accurate reader with language correction, EXIF orientation honoured, a new block at a gap taller than the median line.
- **`ocr/`**: `PREPARATION.md` and its numbers and vectors, the shared pictures, `eng.traineddata` (tessdata_fast 4.1.0), and `web/`: `photo-text.js` (preparation, join, and a Tesseract.js read from the app's own folder only) with Tesseract.js 7.0.0 and its three LSTM cores vendored (`web/VENDOR.md`; 13.8 MB in the folder, about 6 MB on first use in one browser). `web/quality.test.mjs` reads the pictures through the vendored cores at 0.90 word accuracy or better.
- **`data/aisles-cases.json`**: 413 hand-written cases, validated against `cook/web/aisles.js` by `data/validate-aisles-cases.mjs`.

**No schema change.** Aisles are derived; tags are app-side.

### 1.20.0 — a planned day's calories and macros

Additive: one new type, and no existing signature or `@Model` field changes. Spec: LIFT superproject `docs/superpowers/specs/2026-11-30-plan-day-totals-design.md`.

- **`PlanDayTotals`** (`PlanDayTotals.swift`): `lines(meals:goal:)`, the two lines Cook → Plan shows under a planned day ("1640 of 1748 kcal · from 3 of 4 meals", "Protein 120 of 160 g · Carbs 150 of 167 g · Fat 55 of 49 g"), or none when no meal of the day has nutrition. It takes plain `Figures` (calories, protein, carbs, fat), not `PlannedMeal`, so LIFT passes a meal's `scaledNutrition` and Coach passes the recipe's current per-serving figures times servings, through `Figures(_:scale:)`.
- **A meal without nutrition is never a zero.** `hasNutrition` is false for a missing meal and for the all-zero "macros not set" shape; fiber does not count. Those meals are left out of the sums and the first line says how many it covers. A missing goal, or one with 0 calories, is no goal: totals only.
- Sums are unrounded; each number is rounded once, last, half away from zero on its shortest decimal string (the dough rule, `CookRounding`), with no digit grouping.
- Checked against `data/plan-day-totals-cases.json`, written by hand and validated by `plan-day-totals-reference.mjs`, the same cases the Android kit (1.13.0), LIFT web and Coach web are checked against.

**No schema change.** Nothing here is a `@Model` property.

### 1.19.1 — the count survives the store; an unparsed line reads once

Fixes, plus one additive helper. No existing signature or `@Model` field changes.

- **`IngredientParser.isCount(_ unit: String?) -> Bool`**: true for `countUnit` or `""`. SwiftData's store does not keep the NUL in `countUnit`, so a counted ingredient saved and fetched again has a unit of `""` (both iPhone apps saw it). Stored "2 lemons" printed "2 " in the shopping list, "2  lemons" as `displayText`, and was a separate line from a freshly parsed "3 lemons". The parser never writes an empty unit, so every reader now takes `""` as the count: `ShoppingList`'s aggregate (one key, the sentinel, for both, so `build(from:recipes:)`, `build(recipe:servings:)` and `addedItemText` agree), `CookFormat.amountsLabel`, `ShoppingAmountFormat.label` and `RecipeIngredient.displayText`. `StoredCountUnitTests` saves to a file, reopens it in a new container, and pins the `""` itself, so the test says why it exists and fails if the store ever starts keeping the NUL.
- **`ShoppingListText`**: unparsed text equal to the line's name (trimmed, any case) is not printed again, as in `data/cook-text-reference.mjs`. A line that never parsed reads "[ ] salt to taste", not "[ ] salt to taste, salt to taste". New fixture case `unparsed-line-reads-once`.
- `DoughUnit`'s doc comment: its raw values are LIFT's stored values; Coach stores `ServingUnit` values and maps.

### 1.19.0 — dough, Cook Share/Print text, shopping-list helpers

Additive: new types, and no existing signature or `@Model` field changes. Each is checked against a hand-written fixture in `data/` (rules in `data/README.md` "Cook fixtures"), the same files the Android kit and the web ports are checked against.

- **`Dough.swift`**: `DoughStyles` (the style table, diameters, step words, `style(id:)`, `suggestedPieceGrams`, nil for a style with no diameter), `DoughStyle`, `DoughYeastType`, `DoughFermentation` (raw values are the fixture ids), `DoughUnit`, `DoughPercents`, `DoughInput`, `DoughRow` and `DoughFormula`: baker's percentages from the total dough weight, every string the Dough tool shows, shares or saves. A NaN, infinite or negative percent reads as 0. Rounding is half away from zero on the shortest decimal string, once, last; digits are grouped with "," in every locale; saved lines are grams with no grouping, for `IngredientParser` to read back.
- **`CookText.swift`**: `RecipeText` and `ShoppingListText`, a recipe's and a shopping list's Share/Print text.
- **`ShoppingAmountFormat`** (in `CookFormat.swift`), moved from LIFT iPhone unchanged: the one shopping amount formatter, so Coach iPhone's list stops printing `%g` amounts ("416.67 g", not "416.667 g").
- **`ShoppingList.build(recipe:servings:)`** and **`ShoppingList.addedItemText`**, for "Add ingredients to the list". `build(from:recipes:)` and the new overload share one aggregate, so the two cannot disagree; existing callers get identical output.

### 1.17.0 — one answer for every line

`IngredientParser` now reads every line the way the Android kit, Coach web and LIFT web do, and all four are checked against one case table, `data/ingredient-lines.json`, written by hand from the rules in `data/README.md` and pinned in the other three repos by `ingredient-lines.sha256`. The rules decided here:

- **Vulgar fractions** are read: the eighteen Unicode names a fraction with (¼ ½ ¾ ⅐ ⅑ ⅒ ⅓ ⅔ ⅕ ⅖ ⅗ ⅘ ⅙ ⅚ ⅛ ⅜ ⅝ ⅞), alone or after a whole number with or without spaces. `"½ cup milk"` is 0.5 `cup`, `"1½ cups flour"` and `"1 ½ cups flour"` are 1.5 `cups`. Before, `"1 ½ cups flour"` was a count of 1 "½ cups flour" on all four, and `"1½"` was unparsed here and a count of 1 on the other three. U+2044 FRACTION SLASH reads as `/`.
- **A quantity must end where its number ends.** The line is not read when what follows the quantity, after spaces, is a number character (Unicode category N), a slash, or one of `. , - ‐ ‑ ‒ – — −` before a number character: `"1,5 kg"`, `"1,000 g"`, `"1-2 cups"`, `"1 2 eggs"`, `"1/2/3"`, `"2² cups"`. Each used to be read as the number before the break, a confident wrong quantity. A dash before a letter is fine: `"1/2-inch piece ginger"`.
- **Numbers are ASCII digits with at most one point**, as `Double()` already required here: `"1.2.3"` is not read (the web read 1.2), `"1."` and `".5"` still are. A fraction is whole numbers and a mixed number starts with one, so `"1/2.5"`, `"1.5/2"` and `"1.5 1/2"` are no longer read. A mixed number may have more than one space. Every number must be finite: a 400-digit quantity is not read rather than read as infinity.
- **Unit punctuation**: a trailing run of `. , : ;` is trimmed from the unit word, and nothing else. `"2 tbsp: oil"` and `"1 cup; sugar"` read the unit everywhere; `"(tbsp)"`, `"tbsp)"`, `"tbsp-"`, `"-ounce"` and `"cups!"` are no longer units here (`.punctuationCharacters` from both ends was this parser's alone). `"2 cups:"` is not read, as `"2 cups"` is not.
- The parser reads Unicode scalars rather than `Character`s, so a combining mark cannot join two words here and nowhere else.

Every line whose parse changed is listed, with why, in the PR that made this change. Lines that parsed the same on all four and were right parse as before.

**No schema change.** Nothing here is a `@Model` property.

### 1.16.1 — whitespace

- `IngredientParser` turns every whitespace character in a line into a plain space before parsing, from one set written out in the code rather than the platform's idea of whitespace: U+0009–U+000D, U+0020, U+00A0, U+1680, U+2000–U+200A, U+2028, U+2029, U+202F, U+205F, U+3000, U+FEFF (JavaScript's `\s`). A non-breaking space or a tab pasted from a recipe page now splits words like a space does: `"1.5\u{00A0}pounds ground beef"` is 1.5 `lb`, `"2 cups\u{00A0}rice"` is 2 `cups` of "rice", `"\t2 cups rice"` parses, and `"1\u{00A0}1/2"` is 1.5. Before, only U+0020 split words here.
- Parsing, the quantity, the unit and the item all read the normalized copy, so the item comes out with plain spaces. `rawText` keeps the line exactly as given.
- A character outside the set (U+200B, U+001C, U+0085) is not a space. The punctuation, "½" and number-reading differences between the four parsers are unchanged.
- The same set and the same cases are in the Android kit, Coach web's `coach/parser.js` and LIFT web's `app.js`.

**No schema change.** Nothing here is a `@Model` property.

### 1.16.0 — spelled-out units

- `IngredientParser` reads a unit word spelled out wherever it reads the abbreviation, in any case and with the same punctuation trimmed, and stores the abbreviation: gram(s), gramme(s) → `g`; kilogram(s), kilogramme(s), kilo(s) → `kg`; milligram(s), milligramme(s) → `mg`; ounce(s) → `oz`; pound(s) → `lb`; teaspoon(s) → `tsp`; tablespoon(s) → `tbsp`; milliliter(s), millilitre(s) → `ml`; liter(s), litre(s) → `l`. Allrecipes' "1.5 pounds ground beef" is 1.5 `lb` of "ground beef", costed at 680.388 g, where it was a count of "pounds ground beef" with no macros.
- Because the stored unit is the existing abbreviation, costing (`grams(for:)`), shopping-list grouping, the count sentinel and "only weights get costed" follow unchanged. No line that parsed before parses differently: `lbs` stays `lbs`, `cups` stays `cups`. The known cost is pinned: "1 pound cake mix" is 1 `lb` of "cake mix", as "1 lb cake mix" already was.
- Not added: `fl oz`, a bare `t` or `T`, `c.`, `pt`, `qt`, `stick`, or anything that needs a density.
- The same table and the same cases are in the Android kit's `IngredientParser`, Coach web's `coach/parser.js` and LIFT web's `app.js`; all four give the same answer for every case.

**No schema change.** Nothing here is a `@Model` property.

### 1.15.0 — food search that finds the food

- `ReferenceDatabase.findFoods(_:limit:)` returns `FoodSearchResults` (`foods`, `matchesEveryWord`): the search to use where a person logs a meal. `searchFoods` is unchanged, because Coach costs a recipe line from its first hit and a new ranking would change a dish's macros.
- Never answers a food word with nothing. Amounts, units, containers and filler are not words to find ("2 large eggs", "chicken breast 6 oz", "1 cup rice", "glass of milk", "can of coke"); sizes ("medium") help but are never required. When no food has every word, the foods with the most of them come back with `matchesEveryWord` false, so the screen can say they are the closest.
- The last word may be unfinished ("chick" finds chicken); an earlier word may be short only when no plain food has it whole ("mac and cheese", "chick breast", but "soy" is not "non-soy"). Two typed words may spell one of USDA's ("soy milk" is "Soymilk"). Plurals share forms with singulars both ways (eggs, berries, cheeses, veggies; "fries" is not "fry"), accents fold ("jalapeño"), "oatmeal" also finds oats, "coke" cola and "diet" USDA's "low calorie", a brand typed as one word is the brand ("chickfila"), and a long query keeps its first seven words and its last.
- Ranking, in order (`FoodRanking`): more of the words; plain foods before brand, babyfood and meatless rows, unless the brand or a word only that product uses was typed ("beef whopper", "bacon mcmuffin"); whole words before word starts; the everyday form of about fifty staples (`FoodRanking.everyday`, USDA ids chosen by hand, each lifted only by what it is called, so "salad" is not olive oil); sizes; the name whose head is the last word typed ("potato" is potatoes before sweet potato, "olives" before olive loaf, "BURGER KING, WHOPPER" a whopper, "Crustaceans, shrimp" and "Alcoholic beverage, distilled, whiskey" past their group words); then LIFT web's rule from `lift/foods.js`, where the words start and the shorter name. "Fast foods" and "Restaurant" rows are generic dishes and are not set aside: "cheeseburger" and "fried chicken" lead with them.
- Ranks the 7,928 rows in memory against a numbered vocabulary of their word forms, loaded on the first search (about 150 ms, about 9 MB); a search then takes 2–3 ms on a Mac.

### 1.14.0 — readable sage text

- `Theme.accentSecondaryText` added: light `56664F` (same as `accentSecondary`, 5.38:1 on `background`, 6.02:1 on `surface`), dark `879585` (same hue, lighter: 5.46:1 on `background`, 5.03:1 on `surface`, 4.54:1 on `2C2A27`). Dark `accentSecondary` (`7C8B7A`) is 4.40:1 on `surface`, below AA for text. Under Increase Contrast it is `465341` (7.13:1 / 7.97:1) in light and `A6B0A4` (7.68:1 / 7.07:1) in dark.
- Rule, same as rust: sage as TEXT is `accentSecondaryText`; sage as a FILL or LINE stays `accentSecondary`. The kit's only sage use, `RouteCanvas`'s start dot, is a fill and is unchanged.
- `palette.json` gains `accentSecondaryText` (Android `ACCENT2_TEXT`) and its two text pairs, so `ThemeTests` and `DclPaletteTest` both hold it to 4.5:1. Android's `liftcore` has the matching `DclPalette.ACCENT2_TEXT`.

### 1.13.0 — readable rust tint

- `.liftScreen()` now applies `.tint(Theme.accentText)` instead of `.tint(Theme.accent)`. Visible change: tinted controls and plain text buttons/links inside a lift screen use the lighter rust in dark mode (`E0674D`, 5.09:1 on `background`, 4.69:1 on `surface`; was `C1442C` at 3.39:1 / 3.12:1). Under Increase Contrast they pick up `accentText`'s `962F1B` / `EE8A70`. Light mode is unchanged: `accentText` light is `B23C25`, the same as `accent`.
- Rule, now applied everywhere in the kit: rust as TEXT or a tint is `accentText`; rust as a FILL (chip and button backgrounds, progress bars, the tab underline, the route line) stays `accent`. Every other rust use in the kit already followed it.
- Internal `Theme.screenTint` (= `accentText`) names the tint; `ThemeTests.testScreenTintIsTheReadableRust` pins it.

### 1.12.0 — accessibility, rust text and palette parity

Fixes from the 2026-10-08 Impeccable audit. Android's `liftcore` 1.7.0 has the matching palette and display changes.

**Colour**

- `Theme.accentText` added: light `B23C25` (same as `accent`), dark `E0674D`. Use it for rust TEXT. Dark `accent` (`C1442C`) was 3.39:1 on `background` and 3.12:1 on `surface`; `E0674D` is 5.09:1 and 4.69:1. `accent` is unchanged and is now for fills only (chips, buttons, progress, the tab rule). `LiftCard` titles, `MacroProgressRow` values and the selected `LiftTabButton` label use it.
- Selected `LiftChip` label is `onAccent`, not `textPrimary` (was 2.68:1 light, 4.13:1 dark; now 5.67:1 and 4.53:1).
- Increase Contrast: `Color(light:dark:)` gains optional `lightHighContrast:` / `darkHighContrast:` parameters (source-compatible). `hairline` and `cardBorder` go to `857B6C` / `777065` (3:1 or better), `textSecondary` to `4E473D` / `C9C2B5`, `accentText` to `962F1B` / `EE8A70`. In dark, `cardBorder` becomes visible under Increase Contrast.
- `Tests/LiftCoreTests/Fixtures/palette.json` is the canonical token list. `ThemeTests` checks every token against it, checks that every `textPairs` entry is 4.5:1 or better in both appearances, and compares it byte for byte with the Android kit's copy when that checkout sits beside this one.

**Type**

- All five type tokens are Dynamic Type text styles: `cardTitle` = headline bold, `figure` = title bold, `body` = callout, `detail` = subheadline, `sectionLabel` = subheadline bold. At the default size two change: `detail` 14 → 15pt and `figure` 26 → 28pt. The rest keep their point size.
- `Theme.control` added (subheadline semibold), used by chips, tabs and buttons, which had inline fixed sizes.
- `MacroProgressRow` and `StatRow` stack the value under the label when one line does not fit (accessibility sizes).

**Components**

- `LiftChip` and `LiftTabButton` expose `.isSelected` to VoiceOver. `LiftTabBar` is announced as a tab bar. Tabs support the Large Content Viewer.
- `LiftCard` titles carry `.isHeader`, so they appear in the Headings rotor.
- `MacroProgressRow` is one VoiceOver element ("Protein, 120 of 200 g"), and `StatRow` is combined. `MacroProgressRow` no longer traps on NaN, infinite or huge values.
- `LiftChip` hit area is at least 44pt (the visible chip is unchanged). `LiftButton` is at least 44pt.
- `LiftChip` and `LiftButton` are `ButtonStyle`s: they dim when pressed, and when disabled the filled variants use `accentMuted` with a `textPrimary` label.

**Fixes**

- `RecipeIngredient.displayText` no longer crashes on a quantity past `Int.max` ("99999999999999999999 g oats" now reads "1e+20 g oats"). It now uses `CookFormat.trimmed` rather than an unguarded private copy, and a quantity that overflows to infinity shows the raw line.

**No schema change.** Nothing here is a `@Model` property.

### 1.11.0 — routes with no map

A route drawn with no tile server, so no tile server learns where the route is. `RouteProjection` is a port of Coach web's `coach/route.js` `project()`, checked point for point against `Tests/LiftCoreTests/Fixtures/route-projection-expected.json`, which route.js wrote (`scripts/make-route-projection-fixture.mjs`) and which is never regenerated from Swift. `RouteCanvas` renders the projected line; a guard in the Canvas closure handles zero-sized layout passes. `NoNetworkTests` fails the build if LiftCore or LiftReference makes a request.

**API added**

- `RouteProjection.project(_:width:height:) -> [CGPoint]` — projects
  `[OutdoorShareCoordinate]` to screen space, centred and scaled to fit
  inside 10% padding.
- `RouteProjection.minimumSpanDegrees: Double = 0.0001` — the span below
  which the projection treats coordinates as identical.
- `RouteCanvas(points:aspectRatio:) -> View` — draws a route in the accent
  colour with a start dot in the secondary accent and an end dot in the full
  accent, or shows "Waiting for GPS…" under two points. Reads as "Route" to
  VoiceOver; while waiting it reads "Waiting for GPS…".
- `RouteCanvas.waitingText: String = "Waiting for GPS…"` — pinned to
  LIFT Android's `RoutePolylineCanvas`.
- `RouteCanvas.accessibilityName: String = "Route"` — also pinned to
  Android.

**No schema change.** Nothing here is a `@Model`.

### 1.10.0 — per-side prescriptions

A coach's plan can say an exercise is done each side, and that a set is for
one side only (PLAN-FORMAT.md "Sides"). Additive, `v` stays `1`.

**API added**

- `PlanWorkoutExercise.b: Int?` — `1` is each side; a trailing `b: Int? = nil`
  init parameter, and `isEachSide`. Omitted from the JSON when nil. Decoding is
  lenient: `b` that is not a number reads as nil and the plan still opens.
- `PlanSetFlags` — the sixth set-tuple position. `sideBits(of:)` masks bits
  1-2 (`1` left, `2` right, nil for both, and for `3`, a missing or a
  non-integral value); `flags(sideBits:)` is what a sided set writes (`2`, `4`).
  Integers rather than a side type, because each app has its own `SetSide`.

**No schema change.** Nothing here is a `@Model`: `Routine`,
`RoutineExercise` and `RoutinePrescribedSet` are untouched, so neither app
needs a schema version for this release. Where each app keeps a prescribed
side is its own business (see each app's `CLAUDE.md`).

The set tuple itself (`[[Double?]]`) already carried a sixth number: 1.9.0 and
earlier decode a plan with sides unchanged, as two-sided sets. `PlanSidesTests`
reads `Fixtures/web-plan-per-side.txt`, a link Coach web's own encoder wrote.

### 1.9.0 — saturated fat, sugar and sodium

Tracked and shown, never targeted, and sent to coaches. Wire rules are
SHARE-FORMAT.md and PLAN-FORMAT.md, "Saturated fat, sugar and sodium"; names
and rounding match LIFT Android's kit.

**API added**

- `NutritionFacts.saturatedFatG: Double?`, and a trailing
  `saturatedFatG: Double? = nil` init parameter. `+` and `scaled(by:)` carry it
  like sugar and sodium: nil + nil stays nil, known + nil is the known value.
- `WireNutrientDetails` — `[saturatedFatG, sugarG, sodiumMg]` per serving,
  trailing nulls trimmed on encode. `init(_: NutritionFacts)`, `isEmpty`.
- `WireNutrientTotals` — a day's `fx`, seven positions, explicit nulls.
- `WireDay.fx: WireNutrientTotals?` and `WireDay.fe: [WireNutrientDetails?]?`,
  as trailing `= nil` init parameters. A malformed `fx` or `fe` decodes as nil
  and the day keeps its food; a malformed `fe` entry is nil on its own; an `fe`
  whose length differs from `f` is dropped whole.
- `PlanRecipe.ux: WireNutrientDetails?`, trailing `= nil`. Malformed or
  all-null decodes as nil and the recipe stays.
- `ShareNutrients.dayTotals(_:)`, `itemRow(_:)`, `itemRow(perServing:)`,
  `items(_:)`, `roundGrams(_:)`, `roundMilligrams(_:)` — grams to one decimal
  and sodium to whole mg, half-up (`floor(x + 0.5)`), totals summed unrounded.
- `NutritionFacts.merging(_: WireNutrientDetails?)` for the receiving side.
- `FoodRecord.saturatedFatPer100g: Double?`, from USDA nutrient 1258, and
  `nutrition(grams:)` fills `saturatedFatG`. `food.db` gains the column: 7,528
  of 7,928 foods have a value; the other 400 are nil, never zero. Every other
  row, id, rowid and value is identical to 1.8.0's file.
- `RecipeJSONLD` reads `saturatedFatContent`. Its sodium unit is now read as a
  word: `mg`/`milligram(s)` is mg, else `g`/`gram(s)` is grams × 1000, else mg.
  The old substring check read "320 milligrams" as 320,000 mg.

**Schema consequence — read before bumping an app**

SwiftData does not store `NutritionFacts` as a blob. It flattens it into one
column per field on the owning entity (`ZSUGARG`, `ZSODIUMMG`, …, and
`ZSUGARG1`, … for a second `NutritionFacts` property on the same model), so
`saturatedFatG` is a new column on `FoodEntry`, `Recipe` and `PlannedMeal`
(two on `PlannedMeal`), and it changes each entity's version hash. All of this
was measured against real on-disk stores with SwiftData on macOS 26, not
inferred:

- **Coach iOS: no schema version needed.** It opens its container with no
  migration plan, and SwiftData's inferred lightweight migration adds the
  nullable columns; existing recipes and planned meals keep every value and
  read `saturatedFatG` as nil. Worth confirming by installing over a real store,
  as the outdoor change was.
- **LIFT iOS: needs `LiftSchemaV7` in the same PR as the bump, or every
  existing install fails to open its store on launch.** Every version in
  `LiftSchemaVersions.swift`, frozen shapes included, references the live
  `NutritionFacts`, so after the bump none of V1–V6 matches the checksum of the
  store V6 wrote, and staged migration refuses it: *Cannot use staged migration
  with an unknown model version* (`NSCocoaErrorDomain` 134504). Reproduced.
  The fix that was verified: freeze a copy of the seven-field `NutritionFacts`
  (nested in an enum; its type name does not enter the checksum), point every
  model V1–V6 lists that holds one at a frozen shape using it — which means
  freezing `FoodEntry`, `Recipe`, `RecipeIngredient` and `PlannedMeal` as they
  stood in V5/V6 too, since those versions list the live classes — add V7 with
  the live classes and a lightweight `v6ToV7`. The comment above
  `LiftPreGramServingShapes` predicted exactly this.
