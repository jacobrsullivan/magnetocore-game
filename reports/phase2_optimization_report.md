# MagnetoPlaytester Phase 2 — Closed-Loop Optimization & Visual Critique Report

## 1. Candidate Leaderboard (Ranked by Composite Playability Score `0..100`)

| Rank | Candidate ID | Score (`/100`) | Completion | Verb Enforce | Latch Stability | Unintended Chatter | Spatial Stalls | Stealth Bypass | Solver p95 |
|---|---|---|---|---|---|---|---|---|---|
| **1** | `cand_03_shipped_optimal` | **`93.15`** | `40.0/40` | `15.0/15` | `9.0/15` | `18` | `0.30s` | `NO (CLEAN)` | `0.061 ms` |
| **2** | `cand_02_geometry_without_traction` | **`88.39`** | `37.8/40` | `15.0/15` | `6.7/15` | `28` | `0.35s` | `NO (CLEAN)` | `0.064 ms` |
| **3** | `cand_01_falsified_sticky_darts` | **`58.16`** | `36.7/40` | `0.0/15` | `1.3/15` | `85` | `14.27s` | `YES (BUG)` | `0.070 ms` |
| **4** | `cand_00_legacy_phase1` | **`56.70`** | `34.4/40` | `0.0/15` | `1.9/15` | `73` | `9.22s` | `YES (BUG)` | `0.072 ms` |

## 2. Winning Profile vs. Untuned Baseline (`Before -> After`)

- **Winning Candidate:** `cand_03_shipped_optimal` — *Shipped Optimal: lateral traction (5.4) + 0.80s E-2 relatch cooldown + flush 3D ramps/bevel + 5.5m funnels + 0.40s stealth dwell*
- **Composite Playability Score:** `56.70` -> **`93.15`** (`+36.45 pts`)
- **R-4 Stealth Puzzle Bypass:** `DETECTED (FAIL)` -> **`ELIMINATED (PASS)`**
- **E-2 Unintended Latch-Chatter (`< 0.85 s` shears):** `73` -> **`18`** (`-75.3%`)
- **3D Spatial Stall Duration:** `9.22 s` -> **`0.30 s`** (`-96.7%`)
- **R-2 Heavy-Clump Mean Heading Drift:** `24.7 deg` -> **`11.7 deg`**

## 3. Rendered Keyframe & 3D Camera Readability Audit (`VisualCritic`)

- **Camera-to-Core Static Wall Occlusion:** `0.00%` (Target `< 8.0%`)
- **Dipole Gimbal Clump Occlusion (`>= 3/4` ring points):** `0.00%`
- **Off-Frame Core Samples:** `0.00%` (Target `< 5.0%`)
- **Rendered Metal Keyframes Captured:** `4`

| Keyframe Tag | Scene & Persona | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |
|---|---|---|---|---|---|
| `kf_02_polarity_railgun` | `VaultSlice` (`skirmisher`) | `32.0 kg` (`5` latched) | `(722, 448)` | `0.236` / `0.145` | `res://reports/keyframes/kf_02_polarity_railgun.png` |
| `kf_01_heavy_clump` | `VaultSlice` (`skirmisher`) | `37.0 kg` (`7` latched) | `(720, 449)` | `0.235` / `0.142` | `res://reports/keyframes/kf_01_heavy_clump.png` |
| `kf_04_ac_resonance_vault` | `VaultSlice` (`skirmisher`) | `20.0 kg` (`0` latched) | `(719, 451)` | `0.221` / `0.135` | `res://reports/keyframes/kf_04_ac_resonance_vault.png` |
| `kf_03_vertical_3d_shaft` | `MultiRoomFacility` (`hoarder`) | `36.7 kg` (`8` latched) | `(693, 414)` | `0.169` / `0.178` | `res://reports/keyframes/kf_03_vertical_3d_shaft.png` |
