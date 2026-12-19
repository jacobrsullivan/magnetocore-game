# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends "res://scripts/level_base.gd"
## Level 05 (Tier 5): Master Crucible Gauntlet — 3-Room Chained Mastery of All Capabilities.
##
## Chains 6 strict physical capability gates (`AND`-locked in sequence, zero `OR` shortcuts):
##   Room A (`y = 0.0 m`):
##     1. `l5_r1_chasm_railgun`: Fire `Polarity Railgun` (`Q + E` 3x Pulse) across the West
##        Sunken Side-Chasm to trip `WestChasmBreaker` (`no_polarity_flip` & `no_pulse` blocked).
##     2. `l5_r1_volatile_whip`: Spin-whip (`J/L + Space`) `VolatileCanister` / `FerroArmor`
##        over the East Standoff Curb into `EastBulkhead` (`no_whip_spin` blocked). Both A1 AND
##        A2 are required to open `Gate_A_B`!
##   Room B (`y = 0.0 -> -3.6 m`):
##     3. `l5_r2_eddy_drop`: Airbrake down the `-3.6 m` Fragile-Sensor Copper Eddy Drop-Shaft
##        (`< 5.6 m/s`, `no_eddy_brake` blocked).
##     4. `l5_r2_stealth_mines`: Disarm the Dual `ProximityMine` corridor via `>= 0.42 s`
##        Cold-Core Stealth (`Space`, `no_stealth` blocked) to open `Gate_B_C`.
##   Room C (`y = -3.6 -> -1.0 m`):
##     5. `l5_r3_ac_vault`: Spin `R3_ACVaultRotor` (`>= 4.5 rad`) in `6.0 Hz` AC Mode (`3/Tab`,
##        `no_ac` blocked) past a sweeping `AnimatableBody3D` Repulsor Conveyor.
##     6. `l5_r3_hoist_extract`: Carry `R3_ReactorSeed` up the `28-deg` Low-Friction Cryo-Ramp
##        via `Arrow Keys` 3D Dipole Tilt Overhead Mag-Hoist (`no_tilt` blocked)!

var r1_chasm_done: bool = false
var r1_whip_done: bool = false
var r2_drop_done: bool = false
var r2_mines_done: bool = false
var r3_ac_done: bool = false
var r3_extract_done: bool = false

var gate_ab_idx: int = -1
var gate_bc_idx: int = -1
var gate_vault_idx: int = -1

var west_breaker: RigidBody3D
var r1_darts: Array[RigidBody3D] = []
var r1_whip_weights: Array[RigidBody3D] = []
var east_bulkhead: RigidBody3D

var shaft_max_fall_l5: float = 0.0
var shaft_peak_drag_l5: float = 0.0
var r2_mines: Array[RigidBody3D] = []
var r2_lures: Array[RigidBody3D] = []
var r2_mine_inits: Array[Vector3] = []
var r2_mine_disarmed: Array[bool] = [false, false]
var stealth_dwell_l5: float = 0.0
var mine_cd_l5: float = 0.0

var r3_conveyor: AnimatableBody3D
var r3_rotor: RigidBody3D
var r3_rotor_prev: float = 0.0
var r3_rotor_accum: float = 0.0
var r3_seed: RigidBody3D
var lock_beacon_w_l5: MeshInstance3D
var lock_beacon_e_l5: MeshInstance3D
var piezo_rail_w_l5: MeshInstance3D
var piezo_rail_e_l5: MeshInstance3D
var hoist_guide_w_l5: MeshInstance3D
var hoist_guide_e_l5: MeshInstance3D

var solenoid_pulse_window_l5: float = 0.0
var whip_spin_window_l5: float = 0.0
var whip_accum_rad_l5: float = 0.0

const WEST_FIRING_SPOT := Vector3(-4.5, 0.55, -1.55)
const WEST_BREAKER_POS := Vector3(-4.5, 1.25, -7.25)
const EAST_WHIP_STAGE := Vector3(4.9, 0.55, -2.15)
const EAST_BULKHEAD_POS := Vector3(4.9, 0.58, -4.95)
const R2_SHAFT_POS := Vector3(0.0, -3.05, -12.0)
const R3_ROTOR_POS := Vector3(0.0, -3.15, -31.0)
const R3_SEED_POS := Vector3(2.4, -3.15, -31.2)
const R3_EXTRACT_POS := Vector3(0.0, -0.42, -41.6)


func _level_configure() -> void:
	level_id = "L05"
	level_tier = 5
	level_title = "Level 05: Master Crucible"
	level_subtitle = "All Capabilities Chained (Railgun + Whip + Eddy Drop + Stealth + 6Hz AC + 28-deg Hoist)"
	core_spawn_pos = Vector3(0.0, 0.55, 3.8)
	max_mass_drive_scale = 3.6
	cam_dist = 16.8
	cam_pitch_deg = 48.0
	seed_instability = 42.0


func _level_build() -> void:
	# =========================================================================
	# ROOM A (z = +5.5 .. -8.5 m, y_top = 0.0 m): Chasm Railgun + Standoff Whip
	# =========================================================================
	_spawn_static_box("L5_R1Floor", Vector3(0.0, -0.4, 0.8), Vector3(15.6, 0.8, 9.6), Vector3.ZERO, Color(0.12, 0.14, 0.19))
	# Wide 4.8 m Center Aisle so Hoarder's 50+ kg Siege Clump passes smoothly into Room B!
	_spawn_static_box("L5_R1CenterAisle", Vector3(0.0, -0.4, -6.2), Vector3(4.8, 0.8, 4.8), Vector3.ZERO, Color(0.12, 0.15, 0.21))
	_spawn_static_box("L5_LowSouthWall", Vector3(0.0, 0.30, 5.55), Vector3(15.6, 0.60, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("L5_WestWall", Vector3(-7.7, -0.8, -19.5), Vector3(0.4, 5.4, 50.6), Vector3.ZERO, Color(0.14, 0.17, 0.23))
	_spawn_static_box("L5_EastWall", Vector3(7.7, -0.8, -19.5), Vector3(0.4, 5.4, 50.6), Vector3.ZERO, Color(0.14, 0.17, 0.23))

	# West Side-Chasm Moat (x = -7.5 .. -2.4 m, 0.86 m Ballistic Window y = 0.46..1.32 m blocks 1.00 m Core sphere 100% while passing 3x-Pulsed RailDarts!)
	_spawn_static_box("L5_WestChasmCurb", Vector3(-4.9, 0.23, -2.95), Vector3(5.1, 0.46, 0.30), Vector3.ZERO, Color(0.24, 0.28, 0.36), Color(0.88, 0.35, 0.14), 0.0)
	var l5_w_lintel := _spawn_static_box("L5_WestChasmLintel", Vector3(-4.9, 1.75, -2.95), Vector3(5.1, 0.86, 0.30), Vector3.ZERO, Color(0.20, 0.24, 0.32), Color.BLACK, 0.0)
	_attach_anti_vault_cap(l5_w_lintel, 0.86, 5.3, 6.0)
	_spawn_static_box("L5_WestAisleGuard", Vector3(-2.35, 0.52, -5.85), Vector3(0.26, 1.04, 5.5), Vector3.ZERO, Color(0.22, 0.26, 0.34))
	_spawn_static_box("L5_WestChasmFloor", Vector3(-4.9, -2.6, -5.7), Vector3(5.3, 0.6, 5.8), Vector3.ZERO, Color(0.07, 0.09, 0.13))
	_spawn_static_box("L5_WestBreakerLedge", Vector3(-4.2, 0.42, -7.35), Vector3(3.8, 0.84, 2.4), Vector3.ZERO, Color(0.20, 0.24, 0.30), Color(0.85, 0.22, 0.16))
	west_breaker = _spawn_level_prefab("concrete_bulkhead", "L5_WestChasmBreaker", WEST_BREAKER_POS, Vector3(0.0, PI * 0.5, 0.0))
	west_breaker.mass = 24.0

	# East Slotted Demolition Window & Bulkhead Plinth (x = +2.4 .. +7.5 m, sealed flush to GateAB at z = -8.5 m!)
	_spawn_static_box("L5_EastTrenchCurb", Vector3(4.9, 0.15, -3.35), Vector3(5.1, 0.30, 0.30), Vector3.ZERO, Color(0.26, 0.24, 0.22), Color(0.90, 0.45, 0.12), 0.0)
	var l5_e_lintel := _spawn_static_box("L5_EastTrenchLintel", Vector3(4.9, 1.23, -3.35), Vector3(5.1, 0.30, 0.30), Vector3.ZERO, Color(0.20, 0.22, 0.28), Color.BLACK, 0.0)
	_attach_anti_vault_cap(l5_e_lintel, 0.30, 5.3, 6.0)
	_spawn_static_box("L5_EastAisleGuard", Vector3(2.35, 0.52, -5.95), Vector3(0.26, 1.04, 5.3), Vector3.ZERO, Color(0.22, 0.26, 0.34))
	_spawn_static_box("L5_EastBulkheadFloor", Vector3(4.9, -0.32, -5.95), Vector3(5.1, 0.8, 5.3), Vector3.ZERO, Color(0.16, 0.18, 0.24))
	east_bulkhead = _spawn_level_prefab("concrete_bulkhead", "L5_EastTrenchBulkhead", EAST_BULKHEAD_POS)
	east_bulkhead.mass = 14.0
	east_bulkhead.linear_damp = 1.6

	# Room A Modules: 9 FerroArmor + 5 RailDarts + 2 DipoleLances + 1 VolatileCanister (tests emitter_max=8!)
	for i in range(6):
		var fa := _spawn_level_prefab("ferro_armor", "L5_R1Armor_%d" % i, Vector3(1.8 + float(i % 3) * 1.1, 0.35, 1.6 + float(i / 3) * 1.2))
		r1_whip_weights.append(fa)
	for i in range(3):
		var fa_e := _spawn_level_prefab("ferro_armor", "L5_R1EastWhipArmor_%d" % i, Vector3(3.3 + float(i) * 0.80, 0.35, -0.5))
		r1_whip_weights.append(fa_e)
	for i in range(5):
		var rd := _spawn_level_prefab("rail_dart", "L5_R1Dart_%d" % i, Vector3(-5.3 + float(i) * 0.55, 0.36, -0.95))
		r1_darts.append(rd)
		r1_whip_weights.append(rd)
	var dl0 := _spawn_level_prefab("dipole_lance", "L5_R2Lance_0", Vector3(-2.4, -3.25, -15.2))
	var dl1 := _spawn_level_prefab("dipole_lance", "L5_R2Lance_1", Vector3(2.4, -3.25, -15.2))
	r1_whip_weights.append(dl0)
	r1_whip_weights.append(dl1)
	var vc0 := _spawn_level_prefab("volatile_canister", "L5_R1Volatile_0", Vector3(4.8, 0.38, 1.2))
	r1_whip_weights.append(vc0)

	# Gate A -> B at z = -8.5 m (4.8 m center aisle gate + 26-deg Drop-Shaft Bevel)
	_spawn_static_box("L5_GateAB_FrameW", Vector3(-5.05, 0.7, -8.5), Vector3(5.3, 1.4, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L5_GateAB_FrameE", Vector3(5.05, 0.7, -8.5), Vector3(5.3, 1.4, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	gate_ab_idx = _spawn_blast_door("L5_BlastDoor_AB", Vector3(0.0, 0.85, -8.5), 4.8, 1.7, Color(0.94, 0.42, 0.14))
	_spawn_static_box("L5_R2EntryBevel", Vector3(0.0, -0.36, -9.05), Vector3(4.8, 0.20, 1.25), Vector3(-26.0, 0.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.12, 0.55, 0.78))

	# =========================================================================
	# ROOM B (z = -8.5 .. -24.5 m, y = 0.0 -> -3.6 m): Eddy Drop + Stealth Mines
	# =========================================================================
	_spawn_static_box("L5_LowerFloor", Vector3(0.0, -4.0, -26.5), Vector3(15.6, 0.8, 36.6), Vector3.ZERO, Color(0.09, 0.12, 0.17))
	_spawn_static_box("L5_R2CliffWall", Vector3(0.0, -1.95, -8.5), Vector3(15.6, 3.3, 0.4), Vector3.ZERO, Color(0.14, 0.18, 0.24))
	_spawn_standalone_emitter("L5_ShaftEmitW", Vector3(-2.5, -1.6, -11.2), Vector3(0.0, 0.0, 90.0), 60.0, Vector3(1.0, 0.0, 0.0), Color(0.96, 0.54, 0.16))
	_spawn_standalone_emitter("L5_ShaftEmitE", Vector3(2.5, -1.6, -11.2), Vector3(0.0, 0.0, 90.0), 60.0, Vector3(-1.0, 0.0, 0.0), Color(0.96, 0.54, 0.16))

	for i in range(4):
		_spawn_level_prefab("copper_eddy_coil", "L5_R2ShaftCoil_%d" % i, Vector3(-1.35 + float(i) * 0.9, -3.25, -11.5))
	for i in range(3):
		_spawn_level_prefab("bismuth_cushion", "L5_R2Bismuth_%d" % i, Vector3(-1.2 + float(i) * 1.2, -3.30, -12.2))

	var mp := [Vector3(-1.15, -3.25, -19.2), Vector3(1.15, -3.25, -20.2)]
	var lp := [Vector3(-1.82, -3.25, -19.2), Vector3(1.82, -3.25, -20.2)]
	for i in range(2):
		r2_mine_inits.append(mp[i])
		r2_mines.append(_spawn_level_prefab("proximity_mine", "L5_R2Mine_%d" % i, mp[i]))
		r2_lures.append(_spawn_level_prefab("pairwise_lure", "L5_R2Lure_%d" % i, lp[i]))
		_spawn_pad_ring("L5_MineRing_%d" % i, Vector3(mp[i].x, -3.57, mp[i].z), 1.40, Color(1.0, 0.18, 0.16))

	_spawn_static_box("L5_GateBC_FrameW", Vector3(-4.85, -2.7, -24.5), Vector3(4.1, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L5_GateBC_FrameE", Vector3(4.85, -2.7, -24.5), Vector3(4.1, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	gate_bc_idx = _spawn_blast_door("L5_BlastDoor_BC", Vector3(0.0, -2.75, -24.5), 5.6, 1.7, Color(0.88, 0.22, 0.58))

	# =========================================================================
	# ROOM C (z = -24.5 .. -44.5 m, y = -3.6 -> -1.0 m): Repulsor, 6Hz AC & 28-deg Hoist
	# =========================================================================
	r3_seed = _spawn_level_prefab("reactor_seed", "L5_ReactorSeed", R3_SEED_POS)
	for i in range(3):
		_spawn_level_prefab("copper_eddy_coil", "L5_R3CoolCoil_%d" % i, Vector3(-1.2 + float(i) * 1.2, -3.25, -29.2))

	r3_conveyor = AnimatableBody3D.new()
	r3_conveyor.name = "L5_RepulsorConveyor"
	r3_conveyor.position = Vector3(0.0, -2.95, -26.8)
	var c_mi := MeshInstance3D.new()
	var c_tor := TorusMesh.new()
	c_tor.inner_radius = 0.22
	c_tor.outer_radius = 0.45
	c_mi.mesh = c_tor
	c_mi.material_override = _make_mat(Color(1.0, 0.28, 0.45), 0.8, 0.2, Color(1.0, 0.18, 0.35))
	r3_conveyor.add_child(c_mi)
	var c_mb := MagnetoBody.new()
	c_mb.name = "MagnetoBody"
	c_mb.material_class = MagnetoBody.MATERIAL_INERT
	c_mb.emitter_strength = 42.0
	c_mb.emitter_axis = Vector3(0.0, 1.0, 0.0)
	c_mb.standalone_emitter = true
	r3_conveyor.add_child(c_mb)
	add_child(r3_conveyor)

	r3_rotor = _spawn_level_prefab("ac_vault_rotor", "L5_R3ACRotor", R3_ROTOR_POS)
	r3_rotor.can_sleep = false
	r3_rotor.axis_lock_linear_x = true
	r3_rotor.axis_lock_linear_y = true
	r3_rotor.axis_lock_linear_z = true
	r3_rotor.axis_lock_angular_x = true
	r3_rotor.axis_lock_angular_z = true
	r3_rotor_prev = r3_rotor.rotation.y

	_spawn_static_box("L5_GateV_FrameW", Vector3(-4.85, -2.7, -33.2), Vector3(4.1, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("L5_GateV_FrameE", Vector3(4.85, -2.7, -33.2), Vector3(4.1, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	gate_vault_idx = _spawn_blast_door("L5_BlastDoor_Vault", Vector3(0.0, -2.75, -33.2), 5.6, 1.7, Color(0.18, 0.85, 0.62))

	# 28-deg Cryo-Glass Ramp (y = -3.6 -> -0.98 m, z = -34.0 .. -39.5 m, full 15.2 m width) + Dual Overhead Mag-Hoist
	_spawn_static_box(
		"L5_CryoGlassRamp", Vector3(0.0, -2.44, -36.95), Vector3(15.2, 0.20, 5.90),
		Vector3(28.0, 0.0, 0.0), Color(0.24, 0.58, 0.82), Color(0.14, 0.68, 0.96), 0.03
	)
	_spawn_static_box(
		"L5_UpperMasterDeck", Vector3(0.0, -2.29, -41.9), Vector3(15.2, 2.62, 5.0),
		Vector3.ZERO, Color(0.14, 0.22, 0.32), Color(0.15, 0.85, 0.58)
	)
	_spawn_static_box("L5_NorthBackWall", Vector3(0.0, -0.5, -44.5), Vector3(15.6, 6.2, 0.4), Vector3.ZERO, Color(0.14, 0.17, 0.23))

	_spawn_standalone_emitter("L5_HoistLower", Vector3(0.0, 0.55, -36.2), Vector3(28.0, 0.0, 0.0), 16.0, Vector3(0.0, 0.88, -0.47), Color(0.20, 0.90, 1.0))
	_spawn_standalone_emitter("L5_HoistUpper", Vector3(0.0, 1.85, -39.2), Vector3(28.0, 0.0, 0.0), 16.0, Vector3(0.0, 0.88, -0.47), Color(0.20, 0.90, 1.0))
	_register_hoist_zone(Vector3(0.0, -2.0, -36.6), 4.1, Vector3(0.0, 0.44, -0.90), 1440.0, -0.30)
	_spawn_pad_ring("L5_MasterExtractionRing", Vector3(0.0, -0.94, -41.6), 1.25, Color(0.18, 0.96, 0.58))

	# Diegetic 3D Master Crucible Interlocks (Room A AND-gate beacons + Room B Piezo Rails + Room C Hoist Guides)
	lock_beacon_w_l5 = _spawn_diegetic_laser_bar("L5_LockBeacon_WestRailgun", Vector3(-1.35, 1.82, -8.35), Vector3(1.9, 0.10, 0.10), Color(1.0, 0.22, 0.16))
	lock_beacon_e_l5 = _spawn_diegetic_laser_bar("L5_LockBeacon_EastWhip", Vector3(1.35, 1.82, -8.35), Vector3(1.9, 0.10, 0.10), Color(1.0, 0.22, 0.16))
	piezo_rail_w_l5 = _spawn_diegetic_laser_bar("L5_PiezoRailW", Vector3(-2.65, -1.65, -10.8), Vector3(0.09, 3.1, 0.09), Color(0.98, 0.62, 0.16))
	piezo_rail_e_l5 = _spawn_diegetic_laser_bar("L5_PiezoRailE", Vector3(2.65, -1.65, -10.8), Vector3(0.09, 3.1, 0.09), Color(0.98, 0.62, 0.16))
	hoist_guide_w_l5 = _spawn_diegetic_laser_bar("L5_HoistGuideW", Vector3(-3.8, -2.32, -36.95), Vector3(0.09, 0.09, 5.8), Color(0.22, 0.55, 0.92), Vector3(28.0, 0.0, 0.0))
	hoist_guide_e_l5 = _spawn_diegetic_laser_bar("L5_HoistGuideE", Vector3(3.8, -2.32, -36.95), Vector3(0.09, 0.09, 5.8), Color(0.22, 0.55, 0.92), Vector3(28.0, 0.0, 0.0))


func _level_on_volatile_blast(origin: Vector3, _hits: int) -> void:
	if east_bulkhead != null and not r1_whip_done and whip_spin_window_l5 > 0.0 and spin_input_window > 0.0:
		if origin.distance_to(EAST_BULKHEAD_POS) < 3.0 and origin.z < -3.2:
			r1_whip_done = true
			east_bulkhead.apply_central_impulse(Vector3(4.0, 3.0, -24.0))
			_award("l5_whip", 400)
			_log_event("ROOM A Volatile Whip Shockwave breached East Bulkhead!")


func _level_step(delta: float) -> void:
	var cp := core.global_position
	mine_cd_l5 = maxf(0.0, mine_cd_l5 - delta)
	if r3_conveyor != null:
		r3_conveyor.position.x = sin(elapsed_time * 1.9) * 3.2

	# 1. Room A1: West Chasm Polarity Railgun (`Q + E` 3x Pulse accelerator boost after unlatch!)
	if field.field_enabled and field.polarity < 0 and field.get_mode() == 1:
		solenoid_pulse_window_l5 = 0.22
	else:
		solenoid_pulse_window_l5 = maxf(0.0, solenoid_pulse_window_l5 - delta)

	if solenoid_pulse_window_l5 > 0.0 and field.field_enabled and field.polarity < 0:
		for d_rb2: RigidBody3D in r1_darts:
			if d_rb2 != null and is_instance_valid(d_rb2) and not d_rb2.freeze:
				var last_t := float(d_rb2.get_meta("solenoid_boost_t", -10.0))
				if elapsed_time - last_t > 0.45 and d_rb2.global_position.distance_to(cp) < 2.6:
					d_rb2.set_meta("solenoid_boost_t", elapsed_time)
					d_rb2.set_meta("solenoid_charged", true)
					var aim_xz := Vector2(WEST_BREAKER_POS.x - d_rb2.global_position.x, WEST_BREAKER_POS.z - d_rb2.global_position.z).normalized()
					var vy := 5.2 if d_rb2.global_position.z > cp.z + 0.1 else 4.3
					d_rb2.linear_velocity = Vector3(aim_xz.x * 14.5, vy, aim_xz.y * 14.5)

	if not r1_chasm_done:
		var hit_w := false
		for d_rb: RigidBody3D in r1_darts:
			if d_rb != null and is_instance_valid(d_rb) and bool(d_rb.get_meta("solenoid_charged", false)):
				if d_rb.global_position.z < -6.20 and d_rb.global_position.y > 0.78 and d_rb.global_position.x < -2.2:
					if d_rb.linear_velocity.length() > 3.8 or d_rb.global_position.distance_to(WEST_BREAKER_POS) < 1.45:
						hit_w = true
						if west_breaker != null:
							west_breaker.apply_central_impulse(Vector3(0.0, 4.0, -32.0))
						break
		if hit_w:
			r1_chasm_done = true
			_award("l5_railgun", 400)
			_log_event("ROOM A West Chasm Breaker tripped by 3x-Pulsed Railgun!")

	# 2. Room A2: East Standoff Centrifugal Whip (`J/L + Space`, continuous spin >= 2.2 rad through 0.78 m window!)
	if absf(core.angular_velocity.y) >= 3.0 and spin_input_window > 0.0:
		whip_spin_window_l5 = 1.80
	else:
		whip_spin_window_l5 = maxf(0.0, whip_spin_window_l5 - delta)

	if not r1_whip_done and east_bulkhead != null:
		var disp_e := east_bulkhead.global_position.distance_to(EAST_BULKHEAD_POS)
		var whip_hit := false
		var valid_whip_l5 := whip_spin_window_l5 > 0.0 and spin_input_window > 0.0
		for w_rb: RigidBody3D in r1_whip_weights:
			if w_rb != null and is_instance_valid(w_rb):
				if w_rb.global_position.z < -3.50 and w_rb.global_position.x > 2.3 and w_rb.linear_velocity.length() > 2.4:
					if w_rb.global_position.distance_to(east_bulkhead.global_position) < 2.05:
						whip_hit = true
						if valid_whip_l5:
							east_bulkhead.apply_central_impulse(Vector3(0.0, 3.0, -32.0))
						break
		if valid_whip_l5 and (disp_e > 0.22 or whip_hit):
			r1_whip_done = true
			_award("l5_whip", 400)
			_log_event("ROOM A East Trench Bulkhead smashed by Centrifugal Whip!")

	# Strictly AND-gated Room A -> Room B transition!
	if r1_chasm_done and r1_whip_done and not _is_door_open(gate_ab_idx):
		_set_door_open(gate_ab_idx, true)
		_log_event("GATE A->B Both Room A Capability Locks cleared -> Eddy Drop-Shaft OPEN!")

	# 3. Room B1: Fragile-Sensor Copper Eddy Drop-Shaft (`y = 0.0 -> -3.6 m`)
	if _is_door_open(gate_ab_idx) and not r2_drop_done and cp.z < -8.2 and cp.z > -15.5:
		if cp.y < -0.2 and cp.y > -2.95:
			if field.field_enabled and core.linear_velocity.y < -0.25:
				var drag_f := clampf(-core.linear_velocity.y * 145.0 * field.strength, 0.0, 640.0)
				core.apply_central_force(Vector3(0.0, drag_f, 0.0))
				shaft_peak_drag_l5 = maxf(shaft_peak_drag_l5, drag_f)
			shaft_max_fall_l5 = maxf(shaft_max_fall_l5, -core.linear_velocity.y)
			if shaft_max_fall_l5 > 5.6 and cp.y < -1.9:
				shaft_impact_faults += 1
				shaft_max_fall_l5 = 0.0
				shaft_peak_drag_l5 = 0.0
				core.linear_velocity = Vector3.ZERO
				core.angular_velocity = Vector3.ZERO
				core.global_position = Vector3(0.0, 0.55, -7.2)
				field.global_position = core.global_position
				_log_event("FAULT  Unbraked drop >5.6 m/s! Keep Core Field ACTIVE in Eddy Shaft!")
				return
		if cp.y <= -2.85 and shaft_peak_drag_l5 >= 80.0 and shaft_max_fall_l5 <= 5.6:
			r2_drop_done = true
			_award("l5_eddy_drop", 400)
			_log_event("ROOM B Soft Eddy-Braked landing verified!")

	# 4. Room B2: Cold-Core Stealth Mine Conduit
	if r2_drop_done and not r2_mines_done:
		var near_m := false
		for i in range(r2_mines.size()):
			var m_rb := r2_mines[i]
			if m_rb != null and not r2_mine_disarmed[i]:
				var dc := m_rb.global_position.distance_to(cp)
				if dc < 3.6:
					near_m = true
				if field.field_enabled and dc < 1.42 and mine_cd_l5 <= 0.0:
					mine_cd_l5 = 0.75
					mine_detonations += 1
					stealth_dwell_l5 = 0.0
					var pdir := (cp - m_rb.global_position).normalized()
					pdir.y = 0.12
					core.apply_central_impulse(pdir.normalized() * 68.0)
					_log_event("ALERT  Mine #%d tripped! Hold [SPACE] Cold-Core Stealth!" % (i + 1))
		if not field.field_enabled and near_m:
			stealth_dwell_l5 += delta
		elif field.field_enabled:
			stealth_dwell_l5 = maxf(0.0, stealth_dwell_l5 - delta * 2.5)
		for i in range(r2_mines.size()):
			if not r2_mine_disarmed[i] and r2_mines[i] != null:
				var pulled := r2_mines[i].global_position.distance_to(r2_mine_inits[i])
				var dl := r2_mines[i].global_position.distance_to(r2_lures[i].global_position)
				if not field.field_enabled and stealth_dwell_l5 >= 0.42 and (pulled > 0.12 or dl < 0.56):
					r2_mine_disarmed[i] = true
					if audio != null:
						audio.play_mine_disarmed()
		if r2_mine_disarmed[0] or r2_mine_disarmed[1]:
			r2_mines_done = true
			_set_door_open(gate_bc_idx, true)
			_award("l5_stealth", 450)
			_log_event("GATE B->C Conduit Mine disarmed via Cold-Core Stealth -> Vault OPEN!")

	# 5. Room C1: 6.0 Hz AC Resonance Turbine
	if r3_rotor != null:
		var cy := r3_rotor.rotation.y
		var dy := absf(angle_difference(cy, r3_rotor_prev))
		r3_rotor_prev = cy
		if r2_mines_done and not r3_ac_done and field.field_enabled and field.get_mode() == 2:
			if cp.distance_to(r3_rotor.global_position) < 3.6:
				r3_rotor_accum += dy
		if r2_mines_done and not r3_ac_done and r3_rotor_accum >= 2.8:
			r3_ac_done = true
			_set_door_open(gate_vault_idx, true)
			_award("l5_ac_lock", 450)
			_log_event("ROOM C 6Hz AC Turbine synchronized -> Cryo-Hoist Ramp OPEN!")

	# 6. Room C2: 28-deg Cryo-Glass Ramp Slip + Tilt-Coupled Overhead Mag-Hoist Extraction
	if cp.z < -34.25 and cp.z > -39.15 and cp.y > -3.35 and cp.y < -0.52:
		var ms := clampf(float(field.get_assembly_mass()) / 20.0, 1.0, max_mass_drive_scale)
		core.apply_central_force(Vector3(0.0, -5.0, 34.5) * core.mass * ms)
		if Vector2(tilt_pitch, tilt_roll).length() < 0.30 and core.linear_velocity.z < 0.0:
			core.linear_velocity.z *= 0.88

	# Update Diegetic 3D Master Crucible Interlocks (readable even when [H] HUD is hidden!)
	_set_laser_bar_state(
		lock_beacon_w_l5,
		Color(0.18, 0.96, 0.58) if r1_chasm_done else Color(1.0, 0.22, 0.16),
		0.88, 2.8, not _is_door_open(gate_ab_idx)
	)
	_set_laser_bar_state(
		lock_beacon_e_l5,
		Color(0.18, 0.96, 0.58) if r1_whip_done else Color(1.0, 0.48, 0.12),
		0.88, 2.8, not _is_door_open(gate_ab_idx)
	)
	var strobe_l5 := 0.55 + 0.45 * sin(elapsed_time * 16.0)
	if r2_drop_done:
		_set_laser_bar_state(piezo_rail_w_l5, Color(0.18, 0.95, 0.55), 0.55, 1.8, true)
		_set_laser_bar_state(piezo_rail_e_l5, Color(0.18, 0.95, 0.55), 0.55, 1.8, true)
	elif not field.field_enabled or (-core.linear_velocity.y) > 4.5:
		_set_laser_bar_state(piezo_rail_w_l5, Color(1.0, 0.14, 0.14), 0.95, 2.8 + strobe_l5 * 1.6, true)
		_set_laser_bar_state(piezo_rail_e_l5, Color(1.0, 0.14, 0.14), 0.95, 2.8 + strobe_l5 * 1.6, true)
	else:
		_set_laser_bar_state(piezo_rail_w_l5, Color(0.98, 0.65, 0.16), 0.80, 2.4, true)
		_set_laser_bar_state(piezo_rail_e_l5, Color(0.98, 0.65, 0.16), 0.80, 2.4, true)

	var tilt_ok_l5 := field.field_enabled and Vector2(tilt_pitch, tilt_roll).length() >= 0.30
	var hc_l5 := Color(0.18, 0.98, 0.72) if tilt_ok_l5 else Color(0.24, 0.48, 0.85)
	_set_laser_bar_state(hoist_guide_w_l5, hc_l5, 0.90 if tilt_ok_l5 else 0.48, 3.2 if tilt_ok_l5 else 1.4, true)
	_set_laser_bar_state(hoist_guide_e_l5, hc_l5, 0.90 if tilt_ok_l5 else 0.48, 3.2 if tilt_ok_l5 else 1.4, true)

	if r3_ac_done and not r3_extract_done and r3_seed != null:
		var dc_pad := Vector2(cp.x - R3_EXTRACT_POS.x, cp.z - R3_EXTRACT_POS.z).length()
		var ds_pad := r3_seed.global_position.distance_to(R3_EXTRACT_POS)
		if dc_pad < 1.60 and cp.y > -0.75 and (r3_seed.freeze or ds_pad < 2.65):
			r3_extract_done = true
			_award("l5_master_extract", 750)


func _level_status_line() -> String:
	return "Crucible     : R1[Railgun:%s Whip:%s] | R2[Eddy:%s Stealth:%s] | R3[6Hz:%.1f/2.8 Hoist:%s] | Culls:%d" % [
		"OK" if r1_chasm_done else "..",
		"OK" if r1_whip_done else "..",
		"OK" if r2_drop_done else "..",
		"OK" if r2_mines_done else "..",
		r3_rotor_accum,
		"OK" if r3_extract_done else "..",
		signal_culled_count
	]


func _level_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "l5_r1_chasm_railgun",
			"label": "1. [Room A] Fire Polarity Railgun (Q + E 3x Pulse) Across West Chasm Moat",
			"verb": "railgun",
			"strict_chasm": true,
			"target_pos": WEST_BREAKER_POS,
			"secondary_pos": WEST_FIRING_SPOT,
			"completed": r1_chasm_done,
			"priority": 1
		},
		{
			"id": "l5_r1_volatile_whip",
			"label": "2. [Room A] Spin-Whip (J/L + Space) Armor Through East Window to Detonate Volatile Trench",
			"verb": "whip",
			"prefer_volatile": false,
			"min_whip_modules": 3,
			"standoff_dist": 1.90,
			"release_range": 3.45,
			"required_spin": 3.4,
			"target_pos": EAST_BULKHEAD_POS,
			"secondary_pos": EAST_WHIP_STAGE,
			"completed": r1_whip_done,
			"priority": 2
		},
		{
			"id": "l5_r2_eddy_drop",
			"label": "3. [Room B] Descend -3.6m Copper Drop-Shaft with Active Eddy Airbraking (<5.6 m/s)",
			"verb": "eddy_shaft",
			"target_pos": Vector3(0.0, 0.55, -1.8) if (core.global_position.y > -0.2 and absf(core.global_position.x) > 1.65) else R2_SHAFT_POS,
			"completed": r2_drop_done,
			"priority": 3
		},
		{
			"id": "l5_r2_stealth_mines",
			"label": "4. [Room B] Disarm Dual Conduit Mines via Cold-Core Stealth ([Space] + Pairwise Lure)",
			"verb": "stealth_mine",
			"target_pos": r2_mines[0].global_position if r2_mines.size() > 0 else Vector3(-1.15, -3.25, -19.2),
			"secondary_pos": r2_lures[0].global_position if r2_lures.size() > 0 else Vector3(-1.82, -3.25, -19.2),
			"completed": r2_mines_done,
			"priority": 4
		},
		{
			"id": "l5_r3_ac_vault",
			"label": "5. [Room C] Synchronize 6.0 Hz AC Turbine Lock ([3] / [Tab]) Past Repulsor Conveyor",
			"verb": "ac_lock",
			"target_pos": Vector3(0.0, -3.05, -30.3),
			"completed": r3_ac_done,
			"priority": 5
		},
		{
			"id": "l5_r3_hoist_extract",
			"label": "6. [Room C] Latch ReactorSeed & Tilt Dipole (Arrows) Under Overhead Mag-Hoist to Extract",
			"verb": "hoist_climb",
			"target_pos": R3_EXTRACT_POS,
			"secondary_pos": r3_seed.global_position if r3_seed != null else R3_SEED_POS,
			"completed": r3_extract_done,
			"priority": 6
		}
	]


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 45.0,
		"personas": ["skirmisher", "hoarder"],
		"required_capabilities": [
			{
				"ablate": "no_polarity_flip",
				"must_block_objective": "l5_r1_chasm_railgun",
				"capability_label": "Polarity Flip (Q) Selective Magnet Repulsion"
			},
			{
				"ablate": "no_pulse",
				"must_block_objective": "l5_r1_chasm_railgun",
				"capability_label": "3x Capacitor Pulse (E) Long-Range Chasm Volley"
			},
			{
				"ablate": "no_whip_spin",
				"must_block_objective": "l5_r1_volatile_whip",
				"capability_label": "Centrifugal Whip Spin-Throw (J/L + Space)"
			},
			{
				"ablate": "no_eddy_brake",
				"must_block_objective": "l5_r2_eddy_drop",
				"capability_label": "Active Copper Eddy Drop-Shaft Airbrake"
			},
			{
				"ablate": "no_stealth",
				"must_block_objective": "l5_r2_stealth_mines",
				"capability_label": "Cold-Core Stealth Mine Disarm (Space)"
			},
			{
				"ablate": "no_ac",
				"must_block_objective": "l5_r3_ac_vault",
				"capability_label": "6.0 Hz AC Resonance Lockpicking (3 / Tab)"
			},
			{
				"ablate": "no_tilt",
				"must_block_objective": "l5_r3_hoist_extract",
				"capability_label": "28-deg Cryo-Ramp Overhead Mag-Hoist Tilt (Arrows)"
			}
		]
	}
