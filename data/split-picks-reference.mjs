// Starter splits by days and equipment (LIFT superproject spec
// 2026-12-02-train-from-alpha-progression-design.md, rule 5), written once as
// the reference every build is checked against through split-picks-cases.json
// and data/splits.json. LIFT web ports it.

/** The strength splits, in the splits list's order, with needs derived from the routines. */
export function splits(file) {
  return (file.splits ?? []).map((s) => ({
    folder: s.folder,
    days: [s.days[0], s.days[1]],
    needs: [...new Set(file.routines.filter((r) => r.folder === s.folder)
      .flatMap((r) => r.exercises.map((e) => (e.equipment ?? "").toLowerCase()).filter((e) => e !== "")))].sort(),
  }));
}

export function fitting(list, days, notOwned) {
  const missing = new Set(notOwned.map((n) => n.toLowerCase()));
  return list.filter((s) => days >= s.days[0] && days <= s.days[1] && !s.needs.some((n) => missing.has(n)));
}
