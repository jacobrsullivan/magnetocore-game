# MagnetoPlaytester — Progressive Capability Levels & Two-Sided Bot UAT Certification

- **Campaign UAT Status:** **`CERTIFIED PASS`** (`5 / 5` Levels Certified)
- **Positive Feel & Playability Score:** **`87.77 / 100.0`**   |   **Solver p95:** `0.028 ms` (`<= 1.000 ms`)
- **3D Camera Readability:** Wall Occlusion `3.83%` | Off-Frame `0.00%` | Keyframes `5`

## 1. Level-by-Level Solvability & Capability-Gate Matrix

| Level | Tier | Positive Bot UAT (`Skirmisher` / `Hoarder`) | Negative Capability-Ablation Gates (`Must Block`) | Verdict |
|---|---|---|---|---|
| **Level 01: Chasm Foundry** | `Tier 1` | `skirmisher`: 3/3 (`12.5s`, `38kg`)<br>`hoarder`: 3/3 (`5.6s`, `32kg`) | `no_scavenge` -> `l1_ballast_plate` (BLOCKED)<br>`no_polarity_flip` -> `l1_chasm_breaker` (BLOCKED)<br>`no_pulse` -> `l1_chasm_breaker` (BLOCKED) | **`CERTIFIED`** |
| **Level 02: Torque & Demolition** | `Tier 2` | `skirmisher`: 4/4 (`5.2s`, `35kg`)<br>`hoarder`: 4/4 (`4.9s`, `38kg`) | `no_tilt` -> `l2_caged_girder` (BLOCKED)<br>`no_whip_spin` -> `l2_trench_bulkhead` (BLOCKED)<br>`no_stealth` -> `l2_trench_bulkhead` (BLOCKED) | **`CERTIFIED`** |
| **Level 03: Silent Conduit** | `Tier 3` | `skirmisher`: 4/4 (`6.0s`, `22kg`)<br>`hoarder`: 4/4 (`5.0s`, `22kg`) | `no_stealth` -> `l3_vent_duct` (BLOCKED)<br>`no_ac` -> `l3_twin_ac_locks` (BLOCKED) | **`CERTIFIED`** |
| **Level 04: Cryo Drop-Shaft & Hoist** | `Tier 4` | `skirmisher`: 3/3 (`6.5s`, `24kg`)<br>`hoarder`: 3/3 (`6.5s`, `24kg`) | `no_eddy_brake` -> `l4_eddy_drop_shaft` (BLOCKED)<br>`no_tilt` -> `l4_cryo_hoist_extract` (BLOCKED) | **`CERTIFIED`** |
| **Level 05: Master Crucible** | `Tier 5` | `skirmisher`: 6/6 (`13.5s`, `36kg`)<br>`hoarder`: 6/6 (`20.9s`, `40kg`) | `no_polarity_flip` -> `l5_r1_chasm_railgun` (BLOCKED)<br>`no_pulse` -> `l5_r1_chasm_railgun` (BLOCKED)<br>`no_whip_spin` -> `l5_r1_volatile_whip` (BLOCKED)<br>`no_eddy_brake` -> `l5_r2_eddy_drop` (BLOCKED)<br>`no_stealth` -> `l5_r2_stealth_mines` (BLOCKED)<br>`no_ac` -> `l5_r3_ac_vault` (BLOCKED)<br>`no_tilt` -> `l5_r3_hoist_extract` (BLOCKED) | **`CERTIFIED`** |

## 2. Detailed Negative Capability-Gate Audit

### Level 01: Chasm Foundry (`L01`)
- **[PASS]** Ablation `no_scavenge` (*Compound Ferromagnetic Latching (>=30 kg Ballast)*) -> Gate `l1_ballast_plate` stayed blocked (`0/3` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_polarity_flip` (*Polarity Flip (Q) Selective Magnet Repulsion*) -> Gate `l1_chasm_breaker` stayed blocked (`1/3` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_pulse` (*3x Capacitor Pulse (E) Long-Range Chasm Volley*) -> Gate `l1_chasm_breaker` stayed blocked (`1/3` objectives reached in `14.0s`)

### Level 02: Torque & Demolition (`L02`)
- **[PASS]** Ablation `no_tilt` (*3D Dipole Gimbal Tilt (Arrow Keys) Equatorial Aniso Torque*) -> Gate `l2_caged_girder` stayed blocked (`0/4` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_whip_spin` (*Chassis Yaw Spin (J/L) Centrifugal Whip Momentum*) -> Gate `l2_trench_bulkhead` stayed blocked (`2/4` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_stealth` (*Core Field-Cut Release (Space) Tangential Payload Launch*) -> Gate `l2_trench_bulkhead` stayed blocked (`2/4` objectives reached in `14.0s`)

### Level 03: Silent Conduit (`L03`)
- **[PASS]** Ablation `no_stealth` (*Bare-Core Armor Shedding & Cold-Core Stealth (Space)*) -> Gate `l3_vent_duct` stayed blocked (`0/4` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_ac` (*6.0 Hz AC Resonance Mode (3 / Tab) Continuous Turbine Spin*) -> Gate `l3_twin_ac_locks` stayed blocked (`2/4` objectives reached in `14.0s`)

### Level 04: Cryo Drop-Shaft & Hoist (`L04`)
- **[PASS]** Ablation `no_eddy_brake` (*Active Cross-Flux Copper Eddy-Current Drop-Shaft Airbraking*) -> Gate `l4_eddy_drop_shaft` stayed blocked (`0/3` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_tilt` (*3D Dipole Tilt Coupling with Overhead Mag-Hoist on 28-deg Cryo-Ramp*) -> Gate `l4_cryo_hoist_extract` stayed blocked (`2/3` objectives reached in `14.0s`)

### Level 05: Master Crucible (`L05`)
- **[PASS]** Ablation `no_polarity_flip` (*Polarity Flip (Q) Selective Magnet Repulsion*) -> Gate `l5_r1_chasm_railgun` stayed blocked (`0/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_pulse` (*3x Capacitor Pulse (E) Long-Range Chasm Volley*) -> Gate `l5_r1_chasm_railgun` stayed blocked (`0/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_whip_spin` (*Centrifugal Whip Spin-Throw (J/L + Space)*) -> Gate `l5_r1_volatile_whip` stayed blocked (`1/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_eddy_brake` (*Active Copper Eddy Drop-Shaft Airbrake*) -> Gate `l5_r2_eddy_drop` stayed blocked (`2/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_stealth` (*Cold-Core Stealth Mine Disarm (Space)*) -> Gate `l5_r2_stealth_mines` stayed blocked (`3/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_ac` (*6.0 Hz AC Resonance Lockpicking (3 / Tab)*) -> Gate `l5_r3_ac_vault` stayed blocked (`4/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_tilt` (*28-deg Cryo-Ramp Overhead Mag-Hoist Tilt (Arrows)*) -> Gate `l5_r3_hoist_extract` stayed blocked (`5/6` objectives reached in `14.0s`)

## 3. Rendered Metal 4.0 Level UAT Evidence Keyframes

| Level Tag | Scene | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |
|---|---|---|---|---|---|
| `uat_L01` | `L01` | `25.0 kg` (`2` latched) | `(739, 437)` | `0.209` / `0.179` | `res://reports/uat/keyframes/uat_L01.png` |
| `uat_L02` | `L02` | `20.0 kg` (`0` latched) | `(726, 431)` | `0.193` / `0.190` | `res://reports/uat/keyframes/uat_L02.png` |
| `uat_L03` | `L03` | `20.0 kg` (`0` latched) | `(720, 449)` | `0.245` / `0.208` | `res://reports/uat/keyframes/uat_L03.png` |
| `uat_L04` | `L04` | `20.0 kg` (`0` latched) | `(682, 432)` | `0.209` / `0.191` | `res://reports/uat/keyframes/uat_L04.png` |
| `uat_L05` | `L05` | `27.5 kg` (`3` latched) | `(669, 454)` | `0.233` / `0.184` | `res://reports/uat/keyframes/uat_L05.png` |
