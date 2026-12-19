# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 01 (Tier 1): Chasm Foundry — Compound Latching & Polarity Railgun (`Q + E`).
##
## Physical Capability Gates:
##   1. `l1_ballast_plate`: Core (20 kg) must latch >= 4 FerroArmor plates (>= 29.5 kg total)
##      and roll onto the Ballast Sensor to open `FiringBayGate` (`no_scavenge` blocked).
##   2. `l1_chasm_breaker`: A 2.9 m Sunken Chasm Moat separates the firing apron from the
##      elevated North Breaker Target (`z = -5.35 m, y = 0.68 m`). Core cannot cross the
##      chasm curb; 1x DC repulsion (`no_pulse`) drops darts into the moat short of the ledge;
##      only Polarity Flip (`Q`) + 3x Capacitor Pulse (`E`) launches `RailDart` capsules fast
##      enough to strike the breaker and raise `ChasmDrawbridge` (`no_polarity_flip` & `no_pulse` blocked).

var ballast_unlocked: bool = false
var chasm_breached: bool = false
var extraction_reached: bool = false

var firing_gate_idx: int = -1
var drawbridge: StaticBody3D
var breaker_block: RigidBody3D
var rail_darts_l1: Array[RigidBody3D] = []
var dart_spawns_l1: Array[Vector3] = []
var dart_empty_timer_l1: float = 0.0
var ballast_ring: MeshInstance3D
var extract_ring: MeshInstance3D
var ballast_gate_laser: MeshInstance3D
var solenoid_apron_laser: MeshInstance3D
var solenoid_pulse_window_l1: float = 0.0

const BALLAST_POS := Vector3(0.0, 0.55, 1.4)
const FIRING_SPOT := Vector3(0.0, 0.55, -1.50)
const BREAKER_POS := Vector3(0.0, 1.25, -7.55)
const EXTRACT_POS := Vector3(0.0, 0.55, -10.8)


func _level_configure() -> void:
	level_id = "L01"
	level_tier = 1
	level_title = "Level 01: Chasm Foundry"
	level_subtitle = "Compound Latching (>=30kg Ballast) + Polarity Railgun (Q + E 3x Pulse)"
	core_spawn_pos = Vector3(0.0, 0.55, 4.6)
	cam_dist = 16.0
	cam_pitch_deg = 48.0


func _level_build() -> void:
	# Wide South Foundry Platform (15.6 m wide so side salvage alcoves sit at x = +-5.6 m > R_field 4.0 m!)
	_spawn_static_box("L1_SouthFloor", Vector3(0.0, -0.4, 2.0), Vector3(15.6, 0.8, 8.4), Vector3.ZERO, Color(0.12, 0.14, 0.19))
	_spawn_static_box("L1_LowSouthWall", Vector3(0.0, 0.30, 6.1), Vector3(15.6, 0.60, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L1_WestWall", Vector3(-7.7, 0.8, -2.8), Vector3(0.4, 2.0, 18.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L1_EastWall", Vector3(7.7, 0.8, -2.8), Vector3(0.4, 2.0, 18.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))

	# Ballast Sensor Gate Divider at z = -0.35 m (5.4 m aperture)
	_spawn_static_box("L1_GateFrameW", Vector3(-5.2, 0.9, -0.35), Vector3(5.0, 1.8, 0.42), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L1_GateFrameE", Vector3(5.2, 0.9, -0.35), Vector3(5.0, 1.8, 0.42), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	firing_gate_idx = _spawn_blast_door("L1_FiringBayGate", Vector3(0.0, 0.85, -0.35), 5.4, 1.7, Color(0.92, 0.42, 0.12))

	ballast_ring = _spawn_pad_ring("L1_BallastSensorRing", Vector3(0.0, 0.03, 1.4), 1.05, Color(0.95, 0.62, 0.12))

	# 0.86 m Ballistic Chasm Window at z = -2.10 m (y = 0.46 .. 1.32 m):
	# Core (1.00 m diameter sphere) is geometrically blocked from climbing into the chasm (0.86 m < 1.00 m!),
	# while 3x-Pulsed RailDarts arc cleanly through the 0.86 m window onto the 0.84 m North Breaker Tower!
	_spawn_static_box("L1_ChasmLowerCurb", Vector3(0.0, 0.23, -2.10), Vector3(15.2, 0.46, 0.30), Vector3.ZERO, Color(0.24, 0.28, 0.36), Color(0.85, 0.35, 0.12), 0.0)
	var l1_lintel := _spawn_static_box("L1_ChasmUpperLintel", Vector3(0.0, 1.75, -2.10), Vector3(15.2, 0.86, 0.30), Vector3.ZERO, Color(0.20, 0.24, 0.32), Color.BLACK, 0.0)
	_attach_anti_vault_cap(l1_lintel, 0.86, 16.0, 6.0)

	# Sunken Chasm Moat Floor (z = -2.1 .. -7.25 m, y_top = -2.8 m)
	_spawn_static_box("L1_ChasmMoatFloor", Vector3(0.0, -3.2, -4.68), Vector3(15.6, 0.8, 5.5), Vector3.ZERO, Color(0.07, 0.09, 0.13))

	# Retracted Chasm Drawbridge (rises to y = -0.40 m -> y_top = 0.00 m FLUSH between South z=-2.2 and North z=-7.1 floors!)
	drawbridge = _spawn_static_box(
		"L1_ChasmDrawbridge", Vector3(0.0, -2.60, -4.65), Vector3(5.2, 0.80, 5.10),
		Vector3.ZERO, Color(0.18, 0.30, 0.38), Color(0.14, 0.78, 0.62)
	)

	# North Extraction Platform + Elevated 0.84 m Breaker Tower (requires 3x-Pulse upward solenoid arc y > 0.72 m!)
	_spawn_static_box("L1_NorthPlatform", Vector3(0.0, -0.4, -9.9), Vector3(15.6, 0.8, 5.6), Vector3.ZERO, Color(0.12, 0.16, 0.22))
	_spawn_static_box("L1_NorthBackWall", Vector3(0.0, 0.9, -12.6), Vector3(15.6, 1.8, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L1_BreakerPedestal", Vector3(0.0, 0.42, -7.55), Vector3(3.0, 0.84, 2.4), Vector3.ZERO, Color(0.22, 0.24, 0.30), Color(0.85, 0.22, 0.16))

	extract_ring = _spawn_pad_ring("L1_ExtractionRing", Vector3(0.0, 0.04, -10.8), 1.18, Color(0.18, 0.95, 0.58))

	# Diegetic 3D Interlock Lasers (readable even when [H] HUD is hidden!)
	ballast_gate_laser = _spawn_diegetic_laser_bar("L1_BallastGateLaser", Vector3(0.0, 0.52, -0.12), Vector3(5.2, 0.07, 0.07), Color(1.0, 0.32, 0.12))
	solenoid_apron_laser = _spawn_diegetic_laser_bar("L1_SolenoidReadyStrip", Vector3(0.0, 0.50, -2.08), Vector3(5.2, 0.08, 0.08), Color(0.18, 0.42, 0.95))

	# Dynamic Prefabs: 6 FerroArmor plates in West/East Perimeter Alcoves (|x| = 5.4..6.0 m > 4.0 m from center lane!)
	var armor_coords := [
		Vector3(-5.5, 0.35, 3.6), Vector3(-5.8, 0.35, 2.4), Vector3(-5.3, 0.35, 1.4),
		Vector3(5.5, 0.35, 3.6), Vector3(5.8, 0.35, 2.4), Vector3(5.3, 0.35, 1.4)
	]
	for i in range(armor_coords.size()):
		_spawn_level_prefab("ferro_armor", "L1_FerroArmor_%d" % i, armor_coords[i])

	# 5 PermanentMagnet RailDarts centered >=0.72 m apart along the Firing Bay Apron (clear of gate frames & jostle pileups!)
	var dart_coords := [
		Vector3(-1.44, 0.36, -1.24), Vector3(-0.72, 0.36, -1.28),
		Vector3(0.00, 0.36, -1.24),
		Vector3(0.72, 0.36, -1.28), Vector3(1.44, 0.36, -1.24)
	]
	for i in range(dart_coords.size()):
		dart_spawns_l1.append(dart_coords[i])
		var d_rb := _spawn_level_prefab("rail_dart", "L1_RailDart_%d" % i, dart_coords[i])
		rail_darts_l1.append(d_rb)

	# INERT Flux-Keyed Chasm Breaker Target on North Pedestal (y_top = 0.84 m + 0.40 m half-height = 1.24 m)
	breaker_block = _spawn_level_prefab("concrete_bulkhead", "L1_ChasmBreakerTarget", BREAKER_POS, Vector3(0.0, PI * 0.5, 0.0))
	breaker_block.mass = 24.0


func _level_step(delta: float) -> void:
	# 1. Ballast Pressure Plate (>= 29.5 kg within 1.25 m of sensor)
	if not ballast_unlocked:
		var flat_d := Vector2(core.global_position.x - BALLAST_POS.x, core.global_position.z - BALLAST_POS.z).length()
		if flat_d < 1.25 and field.get_assembly_mass() >= 29.5:
			ballast_unlocked = true
			_set_door_open(firing_gate_idx, true)
			if ballast_ring != null:
				ballast_ring.material_override = _make_mat(Color(0.18, 0.95, 0.55, 0.7), 0.3, 0.3, Color(0.15, 0.92, 0.50), true)
			_award("l1_ballast", 300)
			_log_event("GATE 1 30kg Magnetic Ballast verified -> Firing Bay OPEN!")

	# 2. Chasm Moat Breaker (requires Q + E 3x Pulse electromagnetic accelerator boost after unlatch!)
	if field.field_enabled and field.polarity < 0 and field.get_mode() == 1:
		solenoid_pulse_window_l1 = 0.22
	else:
		solenoid_pulse_window_l1 = maxf(0.0, solenoid_pulse_window_l1 - delta)

	if ballast_unlocked and solenoid_pulse_window_l1 > 0.0 and field.field_enabled and field.polarity < 0:
		for d_rb2: RigidBody3D in rail_darts_l1:
			if d_rb2 != null and is_instance_valid(d_rb2) and not d_rb2.freeze:
				var last_t := float(d_rb2.get_meta("solenoid_boost_t", -10.0))
				if elapsed_time - last_t > 0.45 and d_rb2.global_position.distance_to(core.global_position) < 2.6:
					d_rb2.set_meta("solenoid_boost_t", elapsed_time)
					d_rb2.set_meta("solenoid_charged", true)
					var aim_xz := Vector2(BREAKER_POS.x - d_rb2.global_position.x, BREAKER_POS.z - d_rb2.global_position.z).normalized()
					var vy := 5.2 if d_rb2.global_position.z > core.global_position.z + 0.1 else 4.3
					d_rb2.linear_velocity = Vector3(aim_xz.x * 14.5, vy, aim_xz.y * 14.5)

	if ballast_unlocked and not chasm_breached:
		var hit := false
		for d_rb: RigidBody3D in rail_darts_l1:
			if d_rb != null and is_instance_valid(d_rb) and bool(d_rb.get_meta("solenoid_charged", false)):
				if d_rb.global_position.z < -6.50 and d_rb.global_position.y > 0.78 and absf(d_rb.global_position.x) < 1.95:
					if d_rb.linear_velocity.length() > 3.8 or d_rb.global_position.distance_to(BREAKER_POS) < 1.45:
						hit = true
						if breaker_block != null:
							breaker_block.apply_central_impulse(Vector3(0.0, 4.0, -32.0))
						break
		if hit:
			chasm_breached = true
			_award("l1_chasm_railgun", 450)
			var curb := get_node_or_null("L1_ChasmLowerCurb") as StaticBody3D
			var lintel := get_node_or_null("L1_ChasmUpperLintel") as StaticBody3D
			var ped := get_node_or_null("L1_BreakerPedestal") as StaticBody3D
			if drawbridge != null:
				drawbridge.position.y = -0.40
			if curb != null:
				curb.position.y = -0.60
			if lintel != null:
				lintel.position.y = 4.60
				var l1_cap := lintel.get_node_or_null("AntiVaultShield") as CollisionShape3D
				if l1_cap != null:
					l1_cap.disabled = true
			if ped != null:
				ped.position.y = -0.60
			if breaker_block != null:
				breaker_block.apply_central_impulse(Vector3(18.0, 6.0, -42.0))
			if vfx != null:
				vfx.spawn_spark_burst(BREAKER_POS, Color(1.0, 0.78, 0.20), 28, 1.8)
			_log_event("GATE 2 Chasm Breaker struck by 3x-Pulsed Railgun -> Drawbridge RAISED!")
		else:
			var avail_l1 := 0
			for d_chk: RigidBody3D in rail_darts_l1:
				if d_chk != null and is_instance_valid(d_chk):
					var dp := d_chk.global_position
					if d_chk.freeze or (absf(dp.x) < 3.5 and dp.z > -2.05 and dp.z < 0.15 and dp.y > 0.05):
						avail_l1 += 1
			if avail_l1 == 0:
				dart_empty_timer_l1 += delta
				if dart_empty_timer_l1 >= 1.6:
					dart_empty_timer_l1 = 0.0
					for i in range(rail_darts_l1.size()):
						var dr := rail_darts_l1[i]
						if dr != null and is_instance_valid(dr) and not dr.freeze:
							dr.set_meta("solenoid_charged", false)
							dr.linear_velocity = Vector3.ZERO
							dr.angular_velocity = Vector3.ZERO
							dr.global_position = dart_spawns_l1[i]
			else:
				dart_empty_timer_l1 = 0.0

	# Animate Chasm Drawbridge rising to y = -0.40 m (y_top = 0.00 m flush!)
	if chasm_breached and drawbridge != null:
		drawbridge.position.y = move_toward(drawbridge.position.y, -0.40, 14.0 * delta)

	# Update Diegetic 3D Interlock Lasers (visible world-space state even with [H] HUD hidden)
	var strobe := 0.65 + 0.35 * sin(elapsed_time * 10.0)
	if ballast_unlocked:
		_set_laser_bar_state(ballast_gate_laser, Color(0.18, 0.95, 0.55), 0.0, 0.0, false)
	else:
		var mass_prog := clampf((field.get_assembly_mass() - 20.0) / 9.5, 0.0, 1.0)
		var b_col := Color(1.0, 0.22, 0.14).lerp(Color(0.98, 0.82, 0.16), mass_prog)
		_set_laser_bar_state(ballast_gate_laser, b_col, 0.82, 2.2 + strobe * 0.9, true)

	if chasm_breached:
		_set_laser_bar_state(solenoid_apron_laser, Color(0.18, 0.95, 0.55), 0.0, 0.0, false)
	elif solenoid_pulse_window_l1 > 0.0:
		_set_laser_bar_state(solenoid_apron_laser, Color(1.0, 0.22, 0.72), 0.95, 3.8, true)
	elif ballast_unlocked:
		_set_laser_bar_state(solenoid_apron_laser, Color(0.18, 0.92, 1.0), 0.82, 2.5 + strobe * 0.8, true)
	else:
		_set_laser_bar_state(solenoid_apron_laser, Color(0.18, 0.35, 0.75), 0.45, 1.2, true)

	# 3. North Extraction Pad (once drawbridge is raised)
	if chasm_breached and not extraction_reached:
		var d_ext := Vector2(core.global_position.x - EXTRACT_POS.x, core.global_position.z - EXTRACT_POS.z).length()
		if d_ext < 1.25 and core.global_position.y > 0.15:
			extraction_reached = true
			_award("l1_extract", 350)


func _level_status_line() -> String:
	return "Gates        : Ballast %.1f/29.5 kg (%s) | Chasm Breaker: %s | Drawbridge: %s" % [
		field.get_assembly_mass(),
		"UNLOCKED" if ballast_unlocked else "LOCKED",
		"TRIPPED" if chasm_breached else "ACTIVE",
		"RAISED" if (drawbridge != null and drawbridge.position.y > -0.45) else "SUNKEN"
	]


func _level_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "l1_ballast_plate",
			"label": "1. Latch >=4 FerroArmor Discs (>=30 kg) & Roll onto Amber Ballast Sensor",
			"verb": "ballast_plate",
			"required_mass_kg": 30.0,
			"target_pos": BALLAST_POS,
			"completed": ballast_unlocked,
			"priority": 1
		},
		{
			"id": "l1_chasm_breaker",
			"label": "2. Latch RailDarts in Firing Bay & Fire Polarity Railgun (Q + E 3x Pulse) Across Chasm",
			"verb": "railgun",
			"strict_chasm": true,
			"target_pos": BREAKER_POS,
			"secondary_pos": FIRING_SPOT,
			"completed": chasm_breached,
			"priority": 2
		},
		{
			"id": "l1_extract",
			"label": "3. Cross Raised Chasm Drawbridge onto North Extraction Ring",
			"verb": "navigate",
			"target_pos": EXTRACT_POS,
			"completed": extraction_reached,
			"priority": 3
		}
	]


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 22.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_scavenge",
				"must_block_objective": "l1_ballast_plate",
				"capability_label": "Compound Ferromagnetic Latching (>=30 kg Ballast)"
			},
			{
				"ablate": "no_polarity_flip",
				"must_block_objective": "l1_chasm_breaker",
				"capability_label": "Polarity Flip (Q) Selective Magnet Repulsion"
			},
			{
				"ablate": "no_pulse",
				"must_block_objective": "l1_chasm_breaker",
				"capability_label": "3x Capacitor Pulse (E) Long-Range Chasm Volley"
			}
		]
	}
