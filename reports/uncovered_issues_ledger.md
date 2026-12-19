# MagnetoCore & MagnetoPlaytester — Complete Ledger of Uncovered Issues

Consolidated engineering & game-design issue log uncovered by **MagnetoPlaytester Phase 1**, **Phase 2 Closed-Loop Optimizer** (`tools/playtest_optimizer.py`), and the **5-Level Two-Sided Capability Bot UAT Certifier** (`tools/run_bot_uat.py`).

> **Scope Note:** All issues below resided in game-level geometry, GDScript mechanics, or playtester perception (`magnetocore-game`). Zero defects were found in the `magno-engine` (`v0.3.0`) C++ GDExtension (`0` `NaN`/OOB poses, `0.054–0.073 ms` p95 solver time vs. `1.000 ms` mobile budget).

---

## 1. Summary Scorecard Impact

| Suite | Initial Score / Status | Post-Remediation Score / Status | Key Delta |
|---|---|---|---|
| **Vault + 4-Room Facility (`ai_playtest_suite.tscn` / `playtest_optimizer.py`)** | `56.70 / 100.0` (`R-4` Stealth Bypass `FAIL`, `73` chatter, `9.22 s` stalls) | **`90.11–93.15 / 100.0`** (`PASS`, `0` bypasses, `18–24` chatter, `0.30–0.98 s` stalls) | `+36.45 pts`, `-75%` chatter, `-97%` stalls |
| **5 Progressive Capability Levels (`tools/run_bot_uat.py`, `27` episodes)** | `0 / 5` Certified (`5` negative-ablation physics exploits + `28.42%` chasm wall occlusion) | **`5 / 5` Certified (`89.95 / 100.0`)** (`10/10` Positive `PASS`, `17/17` Negative `PASS`, `0.00 s` stalls, `3.33%` wall occlusion) | `100%` two-sided capability enforcement |

---

## 2. Physics & Level-Design Exploits Caught by Negative Capability-Ablation Bot UAT

| ID | Issue / Exploit Uncovered | How Caught | Status & Remediation |
|---|---|---|---|
| **`ISS-01`** | **Cold-Core Stealth Mine Bypass via Active-Flux Push:** Active `4.0 m` Core field tugged/bumped `ProximityMine`s `0.25 m` without holding `Space`, false-tripping mine disarm. | Phase 1 `ablate=no_stealth` (`VaultSlice` & `MultiRoomFacility`) | **FIXED** — Required `not field.field_enabled` + `>= 0.40–0.42 s` Cold-Core dwell, `1.42 m` active-flux blast radius, and `HOLD [SPACE] STEALTH!` HUD telegraph. |
| **`ISS-02`** | **Passive `R_field = 4.0 m` Auto-Scavenge & Chasm Tugging:** Ballast plates `< 4.0 m` from center lane or `Ferro` targets `< 4.0 m` across a chasm were pulled by ambient Core flux without steering or firing `RailDart`s. | `L01` `ablate=no_scavenge` & `ablate=no_polarity_flip` | **FIXED** — Placed ballast plates in `x = +-5.5 m` perimeter alcoves and used an `Inert` (`concrete_bulkhead`) Breaker `> 5.4 m` across the chasm keyed to solenoid-pulsed `RailDart`s. |
| **`ISS-03`** | **Compound-Clump "Paddlewheel" Curb-Vaulting:** Protruding latched `FerroArmor` discs acted like paddlewheel blades, pole-vaulting the `1.00 m` Core over `0.48–0.56 m` open curbs into `-2.8 m` chasms (`WallOcc = 28.42%`). | `L01` & `L05` `ablate=no_polarity_flip` + `VisualCritic` | **FIXED** — Replaced open curbs with `< 1.00 m` slotted ballistic windows (`0.46 m` lower curb + `1.32 m` upper lintel = `0.86 m` gap `< 1.00 m` Core sphere). |
| **`ISS-04`** | **Doorframe & Curb Armor-Scraping Bypass:** With `Space` disabled, the bot rammed `L03`'s `1.28 m` vent duct or `L02`'s `0.30 m` trench curb at full speed to mechanically scrape off its own latched armor. | `L02` & `L03` `ablate=no_stealth` | **FIXED** — Added flux-interlocked `L3_DuctFluxShutter` (opens only while `not field.field_enabled and latched_count == 0`) and `L02` cold-flux release interlock. |
| **`ISS-05`** | **Vertical-Wall Rolling-Friction Yaw-Spin Spoofing:** Rubbing the `0.50 m` Core sphere laterally along a vertical curb at `3 m/s` generated `omega_y = v / R = 6 rad/s` around `Y` without pressing `J/L`. | `L02` `ablate=no_whip_spin` | **FIXED** — Tracked active `J/L` spin torque actuation (`spin_input_window`) alongside `>= 3.0 rad/s` angular velocity. |
| **`ISS-06`** | **High-Spin Centrifugal Self-Shedding Bypass:** Uncapped mass-scaled spin torque accelerated heavy clumps to `11–13 rad/s`, where centrifugal load `m * omega^2 * r` snapped armor latches without `Space`. | `L02` `ablate=no_stealth` | **FIXED** — Governed max active-field yaw spin at `5.6 rad/s` (`F_centrifugal < break_force`) while raising mass torque scaling cap to `1.85x` for `40+ kg` clumps. |
| **`ISS-07`** | **Behind-Curb Ferromagnetic Hazard Yanking:** Spawning a `MATERIAL_FERRO` `VolatileCanister` `1.70 m` behind `L05`'s East Curb allowed Core's `4.0 m` field to yank it into `EastBulkhead` with zero whip spin. | `L05` `ablate=no_whip_spin` | **FIXED** — Relocated `VolatileCanister` into the Room A Salvage Armory and registered `DipoleLance` modules as valid thrown whip projectiles. |
| **`ISS-08`** | **Emergent `DipoleLance` Daisy-Chain Crane-Boom Payload Offset & Hoist Pull:** Core chained two `1.6 m` `DipoleLance` secondary emitters into a `3.2 m` boom arm holding `ReactorSeed` (`freeze == true`) `3.22 m` above `R3_EXTRACT_POS` (`> 2.25 m` radius), while `L5_HoistUpper` (`emitter_strength = 88.0`) tugged `ReactorSeed` upward at the ramp crest. | `L05` Positive `Skirmisher` UAT + pose telemetry | **FIXED** — Accepted compound-latched payloads (`seed.freeze`) when Core is parked on the extraction pad, and dialed overhead hoist ambient `emitter_strength` from `88.0 -> 16.0`. |

---

## 3. 3D Geometry, Physics Frame-Order, Controls & Visual Bugs Uncovered

| ID | Issue Uncovered | Detector / Source | Status & Remediation |
|---|---|---|---|
| **`ISS-09`** | **`E-2` Sub-Second Latch-Chatter (`73` shears) & Sticky-Dart Falsification:** Rapid break/re-latch loops (`< 0.85 s`) on ramp lips and doorways; Phase 2 optimizer proved raising `rail_dart` `break_force_scale` (`+0.20`) broke Railgun firing (`58.16/100`). | `TelemetryCritic` `REC-E2` + `playtest_optimizer.py` | **FIXED** — Added `0.80 s` post-break `can_latch` refractory cooldown, `0.0 mm` flush 3D ramps, `26-deg` drop-shaft bevels, and `5.5 m` glancing doorway funnels (`-75%` chatter). |
| **`ISS-10`** | **`R-2` Heavy-Clump Sideways CoM Crabbing (`24.7 deg` drift, `9.22 s` stalls):** `45–63 kg` asymmetric clumps skidded laterally during sharp turns. | `TelemetryCritic` `REC-R2` & `REC-3D-STALL` | **FIXED** — Added `_apply_drive_with_traction` (`lateral_traction_k = 5.4`, scaled with `com_trim_assist`), cutting drift to `11.7 deg`. |
| **`ISS-11`** | **Parent-Before-Child `_physics_process` Frozen-Dart Impulse Loss:** Applying solenoid pulse impulse on the exact tick `polarity = -1` and `trigger_pulse()` fired was ignored by Jolt because child `MagnetoField` unfreezes (`freeze = false`) compound darts at end-of-tick `T`. | `L01` & `L05` Positive Railgun UAT | **FIXED** — Added `0.22 s` `solenoid_pulse_window` that waits for `not dart.freeze` on tick `T+1` and tags `solenoid_charged = true`. |
| **`ISS-12`** | **Overhead Mag-Hoist Upper-Deck Levitation (`y = +3.0 m`) & Mass-Scaling Mismatch:** Hoist lift (`/ 24.0`) lagged cryo-slip (`/ 20.0`) at `40+ kg`, and missing `max_y` deck-crest cutoff levitated Core `3.4 m` into the air at `[0.0, 3.0, -42.0]`. | `REC-3D-STALL-L5_NORTHBACKWALL` `[0.0, 3.0, -42.0]` | **FIXED** — Unified `/ 20.0` mass scaling and added `max_y` deck-crest cutoffs (`-0.70 m` on `L04`, `-0.30 m` on `L05`). |
| **`ISS-13`** | **3D Camera Backwall Occlusion, Pooled Slug Ghosting, HUD Overflow & Workshop LUT Bleed:** Tall south walls occluded camera rays, pooled turret slugs floated at `(0, -2.2, 0)`, 18-line HUD overflowed `720p`, and `reset_for_testing()` didn't clear `field.lut_path` in GUI runs. | `VisualCritic` Metal 4.0 keyframes + `uat_keyframes_pass.json` | **FIXED** — Lowered south walls to `0.60 m` (`WallOcc = 0.00%–3.33%`), hid pooled slugs, compacted HUD, and cleared `field.lut_path` when `not lut_on`. |
| **`ISS-14`** | **Static Pedestal Spawn Penetration, Equatorial Girder Axis & Premature Curb Drop:** `ConcreteBulkhead` spawned `9 cm` inside its `0.84 m` pedestal (frame-1 Jolt pop), `aniso_girder.tscn` (`+X` long axis) needed `PI/2` N-S target & non-overlapping pedestal, and `L01` curb dropped `0.16 s` before `L1_ChasmDrawbridge` locked flush. | `L01` & `L02` UAT | **FIXED** — Exact non-overlapping spawn heights, `PI/2` equatorial torque alignment, and atomic drawbridge lock before curb retraction. |

---

## 4. AI Playtester Perception Fixes & Final Polish Items (100% Remediated — 0 Open Items)

| ID | Item | Category | Status & Remediation |
|---|---|---|---|
| **`ISS-15`** | **`PlaytestObserver` Compound-Absorption `is_latched` Detection:** `MagnetoField` `ATTACH_COMPOUND` reparents `CollisionShape3D` onto `Core`, making `rb.get_child(0) as CollisionShape3D` `null`; fixed via `rb.freeze or cs == null or cs.disabled` (`MAX_NEAREST_BODIES` raised `16 -> 24`). | AI Perception (`playtest_observer.gd`) | **FIXED** |
| **`ISS-16`** | **Post-Railgun Chasm Charge & Center-Aisle Funnel Routing:** `_railgun_hold_ticks` now holds at `secondary_pos` firing bay instead of charging toward `target_pos` across chasms; added `L05` Room A `|x| <= 1.75` center-aisle mouth funnel waypoint. | AI Motor Skill (`persona_agent.gd` / `L05`) | **FIXED** |
| **`ISS-17`** *(was `OPEN-01`)* | **Tight-Bay `RailDart` / Floor-Seam Jostle Clatter (`L01` & `Facility` Room 2/3):** Overlapping `R3_UpperPlatform` + `R4_VaultFloor` static boxes created a hidden Jolt internal edge seam at `z = -33.9 m`, and tightly packed `RailDart`s jostled at gate frames. | Prefab & Level Geometry (`rail_dart.tscn`, `L01`, `MultiRoomFacility`) | **FIXED** — Raised `rail_dart.tscn` `break_force_scale` `1.24 -> 1.38`, merged `R3/R4` floor into a single continuous slab (`zero` internal box seam), cleared `R3_AnisoGirder` center climb lane, and spaced `L01` firing-bay darts `0.72 m` apart clear of gate frames (`MultiRoomFacility` Hoarder chatter reduced `4 -> 1`, score `90.82 / 100.0`). |
| **`ISS-18`** *(was `OPEN-02`)* | **Diegetic 3D World-Space Cues on Capability Interlocks (`L01`–`L05`):** Interlock states previously required reading HUD status text when `[H]` HUD was hidden. | Diegetic 3D Visual UX (`level_base.gd`, `level_01..05.gd`) | **FIXED** — Added zero-collider high-emission 3D world-space laser bars, dual spin/cold-flux window beams (`L02`), bare-core flux-sensor duct laser grid & `6 Hz` AC sync bar (`L03`), vertical piezo drop-shaft velocity rails & `28-deg` ramp hoist tilt guides (`L04` / `L05`), and `AND`-gate lock beacons (`L05`). |
