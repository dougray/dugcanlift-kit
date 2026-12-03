// The warm-up ramp (LIFT superproject spec 2026-12-02-train-from-alpha-progression-design.md,
// rule 1), written once as the reference every build is checked against
// through warmup-cases.json. LIFT web ports it into its own file.
import { roundText } from "./dough-reference.mjs";

const PERCENTS = [[4, 5], [6, 3], [8, 2]]; // tenths of W, reps

/** The heaviest load at or under x that a fixture gym can make, or 0. */
export function roundDownFor(gym) {
  if (gym.step != null) return (x) => Math.max(0, Math.floor(x / gym.step) * gym.step);
  if (gym.dumbbells != null) return (x) => gym.dumbbells.filter((d) => d <= x).reduce((a, b) => Math.max(a, b), 0);
  // Plates: every per-side sum the pairs can make, in hundredths, then the
  // heaviest bar + 2 x side at or under x. A test-only stand-in for each app's
  // PlateMath, which the apps cross-check against these cases.
  const unit = (v) => Math.round(v * 100);
  return (x) => {
    const room = Math.floor((unit(x) - unit(gym.bar)) / 2);
    if (room < 0) return 0;
    let reach = new Set([0]);
    for (const p of gym.plates) {
      const next = new Set(reach);
      for (const s of reach) for (let n = 1; n <= p.pairs; n++) {
        const t = s + n * unit(p.weight);
        if (t <= room) next.add(t);
      }
      reach = next;
    }
    return (unit(gym.bar) + 2 * Math.max(...reach)) / 100;
  };
}

/** The ramp: [{weight, reps}]. barWeight null for a lift with no bar. */
export function sets(working, barWeight, roundDown) {
  if (!(working > 0)) return [];
  const out = [];
  if (barWeight != null) {
    if (working <= barWeight) return [];
    out.push({ weight: barWeight, reps: 10 });
  }
  for (const [tenths, reps] of PERCENTS) {
    const weight = roundDown((working * tenths) / 10);
    const last = out.length ? out[out.length - 1].weight : 0;
    if (weight > 0 && weight > last && weight < working) out.push({ weight, reps });
  }
  return out;
}

export const text = (v) => roundText(v, 2);

export function line(steps, working, unit) {
  if (!steps.length) return null;
  return `Warmups for ${text(working)} ${unit}: ` + steps.map((s) => `${text(s.weight)} x ${s.reps}`).join(" · ");
}
