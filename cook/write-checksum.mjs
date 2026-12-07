#!/usr/bin/env node
// Writes cook/web/cook-files.sha256: one "<sha256>  <name>" line per file in
// cook/web/ that LIFT web and Coach web copy (aisles.js, cook-mode.js,
// tags.js), sorted by name, leaving out the checksum file itself, *.test.mjs
// and anything whose name starts with ".". Both web apps copy those files and
// this list together into lift/cook/ and coach/cook/ and pin each copy to it.
// Usage: node cook/write-checksum.mjs
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

/** The names the manifest lists in `dir`, sorted. */
export function cookFiles(dir) {
  return readdirSync(dir)
    .filter((n) => !n.startsWith(".") && n !== "cook-files.sha256" && !n.endsWith(".test.mjs"))
    .filter((n) => statSync(join(dir, n)).isFile())
    .sort();
}

/** The manifest's text for `dir`. */
export function manifest(dir) {
  return cookFiles(dir)
    .map((n) => `${createHash("sha256").update(readFileSync(join(dir, n))).digest("hex")}  ${n}`)
    .join("\n") + "\n";
}

const self = fileURLToPath(import.meta.url);
if (process.argv[1] && resolve(process.argv[1]) === self) {
  const dir = join(dirname(self), "web");
  const out = manifest(dir);
  writeFileSync(join(dir, "cook-files.sha256"), out);
  console.log(`wrote ${out.trim().split("\n").length} lines`);
}
