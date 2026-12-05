// A planned day's totals, written once as the reference every build is checked
// against through plan-day-totals-cases.json. No app imports this. Spec: LIFT
// superproject docs/superpowers/specs/2026-11-30-plan-day-totals-design.md.
import { roundText } from "./dough-reference.mjs";

const FIGURES = ["calories", "proteinG", "carbsG", "fatG"];
const num = (v) => (typeof v === "number" && Number.isFinite(v) ? v : 0);

// Present, and not the all-zero "macros not set" shape. Fiber does not count.
export const hasNutrition = (m) => m != null && FIGURES.some((k) => num(m[k]) !== 0);

// A goal is no goal when it is missing or its calories are not above 0.
const usableGoal = (g) => (g != null && num(g.calories) > 0 ? g : null);

export function lines(meals, goal) {
  const covered = meals.filter(hasNutrition);
  if (!covered.length) return [];
  const sum = Object.fromEntries(FIGURES.map((k) => [k, covered.reduce((t, m) => t + num(m[k]), 0)]));
  const r = (v) => roundText(num(v), 0);
  const g = usableGoal(goal);
  const of = (k, unit) => (g ? `${r(sum[k])} of ${r(g[k])}${unit}` : `${r(sum[k])}${unit}`);
  let first = of("calories", " kcal");
  if (covered.length < meals.length) first += ` · from ${covered.length} of ${meals.length} meals`;
  return [first, `Protein ${of("proteinG", " g")} · Carbs ${of("carbsG", " g")} · Fat ${of("fatG", " g")}`];
}
