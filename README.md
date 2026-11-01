# MagnetoCore: Breach & Salvage

**Isometric 3D Tactical Magnetic Salvage & Extraction Game** built on the standalone
[`MagnetoForce`](../magno-engine) (`v0.3.0`) GDExtension addon for Godot 4 + Jolt Physics.

## Architecture: Clean Engine / Game Separation

This repository contains **zero C++ code**. It consumes the prebuilt
`addons/magnetoforce/` binary package (`v0.3.0`) solely through:

- **`MagnetoField`** (`Node3D`) properties, spatial queries (`sample_field_at`), CoM trim
  assist (`com_trim_assist`), and Godot signals (`body_latched`, `body_broken`,
  `emitter_budget_culled`).
- **`MagnetoBody`** (`Node`) Inspector properties (`material_class`, `can_latch`,
  `break_force_scale`, `anisotropy`, `moment`, `emitter_strength`, `standalone_emitter`).
- **`scripts/magneto_vfx.gd`**: Ground-projected magnetic field shader (`R_latch = 0.75 m`
  and `R_field = 4.0 m` concentric flux waves, polarity color shift, dipole tilt lobes, and
  stealth ring), two-tone North (Crimson Red) / South (Cobalt Blue) dipole meshes (`R-4`),
  dynamic copper Eddy-Current amber glow (`|B|^2 |v_perp|` via `sample_field_at`), and
  pooled `CPUParticles3D` spark bursts.
- **`scripts/magneto_audio.gd`**: Real-time procedural `AudioStreamGenerator` synthesizer
  producing continuous Core electromagnetic hum (`DC`/`AC`), mass-scaled metallic latch
  clanks, magnetic shear break snaps, turret coilgun shots, and disarm/extraction chimes.
- **`scripts/magneto_hazards.gd`**: Active Security Turret AI (flux-sensing target lock,
  laser sight telegraph, ferromagnetic kinetic slug firing intercepted by the Core's armor
  clump, and breach disablement), Flux-Sensitive Proximity Mine danger ring & Cold-Core
  Pairwise disarm state machine, and Reactor Seed thermal runaway + Copper Eddy-Cooling +
  Vault Extraction Pad loop.
- **`scripts/magneto_campaign.gd`**: 3-Sector Campaign progression (`Sector 01: Perimeter
  Breach`, `Sector 02: Eddy Conduit & Minefield`, `Sector 03: Reactor Seed Extraction`),
  animated 3D Blast Gates, floating 3D Waypoint Beacon, Salvage Credit economy (`CR`),
  Peak Chassis Mass haul bonus, and Post-Run Salvage Scoreboard (`S / A / B / C` Rank).

To update the engine addon from a local `magno-engine` build:

```bash
unzip -o ../magno-engine/dist/magnetoforce-addon-v0.3.0.zip -d .
```

## Running the Vertical Slice (`Sector 04: High-Flux Reactor Vault`)

First-time bootstrap (registers the GDExtension with Godot):

```bash
godot --headless --editor --quit --path .
```

Play interactively (Isometric 3D Diorama Camera + HUD):

```bash
godot --path . scenes/vertical_slice_vault.tscn
```

Run the automated headless verification suite (exercises all 5 signature combos + all
`v0.3` engine features):

```bash
godot --headless --path . scenes/vertical_slice_vault.tscn
```

## Controls (Interactive Mode)

| Key / Input | Action |
|---|---|
| `W A S D` | Roll / drive the `0.5 m` electromagnetic Core |
| `Arrow Keys` | Tilt the magnetic dipole axis ($\hat{\mathbf{m}}$) |
| `J` / `L` | Apply spin torque ($\boldsymbol{\omega}$) for Centrifugal Whip throws |
| `Q` | Flip Polarity (`+1` North / `-1` South) — holds `Ferro` armor while firing `PermanentMagnet` rail-darts |
| `E` | Trigger **3× Capacitor Pulse** (`Mode::Pulse` — combines with `Q` for the **Polarity Railgun Volley**) |
| `Space` (hold) | Cut Core field (`field_enabled = false`) — releases clump with tangential momentum $\mathbf{v}_{\text{core}} + \boldsymbol{\omega}\times\mathbf{r}$ and enables Cold-Core Stealth |
| `1` / `2` / `3` | Switch `DC` / `Pulse` / `AC` (`6 Hz` resonance spin) |
| `[` / `]` | Adjust field strength (`0%` – `100%`) |
| `T` | Toggle CoM Trim Assist (`com_trim_assist`: `0.65` vs `0.00`) |
| `V` | Toggle 3D `MagnetoField` vector & ring debug overlay |
| `P` | Toggle Campaign Salvage Scoreboard & Rank Report |
| `F1` / `F2` / `F3` | Jump directly to Campaign Sector 01 / 02 / 03 |
| `R` | Reset campaign |
