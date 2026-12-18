# MagnetoPlaytester — Automated AI Playtest & Game-Enhancement Report

- **Candidate Profile:** `baseline`   |   **Composite Playability Score:** **`93.15 / 100.0`**
- **Sub-Scores:** Completion `40.0/40` | Verb Enforcement `15.0/15` | Latch Stability `9.0/15` | Steering `10.0/10` | Flow `9.2/10` | Visual+Budget `10.0/10`
- **Camera & Visual Readability:** Wall Occlusion `0.00%` | Gimbal Clump Occlusion `0.43%` | Off-Frame `0.00%` | Keyframes `0`

## 1. Engine Envelope & Mobile Budget Guardrails (`PR-5` / `PR-8`)

| Metric | Measured | Target / Bound | Status |
|---|---|---|---|
| `MagnetoField` Eval + Apply (p95) | `0.060 ms` (`20.0 us` + `40.0 us`) | `<= 1.000 ms` | `PASS` |
| Peak Active Magnetic Bodies | `29` | `<= 64` | `PASS` |
| Peak Near-Field Clamp Activation | `100.0%` | Bounded safety net | `INFO` |
| Non-Finite (`NaN`/`Inf`) or OOB Poses | `0` | `0` | `PASS` |

## 2. Multi-Persona & Verb-Ablation Episode Summary

| Scene | Persona | Ablation | Time | Objectives | Peak Clump | Latches / Breaks | Chatter | Stalls | Mine Hits |
|---|---|---|---|---|---|---|---|---|---|
| `VaultSlice` | `skirmisher` | `none` | `4.3s` | `7 / 7` | `37.0 kg` | `20 / 17` | `2` | `0.0s` | `0` |
| `VaultSlice` | `hoarder` | `none` | `10.5s` | `7 / 7` | `38.8 kg` | `27 / 24` | `4` | `0.1s` | `0` |
| `VaultSlice` | `novice` | `none` | `10.0s` | `4 / 7` | `37.0 kg` | `25 / 21` | `2` | `0.1s` | `8` |
| `VaultSlice` | `skirmisher` | `no_stealth` | `9.0s` | `4 / 7` | `35.5 kg` | `16 / 12` | `2` | `0.1s` | `9` |
| `MultiRoomFacility` | `skirmisher` | `none` | `6.4s` | `11 / 11` | `64.7 kg` | `35 / 16` | `6` | `0.0s` | `0` |
| `MultiRoomFacility` | `hoarder` | `none` | `6.2s` | `11 / 11` | `59.7 kg` | `27 / 13` | `2` | `0.0s` | `0` |

## 3. `R-2` Clump Steering & CoM Drift Diagnostics

- **Light Chassis (`< 28 kg`) Mean Heading Drift:** `13.8 deg`
- **Heavy Siege Clump (`>= 31 kg`) Mean / p95 Heading Drift:** `11.7 deg` / `54.6 deg`
- **Peak Compound Center-of-Mass Offset (`|com_local|`):** `1.643 m`

## 4. 3D Spatial Stall, Doorway-Jam & Ramp Hotspots

- No sustained 3D stall hotspots (`>= 0.33 s`) detected across playtest episodes.

## 5. Actionable Game-Enhancement Recommendations

- **[INFO] `REC-R2-HEALTHY` (R-2 Clump Steering & CoM Drift)**
  - *Evidence:* Steering drift remained well-controlled across mass tiers (light 13.8 deg vs heavy 11.7 deg, p95 54.6 deg, peak CoM 1.64 m).
  - *Recommended Enhancement:* Keep `com_trim_assist = 0.65` as baseline; Workshop Gyro Trim upgrades (0.78 -> 0.96) provide meaningful progression.
- **[INFO] `REC-E2-HEALTHY` (E-2 Latch Stability & Destructible Armor Balance)**
  - *Evidence:* Unintended sub-0.85s shears stayed within healthy combat bounds (18 total across 6 episodes, <2.0/ep per prefab).
  - *Recommended Enhancement:* Flush ramp transitions, doorway funnels, and 0.80s `E-2` post-break re-latch refractory period prevent chatter while preserving destructible armor.
- **[INFO] `REC-R4-STEALTH-ENFORCED-VAULTSLICE` (R-4 Verb-Ablation & Affordance Audit)**
  - *Evidence:* `novice` (ablation=`none`) triggered 8 Proximity Mine detonation(s) in `VaultSlice` (stealth HUD prompt=true), confirming active-flux mines punish non-stealth approach.
  - *Recommended Enhancement:* Cold-Core Stealth (`Space`) enforced and `[HOLD SPACE: STEALTH!]` HUD telegraph surfaced after 2nd detonation.
- **[INFO] `REC-R4-STEALTH-ENFORCED-VAULTSLICE` (R-4 Verb-Ablation & Affordance Audit)**
  - *Evidence:* `skirmisher` (ablation=`no_stealth`) triggered 9 Proximity Mine detonation(s) in `VaultSlice` (stealth HUD prompt=true), confirming active-flux mines punish non-stealth approach.
  - *Recommended Enhancement:* Cold-Core Stealth (`Space`) enforced and `[HOLD SPACE: STEALTH!]` HUD telegraph surfaced after 2nd detonation.
- **[INFO] `REC-PR8-BUDGET` (PR-5 / PR-8 Engine Envelope Guardrail)**
  - *Evidence:* MagnetoField p95 cost = 60.0 us (eval 20.0 us + apply 40.0 us, 6.0% of 1000 us mobile cap), peak active bodies = 29, NaN/OOB = 0.
  - *Recommended Enhancement:* C++ field solver has >10x headroom under chaotic multi-persona AI play; safe to add cosmetic particle/shader polish.
