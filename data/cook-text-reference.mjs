// The plain-text forms of a recipe and of a shopping list, written once as the
// reference every build is checked against through recipe-text-cases.json and
// shopping-text-cases.json. No app imports this. Spec: LIFT superproject,
// docs/superpowers/specs/2026-11-13-dough-and-shopping-list-design.md
// section 1.5.
import { roundText } from "./dough-reference.mjs";

export const COUNT_UNIT = "\u0000count";

// CookFormat.trimmed for the values a fixture holds: "4", "2.5".
const trimmed = (v) => String(v);
export const servingsLabel = (v) => (v === 1 ? "1 serving" : `${trimmed(v)} servings`);

// ShoppingAmountFormat: two decimals, half-up on the shortest decimal string,
// trailing zeros dropped, a count printed bare, units sorted, " + " between.
export const amountsLabel = (amounts) => Object.keys(amounts).sort()
  .map((unit) => (unit === COUNT_UNIT ? roundText(amounts[unit], 2) : `${roundText(amounts[unit], 2)} ${unit}`))
  .join(" + ");

const macrosSet = (m) => m && [m.calories, m.proteinG, m.carbsG, m.fatG].some((v) => v !== 0);

export function recipeText({ title, servings, ingredients, steps, perServing }) {
  const out = [title, servingsLabel(servings)];
  if (ingredients.length) out.push("", "Ingredients", ...ingredients.map((i) => `- ${i}`));
  if (steps.length) out.push("", "Steps", ...steps.map((s, i) => `${i + 1}. ${s}`));
  if (macrosSet(perServing)) {
    const n = (v) => roundText(v, 0);
    out.push("", `Per serving: ${n(perServing.calories)} kcal, ${n(perServing.proteinG)} g protein, `
      + `${n(perServing.carbsG)} g carbs, ${n(perServing.fatG)} g fat`);
  }
  return out.join("\n");
}

export function shoppingText({ sections, grouped }) {
  const out = ["Shopping list"];
  const indent = grouped ? "  " : "";
  for (const section of sections) {
    if (!section.lines.length) continue;
    if (grouped) out.push(section.aisle);
    for (const line of section.lines) {
      // Unparsed text that only repeats the line's own name is not printed
      // again: a line that never parsed is named by its raw text, and
      // "salt to taste, salt to taste" says nothing twice.
      const same = (t) => t.trim().toLowerCase() === line.name.trim().toLowerCase();
      const parts = [Object.keys(line.amounts).length ? amountsLabel(line.amounts) : null,
        ...line.unparsed.filter((u) => !same(u))]
        .filter((p) => p !== null).join(" + ");
      out.push(`${indent}[${line.checked ? "x" : " "}] ${line.name}${parts ? `, ${parts}` : ""}`);
      if (line.note) out.push(`${indent}    note: ${line.note}`);
    }
  }
  return out.join("\n");
}
