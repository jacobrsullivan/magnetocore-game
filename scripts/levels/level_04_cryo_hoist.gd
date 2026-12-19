# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 04 (Tier 4): Cryo Drop-Shaft & Hoist — Eddy Airbrake, Bismuth Bumpers & 28-deg Mag-Hoist.
##
## Physical Capability Gates:
##   1. `l4_eddy_drop_shaft`: `-4.0 m` Vertical Copper Eddy Drop-Shaft equipped with a Fragile
##      Piezo Landing Hatch (`max safe vertical speed = 5.6 m/s`). Falling unbraked (`no_eddy_brake`)
##      exceeds `6.2 m/s`, tripping a Piezo Impact Fault and returning Core to the upper launch pad.
##      Keeping Core flux ACTIVE induces cross-flux Lorentz eddy airbraking (`< 3.8 m/s`) onto
##      `BismuthCushion` (`MATERIAL_DIAMAGNETIC`) landing pads to unlock `ShaftExitGate`.
##   2. `l4_eddy_seed_cool`: `ReactorSeed` starts at `78%` heat (`+12%/s` passive rise) and
##      cannot unlock the Cryo-Hoist Pad until eddy-cooled `<= 32%` across the `CopperEddyCoil`
##      Heat-Sink Trench (`no_eddy_brake` skips coils and hits `100%` thermal trip).
##   3. `l4_cryo_hoist_extract`: Steep `28-deg` low-friction Cryo-Glass Ramp where unassisted
##      wheel traction slips backward under gravity; tilting the 3D dipole axis (`Arrow Keys`,
##      `no_tilt` blocked) couples with Dual Overhead `TorusMesh` Mag-Hoist Emitters (`960 N`)
##      to hoist Core + `ReactorSeed` onto the Upper Cryo Extraction Deck.

var shaft_soft_landed: bool = false
var seed_cooled_ok: bool = false
var extraction_reached: bool = false

var shaft_gate_idx: int = -1
var shaft_max_fall_speed: float = 0.0
var shaft_peak_drag: float = 0.0

var seed_l4: RigidBody3D
var coils_l4: Array[RigidBody3D] = []
var piezo_rail_w: MeshInstance3D
var piezo_rail_e: MeshInstance3D
var hoist_guide_w: MeshInstance3D
var hoist_guide_e: MeshInstance3D

const SHAFT_TARGET := Vector3(0.0, -3.45, -3.6)
const SEED_SPAWN := Vector3(0.0, -3.55, -10.2)
const COIL_BANK_POS := Vector3(0.0, -3.55, -14.8)
const EXTRACT_POS := Vector3(0.0, -0.82, -26.8)


func _level_configure() -> void:
	level_id = "L04"
	level_tier = 4
	level_title = "Level 04: Cryo Drop-Shaft & Hoist"
	level_subtitle = "Copper Eddy Airbrake + Bismuth Bumpers + Thermal Cooling + 28-deg Mag-Hoist Tilt"
	core_spawn_pos = Vector3(0.0, 0.55, 3.4)
	cam_dist = 16.4
	cam_pitch_deg = 47.0
	seed_instability = 78.0


func _level_build() -> void:
	# Upper Launch Platform (z = +5.2 .. -0.8 m, y_top = 0.0 m) + 26-deg Beveled Drop-Shaft Lip
	_spawn_static_box("L4_UpperLaunchFloor", Vector3(0.0, -0.4, 2.2), Vector3(11.0, 0.8, 6.2), Vector3.ZERO, Color(0.12, 0.14, 0.19))
	_spawn_static_box("L4_LowSouthWall", Vector3(0.0, 0.30, 5.2), Vector3(11.0, 0.60, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L4_ShaftEntryBevel", Vector3(0.0, -0.36, -1.25), Vector3(5.6, 0.20, 1.25), Vector3(-26.0, 0.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.12, 0.55, 0.78))

	# Lower Shaft & Heat-Sink Trench Floor (z = -0.8 .. -29.5 m, y_top = -4.0 m)
	_spawn_static_box("L4_LowerFloor", Vector3(0.0, -4.4, -15.2), Vector3(11.4, 0.8, 29.2), Vector3.ZERO, Color(0.09, 0.12, 0.17))
	_spawn_static_box("L4_ShaftCliffWall", Vector3(0.0, -2.15, -0.8), Vector3(11.0, 3.7, 0.4), Vector3.ZERO, Color(0.14, 0.18, 0.24))
	_spawn_static_box("L4_WestWall", Vector3(-5.6, -1.2, -12.0), Vector3(0.4, 5.6, 35.0), Vector3.ZERO, Color(0.14, 0.17, 0.23))
	_spawn_static_box("L4_EastWall", Vector3(5.6, -1.2, -12.0), Vector3(0.4, 5.6, 35.0), Vector3.ZERO, Color(0.14, 0.17, 0.23))
	_spawn_static_box("L4_NorthBackWall", Vector3(0.0, -1.0, -29.5), Vector3(11.4, 6.0, 0.4), Vector3.ZERO, Color(0.14, 0.17, 0.23))

	# Cross-Shaft High-Flux Emitters + 6 Copper Eddy Coils + 4 Diamagnetic Bismuth Landing Cushions
	_spawn_standalone_emitter("L4_ShaftEmitterW", Vector3(-2.6, -1.8, -3.2), Vector3(0.0, 0.0, 90.0), 62.0, Vector3(1.0, 0.0, 0.0), Color(0.96, 0.54, 0.16))
	_spawn_standalone_emitter("L4_ShaftEmitterE", Vector3(2.6, -1.8, -3.2), Vector3(0.0, 0.0, 90.0), 62.0, Vector3(-1.0, 0.0, 0.0), Color(0.96, 0.54, 0.16))

	for i in range(6):
		var xc := -1.5 + float(i % 3) * 1.5
		var zc := -2.8 - float(i / 3) * 1.3
		_spawn_level_prefab("copper_eddy_coil", "L4_ShaftCoil_%d" % i, Vector3(xc, -3.65, zc))
	for i in range(4):
		_spawn_level_prefab("bismuth_cushion", "L4_LandingBismuth_%d" % i, Vector3(-1.8 + float(i) * 1.2, -3.70, -3.6))

	# Shaft Exit Gate at z = -7.5 m (y_floor = -4.0 m)
	_spawn_static_box("L4_ShaftFrameW", Vector3(-4.15, -3.1, -7.5), Vector3(2.8, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L4_ShaftFrameE", Vector3(4.15, -3.1, -7.5), Vector3(2.8, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	shaft_gate_idx = _spawn_blast_door("L4_ShaftExitGate", Vector3(0.0, -3.15, -7.5), 5.5, 1.7, Color(0.95, 0.52, 0.14))

	# Stage 2: Overheated ReactorSeed + 5-Coil Copper Eddy Heat-Sink Trench (z = -10.2 .. -16.5 m)
	seed_l4 = _spawn_level_prefab("reactor_seed", "L4_ReactorSeed", SEED_SPAWN)
	var coil_coords := [
		Vector3(-1.3, -3.65, -14.0), Vector3(0.0, -3.65, -14.0), Vector3(1.3, -3.65, -14.0),
		Vector3(-0.7, -3.65, -15.4), Vector3(0.7, -3.65, -15.4)
	]
	for i in range(coil_coords.size()):
		coils_l4.append(_spawn_level_prefab("copper_eddy_coil", "L4_HeatSinkCoil_%d" % i, coil_coords[i]))

	# Stage 3: Steep 28-deg Low-Friction Cryo-Glass Ramp (y = -4.0 -> -1.4 m, z = -19.0 .. -24.6 m)
	# Length = 5.9 m at +28 deg -> rise = 5.9 * 0.4695 = 2.77 m; flush into UpperCryoDeck (y_top = -1.38 m)
	_spawn_static_box(
		"L4_CryoGlassRamp", Vector3(0.0, -2.84, -21.95), Vector3(6.8, 0.20, 5.90),
		Vector3(28.0, 0.0, 0.0), Color(0.24, 0.58, 0.82), Color(0.14, 0.68, 0.96), 0.03
	)
	_spawn_static_box(
		"L4_UpperCryoDeck", Vector3(0.0, -2.69, -27.0), Vector3(7.4, 2.62, 4.8),
		Vector3.ZERO, Color(0.14, 0.22, 0.32), Color(0.15, 0.82, 0.58)
	)

	# Dual Overhead Mag-Hoist Standalone Emitters + Tilt-Coupled Hoist Zone
	_spawn_standalone_emitter("L4_OverheadHoist_Lower", Vector3(0.0, -0.45, -21.2), Vector3(28.0, 0.0, 0.0), 85.0, Vector3(0.0, 0.88, -0.47), Color(0.20, 0.90, 1.0))
	_spawn_standalone_emitter("L4_OverheadHoist_Upper", Vector3(0.0, 0.85, -24.2), Vector3(28.0, 0.0, 0.0), 85.0, Vector3(0.0, 0.88, -0.47), Color(0.20, 0.90, 1.0))
	_register_hoist_zone(Vector3(0.0, -2.2, -21.8), 4.6, Vector3(0.0, 0.44, -0.90), 1320.0, -0.70)

	_spawn_pad_ring("L4_CryoExtractionRing", Vector3(0.0, -1.34, -26.8), 1.22, Color(0.18, 0.95, 0.58))

	# Diegetic 3D Piezo Drop-Shaft Velocity Rails + 28-deg Cryo-Ramp Hoist Coupling Guides
	piezo_rail_w = _spawn_diegetic_laser_bar("L4_PiezoRailW", Vector3(-2.75, -1.85, -2.6), Vector3(0.09, 3.4, 0.09), Color(0.98, 0.62, 0.16))
	piezo_rail_e = _spawn_diegetic_laser_bar("L4_PiezoRailE", Vector3(2.75, -1.85, -2.6), Vector3(0.09, 3.4, 0.09), Color(0.98, 0.62, 0.16))
	hoist_guide_w = _spawn_diegetic_laser_bar("L4_HoistGuideW", Vector3(-3.25, -2.72, -21.95), Vector3(0.09, 0.09, 5.8), Color(0.22, 0.55, 0.92), Vector3(28.0, 0.0, 0.0))
	hoist_guide_e = _spawn_diegetic_laser_bar("L4_HoistGuideE", Vector3(3.25, -2.72, -21.95), Vector3(0.09, 0.09, 5.8), Color(0.22, 0.55, 0.92), Vector3(28.0, 0.0, 0.0))


func _level_step(delta: float) -> void:
	var cp := core.global_position

	# 1. Vertical Copper Eddy Drop-Shaft Airbrake & Fragile Piezo Sensor
	if not shaft_soft_landed and cp.z < -0.6 and cp.z > -6.8:
		if cp.y < -0.2 and cp.y > -3.35:
			if field.field_enabled and core.linear_velocity.y < -0.25:
				var drag_f := clampf(-core.linear_velocity.y * 145.0 * field.strength, 0.0, 640.0)
				core.apply_central_force(Vector3(0.0, drag_f, 0.0))
				shaft_peak_drag = maxf(shaft_peak_drag, drag_f)
			shaft_max_fall_speed = maxf(shaft_max_fall_speed, -core.linear_velocity.y)
			# Unbraked free-fall (> 5.6 m/s) trips Fragile Piezo Fault and hoists Core back up!
			if shaft_max_fall_speed > 5.6 and cp.y < -2.1:
				shaft_impact_faults += 1
				shaft_max_fall_speed = 0.0
				shaft_peak_drag = 0.0
				core.linear_velocity = Vector3.ZERO
				core.angular_velocity = Vector3.ZERO
				core.global_position = Vector3(0.0, 0.55, 2.2)
				field.global_position = core.global_position
				if vfx != null:
					vfx.spawn_spark_burst(cp, Color(1.0, 0.22, 0.16), 24, 1.8)
				_log_event("FAULT  Unbraked drop exceeded 5.6 m/s! Keep Core Field ACTIVE to Eddy-Airbrake!")
				return
		if cp.y <= -3.20 and shaft_peak_drag >= 85.0 and shaft_max_fall_speed <= 5.6:
			shaft_soft_landed = true
			_set_door_open(shaft_gate_idx, true)
			_award("l4_eddy_shaft", 400)
			_log_event("GATE 1 Soft Eddy-Braked landing (%.1f m/s, %.0f N drag) -> Trench OPEN!" % [
				shaft_max_fall_speed, shaft_peak_drag
			])

	# 2. ReactorSeed Thermal Runaway & CopperEddyCoil Heat-Sink Cooling
	if shaft_soft_landed and seed_l4 != null and not extraction_reached:
		var near_coils := false
		if field.field_enabled:
			for c_rb: RigidBody3D in coils_l4:
				if c_rb != null and seed_l4.global_position.distance_to(c_rb.global_position) < 2.5:
					near_coils = true
					break
		if near_coils and core.linear_velocity.length() > 0.25:
			var cool_mult: float = workshop.get_cooling_mult() if workshop != null else 1.0
			seed_instability = maxf(12.0, seed_instability - 62.0 * cool_mult * delta)
		else:
			seed_instability = minf(100.0, seed_instability + 10.5 * delta)
		peak_seed_instability = maxf(peak_seed_instability, seed_instability)

		if seed_instability <= 32.0 and not seed_cooled_ok:
			seed_cooled_ok = true
			_award("l4_seed_cool", 400)
			_log_event("GATE 2 ReactorSeed eddy-cooled <=32% -> Cryo-Hoist Extraction ARMED!")
		elif seed_instability >= 99.5 and not seed_cooled_ok:
			# Thermal overload resets Seed back to trench entry at 78% heat
			seed_instability = 78.0
			seed_l4.linear_velocity = Vector3.ZERO
			seed_l4.global_position = SEED_SPAWN
			_log_event("OVERHEAT ReactorSeed hit 100% thermal limit! Sweep across Copper Coils!")

	# 3. 28-deg Low-Friction Cryo-Glass Slip (requires Tilt-Coupled Overhead Mag-Hoist to climb!)
	if cp.z < -18.8 and cp.z > -24.7 and cp.y > -3.75 and cp.y < -1.15:
		var mass_s := clampf(float(field.get_assembly_mass()) / 20.0, 1.0, max_mass_drive_scale)
		core.apply_central_force(Vector3(0.0, -5.0, 34.5) * core.mass * mass_s)
		# Damp pre-ramp coasting momentum if dipole is un-tilted on frictionless cryo-glass
		if Vector2(tilt_pitch, tilt_roll).length() < 0.30 and core.linear_velocity.z < 0.0:
			core.linear_velocity.z *= 0.88

	# Update Diegetic 3D Piezo Shaft Rails & Ramp Hoist Guides (readable even with [H] HUD hidden!)
	var strobe_l4 := 0.55 + 0.45 * sin(elapsed_time * 16.0)
	if shaft_soft_landed:
		_set_laser_bar_state(piezo_rail_w, Color(0.18, 0.95, 0.55), 0.55, 1.8, true)
		_set_laser_bar_state(piezo_rail_e, Color(0.18, 0.95, 0.55), 0.55, 1.8, true)
	elif not field.field_enabled or (-core.linear_velocity.y) > 4.5:
		_set_laser_bar_state(piezo_rail_w, Color(1.0, 0.14, 0.14), 0.95, 2.8 + strobe_l4 * 1.6, true)
		_set_laser_bar_state(piezo_rail_e, Color(1.0, 0.14, 0.14), 0.95, 2.8 + strobe_l4 * 1.6, true)
	else:
		_set_laser_bar_state(piezo_rail_w, Color(0.98, 0.65, 0.16), 0.80, 2.4, true)
		_set_laser_bar_state(piezo_rail_e, Color(0.98, 0.65, 0.16), 0.80, 2.4, true)

	var tilt_coupled := field.field_enabled and Vector2(tilt_pitch, tilt_roll).length() >= 0.30
	var h_col := Color(0.18, 0.98, 0.72) if tilt_coupled else Color(0.24, 0.48, 0.85)
	_set_laser_bar_state(hoist_guide_w, h_col, 0.90 if tilt_coupled else 0.48, 3.2 if tilt_coupled else 1.4, true)
	_set_laser_bar_state(hoist_guide_e, h_col, 0.90 if tilt_coupled else 0.48, 3.2 if tilt_coupled else 1.4, true)

	# 4. Upper Cryo Extraction Pad (requires cooled ReactorSeed present!)
	if shaft_soft_landed and seed_cooled_ok and not extraction_reached and seed_l4 != null:
		var d_core := Vector2(cp.x - EXTRACT_POS.x, cp.z - EXTRACT_POS.z).length()
		var d_seed := seed_l4.global_position.distance_to(EXTRACT_POS)
		if d_core < 1.55 and cp.y > -1.15 and (seed_l4.freeze or d_seed < 2.5):
			extraction_reached = true
			_award("l4_extract", 500)


func _level_status_line() -> String:
	return "Gates        : Drop-Shaft: %s (Faults=%d) | Seed Heat: %3.0f%% (%s) | 28-deg Cryo-Hoist: %s" % [
		"SOFT-LANDED" if shaft_soft_landed else "AIRBRAKE REQUIRED (<5.6 m/s)",
		shaft_impact_faults,
		seed_instability,
		"COOLED" if seed_cooled_ok else "COOL AT COPPER COILS <=32%",
		"EXTRACTED" if extraction_reached else "TILT ARROWS ON RAMP!"
	]


func _level_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "l4_eddy_drop_shaft",
			"label": "1. Descend -4.0m Drop-Shaft with Core Field ACTIVE for Copper Eddy Airbraking (<5.6 m/s)",
			"verb": "eddy_shaft",
			"target_pos": SHAFT_TARGET,
			"completed": shaft_soft_landed,
			"priority": 1
		},
		{
			"id": "l4_eddy_seed_cool",
			"label": "2. Latch Overheated ReactorSeed (78%) & Sweep Across Copper Coils Until Heat <=32%",
			"verb": "eddy_cool",
			"target_pos": COIL_BANK_POS,
			"secondary_pos": seed_l4.global_position if seed_l4 != null else SEED_SPAWN,
			"completed": seed_cooled_ok,
			"priority": 2
		},
		{
			"id": "l4_cryo_hoist_extract",
			"label": "3. Tilt 3D Dipole Axis (Arrow Keys) Under Overhead Mag-Hoist to Climb 28-deg Cryo-Ramp",
			"verb": "hoist_climb",
			"target_pos": EXTRACT_POS,
			"secondary_pos": seed_l4.global_position if seed_l4 != null else SEED_SPAWN,
			"completed": extraction_reached,
			"priority": 3
		}
	]


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 20.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_eddy_brake",
				"must_block_objective": "l4_eddy_drop_shaft",
				"capability_label": "Active Cross-Flux Copper Eddy-Current Drop-Shaft Airbraking"
			},
			{
				"ablate": "no_tilt",
				"must_block_objective": "l4_cryo_hoist_extract",
				"capability_label": "3D Dipole Tilt Coupling with Overhead Mag-Hoist on 28-deg Cryo-Ramp"
			}
		]
	}
