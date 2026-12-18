# MagnetoPlaytester (`addons/magneto_playtester/`)

Reusable **AI Playtesting Personas & Telemetry Design Critic** addon for any Godot 4 + Jolt
game built on [`MagnetoForce`](../../addons/magnetoforce).

## Architecture & Engine/Game Boundary

`addons/magneto_playtester/` contains **zero hardcoded game scripts**. It interacts with any
`MagnetoForce` game through:

1. **Universal `MagnetoField` & Jolt Introspection (`playtest_observer.gd`):**
   - Auto-discovers `MagnetoField` and its `Core` `RigidBody3D`.
   - Extracts Core pose/velocity, `get_assembly_mass()`, `get_assembly_com_local()`,
     `strength`, `polarity`, `mode`, `field_enabled`, dipole axis, emitter/pairwise budgets,
     $K = 16$ egocentric magnetic body descriptors (`material_class`, `can_latch`,
     `break_force_scale`, `anisotropy`, `sample_field_at()`), and a 16-ray 3D Jolt terrain
     & drop-shaft sensor fan.
2. **Thin Duck-Typed Game Adapter (`group: "magneto_playtest_adapter"`):**
   - Any game scene adds its root controller (or a 30-line adapter node) to group
     `"magneto_playtest_adapter"` and implements:
     - `playtest_configure_autonomous(enabled: bool) -> void`
     - `playtest_get_objectives() -> Array[Dictionary]`
     - `playtest_get_penalties() -> Dictionary`
     - `playtest_apply_controls(ctrl: Dictionary, delta: float) -> void`
3. **7 Motor Skills & 3 Synthetic Personas (`persona_agent.gd`):**
   - **Layer 1 Skills (60 Hz Jolt force control, zero teleportation):** `RollTo`,
     `ScavengeMaterial`, `AimPolarityRailgun`, `SpinCentrifugalWhip`, `EddyBrakeDescent`,
     `ACResonanceSpin`, and `ColdCoreStealthPass`.
   - **Layer 2 Personas:** `"novice"` (no stealth/tilt, reactive polarity flips),
     `"hoarder"` (`45-60+ kg` max-clump stress tester), and `"skirmisher"` (balanced
     speedrunner), plus verb-ablation overrides (`"no_stealth"`, `"no_polarity_flip"`,
     `"no_ac"`).
4. **Automated Telemetry Critic (`telemetry_critic.gd`):**
   - Evaluates 6 diagnostic detectors (`R-2` CoM steering drift, `E-2` latch-chatter,
     3D spatial stall/doorway-jam hotspots with collider names, `R-4` verb-ablation bypass,
     dead-flux/hazard balance, and `PR-5`/`PR-8` solver budget guardrails) and emits
     `reports/playtest_report.md` and `reports/playtest_report.json`.
