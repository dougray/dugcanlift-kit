// Records after a workout (LIFT superproject spec 2026-12-02-train-from-alpha-progression-design.md,
// rule 3), written once as the reference every build is checked against
// through personal-bests-cases.json. LIFT web ports it into its own file.
import { grouped, roundText } from "./dough-reference.mjs";

const quarter = (w) => Math.sign(w) * Math.round(Math.abs(w) * 4) / 4;
const whole = (v) => Math.sign(v) * Math.round(Math.abs(v));
const read = (sets) => sets.filter((s) => !s.warmup && s.reps >= 1).map((s) => ({ weight: quarter(s.weight), reps: s.reps }));
const volume = (sets) => whole(sets.filter((s) => s.weight > 0).reduce((t, s) => t + s.weight * s.reps, 0));
const most = (sets, w) => Math.max(0, ...sets.filter((s) => s.weight === w).map((s) => s.reps));

export function results(lifts, unit) {
  const t = (v) => roundText(v, 2);
  const out = [];
  for (const lift of lifts) {
    const today = read(lift.today);
    const days = lift.earlierDays.map(read);
    const earlier = days.flat();
    if (!today.length || !days.length) continue;
    const lines = [];
    const top = Math.max(...today.map((s) => s.weight));
    const before = Math.max(...earlier.map((s) => s.weight), -Infinity);
    if (before > 0 && top > before) lines.push(`Heaviest: ${t(top)} ${unit} (was ${t(before)} ${unit})`);
    const shared = [...new Set(today.map((s) => s.weight))].filter((w) => earlier.some((s) => s.weight === w))
      .sort((a, b) => b - a);
    for (const w of shared) {
      const now = most(today, w), was = most(earlier, w);
      if (now > was) {
        lines.push(w === 0 ? `Most reps: ${now} (was ${was})` : `Most reps at ${t(w)} ${unit}: ${now} (was ${was})`);
        break;
      }
    }
    const v = volume(today), vBefore = Math.max(...days.map(volume));
    if (vBefore > 0 && v > vBefore) lines.push(`Most volume: ${grouped(String(v))} ${unit} (was ${grouped(String(vBefore))} ${unit})`);
    if (lines.length) out.push({ title: lift.title, lines });
  }
  return out;
}
