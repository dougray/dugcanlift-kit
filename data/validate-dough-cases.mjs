#!/usr/bin/env node
// Checks data/dough-cases.json -- the Dough tool's table and the cases every
// build's formula is tested against -- against the reference rules in
// dough-reference.mjs, and against the checksum the other repos pin their
// copies to.
// Usage: node data/validate-dough-cases.mjs [path] [--write-checksum]
//   (exit 1 on any error; --write-checksum re-writes dough-cases.sha256 from a
//   clean run, which is the only way that file is ever written)
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { isDeepStrictEqual } from "node:util";
import { expectFor, suggestedPieceGrams } from "./dough-reference.mjs";
import { checkAndReport, readFixture } from "./fixture-checksum.mjs";

const CURATED = join(dirname(fileURLToPath(import.meta.url)), "dough-cases.json");
const { path, bytes, data, writeChecksum } = readFixture(CURATED);
const errors = [];
const err = (where, msg) => errors.push(`${where}: ${msg}`);

const PERCENTS = ["hydration", "salt", "oil", "sugar", "yeast"];
const finite = (v) => typeof v === "number" && Number.isFinite(v);
const ids = (list, where) => {
  const seen = new Set();
  for (const x of list ?? []) {
    if (typeof x?.id !== "string" || !x.id) err(where, "every entry needs an id");
    else if (seen.has(x.id)) err(where, `duplicate id ${x.id}`);
    seen.add(x.id);
  }
  return seen;
};

const styleIds = ids(data.styles, "styles");
const typeIds = ids(data.yeastTypes, "yeastTypes");
const fermentIds = ids(data.fermentations, "fermentations");
for (const s of data.styles ?? []) {
  const where = `styles.${s.id}`;
  for (const k of PERCENTS) if (!finite(s[k]) || s[k] < 0) err(where, `${k} must be a percentage, not negative`);
  if (typeof s.name !== "string" || !s.name) err(where, "name must be text");
  if (!Number.isInteger(s.defaultPieces) || s.defaultPieces < 1 || s.defaultPieces > 24) err(where, "defaultPieces must be 1-24");
  if (s.pizza) {
    if (!finite(s.gramsPerSquareInch) || s.gramsPerSquareInch <= 0) err(where, "a pizza style needs gramsPerSquareInch");
    if (!data.diameters.includes(s.defaultDiameter)) err(where, "defaultDiameter must be one of diameters");
    else if (suggestedPieceGrams(s, s.defaultDiameter) !== s.defaultPieceGrams) {
      err(where, `defaultPieceGrams must be the suggestion at the default diameter, ${suggestedPieceGrams(s, s.defaultDiameter)}`);
    }
  } else if (s.gramsPerSquareInch !== null || s.defaultDiameter !== null) {
    err(where, "only a pizza style has a diameter");
  }
}
for (const t of data.yeastTypes ?? []) if (!finite(t.factor) || t.factor <= 0) err(`yeastTypes.${t.id}`, "factor must be positive");
for (const f of data.fermentations ?? []) {
  if (!finite(f.factor) || f.factor <= 0) err(`fermentations.${f.id}`, "factor must be positive");
  for (const k of ["name", "line", "step"]) if (typeof f[k] !== "string" || !f[k]) err(`fermentations.${f.id}`, `${k} must be text`);
}
for (const k of ["mix", "knead", "divide", "divideOne", "bake"]) {
  if (typeof data.steps?.[k] !== "string" || !data.steps[k]) err("steps", `${k} must be text`);
}
if (!data.steps?.divide?.includes("{n}")) err("steps.divide", "must hold {n}");

const caseIds = ids(data.cases, "cases");
for (const id of ["spec-example", "one-piece", "max-pieces", "fresh-overnight", "ounces-small-yeast", "rows-off-by-one", "zero-hydration", "overrides"]) {
  if (!caseIds.has(id)) err("cases", `the plan requires a case ${id}`);
}
for (const c of data.cases ?? []) {
  const where = `cases.${c.id}`;
  if (!styleIds.has(c.style)) err(where, "unknown style");
  if (!typeIds.has(c.yeastType)) err(where, "unknown yeastType");
  if (!fermentIds.has(c.fermentation)) err(where, "unknown fermentation");
  if (!Number.isInteger(c.pieces) || c.pieces < 1 || c.pieces > 24) err(where, "pieces must be 1-24");
  if (!finite(c.pieceGrams) || c.pieceGrams <= 0) err(where, "pieceGrams must be positive");
  if (c.unit !== "g" && c.unit !== "oz") err(where, 'unit must be "g" or "oz"');
  if (c.percents !== null) for (const k of PERCENTS) if (!finite(c.percents?.[k]) || c.percents[k] < 0) err(where, `percents.${k}`);
  if (errors.length) continue;
  const want = expectFor(data, c);
  if (!isDeepStrictEqual(c.expect, want)) {
    for (const k of Object.keys(want)) {
      if (!isDeepStrictEqual(c.expect?.[k], want[k])) err(where, `expect.${k} is ${JSON.stringify(c.expect?.[k])}, the rules give ${JSON.stringify(want[k])}`);
    }
  }
}
// The spec's worked example, pinned to its own numbers rather than the reference's.
const spec = (data.cases ?? []).find((c) => c.id === "spec-example");
if (spec && spec.expect?.rows?.map((r) => r.amount).join("|") !== "1,545 g|958 g|43 g|4.6 g") {
  err("cases.spec-example", "must show 1,545 g, 958 g, 43 g and 4.6 g, as the spec works it");
}

console.log(`${data.styles?.length ?? 0} styles, ${data.cases?.length ?? 0} cases`);
process.exit(checkAndReport({ path, bytes, errors, writeChecksum, curated: path === CURATED }));
