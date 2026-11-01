# MagnetoCore: Breach & Salvage

**3D Tactical Magnetic Salvage & Extraction Game** built on the standalone
[`MagnetoForce`](../magno-engine) (`v0.3.0`) GDExtension addon for Godot 4 + Jolt Physics.

---

## Architecture: Clean Engine / Game Separation

This repository contains **zero C++ code**. It consumes the prebuilt
`addons/magnetoforce/` binary package (`v0.3.0`) solely through:

- **`MagnetoField`** (`Node3D`) properties, spatial queries (`sample_field_at`), CoM trim
  assist (`com_trim_assist`), and Godot signals (`body_latched`, `body_broken`,
  `emitter_budget_culled`).
- **`MagnetoBody`** (`Node`) Inspector properties (`material_class`, `can_latch`,
  `break_force_scale`, `anisotropy`, `moment`, `emitter_strength`, `standalone_emitter`).
- **`scripts/magneto_vfx.gd`**:
  - **Step A (3D Silhouettes):** 11 purpose-built composite 3D visual builders (`ShapeKind`
    enum) paired with genuine Jolt 3D collision primitives (`SphereShape3D`,
    `CylinderShape3D`, `CapsuleShape3D`, and `BoxShape3D`).
  - **Ground-Projected Magnetic Field Shader (`GroundFieldAura`):** Concentric flux waves at
    `R_latch = 0.75 m` and `R_field = 4.0 m`, polarity color shift, dipole tilt lobes,
    stealth ring, and 3D elevation tracking.
  - **Core 8×4 Spherical Checker-Pattern Shader (`CORE_CHECKER_SHADER_CODE`):** Object-space
    spherical checkerboard (Obsidian Slate & Electric Cyan/Crimson) with a high-contrast
    gold equatorial band and prime-meridian seam so physical sphere rolling (`WASD`) and yaw
    spin (`J/L`) are immediately distinguishable from the independent `MagnetoField` dipole
    gimbal ring (`Arrow Keys`).
  - **3D Dipole Gimbal Ring & Material Readability:** Core 3D `TorusMesh` gimbal with
    Crimson North cone / Cobalt South cylinder beacons, two-tone permanent magnet meshes
    (`R-4`), dynamic Copper Eddy-Current amber glow (`|B|^2 |v_perp|`), and pooled
    `CPUParticles3D` spark bursts.
- **`scripts/uat_orientation.gd`**: 9-Step Progressive Single-Object User Orientation & UAT
  Suite (`Step 1` through `Step 9`) that isolates one object type per step in a clean test
  bay with live UAT pass criteria and instant toggle (`[M]`) into the full Vault campaign.
- **`scripts/magneto_audio.gd`**: Real-time procedural `AudioStreamGenerator` synthesizer
  producing continuous Core electromagnetic hum (`DC`/`AC`), mass-scaled metallic latch
  clanks, magnetic shear break snaps, turret coilgun shots, and disarm/extraction chimes.
- **`scripts/magneto_hazards.gd`**: Active Security Turret AI (flux-sensing target lock,
  articulated 3D `TurretSwivelHead` aiming, laser sight telegraph, spherical ferromagnetic
  kinetic slug pool intercepted by Core armor, and breach disablement), Spiked Naval
  Proximity Mine danger ring & Cold-Core Pairwise disarm state machine, and Gyroscopic
  Reactor Seed thermal runaway + Copper Eddy-Cooling + Dual-Elevation Vault Extraction Pads.
- **`scripts/magneto_campaign.gd`**: 3-Sector Campaign progression (`Sector 01: Perimeter
  Breach`, `Sector 02: Eddy Conduit & Minefield`, `Sector 03: Reactor Seed Extraction`),
  animated 3D Blast Gates, floating 3D Waypoint Beacon, Salvage Credit economy (`CR`),
  Peak Chassis Mass haul bonus, and Post-Run Salvage Scoreboard (`S / A / B / C` Rank).

To update the engine addon from a local `magno-engine` build:

```bash
unzip -o ../magno-engine/dist/magnetoforce-addon-v0.3.0.zip -d .
```

---

## Running the Game & Headless Verification

First-time bootstrap (registers the GDExtension with Godot):

```bash
godot --headless --editor --quit --path .
```

Play interactively (3D Orbital Camera + HUD):

```bash
godot --path . scenes/vertical_slice_vault.tscn
```

Run the automated headless verification suite (exercises all 5 signature combos, all `v0.3`
engine features, Track 1 Steps 1–3, Step A 3D shapes, and Step B 3D multi-elevation
extraction):

```bash
godot --headless --path . scenes/vertical_slice_vault.tscn
```

---

## Controls (Interactive Mode)

| Key / Input | Action |
|---|---|
| `W A S D` | Drive the `0.5 m` electromagnetic Core (camera-relative on 3D floors & ramps) |
| `Z` / `X` | Orbit 3D Camera horizontally (`cam_yaw`) around the Core |
| `C` / `F` | Adjust 3D Camera Pitch (`24°–68°`) and Zoom Distance (`9.5–21.0 m`) |
| `Arrow Keys` | Tilt the 3D magnetic dipole axis ($\hat{\mathbf{m}}$) in pitch & roll |
| `J` / `L` | Apply spin torque ($\boldsymbol{\omega}$) for Centrifugal Whip throws |
| `Q` | Flip Polarity (`+1` North / `-1` South) — holds `Ferro` armor while firing `PermanentMagnet` rail-darts |
| `E` | Trigger **3× Capacitor Pulse** (`Mode::Pulse` — combines with `Q` for the **Polarity Railgun Volley**) |
| `Space` (hold) | Cut Core field (`field_enabled = false`) — releases clump with tangential momentum $\mathbf{v}_{\text{core}} + \boldsymbol{\omega}\times\mathbf{r}$ and enables Cold-Core Stealth |
| `1` / `2` / `3` | Switch `DC` / `Pulse` / `AC` (`6 Hz` resonance spin) |
| `[` / `]` | Adjust field strength (`0%` – `100%`) |
| `T` | Toggle CoM Trim Assist (`com_trim_assist`: `0.65` vs `0.00`) |
| `V` | Toggle 3D `MagnetoField` vector & ring debug overlay |
| `P` | Toggle Campaign Salvage Scoreboard & Rank Report |
| `Enter` / `N` | Advance to the next Single-Object UAT Orientation Step (`1 -> 9`) |
| `Backspace` / `B` | Return to the previous UAT Orientation Step |
| `H` | Collapse / Expand (Hide / Show) the UAT Guide & Telemetry HUD |
| `M` | Toggle between **Single-Object UAT Orientation Mode** and **Full Vault Campaign Mission** |
| `F1` / `F2` / `F3` | Jump directly to Campaign Sector 01 / 02 / 03 |
| `R` | Reset current UAT step (in UAT Mode) or reload campaign |

---

## Gameplay Capabilities Specification (ASD-STE100 Format)

**Document Reference:** `MC-CAP-001` (Simplified Technical English — ASD-STE100)  
**System:** `MagnetoCore: Breach & Salvage` (Built on `MagnetoForce v0.3.0`)

### 1. System Overview

1.1. The game is a 3D physics action game.  
1.2. The player controls a spherical magnetic robot (`Core`).  
1.3. The `Core` has a radius of `0.5 m` and a base mass of `20.0 kg`.  
1.4. The `MagnetoField` node generates a 3D magnetic dipole field around the `Core`.  
1.5. The magnetic field has two concentric zones:
- **Inner Latch Zone (`R_latch = 0.75 m`):** Pulls compatible objects onto the `Core` and locks them into one rigid compound chassis.
- **Outer Field Zone (`R_field = 4.00 m`):** Applies magnetic forces, torques, and eddy-current drag to objects in 3D space.

### 2. Player Controls and Field Modes

2.1. **Movement (`W, A, S, D`):** Applies a linear drive force to the `Core` relative to the current 3D camera yaw angle. The game automatically scales the drive force with the total mass of the attached chassis (`20 kg` to `50+ kg`).  
2.2. **3D Camera Orbit and Zoom (`Z / X`, `C / F`):** Orbits the 3D camera around the `Core` and adjusts camera elevation pitch (`24°` to `68°`) and distance (`9.5 m` to `21.0 m`).  
2.3. **Dipole Axis Tilt (`Arrow Keys`):** Tilts the 3D magnetic axis ($\hat{\mathbf{m}}$) in pitch and roll (`-1.2 rad` to `+1.2 rad`). A 3D `TorusMesh` gimbal ring around the `Core` with a Crimson North cone and Cobalt South cylinder shows the live 3D dipole axis.  
2.4. **Chassis Spin (`J, L`):** Applies yaw torque to spin the `Core` and all attached objects.  
2.5. **Polarity Flip (`Q`):** Reverses the field direction between **North (`+1`, Red)** and **South (`-1`, Blue)**.  
2.6. **Capacitor Pulse (`E` or `2`):** Multiplies the magnetic moment by `3.0x` for `0.25 s`, then decays back to `1.0x`.  
2.7. **AC Resonance Mode (`3` or `Tab`):** Oscillates the magnetic field at `6.0 Hz` ($\cos(2\pi f t)$) to spin permanent-magnet mechanisms.  
2.8. **Cold-Core Stealth (`Spacebar`):** Cuts power to the `Core` field (`field_enabled = false`). All attached objects release immediately and keep their linear and tangential velocity ($\mathbf{v}_{\text{core}} + \boldsymbol{\omega} \times \mathbf{r}$).  
2.9. **Center-of-Mass Trim Assist (`T`):** Applies a corrective steering torque (`com_trim_assist = 0.65`) when heavy attached objects shift the center of mass away from the `Core` center.

### 3. Material Classes and Physical Behaviors

The engine computes forces for five material classes:

| Material Class | Attraction / Repulsion | Torque / Rotation | Special Behavior |
|---|---|---|---|
| **1. Ferromagnetic (`MATERIAL_FERRO`)** | **Always attracts** ($\propto \nabla\|\mathbf{B}\|^2$), for both `+1` and `-1` polarity. | Long objects (`anisotropy > 0`) rotate to align with $\mathbf{B}$. | Latched Ferro objects emit secondary magnetic fields (up to `emitter_max = 8`). |
| **2. Permanent Magnet (`MATERIAL_PERMANENT_MAGNET`)** | **Polarity-sensitive:** Attracts on matching pole; **repels** when the player flips polarity (`Q`). | Dipoles ($\mathbf{m} \times \mathbf{B}$) rotate to align with the field. | Two free magnets attract, repel, and torque each other even when the `Core` field is OFF. |
| **3. Conductive (`MATERIAL_CONDUCTIVE`, Copper)** | No static attraction. | Damps angular spin inside the field. | **Eddy-Current Brake:** Resists movement across field lines ($\mathbf{F}_{\text{eddy}} \propto -\|\mathbf{B}\|^2 \mathbf{v}_\perp$) and glows amber. |
| **4. Diamagnetic (`MATERIAL_DIAMAGNETIC`)** | Weakly **repels** from high-flux regions for all polarities. | None. | Used for low-friction repulsion cushions. |
| **5. Inert (`MATERIAL_INERT`)** | Zero magnetic force on the body itself. | None. | Can act as a fixed wall emitter (`standalone_emitter = true`) or breakable concrete barrier. |

### 4. Five Signature Gameplay Combos

4.1. **Combo 1 — Polarity Railgun Volley:**
- **Procedure:** Attach `FerroArmor` plates (`can_latch = true, break_force_scale = 2.5`) and `RailDart` permanent magnets (`MATERIAL_PERMANENT_MAGNET`). Aim at a target. Press `Q` (Flip Polarity) + `E` (3× Pulse).
- **Result:** Because `Ferro` attraction is squared ($\|\mathbf{B}\|^2$), the armor plates stay locked to the `Core`. Because `PermanentMagnet` force is linear with polarity, the `RailDart` projectiles detach and fire outward at high speed.

4.2. **Combo 2 — Centrifugal Whip Breach:**
- **Procedure:** Attach heavy salvage to the `Core`. Hold `J` or `L` to spin the assembly up to high angular velocity ($\boldsymbol{\omega}$). Press `Spacebar` to cut the field.
- **Result:** The attached objects release and fly tangentially ($\mathbf{v}_{\text{core}} + \boldsymbol{\omega} \times \mathbf{r}$) to smash `Inert` concrete bulkheads (`ConcreteBulkhead`).

4.3. **Combo 3 — Copper Eddy-Current Braking and Thermal Cooling:**
- **Procedure:** Carry the overheated `ReactorSeed` close to `CopperEddyBrake` induction coils while moving across magnetic field lines.
- **Result:** Eddy currents damp kinetic speed and reduce the `ReactorSeed` thermal instability gauge (`0%` to `100%`).

4.4. **Combo 4 — AC Resonance Lockpicking:**
- **Procedure:** Move the `Core` near the `ACVaultRotor` and press `3` (`AC Mode, 6.0 Hz`).
- **Result:** The oscillating field drives continuous torque ($\boldsymbol{\tau} = \mathbf{m} \times \mathbf{B}(t)$) on the rotor. When cumulative rotation exceeds `2.5 rad`, the Vault Extraction Pads unlock.

4.5. **Combo 5 — Cold-Core Stealth & Pairwise Mine Disarm:**
- **Procedure:** Approach the `FerroProximityMine`. Hold `Spacebar` to shut off the `Core` field so the mine's flux sensor (`sample_field_at`) does not trigger. Position the free `PairwiseLureMagnet` near the mine.
- **Result:** Pairwise magnet-to-magnet attraction pulls the mine onto the lure magnet and disarms it safely without `Core` flux.

### 5. Step A: 3D Collision Shapes and Visual Silhouettes

Every gameplay object uses an appropriate Jolt 3D collision shape (`MagnetoBody::sync_to_body()` natively computes volume and bounding radius for `BoxShape3D`, `SphereShape3D`, `CylinderShape3D`, and `CapsuleShape3D`) and a distinct multi-part 3D visual silhouette (`scripts/magneto_vfx.gd`):

| Object | Jolt `Shape3D` | 3D Visual Silhouette (`ShapeKind`) |
|---|---|---|
| `Core` | `SphereShape3D` (`r = 0.50 m`) | Object-space 8×4 spherical checkerboard shader (Obsidian Slate & Electric Cyan/Crimson + gold equatorial seam) + 3D `TorusMesh` dipole gimbal ring + North cone / South cylinder beacons |
| `FerroArmor` | `CylinderShape3D` | Beveled 8-sided octagonal shield disc + `TorusMesh` metallic rim |
| `RailDart` | `CapsuleShape3D` | Aerodynamic two-tone conical/cylindrical dart (Crimson North nose cone + White divider ring + Cobalt South tail cylinder) |
| `SecurityTurret` | `CylinderShape3D` | Armored 8-sided base pedestal + rotating `TurretSwivelHead` dome + dual railgun barrels + laser sight |
| `TurretSlug` | `SphereShape3D` (`r = 0.10 m`) | Glowing spherical ferromagnetic kinetic slug |
| `AnisoSteelGirder` | `BoxShape3D` | True 3D structural I-beam (top flange, bottom flange, vertical web, and glowing cyan `AnisoFluxSpine`) |
| `ConcreteBulkhead` | `BoxShape3D` | Reinforced concrete barrier block with warning stripe and exposed steel rebar rods |
| `CopperEddyBrake` | `CylinderShape3D` | Thick copper `TorusMesh` induction ring + central ceramic core |
| `ACVaultRotor` | `CylinderShape3D` | Two-tone cylindrical magnetic turbine rotor + central axle spindle |
| `PairwiseLureMagnet` | `CylinderShape3D` | Two-tone cylindrical dipole capsule + equatorial `TorusMesh` stabilizer ring |
| `FerroProximityMine` | `SphereShape3D` | Spiked spherical naval mine with 3 orthogonal cylinder contact horns + top beacon + ground danger ring |
| `ReactorSeed` | `SphereShape3D` | Glowing spherical reactor core inside two orthogonal gyroscopic `TorusMesh` containment rings |
| `WallHazardEmitter` / `OverheadHoistEmitter` | `CylinderShape3D` | Industrial `TorusMesh` electromagnetic field ring emitters (`standalone_emitter = true`) |

### 6. Step B: Multi-Elevation 3D Arena Topology

The Vault facility spans multiple 3D elevations (`y = 0.00 m` to `y = +2.45 m`):

6.1. **Sunken Chasm Trench & Bridge Abutment Piers (`z = -3.35 m`):** Flanking structural bridge piers where the `AnisoSteelGirder` I-beam aligns under magnetic torque ($\boldsymbol{\tau}_{\text{aniso}}$).  
6.2. **South Sloped Vault Ramp (`-20°`, `z = 3.65 m`) & Elevated Upper Extraction Deck (`y = +0.80 m`, `z = 5.05 m`):** A 3D ramp climbing from the main vault floor (`y = 0.0 m`) up to the `UpperExtractionDeck` (`y = +0.80 m`), where the elevated `UpperExtractionZonePad` (`y = +0.85 m`) sits (`Core` center elevation reaches `y = 1.35 m`).  
6.3. **Southwest Mag-Climb Ramp (`-28°`, `x = -4.20 m`) & Elevated Overlook Catwalk (`y = +1.20 m`) with Overhead Mag-Hoist Emitter (`y = +2.45 m`):** A steep 3D ramp assisted by an overhead `OverheadHoistEmitter` (`standalone_emitter = true, emitter_strength = 50.0, emitter_axis = +Y`) that pulls ferromagnetic assemblies upward in 3D.  
6.4. **3D Elevation-Tracking Ground Field Aura:** The `GroundFieldAura` shader disc automatically tracks the `Core`'s 3D vertical elevation (`y`) across floors, ramps, and upper decks.

### 7. Campaign Progression & Salvage Economy

7.1. **3-Sector Progression:** Clearing sector objectives opens animated 3D Blast Gates and advances the floating 3D Waypoint Beacon across **Sector 01 (Perimeter Breach)**, **Sector 02 (Eddy Conduit & Minefield)**, and **Sector 03 (Reactor Seed Extraction)**.  
7.2. **Salvage Credits & Rank (`S / A / B / C`):** Players earn Salvage Credits (`CR`) for each breached hazard, disarmed mine, cooled thermal unit, and peak chassis mass hauled, culminating in the Post-Run Salvage Scoreboard (`[P]`).

### 8. Single-Object UAT Orientation Suite (`scripts/uat_orientation.gd`)

Interactive runs start in **Single-Object UAT Orientation Mode** (`[M]` toggles between UAT Mode and the Full Vault Campaign Mission). Each step isolates one object type in a clean bay so the user can test and verify each capability without distractions:

| UAT Step | Single Active Object Type | Capability Verified |
|---|---|---|
| **Step 1 / 9** | `Core` Sphere Only (+ Target Ring) | 8×4 spherical checker rolling (`WASD`), equatorial yaw spin (`J/L`), independent 3D dipole gimbal tilt (`Arrow Keys`), and 3D Camera Orbit/Zoom (`Z/X`, `C/F`). |
| **Step 2 / 9** | `FerroArmor` Discs Only | Outer `R_field` (`4.0 m`) attraction, inner `R_latch` (`0.75 m`) compound latching, polarity-invariant hold (`Q` keeps Ferro attached in both `+1` and `-1`), and `Spacebar` release. |
| **Step 3 / 9** | `RailDart` Magnets Only | Two-tone dipole alignment ($\mathbf{m} \times \mathbf{B}$), latching on `+1`, and firing via **Polarity Flip (`Q`) + 3× Pulse (`E`)**. |
| **Step 4 / 9** | `AnisoSteelGirder` I-Beam Only | Shape-anisotropy magnetic torque ($\boldsymbol{\tau}_{\text{aniso}}$, `anisotropy = 0.85`) aligning the steel I-beam remotely. |
| **Step 5 / 9** | `CopperEddyBrake` Coil Only | Conductive Lorentz Eddy-Current drag ($\mathbf{F}_{\text{eddy}} \propto -\|\mathbf{B}\|^2 \mathbf{v}_\perp$) and dynamic amber induction glow. |
| **Step 6 / 9** | `ACVaultRotor` Turbine Only | **6.0 Hz AC Resonance Mode (`3` / `Tab`)** driving continuous synchronous turbine rotation (`> 2.5 rad`). |
| **Step 7 / 9** | `ConcreteBulkhead` (+ 2 `FerroArmor`) | **Centrifugal Whip Breach:** spinning up a latched clump (`J/L`) and cutting the field (`Spacebar`) to smash an inert barrier. |
| **Step 8 / 9** | `FerroProximityMine` + `PairwiseLureMagnet` | **Cold-Core Stealth (`Spacebar`):** cutting Core flux so pairwise magnet-to-magnet attraction disarms the proximity mine. |
| **Step 9 / 9** | `UpperVaultRamp` + `OverheadHoistEmitter` + `ReactorSeed` | **3D Multi-Elevation Traversal:** climbing the `-20°` 3D ramp assisted by the overhead `TorusMesh` hoist emitter (`y = +2.35 m`) onto the `UpperExtractionDeck` (`y = +0.85 m`). |

