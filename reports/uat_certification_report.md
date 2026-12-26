# MagnetoPlaytester — Progressive Capability Levels & Two-Sided Bot UAT Certification

- **Campaign UAT Status:** **`CERTIFIED PASS`** (`6 / 6` Levels Certified)
- **Positive Feel & Playability Score:** **`83.20 / 100.0`**   |   **Solver p95:** `0.065 ms` (`<= 1.000 ms`)
- **3D Camera Readability:** Wall Occlusion `4.64%` | Off-Frame `0.00%` | Keyframes `6`

## 1. Level-by-Level Solvability & Capability-Gate Matrix

| Level | Tier | Positive Bot UAT (`Skirmisher` / `Hoarder`) | Negative Capability-Ablation Gates (`Must Block`) | Verdict |
|---|---|---|---|---|
| **Proving Grounds: Magnetic Onboarding** | `Tier 0` | `skirmisher`: 8/8 (`19.6s`, `38kg`)<br>`hoarder`: 8/8 (`12.0s`, `38kg`) | `no_scavenge` -> `z1_snap_scale` (BLOCKED)<br>`no_polarity_flip` -> `z2_arcade_railgun` (BLOCKED)<br>`no_pulse` -> `z2_arcade_railgun` (BLOCKED)<br>`no_whip_spin` -> `z3_whip_bowling` (BLOCKED)<br>`no_stealth` -> `z3_whip_bowling` (BLOCKED)<br>`no_eddy_brake` -> `z5a_feather_drop` (BLOCKED)<br>`no_ac` -> `z5b_ac_turbine` (BLOCKED)<br>`no_tilt` -> `z6_sky_hoist` (BLOCKED) | **`CERTIFIED`** |
| **Level 01: Chasm Foundry** | `Tier 1` | `skirmisher`: 3/3 (`6.1s`, `38kg`)<br>`hoarder`: 3/3 (`12.6s`, `35kg`) | `no_scavenge` -> `l1_ballast_plate` (BLOCKED)<br>`no_polarity_flip` -> `l1_chasm_breaker` (BLOCKED)<br>`no_pulse` -> `l1_chasm_breaker` (BLOCKED) | **`CERTIFIED`** |
| **Level 02: Torque & Demolition** | `Tier 2` | `skirmisher`: 4/4 (`5.1s`, `35kg`)<br>`hoarder`: 4/4 (`5.7s`, `35kg`) | `no_tilt` -> `l2_caged_girder` (BLOCKED)<br>`no_whip_spin` -> `l2_trench_bulkhead` (BLOCKED)<br>`no_stealth` -> `l2_trench_bulkhead` (BLOCKED) | **`CERTIFIED`** |
| **Level 03: Silent Conduit** | `Tier 3` | `skirmisher`: 4/4 (`4.9s`, `30kg`)<br>`hoarder`: 4/4 (`4.7s`, `30kg`) | `no_stealth` -> `l3_vent_duct` (BLOCKED)<br>`no_ac` -> `l3_twin_ac_locks` (BLOCKED) | **`CERTIFIED`** |
| **Level 04: Cryo Drop-Shaft & Hoist** | `Tier 4` | `skirmisher`: 3/3 (`6.5s`, `24kg`)<br>`hoarder`: 3/3 (`6.5s`, `24kg`) | `no_eddy_brake` -> `l4_eddy_drop_shaft` (BLOCKED)<br>`no_tilt` -> `l4_cryo_hoist_extract` (BLOCKED) | **`CERTIFIED`** |
| **Level 05: Master Crucible** | `Tier 5` | `skirmisher`: 6/6 (`14.9s`, `40kg`)<br>`hoarder`: 6/6 (`22.7s`, `38kg`) | `no_polarity_flip` -> `l5_r1_chasm_railgun` (BLOCKED)<br>`no_pulse` -> `l5_r1_chasm_railgun` (BLOCKED)<br>`no_whip_spin` -> `l5_r1_volatile_whip` (BLOCKED)<br>`no_eddy_brake` -> `l5_r2_eddy_drop` (BLOCKED)<br>`no_stealth` -> `l5_r2_stealth_mines` (BLOCKED)<br>`no_ac` -> `l5_r3_ac_vault` (BLOCKED)<br>`no_tilt` -> `l5_r3_hoist_extract` (BLOCKED) | **`CERTIFIED`** |

## 2. Detailed Negative Capability-Gate Audit

### Proving Grounds: Magnetic Onboarding (`L00`)
- **[PASS]** Ablation `no_scavenge` (*Onboarding Zone 1: Compound Magnetic Snap (>=27 kg Scale)*) -> Gate `z1_snap_scale` stayed blocked (`0/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_polarity_flip` (*Onboarding Zone 2: Polarity Flip (Q) Selective Repulsion*) -> Gate `z2_arcade_railgun` stayed blocked (`1/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_pulse` (*Onboarding Zone 2: 3x Capacitor Pulse (E) Arcade Volley*) -> Gate `z2_arcade_railgun` stayed blocked (`1/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_whip_spin` (*Onboarding Zone 3: Centrifugal Whip Yaw Spin (J/L)*) -> Gate `z3_whip_bowling` stayed blocked (`3/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_stealth` (*Onboarding Zones 3-4: Field-Cut Release & Ghost Stealth (Space)*) -> Gate `z3_whip_bowling` stayed blocked (`3/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_eddy_brake` (*Onboarding Zone 5A: Copper Eddy-Current Feather-Drop Airbrake*) -> Gate `z5a_feather_drop` stayed blocked (`5/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_ac` (*Onboarding Zone 5B: 6.0 Hz AC Resonance Wave (3 / Tab)*) -> Gate `z5b_ac_turbine` stayed blocked (`6/8` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_tilt` (*Onboarding Zone 6: 3D Dipole Tilt Sky-Hoist Tractor Climb*) -> Gate `z6_sky_hoist` stayed blocked (`7/8` objectives reached in `14.0s`)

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
- **[PASS]** Ablation `no_stealth` (*Cold-Core Stealth Mine Disarm (Space)*) -> Gate `l5_r2_stealth_mines` stayed blocked (`2/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_ac` (*6.0 Hz AC Resonance Lockpicking (3 / Tab)*) -> Gate `l5_r3_ac_vault` stayed blocked (`4/6` objectives reached in `14.0s`)
- **[PASS]** Ablation `no_tilt` (*28-deg Cryo-Ramp Overhead Mag-Hoist Tilt (Arrows)*) -> Gate `l5_r3_hoist_extract` stayed blocked (`5/6` objectives reached in `14.0s`)

## 3. Rendered Metal 4.0 Level UAT Evidence Keyframes

| Level Tag | Scene | Clump (`kg` / `#`) | Screen Core `(x, y)` | Mean Lum / Contrast | File |
|---|---|---|---|---|---|
| `uat_L00` | `L00` | `28.0 kg` (`4` latched) | `(742, 445)` | `0.286` / `0.233` | `res://reports/uat/keyframes/uat_L00.png` |
| `uat_L01` | `L01` | `31.5 kg` (`5` latched) | `(677, 425)` | `0.210` / `0.216` | `res://reports/uat/keyframes/uat_L01.png` |
| `uat_L02` | `L02` | `20.0 kg` (`0` latched) | `(726, 431)` | `0.176` / `0.217` | `res://reports/uat/keyframes/uat_L02.png` |
| `uat_L03` | `L03` | `20.0 kg` (`0` latched) | `(720, 374)` | `0.200` / `0.220` | `res://reports/uat/keyframes/uat_L03.png` |
| `uat_L04` | `L04` | `20.0 kg` (`0` latched) | `(682, 432)` | `0.218` / `0.198` | `res://reports/uat/keyframes/uat_L04.png` |
| `uat_L05` | `L05` | `27.5 kg` (`3` latched) | `(669, 450)` | `0.237` / `0.206` | `res://reports/uat/keyframes/uat_L05.png` |
