// The aisle rule the validator checks data/aisles-cases.json against. It holds
// no table of its own: it runs cook/web/aisles.js -- the very file LIFT web and
// Coach web copy -- in a node:vm context and hands back its functions, so the
// web copy and the reference cannot be two different things.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const source = join(dirname(fileURLToPath(import.meta.url)), "..", "cook", "web", "aisles.js");
const window = {};
vm.runInNewContext(readFileSync(source, "utf8"), { window }, { filename: source });

export const LiftAisles = window.LiftAisles;
/** The aisle id for a parsed item name and, when given, its parsed unit. */
export const aisleFor = (name, unit) => window.LiftAisles.aisleFor(name, unit);
