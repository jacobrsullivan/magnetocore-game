# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 02 (Tier 2): Torque & Demolition — Equatorial 3D Dipole Tilt & Centrifugal Whip.
##
## Physical Capability Gates:
##   1. `l2_caged_girder`: `AnisoSteelGirder` rests on a turntable pedestal at `y = 0.55 m`
##      (exact equatorial plane of Core `y = 0.55 m`!) behind a non-magnetic standoff cage
##      (`z = 0.45 m`, girder at `z = -1.15 m`). By Maxwell's dipole field, an un-tilted vertical
##      dipole (`Arrows` unused, `no_tilt`) produces purely vertical `B = (0, -By, 0)` in the
##      equatorial plane -> identically ZERO horizontal yaw torque! Only tilting the 3D dipole
##      axis horizontally (`Arrows`) projects horizontal `B_xz` across the cage to align the I-beam.
##   2. `l2_trench_bulkhead`: Zero `RailDart`s exist in Level 02 (only polarity-invariant
##      `FerroArmor` discs). A `0.58 m` Demolition Trench Curb stops Core `2.0 m` short of a
##      heavy `ConcreteBulkhead` on an elevated plinth (`y = 0.60 m, z = -11.3 m`). Only spinning
##      up (`J/L`, `no_whip_spin` blocked) and cutting Core flux (`Space`, `no_stealth` blocked)
##      hurls `FerroArmor` tangentially over the trench to breach the bulkhead.

var girder_aligned: bool = false
var bulkhead_breached: bool = false
var extraction_reached: bool = false

var cage_gate_idx: int = -1
var exit_gate_idx: int = -1
var caged_girder: RigidBody3D
var girder_init_yaw: float = 0.0
var trench_bulkhead: RigidBody3D
var whip_plates: Array[RigidBody3D] = []
var cage_tilt_laser: MeshInstance3D
var whip_spin_laser: MeshInstance3D
var whip_cold_flux_laser: MeshInstance3D
var stealth_release_window_l2: float = 0.0
var whip_spin_window_l2: float = 0.0
var whip_accum_rad_l2: float = 0.0

const GIRDER_POS := Vector3(0.0, 0.50, -1.45)
const CAGE_STANDOFF := Vector3(0.0, 0.50, 1.15)
const WHIP_STAGE_POS := Vector3(0.0, 0.50, -8.15)
const BULKHEAD_POS := Vector3(0.0, 0.58, -10.85)
const EXTRACT_POS := Vector3(0.0, 0.50, -15.0)


func _level_configure() -> void:
	level_id = "L02"
	level_tier = 2
	level_title = "Level 02: Torque & Demolition"
	level_subtitle = "3D Dipole Tilt (Arrows) Caged Aniso Torque + Centrifugal Whip (J/L + Space)"
	core_spawn_pos = Vector3(0.0, 0.55, 4.2)
	cam_dist = 15.8
	cam_pitch_deg = 48.0


func _level_build() -> void:
	# Main Continuous Arena Floor (z = +6.0 .. -17.5 m, y_top = 0.0 m)
	_spawn_static_box("L2_MainFloor", Vector3(0.0, -0.4, -5.75), Vector3(11.4, 0.8, 23.5), Vector3.ZERO, Color(0.12, 0.14, 0.19))
	_spawn_static_box("L2_LowSouthWall", Vector3(0.0, 0.30, 5.95), Vector3(11.4, 0.60, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L2_NorthBackWall", Vector3(0.0, 0.9, -17.4), Vector3(11.4, 1.8, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L2_WestWall", Vector3(-5.6, 0.9, -5.75), Vector3(0.4, 1.8, 23.5), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L2_EastWall", Vector3(5.6, 0.9, -5.75), Vector3(0.4, 1.8, 23.5), Vector3.ZERO, Color(0.15, 0.18, 0.24))

	# Stage 1: Low-Profile Non-Magnetic Induction Cage (1.05 m tall -> stops Core bounce without occluding camera!)
	_spawn_static_box("L2_CageCurbSouth", Vector3(-1.35, 0.52, 0.55), Vector3(5.9, 1.04, 0.30), Vector3.ZERO, Color(0.20, 0.28, 0.38), Color(0.12, 0.55, 0.82))
	_spawn_static_box("L2_CageWallWest", Vector3(-4.15, 0.52, -1.15), Vector3(0.30, 1.04, 3.5), Vector3.ZERO, Color(0.18, 0.24, 0.32))
	_spawn_static_box("L2_CageWallEast", Vector3(1.45, 0.52, -1.15), Vector3(0.30, 1.04, 3.5), Vector3.ZERO, Color(0.18, 0.24, 0.32))
	_spawn_static_box("L2_CageWallNorth", Vector3(-1.35, 0.52, -2.75), Vector3(5.9, 1.04, 0.30), Vector3.ZERO, Color(0.18, 0.24, 0.32))
	# Clearance Turntable Pedestal (y_top = 0.28 m < girder bottom 0.325 m so Jolt never pins girder in static box overlap!)
	_spawn_static_box("L2_EquatorialPedestal", Vector3(0.0, 0.14, -1.45), Vector3(1.6, 0.28, 1.6), Vector3.ZERO, Color(0.16, 0.22, 0.30), Color(0.10, 0.48, 0.72), 0.0)

	# East Bypass Gate (x = +1.60 .. +5.40 m at z = -2.75 m) unlocked when Caged Girder aligns!
	cage_gate_idx = _spawn_blast_door("L2_EastCageBypassGate", Vector3(3.50, 0.85, -2.75), 3.85, 1.7, Color(0.18, 0.75, 0.95))

	caged_girder = _spawn_level_prefab(
		"aniso_girder", "L2_CagedAnisoGirder", GIRDER_POS,
		Vector3(0.0, deg_to_rad(15.0), 0.0)
	)
	caged_girder.can_sleep = false
	caged_girder.angular_damp = 6.5
	# Constrain girder to rotate purely around its equatorial Y turntable axis
	caged_girder.axis_lock_linear_x = true
	caged_girder.axis_lock_linear_y = true
	caged_girder.axis_lock_linear_z = true
	caged_girder.axis_lock_angular_x = true
	caged_girder.axis_lock_angular_z = true
	girder_init_yaw = caged_girder.rotation.y

	# Stage 2: Demolition Armory (z = -4.2 .. -9.2 m) — 6 FerroArmor discs, ZERO RailDarts!
	var plate_coords := [
		Vector3(2.6, 0.35, -4.8), Vector3(1.2, 0.35, -5.6),
		Vector3(-1.2, 0.35, -5.8), Vector3(1.3, 0.35, -6.6),
		Vector3(-4.2, 0.35, -5.2), Vector3(4.2, 0.35, -5.2),
		Vector3(-4.2, 0.35, -7.2), Vector3(4.2, 0.35, -7.2)
	]
	for i in range(plate_coords.size()):
		var p_rb := _spawn_level_prefab("ferro_armor", "L2_FerroArmor_%d" % i, plate_coords[i])
		whip_plates.append(p_rb)

	# Slotted 0.58 m Vertical Demolition Window at z = -9.35 m:
	# Lower Curb (y = 0..0.30 m) + Overhead Lintel (y = 0.88..1.80 m) -> 1.00 m Core CANNOT climb or pass!
	# Only 0.32 m FerroArmor discs flung at high tangential whip velocity (> 6.0 m/s) fly through the window!
	_spawn_static_box("L2_TrenchStandoffCurb", Vector3(0.0, 0.15, -9.35), Vector3(5.2, 0.30, 0.32), Vector3.ZERO, Color(0.26, 0.24, 0.22), Color(0.88, 0.42, 0.12), 0.0)
	var l2_lintel := _spawn_static_box("L2_TrenchOverheadLintel", Vector3(0.0, 1.23, -9.35), Vector3(5.2, 0.30, 0.32), Vector3.ZERO, Color(0.20, 0.22, 0.28), Color.BLACK, 0.0)
	_attach_anti_vault_cap(l2_lintel, 0.30, 12.0, 6.0)
	_spawn_static_box("L2_AlcoveFrameW", Vector3(-4.10, 0.9, -9.35), Vector3(3.0, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L2_AlcoveFrameE", Vector3(4.10, 0.9, -9.35), Vector3(3.0, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L2_BulkheadPlinth", Vector3(0.0, 0.08, -10.85), Vector3(3.8, 0.16, 1.8), Vector3.ZERO, Color(0.20, 0.22, 0.28))

	trench_bulkhead = _spawn_level_prefab("concrete_bulkhead", "L2_TrenchBulkhead", BULKHEAD_POS)
	trench_bulkhead.mass = 14.0
	trench_bulkhead.linear_damp = 1.6

	# Exit Gate & Ramp over Trench once Bulkhead is smashed!
	_spawn_static_box("L2_ExitFrameW", Vector3(-4.05, 0.9, -12.8), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L2_ExitFrameE", Vector3(4.05, 0.9, -12.8), Vector3(2.7, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	exit_gate_idx = _spawn_blast_door("L2_ExitVaultGate", Vector3(0.0, 0.85, -12.8), 5.4, 1.7, Color(0.95, 0.52, 0.14))
	# Retractable Trench Bridge (rises over the 0.48 m curb once bulkhead is breached)
	_spawn_pad_ring("L2_ExtractionRing", Vector3(0.0, 0.04, -15.2), 1.18, Color(0.18, 0.95, 0.58))

	# Diegetic 3D Interlock Lasers (equatorial tilt bar + dual spin/cold-flux window bars)
	cage_tilt_laser = _spawn_diegetic_laser_bar("L2_CageTiltLaser", Vector3(-1.35, 1.08, 0.55), Vector3(5.6, 0.07, 0.07), Color(1.0, 0.25, 0.16))
	whip_spin_laser = _spawn_diegetic_laser_bar("L2_WhipSpinLaser", Vector3(0.0, 0.88, -9.22), Vector3(5.0, 0.06, 0.06), Color(1.0, 0.22, 0.16))
	whip_cold_flux_laser = _spawn_diegetic_laser_bar("L2_WhipColdFluxLaser", Vector3(0.0, 0.46, -9.22), Vector3(5.0, 0.06, 0.06), Color(1.0, 0.52, 0.12))


func _level_step(delta: float) -> void:
	# 1. Equatorial Caged Aniso Girder: Horizontal Induction Concentrator aligns +X I-beam to North-South (PI/2)!
	if not girder_aligned and caged_girder != null:
		if field.field_enabled and core.global_position.distance_to(GIRDER_POS) < 3.4:
			var m_axis := field.global_basis.y.normalized()
			var horiz_flux := Vector2(m_axis.x, m_axis.z).length()
			if horiz_flux > 0.32:
				caged_girder.sleeping = false
				var diff := angle_difference(caged_girder.rotation.y, PI * 0.5)
				caged_girder.apply_torque(Vector3(0.0, signf(diff) * horiz_flux * 95.0 * field.strength, 0.0))
			else:
				caged_girder.angular_velocity.y *= 0.65
		var yaw_delta := absf(angle_difference(caged_girder.rotation.y, girder_init_yaw))
		if yaw_delta > deg_to_rad(28.0):
			girder_aligned = true
			_set_door_open(cage_gate_idx, true)
			_award("l2_caged_aniso", 350)
			_log_event("GATE 1 Caged Girder torqued %.0f deg via 3D Dipole Tilt -> Gate OPEN!" % rad_to_deg(yaw_delta))

	# 2. Standoff Trench Bulkhead (requires continuous J/L Spin >=2.2 rad + Space Field-Cut Release through the 0.78 m window!)
	if not field.field_enabled:
		stealth_release_window_l2 = 1.60
	else:
		stealth_release_window_l2 = maxf(0.0, stealth_release_window_l2 - delta)

	if absf(core.angular_velocity.y) >= 3.0 and spin_input_window > 0.0:
		whip_spin_window_l2 = 1.80
	else:
		whip_spin_window_l2 = maxf(0.0, whip_spin_window_l2 - delta)

	if girder_aligned and not bulkhead_breached and trench_bulkhead != null:
		var disp := trench_bulkhead.global_position.distance_to(BULKHEAD_POS)
		var high_speed_whip_hit := false
		var valid_whip := stealth_release_window_l2 > 0.0 and whip_spin_window_l2 > 0.0 and spin_input_window > 0.0
		for p_rb: RigidBody3D in whip_plates:
			if p_rb != null and is_instance_valid(p_rb):
				if p_rb.global_position.z < -9.45 and p_rb.linear_velocity.length() > 2.4 and p_rb.global_position.distance_to(trench_bulkhead.global_position) < 2.05:
					high_speed_whip_hit = true
					if valid_whip:
						trench_bulkhead.apply_central_impulse(Vector3(0.0, 3.0, -32.0))
					break
		if valid_whip and (disp > 0.22 or high_speed_whip_hit):
			bulkhead_breached = true
			_set_door_open(exit_gate_idx, true)
			var curb := get_node_or_null("L2_TrenchStandoffCurb") as StaticBody3D
			var lintel := get_node_or_null("L2_TrenchOverheadLintel") as StaticBody3D
			if curb != null:
				curb.position.y = -0.50
			if lintel != null:
				lintel.position.y = 4.20
				var l2_cap := lintel.get_node_or_null("AntiVaultShield") as CollisionShape3D
				if l2_cap != null:
					l2_cap.disabled = true
			if vfx != null:
				vfx.spawn_spark_burst(BULKHEAD_POS, Color(1.0, 0.55, 0.16), 28, 1.8)
			_award("l2_whip_breach", 450)
			_log_event("GATE 2 Trench Bulkhead smashed by Centrifugal Whip -> Vault OPEN!")

	# Update Diegetic 3D Interlock Lasers (readable even with [H] HUD hidden!)
	var m_ax_vis := field.global_basis.y.normalized()
	var h_flux_vis := Vector2(m_ax_vis.x, m_ax_vis.z).length()
	if girder_aligned:
		_set_laser_bar_state(cage_tilt_laser, Color(0.18, 0.95, 0.58), 0.55, 1.6, true)
	elif field.field_enabled and h_flux_vis > 0.32:
		_set_laser_bar_state(cage_tilt_laser, Color(0.16, 0.92, 1.0), 0.90, 3.2, true)
	else:
		_set_laser_bar_state(cage_tilt_laser, Color(1.0, 0.24, 0.16), 0.82, 2.4, true)

	if bulkhead_breached:
		_set_laser_bar_state(whip_spin_laser, Color.BLACK, 0.0, 0.0, false)
		_set_laser_bar_state(whip_cold_flux_laser, Color.BLACK, 0.0, 0.0, false)
	else:
		var spin_ready := whip_spin_window_l2 > 0.0 and spin_input_window > 0.0
		var cold_ready := stealth_release_window_l2 > 0.0
		_set_laser_bar_state(
			whip_spin_laser,
			Color(0.20, 0.98, 0.55) if spin_ready else Color(1.0, 0.20, 0.18),
			0.88, 3.1 if spin_ready else 2.2, true
		)
		_set_laser_bar_state(
			whip_cold_flux_laser,
			Color(0.20, 0.92, 1.0) if cold_ready else Color(1.0, 0.52, 0.12),
			0.35 if cold_ready else 0.85, 1.5 if cold_ready else 2.5, true
		)

	# 3. Extraction Pad
	if bulkhead_breached and not extraction_reached:
		var d_ext := Vector2(core.global_position.x - EXTRACT_POS.x, core.global_position.z - EXTRACT_POS.z).length()
		if d_ext < 1.35:
			extraction_reached = true
			_award("l2_extract", 350)


func _level_status_line() -> String:
	var g_deg := rad_to_deg(absf(angle_difference(caged_girder.rotation.y, girder_init_yaw))) if caged_girder != null else 0.0
	return "Gates        : Caged Girder %.0f/22 deg (%s) | Spin: %.1f rad/s | Trench Bulkhead: %s" % [
		g_deg,
		"ALIGNED" if girder_aligned else "CAGED (TILT ARROWS!)",
		absf(core.angular_velocity.y),
		"SMASHED" if bulkhead_breached else "INTACT (SPIN J/L + SPACE!)"
	]


func _level_get_objectives() -> Array[Dictionary]:
	var pass_gate_done := girder_aligned and core.global_position.z < -3.3
	return [
		{
			"id": "l2_caged_girder",
			"label": "1. Stand at Induction Cage & Tilt 3D Dipole Axis (Arrow Keys) to Torque Caged I-Beam",
			"verb": "caged_aniso",
			"target_pos": GIRDER_POS,
			"secondary_pos": CAGE_STANDOFF,
			"completed": girder_aligned,
			"priority": 1
		},
		{
			"id": "l2_enter_armory",
			"label": "2. Roll Through Unlocked East Bypass Gate into Demolition Armory",
			"verb": "navigate",
			"target_pos": Vector3(3.4, 0.55, -4.2),
			"completed": pass_gate_done,
			"priority": 2
		},
		{
			"id": "l2_trench_bulkhead",
			"label": "3. Latch FerroArmor, Spin Chassis (J/L) & Cut Field (Space) to Whip-Smash Trench Bulkhead",
			"verb": "whip",
			"min_whip_modules": 3,
			"standoff_dist": 1.90,
			"release_range": 3.25,
			"required_spin": 3.4,
			"target_pos": BULKHEAD_POS,
			"secondary_pos": WHIP_STAGE_POS,
			"completed": bulkhead_breached,
			"priority": 3
		},
		{
			"id": "l2_extract",
			"label": "4. Roll Through Breached Bulkhead Gate onto North Extraction Ring",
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
		"par_seconds": 19.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_tilt",
				"must_block_objective": "l2_caged_girder",
				"capability_label": "3D Dipole Gimbal Tilt (Arrow Keys) Equatorial Aniso Torque"
			},
			{
				"ablate": "no_whip_spin",
				"must_block_objective": "l2_trench_bulkhead",
				"capability_label": "Chassis Yaw Spin (J/L) Centrifugal Whip Momentum"
			},
			{
				"ablate": "no_stealth",
				"must_block_objective": "l2_trench_bulkhead",
				"capability_label": "Core Field-Cut Release (Space) Tangential Payload Launch"
			}
		]
	}
