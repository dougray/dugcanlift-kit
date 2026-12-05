// Fill my week's search and summary, as the validator checks
// data/fill-week-cases.json against them. It holds no rule of its own: it runs
// cook/web/tags.js and cook/web/fill-week.js -- the very files LIFT web and
// Coach web copy -- in one node:vm context and hands back their functions, so
// the web copy and the reference cannot be two different things.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const web = join(dirname(fileURLToPath(import.meta.url)), "..", "cook", "web");
const window = {};
const context = vm.createContext({ window });
for (const name of ["tags.js", "fill-week.js"]) {
  const source = join(web, name);
  vm.runInContext(readFileSync(source, "utf8"), context, { filename: source });
}

export const LiftFillWeek = window.LiftFillWeek;

// A fixture figure may be "NaN", "Infinity" or "-Infinity", which JSON cannot hold.
const number = (v) => (typeof v === "string" ? Number(v) : v);
export const figures = (f) => (f == null ? f
  : { calories: number(f.calories), proteinG: number(f.proteinG), carbsG: number(f.carbsG), fatG: number(f.fatG) });

/** A fixture case's input, as the web file takes it. Plain data back, out of the vm's realm. */
export function run(c) {
  const result = window.LiftFillWeek.suggest({
    today: c.today,
    days: c.days,
    slots: c.slots,
    goal: figures(c.goal),
    chip: c.chip,
    recipes: c.recipes.map((r) => ({ ...r, perServing: figures(r.perServing) })),
    planned: c.planned.map((p) => ({ ...p, figures: figures(p.figures) })),
  });
  const summary = window.LiftFillWeek.summary(result);
  return JSON.parse(JSON.stringify({ result, summary }));
}
