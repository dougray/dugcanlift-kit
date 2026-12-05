// The quality bar (plan 1, call 2): the shared pictures, prepared by
// photo-text.js's own prepare(), read by the vendored tesseract.js-core with
// the vendored English data, must reach 0.90 word accuracy. No npm package:
// the vendored core is an Emscripten module that runs in Node as it is, and
// the pictures are read and written as PNG with Node's own zlib.
//
// What this cannot check is the browser's half: createImageBitmap turning an
// EXIF-rotated photo upright, and the worker loading from the app's folder.
// Those are each web app's browser proof.
// Run: node --test ocr/web/*.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";
import { crc32, deflateSync, gunzipSync, inflateSync } from "node:zlib";

const here = dirname(fileURLToPath(import.meta.url));
const fixtures = join(here, "..", "fixtures");
const window = {};
vm.runInNewContext(readFileSync(join(here, "photo-text.js"), "utf8"), { window, Uint8ClampedArray, Promise });
const P = window.LiftPhotoText;
const require = createRequire(import.meta.url);
const ENG = gunzipSync(readFileSync(join(here, "eng.traineddata.gz")));

// MARK: - PNG, 8-bit, not interlaced: enough for the fixtures and the strips.

function decodePng(bytes) {
  let pos = 8;
  let width = 0, height = 0, type = 0;
  const idat = [];
  while (pos < bytes.length) {
    const length = bytes.readUInt32BE(pos);
    const kind = bytes.toString("latin1", pos + 4, pos + 8);
    const data = bytes.subarray(pos + 8, pos + 8 + length);
    if (kind === "IHDR") {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      assert.equal(data[8], 8, "8-bit only");
      type = data[9];
      assert.equal(data[12], 0, "not interlaced");
    } else if (kind === "IDAT") idat.push(data);
    pos += 12 + length;
  }
  const channels = { 0: 1, 2: 3, 4: 2, 6: 4 }[type];
  const raw = inflateSync(Buffer.concat(idat));
  const stride = width * channels;
  const pixels = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? pixels[y * stride + x - channels] : 0;
      const b = y > 0 ? pixels[(y - 1) * stride + x] : 0;
      const c = x >= channels && y > 0 ? pixels[(y - 1) * stride + x - channels] : 0;
      const p = a + b - c;
      const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
      const predictor = [0, a, b, (a + b) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? b : c][filter];
      pixels[y * stride + x] = (line[x] + predictor) & 255;
    }
  }
  const rgba = new Uint8ClampedArray(width * height * 4);
  for (let i = 0; i < width * height; i++) {
    const s = pixels.subarray(i * channels, (i + 1) * channels);
    const [r, g, b] = channels >= 3 ? [s[0], s[1], s[2]] : [s[0], s[0], s[0]];
    rgba.set([r, g, b, 255], i * 4);
  }
  return { width, height, data: rgba };
}

function encodeGrayPng({ width, height, data }) {
  const chunk = (kind, body) => {
    const head = Buffer.alloc(8);
    head.writeUInt32BE(body.length, 0);
    head.write(kind, 4, "latin1");
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), body])) >>> 0, 0);
    return Buffer.concat([head, body, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr.set([8, 0, 0, 0, 0], 8);
  const raw = Buffer.alloc((width + 1) * height);
  for (let y = 0; y < height; y++) raw.set(data.subarray(y * width, (y + 1) * width), y * (width + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr),
    chunk("IDAT", deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

// MARK: - The reader, as the worker drives it: LSTM only, automatic layout.

async function reader(coreFile) {
  const core = await require(join(here, coreFile))({ print: () => {}, printErr: () => {} });
  core.FS.writeFile("/eng.traineddata", ENG);
  const api = new core.TessBaseAPI();
  assert.equal(api.Init(null, "eng", 1), 0, "Init");
  api.SetVariable("tessedit_pageseg_mode", "3");
  return (strip) => {
    core.FS.writeFile("/input", encodeGrayPng(strip));
    assert.equal(api.SetImageFile(1, 0), 0, "SetImageFile");
    api.Recognize(null);
    // Tesseract's text: paragraphs a blank line apart, which are the blocks.
    return api.GetUTF8Text().split(/\n\s*\n/).map((b) => b.split("\n"));
  };
}

const SIMD = new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 5, 1, 96, 0, 1, 123, 3, 2, 1, 0, 10, 10, 1, 8, 0, 65, 0,
  253, 15, 253, 98, 11]);
const readSimd = await reader(WebAssembly.validate(SIMD) ? "tesseract-core-simd-lstm.wasm.js"
  : "tesseract-core-lstm.wasm.js");

function score(read, picture, referenceFile) {
  const strips = P.prepare(decodePng(readFileSync(join(fixtures, picture))));
  const text = P.join([P.joinStrips(strips.map(read))]);
  return P.wordAccuracy(readFileSync(join(fixtures, referenceFile), "utf8"), text);
}

for (const picture of ["light.png", "dark.png", "page.png"]) {
  test(`${picture} reads at 0.90 or better`, () => {
    const s = score(readSimd, picture, "recipe.txt");
    assert.ok(s >= 0.9, `${picture}: ${s.toFixed(3)}`);
  });
}

test("aTallScreenshotIsReadInStrips", () => {
  const strips = P.prepare(decodePng(readFileSync(join(fixtures, "tall.png"))));
  assert.equal(strips.length, 3);
  const s = score(readSimd, "tall.png", "tall.txt");
  assert.ok(s >= 0.9, `tall.png: ${s.toFixed(3)}`);
});

test("every vendored core reads, where this Node can run it", async (t) => {
  for (const core of ["tesseract-core-lstm.wasm.js", "tesseract-core-simd-lstm.wasm.js",
    "tesseract-core-relaxedsimd-lstm.wasm.js"]) {
    await t.test(core, async (st) => {
      let read;
      try {
        read = await reader(core);
      } catch (e) {
        if (core.includes("relaxedsimd")) return st.skip(`relaxed SIMD is not available here: ${e.message}`);
        throw e;
      }
      const s = score(read, "light.png", "recipe.txt");
      assert.ok(s >= 0.9, `${core}: ${s.toFixed(3)}`);
    });
  }
});
