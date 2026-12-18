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
     - *(Optional, Phase 2)* `playtest_apply_tuning(tuning: Dictionary) -> void`
     - *(Optional, Level UAT)* `playtest_get_uat_manifest() -> Dictionary`
3. **12 Motor Skills, 3 Synthetic Personas & 8 Capability Ablations (`persona_agent.gd`):**
   - **Layer 1 Skills (60 Hz Jolt force control, zero teleportation):** `RollTo`,
     `ScavengeMaterial`, `LoadBallastPlate`, `ShedArmorDuct`, `AimPolarityRailgun`,
     `SpinCentrifugalWhip`, `AnisoTorqueAlign`, `CagedAnisoTiltAlign`, `EddyBrakeDescent`,
     `EddyCoolPayload`, `ACResonanceSpin`, `ColdCoreStealthPass`, and `MagHoistClimb`.
   - **Layer 2 Personas:** `"novice"` (no stealth/tilt, reactive polarity flips),
     `"hoarder"` (`45-75+ kg` max-clump stress tester), and `"skirmisher"` (balanced
     speedrunner), plus 8 capability-ablation overrides (`"no_scavenge"`, `"no_polarity_flip"`,
     `"no_pulse"`, `"no_tilt"`, `"no_whip_spin"`, `"no_stealth"`, `"no_ac"`, `"no_eddy_brake"`).
4. **Closed-Loop Parameter & Geometry Injector (`parameter_injector.gd`, Phase 2):**
   - Loads JSON candidate sheets (`--candidate=<path>`) and dynamically applies
     `field_overrides` (`com_trim_assist`, `strength`, `lut_path`, `params_path`),
     `prefab_overrides` (`break_force_scale`, `body_mass`, `emitter_strength`, `anisotropy`),
     and `adapter_tuning` (`playtest_apply_tuning`) at episode startup without C++ edits.
5. **Visual Readability, 3D Camera-Occlusion & Keyframe Critic (`visual_critic.gd`, Phase 2):**
   - Audits 10 Hz Jolt 3D camera-to-Core static wall occlusion, `DipoleAxisRing` clump
     occlusion (`>= 3/4` gimbal beacons obscured), and viewport safe-frame bounds (`10%..90%`).
   - When run with `--capture-keyframes` or `--keyframes-only` (without `--headless`),
     captures high-entropy Metal 4.0 PNG keyframes and VLM JSON ground-truth sidecars
     (`reports/keyframes/kf_01..04.{png,json}`).
6. **Automated Telemetry Critic & `0..100` Composite Scorecard (`telemetry_critic.gd`):**
   - Evaluates 7 diagnostic detectors (`R-2` CoM steering drift, `E-2` latch-chatter,
     3D spatial stall/doorway-jam hotspots with collider names, `R-4` verb-ablation bypass,
     dead-flux/hazard balance, `VisualCritic` readability, and `PR-5`/`PR-8` solver budget
     guardrails) plus a `0..100` **Composite Playability & Feel Scorecard**, emitting
     `reports/playtest_report.md` and `reports/playtest_report.json`.

7. **Two-Sided Automated Level Bot UAT Certifier (`uat_certifier.gd`):**
   - Auto-discovers progressive level scenes (`res://scenes/levels/*.tscn` or `--scenes=...`),
     verifies `100%` positive solvability across personas, runs one negative capability-ablation
     episode per `required_capabilities` entry to prove zero unintended physics bypasses,
     captures rendered Metal 4.0 UAT keyframes (`reports/uat/keyframes/uat_L01..L05.{png,json}`),
     and writes `reports/uat_certification_report.{md,json}`.

## CLI, Optimizer & Two-Sided Bot UAT Usage

```bash
# Fast headless 6-episode playtest & diagnostic scorecard (~9s at 6x 60Hz exact physics)
godot --headless --path . res://scenes/ai_playtest_suite.tscn

# Rendered Metal 4.0 keyframe capture + VLM sidecar export
godot --path . res://scenes/ai_playtest_suite.tscn -- --keyframes-only

# Full multi-candidate closed-loop parameter & level-geometry sweep + keyframe capture
python3 tools/playtest_optimizer.py

# Full Two-Sided 5-Level Capability UAT Matrix + rendered Metal 4.0 level keyframes
python3 tools/run_bot_uat.py
```
