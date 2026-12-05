#!/usr/bin/env node
// Writes ocr/ocr-files.sha256: one "<sha256>  <path>" line per file under ocr/
// (the preparation numbers and vectors, the shared pictures, web/), sorted by
// path, leaving out the checksum file itself, this writer, *.test.mjs, the web
// reader's dev-only package.json, package-lock.json and node_modules, and
// anything whose name starts with ".". The Kotlin kit copies the numbers,
// vectors and pictures, and LIFT web and Coach web copy web/; each pins its
// copies to these lines. Usage: node ocr/write-checksum.mjs
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const LEFT_OUT = new Set(["ocr-files.sha256", "write-checksum.mjs", "web/package.json", "web/package-lock.json"]);

/** Every file the manifest lists under `root`, as sorted "/"-separated paths. */
export function ocrFiles(root) {
  const files = [];
  const walk = (d) => {
    for (const n of readdirSync(d)) {
      if (n.startsWith(".") || n === "node_modules") continue;
      const p = join(d, n);
      if (statSync(p).isDirectory()) walk(p); else files.push(p);
    }
  };
  walk(root);
  return files.map((p) => relative(root, p).split(sep).join("/"))
    .filter((r) => !LEFT_OUT.has(r) && !r.endsWith(".test.mjs"))
    .sort();
}

/** The manifest's text for `root`. */
export function manifest(root) {
  return ocrFiles(root)
    .map((r) => `${createHash("sha256").update(readFileSync(join(root, r))).digest("hex")}  ${r}`)
    .join("\n") + "\n";
}

const self = fileURLToPath(import.meta.url);
if (process.argv[1] && resolve(process.argv[1]) === self) {
  const root = dirname(self);
  const out = manifest(root);
  writeFileSync(join(root, "ocr-files.sha256"), out);
  console.log(`wrote ${out.trim().split("\n").length} lines`);
}
