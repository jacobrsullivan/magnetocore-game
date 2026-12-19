#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
#
# Exports MagnetoCore: Breach & Salvage to a Vercel-ready WebAssembly + WebGL2
# static bundle under `web/` (with COOP/COEP SharedArrayBuffer headers).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-/opt/homebrew/bin/godot}"

mkdir -p "$ROOT/web"
touch "$ROOT/web/.gdignore" "$ROOT/export/.gdignore" "$ROOT/reports/.gdignore"
cp "$ROOT/export/vercel.json" "$ROOT/web/vercel.json"

"$GODOT_BIN" --headless --path "$ROOT" --export-release "Web" "web/index.html"
rm -f "$ROOT/web/"*.import

echo "[export_web] Exported WebAssembly + WebGL2 bundle to $ROOT/web:"
ls -lh "$ROOT/web"
