# MagnetoPlaytester — Automated AI Playtest & Game-Enhancement Report

- **Candidate Profile:** `baseline`   |   **Composite Playability Score:** **`81.48 / 100.0`**
- **Sub-Scores:** Completion `37.8/40` | Verb Enforcement `15.0/15` | Latch Stability `3.3/15` | Steering `6.2/10` | Flow `9.2/10` | Visual+Budget `10.0/10`
- **Camera & Visual Readability:** Wall Occlusion `0.00%` | Gimbal Clump Occlusion `0.17%` | Off-Frame `0.00%` | Keyframes `0`

## 1. Engine Envelope & Mobile Budget Guardrails (`PR-5` / `PR-8`)

| Metric | Measured | Target / Bound | Status |
|---|---|---|---|
| `MagnetoField` Eval + Apply (p95) | `0.061 ms` (`17.0 us` + `44.0 us`) | `<= 1.000 ms` | `PASS` |
| Peak Active Magnetic Bodies | `29` | `<= 64` | `PASS` |
| Peak Near-Field Clamp Activation | `100.0%` | Bounded safety net | `INFO` |
| Non-Finite (`NaN`/`Inf`) or OOB Poses | `0` | `0` | `PASS` |

## 2. Multi-Persona & Verb-Ablation Episode Summary

| Scene | Persona | Ablation | Time | Objectives | Peak Clump | Latches / Breaks | Chatter | Stalls | Mine Hits |
|---|---|---|---|---|---|---|---|---|---|
| `VaultSlice` | `skirmisher` | `none` | `10.4s` | `7 / 7` | `37.0 kg` | `37 / 33` | `7` | `0.1s` | `2` |
| `VaultSlice` | `hoarder` | `none` | `6.3s` | `7 / 7` | `38.8 kg` | `26 / 25` | `14` | `0.1s` | `0` |
| `VaultSlice` | `novice` | `none` | `10.0s` | `4 / 7` | `38.5 kg` | `34 / 29` | `3` | `0.0s` | `0` |
| `VaultSlice` | `skirmisher` | `no_stealth` | `9.0s` | `4 / 7` | `38.5 kg` | `25 / 23` | `0` | `0.1s` | `2` |
| `MultiRoomFacility` | `skirmisher` | `none` | `7.2s` | `11 / 11` | `59.3 kg` | `51 / 35` | `23` | `0.0s` | `0` |
| `MultiRoomFacility` | `hoarder` | `none` | `16.0s` | `9 / 11` | `54.6 kg` | `39 / 24` | `6` | `0.0s` | `0` |

## 3. `R-2` Clump Steering & CoM Drift Diagnostics

- **Light Chassis (`< 28 kg`) Mean Heading Drift:** `46.4 deg`
- **Heavy Siege Clump (`>= 31 kg`) Mean / p95 Heading Drift:** `42.9 deg` / `162.1 deg`
- **Peak Compound Center-of-Mass Offset (`|com_local|`):** `1.759 m`

## 4. 3D Spatial Stall, Doorway-Jam & Ramp Hotspots

- No sustained 3D stall hotspots (`>= 0.33 s`) detected across playtest episodes.

## 5. Actionable Game-Enhancement Recommendations

- **[MEDIUM] `REC-R2-TRIM` (R-2 Clump Steering & CoM Drift)**
  - *Evidence:* Heavy clumps (>=31 kg, peak CoM offset 1.76 m) showed 42.9 deg mean / 162.1 deg p95 heading drift vs 46.4 deg for light clumps.
  - *Recommended Enhancement:* Raise baseline `MagnetoField.com_trim_assist` from 0.65 to 0.75 (or scale lateral damping with `get_assembly_com_local().length()`).
- **[HIGH] `REC-E2-CHATTER-RAIL_DART` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `rail_dart` sheared off unintentionally 18 time(s) within <0.85s of latching (peak J=443.9 N*s near [1.2, -0.5, -6.4]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `rail_dart.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [1.2, -0.5, -6.4].
- **[HIGH] `REC-E2-CHATTER-FERRO_ARMOR` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `ferro_armor` sheared off unintentionally 28 time(s) within <0.85s of latching (peak J=1355.4 N*s near [-0.4, 0.5, -4.2]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `ferro_armor.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [-0.4, 0.5, -4.2].
- **[MEDIUM] `REC-E2-CHATTER-REACTOR_SEED` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `reactor_seed` sheared off unintentionally 1 time(s) within <0.85s of latching (peak J=41.5 N*s near [1.0, 0.2, -3.7]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `reactor_seed.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [1.0, 0.2, -3.7].
- **[HIGH] `REC-E2-CHATTER-DIPOLE_LANCE` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `dipole_lance` sheared off unintentionally 4 time(s) within <0.85s of latching (peak J=169.9 N*s near [-1.7, -1.4, -31.6]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `dipole_lance.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [-1.7, -1.4, -31.6].
- **[MEDIUM] `REC-E2-CHATTER-VOLATILE_CANISTER` (E-2 Premature Shear / Latch-Chatter)**
  - *Evidence:* Prefab `volatile_canister` sheared off unintentionally 2 time(s) within <0.85s of latching (peak J=481.1 N*s near [-5.4, -2.7, -28.1]).
  - *Recommended Enhancement:* Increase `break_force_scale` on `volatile_canister.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near [-5.4, -2.7, -28.1].
- **[LOW] `REC-R4-MINE-TELEGRAPH-VAULTSLICE` (R-4 Verb-Ablation & Affordance Audit)**
  - *Evidence:* `skirmisher` (ablation=`no_stealth`) triggered 2 Proximity Mine detonation(s) in `VaultSlice`, confirming active-flux mines punish non-stealth approach.
  - *Recommended Enhancement:* Minefield enforces Cold-Core Stealth (`Space`) as designed; consider pulsing a 3D HUD `[HOLD SPACE: STEALTH]` prompt after a player's 2nd detonation.
- **[INFO] `REC-PR8-BUDGET` (PR-5 / PR-8 Engine Envelope Guardrail)**
  - *Evidence:* MagnetoField p95 cost = 61.0 us (eval 17.0 us + apply 44.0 us, 6.1% of 1000 us mobile cap), peak active bodies = 29, NaN/OOB = 0.
  - *Recommended Enhancement:* C++ field solver has >10x headroom under chaotic multi-persona AI play; safe to add cosmetic particle/shader polish.
