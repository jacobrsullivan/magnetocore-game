// SPDX-FileCopyrightText: 2026 Jacob Sullivan
// SPDX-License-Identifier: Apache-2.0
//
// Packs MagnetoCore's custom WebAssembly + WebGL2 export artifacts from `web/`
// into a SHA-256 framed Brotli-11 base64 bundle (`magnetocore_bundle.b64`)
// consumed by `export/vercel/build.mjs`.
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const ROOT = path.resolve(import.meta.dirname, "..");
const WEB_DIR = path.join(ROOT, "web");
const OUT_PATH = process.argv[2] || "/tmp/magnetocore_bundle.b64";

const FILES = [
  "index.html",
  "index.pck",
  "libmagnetoforce.web.template_release.wasm32.wasm",
  "index.png",
  "index.icon.png",
  "index.apple-touch-icon.png",
];

function sha256Hex(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex");
}

const header = [];
const chunks = [];
for (const name of FILES) {
  const buf = fs.readFileSync(path.join(WEB_DIR, name));
  header.push({ name, size: buf.length, sha256: sha256Hex(buf) });
  chunks.push(buf);
}

const hdrBuf = Buffer.from(JSON.stringify(header), "utf8");
const lenBuf = Buffer.alloc(4);
lenBuf.writeUInt32LE(hdrBuf.length, 0);
const framed = Buffer.concat([lenBuf, hdrBuf, ...chunks]);

const brBuf = zlib.brotliCompressSync(framed, {
  params: {
    [zlib.constants.BROTLI_PARAM_QUALITY]: 11,
  },
});

const bundleSha = sha256Hex(brBuf);
fs.writeFileSync(OUT_PATH, brBuf.toString("base64") + "\n", "utf8");
console.log(JSON.stringify({ outPath: OUT_PATH, brBytes: brBuf.length, sha256: bundleSha }, null, 2));
