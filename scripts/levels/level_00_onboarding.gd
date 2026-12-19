# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 00 (Tier 0 — Onboarding): Magnetic Proving Grounds — Progressive Goal-Driven Tutorial.
##
## Introduces controls, magnetic toys, and physics capabilities ONE AT A TIME across 6 short,
## rewarding, forgiving zones with live keycap coaching, diegetic 3D light feedback, and
## automatic ammo/weight dispensers so new human players can never soft-lock:
##   Zone 1 (`z1_snap_scale`)     : `[WASD]` Roll & Snap — Gather glowing FerroArmor discs onto the Golden Scale (`>=27 kg`).
##   Zone 2 (`z2_arcade_railgun`) : `[Q] + [E]` Polarity Railgun — Blast 3 Neon Arcade Bullseye Pylons across the gallery moat.
##   Zone 3 (`z3_whip_bowling`)   : `[J/L] + [Space]` Wrecking Whip — Spin up on the Floor Tachometer & smash 3 Bowling Pins.
##   Zone 4 (`z4_ghost_mine`)     : `Hold [Space]` Ghost Stealth — Go dark so the cyan Decoy Lure safely disarms a Sleeping Mine.
##   Zone 5 (`z5a/z5b`)           : Passive Copper Feather-Drop (`<5.3 m/s`) + `[3]` `6 Hz` AC Wave Violet Turbine Key.
##   Zone 6 (`z6_sky_hoist`)      : `[Arrow Keys]` 3D Sky-Hoist — Snap the Emerald Reactor Seed & ride the Sky-Ramp to Graduation!

var z1_scale_done: bool = false
var z2_railgun_done: bool = false
var z2_bridge_crossed: bool = false
var z3_bowling_done: bool = false
var z4_stealth_done: bool = false
var z5a_feather_done: bool = false
var z5b_turbine_done: bool = false
var z6_graduated: bool = false

var gate_z1_idx: int = -1
var gate_z3_idx: int = -1
var gate_z4_idx: int = -1
var gate_z5_idx: int = -1

var gallery_bridge: StaticBody3D
var scale_ring: MeshInstance3D
var scale_laser: MeshInstance3D
var arcade_laser: MeshInstance3D
var tacho_ring: MeshInstance3D
var whip_spin_laser: MeshInstance3D
var whip_release_laser: MeshInstance3D
var mine_danger_ring: MeshInstance3D
var piezo_rail_w: MeshInstance3D
var piezo_rail_e: MeshInstance3D
var ac_sync_laser: MeshInstance3D
var hoist_guide_w: MeshInstance3D
var hoist_guide_e: MeshInstance3D

var z2_darts: Array[RigidBody3D] = []
var z2_dart_spawns: Array[Vector3] = []
var z2_pylons: Array[RigidBody3D] = []
var z2_bullseye_rings: Array[MeshInstance3D] = []
var z2_solenoid_window: float = 0.0
var z2_ammo_empty_timer: float = 0.0

var z3_plates: Array[RigidBody3D] = []
var z3_plate_spawns: Array[Vector3] = []
var z3_pins: Array[RigidBody3D] = []
var z3_release_window: float = 0.0
var z3_spin_window: float = 0.0
var z3_plate_reset_timer: float = 0.0

var z4_mine: RigidBody3D
var z4_lure: RigidBody3D
var z4_mine_init_pos: Vector3
var z4_stealth_dwell: float = 0.0
var z4_boop_cd: float = 0.0

var z5_max_fall_speed: float = 0.0
var z5_peak_drag: float = 0.0
var z5_rotors: Array[RigidBody3D] = []
var z5_rotor_prev_yaw: Array[float] = [0.0, 0.0]
var z5_rotor_accum_rad: float = 0.0

var z6_seed: RigidBody3D

const SCALE_POS := Vector3(0.0, 0.55, 1.15)
const FIRING_SPOT := Vector3(0.0, 0.55, -1.55)
const ARCADE_TARGET_POS := Vector3(0.0, 1.25, -7.35)
const BRIDGE_EXIT_POS := Vector3(0.0, 0.55, -9.80)
const WHIP_STAGE_POS := Vector3(0.0, 0.55, -12.60)
const BOWLING_PIN_POS := Vector3(0.0, 0.58, -15.70)
const MINE_SPAWN_POS := Vector3(-0.95, 0.35, -20.80)
const LURE_SPAWN_POS := Vector3(-1.61, 0.35, -20.80)
const SHAFT_TARGET := Vector3(0.0, -3.05, -26.90)
const AC_AIM_POS := Vector3(0.0, -3.05, -30.30)
const SEED_SPAWN_POS := Vector3(0.0, -3.15, -34.60)
const EXTRACT_POS := Vector3(0.0, -0.68, -42.80)


func _level_configure() -> void:
	level_id = "L00"
	level_tier = 0
	level_title = "Proving Grounds: Magnetic Onboarding"
	level_subtitle = "Progressive 6-Zone Playground — Snap, Railgun, Whip, Ghost, Feather-Drop & Sky-Hoist"
	core_spawn_pos = Vector3(0.0, 0.55, 4.50)
	cam_dist = 14.4
	cam_pitch_deg = 46.5

	# Progressive Control Disclosure: start with ONLY [WASD] Rolling so new players aren't overwhelmed!
	unlocked_controls = {
		"drive": true,
		"polarity": false,
		"pulse": false,
		"spin": false,
		"stealth": false,
		"ac": false,
		"tilt": false,
		"workshop": false
	}


func _level_build() -> void:
	# =========================================================================
	# ZONE 1 (z = +5.8 .. -0.35 m) & ZONE 2 APRON (z = -0.35 .. -2.35 m)
	# =========================================================================
	_spawn_static_box("L0_Z1Z2Floor", Vector3(0.0, -0.4, 1.75), Vector3(14.8, 0.8, 8.4), Vector3.ZERO, Color(0.12, 0.15, 0.21))
	_spawn_static_box("L0_SouthRim", Vector3(0.0, 0.32, 5.85), Vector3(14.8, 0.64, 0.4), Vector3.ZERO, Color(0.15, 0.19, 0.26), Color.BLACK, 0.0)
	var w12_w := _spawn_static_box("L0_Z1Z2WestWall", Vector3(-7.3, 0.85, -1.5), Vector3(0.4, 1.9, 15.2), Vector3.ZERO, Color(0.15, 0.19, 0.26), Color.BLACK, 0.0)
	var w12_e := _spawn_static_box("L0_Z1Z2EastWall", Vector3(7.3, 0.85, -1.5), Vector3(0.4, 1.9, 15.2), Vector3.ZERO, Color(0.15, 0.19, 0.26), Color.BLACK, 0.0)
	_add_perimeter_tall_cap(w12_w, 1.9, 15.2)
	_add_perimeter_tall_cap(w12_e, 1.9, 15.2)

	# Spawn Cradle Ring + Glowing Floor Guide Strips pointing to West/East Magnetic Supply Pods
	_spawn_pad_ring("L0_CoreCradleRing", Vector3(0.0, 0.03, 4.50), 0.92, Color(0.16, 0.88, 1.0))
	_spawn_pad_ring("L0_WestArmorPodRing", Vector3(-5.0, 0.03, 2.60), 1.35, Color(0.20, 0.86, 1.0))
	_spawn_pad_ring("L0_EastArmorPodRing", Vector3(5.0, 0.03, 2.60), 1.35, Color(0.20, 0.86, 1.0))
	_spawn_diegetic_laser_bar("L0_GuideStripW", Vector3(-2.5, 0.03, 3.55), Vector3(3.4, 0.03, 0.10), Color(0.16, 0.85, 1.0), Vector3(0.0, 22.0, 0.0))
	_spawn_diegetic_laser_bar("L0_GuideStripE", Vector3(2.5, 0.03, 3.55), Vector3(3.4, 0.03, 0.10), Color(0.16, 0.85, 1.0), Vector3(0.0, -22.0, 0.0))

	# 6 FerroArmor Discs inside West/East Supply Pods (|x| >= 4.75 m > R_field 4.0 m so no_scavenge stays at 20 kg!)
	var z1_armor_coords := [
		Vector3(-4.75, 0.35, 3.25), Vector3(-5.25, 0.35, 2.60), Vector3(-4.75, 0.35, 1.95),
		Vector3(4.75, 0.35, 3.25), Vector3(5.25, 0.35, 2.60), Vector3(4.75, 0.35, 1.95)
	]
	for i in range(z1_armor_coords.size()):
		_spawn_level_prefab("ferro_armor", "L0_Z1Armor_%d" % i, z1_armor_coords[i])

	scale_ring = _spawn_pad_ring("L0_GoldenScaleRing", Vector3(0.0, 0.035, 1.15), 1.12, Color(0.98, 0.72, 0.16))
	_spawn_static_box("L0_Gate1FrameW", Vector3(-5.30, 0.9, -0.35), Vector3(4.2, 1.8, 0.42), Vector3.ZERO, Color(0.16, 0.21, 0.29), Color.BLACK, 0.0)
	_spawn_static_box("L0_Gate1FrameE", Vector3(5.30, 0.9, -0.35), Vector3(4.2, 1.8, 0.42), Vector3.ZERO, Color(0.16, 0.21, 0.29), Color.BLACK, 0.0)
	gate_z1_idx = _spawn_blast_door("L0_GateZ1", Vector3(0.0, 0.85, -0.35), 6.4, 1.7, Color(0.96, 0.64, 0.14))
	scale_laser = _spawn_diegetic_laser_bar("L0_ScaleLaser", Vector3(0.0, 0.52, -0.12), Vector3(6.1, 0.07, 0.07), Color(1.0, 0.38, 0.14))

	# =========================================================================
	# ZONE 2 — POLARITY RAILGUN ARCADE GALLERY (z = -0.35 .. -7.8 m)
	# =========================================================================
	_spawn_static_box("L0_ArcadeLowerCurb", Vector3(0.0, 0.23, -2.35), Vector3(14.4, 0.46, 0.30), Vector3.ZERO, Color(0.22, 0.27, 0.36), Color(0.18, 0.62, 0.95), 0.0)
	var arc_lintel := _spawn_static_box("L0_ArcadeUpperLintel", Vector3(0.0, 1.75, -2.35), Vector3(14.4, 0.86, 0.30), Vector3.ZERO, Color(0.19, 0.24, 0.32), Color.BLACK, 0.0)
	_attach_anti_vault_cap(arc_lintel, 0.86, 15.6, 6.0)
	_spawn_static_box("L0_GalleryMoatFloor", Vector3(0.0, -3.0, -4.68), Vector3(14.8, 0.8, 4.9), Vector3.ZERO, Color(0.07, 0.09, 0.14))
	gallery_bridge = _spawn_static_box(
		"L0_GalleryDrawbridge", Vector3(0.0, -2.40, -4.65), Vector3(5.2, 0.80, 4.55),
		Vector3.ZERO, Color(0.16, 0.32, 0.40), Color(0.16, 0.85, 0.66)
	)
	arcade_laser = _spawn_diegetic_laser_bar("L0_ArcadeReadyLaser", Vector3(0.0, 0.50, -2.30), Vector3(5.2, 0.08, 0.08), Color(0.18, 0.52, 1.0))

	var dart_coords := [
		Vector3(-1.44, 0.36, -1.36), Vector3(-0.72, 0.36, -1.42),
		Vector3(0.00, 0.36, -1.36),
		Vector3(0.72, 0.36, -1.42), Vector3(1.44, 0.36, -1.36)
	]
	for i in range(dart_coords.size()):
		z2_dart_spawns.append(dart_coords[i])
		z2_darts.append(_spawn_level_prefab("rail_dart", "L0_ArcadeDart_%d" % i, dart_coords[i]))

	# =========================================================================
	# ZONE 3 (z = -6.95 .. -17.3 m) & ZONE 4 (z = -17.3 .. -24.6 m) FLOOR
	# =========================================================================
	_spawn_static_box("L0_Z3Z4Floor", Vector3(0.0, -0.4, -15.80), Vector3(12.8, 0.8, 17.8), Vector3.ZERO, Color(0.11, 0.14, 0.20))
	var w34_w := _spawn_static_box("L0_Z3Z4WestWall", Vector3(-6.3, 0.9, -15.80), Vector3(0.4, 1.9, 17.8), Vector3.ZERO, Color(0.15, 0.19, 0.26), Color.BLACK, 0.0)
	var w34_e := _spawn_static_box("L0_Z3Z4EastWall", Vector3(6.3, 0.9, -15.80), Vector3(0.4, 1.9, 17.8), Vector3.ZERO, Color(0.15, 0.19, 0.26), Color.BLACK, 0.0)
	_add_perimeter_tall_cap(w34_w, 1.9, 17.8)
	_add_perimeter_tall_cap(w34_e, 1.9, 17.8)

	# Elevated 0.84 m Arcade Target Shelf + 3 Bullseye Pylons at z = -7.35 m
	_spawn_static_box("L0_ArcadePedestal", Vector3(0.0, 0.42, -7.35), Vector3(3.8, 0.84, 2.0), Vector3.ZERO, Color(0.22, 0.24, 0.32), Color(0.92, 0.24, 0.38))
	var pylon_xs := [-1.05, 0.0, 1.05]
	for i in range(pylon_xs.size()):
		var px := float(pylon_xs[i])
		var py_rb := _spawn_level_prefab("concrete_bulkhead", "L0_ArcadePylon_%d" % i, Vector3(px, 1.25, -7.35), Vector3(0.0, PI * 0.5, 0.0))
		py_rb.mass = 12.0
		z2_pylons.append(py_rb)
		var ring := _spawn_pad_ring("L0_BullseyeRing_%d" % i, Vector3(px, 1.32, -6.92), 0.38, Color(1.0, 0.30, 0.46))
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		z2_bullseye_rings.append(ring)

	# Zone 3: Spin-Tachometer Floor Ring + 6 FerroArmor Bowling Weights + Slotted Window + 3 Bowling Pins
	tacho_ring = _spawn_pad_ring("L0_SpinTachometerRing", Vector3(0.0, 0.035, -12.60), 1.42, Color(0.98, 0.56, 0.16))
	var bowling_plate_coords := [
		Vector3(-2.3, 0.35, -10.5), Vector3(2.3, 0.35, -10.5),
		Vector3(-1.5, 0.35, -11.7), Vector3(1.5, 0.35, -11.7),
		Vector3(-3.3, 0.35, -12.7), Vector3(3.3, 0.35, -12.7)
	]
	for i in range(bowling_plate_coords.size()):
		z3_plate_spawns.append(bowling_plate_coords[i])
		z3_plates.append(_spawn_level_prefab("ferro_armor", "L0_WhipPlate_%d" % i, bowling_plate_coords[i]))

	_spawn_static_box("L0_BowlingCurb", Vector3(0.0, 0.15, -14.25), Vector3(5.4, 0.30, 0.32), Vector3.ZERO, Color(0.26, 0.24, 0.22), Color(0.92, 0.46, 0.14), 0.0)
	var bowl_lintel := _spawn_static_box("L0_BowlingLintel", Vector3(0.0, 1.23, -14.25), Vector3(5.4, 0.30, 0.32), Vector3.ZERO, Color(0.20, 0.23, 0.30), Color.BLACK, 0.0)
	_attach_anti_vault_cap(bowl_lintel, 0.30, 13.6, 6.0)
	_spawn_static_box("L0_BowlingFrameW", Vector3(-4.45, 0.9, -14.25), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	_spawn_static_box("L0_BowlingFrameE", Vector3(4.45, 0.9, -14.25), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	_spawn_static_box("L0_BowlingPlinth", Vector3(0.0, 0.08, -15.70), Vector3(3.8, 0.16, 1.6), Vector3.ZERO, Color(0.20, 0.22, 0.29))

	var pin_xs := [-0.88, 0.0, 0.88]
	for i in range(pin_xs.size()):
		var pin_rb := _spawn_level_prefab("concrete_bulkhead", "L0_BowlingPin_%d" % i, Vector3(float(pin_xs[i]), 0.58, -15.70))
		pin_rb.mass = 11.0
		pin_rb.linear_damp = 1.4
		z3_pins.append(pin_rb)

	whip_spin_laser = _spawn_diegetic_laser_bar("L0_WhipSpinLaser", Vector3(0.0, 0.88, -14.12), Vector3(5.2, 0.06, 0.06), Color(1.0, 0.24, 0.16))
	whip_release_laser = _spawn_diegetic_laser_bar("L0_WhipReleaseLaser", Vector3(0.0, 0.46, -14.12), Vector3(5.2, 0.06, 0.06), Color(1.0, 0.54, 0.14))

	_spawn_static_box("L0_Gate3FrameW", Vector3(-4.45, 0.9, -17.30), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	_spawn_static_box("L0_Gate3FrameE", Vector3(4.45, 0.9, -17.30), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	gate_z3_idx = _spawn_blast_door("L0_GateZ3", Vector3(0.0, 0.85, -17.30), 5.4, 1.7, Color(0.96, 0.52, 0.16))

	# =========================================================================
	# ZONE 4 — GHOST MODE STEALTH MINE SHOWCASE (z = -17.3 .. -24.2 m)
	# =========================================================================
	z4_mine_init_pos = MINE_SPAWN_POS
	z4_mine = _spawn_level_prefab("proximity_mine", "L0_SleepingMine", MINE_SPAWN_POS)
	z4_lure = _spawn_level_prefab("pairwise_lure", "L0_FriendlyDecoyLure", LURE_SPAWN_POS)

	mine_danger_ring = MeshInstance3D.new()
	mine_danger_ring.name = "L0_MineDangerCircle"
	var m_cyl := CylinderMesh.new()
	m_cyl.top_radius = 1.44
	m_cyl.bottom_radius = 1.44
	m_cyl.height = 0.025
	mine_danger_ring.mesh = m_cyl
	mine_danger_ring.material_override = _make_mat(Color(1.0, 0.20, 0.16, 0.30), 0.2, 0.5, Color(1.0, 0.15, 0.12), true)
	mine_danger_ring.position = Vector3(MINE_SPAWN_POS.x, 0.03, MINE_SPAWN_POS.z)
	add_child(mine_danger_ring)

	_spawn_static_box("L0_Gate4FrameW", Vector3(-4.45, 0.9, -23.90), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	_spawn_static_box("L0_Gate4FrameE", Vector3(4.45, 0.9, -23.90), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	gate_z4_idx = _spawn_blast_door("L0_GateZ4", Vector3(0.0, 0.85, -23.90), 5.4, 1.7, Color(0.88, 0.26, 0.58))

	# =========================================================================
	# ZONE 5 — COPPER FEATHER-DROP (-3.6 m) & VIOLET AC TURBINE (z = -24.5 .. -33.3 m)
	# =========================================================================
	_spawn_static_box("L0_ShaftLipBevel", Vector3(0.0, -0.36, -25.05), Vector3(5.6, 0.20, 1.25), Vector3(-26.0, 0.0, 0.0), Color(0.18, 0.26, 0.35), Color(0.14, 0.62, 0.86))
	_spawn_static_box("L0_ShaftCliffWall", Vector3(0.0, -1.95, -24.65), Vector3(12.8, 3.3, 0.4), Vector3.ZERO, Color(0.14, 0.18, 0.24))
	_spawn_static_box("L0_LowerZ5Z6Floor", Vector3(0.0, -4.0, -35.0), Vector3(12.8, 0.8, 21.4), Vector3.ZERO, Color(0.09, 0.12, 0.18))
	var w56_w := _spawn_static_box("L0_LowerWestWall", Vector3(-6.3, -1.0, -35.0), Vector3(0.4, 5.6, 21.4), Vector3.ZERO, Color(0.14, 0.17, 0.23), Color.BLACK, 0.0)
	var w56_e := _spawn_static_box("L0_LowerEastWall", Vector3(6.3, -1.0, -35.0), Vector3(0.4, 5.6, 21.4), Vector3.ZERO, Color(0.14, 0.17, 0.23), Color.BLACK, 0.0)
	_add_perimeter_tall_cap(w56_w, 5.6, 21.4)
	_add_perimeter_tall_cap(w56_e, 5.6, 21.4)
	_spawn_static_box("L0_NorthGrandWall", Vector3(0.0, -0.6, -45.5), Vector3(12.8, 6.2, 0.4), Vector3.ZERO, Color(0.14, 0.17, 0.23), Color.BLACK, 0.0)

	_spawn_standalone_emitter("L0_FeatherCoilW", Vector3(-2.65, -1.65, -26.8), Vector3(0.0, 0.0, 90.0), 60.0, Vector3(1.0, 0.0, 0.0), Color(0.98, 0.58, 0.18))
	_spawn_standalone_emitter("L0_FeatherCoilE", Vector3(2.65, -1.65, -26.8), Vector3(0.0, 0.0, 90.0), 60.0, Vector3(-1.0, 0.0, 0.0), Color(0.98, 0.58, 0.18))

	for i in range(6):
		var xc := -1.5 + float(i % 3) * 1.5
		var zc := -26.2 - float(i / 3) * 1.3
		_spawn_level_prefab("copper_eddy_coil", "L0_FeatherCoil_%d" % i, Vector3(xc, -3.25, zc))
	for i in range(4):
		_spawn_level_prefab("bismuth_cushion", "L0_BismuthPad_%d" % i, Vector3(-1.8 + float(i) * 1.2, -3.30, -26.9))

	piezo_rail_w = _spawn_diegetic_laser_bar("L0_PiezoRailW", Vector3(-2.80, -1.70, -26.2), Vector3(0.09, 3.1, 0.09), Color(0.98, 0.65, 0.18))
	piezo_rail_e = _spawn_diegetic_laser_bar("L0_PiezoRailE", Vector3(2.80, -1.70, -26.2), Vector3(0.09, 3.1, 0.09), Color(0.98, 0.65, 0.18))

	# Twin Violet 6 Hz AC Turbines + Gate Z5
	var rotor_coords := [Vector3(-1.08, -3.15, -31.60), Vector3(1.08, -3.15, -31.60)]
	for i in range(2):
		var r_rb := _spawn_level_prefab("ac_vault_rotor", "L0_VioletTurbine_%d" % i, rotor_coords[i])
		r_rb.axis_lock_linear_x = true
		r_rb.axis_lock_linear_y = true
		r_rb.axis_lock_linear_z = true
		r_rb.axis_lock_angular_x = true
		r_rb.axis_lock_angular_z = true
		z5_rotors.append(r_rb)
		z5_rotor_prev_yaw[i] = r_rb.rotation.y

	ac_sync_laser = _spawn_diegetic_laser_bar("L0_ACSyncLaser", Vector3(0.0, -2.38, -31.60), Vector3(3.4, 0.08, 0.08), Color(0.78, 0.30, 1.0))
	_spawn_static_box("L0_Gate5FrameW", Vector3(-4.45, -2.7, -33.30), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	_spawn_static_box("L0_Gate5FrameE", Vector3(4.45, -2.7, -33.30), Vector3(3.5, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.28), Color.BLACK, 0.0)
	gate_z5_idx = _spawn_blast_door("L0_GateZ5", Vector3(0.0, -2.75, -33.30), 5.4, 1.7, Color(0.76, 0.32, 1.0))

	# =========================================================================
	# ZONE 6 — SKY-HOIST FINALE & GRADUATION DECK (z = -33.3 .. -44.8 m)
	# =========================================================================
	_spawn_pad_ring("L0_SeedCradleRing", Vector3(0.0, -3.57, -34.60), 0.78, Color(0.24, 0.98, 0.62))
	z6_seed = _spawn_level_prefab("reactor_seed", "L0_GraduationSeed", SEED_SPAWN_POS)

	# 26-deg Sky-Glass Ramp (rises seamlessly from y = -3.60 m to Graduation Deck y_top = -1.22 m!)
	_spawn_static_box(
		"L0_SkyGlassRamp", Vector3(0.0, -2.50, -38.55), Vector3(6.8, 0.20, 5.50),
		Vector3(26.0, 0.0, 0.0), Color(0.24, 0.60, 0.85), Color(0.16, 0.72, 0.98), 0.03
	)
	_spawn_static_box(
		"L0_GraduationSkyDeck", Vector3(0.0, -2.41, -42.95), Vector3(8.4, 2.38, 4.2),
		Vector3.ZERO, Color(0.14, 0.24, 0.34), Color(0.18, 0.88, 0.62)
	)
	_spawn_standalone_emitter("L0_SkyHoist_Lower", Vector3(0.0, -0.25, -37.80), Vector3(26.0, 0.0, 0.0), 85.0, Vector3(0.0, 0.90, -0.44), Color(0.20, 0.92, 1.0))
	_spawn_standalone_emitter("L0_SkyHoist_Upper", Vector3(0.0, 0.95, -40.40), Vector3(26.0, 0.0, 0.0), 85.0, Vector3(0.0, 0.90, -0.44), Color(0.20, 0.92, 1.0))
	_register_hoist_zone(Vector3(0.0, -2.0, -38.50), 4.8, Vector3(0.0, 0.44, -0.90), 1340.0, -0.58)

	hoist_guide_w = _spawn_diegetic_laser_bar("L0_HoistGuideW", Vector3(-3.25, -2.38, -38.55), Vector3(0.09, 0.09, 5.4), Color(0.22, 0.55, 0.92), Vector3(26.0, 0.0, 0.0))
	hoist_guide_e = _spawn_diegetic_laser_bar("L0_HoistGuideE", Vector3(3.25, -2.38, -38.55), Vector3(0.09, 0.09, 5.4), Color(0.22, 0.55, 0.92), Vector3(26.0, 0.0, 0.0))

	_spawn_pad_ring("L0_GraduationRing", Vector3(0.0, -1.18, -42.80), 1.28, Color(0.20, 0.98, 0.62))


func _add_perimeter_tall_cap(sb: StaticBody3D, wall_h: float, wall_len_z: float) -> void:
	if sb == null:
		return
	var cap_cs := CollisionShape3D.new()
	cap_cs.name = "PerimeterTallCap"
	var box := BoxShape3D.new()
	box.size = Vector3(0.45, 5.5, wall_len_z)
	cap_cs.shape = box
	cap_cs.position = Vector3(0.0, wall_h * 0.5 + 2.75, 0.0)
	sb.add_child(cap_cs)


func _enforce_onboarding_zone_gates() -> void:
	var cp := core.global_position
	# Hard progression safety net: prevents skipping any zone via wall-climbing or physics pileups
	if not z1_scale_done and cp.z < -0.25:
		core.global_position = Vector3(clampf(cp.x, -3.5, 3.5), 0.55, 0.55)
		core.linear_velocity.z = maxf(0.0, core.linear_velocity.z)
		field.global_position = core.global_position
	elif z1_scale_done and not z2_railgun_done and (cp.z < -2.25 or cp.y < -0.45):
		core.global_position = FIRING_SPOT
		core.linear_velocity = Vector3.ZERO
		field.global_position = core.global_position
	elif z2_railgun_done and not z3_bowling_done and cp.z < -14.10:
		core.global_position = Vector3(clampf(cp.x, -2.5, 2.5), 0.55, -13.30)
		core.linear_velocity.z = maxf(0.0, core.linear_velocity.z)
		field.global_position = core.global_position
	elif z3_bowling_done and not z4_stealth_done and cp.z < -23.75:
		core.global_position = Vector3(clampf(cp.x, -2.5, 2.5), 0.55, -23.00)
		core.linear_velocity.z = maxf(0.0, core.linear_velocity.z)
		field.global_position = core.global_position
	elif z4_stealth_done and not z5b_turbine_done and cp.z < -33.15:
		core.global_position = Vector3(clampf(cp.x, -2.5, 2.5), -3.05, -32.40)
		core.linear_velocity.z = maxf(0.0, core.linear_velocity.z)
		field.global_position = core.global_position


func _level_step(delta: float) -> void:
	_enforce_onboarding_zone_gates()
	var cp := core.global_position
	var strobe := 0.65 + 0.35 * sin(elapsed_time * 10.0)
	z4_boop_cd = maxf(0.0, z4_boop_cd - delta)

	# -------------------------------------------------------------------------
	# ZONE 1: Wake & Snap (>= 27.0 kg = 3 FerroArmor Discs on Golden Scale)
	# -------------------------------------------------------------------------
	if not z1_scale_done:
		var flat_d1 := Vector2(cp.x - SCALE_POS.x, cp.z - SCALE_POS.z).length()
		if flat_d1 < 1.35 and field.get_assembly_mass() >= 27.0:
			z1_scale_done = true
			_set_door_open(gate_z1_idx, true)
			if scale_ring != null:
				scale_ring.material_override = _make_mat(Color(0.18, 0.96, 0.56, 0.72), 0.3, 0.3, Color(0.15, 0.92, 0.52), true)
			if vfx != null:
				vfx.spawn_spark_burst(SCALE_POS, Color(0.25, 1.0, 0.68), 24, 1.6)
			_award("l0_z1_scale", 200)
			unlock_control("polarity", "")
			unlock_control("pulse", "NEW POWER UNLOCKED: Polarity Railgun [Q] + [E]!")
			_log_event("ZONE 1 Golden Scale tipped (>=27 kg) -> Arcade Firing Bay OPEN!")

	if z1_scale_done:
		_set_laser_bar_state(scale_laser, Color.BLACK, 0.0, 0.0, false)
	else:
		var m_prog := clampf((field.get_assembly_mass() - 20.0) / 7.0, 0.0, 1.0)
		var s_col := Color(1.0, 0.30, 0.14).lerp(Color(0.22, 0.98, 0.58), m_prog)
		_set_laser_bar_state(scale_laser, s_col, 0.84, 2.2 + strobe * 0.9, true)

	# -------------------------------------------------------------------------
	# ZONE 2: Polarity Railgun Arcade ([Q] Repel + [E] 3x Pulse Volley)
	# -------------------------------------------------------------------------
	if field.field_enabled and field.polarity < 0 and field.get_mode() == 1:
		z2_solenoid_window = 0.22
	else:
		z2_solenoid_window = maxf(0.0, z2_solenoid_window - delta)

	if z1_scale_done and z2_solenoid_window > 0.0 and field.field_enabled and field.polarity < 0:
		for d_rb: RigidBody3D in z2_darts:
			if d_rb != null and is_instance_valid(d_rb) and not d_rb.freeze:
				var last_t := float(d_rb.get_meta("solenoid_boost_t", -10.0))
				if elapsed_time - last_t > 0.45 and d_rb.global_position.distance_to(cp) < 2.6:
					d_rb.set_meta("solenoid_boost_t", elapsed_time)
					d_rb.set_meta("solenoid_charged", true)
					var aim_xz := Vector2(ARCADE_TARGET_POS.x - d_rb.global_position.x, ARCADE_TARGET_POS.z - d_rb.global_position.z).normalized()
					var vy := 5.2 if d_rb.global_position.z > cp.z + 0.1 else 4.35
					d_rb.linear_velocity = Vector3(aim_xz.x * 14.6, vy, aim_xz.y * 14.6)

	if z1_scale_done and not z2_railgun_done:
		var hit_arcade := false
		for d_rb2: RigidBody3D in z2_darts:
			if d_rb2 != null and is_instance_valid(d_rb2) and bool(d_rb2.get_meta("solenoid_charged", false)):
				if d_rb2.global_position.z < -6.30 and d_rb2.global_position.y > 0.78 and absf(d_rb2.global_position.x) < 2.35:
					if d_rb2.linear_velocity.length() > 3.5 or d_rb2.global_position.distance_to(ARCADE_TARGET_POS) < 1.85:
						hit_arcade = true
						break
		if hit_arcade:
			z2_railgun_done = true
			_award("l0_z2_railgun", 250)
			# Return Core to friendly Blue Attract (+1) automatically so Zone 3 latching feels natural!
			field.polarity = 1
			var curb := get_node_or_null("L0_ArcadeLowerCurb") as StaticBody3D
			var lintel := get_node_or_null("L0_ArcadeUpperLintel") as StaticBody3D
			var ped := get_node_or_null("L0_ArcadePedestal") as StaticBody3D
			if gallery_bridge != null:
				gallery_bridge.position.y = -0.40
			if curb != null:
				curb.position.y = -0.60
			if lintel != null:
				lintel.position.y = 4.60
				var arc_cap := lintel.get_node_or_null("AntiVaultShield") as CollisionShape3D
				if arc_cap != null:
					arc_cap.disabled = true
			if ped != null:
				ped.position.y = -0.60
			for i in range(z2_pylons.size()):
				if z2_pylons[i] != null:
					z2_pylons[i].apply_central_impulse(Vector3((float(i) - 1.0) * 16.0, 7.0, -36.0))
				if i < z2_bullseye_rings.size() and z2_bullseye_rings[i] != null:
					z2_bullseye_rings[i].visible = false
			if vfx != null:
				vfx.spawn_spark_burst(ARCADE_TARGET_POS, Color(1.0, 0.80, 0.22), 30, 1.9)
			unlock_control("spin", "")
			unlock_control("stealth", "NEW POWER UNLOCKED: Wrecking Whip [J / L] + [Space]!")
			_log_event("ZONE 2 Bullseye Arcade Pylons blasted -> Gallery Bridge RAISED!")
		else:
			# Automatic Arcade Ammo Dispenser so humans never run out of RailDarts!
			var available_darts := 0
			for d_chk: RigidBody3D in z2_darts:
				if d_chk != null and is_instance_valid(d_chk):
					var dp0 := d_chk.global_position
					if d_chk.freeze or (absf(dp0.x) < 3.5 and dp0.z > -2.30 and dp0.z < 0.15 and dp0.y > 0.05):
						available_darts += 1
			if available_darts == 0:
				z2_ammo_empty_timer += delta
				if z2_ammo_empty_timer >= 1.8:
					z2_ammo_empty_timer = 0.0
					for i in range(z2_darts.size()):
						var dr := z2_darts[i]
						if dr != null and is_instance_valid(dr) and not dr.freeze:
							dr.set_meta("solenoid_charged", false)
							dr.linear_velocity = Vector3.ZERO
							dr.angular_velocity = Vector3.ZERO
							dr.global_position = z2_dart_spawns[i]
					if vfx != null:
						vfx.spawn_spark_burst(FIRING_SPOT, Color(0.20, 0.90, 1.0), 16, 1.2)
			else:
				z2_ammo_empty_timer = 0.0

	if z2_railgun_done and gallery_bridge != null:
		gallery_bridge.position.y = move_toward(gallery_bridge.position.y, -0.40, 14.0 * delta)
	if z2_railgun_done and not z2_bridge_crossed and cp.z < -8.9:
		z2_bridge_crossed = true

	if z2_railgun_done:
		_set_laser_bar_state(arcade_laser, Color.BLACK, 0.0, 0.0, false)
	elif z2_solenoid_window > 0.0:
		_set_laser_bar_state(arcade_laser, Color(1.0, 0.24, 0.72), 0.95, 3.8, true)
	elif z1_scale_done:
		_set_laser_bar_state(arcade_laser, Color(0.18, 0.92, 1.0), 0.84, 2.5 + strobe * 0.8, true)
	else:
		_set_laser_bar_state(arcade_laser, Color(0.18, 0.36, 0.76), 0.42, 1.1, true)

	# -------------------------------------------------------------------------
	# ZONE 3: Wrecking Whip Bowling Lane ([J/L] Spin + [Space] Release)
	# -------------------------------------------------------------------------
	if not field.field_enabled:
		z3_release_window = 1.65
	else:
		z3_release_window = maxf(0.0, z3_release_window - delta)

	if absf(core.angular_velocity.y) >= 2.8 and spin_input_window > 0.0:
		z3_spin_window = 1.85
	else:
		z3_spin_window = maxf(0.0, z3_spin_window - delta)

	if tacho_ring != null and not z3_bowling_done:
		var sp_norm := clampf(absf(core.angular_velocity.y) / 3.0, 0.0, 1.0)
		var t_col := Color(0.98, 0.46, 0.14).lerp(Color(0.18, 0.98, 0.58), sp_norm)
		tacho_ring.material_override = _make_mat(Color(t_col.r, t_col.g, t_col.b, 0.65), 0.3, 0.3, t_col, true)

	if z2_railgun_done and not z3_bowling_done:
		var valid_whip := z3_release_window > 0.0 and z3_spin_window > 0.0 and spin_input_window > 0.0
		var pin_displaced := false
		for pin_rb: RigidBody3D in z3_pins:
			if pin_rb != null and pin_rb.global_position.z < -15.92:
				pin_displaced = true
				break
		var plate_strike := false
		for p_rb: RigidBody3D in z3_plates:
			if p_rb != null and is_instance_valid(p_rb):
				if p_rb.global_position.z < -14.35 and p_rb.linear_velocity.length() > 2.2 and p_rb.global_position.distance_to(BOWLING_PIN_POS) < 2.25:
					plate_strike = true
					if valid_whip:
						for k in range(z3_pins.size()):
							if z3_pins[k] != null:
								z3_pins[k].apply_central_impulse(Vector3((float(k) - 1.0) * 14.0, 4.0, -30.0))
					break
		if valid_whip and (pin_displaced or plate_strike):
			z3_bowling_done = true
			_set_door_open(gate_z3_idx, true)
			var b_curb := get_node_or_null("L0_BowlingCurb") as StaticBody3D
			var b_lintel := get_node_or_null("L0_BowlingLintel") as StaticBody3D
			if b_curb != null:
				b_curb.position.y = -0.50
			if b_lintel != null:
				b_lintel.position.y = 4.20
				var bowl_cap := b_lintel.get_node_or_null("AntiVaultShield") as CollisionShape3D
				if bowl_cap != null:
					bowl_cap.disabled = true
			for k in range(z3_pins.size()):
				if z3_pins[k] != null:
					z3_pins[k].apply_central_impulse(Vector3((float(k) - 1.0) * 16.0, 6.0, -34.0))
			if vfx != null:
				vfx.spawn_spark_burst(BOWLING_PIN_POS, Color(1.0, 0.56, 0.16), 28, 1.8)
			_award("l0_z3_whip", 250)
			show_toast("STRIKE! Next: Hold [Space] for Ghost Stealth!", Color(0.24, 0.96, 0.68), 2.8)
			_log_event("ZONE 3 Bowling Pins smashed by Centrifugal Whip -> Stealth Hall OPEN!")
		else:
			# Automatic Bowling Plate Return if all plates were flung past the window
			var deck_plates := 0
			for p_chk: RigidBody3D in z3_plates:
				if p_chk != null and is_instance_valid(p_chk):
					if p_chk.freeze or p_chk.global_position.z > -14.20:
						deck_plates += 1
			if deck_plates == 0:
				z3_plate_reset_timer += delta
				if z3_plate_reset_timer >= 1.8:
					z3_plate_reset_timer = 0.0
					for i in range(z3_plates.size()):
						var pr := z3_plates[i]
						if pr != null and is_instance_valid(pr) and not pr.freeze:
							pr.linear_velocity = Vector3.ZERO
							pr.angular_velocity = Vector3.ZERO
							pr.global_position = z3_plate_spawns[i]
			else:
				z3_plate_reset_timer = 0.0

	if z3_bowling_done:
		_set_laser_bar_state(whip_spin_laser, Color.BLACK, 0.0, 0.0, false)
		_set_laser_bar_state(whip_release_laser, Color.BLACK, 0.0, 0.0, false)
	else:
		var sp_ok := z3_spin_window > 0.0 and spin_input_window > 0.0
		var rel_ok := z3_release_window > 0.0
		_set_laser_bar_state(whip_spin_laser, Color(0.20, 0.98, 0.56) if sp_ok else Color(1.0, 0.22, 0.18), 0.88, 3.1 if sp_ok else 2.1, true)
		_set_laser_bar_state(whip_release_laser, Color(0.20, 0.92, 1.0) if rel_ok else Color(1.0, 0.54, 0.14), 0.35 if rel_ok else 0.85, 1.4 if rel_ok else 2.4, true)

	# -------------------------------------------------------------------------
	# ZONE 4: Ghost Mode Stealth Mine Showcase (Hold [Space] Dark >= 0.38 s)
	# -------------------------------------------------------------------------
	if z3_bowling_done and not z4_stealth_done and z4_mine != null and z4_lure != null:
		var d_mine := z4_mine.global_position.distance_to(cp)
		if field.field_enabled and d_mine < 1.44 and z4_boop_cd <= 0.0:
			z4_boop_cd = 0.75
			mine_detonations += 1
			z4_stealth_dwell = 0.0
			var push_dir := (cp - z4_mine.global_position).normalized()
			push_dir.y = 0.10
			core.apply_central_impulse(push_dir.normalized() * 52.0)
			if vfx != null:
				vfx.spawn_spark_burst(z4_mine.global_position, Color(1.0, 0.24, 0.18), 20, 1.5)
			show_toast("Mine sensed your Magnet! Hold [SPACE] to go Ghost Dark!", Color(1.0, 0.45, 0.24), 2.5)
			_log_event("TIP    Mine sensed active magnet — Hold [SPACE] to go Ghost Dark!")

		if not field.field_enabled and d_mine < 3.8:
			z4_stealth_dwell += delta
		elif field.field_enabled:
			z4_stealth_dwell = maxf(0.0, z4_stealth_dwell - delta * 2.2)

		var pulled := z4_mine.global_position.distance_to(z4_mine_init_pos)
		var d_lure := z4_mine.global_position.distance_to(z4_lure.global_position)
		if not field.field_enabled and z4_stealth_dwell >= 0.38 and (pulled > 0.10 or d_lure < 0.58):
			z4_stealth_done = true
			_set_door_open(gate_z4_idx, true)
			if mine_danger_ring != null:
				mine_danger_ring.material_override = _make_mat(
					Color(0.16, 0.95, 0.48, 0.34), 0.2, 0.5, Color(0.12, 0.88, 0.44), true
				)
			if audio != null:
				audio.play_mine_disarmed()
			_award("l0_z4_stealth", 250)
			unlock_control("ac", "NEW POWER UNLOCKED: Copper Feather-Drop & [3] AC Wave!")
			_log_event("ZONE 4 Sleeping Mine disarmed in Ghost Stealth -> Drop-Shaft OPEN!")

	# -------------------------------------------------------------------------
	# ZONE 5A: Copper Feather-Drop (-3.6 m Eddy Airbrake onto Bismuth Crystals)
	# -------------------------------------------------------------------------
	if not z5a_feather_done and cp.z < -24.4 and cp.z > -30.2:
		if cp.y < -0.18 and cp.y > -2.98:
			if field.field_enabled and core.linear_velocity.y < -0.25:
				var drag_f := clampf(-core.linear_velocity.y * 150.0 * field.strength, 0.0, 650.0)
				core.apply_central_force(Vector3(0.0, drag_f, 0.0))
				z5_peak_drag = maxf(z5_peak_drag, drag_f)
			z5_max_fall_speed = maxf(z5_max_fall_speed, -core.linear_velocity.y)
			if z5_max_fall_speed > 5.3 and cp.y < -1.95:
				shaft_impact_faults += 1
				z5_max_fall_speed = 0.0
				z5_peak_drag = 0.0
				core.linear_velocity = Vector3.ZERO
				core.angular_velocity = Vector3.ZERO
				core.global_position = Vector3(0.0, 0.55, -22.6)
				field.global_position = core.global_position
				show_toast("Leave your Magnet ON (release Space) to float down gently!", Color(1.0, 0.62, 0.18), 2.6)
				_log_event("TIP    Unbraked drop >5.3 m/s! Keep Magnet ON for Copper Eddy Feather-Drop!")
				return
		if cp.y <= -2.85 and z5_peak_drag >= 80.0 and z5_max_fall_speed <= 5.3:
			z5a_feather_done = true
			_award("l0_z5a_feather", 200)
			if audio != null:
				audio.play_mine_disarmed()
			show_toast("Feather-Soft Landing! Tap [3] to spin the Violet Turbine!", Color(0.84, 0.44, 1.0), 2.8)
			_log_event("ZONE 5A Feather-Soft Copper Eddy Landing (%.1f m/s)!" % z5_max_fall_speed)

	var fast_fall := (not field.field_enabled) or (-core.linear_velocity.y > 4.4)
	if z5a_feather_done:
		_set_laser_bar_state(piezo_rail_w, Color(0.18, 0.96, 0.56), 0.58, 1.8, true)
		_set_laser_bar_state(piezo_rail_e, Color(0.18, 0.96, 0.56), 0.58, 1.8, true)
	elif fast_fall and cp.z < -23.5:
		_set_laser_bar_state(piezo_rail_w, Color(1.0, 0.16, 0.16), 0.95, 3.2, true)
		_set_laser_bar_state(piezo_rail_e, Color(1.0, 0.16, 0.16), 0.95, 3.2, true)
	else:
		_set_laser_bar_state(piezo_rail_w, Color(0.98, 0.65, 0.18), 0.80, 2.3, true)
		_set_laser_bar_state(piezo_rail_e, Color(0.98, 0.65, 0.18), 0.80, 2.3, true)

	# -------------------------------------------------------------------------
	# ZONE 5B: Giant Violet 6.0 Hz AC Turbine ([3] or [Tab])
	# -------------------------------------------------------------------------
	for i in range(z5_rotors.size()):
		var r_rb := z5_rotors[i]
		if r_rb != null:
			var cur_y := r_rb.rotation.y
			var dy := absf(angle_difference(cur_y, z5_rotor_prev_yaw[i]))
			z5_rotor_prev_yaw[i] = cur_y
			if z5a_feather_done and not z5b_turbine_done and field.field_enabled and field.get_mode() == 2:
				if cp.distance_to(r_rb.global_position) < 3.8:
					z5_rotor_accum_rad += dy

	if z5a_feather_done and not z5b_turbine_done and z5_rotor_accum_rad >= 3.0:
		z5b_turbine_done = true
		_set_door_open(gate_z5_idx, true)
		# Return Core to steady DC Attract (+1) automatically so latching the ReactorSeed is effortless!
		field.set_mode(0)
		field.polarity = 1
		_award("l0_z5b_ac", 250)
		unlock_control("tilt", "FINAL POWER: [Arrow Keys] 3D Sky-Hoist Tractor Beam!")
		unlock_control("workshop", "")
		_log_event("ZONE 5B Violet AC Turbines synchronized -> Sky-Hoist Hangar OPEN!")

	if z5b_turbine_done:
		_set_laser_bar_state(ac_sync_laser, Color.BLACK, 0.0, 0.0, false)
	elif field.field_enabled and field.get_mode() == 2:
		var ac_w := 0.5 + 0.5 * sin(elapsed_time * TAU * 6.0)
		_set_laser_bar_state(ac_sync_laser, Color(0.84, 0.32, 1.0).lerp(Color(0.20, 0.98, 0.65), ac_w), 0.92, 3.3, true)
	else:
		_set_laser_bar_state(ac_sync_laser, Color(0.76, 0.26, 0.96), 0.70, 2.0, true)

	# -------------------------------------------------------------------------
	# ZONE 6: 26-deg Sky-Hoist Finale ([Arrow Keys] Tilt + ReactorSeed Extraction)
	# -------------------------------------------------------------------------
	if cp.z < -35.85 and cp.z > -40.75 and cp.y > -3.38 and cp.y < -0.95:
		var mass_s := clampf(float(field.get_assembly_mass()) / 20.0, 1.0, max_mass_drive_scale)
		core.apply_central_force(Vector3(0.0, -4.8, 33.5) * core.mass * mass_s)
		if Vector2(tilt_pitch, tilt_roll).length() < 0.30 and core.linear_velocity.z < 0.0:
			core.linear_velocity.z *= 0.88

	var tilt_coupled := field.field_enabled and Vector2(tilt_pitch, tilt_roll).length() >= 0.30
	var h_col := Color(0.18, 0.98, 0.72) if tilt_coupled else Color(0.24, 0.50, 0.88)
	_set_laser_bar_state(hoist_guide_w, h_col, 0.92 if tilt_coupled else 0.48, 3.3 if tilt_coupled else 1.4, true)
	_set_laser_bar_state(hoist_guide_e, h_col, 0.92 if tilt_coupled else 0.48, 3.3 if tilt_coupled else 1.4, true)

	if z5b_turbine_done and not z6_graduated and z6_seed != null:
		var d_pad := Vector2(cp.x - EXTRACT_POS.x, cp.z - EXTRACT_POS.z).length()
		var d_seed := z6_seed.global_position.distance_to(EXTRACT_POS)
		if d_pad < 1.65 and cp.y > -1.05 and (z6_seed.freeze or d_seed < 2.6):
			z6_graduated = true
			_award("l0_z6_graduate", 300)


func _level_get_coach_card() -> Dictionary:
	if not z1_scale_done:
		var snapped := maxi(0, int(round((field.get_assembly_mass() - 20.0) / 2.5)))
		var prog1 := clampf((field.get_assembly_mass() - 20.0) / 7.0, 0.0, 1.0)
		var hint1 := "Roll left or right into the glowing Blue Supply Rings — steel discs snap onto your sphere automatically! Then roll onto the Golden Scale Ring."
		if field.get_assembly_mass() >= 27.0:
			hint1 = "Awesome! You're heavy enough — roll onto the glowing Golden Scale Ring ahead to open the gate!"
		return {
			"step": "ZONE 1 OF 6  •  WAKE & MAGNETIC SNAP",
			"title": "Snap 3 Steel Discs & Tip the Golden Scale",
			"hint": hint1,
			"accent": Color(0.20, 0.90, 1.0),
			"keys": [
				{"key": "[W A S D]", "label": "Roll Sphere", "tag": "drive"}
			],
			"progress": prog1,
			"progress_text": "Golden Scale Load: %.1f / 27.0 kg (%d / 3 Discs)" % [field.get_assembly_mass(), mini(snapped, 3)]
		}

	if not z2_railgun_done:
		var latched_darts := 0
		for d: RigidBody3D in z2_darts:
			if d != null and is_instance_valid(d) and d.freeze:
				latched_darts += 1
		var hint2 := "1) Roll over the Red/Blue Rail-Darts in BLUE ATTRACT (+) to load them.\n2) Face the 3 Bullseye Pylons, press [Q] (RED REPEL) + [E] (3x Pulse) to BLAST!"
		if field.polarity < 0 and latched_darts == 0:
			hint2 = "Your magnet is in RED REPEL (-)! Tap [Q] back to BLUE ATTRACT (+) first so Rail-Darts snap onto you."
		elif latched_darts > 0 and field.polarity > 0:
			hint2 = "Darts loaded! Face the 3 glowing Bullseyes across the moat, tap [Q] to flip RED, then tap [E] to FIRE!"
		elif latched_darts > 0 and field.polarity < 0:
			hint2 = "Tap [E] NOW for a 3x Capacitor Railgun Volley across the moat!"
		return {
			"step": "ZONE 2 OF 6  •  POLARITY RAILGUN ARCADE",
			"title": "Blast the Bullseye Pylons Across the Moat",
			"hint": hint2,
			"accent": Color(1.0, 0.34, 0.56),
			"keys": [
				{"key": "[WASD]", "label": "Aim", "tag": "drive"},
				{"key": "[Q]", "label": "Flip Repel (-)", "tag": "polarity"},
				{"key": "[E]", "label": "3x Pulse Shot", "tag": "pulse"}
			],
			"progress": clampf(float(latched_darts) / 2.0, 0.0, 0.75),
			"progress_text": "Loaded Rail-Darts: %d   •   Grey Steel Stays Attached!" % latched_darts
		}

	if not z3_bowling_done:
		var sp_pct := clampf(absf(core.angular_velocity.y) / 2.8, 0.0, 1.0)
		var hint3 := "Cross the bridge, snap grey steel discs, hold [J] or [L] until the Floor Ring glows GREEN, then press [Space] to sling them through the pins!"
		if sp_pct >= 0.95:
			hint3 = "FULL SPIN POWER! Press [SPACE] right now to sling your steel plates into the Bowling Pins!"
		return {
			"step": "ZONE 3 OF 6  •  THE WRECKING WHIP",
			"title": "Spin Up & Sling Steel Through the Bowling Pins",
			"hint": hint3,
			"accent": Color(1.0, 0.64, 0.18),
			"keys": [
				{"key": "[WASD]", "label": "Position", "tag": "drive"},
				{"key": "[Hold J / L]", "label": "Spin Fast", "tag": "spin"},
				{"key": "[SPACE]", "label": "Sling Plates", "tag": "stealth"}
			],
			"progress": sp_pct,
			"progress_text": "Spin Tachometer: %3.0f%% (%s)" % [sp_pct * 100.0, "READY — PRESS SPACE!" if sp_pct >= 0.95 else "Hold J or L to spin"]
		}

	if not z4_stealth_done:
		var st_pct := clampf(z4_stealth_dwell / 0.38, 0.0, 1.0)
		return {
			"step": "ZONE 4 OF 6  •  GHOST STEALTH",
			"title": "Sneak Past the Sleeping Red Mine",
			"hint": "Hold [SPACE] to shut off your magnet as you approach! While you're dark, the cyan Decoy Magnet clicks onto the mine and disarms it to green.",
			"accent": Color(0.52, 0.80, 1.0),
			"keys": [
				{"key": "[Hold SPACE]", "label": "Ghost Dark", "tag": "stealth"},
				{"key": "[WASD]", "label": "Glide Near Mine", "tag": "drive"}
			],
			"progress": st_pct,
			"progress_text": "Decoy Disarm Sync: %3.0f%%" % (st_pct * 100.0)
		}

	if not z5a_feather_done:
		return {
			"step": "ZONE 5A OF 6  •  COPPER FEATHER-DROP",
			"title": "Float Down the Glowing Copper Drop-Shaft",
			"hint": "Simply roll off the ledge WITHOUT holding Space! Your active magnet induces warm Eddy Currents in the copper coils, floating you softly onto the Bismuth crystals.",
			"accent": Color(0.98, 0.68, 0.22),
			"keys": [
				{"key": "[WASD]", "label": "Drop Over Ledge (Magnet ON)", "tag": "drive"}
			],
			"progress": clampf((-core.global_position.y) / 3.0, 0.0, 1.0),
			"progress_text": "Eddy Airbrake Active — Hands Off [Space]!"
		}

	if not z5b_turbine_done:
		var ac_pct := clampf(z5_rotor_accum_rad / 3.0, 0.0, 1.0)
		return {
			"step": "ZONE 5B OF 6  •  RESONANCE WAVE KEY",
			"title": "Whirl Open the Twin Violet Turbines",
			"hint": "Roll close to the twin turbines and press [3] (or [Tab])! Your field shifts into pulsing 6 Hz AC Waves that spin magnetic locks continuously.",
			"accent": Color(0.84, 0.42, 1.0),
			"keys": [
				{"key": "[WASD]", "label": "Approach Turbines", "tag": "drive"},
				{"key": "[3 / Tab]", "label": "6 Hz AC Wave", "tag": "ac"}
			],
			"progress": ac_pct,
			"progress_text": "Turbine Spin Charge: %3.0f%%" % (ac_pct * 100.0)
		}

	var seed_on := z6_seed != null and z6_seed.freeze
	var climb_pct := clampf((core.global_position.y - (-3.05)) / 2.35, 0.0, 1.0)
	var hint6 := "Roll over the glowing green Reactor Seed to snap it on, then hold [Up Arrow] on the blue glass Sky-Ramp to lock onto the Overhead Tractor Rings!"
	if seed_on:
		hint6 = "Reactor Seed secured! Drive onto the blue Sky-Ramp while holding [UP ARROW] to soar up to the Graduation Pad!"
	return {
		"step": "ZONE 6 OF 6  •  SKY-HOIST FINALE",
		"title": "Snap the Reactor Seed & Soar Up the Sky-Ramp",
		"hint": hint6,
		"accent": Color(0.24, 0.98, 0.66),
		"keys": [
			{"key": "[WASD]", "label": "Drive Ramp", "tag": "drive"},
			{"key": "[Hold UP ARROW]", "label": "Tilt Tractor Beam", "tag": "tilt"}
		],
		"progress": climb_pct,
		"progress_text": "Sky-Hoist Climb: %3.0f%% (%s)" % [
			climb_pct * 100.0,
			"Seed Attached!" if seed_on else "Snap Green Seed First"
		]
	}


func _level_status_line() -> String:
	return "Onboarding   : Z1=%s | Z2=%s | Z3=%s | Z4=%s | Z5=%s/%s | Z6=%s" % [
		"OK" if z1_scale_done else "SCALE",
		"OK" if z2_railgun_done else "ARCADE",
		"OK" if z3_bowling_done else "WHIP",
		"OK" if z4_stealth_done else "GHOST",
		"OK" if z5a_feather_done else "DROP",
		"OK" if z5b_turbine_done else "AC",
		"GRADUATED" if z6_graduated else "HOIST"
	]


func _level_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "z1_snap_scale",
			"label": "1. Snap >=3 Steel Discs from Blue Supply Rings & Roll onto Golden Scale (>=27 kg)",
			"verb": "ballast_plate",
			"required_mass_kg": 27.5,
			"target_pos": SCALE_POS,
			"completed": z1_scale_done,
			"priority": 1
		},
		{
			"id": "z2_arcade_railgun",
			"label": "2. Load Red/Blue Rail-Darts & Fire Polarity Railgun ([Q] + [E]) at Bullseye Pylons",
			"verb": "railgun",
			"strict_chasm": true,
			"target_pos": ARCADE_TARGET_POS,
			"secondary_pos": FIRING_SPOT,
			"completed": z2_railgun_done,
			"priority": 2
		},
		{
			"id": "z2b_cross_bridge",
			"label": "3. Cross Raised Neon Gallery Bridge into Wrecking Whip Bowling Deck",
			"verb": "navigate",
			"target_pos": BRIDGE_EXIT_POS,
			"completed": z2_bridge_crossed,
			"priority": 3
		},
		{
			"id": "z3_whip_bowling",
			"label": "4. Snap Steel Discs, Spin Up ([J/L]) & Tap [Space] to Smash Bowling Pins",
			"verb": "whip",
			"min_whip_modules": 3,
			"standoff_dist": 1.85,
			"release_range": 3.25,
			"required_spin": 3.1,
			"target_pos": BOWLING_PIN_POS,
			"secondary_pos": WHIP_STAGE_POS,
			"completed": z3_bowling_done,
			"priority": 4
		},
		{
			"id": "z4_ghost_mine",
			"label": "5. Hold [Space] Ghost Stealth Near Sleeping Mine so Decoy Lure Disarms It",
			"verb": "stealth_mine",
			"target_pos": z4_mine.global_position if z4_mine != null else MINE_SPAWN_POS,
			"secondary_pos": z4_lure.global_position if z4_lure != null else LURE_SPAWN_POS,
			"completed": z4_stealth_done,
			"priority": 5
		},
		{
			"id": "z5a_feather_drop",
			"label": "6. Float Down Copper Feather-Drop Shaft with Magnet ON (<5.3 m/s)",
			"verb": "eddy_shaft",
			"target_pos": SHAFT_TARGET,
			"completed": z5a_feather_done,
			"priority": 6
		},
		{
			"id": "z5b_ac_turbine",
			"label": "7. Press [3] (6 Hz AC Wave) to Whirl Open Twin Violet Turbines",
			"verb": "ac_lock",
			"target_pos": AC_AIM_POS,
			"completed": z5b_turbine_done,
			"priority": 7
		},
		{
			"id": "z6_sky_hoist",
			"label": "8. Snap Green Reactor Seed & Hold [Up Arrow] to Soar Up Sky-Hoist Ramp",
			"verb": "hoist_climb",
			"target_pos": EXTRACT_POS,
			"secondary_pos": z6_seed.global_position if z6_seed != null else SEED_SPAWN_POS,
			"completed": z6_graduated,
			"priority": 8
		}
	]


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 36.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_scavenge",
				"must_block_objective": "z1_snap_scale",
				"capability_label": "Onboarding Zone 1: Compound Magnetic Snap (>=27 kg Scale)"
			},
			{
				"ablate": "no_polarity_flip",
				"must_block_objective": "z2_arcade_railgun",
				"capability_label": "Onboarding Zone 2: Polarity Flip (Q) Selective Repulsion"
			},
			{
				"ablate": "no_pulse",
				"must_block_objective": "z2_arcade_railgun",
				"capability_label": "Onboarding Zone 2: 3x Capacitor Pulse (E) Arcade Volley"
			},
			{
				"ablate": "no_whip_spin",
				"must_block_objective": "z3_whip_bowling",
				"capability_label": "Onboarding Zone 3: Centrifugal Whip Yaw Spin (J/L)"
			},
			{
				"ablate": "no_stealth",
				"must_block_objective": "z3_whip_bowling",
				"capability_label": "Onboarding Zones 3-4: Field-Cut Release & Ghost Stealth (Space)"
			},
			{
				"ablate": "no_eddy_brake",
				"must_block_objective": "z5a_feather_drop",
				"capability_label": "Onboarding Zone 5A: Copper Eddy-Current Feather-Drop Airbrake"
			},
			{
				"ablate": "no_ac",
				"must_block_objective": "z5b_ac_turbine",
				"capability_label": "Onboarding Zone 5B: 6.0 Hz AC Resonance Wave (3 / Tab)"
			},
			{
				"ablate": "no_tilt",
				"must_block_objective": "z6_sky_hoist",
				"capability_label": "Onboarding Zone 6: 3D Dipole Tilt Sky-Hoist Tractor Climb"
			}
		]
	}
