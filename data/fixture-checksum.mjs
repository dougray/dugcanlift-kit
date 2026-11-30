// The checksum half of every shared-fixture validator: read the file as bytes,
// compare it with the .sha256 beside it, and write that file only from a clean
// run. The other repos pin their copies to the same .sha256.
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { basename } from "node:path";

export function readFixture(curated) {
  const args = process.argv.slice(2);
  const path = args.find((a) => !a.startsWith("--")) ?? curated;
  const bytes = readFileSync(path);
  return { path, bytes, data: JSON.parse(bytes.toString("utf8")), writeChecksum: args.includes("--write-checksum") };
}

// Prints the errors and the verdict; returns the exit code.
export function checkAndReport({ path, bytes, errors, writeChecksum, curated }) {
  const checksumPath = path.replace(/\.json$/, ".sha256");
  const actual = createHash("sha256").update(bytes).digest("hex");
  // One read, no exists-check first: a check and a read are two looks at a file
  // that can change between them.
  let expected = null;
  try {
    expected = readFileSync(checksumPath, "utf8").trim();
  } catch (e) {
    if (e.code !== "ENOENT") throw e;
  }
  if (!writeChecksum) {
    if (expected === null) {
      if (curated) errors.push(`checksum: no ${basename(checksumPath)} beside the file (write one with --write-checksum)`);
    } else if (!/^[0-9a-f]{64}$/.test(expected)) {
      errors.push(`checksum: ${basename(checksumPath)} is not a sha256 (write it with --write-checksum, never by hand)`);
    } else if (expected !== actual) {
      errors.push(`checksum: ${basename(checksumPath)} is stale: it pins ${expected.slice(0, 12)}..., the file hashes to ${actual.slice(0, 12)}...`
        + " (re-run with --write-checksum, then copy both files to the other repos)");
    }
  }
  for (const e of errors) console.log(`ERROR    ${e}`);
  if (writeChecksum) {
    if (errors.length) console.log(`REFUSED to write ${basename(checksumPath)}: fix the ${errors.length} error(s) first`);
    else if (expected === actual) console.log(`${basename(checksumPath)} already matches ${actual.slice(0, 12)}...`);
    else {
      writeFileSync(checksumPath, actual + "\n");
      console.log(`wrote ${basename(checksumPath)}: ${actual}`);
      console.log(`copy ${basename(path)} and ${basename(checksumPath)} together into the other repos`);
    }
  }
  console.log(errors.length ? `FAILED: ${errors.length} error(s)` : "OK");
  return errors.length ? 1 : 0;
}
