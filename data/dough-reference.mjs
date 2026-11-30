// The dough calculator's rules, written once in plain JavaScript as the
// reference every build is checked against through data/dough-cases.json.
//
// This is not an app's code: no app imports it. validate-dough-cases.mjs runs it
// over every case in the fixture and refuses a fixture it disagrees with, so a
// hand-written expectation that is off by a gram is caught here, once, before it
// is copied into five other repos. The spec's worked example is pinned in
// dough-reference.test.mjs from the hand-worked numbers, so this file cannot
// drift along with the fixture either.
//
// Spec: LIFT superproject, docs/superpowers/specs/2026-11-13-dough-and-shopping-list-design.md
// section 2.

export const GRAMS_PER_OUNCE = 28.349523125;

// Half away from zero on the value's shortest decimal string -- Swift's
// Decimal(string: String(v)) + NSDecimalRound(.plain), Kotlin's
// BigDecimal.valueOf(v).setScale(n, HALF_UP) -- so an exact binary tie rounds
// the same in all three languages. Returns a plain decimal string with
// trailing zeros dropped ("2.8", "100", "0").
export function roundText(value, places) {
  if (!Number.isFinite(value)) throw new Error(`not a finite number: ${value}`);
  const negative = value < 0;
  let s = String(Math.abs(value));
  if (/e/i.test(s)) {
    // Only a tiny or huge value reaches here; expand it without inventing digits.
    const [mantissa, expText] = s.split(/e/i);
    const exp = Number(expText);
    const [mi, mf = ""] = mantissa.split(".");
    const digits = mi + mf;
    const point = mi.length + exp;
    s = point <= 0 ? "0." + "0".repeat(-point) + digits
      : point >= digits.length ? digits + "0".repeat(point - digits.length)
      : digits.slice(0, point) + "." + digits.slice(point);
  }
  const [intPart, fracPart = ""] = s.split(".");
  let scaled = BigInt(intPart + fracPart.slice(0, places).padEnd(places, "0"));
  if ((fracPart[places] ?? "0") >= "5") scaled += 1n;
  let text = scaled.toString().padStart(places + 1, "0");
  if (places > 0) {
    text = text.slice(0, text.length - places) + "." + text.slice(text.length - places);
    text = text.replace(/0+$/, "").replace(/\.$/, "");
  }
  if (negative && text !== "0") text = "-" + text;
  return text;
}

// "1545" -> "1,545"; "2550.6" -> "2,550.6". A comma in every locale, so the
// fixture is locale-free (spec section 2).
export function grouped(text) {
  const [i, f] = text.split(".");
  const sign = i.startsWith("-") ? "-" : "";
  const digits = sign ? i.slice(1) : i;
  const withCommas = digits.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  return sign + withCommas + (f === undefined ? "" : "." + f);
}

export function amountText(grams, unit, isYeast) {
  if (unit === "oz") {
    const text = roundText(grams / GRAMS_PER_OUNCE, 2);
    if (text === "0" && grams > 0) return "<0.01 oz";
    return `${grouped(text)} oz`;
  }
  return `${grouped(roundText(grams, isYeast ? 1 : 0))} g`;
}

export function percentText(percent, isYeast) {
  return `${roundText(percent, isYeast ? 2 : 1)}%`;
}

// The style's percentages with the yeast converted, multiplied in this order:
// (style yeast x type factor) x fermentation factor. The order is part of the
// rule, because floating-point multiplication is not associative.
export function effectivePercents(data, input) {
  if (input.percents) return { ...input.percents };
  const style = byId(data.styles, input.style);
  const type = byId(data.yeastTypes, input.yeastType);
  const ferment = byId(data.fermentations, input.fermentation);
  return {
    hydration: style.hydration,
    salt: style.salt,
    oil: style.oil,
    sugar: style.sugar,
    yeast: style.yeast * type.factor * ferment.factor,
  };
}

// Unrounded rows: flour, water, salt, yeast, then oil and sugar when above 0.
export function rows(data, input) {
  const p = effectivePercents(data, input);
  const type = byId(data.yeastTypes, input.yeastType);
  const total = input.pieces * input.pieceGrams;
  const divisor = 1 + (p.hydration + p.salt + p.oil + p.sugar + p.yeast) / 100;
  const flour = total / divisor;
  const row = (name, ingredient, percent, isYeast = false) =>
    ({ name, ingredient, grams: flour * percent / 100, percent, isYeast });
  const out = [
    { name: "Flour", ingredient: "bread flour", grams: flour, percent: 100, isYeast: false },
    row("Water", "water", p.hydration),
    row("Salt", "salt", p.salt),
    row(type.name, type.ingredient, p.yeast, true),
  ];
  if (p.oil > 0) out.push(row("Olive oil", "olive oil", p.oil));
  if (p.sugar > 0) out.push(row("Sugar", "sugar", p.sugar));
  return out;
}

export function summary(data, input, unit) {
  const total = input.pieces * input.pieceGrams;
  const noun = input.pieces === 1 ? "piece" : "pieces";
  return `${input.pieces} ${noun} · ${amountText(input.pieceGrams, unit, false)} each · ` +
    `${amountText(total, unit, false)} of dough`;
}

export function recipeTitle(data, input, unit) {
  const style = byId(data.styles, input.style);
  return `${style.name} dough, ${input.pieces} × ${amountText(input.pieceGrams, unit, false)}`;
}

export function text(data, input, unit) {
  const ferment = byId(data.fermentations, input.fermentation);
  return [
    recipeTitle(data, input, unit),
    summary(data, input, unit),
    ...rows(data, input).map((r) =>
      `${r.name} ${amountText(r.grams, unit, r.isYeast)} · ${percentText(r.percent, r.isYeast)}`),
    ferment.line,
  ].join("\n");
}

// Grams always, no grouping: the lines IngredientParser reads back. A row that
// rounds to nothing is left out rather than saved as "0 g water".
export function recipeLines(data, input) {
  return rows(data, input)
    .map((r) => ({ r, n: roundText(r.grams, r.isYeast ? 1 : 0) }))
    .filter(({ n }) => n !== "0")
    .map(({ r, n }) => `${n} g ${r.ingredient}`);
}

export function steps(data, input) {
  const ferment = byId(data.fermentations, input.fermentation);
  const s = data.steps;
  return [
    s.mix,
    s.knead,
    input.pieces === 1 ? s.divideOne : s.divide.replace("{n}", String(input.pieces)),
    ferment.step,
    s.bake,
  ];
}

export function suggestedPieceGrams(style, diameter) {
  return Number(roundText(style.gramsPerSquareInch * Math.PI * (diameter / 2) ** 2, 0));
}

export function expectFor(data, c) {
  const input = { ...c, pieceGrams: c.pieceGrams };
  return {
    totalGrams: Number(roundText(c.pieces * c.pieceGrams, 2)),
    summary: summary(data, input, c.unit),
    rows: rows(data, input).map((r) => ({
      name: r.name,
      amount: amountText(r.grams, c.unit, r.isYeast),
      percent: percentText(r.percent, r.isYeast),
    })),
    text: text(data, input, c.unit),
    recipe: {
      title: recipeTitle(data, input, c.unit),
      servings: c.pieces,
      totalWeightGrams: c.pieces * c.pieceGrams,
      lines: recipeLines(data, input),
      steps: steps(data, input),
    },
  };
}

function byId(list, id) {
  const found = list.find((x) => x.id === id);
  if (!found) throw new Error(`no entry with id ${JSON.stringify(id)}`);
  return found;
}
