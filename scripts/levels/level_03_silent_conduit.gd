# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 03 (Tier 3): Silent Conduit — Bare-Core Shedding, Cold-Core Stealth & Twin 6 Hz AC Locks.
##
## Physical Capability Gates:
##   1. `l3_vent_duct`: Core spawns inside a 4-plate FerroArmor ring (`1.75 m` latched diameter)
##      in front of a full-room bulkhead pierced ONLY by a `1.28 m` Bare-Core Vent Duct. Without
##      cutting Core flux (`Space`, `no_stealth`), the `1.75 m` armored Core physically wedges
##      against the `1.28 m` duct entrance and cannot enter the Silent Conduit.
##   2. `l3_mine_conduit`: Dual interlocked `ProximityMine` + `PairwiseLureMagnet` corridor
##      requiring `>= 0.45 s` dark stealth dwell within `3.6 m`; any active-flux detonation
##      resets the stealth timer and blasts Core backward (`no_stealth` blocked).
##   3. `l3_twin_ac_locks`: Twin `ACVaultRotor` magnetic turbines inside protective curbs
##      requiring `>= 4.5 rad` synchronous `6.0 Hz` AC rotation (`3` / `Tab`; `no_ac` aligns
##      once `< 1.5 rad` in DC/Pulse and stalls).

var duct_cleared: bool = false
var duct_shutter_passed: bool = false
var mines_disarmed: Array[bool] = [false, false]
var conduit_unlocked: bool = false
var ac_unlocked: bool = false
var extraction_reached: bool = false

var duct_shutter_idx: int = -1
var conduit_gate_idx: int = -1
var vault_gate_idx: int = -1
var mines_l3: Array[RigidBody3D] = []
var lures_l3: Array[RigidBody3D] = []
var mine_init_pos_l3: Array[Vector3] = []
var mine_rings_l3: Array[MeshInstance3D] = []
var stealth_dwell_l3: float = 0.0
var mine_blast_cd_l3: float = 0.0

var rotors_l3: Array[RigidBody3D] = []
var rotor_prev_yaw: Array[float] = [0.0, 0.0]
var rotor_accum_rad: float = 0.0
var duct_laser_top: MeshInstance3D
var duct_laser_mid: MeshInstance3D
var ac_sync_laser: MeshInstance3D

const DUCT_ENTRY := Vector3(0.0, 0.55, 1.15)
const DUCT_EXIT := Vector3(0.0, 0.55, -1.85)
const AC_AIM_POS := Vector3(0.0, 0.55, -13.1)
const EXTRACT_POS := Vector3(0.0, 0.55, -18.8)


func _level_configure() -> void:
	level_id = "L03"
	level_tier = 3
	level_title = "Level 03: Silent Conduit"
	level_subtitle = "Bare-Core Shedding (Space) + Cold-Core Mine Stealth + 6Hz AC Resonance (3/Tab)"
	core_spawn_pos = Vector3(0.0, 0.55, 4.7)
	cam_dist = 15.6
	cam_pitch_deg = 49.0


func _level_build() -> void:
	_spawn_static_box("L3_Floor", Vector3(0.0, -0.4, -7.2), Vector3(11.0, 0.8, 27.6), Vector3.ZERO, Color(0.11, 0.13, 0.18))
	_spawn_static_box("L3_LowSouthWall", Vector3(0.0, 0.30, 6.5), Vector3(11.0, 0.60, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L3_NorthBackWall", Vector3(0.0, 0.9, -20.9), Vector3(11.0, 1.8, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L3_WestWall", Vector3(-5.4, 0.9, -7.2), Vector3(0.4, 1.8, 27.6), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L3_EastWall", Vector3(5.4, 0.9, -7.2), Vector3(0.4, 1.8, 27.6), Vector3.ZERO, Color(0.15, 0.18, 0.24))

	# Stage 1: Pre-Latched Armor Ring around Spawn + Full-Width Wall with 1.28 m Bare-Core Vent Duct!
	var spawn_plates := [
		Vector3(-0.62, 0.42, 4.7), Vector3(0.62, 0.42, 4.7),
		Vector3(0.0, 0.42, 5.32), Vector3(0.0, 0.42, 4.08)
	]
	for i in range(spawn_plates.size()):
		_spawn_level_prefab("ferro_armor", "L3_SpawnClampArmor_%d" % i, spawn_plates[i])

	# Solid Side Bulkheads + Flux-Interlocked Duct Shutter (closes whenever active Core flux is detected near duct!)
	_spawn_static_box("L3_DuctBulkheadW", Vector3(-3.02, 0.75, 0.50), Vector3(4.76, 1.5, 2.6), Vector3.ZERO, Color(0.18, 0.24, 0.33), Color(0.08, 0.48, 0.72))
	_spawn_static_box("L3_DuctBulkheadE", Vector3(3.02, 0.75, 0.50), Vector3(4.76, 1.5, 2.6), Vector3.ZERO, Color(0.18, 0.24, 0.33), Color(0.08, 0.48, 0.72))
	duct_shutter_idx = _spawn_blast_door("L3_DuctFluxShutter", Vector3(0.0, 0.75, 0.50), 1.32, 1.5, Color(0.95, 0.28, 0.18))

	# Stage 2: Dual Interlocked Stealth Mine Conduit (z = -2.0 .. -10.2 m)
	var m_pos := [Vector3(-1.10, 0.35, -5.8), Vector3(1.15, 0.35, -6.8)]
	var l_pos := [Vector3(-1.76, 0.35, -5.8), Vector3(1.81, 0.35, -6.8)]
	for i in range(2):
		mine_init_pos_l3.append(m_pos[i])
		mines_l3.append(_spawn_level_prefab("proximity_mine", "L3_ProximityMine_%d" % i, m_pos[i]))
		lures_l3.append(_spawn_level_prefab("pairwise_lure", "L3_PairwiseLure_%d" % i, l_pos[i]))
		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.42
		cyl.bottom_radius = 1.42
		cyl.height = 0.02
		ring.mesh = cyl
		ring.material_override = _make_mat(Color(1.0, 0.20, 0.16, 0.28), 0.2, 0.5, Color(1.0, 0.15, 0.10), true)
		ring.position = Vector3(m_pos[i].x, 0.03, m_pos[i].z)
		add_child(ring)
		mine_rings_l3.append(ring)

	_spawn_static_box("L3_ConduitFrameW", Vector3(-4.05, 0.9, -10.2), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L3_ConduitFrameE", Vector3(4.05, 0.9, -10.2), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	conduit_gate_idx = _spawn_blast_door("L3_ConduitGate", Vector3(0.0, 0.85, -10.2), 5.4, 1.7, Color(0.88, 0.22, 0.55))

	# Stage 3: Twin 6.0 Hz AC Resonance Turbine Housings (z = -14.4 m) + Vault Gate (z = -16.4 m)
	var r_coords := [Vector3(-1.10, 0.45, -14.4), Vector3(1.10, 0.45, -14.4)]
	for i in range(2):
		var r_rb := _spawn_level_prefab("ac_vault_rotor", "L3_TwinACRotor_%d" % i, r_coords[i])
		r_rb.axis_lock_linear_x = true
		r_rb.axis_lock_linear_y = true
		r_rb.axis_lock_linear_z = true
		r_rb.axis_lock_angular_x = true
		r_rb.axis_lock_angular_z = true
		rotors_l3.append(r_rb)
		rotor_prev_yaw[i] = r_rb.rotation.y

	_spawn_static_box("L3_VaultFrameW", Vector3(-4.05, 0.9, -16.4), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L3_VaultFrameE", Vector3(4.05, 0.9, -16.4), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	vault_gate_idx = _spawn_blast_door("L3_VaultGate", Vector3(0.0, 0.85, -16.4), 5.4, 1.7, Color(0.20, 0.85, 0.65))
	_spawn_pad_ring("L3_ExtractionRing", Vector3(0.0, 0.04, -18.8), 1.18, Color(0.18, 0.95, 0.58))

	# Diegetic 3D Flux-Sensor Laser Grid across Bare-Core Vent Duct + 6 Hz AC Turbine Sync Bar
	duct_laser_top = _spawn_diegetic_laser_bar("L3_DuctLaserTop", Vector3(0.0, 1.02, 1.82), Vector3(1.30, 0.055, 0.055), Color(1.0, 0.18, 0.14))
	duct_laser_mid = _spawn_diegetic_laser_bar("L3_DuctLaserMid", Vector3(0.0, 0.52, 1.82), Vector3(1.30, 0.055, 0.055), Color(1.0, 0.18, 0.14))
	ac_sync_laser = _spawn_diegetic_laser_bar("L3_ACSyncLaser", Vector3(0.0, 1.18, -14.4), Vector3(3.4, 0.07, 0.07), Color(0.75, 0.28, 1.0))


func _level_step(delta: float) -> void:
	mine_blast_cd_l3 = maxf(0.0, mine_blast_cd_l3 - delta)

	# 1. Bare-Core Vent Duct + Active-Flux Interlock Shutter (opens ONLY when Core field is DARK / Stealth!)
	var near_duct := core.global_position.z > -1.4 and core.global_position.z < 3.6
	var flux_silent := (not field.field_enabled) and (field.get_latched_count() == 0)
	if flux_silent and core.global_position.z < 0.42:
		duct_shutter_passed = true
	_set_door_open(duct_shutter_idx, duct_cleared or duct_shutter_passed or (near_duct and flux_silent))
	var pulse_l3 := 0.6 + 0.4 * sin(elapsed_time * 14.0)
	if duct_cleared:
		_set_laser_bar_state(duct_laser_top, Color.BLACK, 0.0, 0.0, false)
		_set_laser_bar_state(duct_laser_mid, Color.BLACK, 0.0, 0.0, false)
	elif flux_silent or duct_shutter_passed:
		_set_laser_bar_state(duct_laser_top, Color(0.20, 0.92, 1.0), 0.28, 1.1, true)
		_set_laser_bar_state(duct_laser_mid, Color(0.20, 0.92, 1.0), 0.28, 1.1, true)
	else:
		_set_laser_bar_state(duct_laser_top, Color(1.0, 0.16, 0.14), 0.90, 2.5 + pulse_l3 * 1.3, true)
		_set_laser_bar_state(duct_laser_mid, Color(1.0, 0.16, 0.14), 0.90, 2.5 + pulse_l3 * 1.3, true)
	if not duct_cleared and duct_shutter_passed and core.global_position.z < -0.95:
		duct_cleared = true
		_award("l3_duct", 300)
		_log_event("GATE 1 Silent Bare-Core Vent Duct traversed!")

	# 2. Interlocked Cold-Core Stealth Mine Conduit
	if duct_cleared and not conduit_unlocked:
		var near_any := false
		for i in range(mines_l3.size()):
			var m_rb := mines_l3[i]
			if m_rb != null and not mines_disarmed[i]:
				var d_core := m_rb.global_position.distance_to(core.global_position)
				if d_core < 3.6:
					near_any = true
				if field.field_enabled and d_core < 1.42 and mine_blast_cd_l3 <= 0.0:
					mine_blast_cd_l3 = 0.75
					mine_detonations += 1
					stealth_dwell_l3 = 0.0
					var push_dir := (core.global_position - m_rb.global_position).normalized()
					push_dir.y = 0.12
					core.apply_central_impulse(push_dir.normalized() * 68.0)
					if vfx != null:
						vfx.spawn_spark_burst(m_rb.global_position, Color(1.0, 0.20, 0.15), 24, 1.7)
					_log_event("ALERT  Active Core flux tripped Mine #%d! Hold [SPACE] Stealth!" % (i + 1))

		if not field.field_enabled and near_any:
			stealth_dwell_l3 += delta
		elif field.field_enabled:
			stealth_dwell_l3 = maxf(0.0, stealth_dwell_l3 - delta * 2.5)

		for i in range(mines_l3.size()):
			if not mines_disarmed[i] and mines_l3[i] != null:
				var pulled := mines_l3[i].global_position.distance_to(mine_init_pos_l3[i])
				var d_lure := mines_l3[i].global_position.distance_to(lures_l3[i].global_position)
				if not field.field_enabled and stealth_dwell_l3 >= 0.42 and (pulled > 0.12 or d_lure < 0.56):
					mines_disarmed[i] = true
					if i < mine_rings_l3.size() and mine_rings_l3[i] != null:
						mine_rings_l3[i].material_override = _make_mat(
							Color(0.15, 0.92, 0.45, 0.30), 0.2, 0.5, Color(0.10, 0.85, 0.40), true
						)
					if audio != null:
						audio.play_mine_disarmed()

		if mines_disarmed[0] or mines_disarmed[1]:
			conduit_unlocked = true
			_set_door_open(conduit_gate_idx, true)
			_award("l3_stealth_mines", 450)
			_log_event("GATE 2 Proximity Mine disarmed via Cold-Core Stealth -> Conduit OPEN!")

	# 3. Twin 6.0 Hz AC Resonance Locks (requires continuous AC mode spin >= 4.5 rad)
	for i in range(rotors_l3.size()):
		var r_rb := rotors_l3[i]
		if r_rb != null:
			var cur_y := r_rb.rotation.y
			var dy := absf(angle_difference(cur_y, rotor_prev_yaw[i]))
			rotor_prev_yaw[i] = cur_y
			if conduit_unlocked and not ac_unlocked and field.field_enabled and field.get_mode() == 2:
				if core.global_position.distance_to(r_rb.global_position) < 3.6:
					rotor_accum_rad += dy
	if conduit_unlocked and not ac_unlocked and rotor_accum_rad >= 4.5:
		ac_unlocked = true
		_set_door_open(vault_gate_idx, true)
		_award("l3_ac_locks", 450)
		_log_event("GATE 3 Twin 6Hz AC Turbines synchronized -> Vault Gate OPEN!")

	if ac_unlocked:
		_set_laser_bar_state(ac_sync_laser, Color(0.18, 0.96, 0.58), 0.0, 0.0, false)
	elif field.field_enabled and field.get_mode() == 2:
		var ac_wave := 0.5 + 0.5 * sin(elapsed_time * TAU * 6.0)
		_set_laser_bar_state(ac_sync_laser, Color(0.82, 0.30, 1.0).lerp(Color(0.20, 0.98, 0.65), ac_wave), 0.90, 3.2, true)
	else:
		_set_laser_bar_state(ac_sync_laser, Color(0.72, 0.24, 0.95), 0.68, 2.0, true)

	# 4. Extraction Ring
	if ac_unlocked and not extraction_reached:
		var d_ext := Vector2(core.global_position.x - EXTRACT_POS.x, core.global_position.z - EXTRACT_POS.z).length()
		if d_ext < 1.30:
			extraction_reached = true
			_award("l3_extract", 350)


func _level_status_line() -> String:
	return "Gates        : Vent Duct: %s | Stealth Dwell: %.2f/0.42s (Hits=%d) | Twin 6Hz AC Rotors: %.1f/4.5 rad" % [
		"CLEARED" if duct_cleared else "1.28m BARE-CORE ONLY",
		stealth_dwell_l3, mine_detonations, rotor_accum_rad
	]


func _level_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "l3_vent_duct",
			"label": "1. Hold [Space] to Shed Latched Armor & Squeeze Bare-Core Through 1.28m Vent Duct",
			"verb": "shed_duct",
			"target_pos": DUCT_EXIT,
			"secondary_pos": DUCT_ENTRY,
			"completed": duct_cleared,
			"priority": 1
		},
		{
			"id": "l3_mine_conduit",
			"label": "2. Hold [Space] Cold-Core Stealth & Nudge Pairwise Lure to Disarm Conduit Mines",
			"verb": "stealth_mine",
			"target_pos": mines_l3[0].global_position if mines_l3.size() > 0 else Vector3(-1.10, 0.35, -5.8),
			"secondary_pos": lures_l3[0].global_position if lures_l3.size() > 0 else Vector3(-1.76, 0.35, -5.8),
			"completed": conduit_unlocked,
			"priority": 2
		},
		{
			"id": "l3_twin_ac_locks",
			"label": "3. Engage 6.0 Hz AC Resonance Mode ([3] / [Tab]) to Synchronize Twin Turbines",
			"verb": "ac_lock",
			"target_pos": AC_AIM_POS,
			"completed": ac_unlocked,
			"priority": 3
		},
		{
			"id": "l3_extract",
			"label": "4. Roll Through Unlocked AC Vault Gate onto North Extraction Ring",
			"verb": "navigate",
			"target_pos": EXTRACT_POS,
			"completed": extraction_reached,
			"priority": 4
		}
	]


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 18.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_stealth",
				"must_block_objective": "l3_vent_duct",
				"capability_label": "Bare-Core Armor Shedding & Cold-Core Stealth (Space)"
			},
			{
				"ablate": "no_ac",
				"must_block_objective": "l3_twin_ac_locks",
				"capability_label": "6.0 Hz AC Resonance Mode (3 / Tab) Continuous Turbine Spin"
			}
		]
	}
