// Lighter weeks (LIFT superproject spec 2026-12-02-train-from-alpha-progression-design.md,
// rule 2), written once as the reference every build is checked against
// through deload-cases.json. LIFT web ports it into its own file.
import { roundText } from "./dough-reference.mjs";

export const LENGTH_DAYS = 7, SNOOZE_DAYS = 14, GAP_DAYS = 28, STALL_SESSIONS = 3;
const ELIGIBLE_SESSIONS = 4, RECENT_DAYS = 14;

/** Whole days from a to b, day keys read as UTC dates (no daylight saving). */
export const daysBetween = (a, b) => Math.round((Date.parse(b + "T00:00:00Z") - Date.parse(a + "T00:00:00Z")) / 86400000);

/** Hundredths, half away from zero. */
const hundredths = (v) => Math.sign(v) * Math.round(Math.abs(v) * 100);

function names(list) {
  if (list.length <= 2) return list.join(" and ");
  if (list.length === 3) return `${list[0]}, ${list[1]} and ${list[2]}`;
  return `${list[0]}, ${list[1]} and ${list.length - 2} more`;
}

export function suggestion(lifts, today, lastDeloadEnd, snoozedUntil) {
  if (snoozedUntil != null && today < snoozedUntil) return null;
  if (lastDeloadEnd != null && daysBetween(lastDeloadEnd, today) < GAP_DAYS) return null;
  const eligible = lifts.filter((l) => l.sessions.length >= ELIGIBLE_SESSIONS
    && l.sessions.some((s) => { const d = daysBetween(s.dayKey, today); return d >= 0 && d < RECENT_DAYS; }));
  const stalled = eligible.filter((l) => {
    const best = (list) => Math.max(...list.map((s) => s.bestE1RM));
    return hundredths(best(l.sessions.slice(0, STALL_SESSIONS))) <= hundredths(best(l.sessions.slice(STALL_SESSIONS)));
  }).map((l) => l.name);
  if (stalled.length < 2 || stalled.length * 2 < eligible.length) return null;
  return {
    stalled,
    lines: [`${names(stalled)} haven't beaten their best in ${STALL_SESSIONS} sessions.`,
      `A lighter week is about 10% less weight and half the sets, for ${LENGTH_DAYS} days.`],
  };
}

export function weight(top, step) {
  if (!(top > 0) || !(step > 0)) return null;
  const w = Math.floor((top * 9) / 10 / step) * step;
  return w > 0 && w < top ? w : null;
}

export const sets = (straight) => Math.ceil(straight / 2);

export function line(weight, from, sets, reps, unit) {
  const t = (v) => roundText(v, 2);
  return `Lighter week: ${t(weight)} ${unit}, ${sets} ${sets === 1 ? "set" : "sets"} of ${reps}. About 10% under ${t(from)} ${unit}.`;
}
