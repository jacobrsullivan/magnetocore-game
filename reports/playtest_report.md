# MagnetoPlaytester — Automated AI Playtest & Game-Enhancement Report

- **Candidate Profile:** `baseline`   |   **Composite Playability Score:** **`90.11 / 100.0`**
- **Sub-Scores:** Completion `40.0/40` | Verb Enforcement `15.0/15` | Latch Stability `7.6/15` | Steering `10.0/10` | Flow `7.5/10` | Visual+Budget `10.0/10`
- **Camera & Visual Readability:** Wall Occlusion `0.00%` | Gimbal Clump Occlusion `0.00%` | Off-Frame `0.00%` | Keyframes `0`

## 1. Engine Envelope & Mobile Budget Guardrails (`PR-5` / `PR-8`)

| Metric | Measured | Target / Bound | Status |
|---|---|---|---|
| `MagnetoField` Eval + Apply (p95) | `0.073 ms` (`24.0 us` + `49.0 us`) | `<= 1.000 ms` | `PASS` |
| Peak Active Magnetic Bodies | `29` | `<= 64` | `PASS` |
| Peak Near-Field Clamp Activation | `72.7%` | Bounded safety net | `INFO` |
| Non-Finite (`NaN`/`Inf`) or OOB Poses | `0` | `0` | `PASS` |

## 2. Multi-Persona & Verb-Ablation Episode Summary

| Scene | Persona | Ablation | Time | Objectives | Peak Clump | Latches / Breaks | Chatter | Stalls | Mine Hits |
|---|---|---|---|---|---|---|---|---|---|
| `VaultSlice` | `skirmisher` | `none` | `2.5s` | `7 / 7` | `37.0 kg` | `17 / 12` | `2` | `0.0s` | `0` |
| `VaultSlice` | `hoarder` | `none` | `4.2s` | `7 / 7` | `41.8 kg` | `19 / 18` | `6` | `0.0s` | `0` |
| `VaultSlice` | `novice` | `none` | `10.0s` | `4 / 7` | `37.0 kg` | `25 / 21` | `5` | `0.8s` | `1` |
| `VaultSlice` | `skirmisher` | `no_stealth` | `9.0s` | `4 / 7` | `35.5 kg` | `15 / 9` | `3` | `0.0s` | `10` |
| `MultiRoomFacility` | `skirmisher` | `none` | `5.2s` | `11 / 11` | `53.5 kg` | `34 / 20` | `4` | `0.0s` | `0` |
| `MultiRoomFacility` | `hoarder` | `none` | `7.0s` | `11 / 11` | `62.5 kg` | `30 / 14` | `4` | `0.1s` | `0` |

## 3. `R-2` Clump Steering & CoM Drift Diagnostics

- **Light Chassis (`< 28 kg`) Mean Heading Drift:** `15.8 deg`
- **Heavy Siege Clump (`>= 31 kg`) Mean / p95 Heading Drift:** `12.4 deg` / `54.1 deg`
- **Peak Compound Center-of-Mass Offset (`|com_local|`):** `1.643 m`

## 4. 3D Spatial Stall, Doorway-Jam & Ramp Hotspots

| Scene | Nearest Collider | 3D Coordinates `(x, y, z)` | Stall Duration | Avg Clump Mass |
|---|---|---|---|---|
| `VaultSlice` | `open_floor` | `[-1.5, 0.0, 0.0]` | `0.80 s` | `36.7 kg` |

## 5. Actionable Game-Enhancement Recommendations

- **[INFO] `REC-R2-HEALTHY` (R-2 Clump Steering & CoM Drift)**
  - *Evidence:* Steering drift remained well-controlled across mass tiers (light 15.8 deg vs heavy 12.4 deg, p95 54.1 deg, peak CoM 1.64 m).
  - *Recommended Enhancement:* Keep `com_trim_assist = 0.65` as baseline; Workshop Gyro Trim upgrades (0.78 -> 0.96) provide meaningful progression.
- **[MEDIUM] `REC-E2-CHATTER-RAIL_DART` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `rail_dart` sheared off unintentionally 14 time(s) within <0.85s of latching (peak J=160.1 N*s near [1.4, -2.4, -28.8]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `rail_dart.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [1.4, -2.4, -28.8].
- **[MEDIUM] `REC-3D-STALL-OPEN_FLOOR` (3D Spatial Stall & Geometry Jam Heatmap)**
  - *Evidence:* Scene `VaultSlice` logged 0.80s of stalled drive input near `open_floor` at [-1.5, 0.0, 0.0] (avg clump mass 36.7 kg).
  - *Recommended Enhancement:* Heavy clump jammed against `open_floor`: add visual width-clearance chevron markers or widen aperture by 0.4 m if clumps are intended to pass.
- **[LOW] `REC-R4-MINE-TELEGRAPH-VAULTSLICE` (R-4 Verb-Ablation & Affordance Audit)**
  - *Evidence:* `novice` (ablation=`none`) triggered 1 Proximity Mine detonation(s) in `VaultSlice` (stealth HUD prompt=false), confirming active-flux mines punish non-stealth approach.
  - *Recommended Enhancement:* Minefield enforces Cold-Core Stealth (`Space`) as designed; consider pulsing a 3D HUD `[HOLD SPACE: STEALTH]` prompt after a player's 2nd detonation.
- **[INFO] `REC-R4-STEALTH-ENFORCED-VAULTSLICE` (R-4 Verb-Ablation & Affordance Audit)**
  - *Evidence:* `skirmisher` (ablation=`no_stealth`) triggered 10 Proximity Mine detonation(s) in `VaultSlice` (stealth HUD prompt=true), confirming active-flux mines punish non-stealth approach.
  - *Recommended Enhancement:* Cold-Core Stealth (`Space`) enforced and `[HOLD SPACE: STEALTH!]` HUD telegraph surfaced after 2nd detonation.
- **[INFO] `REC-PR8-BUDGET` (PR-5 / PR-8 Engine Envelope Guardrail)**
  - *Evidence:* MagnetoField p95 cost = 73.0 us (eval 24.0 us + apply 49.0 us, 7.3% of 1000 us mobile cap), peak active bodies = 29, NaN/OOB = 0.
  - *Recommended Enhancement:* C++ field solver has >10x headroom under chaotic multi-persona AI play; safe to add cosmetic particle/shader polish.
