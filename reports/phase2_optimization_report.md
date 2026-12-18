# MagnetoPlaytester Phase 2 — Closed-Loop Optimization & Visual Critique Report

## 1. Candidate Leaderboard (Ranked by Composite Playability Score `0..100`)

| Rank | Candidate ID | Score (`/100`) | Completion | Verb Enforce | Latch Stability | Unintended Chatter | Spatial Stalls | Stealth Bypass | Solver p95 |
|---|---|---|---|---|---|---|---|---|---|
| **1** | `cand_03_shipped_optimal` | **`81.48`** | `37.8/40` | `15.0/15` | `3.3/15` | `53` | `0.30s` | `NO (CLEAN)` | `0.059 ms` |
| **2** | `cand_02_oversticky_armor_3_2` | **`77.51`** | `38.9/40` | `15.0/15` | `2.1/15` | `69` | `1.68s` | `NO (CLEAN)` | `0.073 ms` |
| **3** | `cand_01_falsified_sticky_darts` | **`64.51`** | `38.9/40` | `0.0/15` | `1.7/15` | `77` | `0.45s` | `YES (BUG)` | `0.066 ms` |
| **4** | `cand_00_legacy_phase1` | **`57.25`** | `36.7/40` | `0.0/15` | `0.9/15` | `99` | `3.85s` | `YES (BUG)` | `0.072 ms` |

## 2. Winning Profile vs. Untuned Baseline (`Before -> After`)

- **Winning Candidate:** `cand_03_shipped_optimal` — *Shipped Phase 2 defaults: CoM trim 0.74 + balanced shear (2.75) + 0.40s stealth dwell + 1.42m mine radius + 3.35m/4.50m funnels + low backwall*
- **Composite Playability Score:** `57.25` -> **`81.48`** (`+24.23 pts`)
- **R-4 Stealth Puzzle Bypass:** `DETECTED (FAIL)` -> **`ELIMINATED (PASS)`**
- **E-2 Unintended Latch-Chatter (`< 0.85 s` shears):** `99` -> **`53`** (`-46.5%`)
- **3D Spatial Stall Duration:** `3.85 s` -> **`0.30 s`** (`-92.2%`)
- **R-2 Heavy-Clump Mean Heading Drift:** `42.2 deg` -> **`42.9 deg`**

## 3. Rendered Keyframe & 3D Camera Readability Audit (`VisualCritic`)

- **Camera-to-Core Static Wall Occlusion:** `0.00%` (Target `< 8.0%`)
- **Dipole Gimbal Clump Occlusion (`>= 3/4` ring points):** `2.50%`
- **Off-Frame Core Samples:** `0.00%` (Target `< 5.0%`)
- **Rendered Metal Keyframes Captured:** `4`

| Keyframe Tag | Scene & Persona | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |
|---|---|---|---|---|---|
| `kf_02_polarity_railgun` | `VaultSlice` (`skirmisher`) | `32.0 kg` (`5` latched) | `(721, 447)` | `0.236` / `0.144` | `res://reports/keyframes/kf_02_polarity_railgun.png` |
| `kf_01_heavy_clump` | `VaultSlice` (`skirmisher`) | `37.0 kg` (`7` latched) | `(719, 448)` | `0.238` / `0.145` | `res://reports/keyframes/kf_01_heavy_clump.png` |
| `kf_03_vertical_3d_shaft` | `MultiRoomFacility` (`hoarder`) | `21.5 kg` (`1` latched) | `(680, 387)` | `0.138` / `0.158` | `res://reports/keyframes/kf_03_vertical_3d_shaft.png` |
| `kf_04_ac_resonance_vault` | `MultiRoomFacility` (`hoarder`) | `59.3 kg` (`18` latched) | `(724, 354)` | `0.149` / `0.179` | `res://reports/keyframes/kf_04_ac_resonance_vault.png` |
