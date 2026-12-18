#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
"""Closed-Loop AI Playtest Parameter Sweeper & Visual Critic Orchestrator (Phase 2).

Evaluates candidate physics, prefab, and level-geometry tuning profiles across the
6-episode MagnetoPlaytester multi-persona + verb-ablation suite, captures rendered
3D Metal keyframes + VLM metadata sidecars on the winning candidate, and emits
comparative Before-vs-After reports (`reports/phase2_optimization_report.md` & `.json`).
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any


CANDIDATES: list[dict[str, Any]] = [
    {
        "candidate_id": "cand_00_legacy_phase1",
        "description": "Pre-Phase-2 legacy parameters and level geometry (regression baseline)",
        "field_overrides": {
            "com_trim_assist": 0.65,
        },
        "prefab_overrides": {
            "ferro_armor": {"break_force_scale": 2.5},
            "rail_dart": {"break_force_scale": 1.0},
            "dipole_lance": {"break_force_scale": 1.8},
            "reactor_seed": {"break_force_scale": 3.0},
            "turret_slug": {"break_force_scale": 1.2},
        },
        "adapter_tuning": {
            "lateral_traction_k": 0.0,
            "relatch_cooldown_s": 0.0,
            "mine_stealth_dwell_s": 0.0,
            "mine_trigger_radius_m": 1.05,
            "ramp_funnel_width_m": 2.40,
            "doorway_aperture_shift_m": 0.0,
            "camera_low_backwall": False,
        },
    },
    {
        "candidate_id": "cand_01_falsified_sticky_darts",
        "description": "Falsified hypothesis: raising RailDart break_force_scale (1.0->1.45) degrades Polarity Railgun projectile detachment",
        "field_overrides": {},
        "prefab_overrides": {
            "rail_dart": {"break_force_scale": 1.45},
            "ferro_armor": {"break_force_scale": 3.0},
        },
        "adapter_tuning": {
            "lateral_traction_k": 0.0,
            "relatch_cooldown_s": 0.0,
            "mine_stealth_dwell_s": 0.0,
            "mine_trigger_radius_m": 1.05,
            "ramp_funnel_width_m": 2.40,
            "doorway_aperture_shift_m": 0.0,
            "camera_low_backwall": False,
        },
    },
    {
        "candidate_id": "cand_02_geometry_without_traction",
        "description": "Widened funnels + 0.40s stealth dwell without lateral traction or E-2 re-latch refractory cooldown",
        "field_overrides": {},
        "prefab_overrides": {
            "ferro_armor": {"break_force_scale": 2.75},
            "rail_dart": {"break_force_scale": 1.0},
        },
        "adapter_tuning": {
            "lateral_traction_k": 0.0,
            "relatch_cooldown_s": 0.0,
        },
    },
    {
        "candidate_id": "cand_03_shipped_optimal",
        "description": "Shipped Optimal: lateral traction (5.4) + 0.80s E-2 relatch cooldown + flush 3D ramps/bevel + 5.5m funnels + 0.40s stealth dwell",
        "field_overrides": {},
        "prefab_overrides": {},
        "adapter_tuning": {},
    },
]


def find_godot_binary(explicit: str | None) -> str:
    if explicit:
        return explicit
    for candidate in ("/opt/homebrew/bin/godot", shutil.which("godot") or ""):
        if candidate and Path(candidate).exists():
            return candidate
    raise FileNotFoundError("Could not locate `godot` binary; pass --godot /path/to/godot")


def run_candidate(
    godot_bin: str,
    project_dir: Path,
    cand: dict[str, Any],
    cand_dir: Path,
    rendered_keyframes: bool = False,
) -> dict[str, Any]:
    cid = cand["candidate_id"]
    suffix = "_keyframes_report" if rendered_keyframes else "_report"
    cand_json = cand_dir / f"{cid}.json"
    out_json = cand_dir / f"{cid}{suffix}.json"
    out_md = cand_dir / f"{cid}{suffix}.md"
    cand_json.write_text(json.dumps(cand, indent=2) + "\n", encoding="utf-8")

    cmd = [godot_bin]
    if not rendered_keyframes:
        cmd.append("--headless")
    cmd.extend([
        "--path",
        str(project_dir),
        "res://scenes/ai_playtest_suite.tscn",
        "--",
        f"--candidate={cand_json}",
        f"--report-json={out_json}",
        f"--report-md={out_md}",
    ])
    if rendered_keyframes:
        cmd.append("--keyframes-only")

    t0 = time.monotonic()
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
    elapsed = time.monotonic() - t0
    if not out_json.exists():
        sys.stderr.write(f"[OPTIMIZER] Candidate {cid} failed (rc={proc.returncode}):\n{proc.stdout}\n{proc.stderr}\n")
        raise RuntimeError(f"Playtest run failed for {cid}")

    report = json.loads(out_json.read_text(encoding="utf-8"))
    report["wall_seconds"] = round(elapsed, 2)
    report["description"] = cand.get("description", "")
    return report


def build_comparison_markdown(
    results: list[dict[str, Any]],
    winner: dict[str, Any],
    keyframe_vis: dict[str, Any],
) -> str:
    baseline = results[0]
    base_sc = baseline["score_card"]
    win_sc = winner["score_card"]

    base_chatter = int(base_sc["total_unintended_chatter"])
    win_chatter = int(win_sc["total_unintended_chatter"])
    chatter_delta_pct = (
        round(((win_chatter - base_chatter) / max(1, base_chatter)) * 100.0, 1)
    )

    base_stalls = float(base_sc["total_stall_seconds"])
    win_stalls = float(win_sc["total_stall_seconds"])
    stall_delta_pct = (
        round(((win_stalls - base_stalls) / max(0.01, base_stalls)) * 100.0, 1)
    )

    lines = [
        "# MagnetoPlaytester Phase 2 — Closed-Loop Optimization & Visual Critique Report",
        "",
        "## 1. Candidate Leaderboard (Ranked by Composite Playability Score `0..100`)",
        "",
        "| Rank | Candidate ID | Score (`/100`) | Completion | Verb Enforce | Latch Stability | Unintended Chatter | Spatial Stalls | Stealth Bypass | Solver p95 |",
        "|---|---|---|---|---|---|---|---|---|---|",
    ]

    ranked = sorted(
        results,
        key=lambda r: float(r["score_card"]["composite_score"]),
        reverse=True,
    )
    for idx, r in enumerate(ranked, start=1):
        sc = r["score_card"]
        eg = r["engine_guardrails"]
        lines.append(
            f"| **{idx}** | `{r['candidate_id']}` | **`{sc['composite_score']:.2f}`** | "
            f"`{sc['completion_pts']:.1f}/40` | `{sc['verb_enforcement_pts']:.1f}/15` | "
            f"`{sc['latch_stability_pts']:.1f}/15` | `{sc['total_unintended_chatter']}` | "
            f"`{sc['total_stall_seconds']:.2f}s` | "
            f"`{'YES (BUG)' if sc['stealth_bypass_detected'] else 'NO (CLEAN)'}` | "
            f"`{eg['total_field_p95_ms']:.3f} ms` |"
        )

    lines.extend([
        "",
        "## 2. Winning Profile vs. Untuned Baseline (`Before -> After`)",
        "",
        f"- **Winning Candidate:** `{winner['candidate_id']}` — *{winner.get('description', '')}*",
        f"- **Composite Playability Score:** `{base_sc['composite_score']:.2f}` -> **`{win_sc['composite_score']:.2f}`** (`+{win_sc['composite_score'] - base_sc['composite_score']:.2f} pts`)",
        f"- **R-4 Stealth Puzzle Bypass:** `{'DETECTED (FAIL)' if base_sc['stealth_bypass_detected'] else 'CLEAN'}` -> **`{'DETECTED' if win_sc['stealth_bypass_detected'] else 'ELIMINATED (PASS)'}`**",
        f"- **E-2 Unintended Latch-Chatter (`< 0.85 s` shears):** `{base_chatter}` -> **`{win_chatter}`** (`{chatter_delta_pct:+.1f}%`)",
        f"- **3D Spatial Stall Duration:** `{base_stalls:.2f} s` -> **`{win_stalls:.2f} s`** (`{stall_delta_pct:+.1f}%`)",
        f"- **R-2 Heavy-Clump Mean Heading Drift:** `{baseline['r2_steering_feel']['heavy_clump_mean_drift_deg']:.1f} deg` -> **`{winner['r2_steering_feel']['heavy_clump_mean_drift_deg']:.1f} deg`**",
        "",
        "## 3. Rendered Keyframe & 3D Camera Readability Audit (`VisualCritic`)",
        "",
        f"- **Camera-to-Core Static Wall Occlusion:** `{keyframe_vis.get('wall_occlusion_pct', 0.0):.2f}%` (Target `< 8.0%`)",
        f"- **Dipole Gimbal Clump Occlusion (`>= 3/4` ring points):** `{keyframe_vis.get('gimbal_clump_occlusion_pct', 0.0):.2f}%`",
        f"- **Off-Frame Core Samples:** `{keyframe_vis.get('off_frame_pct', 0.0):.2f}%` (Target `< 5.0%`)",
        f"- **Rendered Metal Keyframes Captured:** `{keyframe_vis.get('keyframes_captured', 0)}`",
        "",
    ])

    kfs = keyframe_vis.get("keyframes", [])
    if kfs:
        lines.extend([
            "| Keyframe Tag | Scene & Persona | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |",
            "|---|---|---|---|---|---|",
        ])
        for kf in kfs:
            cxy = kf.get("core_screen_xy", [0, 0])
            lines.append(
                f"| `{kf['tag']}` | `{kf['scene']}` (`{kf['persona']}`) | "
                f"`{kf['core_mass_kg']} kg` (`{kf['latched_count']}` latched) | "
                f"`({cxy[0]}, {cxy[1]})` | `{kf['mean_luminance']:.3f}` / `{kf['contrast_std']:.3f}` | "
                f"`{kf['png_path']}` |"
            )

    lines.append("")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="MagnetoPlaytester Phase 2 Closed-Loop Optimizer")
    parser.add_argument("--godot", default=None, help="Path to Godot 4 binary")
    parser.add_argument("--skip-keyframes", action="store_true", help="Skip rendered Metal keyframe capture pass")
    args = parser.parse_args()

    project_dir = Path(__file__).resolve().parents[1]
    godot_bin = find_godot_binary(args.godot)
    reports_dir = project_dir / "reports"
    cand_dir = reports_dir / "candidates"
    cand_dir.mkdir(parents=True, exist_ok=True)

    print(f"[OPTIMIZER] Running {len(CANDIDATES)}-candidate closed-loop sweep in {project_dir}...")
    results: list[dict[str, Any]] = []
    for cand in CANDIDATES:
        cid = cand["candidate_id"]
        r = run_candidate(godot_bin, project_dir, cand, cand_dir, rendered_keyframes=False)
        sc = r["score_card"]
        print(
            f"[OPTIMIZER]   {cid:<32} -> Score={sc['composite_score']:6.2f}/100 | "
            f"Chatter={sc['total_unintended_chatter']:2d} | Stalls={sc['total_stall_seconds']:4.2f}s | "
            f"StealthBypass={sc['stealth_bypass_detected']} ({r['wall_seconds']:.1f}s)"
        )
        results.append(r)

    winner_idx = max(range(len(results)), key=lambda i: float(results[i]["score_card"]["composite_score"]))
    winner_report = results[winner_idx]
    winner_cand = CANDIDATES[winner_idx]
    print(f"[OPTIMIZER] Winner: {winner_cand['candidate_id']} ({winner_report['score_card']['composite_score']:.2f}/100)")

    keyframe_vis = winner_report.get("visual_readability", {})
    if not args.skip_keyframes:
        print(f"[OPTIMIZER] Capturing rendered Metal 4.0 keyframes on winning profile ({winner_cand['candidate_id']})...")
        kf_report = run_candidate(godot_bin, project_dir, winner_cand, cand_dir, rendered_keyframes=True)
        keyframe_vis = kf_report.get("visual_readability", keyframe_vis)
        print(
            f"[OPTIMIZER]   Captured {keyframe_vis.get('keyframes_captured', 0)} PNG keyframes | "
            f"WallOcc={keyframe_vis.get('wall_occlusion_pct', 0.0):.2f}% | "
            f"OffFrame={keyframe_vis.get('off_frame_pct', 0.0):.2f}%"
        )

    summary_payload = {
        "winner_id": winner_cand["candidate_id"],
        "winner_config": winner_cand,
        "baseline_score": results[0]["score_card"]["composite_score"],
        "winner_score": winner_report["score_card"]["composite_score"],
        "visual_readability": keyframe_vis,
        "candidates": [
            {
                "candidate_id": r["candidate_id"],
                "description": r.get("description", ""),
                "score_card": r["score_card"],
                "r2_steering_feel": r["r2_steering_feel"],
                "engine_guardrails": r["engine_guardrails"],
            }
            for r in results
        ],
    }

    opt_json = reports_dir / "phase2_optimization_report.json"
    opt_md = reports_dir / "phase2_optimization_report.md"
    opt_json.write_text(json.dumps(summary_payload, indent=2) + "\n", encoding="utf-8")
    opt_md.write_text(build_comparison_markdown(results, winner_report, keyframe_vis), encoding="utf-8")
    print(f"[OPTIMIZER] Wrote {opt_md} and {opt_json}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
