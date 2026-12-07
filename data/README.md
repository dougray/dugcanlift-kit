# Shared data

## Cook fixtures: dough and Share/Print text

Three case tables every Cook build is tested against: the Swift and Kotlin kits,
and LIFT web's and Coach web's ports. Each repo carries a byte-for-byte copy,
pinned by the `.sha256` beside it, as `ingredient-lines.json` is. Spec: LIFT
superproject `docs/superpowers/specs/2026-11-13-dough-and-shopping-list-design.md`;
the values the spec left to the builder are in its plan,
`docs/superpowers/plans/2026-11-29-dough-and-shopping-list.md`.

| File | What it is |
|---|---|
| `dough-cases.json` | The Dough tool's style table, yeast types, fermentations, step wording, and the cases with every shown string. |
| `recipe-text-cases.json` | A recipe's Share/Print text. |
| `plan-day-totals-cases.json` | A planned day's calorie and macro lines in Cook → Plan (spec `2026-11-30-plan-day-totals-design.md`): sums of the meals that have nutrition, half-up once, no grouping, "from N of M meals" when some lack it. Reference `plan-day-totals-reference.mjs`. |
| `shopping-text-cases.json` | The shopping list's Share/Print text, with aisles given rather than matched. |
| `*.sha256` | The checksum of each, written by its validator with `--write-checksum`, never by hand. |
| `dough-reference.mjs`, `cook-text-reference.mjs` | The rules in plain JavaScript. No app imports them; the validators refuse a fixture they disagree with. |
| `validate-dough-cases.mjs`, `validate-text-cases.mjs` | Shape, rules and checksum checks, run in CI. |

**The rules the ports must follow** (the fixtures pin each one):

- Flour is `T / (1 + (hydration + salt + oil + sugar + yeast) / 100)` with `T` =
  pieces x piece grams; every other row is flour x its percent / 100. Yeast's
  percent is `(style yeast x type factor) x fermentation factor`, multiplied in
  that order. Edited percents replace all five, yeast included.
- Rows are flour, water, salt, yeast, then olive oil and sugar only above 0.
- Rounding is half away from zero on the value's shortest decimal string,
  once, last: grams to 1 g (yeast 0.1 g), ounces to 0.01 oz ("<0.01 oz" for a
  non-zero amount that rounds to 0), percents to one decimal (yeast two),
  trailing zeros dropped, digits grouped with "," in every locale.
- Saved recipe lines are grams with no grouping, and a row that rounds to 0 is
  left out rather than saved as "0 g water".
- Shopping amounts use `ShoppingAmountFormat` (two decimals, a count bare, units
  sorted, " + " between). No text has a trailing newline.

## Shopping aisles

`aisles-cases.json` is the case table every build's aisle matcher is tested
against: `ShoppingAisle` in the Swift and Kotlin kits, and `cook/web/aisles.js`,
which LIFT web and Coach web copy byte for byte. Spec: LIFT superproject
`docs/superpowers/specs/2026-11-11-recipe-features-from-recime-design.md`,
section 3; plan `docs/superpowers/plans/2026-11-30-recime-features.md`, K1.

The cases were written by hand before any matcher existed. When a matcher
disagrees with one, the table is what changes, never the case. Validate with
`node data/validate-aisles-cases.mjs`; write the checksum only with
`--write-checksum` from a clean run.

| Kind | Input | How a build runs it |
|---|---|---|
| `name` | a parsed item name, with `unit` when the case gives one | the matcher, on the name and unit as given |
| `note` | an item exactly as `IngredientParser` leaves it, note and all ("cream cheese, softened") | the same |
| `noItem` | a whole ingredient line that does not parse; the validator checks `ingredient-lines.json` lists it as unparsed | parse it, build the shopping list, and the line's aisle is `other` |
| `added` | a shopping-list line as typed | the build's added-line rule must read `reads` (`{item, unit}`, or `null`) from it, and the aisle must follow |

**The rule.** A unit of `can`, `cans`, `jar`, `jars`, `tin` or `tins` is
Canned & jarred, checked first. Otherwise the name is NFC-normalized,
lowercased and split on `[^\p{L}\p{N}]+`. A table phrase matches a contiguous
run of those words, an input word matching a table word when equal or equal
after dropping a trailing `s` or `es`. The match with the most words wins; ties
go to the one that starts latest (the head noun of "chicken stock" is "stock").
No match is Other. "Other is fine, a wrong aisle is not": a word that could
mean two aisles ("beans", "tuna", "peppers") stays out of the table.

**A derived line** (from the plan's meals) takes the aisle of its key when any
ingredient behind it had a parsed item, and Canned & jarred when any had a can
or jar unit; a line with no parsed item is Other.

**An added line** is read in two steps, the first that finds something:

1. `IngredientParser` on the whole text: its item and unit ("2 lemons").
2. The shape "Add ingredients" writes, `Name, amounts` ("Chicken thigh, 600 g",
   `ShoppingList.addedItemText`): the text before the first comma, trimmed of
   spaces, is the item, when the parser reads a quantity from the rest put in
   front of it ("600 g Chicken thigh"); the unit is the one that parse finds.

Neither finds anything ("paper towels", "milk", "Salt, to taste"): Other. Step 2
exists because `IngredientParser` reads a quantity only at the start of a line,
so step 1 alone would file every line Add ingredients writes under Other.

**The copies** (`aisles-cases.json` and `aisles-cases.sha256`, always together):

| Repo | Path |
|---|---|
| `dugcanlift-kit-android` | `liftcore/src/test/resources/fixtures/` |
| `dugcanlift-site` | `lift/fixtures/` |
| `dugcanlift-coach` | `coach/fixtures/` |

## Cook week tools: Fill my week and copy names

Two case tables every Cook build is tested against: `FillWeek` and `CopyName` in
the Swift and Kotlin kits, and `cook/web/fill-week.js` and `cook/web/copy-name.js`,
which LIFT web and Coach web copy byte for byte. Spec: LIFT superproject
`docs/superpowers/specs/2026-12-02-cook-fill-week-drag-collections-duplicate-design.md`,
sections 19 and 31; plan `docs/superpowers/plans/2026-12-02-cook-fill-week-drag-collections-duplicate.md`, K1.

| File | What it is |
|---|---|
| `fill-week-cases.json` | Fill my week: each case is the search's input (`today`, `days`, `slots`, `goal`, `chip`, `recipes`, `planned`) and `expect: { picks, counts, summary }`, with the arithmetic in `why`. A figure may be `"NaN"`, `"Infinity"` or `"-Infinity"`, which JSON cannot hold as a number. |
| `copy-name-cases.json` | A duplicate's name: `name`, `existing`, `expect`. |
| `fill-week-reference.mjs`, `copy-name-reference.mjs` | Run `cook/web/fill-week.js` (with `tags.js`) and `cook/web/copy-name.js` in `node:vm`, so the web file is the reference. |
| `validate-fill-week-cases.mjs`, `validate-copy-name-cases.mjs` | Shape, reference and checksum checks, run in CI; `--write-checksum` writes each `.sha256`. |

The cases were written by hand before any port. When a port disagrees with one,
the port (or the spec) is what changes, never the case.

**Fill my week** (the rules the cases pin, in the spec's order):

- No goal, or calories not above 0: nothing is picked, and no slot is counted
  as left. Empty slots are still counted as asked, so the summary reads
  "Nothing to suggest."
- The pool is the recipes that pass the chip and have nutrition; those that
  pass the chip without it are counted.
- A slot whose word any pool recipe carries as a tag (trimmed, ignoring case)
  takes only those recipes; otherwise only pool recipes with no meal tag.
- A day before `today` (string compare) is skipped and counted. Empty slots are
  the chosen slots without a planned meal, in breakfast, lunch, dinner, snack
  order, whatever order `slots` gives. `slotsAsked` counts them.
- The running total starts as the day's planned meals with nutrition (in slot
  order, then input order), including slots not chosen; picks are added.
  Non-finite reads as 0. Planned meals on days not in `days` count for nothing.
- At or above the calorie goal before a slot: left, counted.
- Candidates: eligible, not on the day (planned in any slot, or picked), used
  fewer than twice across `days` (planned plus picked), at 0.5, 1, 1.5 and 2.
- Target `(goal - running) / k`, `k` the day's undecided empty slots; distance
  the sum of `((servings x perServing - target) / goal)^2` over calories,
  protein, carbs and fat, a figure with a goal not above 0 left out; squared as
  `x * x`.
- Ties: fewer uses, servings nearer 1, fewer servings, name lowercased, id
  lowercased, both in code-point order.

**Copy names:** trim (JavaScript's `\s`); blank is "Untitled"; drop one trailing
" copy" or " copy N" (one space, copy in any ASCII case, optionally one space
and ASCII digits) and trim again; then the first of "base copy", "base copy 2",
... that no existing name equals, each existing name trimmed, both lowercased.

**The copies** (each JSON with its `.sha256`, always together):

| Repo | Path |
|---|---|
| `dugcanlift-kit-android` | `liftcore/src/test/resources/fixtures/` |
| `lift-ios`, `coach-ios` | `Tests/Fixtures/` |
| `dugcanlift-site` | `lift/fixtures/` |
| `dugcanlift-coach` | `coach/fixtures/` |

## Train tools: warm-ups, lighter weeks, records, effort, splits, tape

Case tables every Train build is tested against: the Swift and Kotlin kits and
LIFT web (Coach web too for `effort` and tape). Spec: LIFT superproject
`docs/superpowers/specs/2026-12-02-train-from-alpha-progression-design.md`,
"Shared rules"; plan `docs/superpowers/plans/2026-12-02-train-from-alpha-progression.md`, K0 and K5.
Each is written by hand, checked by its validator against a plain-JavaScript
reference here (the web builds port the reference into their own files), and
pinned by a `.sha256` written only with `--write-checksum`.

| File | Reference | Validator |
|---|---|---|
| `warmup-cases.json` | `warmup-reference.mjs` | `validate-warmup-cases.mjs` |
| `deload-cases.json` | `deload-reference.mjs` | `validate-deload-cases.mjs` |
| `personal-bests-cases.json` | `personal-bests-reference.mjs` | `validate-personal-bests-cases.mjs` |
| `effort-cases.json` | `effort-reference.mjs` | `validate-effort-cases.mjs` |
| `splits.json`, `split-picks-cases.json` | `split-picks-reference.mjs` | `validate-splits.mjs` (both checksums) |
| `tape-sites.json` | (the table itself) | `validate-tape-sites.mjs` |

**`splits.json` moved here** from `dugcanlift-site/lift/`, with 16 new routines
(26 in 12 folders) and a top-level `splits` list (`folder`, `days: [from, to]`)
that an older reader ignores; `v` stays 1. Its old routines are byte for byte
what they were. LIFT web, LIFT iPhone and LIFT Android copy it with
`splits.sha256`, as they copy `road-food.json`. Every exercise name and
equipment is checked against `exercises.db` by the Swift kit's
`StarterSplitLibraryTests`; the validator checks that every one of four gyms
(full, home, dumbbells, bodyweight) gets a split for every week of 2 to 6 days.

**Readings the spec left open, settled by the cases:**

- Warm-up percentages are `W x n / 10` (n = 4, 6, 8), multiplied first, so no
  binary fraction moves a step across a plate boundary. The spec's example line
  (95, 185 for W 225) does not follow its own rule; the case says 90, 180.
- A lighter week's weight is `floor(top x 9 / 10 / step) x step`: 10 by 5 is 5
  (the spec's list said none; its formula says 5). 5 by 5 is none.
- "No lighter week ended in the 28 days before today" reads as a gap of at least
  28 days: ended 27 days ago, no suggestion; 28, a suggestion. A lighter week
  ending after today is too soon.
- Stall bests compare as hundredths, each rounded half away from zero first.
- The 14 days ending today are today and the 13 before.
- Records read weights rounded to 0.25 for every rule, volume included, and
  compare and show volume as a whole number. A set may carry `warmup: true`,
  and the rule (not the caller) leaves it out.
- Effort and tape round half away from zero on the value's shortest decimal
  string (the dough rule), so 10 - 7.3 is 2.7 in every build.

# Road Food data

| File | What it is |
|---|---|
| `road-food.json` | The bundled chains, items, snacks and rules the apps read. Edited by hand only. |
| `road-food.sha256` | The sha256 of `road-food.json`'s bytes. Written by the validator, never by hand. |
| `road-food-SOURCES.md` | Where every number came from, when, how it was read, and every doubt. |
| `validate-road-food.mjs` | Shape and honesty checks on the JSON. |
| `check-road-food.mjs` | The refresh check: have the chains' published numbers moved? |
| `check-road-food-lib.mjs` | The check's reading, comparing and reporting, with no network (tested). |
| `read-zip.mjs` | Streams one member out of a zip with Node's standard library, for USDA's Branded Foods file (tested). |
| `fixtures/fdc-branded/` | Hand-written CSVs in USDA's Branded Foods layout, and two zips of them, for the snack tests. |
| `road-food-locators.json` | Where each bundled item sits in its source: a PDF row, a grid row, a sales item id, a product number. |
| `road-food-CHECK.md` | The last check's report. Overwritten each run. |

## Published on

Each chain carries two dates, and they answer different questions.

| Field | Means | Shape |
|---|---|---|
| `checkedOn` | the day a person read the chain's chart | `YYYY-MM-DD`, always present |
| `publishedOn` | the date **the document states about itself** | `YYYY-MM-DD` or `YYYY-MM`, optional |

The apps' "these numbers are old" warning keys off `publishedOn` when a chain
has one and `checkedOn` when it does not, still at six calendar months. A
chain with no `publishedOn` therefore reads exactly as it did before this
field existed.

`publishedOn` is only ever as precise as the document is. Burger King's chart
prints "NOVEMBER 2022", so it is `2022-11`; Whataburger's prints "as of
March 29, 2021", so it is `2021-03-29`. A month-only date is read as the first
of that month everywhere it is compared, which can only make a document look
older, never fresher.

**It is what the document says in the text a reader can see**, because a reader
can open `source` and find it. Not the PDF's metadata: Popeyes' August 2026
guide is titled "Nutrition FEBRUARY 2023" in its file properties, and
Whataburger's file was created on 2021-02-02 but states 2021-03-29. Not the
server's `Last-Modified`, which is when the file was uploaded. Not the upload
path in the URL.

**A document that states no date has no key.** Never a guess, never the day it
was fetched. Eight of the twenty-one chains are in this position and it is not a
gap to fill: Wendy's, Starbucks and Chick-fil-A publish live pages that say
nothing about themselves, the PDFs of QuikTrip, Love's and Pilot Flying J print
no date, Sonic's says only "SUMMER 2026" — a season is not a month, and `2026`
alone would be inventing the rest — and Jack in the Box's says "effective as of
November 2026", a month after it was read, which no `publishedOn` may be. `road-food-SOURCES.md` records what each document does say.

## Allergens

`allergenSource` (chain), `allergensCovered` (chain, optional) and `allergens`
(item, optional) record what the chain's own allergen chart says an item
**contains**. No key means not stated; `[]` means listed and none of what the
chart covers; an absent `allergensCovered` means the chart never says what it
covers, so an app must not clear an item of anything. Old app builds ignore all
three keys. The rules and the per-chain sources are in `road-food-SOURCES.md`
"Allergens".

## Validate

```sh
node data/validate-road-food.mjs
```

## The copies, and the checksum that holds them together

`road-food.json` is curated here and copied byte for byte into five app repos:

| Repo | Path |
|---|---|
| `dugcanlift-site` | `lift/road-food.json` |
| `dugcanlift-coach` | `coach/road-food.json` |
| `dugcanlift-lift` | `app/src/main/assets/road-food.json` |
| `lift-ios` | `Resources/road-food.json` |
| `coach-ios` | `Resources/road-food.json` |

(`dugcanlift-site/coach/road-food.json` is a sixth copy, but `deploy.sh` in
`dugcanlift-coach` writes it from that repo's copy; nobody edits it.)

Item ids are the contract a coach's road picks travel on, so a copy that has
quietly fallen behind is a real failure, not an untidiness — and one that
every app-side shape check passes, because a three-chains-behind file is
perfectly valid. All six copies match today — they were compared when this was
written — and the point is that nothing would say if they stopped.

So `road-food.sha256` travels with the file. Each app repo commits it beside
its copy and asserts, in the test suite its CI already runs, that the bytes it
actually bundles hash to it. The hash is one bare line of 64 hex characters
and nothing else, so node, Kotlin and Swift each read it back without a parser
and no path inside it can go stale.

### Changing the data

```sh
node data/validate-road-food.mjs --write-checksum
```

The validator refuses a `road-food.sha256` that no longer matches, so this is
a step you cannot skip and a hash nobody types by hand. It also refuses to
*write* one over a bundle that fails its own checks: a frozen hash over a
broken file would be copied into five repos that then all agree with it.

Then copy **both files together** into each repo above, and open a PR there.
Copying the JSON without the checksum fails that repo's tests, which is the
point.

## Refresh check

```sh
node data/check-road-food.mjs                    # fetches every chain's source, writes data/road-food-CHECK.md
node data/check-road-food.mjs --fdc-branded ~/Downloads/fdc/FoodData_Central_branded_food_csv_2026-10-29.zip
                                                 # the same, and the snacks too
node --test data/*.test.mjs                      # unit tests, no network
```

**No source needs an API key, and none may** (SOURCES.md, ground rules): a
key, even a free or "demo" one, is an outside dependency that can be cut off.

For each chain the check fetches the source SOURCES.md records, once, with a
User-Agent naming the tool and a pause between requests. It never retries, and
it never works around a refusal: a 403 is reported as "couldn't reach".
Where the source can be read by machine (PDF text, the JSON embedded in
Chick-fil-A's page, Wendy's and Starbucks' ordering APIs, the menu grid of the
calculator Taco Bell's and Sheetz's own pages embed or Jimmy John's footer links,
FoodData Central's bulk file) it
reads each bundled item back out and compares every number. For a chain whose
figures come from an embedded calculator it also re-reads the chain's own page
and confirms the embed is still there, because that embed is the whole reason
the widget's figures count as the chain's own. Jimmy John's does not embed its
calculator: its site footer links to it, and that footer is drawn by a
JavaScript bundle whose name changes on every deploy. The check does not read
the bundle, so for Jimmy John's it reads the figures and the date but **cannot
confirm the footer link**, says so in the report, and a person confirms it each
quarter. Where it can't
(QuikTrip's PDF, whose text interleaves rows), it reports whether the document
changed since `checkedOn`, and says "re-read by hand" when it did or when it
can't tell. It also gives each chain's `publishedOn`, how many months old that
document is, and whether the document still states that date at all — a
document that has stopped saying it has been republished, which is reported and
fails the run, because `publishedOn` is then wrong. It never reads a *new* date
out of a document: a wrong date read by machine is worse than a missing one a
person goes and looks up. It lists every chain or snack whose `checkedOn` is
more than six months old, and re-runs the validator.

**It never edits `road-food.json`.** A wrong number in someone's day is worse
than an old one they can see is old. When the check says a number moved, a
person re-reads the source, edits the file, updates `checkedOn`, and notes
anything odd in SOURCES.md.

Exit code: 1 if any source changed, couldn't be reached, or no longer states
its recorded `publishedOn`; 2 if only the validator failed; otherwise 0. "Can't compare automatically" does not fail,
so the check can run in CI without failing on QuikTrip every time.

Fetched documents are kept in `data/.road-food-cache/` (gitignored: they are
the chains' own files). The next run sends `If-None-Match` /
`If-Modified-Since` from there, and `--offline` re-checks the cached copies
without touching the network.

PDF text comes from PDFKit via `swift` on macOS, which is what the bundle was
curated with and what the row locators were written against. Elsewhere it falls
back to `pdftotext`, whose line breaks may differ: a "row not found" there is
worth a look on a Mac before believing it.

### Snacks: USDA's Branded Foods file

The snacks are checked against USDA FoodData Central's **Branded Foods bulk
download**, `FoodData_Central_branded_food_csv_<date>.zip`: public domain
(CC0), no account and no key. The check is given it as a local path, with
`--fdc-branded <zip>` or the `FDC_BRANDED_ZIP` environment variable. **It never
downloads the file itself**: it is about 430 MB zipped and 3 GB unzipped, and
fetching it is the one manual download of the quarterly refresh. With no file
given, the snacks are reported "can't compare automatically", with that reason,
and the run does not fail.

The zip is read in place and never unpacked: `read-zip.mjs` streams each CSV
out of it through Node's own `zlib`, with no dependency and no `unzip`, and
checks each member's CRC-32 as it goes. Four CSVs are read, by column name:
`nutrient.csv` (`id`, `nutrient_nbr`), `branded_food.csv` (`fdc_id`,
`gtin_upc`, `serving_size`, `serving_size_unit`, `discontinued_date`),
`food.csv` (`fdc_id`, `description`, `publication_date`) and
`food_nutrient.csv` (`fdc_id`, `nutrient_id`, `amount`, per 100 g). Those are
the names in USDA's "Download Field Descriptions", which ships inside each zip.
Every row is read, so a run takes a while longer with the file than without it.

For each snack the check finds its `fdcId`, re-derives the figures exactly as
before (per-100 g amount × serving, to one decimal, then FDA label rounding),
reports a `discontinued_date`, and looks for a **newer record of the same
product**: another record with the same GTIN (leading zeros ignored) and a later
`publication_date`, which is how USDA's field descriptions say an update shows
in the file. An `fdcId` the file no longer holds is reported as changed, with
any records the file does hold for the snack's barcode.

What the bulk file cannot do that the API did:

- **It is six months fresh, not one.** USDA publishes the Branded Foods download
  twice a year (April and October), and the API was updated monthly. A label
  resubmitted since the last release is not seen until the next one. Use the
  newest release; the report says so when the file is older than a snack's
  `checkedOn`.
- **"Newer record" means "same GTIN, later date".** The API's update log was
  FDC's own list of a product's history. The bulk file has no such list, so a
  resubmission under a different barcode is not linked to the old record.

### When a chain or item is added

Add its locator to `road-food-locators.json`, or the check reports the item
as "not compared". Run the check once: every number should match, because the
item was just read from the same source.

## Quarterly refresh

Once a quarter (January, April, July, October), and before any release that
ships the data:

1. **Download USDA's Branded Foods CSV zip**, the one manual download: on
   <https://fdc.nal.usda.gov/download-datasets/>, under "Branded", take the
   newest CSV release (`FoodData_Central_branded_food_csv_<date>.zip`, about
   430 MB). Put it in an empty directory of its own, outside the repo, and
   don't unzip it.
2. `node data/check-road-food.mjs --fdc-branded <that zip>`, then read
   `data/road-food-CHECK.md`.
3. **Changed:** open the source, confirm each old → new figure by eye, and
   update the item and the chain's `checkedOn`. An item that is gone from the
   source comes out of the file, or is replaced with one read the same way.
4. **Couldn't reach:** try the source in a browser. If the chain moved its
   document, find the new one on the chain's own site, update `source` and the
   locator, and record it in SOURCES.md. Don't bypass a block.
5. **Can't compare automatically:** re-read the document by hand when the
   report says it changed or can't tell. For QuikTrip, also confirm a
   quiktrip.com product page still links the recorded PDF: a new one would sit
   at a new address.
6. **Over six months:** re-read and re-date, even if nothing moved; the apps
   say so in words. Note that re-dating fixes `checkedOn` only: a chain whose
   *document* is old stays old however often it is read, and the warning is
   meant to keep saying so.
7. **Document date moved:** the check reports a chain whose document no longer
   states the date `publishedOn` records, which means the chain republished.
   Re-read the document and its date by hand, and update both fields.
8. `node data/validate-road-food.mjs --write-checksum`, then copy
   `road-food.json` and `road-food.sha256` into each app repo together and
   ship the change with the apps like any other.

# Recipe catalogue

| File | What it is |
|---|---|
| `recipes.json` | The 622-recipe starter catalogue, exported from `Sources/LiftReference/Resources/recipes.db`. Never edited by hand. |
| `recipes.sha256` | The sha256 of `recipes.json`'s bytes. Written by the exporter, never by hand. |

The iPhone apps read `recipes.db` through `LiftReference`. LIFT Android, Coach
Android, LIFT web and Coach web cannot, so they bundle `recipes.json` and pin
`recipes.sha256`, copied over together as `road-food.json` is. Rebuild the
database with `Tools/build_recipes.py`, then run
`Tools/export_recipes_json.py`. CI runs it with `--check`.

Each recipe carries its own `license` and `attribution` (501 CC BY-SA 4.0, 121
public domain), and every build shows them wherever it shows the recipe. A null
`servings` means the source states no yield: those rows carry whole-dish
totals, and the reader supplies the serving count on import.

# Ingredient lines

| File | What it is |
|---|---|
| `ingredient-lines.json` | Lines and what every ingredient parser reads from them. Edited by hand only. |
| `ingredient-lines.sha256` | The sha256 of `ingredient-lines.json`'s bytes. Written by the validator, never by hand. |
| `validate-ingredient-lines.mjs` | Shape checks on the table, and the checksum. |

The ingredient parser exists four times: `Sources/LiftCore/IngredientParser.swift`
here (LIFT iPhone, Coach iPhone), `IngredientParser.kt` in
`dugcanlift-kit-android` (LIFT Android, Coach Android), `coach/parser.js` in
`dugcanlift-coach` and LIFT web's `lift/app.js` in `dugcanlift-site`. A recipe
written on one reaches the others, so all four must read the same line the same
way, and every one of their test suites runs its parser over this table.

**The answers are written by hand from the rules below**, never generated from
a parser: a table one parser wrote proves only that it agrees with itself. A
parsed case gives `qty`, `unit`, `item` and `grams`; an unparsed case says
`"unparsed": true` and nothing else, because the parser keeps only `rawText`.
Compare `qty` to within 1e-9. `note` says why a case is there.

## The rules

When in doubt the line is not read: a confident wrong quantity on someone's
shopping list is worse than a line they can read and check.

1. **Whitespace.** Every character in JavaScript's `\s` (U+0009–U+000D, U+0020,
   U+00A0, U+1680, U+2000–U+200A, U+2028, U+2029, U+202F, U+205F, U+3000,
   U+FEFF) becomes a plain space first. `rawText` is the line as given.
2. **A quantity**, after any leading spaces, is one of:
   - a decimal: ASCII digits with at most one point and at least one digit —
     `2`, `1.5`, `1.`, `.5`;
   - a fraction of whole numbers, `1/2`, its denominator not zero. U+2044
     FRACTION SLASH reads as `/`: `1⁄2`;
   - a mixed number: a whole number, one or more spaces, a fraction — `1 1/2`;
   - a vulgar fraction, alone or after a whole number with or without spaces —
     `½`, `1½`, `1 ½`. The eighteen: ¼ ½ ¾ ⅐ ⅑ ⅒ ⅓ ⅔ ⅕ ⅖ ⅗ ⅘ ⅙ ⅚ ⅛ ⅜ ⅝ ⅞.
     Not ⅟ or ↉.

   No line without one is read. Every number in it must be finite, so a
   400-digit line is not read rather than read as infinity.
3. **The quantity must end where the number ends.** The line is not read when
   the next character after any spaces is
   - a number character (Unicode category N: a digit, a vulgar fraction, a
     superscript, another script's digit) — `1 2 eggs`, `1½ ½`, `2² cups`;
   - a slash — `1/2/3`, `1.5/2`, `1/cup`, `1 /2`;
   - one of `.` `,` `-` `‐` `‑` `‒` `–` `—` `−` followed, after any spaces, by a
     number character — `1,5 kg`, `1,000 g`, `1-2 cups`, `1 - 2 cups`,
     `1-1/2 cups`, `1. 2 cups`.

   Each of those is a number the parser cannot read, and stopping short of it
   would be the confident wrong quantity. A dash before a letter is fine:
   `1/2-inch piece ginger` is ½ of "-inch piece ginger". So a decimal is never
   a fraction's numerator or denominator, or a mixed number's whole part, and a
   vulgar fraction follows only a whole number.
4. **The unit** is the next word, lowercased, with a trailing run of `.` `,`
   `:` `;` removed: `tbsp.`, `tbsp:`, `cup;`, `tbsp.:`. Nothing is removed from
   the front, and nothing else from the end: `(tbsp)`, `tbsp)`, `tbsp-` and
   `-ounce` are not units. It is looked up among the abbreviations, then the
   spelled-out words, and stored as the abbreviation.
5. **The item** is the rest after the unit (or after the quantity, when the
   word is not a unit, with the unit the count sentinel), spaces trimmed. A
   line whose item is empty is not read: `2 cups`, `3 tsp.`, `2 cups:`.
6. `grams` is the quantity when the unit is `g` and null otherwise.

Pinned on purpose: `1 to 2 cups rice` is 1 of "to 2 cups rice" — a range in
words is not detected — and `1 pound cake mix` is a pound of cake mix.

## Changing a rule

Change the rule here, then the cases, by hand. Then:

```sh
node data/validate-ingredient-lines.mjs --write-checksum
```

and change the four parsers and copy **both files together** into the other
three repos, each with its parser change:

| Repo | Path |
|---|---|
| `dugcanlift-kit-android` | `liftcore/src/test/resources/fixtures/ingredient-lines.json` |
| `dugcanlift-coach` | `coach/fixtures/ingredient-lines.json` |
| `dugcanlift-site` | `lift/fixtures/ingredient-lines.json` |

(`dugcanlift-site/coach/fixtures/` is a fourth copy, written by `deploy.sh` in
`dugcanlift-coach`; nobody edits it.) Each repo's test asserts its copy hashes
to the `.sha256` beside it, so a copy taken without the checksum fails there.

# Branded foods (the barcode bundle)

In-house programme, project 2 (LIFT superproject,
`docs/superpowers/specs/2026-10-29-in-house-project-2-design.md`). LIFT
Android, LIFT iPhone and LIFT web look barcodes up, and search branded product
names, in one SQLite file built from USDA FoodData Central's branded foods
(public domain, CC0 1.0). No Coach build carries it, and it is **not** in
`LiftReference`, which Coach iPhone links.

| File | What it is |
|---|---|
| `Tools/build_branded_foods.py` | The builder: USDA's branded-food CSV zip in, the database, its gzip and `branded-foods.json` out. Stdlib only. |
| `Tools/tests/` | Its tests, against `fdc-branded-sample/`: four CSVs in USDA's layout and `expected.json`, all written by hand. |
| `data/barcodes.json` | The barcode fixture every LIFT build reads codes against. Copied byte for byte from lift-ios, where it was written by hand; never generated. |
| `data/barcodes.sha256` | Its sha256, one bare line, pinned by each copy. |
| `data/branded-foods.json` | The manifest of the current release, as the builder wrote it. Never edited by hand. |

**The database is never committed** -- not here, not in an app repo. It is a
release asset of this repository, tagged `branded-foods-<YYYY-MM>.<n>`, which
SwiftPM ignores because it is not a version. Each app commits a verbatim copy
of `branded-foods.json`; its build fetches the asset that names, checks the
gzip's and the database's sha256 against it, and fails rather than ship
anything else. A release asset is never replaced: a rebuild of the same USDA
release is `.2`.

## Build

```sh
python3 -I Tools/tests/test_build_branded_foods.py      # no network, no download
python3 -I Tools/build_branded_foods.py ~/Downloads/fdc/FoodData_Central_branded_food_csv_2026-04-30.zip
```

The zip is read in place, never unpacked (3.1 GB if it were). Output goes to
`.build/branded-foods/`; the summary it prints is the drop report, which is the
part to read: discontinued codes, codes missing a core macro, codes no scan
could give (and how many of those are all zeros), and records superseded by a
newer one. An 8-digit code valid only as a UPC-E is kept, under its UPC-A
expansion, and counted. The same input and the same SQLite give
the same bytes; another SQLite may not, so the manifest's `rowsSha256` digests
the rows themselves.

## Refresh (each time USDA republishes, about twice a year)

1. Download USDA's branded-food CSV zip from fdc.nal.usda.gov into an empty
   directory of its own.
2. Run the builder. Read the report against the last manifest's `counts`.
3. Spot-check real products by both their UPC-A and EAN-13 spellings.
4. Doug creates the release `branded-foods-<YYYY-MM>.1` and uploads the
   `.db.gz`; then `branded-foods.json` is committed here, in a PR.
5. Copy `branded-foods.json` into each LIFT repo, in a PR there. Ship it with
   the next app release. Delete the download.
