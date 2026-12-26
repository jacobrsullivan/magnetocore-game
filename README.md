# MagnetoCore: Breach & Salvage

> **Play Live in Your Browser (WebAssembly + WebGL2):** [https://magnetocore.vercel.app](https://magnetocore.vercel.app)  
> **Project Showcase & Level Guide (GitHub Pages):** [https://jacobrsullivan.github.io/magnetocore-game/](https://jacobrsullivan.github.io/magnetocore-game/)  
> **MagnetoForce Engine Architecture (`magno-engine`):** [https://jacobrsullivan.github.io/magno-engine/](https://jacobrsullivan.github.io/magno-engine/)

**3D Tactical Magnetic Salvage & Extraction Game** built on the standalone
[`MagnetoForce`](../magno-engine) (`v0.3.0`) GDExtension addon for Godot 4 + Jolt Physics.

- **Export Web Bundle Locally:** `./tools/export_web.sh` (outputs a Vercel-ready `web/` bundle with `COOP/COEP` `SharedArrayBuffer` headers via `export/web_shell.html` and `export/vercel.json`)
- **Vercel Build & Web Telemetry:** `export/vercel/` (`package.json`, `build.mjs`) + `node tools/pack_vercel_bundle.mjs`; wired to **Google Analytics 4** (`G-7D6C54T8HG`, property `571110770`) and **Vercel Web Analytics** (`/_vercel/insights/script.js`), emitting WebAssembly boot timing (`wasm_boot_complete`) and live Godot `JavaScriptBridge` gameplay funnel events (`level_start`, `onboarding_zone_clear`, `objective_clear`, `level_complete`, `ai_autopilot_toggle`) without disrupting `Cross-Origin-Embedder-Policy: require-corp`.

---

## Architecture: Clean Engine / Game Separation

This repository contains **zero C++ code**. It consumes the prebuilt
`addons/magnetoforce/` binary package (`v0.3.0`) solely through:

- **`MagnetoField`** (`Node3D`) properties, spatial queries (`sample_field_at`), CoM trim
  assist (`com_trim_assist`), and Godot signals (`body_latched`, `body_broken`,
  `emitter_budget_culled`).
- **`MagnetoBody`** (`Node`) Inspector properties (`material_class`, `can_latch`,
  `break_force_scale`, `anisotropy`, `moment`, `emitter_strength`, `standalone_emitter`).
- **`scenes/prefabs/` + `scripts/magneto_prefab.gd` + `scripts/prefab_registry.gd` (Track 3):**
  - **14 Reusable `.tscn` Prefabs** split across `scenes/prefabs/modules/` (6 salvage/tactical
    modules covering all playable material classes, including `bismuth_cushion.tscn`
    `MATERIAL_DIAMAGNETIC`, `dipole_lance.tscn`, and `volatile_canister.tscn`) and
    `scenes/prefabs/hazards/` (8 facility hazards, mechanisms, and payloads).
  - Automatically enforces the **`PR-1` Continuous Collision Detection invariant**
    (`continuous_cd = true`) on every dynamic rigid body entering the field.
- **`scenes/multi_room_facility.tscn` + `scripts/multi_room_facility.gd` (Track 3):**
  - Connected **4-Room 3D Facility Campaign** (`z = +6.0 m` to `z = -48.0 m`, vertical span
    `y = -3.0 m` to `y = +1.35 m`) featuring a **Narrow Bare-Core Infiltration Airlock**,
    **`-3.0 m` Vertical Copper Eddy Drop-Shaft**, **Sweeping Repulsor Conveyor & Stealth Mine
    Conduit**, **Cross-Fire Twin-Turret Foundry & Chasm Bridge**, and **Elevated Reactor Vault**.
  - **Per-Room Physics Sleeping:** Manages `74` dynamic `.tscn` prefab bodies across 4 rooms
    while keeping active simulated bodies strictly within `16–42` (`<= 48` mobile budget)
    and preserving compound-latched assemblies across room transitions.
- **`scripts/magneto_workshop.gd` (Track 3):**
  - Persistent **Salvage Workshop & Core Upgrade Hangar** (`[U]`, persisted to
    `user://salvage_profile.cfg` with automatic headless-safe session fallback) allowing
    earned Salvage Credits (`CR`) to upgrade honest `MagnetoField` parameters (**Overwound
    Solenoid**, **Gyroscopic CoM Trim Servos**, **Cryo-Cylinder Hero LUT Core**, and
    **Copper-Fin Eddy Heat Sink**).
- **`scripts/magneto_vfx.gd`**:
  - **Tactical Clean-Room PBR & ACES Filmic Lighting (`configure_tactical_environment`):** Once-baked `ProceduralSkyMaterial` `128px` IBL reflection cubemap (`0.00 ms` runtime cost), ACES filmic tonemapping across Metal `Forward+` and WebGL2 `gl_compatibility`, shadowed key sun (`62 m` sharp cascade) + shadowless cool architectural rim light, and `[F9]` live quality preset toggle (`HIGH` / `BALANCED`).
  - **Shared Triplanar World-Space `ARENA_ARCH_SHADER` + Pooled GPU Materials:** Anti-aliased (`fwidth`) `1.0 m / 0.25 m` tactical floor grid, `2.0 m` recessed wall bays, screen-space geometric edge bevels, `-Y` chasm depth shading, analytical Core contact AO shadow, and **true 3D surface-projected `R_field` (`4.0 m`) electromagnetic waves** conforming to ramps, walls, and cliff lips — driven by 4 global shader uniforms (`[shader_globals]` in `project.godot`), cutting frame triangles by **88%–94%**, unique material RIDs by **44%–68%**, and physics-tick p95 by **50%–92%**.
  - **Segmented Industrial Hardware & 3D Dipole Flux VFX:** Segmented dark-gunmetal blast doors with thin recessed status light strips, radar-sweep proximity mine sensor rings (shifting live to calm dashed stealth-cyan in `[Space]` Ghost Mode), 3D rotating diamond + gyro-ring holographic waypoint beacons, 3D crossed North-to-South dipole meridian flux ribbons, standalone environmental emitter flux halos, 4 pooled zero-CPU GPU shockwave quads, 2-triangle billboard plasma sparks, and high-velocity projectile ribbon wakes (`tools/bench_visual_budget.gd`).
- **`scripts/uat_orientation.gd`**: 10-Step Progressive Single-Object User Orientation & UAT
  Suite (`Step 1` through `Step 10`, covering all 5 material classes) with collapsible HUD
  (`[H]`) and instant toggle (`[M]`) into the Vault campaign or (`[F5]`) 4-Room Facility.
- **`scripts/magneto_audio.gd`**: Real-time procedural `AudioStreamGenerator` synthesizer.
- **`scripts/magneto_hazards.gd` & `scripts/magneto_campaign.gd`**: Turret AI, kinetic slug
  pool, Volatile Canister radial blast shockwaves, Proximity Mine stealth disarm loop,
  Reactor Seed eddy-cooling, and Post-Run Salvage Scoreboard (`S / A / B / C` Rank).
- **`scenes/levels/level_00_onboarding.tscn` + `scenes/levels/level_01..05.tscn` + `scripts/levels/level_00..05.gd` + `scripts/level_base.gd` + `scripts/level_select.gd`:**
  - **Default Entry Experience — `Level 00: Magnetic Proving Grounds` (`run/main_scene`):**
    A connected **6-Zone Progressive Human Onboarding Playground** (`Wake & Snap` -> `Polarity Railgun Arcade` -> `Wrecking Whip Bowling` -> `Ghost Mode Stealth` -> `Copper Feather-Drop & Violet AC Turbine` -> `Sky-Hoist Finale`) with **progressive control disclosure** (unlocking controls one capability at a time with celebratory chimes/toasts, `[F8]` veteran unlock-all), **live-highlighted interactive keycap chips**, and automatic ammo/weight dispensers so new players can never soft-lock.
  - **Clean Human-First HUD (`[H]` 3-Mode Cycle):** Defaults to an uncluttered, resize-proof **Clean Player HUD** (compact Top-Left Magnetic Status Pill + fixed-width Top-Right Goal & Keycap Coach Card + Progress Bar leaving the center 3D arena unobstructed), cycling via `[H]` through `Clean Player HUD` -> `Pro Telemetry HUD` -> `Minimal Cinematic`.
  - **5 Progressive Capability-Gated Campaign Levels (`Tier 1` -> `Tier 5`)** where each level
    physically requires an escalating combination of `MC-CAP-001` capabilities (`L01` Chasm
    Foundry, `L02` Torque & Demolition, `L03` Silent Conduit, `L04` Cryo Drop-Shaft & Hoist,
    and `L05` Master Crucible 3-Room Gauntlet).
  - **In-Game Campaign & Bot UAT Level Selector (`[G]` / `[F7]`):** Chains `L00 -> L01..L05` via
    `[Enter / N]` and jumps across `[0–5]` (`L00`–`L05`), `[6]` `vertical_slice_vault.tscn`,
    and `[7]` `multi_room_facility.tscn`, paired with `[F6]` Live Bot UAT Autopilot.
- **`addons/magneto_playtester/` + `scenes/ai_playtest_suite.tscn` + `scenes/ai_uat_certification.tscn` + `tools/playtest_optimizer.py` + `tools/run_bot_uat.py`:**
  - Game-agnostic companion addon for any game built on `MagnetoForce` (`playtest_observer.gd`,
    `persona_agent.gd`, `parameter_injector.gd`, `visual_critic.gd`, `telemetry_critic.gd`,
    `playtest_runner.gd`, and `uat_certifier.gd`).
  - Drives games exclusively via 60 Hz `PR-2` physical forces/torques across synthetic player
    personas (`skirmisher`, `hoarder`, `novice`) + 8 capability-ablation overrides
    (`no_scavenge`, `no_polarity_flip`, `no_pulse`, `no_tilt`, `no_whip_spin`, `no_stealth`,
    `no_ac`, `no_eddy_brake`), sweeps candidate parameter & level-geometry profiles on a
    `0..100` Composite Playability Scorecard (`tools/playtest_optimizer.py`), and executes
    **Two-Sided Automated Bot UAT Certification** (`tools/run_bot_uat.py`: positive solvability
    + negative capability-ablation anti-bypass proofs + rendered Metal 4.0 PNG keyframes under
    `reports/uat/keyframes/`).

To update the engine addon from a local `magno-engine` build:

```bash
unzip -o ../magno-engine/dist/magnetoforce-addon-v0.3.0.zip -d .
```

---

## Running the Game & Automated Headless Verification

First-time bootstrap (registers the GDExtension and `.tscn` prefabs with Godot):

```bash
godot --headless --editor --quit --path .
```

Launch the game (**`Level 00: Magnetic Proving Grounds` Interactive Onboarding** + **5 Progressive Campaign Levels `L01`–`L05`**; press `G` / `F7` anytime in-game to jump between levels, `H` to cycle `Clean / Pro / Minimal` HUD, or `F6` to watch Live Bot UAT):

```bash
godot --path .
```

Play the **Vault Sandbox & 10-Step Single-Object UAT Suite** interactively:

```bash
godot --path . scenes/vertical_slice_vault.tscn
```

Play the **Connected 4-Room 3D Facility Heist** interactively (or press `F5` / `G` in-game to switch):

```bash
godot --path . scenes/multi_room_facility.tscn
```

Run all automated headless verification suites, the **Multi-Persona AI Playtester**, the **Closed-Loop Optimizer**, and the **Two-Sided 6-Level (`L00`–`L05`) Bot UAT Certifier**:

```bash
godot --headless --path . scenes/levels/level_00_onboarding.tscn
godot --headless --path . scenes/vertical_slice_vault.tscn
godot --headless --path . scenes/multi_room_facility.tscn
godot --headless --path . scenes/levels/level_01_chasm_foundry.tscn
godot --headless --path . scenes/ai_playtest_suite.tscn
python3 tools/playtest_optimizer.py
python3 tools/run_bot_uat.py
```

Launch interactive live AI autopilot directly from the CLI:

```bash
godot --path . scenes/vertical_slice_vault.tscn -- --ai-live
```

---

## Controls (Interactive Mode)

| Key / Input | Action |
|---|---|
| `W A S D` | Drive the `0.5 m` electromagnetic Core (camera-relative on 3D floors & ramps) |
| `Z` / `X` | Orbit 3D Camera horizontally (`cam_yaw`) around the Core |
| `C` / `F` | Adjust 3D Camera Pitch (`24°–68°`) and Zoom Distance (`9.5–23.0 m`) |
| `Arrow Keys` | Tilt the 3D magnetic dipole axis ($\hat{\mathbf{m}}$) in pitch & roll |
| `J` / `L` | Apply spin torque ($\boldsymbol{\omega}$) for Centrifugal Whip throws |
| `Q` | Flip Polarity (`+1` North / `-1` South) — holds `Ferro` armor while firing `PermanentMagnet` rail-darts |
| `E` | Trigger **3× Capacitor Pulse** (`Mode::Pulse` — combines with `Q` for the **Polarity Railgun Volley**) |
| `Space` (hold) | Cut Core field (`field_enabled = false`) — releases clump with tangential momentum $\mathbf{v}_{\text{core}} + \boldsymbol{\omega}\times\mathbf{r}$ and enables Cold-Core Stealth |
| `1` / `2` / `3` | Switch `DC` / `Pulse` / `AC` (`6 Hz` resonance spin) — or purchase Upgrade `1–4` when Workshop is open |
| `[` / `]` | Adjust field strength (`0%` up to Workshop Solenoid cap `100%–155%`) |
| `T` | Toggle CoM Trim Assist (`com_trim_assist`: upgraded `0.74–0.97` vs `0.00`) |
| `U` | Open / Close **Salvage Workshop & Core Upgrade Hangar** (`[1–4]` purchase upgrades) |
| `G` / `F7` | Open / Close **Campaign & Bot UAT Level Selector** (`[0]` Onboarding `L00`, `[1–5]` Levels `L01`–`L05`, `[6]` Vault, `[7]` 4-Room Facility) |
| `F5` | Switch live between **Vault / 10-Step UAT Bay** and **4-Room Connected Facility Heist** |
| `F6` | Cycle **Live AI Persona Autopilot** (`OFF -> SKIRMISHER -> HOARDER -> NOVICE -> OFF`) |
| `F8` | Unlock all progressive controls immediately inside `Level 00` Onboarding |
| `V` | Toggle 3D `MagnetoField` vector & ring debug overlay |
| `P` | Toggle Campaign / Facility Salvage Scoreboard & Rank Report |
| `Enter` / `N` | Advance to the next Single-Object UAT Step (`1 -> 10`) or next Campaign Level (`L00 -> L01 -> ... -> L05`) |
| `Backspace` / `B` | Return to the previous UAT Orientation Step |
| `H` | Cycle HUD Mode (`Clean Player HUD` -> `Pro Telemetry HUD` -> `Minimal Cinematic`) |
| `M` | Toggle between **Single-Object UAT Orientation Mode** and **Full Vault Campaign Mission** |
| `F1` – `F4` | Jump directly to Sector 01–03 (Vault) or Room 01–04 (4-Room Facility) |
| `R` | Reset current UAT step (in UAT Mode) or reload active mission |

---

## Gameplay Capabilities Specification (ASD-STE100 Format)

**Document Reference:** `MC-CAP-001` (Simplified Technical English — ASD-STE100)  
**System:** `MagnetoCore: Breach & Salvage` (Built on `MagnetoForce v0.3.0`)

### 1. System Overview

1.1. The game is a 3D physics action and tactical extraction game.  
1.2. The player controls a spherical magnetic robot (`Core`) with a radius of `0.5 m`, a base mass of `20.0 kg`, and Continuous Collision Detection (`continuous_cd = true`).  
1.3. Every dynamic module and hazard is instantiated from a reusable `.tscn` prefab (`scenes/prefabs/`) with `continuous_cd = true` (`PR-1`).  
1.4. The `MagnetoField` node generates a 3D magnetic dipole field around the `Core` with two concentric zones:
- **Inner Latch Zone (`R_latch = 0.75 m`):** Pulls compatible objects onto the `Core` and locks them into one rigid compound chassis.
- **Outer Field Zone (`R_field = 4.00 m`):** Applies magnetic forces, torques, and eddy-current drag to objects in 3D space.

### 2. Player Controls and Field Modes

2.1. **Movement & Lateral Magnetic Traction (`W, A, S, D`):** Applies a camera-relative linear drive force to the `Core` (scaled with attached chassis mass up to `72 kg` and Workshop Solenoid tier) plus active lateral & reverse velocity traction damping (`lateral_traction_k = 5.4`, scaled with `com_trim_assist`) to eliminate sideways CoM crabbing on turns.  
2.2. **3D Camera Orbit and Zoom (`Z / X`, `C / F`):** Orbits the 3D camera around the `Core` and adjusts pitch (`24°–68°`) and zoom distance.  
2.3. **Dipole Axis Tilt (`Arrow Keys`):** Tilts the 3D magnetic axis ($\hat{\mathbf{m}}$) in pitch and roll (`-1.2 rad` to `+1.2 rad`), visualized by the 3D `TorusMesh` gimbal ring and Crimson North / Cobalt South beacons.  
2.4. **Chassis Spin (`J, L`):** Applies yaw torque (upgradeable via Workshop Trim Servos) to spin the `Core` and all attached objects.  
2.5. **Polarity Flip (`Q`):** Reverses field polarity between **North (`+1`)** and **South (`-1`)**.  
2.6. **Capacitor Pulse (`E` or `2`):** Multiplies the magnetic moment by `3.0x` for `0.25 s`.  
2.7. **AC Resonance Mode (`3` or `Tab`):** Oscillates the magnetic field at `6.0 Hz` ($\cos(2\pi f t)$) to spin permanent-magnet turbine locks.  
2.8. **Cold-Core Stealth (`Spacebar`):** Cuts power to the `Core` field (`field_enabled = false`), releasing all attached objects with tangential velocity ($\mathbf{v}_{\text{core}} + \boldsymbol{\omega} \times \mathbf{r}$).  
2.9. **Center-of-Mass Trim Assist (`T`):** Applies corrective steering torque (`com_trim_assist = 0.74` base, upgradeable to `0.97`) when off-axis modules shift the center of mass.

### 3. Five Material Classes (`PR-3`)

All five `MagnetoForce` material classes are interactive in gameplay and UAT:

| Material Class | Attraction / Repulsion | Torque / Rotation | Special Gameplay Behavior |
|---|---|---|---|
| **1. Ferromagnetic (`MATERIAL_FERRO`)** | **Always attracts** ($\propto \nabla\|\mathbf{B}\|^2$) in both `+1` and `-1` polarity. | Elongated bodies (`anisotropy > 0`) align with $\mathbf{B}$. | Latched Ferro modules act as armor/mass and emit secondary fields (up to `emitter_max = 8`). |
| **2. Permanent Magnet (`MATERIAL_PERMANENT_MAGNET`)** | **Polarity-sensitive:** Attracts on matching pole; **repels** on polarity flip (`Q`). | Dipoles ($\mathbf{m} \times \mathbf{B}$) align with $\mathbf{B}$. | Free magnets exert pairwise forces/torques on nearby magnets and Ferro even when `Core` is OFF. |
| **3. Conductive (`MATERIAL_CONDUCTIVE`, Copper)** | Zero static attraction at rest. | Damps angular spin inside the field. | **Eddy-Current Brake:** Opposes motion perpendicular to $\mathbf{B}$ ($\propto -\|\mathbf{B}\|^2 \mathbf{v}_\perp$), glows amber, and cools `ReactorSeed`. |
| **4. Diamagnetic (`MATERIAL_DIAMAGNETIC`, Bismuth)** | Weakly **repels** down $-\nabla\|\mathbf{B}\|^2$ in **both** `+1` and `-1` polarity. | None. | Iridescent stepped `BismuthCushion` blocks provide low-friction cryo-repulsion bumpers and drop-shaft cushions. |
| **5. Inert (`MATERIAL_INERT`, Concrete)** | Zero magnetic force on the body. | None. | Used for breakable `ConcreteBulkhead` barriers and fixed `standalone_emitter` field rings. |

### 4. Five Signature Gameplay Combos

4.1. **Combo 1 — Polarity Railgun Volley:** Latch `FerroArmor` (`break_force_scale = 2.95`) and `RailDart` permanent magnets (`break_force_scale = 1.24`), then press `Q` + `E` (`3× Pulse`). `FerroArmor` stays locked while `RailDart` projectiles fire outward (`0.80 s` post-break `E-2` `can_latch` refractory cooldown prevents mid-flight re-latching and wall-scrape chatter).  
4.2. **Combo 2 — Centrifugal Whip & Volatile Breach:** Latch heavy armor or a fragile `VolatileCanister` (`break_force_scale = 0.30`), spin up (`J/L`), and cut the field (`Spacebar`) to hurl the payload tangentially through `ConcreteBulkhead` walls or detonate radial shockwaves against turrets.  
4.3. **Combo 3 — Copper Eddy-Current Airbraking & Thermal Cooling:** Descend the `-3.0 m` Vertical Copper Eddy Drop-Shaft with active perpendicular flux for controlled airbraked descent, and pass overheated `ReactorSeed` payloads near `CopperEddyBrake` coils to shed heat.  
4.4. **Combo 4 — AC Resonance Lockpicking:** Engage `6.0 Hz` AC Mode (`3`/`Tab`) near `ACVaultRotor` to drive continuous synchronous rotation (`> 2.5 rad`) and unlock Vault Extraction Pads.  
4.5. **Combo 5 — Cold-Core Stealth & Pairwise Mine Disarm:** Hold `Spacebar` for `>= 0.40 s` within `3.6 m` of `FerroProximityMine` hazards (`1.42 m` active-flux trigger radius; surfaces `[HOLD SPACE: STEALTH!]` HUD alert after 2 detonations) so flux sensors remain dark while nearby `PairwiseLureMagnet` capsules pull and disarm the mines autonomously.

### 5. Reusable `.tscn` Prefab Catalog & 3D Silhouettes (Step A & Track 3)

All 14 dynamic archetypes live under `scenes/prefabs/` (`scripts/magneto_prefab.gd`):

| Prefab Scene (`.tscn`) | Material Class | Jolt `Shape3D` | 3D Visual Silhouette (`ShapeKind`) & Tactical Role |
|---|---|---|---|
| `modules/ferro_armor.tscn` | `Ferro` | `CylinderShape3D` | Octagonal beveled shield disc + `TorusMesh` rim (`2.5 kg`, `break_force_scale = 2.95`, armor + emitter) |
| `modules/rail_dart.tscn` | `PermanentMagnet` | `CapsuleShape3D` | Two-tone conical Crimson North / Cobalt South dart (`1.5 kg`, `break_force_scale = 1.24`, Polarity Railgun ammo) |
| `modules/dipole_lance.tscn` | `Ferro` (`aniso=0.8`) | `BoxShape3D` | Elongated concentrator shaft + copper coils + glowing cyan focus cone (`break_force_scale = 2.0`, `emitter_strength = 42.0`) |
| `modules/volatile_canister.tscn` | `Ferro` | `CylinderShape3D` | Pressurized orange cryo-flux plasma cell (`break_force_scale = 0.30`; detonates `2.6 m` radial blast on shear/impact) |
| `modules/bismuth_cushion.tscn` | `Diamagnetic` | `BoxShape3D` | 3-tier iridescent stepped bismuth hopper crystal (repels in both `+1` and `-1` polarities) |
| `modules/pairwise_lure.tscn` | `PermanentMagnet` | `CylinderShape3D` | Two-tone cylindrical dipole capsule + equatorial stabilizer torus (Cold-Core mine lure) |
| `hazards/security_turret.tscn` | `Ferro` | `CylinderShape3D` | 8-sided base + tracking `TurretSwivelHead` dome + dual railgun barrels (`can_latch = false`) |
| `hazards/turret_slug.tscn` | `Ferro` | `SphereShape3D` | Glowing spherical kinetic slug fired by turrets (`break_force_scale = 1.35`, hidden while pooled; catchable as ablative Core mass) |
| `hazards/aniso_girder.tscn` | `Ferro` (`aniso=0.85`) | `BoxShape3D` | True 3D structural I-beam + cyan `AnisoFluxSpine` (aligns remotely via shape-anisotropy torque) |
| `hazards/concrete_bulkhead.tscn` | `Inert` | `BoxShape3D` | Reinforced concrete barrier with hazard stripe & rebar (breached via Centrifugal Whip / Volatile blast) |
| `hazards/copper_eddy_coil.tscn` | `Conductive` | `CylinderShape3D` | Copper `TorusMesh` induction coil + ceramic core (Lorentz eddy drag & `ReactorSeed` cooling) |
| `hazards/ac_vault_rotor.tscn` | `PermanentMagnet` | `CylinderShape3D` | Two-tone cylindrical magnetic turbine lock + spindle (`6.0 Hz` AC Mode target) |
| `hazards/proximity_mine.tscn` | `Ferro` | `SphereShape3D` | Spiked spherical naval mine + 3 orthogonal contact horns + flux danger ring |
| `hazards/reactor_seed.tscn` | `Ferro` | `SphereShape3D` | Glowing green reactor core inside orthogonal gyroscopic `TorusMesh` rings (`4.0 kg`, `break_force_scale = 3.4`, extraction payload) |

### 6. Multi-Room 3D Facility & Per-Room Physics Sleeping (`scenes/multi_room_facility.tscn`)

6.1. **Room 01 — Bare-Core Ventilation Airlock & Perimeter Armory (`y = 0.0 m`, `z = +6.0 .. -6.0 m`):** Infiltrate through a `1.30 m`-wide duct where only a bare `0.5 m` `Core` fits, scavenge modules, and breach the Armory Turret or Concrete Bulkhead to open `BlastDoor_R1_R2`.  
6.2. **Room 02 — Vertical Copper Eddy Drop-Shaft & Mine Conduit (`y = 0.0 -> -3.0 m`, `z = -6.0 .. -20.0 m`):** Descend a `3.0 m` vertical shaft lined with cross-flux emitters, `CopperEddyCoil` rings, and `BismuthCushion` landing pads; evade the sweeping `AnimatableBody3D` Repulsor Conveyor; and disarm dual `ProximityMine` hazards via Cold-Core Stealth to open `BlastDoor_R2_R3`.  
6.3. **Room 03 — Cross-Fire Twin-Turret Foundry & Chasm Bridge (`y = -3.0 -> -1.5 m`, `z = -20.0 .. -34.0 m`):** Assemble a `45–50+ kg` Siege Clump (exercising the `emitter_max = 8` active emitter cap), detonate `VolatileCanister` cells against flanking Twin Turrets, and align `AnisoSteelGirder` chasm beams to open `BlastDoor_R3_R4`.  
6.4. **Room 04 — High-Flux Reactor Vault & Elevated Extraction Deck (`y = -1.5 -> -0.25 m`, `z = -34.0 .. -48.0 m`):** Eddy-cool the `ReactorSeed`, spin the `ACVaultRotor` at `6.0 Hz`, and climb the `21°` 3D Vault Ramp assisted by the overhead `TorusMesh` Mag-Hoist onto the `UpperExtractionPad`.  
6.5. **Per-Room Physics Sleeping:** Keeps only the active room and nearby open doorway awake (`16–42` active dynamic bodies out of `74` total bodies, `<= 48` budget) while preserving compound-absorbed modules carried on the `Core`.

### 7. Salvage Workshop & Persistent Core Upgrades (`scripts/magneto_workshop.gd`)

Completed runs bank earned Salvage Credits (`CR`) into `user://salvage_profile.cfg`. Opening the Workshop (`[U]`) lets players install four persistent upgrades:
- **`[1]` Overwound Solenoid (Tiers `0–3`):** Raises peak `field.strength` (`100% -> 155%`) and heavy-clump drive thrust (`26.0 -> 34.0`).
- **`[2]` Gyroscopic CoM Trim Servos (Tiers `0–3`):** Upgrades `field.com_trim_assist` (`74% -> 97%`) and spin torque (`28.0 -> 44.0`).
- **`[3]` Cryo-Cylinder Hero LUT Core (Tier `0–1`):** Equips `res://addons/magnetoforce/hero_cylinder.lut` (`PR-14`) from frame 1.
- **`[4]` Copper-Fin Eddy Heat Sink (Tiers `0–3`):** Multiplies `ReactorSeed` copper eddy-cooling (`1.0x -> 2.4x`) and reduces passive thermal buildup (`1.0x -> 0.5x`).

### 8. 10-Step Single-Object UAT Orientation Suite (`scripts/uat_orientation.gd`)

Interactive runs in `vertical_slice_vault.tscn` start in **Single-Object UAT Mode** (`[M]` toggles UAT vs. Full Mission; `[H]` collapses UI):

| UAT Step | Single Active Object Type | Capability Verified |
|---|---|---|
| **Step 1 / 10** | `Core` Sphere Only (+ Target Ring) | 8×4 spherical checker rolling (`WASD`), equatorial yaw spin (`J/L`), independent 3D dipole gimbal tilt (`Arrow Keys`), and 3D Camera Orbit/Zoom (`Z/X`, `C/F`). |
| **Step 2 / 10** | `FerroArmor` Discs Only | Outer `R_field` (`4.0 m`) attraction, inner `R_latch` (`0.75 m`) compound latching, polarity-invariant hold (`Q`), and `Spacebar` release. |
| **Step 3 / 10** | `RailDart` Magnets Only | Two-tone dipole alignment ($\mathbf{m} \times \mathbf{B}$), latching on `+1`, and firing via **Polarity Flip (`Q`) + 3× Pulse (`E`)**. |
| **Step 4 / 10** | `AnisoSteelGirder` I-Beam Only | Shape-anisotropy magnetic torque ($\boldsymbol{\tau}_{\text{aniso}}$, `anisotropy = 0.85`) aligning the steel I-beam remotely. |
| **Step 5 / 10** | `CopperEddyBrake` Coil Only | Conductive Lorentz Eddy-Current drag ($\mathbf{F}_{\text{eddy}} \propto -\|\mathbf{B}\|^2 \mathbf{v}_\perp$) and dynamic amber induction glow. |
| **Step 6 / 10** | `ACVaultRotor` Turbine Only | **6.0 Hz AC Resonance Mode (`3` / `Tab`)** driving continuous synchronous turbine rotation (`> 2.5 rad`). |
| **Step 7 / 10** | `ConcreteBulkhead` (+ 2 `FerroArmor`) | **Centrifugal Whip Breach:** spinning up a latched clump (`J/L`) and cutting the field (`Spacebar`) to smash an inert barrier. |
| **Step 8 / 10** | `FerroProximityMine` + `PairwiseLureMagnet` | **Cold-Core Stealth (`Spacebar`):** cutting Core flux so pairwise magnet-to-magnet attraction disarms the proximity mine. |
| **Step 9 / 10** | `UpperVaultRamp` + `OverheadHoistEmitter` + `ReactorSeed` | **3D Multi-Elevation Traversal:** climbing the `-20°` 3D ramp assisted by the overhead `TorusMesh` hoist emitter (`y = +2.35 m`) onto the `UpperExtractionDeck`. |
| **Step 10 / 10** | `BismuthCushion` Crystal Only | **5th Material Class (`MATERIAL_DIAMAGNETIC`):** verifying outward cryo-repulsion down $-\nabla\|\mathbf{B}\|^2$ under **both** `+1` and `-1` polarities. |

### 9. AI Playtester, Closed-Loop Parameter Optimizer & Visual Critic (`addons/magneto_playtester/`)

9.1. **Universal Perception (`playtest_observer.gd`):** Auto-discovers `MagnetoField` and `Core`, extracts Core/clump telemetry, $K = 16$ egocentric magnetic body descriptors with `sample_field_at()` microtesla probes, and a 16-ray 3D Jolt obstacle/drop-shaft sensor fan.  
9.2. **60 Hz Motor Skills & Personas (`persona_agent.gd`):** Executes `RollTo`, `ScavengeMaterial`, `AimPolarityRailgun`, `SpinCentrifugalWhip`, `EddyBrakeDescent`, `ACResonanceSpin`, and `ColdCoreStealthPass` through real Jolt forces (zero teleportation) across `skirmisher`, `hoarder`, and `novice` personas plus verb-ablation overrides (`no_stealth`, `no_polarity_flip`, `no_ac`).  
9.3. **Automated Telemetry Critic & `0..100` Scorecard (`telemetry_critic.gd`):** Evaluates `R-2` CoM steering drift, `E-2` unintended latch-chatter (`< 0.85 s`), 3D spatial stall/doorway-jam hotspots with collider attribution, `R-4` verb-ablation puzzle bypasses, and `PR-5`/`PR-8` solver budget guardrails, computing a `0..100` Composite Playability Score and writing `reports/playtest_report.md` and `reports/playtest_report.json`.  
9.4. **Closed-Loop Parameter & Geometry Sweeper (`parameter_injector.gd` + `tools/playtest_optimizer.py`):** Injects candidate `MagnetoField`, `.tscn` prefab (`break_force_scale`), and level-geometry overrides (`mine_stealth_dwell_s`, `mine_trigger_radius_m`, `ramp_funnel_width_m`, `doorway_aperture_shift_m`, `camera_low_backwall`), benchmarks all candidates at exact `60 Hz` sub-step physics (`6×` speed), and emits `reports/phase2_optimization_report.md` and `.json`.  
9.5. **3D Camera-Occlusion & Rendered Keyframe Visual Critic (`visual_critic.gd`):** Samples 10 Hz Jolt 3D camera-to-Core wall occlusion, `DipoleAxisRing` clump occlusion, and viewport safe-frame bounds (`10%..90%`), and captures rendered Metal 4.0 PNG keyframes + VLM JSON ground-truth sidecars (`reports/keyframes/kf_01..04.{png,json}`).

### 10. Progressive Onboarding (`L00`), Five Capability-Gated Campaign Levels (`L01`–`L05`) & Two-Sided Bot UAT (`scenes/levels/` & `tools/run_bot_uat.py`)

10.1. Launching the project boots directly into **`Level 00: Magnetic Proving Grounds` (`level_00_onboarding.tscn`)** with the **Clean Player HUD** (`hud_mode = 0`), teaching all 8 capabilities one zone at a time through interactive keycap chips that light up emerald on keypress, progressive control unlocking, forgiving automatic ammo/plate dispensers, and a `+1,000 CR` Graduation Bonus flowing via `[Enter / N]` into `L01`–`L05`.  
10.2. Every level under `scenes/levels/` (`L00`–`L05`) enforces **physical capability gates** verified by `uat_certifier.gd` across **37 automated physics episodes**:
- **Positive Solvability UAT (`12 / 12` PASS):** Both `skirmisher` and `hoarder` personas solve `100%` of objectives on `L00`–`L05` with `0.00 s` stalls, `0` `NaN`/OOB poses, and `2.78%` keyframe camera wall occlusion (`0.00%` off-frame).
- **Negative Capability-Ablation UAT (`25 / 25` PASS):** Disabling each required capability one-by-one proves that the corresponding physical gate stays strictly blocked (`completed == false`, zero unintended physics bypasses).
- **Diegetic 3D World-Space Interlock Cues & Clean 3-Mode `[H]` HUD:** Every progressive level pairs the uncluttered Clean Player HUD (`[H]` cycles `Clean -> Pro Telemetry -> Minimal`) with live high-emission 3D laser interlocks, floor spin-tachometer rings, piezo drop-shaft velocity rails, `6 Hz` AC sync beams, and sky-ramp hoist guides.

| Level Scene (`.tscn`) | Tier | Physical Capability Gates Enforced | Negative Capability Ablations Verified (`BLOCKED`) |
|---|---|---|---|
| `levels/level_00_onboarding.tscn` | `Tier 0` (Default) | 6-Zone Guided Proving Grounds: `>= 27 kg` Golden Scale + Arcade Bullseye Railgun (`Q` + `E`) + Spin-Tachometer Bowling Whip (`J/L` + `Space`) + Ghost Stealth Mine (`Space`) + `-3.6 m` Copper Feather-Drop & Twin `6 Hz` Violet Turbines (`3`) + `26°` Sky-Hoist Finale (`Arrows`) | `no_scavenge`, `no_polarity_flip`, `no_pulse`, `no_whip_spin`, `no_stealth`, `no_eddy_brake`, `no_ac`, `no_tilt` |
| `levels/level_01_chasm_foundry.tscn` | `Tier 1` | `>= 29.5 kg` Compound Ballast Plate + `0.86 m` Chasm Window Polarity Railgun (`Q` + `E` `3×` Pulse onto `0.84 m` North Breaker Tower) | `no_scavenge`, `no_polarity_flip`, `no_pulse` |
| `levels/level_02_torque_demolition.tscn` | `Tier 2` | Equatorial Induction-Caged `AnisoSteelGirder` (`Arrow Keys` 3D Dipole Tilt) + `0.78 m` Slotted Window Centrifugal Whip (`J/L` Spin + `Space` Cut) | `no_tilt`, `no_whip_spin`, `no_stealth` |
| `levels/level_03_silent_conduit.tscn` | `Tier 3` | Flux-Interlocked `1.28 m` Bare-Core Vent Duct (`Space` Armor Shed) + Dual `ProximityMine` Cold-Core Pairwise Lure Disarm + Twin `6.0 Hz` AC Rotors (`3`/`Tab`) | `no_stealth`, `no_ac` |
| `levels/level_04_cryo_hoist.tscn` | `Tier 4` | `-4.0 m` Fragile-Piezo (`< 5.6 m/s`) Copper Eddy Drop-Shaft + `BismuthCushion` Landing + `ReactorSeed` Copper Eddy Cooling (`<= 32%`) + `28°` Cryo-Glass Overhead Mag-Hoist (`Arrow Keys`) | `no_eddy_brake`, `no_tilt` |
| `levels/level_05_master_crucible.tscn` | `Tier 5` | 3-Room `AND`-Locked Master Gauntlet chaining West Chasm Railgun + East Volatile Whip + `-3.6 m` Eddy Shaft + Stealth Mines + Repulsor `6.0 Hz` AC Lock + `28°` Dual Mag-Hoist (`emitter_max = 8`) | `no_polarity_flip`, `no_pulse`, `no_whip_spin`, `no_eddy_brake`, `no_stealth`, `no_ac`, `no_tilt` |
