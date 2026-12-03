// A duplicate's name, as the validator checks data/copy-name-cases.json against
// it. It holds no rule of its own: it runs cook/web/copy-name.js -- the very
// file LIFT web and Coach web copy -- in a node:vm context and hands back its
// function, so the web copy and the reference cannot be two different things.
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const source = join(dirname(fileURLToPath(import.meta.url)), "..", "cook", "web", "copy-name.js");
const window = {};
vm.runInNewContext(readFileSync(source, "utf8"), { window }, { filename: source });

export const LiftCopyName = window.LiftCopyName;
/** The copy name for `name` among `existing` names of the same kind. */
export const next = (name, existing) => window.LiftCopyName.next(name, existing);
