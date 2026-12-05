// Effort as RPE or RIR (LIFT superproject spec 2026-12-02-train-from-alpha-progression-design.md,
// rule 4), written once as the reference every build is checked against
// through effort-cases.json. LIFT web and Coach web port it.
import { roundText } from "./dough-reference.mjs";

const inRange = (rpe) => rpe >= 0 && rpe <= 10;
const asRir = (rpe, scale) => scale === "rir" && inRange(rpe);

export const label = (scale) => (scale === "rir" ? "RIR" : "RPE");
export const text = (rpe, scale) => roundText(asRir(rpe, scale) ? 10 - rpe : rpe, 2);
export const inline = (rpe, scale) => (asRir(rpe, scale) ? `RIR ${text(rpe, scale)}` : `@${text(rpe, scale)}`);
export const labeled = (rpe, scale) => `${asRir(rpe, scale) ? "RIR" : "RPE"} ${text(rpe, scale)}`;

export function rpe(typed, scale) {
  if (!Number.isFinite(typed) || !inRange(typed)) return null;
  return scale === "rir" ? Number(roundText(10 - typed, 2)) : typed;
}
