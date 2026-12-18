#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
"""Two-Sided Automated Bot UAT Certification Orchestrator (`tools/run_bot_uat.py`).

Executes:
  1. Full headless Two-Sided Bot UAT Matrix across Progressive Levels `L01..L05`
     (Positive `skirmisher` + `hoarder` solvability & feel runs + Negative capability-ablation
     anti-bypass proofs at 6x exact 60 Hz Jolt physics).
  2. Rendered Metal 4.0 keyframe capture pass (`--keyframes-only`) saving 1 PNG + VLM JSON
     evidence sidecar per level under `reports/uat/keyframes/uat_L01..L05.{png,json}`.
  3. Merges visual keyframe evidence into `reports/uat_certification_report.{md,json}`.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path


def find_godot_binary(explicit: str | None) -> str:
    if explicit:
        return explicit
    for candidate in ("/opt/homebrew/bin/godot", shutil.which("godot") or ""):
        if candidate and Path(candidate).exists():
            return candidate
    raise FileNotFoundError("Could not locate `godot` binary; pass --godot /path/to/godot")


def main() -> int:
    parser = argparse.ArgumentParser(description="MagnetoPlaytester Two-Sided Bot UAT Certifier")
    parser.add_argument("--godot", default=None, help="Path to Godot 4 binary")
    parser.add_argument("--skip-keyframes", action="store_true", help="Skip rendered Metal keyframe capture")
    args = parser.parse_args()

    project_dir = Path(__file__).resolve().parents[1]
    godot_bin = find_godot_binary(args.godot)
    reports_dir = project_dir / "reports"
    uat_dir = reports_dir / "uat"
    uat_dir.mkdir(parents=True, exist_ok=True)

    main_json = reports_dir / "uat_certification_report.json"
    main_md = reports_dir / "uat_certification_report.md"
    kf_json = uat_dir / "uat_keyframes_pass.json"
    kf_md = uat_dir / "uat_keyframes_pass.md"

    print(f"[BOT-UAT] Running headless Two-Sided Capability UAT Matrix in {project_dir}...", flush=True)
    t0 = time.monotonic()
    cmd_headless = [
        godot_bin,
        "--headless",
        "--path",
        str(project_dir),
        "res://scenes/ai_uat_certification.tscn",
        "--",
        f"--report-json={main_json}",
        f"--report-md={main_md}",
    ]
    proc = subprocess.run(cmd_headless, text=True, check=False, timeout=180)
    elapsed_h = time.monotonic() - t0
    if proc.returncode != 0 or not main_json.exists():
        sys.stderr.write(f"[BOT-UAT] Certification FAILED (rc={proc.returncode}, {elapsed_h:.1f}s)\n")
        return proc.returncode or 1

    payload = json.loads(main_json.read_text(encoding="utf-8"))

    if not args.skip_keyframes:
        print("[BOT-UAT] Capturing rendered Metal 4.0 UAT evidence keyframes for L01..L05...", flush=True)
        cmd_kf = [
            godot_bin,
            "--path",
            str(project_dir),
            "res://scenes/ai_uat_certification.tscn",
            "--",
            "--keyframes-only",
            f"--report-json={kf_json}",
            f"--report-md={kf_md}",
        ]
        proc_kf = subprocess.run(cmd_kf, capture_output=True, text=True, check=False, timeout=180)
        if proc_kf.returncode == 0 and kf_json.exists():
            kf_data = json.loads(kf_json.read_text(encoding="utf-8"))
            vis_kf = kf_data.get("visual_readability", {})
            payload["visual_readability"] = vis_kf
            main_json.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

            md_text = main_md.read_text(encoding="utf-8")
            md_text = md_text.replace(
                "| Keyframes `0`",
                f"| Keyframes `{vis_kf.get('keyframes_captured', 0)}`",
            )
            kfs = vis_kf.get("keyframes", [])
            if kfs:
                kf_lines = [
                    "",
                    "## 3. Rendered Metal 4.0 Level UAT Evidence Keyframes",
                    "",
                    "| Level Tag | Scene | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |",
                    "|---|---|---|---|---|---|",
                ]
                for kf in kfs:
                    cxy = kf.get("core_screen_xy", [0, 0])
                    kf_lines.append(
                        f"| `{kf['tag']}` | `{kf['scene']}` | "
                        f"`{kf['core_mass_kg']} kg` (`{kf['latched_count']}` latched) | "
                        f"`({cxy[0]}, {cxy[1]})` | `{kf['mean_luminance']:.3f}` / `{kf['contrast_std']:.3f}` | "
                        f"`{kf['png_path']}` |"
                    )
                md_text = md_text.rstrip() + "\n" + "\n".join(kf_lines) + "\n"
            main_md.write_text(md_text, encoding="utf-8")
            kf_json.unlink(missing_ok=True)
            kf_md.unlink(missing_ok=True)
            print(
                f"[BOT-UAT] Captured {vis_kf.get('keyframes_captured', 0)} level UAT keyframes "
                f"(WallOcc={vis_kf.get('wall_occlusion_pct', 0.0):.2f}%, OffFrame={vis_kf.get('off_frame_pct', 0.0):.2f}%)",
                flush=True,
            )
        else:
            sys.stderr.write(f"[BOT-UAT] Warning: keyframe capture exited rc={proc_kf.returncode}\n")

    print(
        f"[BOT-UAT] SUCCESS: {payload['levels_certified']}/{payload['levels_total']} progressive levels "
        f"CERTIFIED (Feel Score={payload['composite_feel_score']:.2f}/100.0, WallTime={elapsed_h:.1f}s)",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
