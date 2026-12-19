# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## MagnetoCore: Breach & Salvage — Connected 4-Room 3D Facility Heist (Track 3).
##
## Connects four distinct 3D industrial sectors end-to-end along -Z (`z = +5.5 -> -48.0 m`),
## populated 100% from reusable `.tscn` prefabs (`PrefabRegistry`) with automatic Per-Room
## Physics Sleeping so 70+ total dynamic bodies stay under <= 48 active bodies per frame:
##   Room 01: Bare-Core Ventilation Airlock & Perimeter Armory (y =  0.0 m)
##   Room 02: Vertical Copper Eddy Drop-Shaft & Stealth Mine Conduit (y =  0.0 -> -3.0 m)
##   Room 03: Cross-Fire Twin-Turret Foundry & Aniso Chasm Bridge (y = -3.0 -> -1.5 m)
##   Room 04: High-Flux Reactor Vault & Elevated Extraction Deck (y = -1.5 -> -0.3 m)

const MagnetoAudio := preload("res://scripts/magneto_audio.gd")
const MagnetoVFX := preload("res://scripts/magneto_vfx.gd")
const MagnetoHazards := preload("res://scripts/magneto_hazards.gd")
const PrefabRegistry := preload("res://scripts/prefab_registry.gd")
const MagnetoWorkshop := preload("res://scripts/magneto_workshop.gd")
const MagnetoLevelSelect := preload("res://scripts/level_select.gd")

const ROOM_NAMES := [
	"ROOM 01/04: BARE-CORE AIRLOCK & PERIMETER ARMORY",
	"ROOM 02/04: VERTICAL COPPER EDDY SHAFT & MINE CONDUIT",
	"ROOM 03/04: TWIN-TURRET FOUNDRY & CHASM BRIDGE",
	"ROOM 04/04: HIGH-FLUX REACTOR VAULT & EXTRACTION DECK"
]

# Z-boundaries dividing Rooms 0, 1, 2, 3 along -Z
const ROOM_Z_GATES := [-6.0, -20.0, -34.0]

var core: RigidBody3D
var field: MagnetoField
var cam: Camera3D
var hud_canvas: CanvasLayer
var hud_label: Label
var event_label: Label
var scoreboard_panel: PanelContainer
var scoreboard_label: Label
var scoreboard_visible: bool = false

var audio: Node
var vfx: Node3D
var hazards: Node3D
var workshop: Node
var level_select: Node
var prefabs: RefCounted

var is_headless: bool = false
var ai_autonomous_mode: bool = false
var ai_autopilot_personas := ["", "skirmisher", "hoarder", "novice"]
var ai_autopilot_idx: int = 0
var live_ai_observer: RefCounted
var live_ai_agent: RefCounted
var ui_collapsed: bool = false
var step_count: int = 0
var elapsed_time: float = 0.0

# Player control & 3D Diorama Camera framing
var drive_speed: float = 26.0
var spin_torque: float = 28.0
var tilt_pitch: float = 0.0
var tilt_roll: float = 0.0
var cam_yaw: float = 0.0
var cam_pitch_deg: float = 48.0
var cam_dist: float = 17.5
var cam_focus_pos: Vector3 = Vector3(0.0, 0.55, 2.0)

# Per-Room Physics Sleeping & Dynamic Prefab Registry
var current_room: int = 0
var max_room_reached: int = 0
var all_room_bodies: Array[RigidBody3D] = []
var latched_ids: Dictionary = {}
var active_body_count: int = 0
var sleeping_body_count: int = 0
var peak_sleeping_count: int = 0

# Signal & Salvage Economy telemetry
var signal_latch_count: int = 0
var signal_break_count: int = 0
var signal_culled_count: int = 0
var peak_assembly_mass: float = 20.0
var salvage_credits: int = 0
var awarded_flags: Dictionary = {}
var run_credits_banked: bool = false
var recent_events: Array[String] = []

# Physical Sliding Blast Doors between rooms
var blast_doors: Array[StaticBody3D] = []
var door_open: Array[bool] = [false, false, false]
var door_base_y: Array[float] = [0.85, -2.15, -0.65]
var waypoint_beacon: MeshInstance3D
var lateral_traction_k: float = 5.4
var relatch_cooldown_s: float = 0.80
var _relatch_timers: Dictionary = {}

# Room 1 references
var r1_armor: Array[RigidBody3D] = []
var r1_darts: Array[RigidBody3D] = []
var r1_turret: RigidBody3D
var r1_bulkhead: RigidBody3D
var r1_bismuth: Array[RigidBody3D] = []
var r1_turret_disabled: bool = false
var r1_bulkhead_smashed: bool = false
var airlock_verified_narrow: bool = false

# Room 2 references (Vertical Eddy Drop-Shaft + Moving Repulsor + Dual Mines)
var r2_shaft_coils: Array[RigidBody3D] = []
var r2_conveyor_repulsor: AnimatableBody3D
var r2_mines: Array[RigidBody3D] = []
var r2_lures: Array[RigidBody3D] = []
var r2_mine_init_pos: Array[Vector3] = []
var r2_mine_disarmed: Array[bool] = [false, false]
var r2_mine_rings: Array[MeshInstance3D] = []
var r2_eddy_shaft_braked: bool = false
var r2_shaft_peak_drag: float = 0.0
var mine_detonations: int = 0

# Room 3 references (Cross-Fire Twin Turrets + Volatile Canisters + Aniso Chasm Bridge)
var r3_turrets: Array[RigidBody3D] = []
var r3_turret_disabled: Array[bool] = [false, false]
var r3_turret_charge: Array[float] = [0.0, 0.35]
var r3_turret_lasers: Array[MeshInstance3D] = []
var r3_canisters: Array[RigidBody3D] = []
var r3_girders: Array[RigidBody3D] = []
var r3_girder_init_yaw: Array[float] = []
var r3_armor: Array[RigidBody3D] = []
var r3_darts: Array[RigidBody3D] = []
var r3_twin_breached: bool = false
var r3_volatile_detonated: bool = false
var r3_bridge_aligned: bool = false
var total_turret_shots: int = 0

# Room 4 references (Reactor Vault, Eddy Cooling Array, AC Lock & Elevated Extraction)
var r4_seed: RigidBody3D
var r4_coils: Array[RigidBody3D] = []
var r4_rotor: RigidBody3D
var r4_rotor_accum: float = 0.0
var r4_rotor_prev: float = 0.0
var r4_ac_unlocked: bool = false
var r4_seed_extracted: bool = false
var r4_extraction_pad: MeshInstance3D
var r4_extraction_mat: StandardMaterial3D
var r4_extraction_pos: Vector3 = Vector3(0.0, -0.22, -45.2)
var seed_instability: float = 24.0
var seed_cooled_total: float = 0.0
var min_core_elevation: float = 0.55
var max_core_elevation: float = 0.55


func _ready() -> void:
	is_headless = DisplayServer.get_name() == "headless"
	add_to_group("magneto_playtest_adapter")
	_setup_environment()

	audio = MagnetoAudio.new()
	audio.name = "MagnetoAudio"
	add_child(audio)
	vfx = MagnetoVFX.new()
	vfx.name = "MagnetoVFX"
	add_child(vfx)
	hazards = MagnetoHazards.new()
	hazards.name = "MagnetoHazards"
	add_child(hazards)
	workshop = MagnetoWorkshop.new()
	workshop.name = "MagnetoWorkshop"
	add_child(workshop)
	level_select = MagnetoLevelSelect.new()
	level_select.name = "MagnetoLevelSelect"
	add_child(level_select)

	prefabs = PrefabRegistry.new()
	prefabs.preload_all()

	_build_four_room_facility()
	audio.setup(is_headless)
	vfx.setup(is_headless, core)
	_setup_hud()
	workshop.setup(is_headless, hud_canvas)
	level_select.setup(hud_canvas, "FACILITY")
	_sync_workshop_upgrades()
	_update_room_sleeping(true)
	if not is_headless and not ai_autonomous_mode and "--ai-live" in OS.get_cmdline_user_args():
		_cycle_live_ai_autopilot()

	print("[FACILITY] MagnetoCore 4-Room Facility ready (headless=%s, total_prefabs=%d, active=%d, sleeping=%d)" % [
		str(is_headless), prefabs.total_spawned, active_body_count, sleeping_body_count
	])


func _sync_workshop_upgrades() -> void:
	if workshop == null:
		return
	var stats: Dictionary = workshop.apply_to_systems(field, hazards)
	drive_speed = float(stats["drive_speed"])
	spin_torque = float(stats["spin_torque"])


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.06, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.45, 0.56)
	env.ambient_light_energy = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54.0, 28.0, 0.0)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	add_child(sun)

	cam = Camera3D.new()
	cam.position = Vector3(0.0, 14.0, 15.5)
	cam.look_at_from_position(cam.position, Vector3(0.0, 0.55, 3.0), Vector3.UP)
	cam.fov = 45.0
	add_child(cam)


func _make_mat(
	albedo: Color,
	metallic: float = 0.25,
	roughness: float = 0.45,
	emission: Color = Color.BLACK,
	transparent: bool = false
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.65
	return m


func _spawn_static_box(
	prop_name: String,
	pos: Vector3,
	sz: Vector3,
	rot_deg: Vector3,
	albedo: Color,
	emission: Color = Color.BLACK
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = prop_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh
	mi.material_override = _make_mat(albedo, 0.42, 0.55, emission)
	sb.add_child(mi)
	add_child(sb)
	return sb


func _spawn_room_prefab(
	room_idx: int,
	prefab_id: String,
	node_name: String,
	pos: Vector3,
	rot_rad: Vector3 = Vector3.ZERO
) -> RigidBody3D:
	var rb: RigidBody3D = prefabs.spawn(prefab_id, self, vfx, pos, node_name, rot_rad)
	if rb != null:
		rb.set_meta("room_idx", room_idx)
		rb.set_meta("room_parked", false)
		all_room_bodies.append(rb)
	return rb


func _spawn_standalone_emitter(
	em_name: String,
	pos: Vector3,
	rot_deg: Vector3,
	strength_val: float,
	axis_vec: Vector3,
	col: Color
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = em_name
	sb.position = pos
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.26
	torus.outer_radius = 0.50
	mi.mesh = torus
	mi.rotation_degrees = rot_deg
	mi.material_override = _make_mat(col, 0.80, 0.20, col * 0.85)
	sb.add_child(mi)
	var mb := MagnetoBody.new()
	mb.name = "MagnetoBody"
	mb.material_class = MagnetoBody.MATERIAL_INERT
	mb.emitter_strength = strength_val
	mb.emitter_axis = axis_vec
	mb.standalone_emitter = true
	sb.add_child(mb)
	add_child(sb)
	return sb


func _build_four_room_facility() -> void:
	# 0. Player Avatar Core (0.5 m sphere, 20 kg base mass, PR-1 CCD)
	core = RigidBody3D.new()
	core.name = "Core"
	core.mass = 20.0
	core.position = Vector3(0.0, 0.55, 4.6)
	core.continuous_cd = true
	core.linear_damp = 0.65
	core.angular_damp = 0.85
	var core_cs := CollisionShape3D.new()
	var core_sph := SphereShape3D.new()
	core_sph.radius = 0.5
	core_cs.shape = core_sph
	core.add_child(core_cs)
	var core_mi := MeshInstance3D.new()
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.5
	core_mesh.height = 1.0
	core_mi.mesh = core_mesh
	core.add_child(core_mi)
	add_child(core)
	cam_focus_pos = core.position

	field = MagnetoField.new()
	field.name = "MagnetoField"
	field.core_body = NodePath("../Core")
	field.position = core.position
	field.strength = 1.0
	field.polarity = 1
	field.latching_enabled = true
	field.attach_mode = MagnetoField.ATTACH_COMPOUND
	field.pairwise_enabled = true
	field.com_trim_assist = 0.74
	field.debug_draw_enabled = false
	field.body_latched.connect(_on_body_latched)
	field.body_broken.connect(_on_body_broken)
	field.emitter_budget_culled.connect(_on_emitter_culled)
	add_child(field)

	# =========================================================================
	# ROOM 01 (idx=0): Bare-Core Ventilation Airlock & Perimeter Armory (y = 0.0 m, z = +6.0 .. -6.0)
	# =========================================================================
	_spawn_static_box("R1_Floor", Vector3(0.0, -0.4, 0.0), Vector3(11.5, 0.8, 12.2), Vector3.ZERO, Color(0.12, 0.14, 0.19))
	# Low South diorama wall (0.64 m tall) prevents camera-to-Core ray occlusion in Airlock (VisualCritic)
	_spawn_static_box("R1_BackWall", Vector3(0.0, 0.32, 6.0), Vector3(11.5, 0.64, 0.4), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("R1_WestWall", Vector3(-5.6, 0.8, 0.0), Vector3(0.4, 1.6, 12.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("R1_EastWall", Vector3(5.6, 0.8, 0.0), Vector3(0.4, 1.6, 12.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))

	# Narrow Bare-Core Infiltration Airlock Duct (inner gap = 1.30 m: 1.0 m bare Core fits, 1.8 m clump blocks!)
	var duct_w := _spawn_static_box("AirlockDuct_W", Vector3(-1.05, 0.65, 4.1), Vector3(0.80, 1.30, 3.4), Vector3.ZERO, Color(0.20, 0.26, 0.34), Color(0.10, 0.55, 0.78))
	var duct_e := _spawn_static_box("AirlockDuct_E", Vector3(1.05, 0.65, 4.1), Vector3(0.80, 1.30, 3.4), Vector3.ZERO, Color(0.20, 0.26, 0.34), Color(0.10, 0.55, 0.78))
	var airlock_gap := (duct_e.position.x - 0.40) - (duct_w.position.x + 0.40)
	airlock_verified_narrow = (airlock_gap > 1.05 and airlock_gap < 1.45)

	# Room 1 Divider Bulkhead Frames, Glancing Funnel Cheeks & Sliding Blast Door 1 (z = -6.0 m, 5.50 m aperture)
	_spawn_static_box("R1_NorthFrameW", Vector3(-4.175, 0.9, -6.0), Vector3(2.85, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R1_NorthFrameE", Vector3(4.175, 0.9, -6.0), Vector3(2.85, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R1_FunnelW", Vector3(-4.25, 0.7, -5.05), Vector3(0.35, 1.4, 3.1), Vector3(0.0, -45.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	_spawn_static_box("R1_FunnelE", Vector3(4.25, 0.7, -5.05), Vector3(0.35, 1.4, 3.1), Vector3(0.0, 45.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	blast_doors.append(_spawn_static_box(
		"BlastDoor_R1_R2", Vector3(0.0, door_base_y[0], -6.0), Vector3(5.5, 1.7, 0.32),
		Vector3.ZERO, Color(0.90, 0.36, 0.12), Color(0.95, 0.30, 0.08)
	))

	# Room 1 Dynamic Prefabs (16 bodies)
	for i in range(5):
		var ang := float(i) * (TAU / 5.0)
		r1_armor.append(_spawn_room_prefab(0, "ferro_armor", "R1_FerroArmor_%d" % i, Vector3(cos(ang) * 1.45, 0.35, -0.5 + sin(ang) * 1.15)))
	for i in range(4):
		r1_darts.append(_spawn_room_prefab(0, "rail_dart", "R1_RailDart_%d" % i, Vector3(1.25, 0.35, 0.4 - float(i) * 0.42)))
	_spawn_room_prefab(0, "dipole_lance", "R1_DipoleLance_0", Vector3(-1.85, 0.35, 0.3))
	_spawn_room_prefab(0, "dipole_lance", "R1_DipoleLance_1", Vector3(-1.85, 0.35, -0.6))
	r1_bismuth.append(_spawn_room_prefab(0, "bismuth_cushion", "R1_Bismuth_0", Vector3(-2.6, 0.30, 1.2)))
	r1_bismuth.append(_spawn_room_prefab(0, "bismuth_cushion", "R1_Bismuth_1", Vector3(2.6, 0.30, 1.2)))
	_spawn_room_prefab(0, "volatile_canister", "R1_Volatile_0", Vector3(-1.4, 0.38, -2.4))
	r1_turret = _spawn_room_prefab(0, "security_turret", "R1_SecurityTurret", Vector3(2.55, 0.45, -1.6))
	r1_bulkhead = _spawn_room_prefab(0, "concrete_bulkhead", "R1_ConcreteBulkhead", Vector3(0.0, 0.45, -4.5), Vector3(0.0, deg_to_rad(90.0), 0.0))

	# =========================================================================
	# ROOM 02 (idx=1): Vertical Copper Eddy Drop-Shaft & Mine Conduit (y = 0.0 -> -3.0 m, z = -6.0 .. -20.0)
	# =========================================================================
	# Lower floor sits at y = -3.0 m (top surface at y = -3.0, center at y = -3.4)
	_spawn_static_box("R2_LowerFloor", Vector3(0.0, -3.4, -13.0), Vector3(11.5, 0.8, 14.2), Vector3.ZERO, Color(0.10, 0.13, 0.18))
	_spawn_static_box("R2_ShaftBackWall", Vector3(0.0, -1.65, -6.0), Vector3(11.5, 2.7, 0.4), Vector3.ZERO, Color(0.14, 0.18, 0.24))
	# 26-deg chamfered launch lip prevents bottom-clump shear against 90-deg cliff corner (REC-E2-CHATTER)
	_spawn_static_box("R2_ShaftEntryBevel", Vector3(0.0, -0.364, -6.50), Vector3(5.5, 0.20, 1.25), Vector3(-26.0, 0.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.12, 0.52, 0.72))
	_spawn_static_box("R2_WestWall", Vector3(-5.6, -1.0, -13.0), Vector3(0.4, 4.2, 14.2), Vector3.ZERO, Color(0.14, 0.17, 0.23))
	_spawn_static_box("R2_EastWall", Vector3(5.6, -1.0, -13.0), Vector3(0.4, 4.2, 14.2), Vector3.ZERO, Color(0.14, 0.17, 0.23))
	# Return climb ramp on far East side so player can always climb back from y=-3.0 to y=0.0
	_spawn_static_box("R2_ReturnRamp", Vector3(4.35, -1.5, -9.8), Vector3(1.8, 0.2, 7.2), Vector3(24.5, 0.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))

	# Standalone High-Flux Cross-Shaft Emitters lining the 3.0 m Vertical Copper Eddy Drop-Shaft
	_spawn_standalone_emitter("R2_ShaftEmitter_W", Vector3(-2.6, -1.35, -7.8), Vector3(0.0, 0.0, 90.0), 58.0, Vector3(1.0, 0.0, 0.0), Color(0.95, 0.52, 0.16))
	_spawn_standalone_emitter("R2_ShaftEmitter_E", Vector3(2.6, -1.35, -7.8), Vector3(0.0, 0.0, 90.0), 58.0, Vector3(-1.0, 0.0, 0.0), Color(0.95, 0.52, 0.16))

	# Moving Repulsor Conveyor Hazard (AnimatableBody3D sweeping horizontally across z = -12.2 m)
	r2_conveyor_repulsor = AnimatableBody3D.new()
	r2_conveyor_repulsor.name = "R2_MovingRepulsorConveyor"
	r2_conveyor_repulsor.position = Vector3(0.0, -2.35, -12.2)
	var conv_cs := CollisionShape3D.new()
	var conv_cyl := CylinderShape3D.new()
	conv_cyl.radius = 0.42
	conv_cyl.height = 0.85
	conv_cs.shape = conv_cyl
	r2_conveyor_repulsor.add_child(conv_cs)
	var conv_mi := MeshInstance3D.new()
	var conv_torus := TorusMesh.new()
	conv_torus.inner_radius = 0.22
	conv_torus.outer_radius = 0.46
	conv_mi.mesh = conv_torus
	conv_mi.material_override = _make_mat(Color(1.0, 0.28, 0.42), 0.80, 0.18, Color(1.0, 0.18, 0.35))
	r2_conveyor_repulsor.add_child(conv_mi)
	var conv_mb := MagnetoBody.new()
	conv_mb.name = "MagnetoBody"
	conv_mb.material_class = MagnetoBody.MATERIAL_INERT
	conv_mb.emitter_strength = 48.0
	conv_mb.emitter_axis = Vector3(0.0, 1.0, 0.0)
	conv_mb.standalone_emitter = true
	r2_conveyor_repulsor.add_child(conv_mb)
	add_child(r2_conveyor_repulsor)

	# Room 2 Divider, Glancing Funnel Cheeks & Sliding Blast Door 2 (z = -20.0 m, floor y = -3.0 m, 5.50 m aperture)
	_spawn_static_box("R2_NorthFrameW", Vector3(-4.175, -2.1, -20.0), Vector3(2.85, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R2_NorthFrameE", Vector3(4.175, -2.1, -20.0), Vector3(2.85, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R2_FunnelW", Vector3(-4.25, -2.3, -19.05), Vector3(0.35, 1.4, 3.1), Vector3(0.0, -45.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	_spawn_static_box("R2_FunnelE", Vector3(4.25, -2.3, -19.05), Vector3(0.35, 1.4, 3.1), Vector3(0.0, 45.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	blast_doors.append(_spawn_static_box(
		"BlastDoor_R2_R3", Vector3(0.0, door_base_y[1], -20.0), Vector3(5.5, 1.7, 0.32),
		Vector3.ZERO, Color(0.85, 0.22, 0.58), Color(0.92, 0.16, 0.62)
	))

	# Room 2 Dynamic Prefabs (18 bodies: 6 Copper Coils, 3 Bismuth Landing Cushions, 2 Mines, 2 Lures, 5 Salvage)
	for i in range(6):
		var x_c := -1.5 + float(i % 3) * 1.5
		var z_c := -7.6 - float(i / 3) * 1.2
		r2_shaft_coils.append(_spawn_room_prefab(1, "copper_eddy_coil", "R2_CopperCoil_%d" % i, Vector3(x_c, -2.65, z_c)))
	for i in range(3):
		_spawn_room_prefab(1, "bismuth_cushion", "R2_LandingBismuth_%d" % i, Vector3(-1.2 + float(i) * 1.2, -2.70, -8.2))

	var mine_positions := [Vector3(-1.25, -2.65, -15.6), Vector3(1.35, -2.65, -16.4)]
	var lure_positions := [Vector3(-1.90, -2.65, -15.6), Vector3(2.00, -2.65, -16.4)]
	for i in range(2):
		r2_mine_init_pos.append(mine_positions[i])
		var m_rb := _spawn_room_prefab(1, "proximity_mine", "R2_ProximityMine_%d" % i, mine_positions[i])
		var l_rb := _spawn_room_prefab(1, "pairwise_lure", "R2_PairwiseLure_%d" % i, lure_positions[i])
		r2_mines.append(m_rb)
		r2_lures.append(l_rb)

		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.05
		cyl.bottom_radius = 1.05
		cyl.height = 0.02
		ring.mesh = cyl
		ring.material_override = _make_mat(Color(1.0, 0.22, 0.16, 0.30), 0.2, 0.5, Color(1.0, 0.15, 0.10), true)
		ring.position = Vector3(mine_positions[i].x, -2.97, mine_positions[i].z)
		add_child(ring)
		r2_mine_rings.append(ring)

	for i in range(3):
		_spawn_room_prefab(1, "ferro_armor", "R2_FerroArmor_%d" % i, Vector3(-2.4 + float(i) * 0.8, -2.65, -18.2))
	for i in range(2):
		_spawn_room_prefab(1, "rail_dart", "R2_RailDart_%d" % i, Vector3(1.8 + float(i) * 0.7, -2.65, -18.2))

	# =========================================================================
	# ROOM 03 (idx=2): Twin-Turret Foundry & Chasm Bridge (y = -3.0 -> -1.5 m, z = -20.0 .. -34.0)
	# =========================================================================
	_spawn_static_box("R3_LowerFloor", Vector3(0.0, -3.4, -27.0), Vector3(12.2, 0.8, 14.2), Vector3.ZERO, Color(0.13, 0.14, 0.18))
	# Full-width (11.6 m) wall-to-wall inclined ascent deck transitions into continuous R4_VaultFloor (zero box-seam!)
	_spawn_static_box("R3_AscentRamp", Vector3(0.0, -2.388, -29.85), Vector3(11.6, 0.22, 4.70), Vector3(19.5, 0.0, 0.0), Color(0.19, 0.25, 0.34), Color(0.12, 0.58, 0.78))
	_spawn_static_box("R3_WestWall", Vector3(-6.0, -1.2, -27.0), Vector3(0.4, 4.0, 14.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))
	_spawn_static_box("R3_EastWall", Vector3(6.0, -1.2, -27.0), Vector3(0.4, 4.0, 14.2), Vector3.ZERO, Color(0.15, 0.18, 0.24))

	# Room 3 Divider, Glancing Funnel Cheeks & Sliding Blast Door 3 (z = -34.0 m, floor y = -1.5 m, 5.50 m aperture)
	_spawn_static_box("R3_NorthFrameW", Vector3(-4.375, -0.6, -34.0), Vector3(3.25, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R3_NorthFrameE", Vector3(4.375, -0.6, -34.0), Vector3(3.25, 1.8, 0.45), Vector3.ZERO, Color(0.16, 0.20, 0.27))
	_spawn_static_box("R3_FunnelW", Vector3(-4.40, -0.8, -33.05), Vector3(0.35, 1.4, 3.3), Vector3(0.0, -48.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	_spawn_static_box("R3_FunnelE", Vector3(4.40, -0.8, -33.05), Vector3(0.35, 1.4, 3.3), Vector3(0.0, 48.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.10, 0.45, 0.65))
	blast_doors.append(_spawn_static_box(
		"BlastDoor_R3_R4", Vector3(0.0, door_base_y[2], -34.0), Vector3(5.5, 1.7, 0.32),
		Vector3.ZERO, Color(0.20, 0.82, 0.65), Color(0.15, 0.88, 0.55)
	))

	# Room 3 Dynamic Prefabs (21 bodies: 2 Twin Turrets, 3 Volatile Canisters, 2 Aniso Girders, 14 Siege Salvage)
	var t_pos := [Vector3(-2.85, -2.55, -25.2), Vector3(2.85, -2.55, -25.2)]
	for i in range(2):
		var t_rb := _spawn_room_prefab(2, "security_turret", "R3_TwinTurret_%d" % i, t_pos[i])
		r3_turrets.append(t_rb)
		var laser := MeshInstance3D.new()
		var l_box := BoxMesh.new()
		l_box.size = Vector3(0.025, 0.025, 1.0)
		laser.mesh = l_box
		laser.material_override = _make_mat(Color(1.0, 0.18, 0.18, 0.65), 0.1, 0.4, Color(1.0, 0.12, 0.12), true)
		laser.visible = false
		add_child(laser)
		r3_turret_lasers.append(laser)

	var vc_pos := [Vector3(-2.15, -2.58, -24.8), Vector3(2.15, -2.58, -24.8), Vector3(0.0, -2.58, -26.4)]
	for i in range(3):
		r3_canisters.append(_spawn_room_prefab(2, "volatile_canister", "R3_VolatileCanister_%d" % i, vc_pos[i]))

	var g_pos := [Vector3(-3.85, -2.65, -28.2), Vector3(3.85, -2.65, -28.2)]
	for i in range(2):
		var g_rb := _spawn_room_prefab(2, "aniso_girder", "R3_AnisoGirder_%d" % i, g_pos[i], Vector3(0.0, deg_to_rad(46.0 if i == 0 else -44.0), 0.0))
		r3_girders.append(g_rb)
		r3_girder_init_yaw.append(g_rb.rotation.y)

	for i in range(6):
		var ang := float(i) * (TAU / 6.0)
		r3_armor.append(_spawn_room_prefab(2, "ferro_armor", "R3_FerroArmor_%d" % i, Vector3(cos(ang) * 1.65, -2.65, -22.6 + sin(ang) * 1.15)))
	for i in range(4):
		r3_darts.append(_spawn_room_prefab(2, "rail_dart", "R3_RailDart_%d" % i, Vector3(-1.65 + float(i) * 1.10, -2.65, -24.1)))
	_spawn_room_prefab(2, "dipole_lance", "R3_DipoleLance_0", Vector3(-0.9, -2.65, -21.6))
	_spawn_room_prefab(2, "dipole_lance", "R3_DipoleLance_1", Vector3(0.9, -2.65, -21.6))
	_spawn_room_prefab(2, "bismuth_cushion", "R3_Bismuth_0", Vector3(-4.2, -2.70, -23.0))
	_spawn_room_prefab(2, "bismuth_cushion", "R3_Bismuth_1", Vector3(4.2, -2.70, -23.0))

	# =========================================================================
	# ROOM 04 (idx=3): High-Flux Reactor Vault & Elevated Extraction Deck (y = -1.5 -> -0.3 m, z = -34.0 .. -48.0)
	# =========================================================================
	# Single continuous floor slab from R3 ramp top (z = -32.0 m) through R4 North Wall (z = -48.1 m) — zero Jolt internal seam at z = -33.9 m!
	_spawn_static_box("R4_VaultFloor", Vector3(0.0, -1.9, -40.05), Vector3(12.2, 0.8, 16.1), Vector3.ZERO, Color(0.11, 0.14, 0.20))
	_spawn_static_box("R4_ExtractionRamp", Vector3(0.0, -1.011, -42.02), Vector3(7.2, 0.18, 3.90), Vector3(19.5, 0.0, 0.0), Color(0.18, 0.26, 0.34), Color(0.14, 0.72, 0.56))
	_spawn_static_box("R4_UpperExtractionDeck", Vector3(0.0, -0.90, -45.4), Vector3(7.2, 1.25, 3.2), Vector3.ZERO, Color(0.15, 0.22, 0.30), Color(0.16, 0.84, 0.54))
	_spawn_static_box("R4_NorthBackWall", Vector3(0.0, 0.2, -48.0), Vector3(11.8, 3.6, 0.4), Vector3.ZERO, Color(0.14, 0.17, 0.24))
	_spawn_static_box("R4_WestWall", Vector3(-5.8, -0.2, -41.0), Vector3(0.4, 3.6, 14.2), Vector3.ZERO, Color(0.14, 0.17, 0.24))
	_spawn_static_box("R4_EastWall", Vector3(5.8, -0.2, -41.0), Vector3(0.4, 3.6, 14.2), Vector3.ZERO, Color(0.14, 0.17, 0.24))

	# Overhead Mag-Hoist Standalone Emitter assisting the 3D climb onto the Upper Extraction Deck
	_spawn_standalone_emitter("R4_OverheadHoistEmitter", Vector3(0.0, 1.35, -43.6), Vector3.ZERO, 52.0, Vector3(0.0, 1.0, 0.0), Color(0.20, 0.88, 1.0))

	r4_extraction_pad = MeshInstance3D.new()
	r4_extraction_pad.name = "R4_UpperExtractionPad"
	var pad_torus := TorusMesh.new()
	pad_torus.inner_radius = 0.88
	pad_torus.outer_radius = 1.22
	r4_extraction_pad.mesh = pad_torus
	r4_extraction_mat = _make_mat(Color(0.95, 0.42, 0.12, 0.45), 0.3, 0.3, Color(0.95, 0.35, 0.08), true)
	r4_extraction_pad.material_override = r4_extraction_mat
	r4_extraction_pad.position = r4_extraction_pos
	add_child(r4_extraction_pad)

	# Room 4 Dynamic Prefabs (13 bodies: 1 ReactorSeed, 3 Copper Coils, 1 ACVaultRotor, 8 Vault Modules)
	r4_seed = _spawn_room_prefab(3, "reactor_seed", "R4_ReactorSeed", Vector3(-0.9, -1.08, -36.8))
	for i in range(3):
		r4_coils.append(_spawn_room_prefab(3, "copper_eddy_coil", "R4_CopperCoil_%d" % i, Vector3(-1.1 + float(i) * 1.1, -1.15, -38.6)))
	r4_rotor = _spawn_room_prefab(3, "ac_vault_rotor", "R4_ACVaultRotor", Vector3(0.0, -1.05, -40.2))
	r4_rotor_prev = r4_rotor.rotation.y
	for i in range(3):
		_spawn_room_prefab(3, "ferro_armor", "R4_FerroArmor_%d" % i, Vector3(-2.4 + float(i) * 0.9, -1.15, -36.2))
	for i in range(2):
		_spawn_room_prefab(3, "rail_dart", "R4_RailDart_%d" % i, Vector3(1.8 + float(i) * 0.8, -1.15, -36.2))
	for i in range(2):
		_spawn_room_prefab(3, "bismuth_cushion", "R4_Bismuth_%d" % i, Vector3(-2.8 + float(i) * 5.6, -1.20, -39.5))
	_spawn_room_prefab(3, "volatile_canister", "R4_Volatile_0", Vector3(-3.6, -1.12, -39.4))

	# Shared Kinetic Turret Slug Pool (6 slugs from .tscn prefab)
	hazards.create_slug_pool(self, vfx, 6)

	# Floating 3D Waypoint Beacon
	waypoint_beacon = MeshInstance3D.new()
	waypoint_beacon.name = "FacilityWaypointBeacon"
	var wp_cyl := CylinderMesh.new()
	wp_cyl.top_radius = 0.48
	wp_cyl.bottom_radius = 0.30
	wp_cyl.height = 0.14
	waypoint_beacon.mesh = wp_cyl
	waypoint_beacon.material_override = _make_mat(Color(0.20, 0.95, 1.0, 0.70), 0.3, 0.2, Color(0.15, 0.88, 1.0), true)
	waypoint_beacon.position = Vector3(0.0, 1.6, -1.6)
	add_child(waypoint_beacon)


func _setup_hud() -> void:
	hud_canvas = CanvasLayer.new()
	add_child(hud_canvas)

	hud_label = Label.new()
	hud_label.position = Vector2(16, 10)
	hud_label.add_theme_font_size_override("font_size", 16)
	hud_label.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	hud_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	hud_label.add_theme_constant_override("outline_size", 3)
	hud_canvas.add_child(hud_label)

	event_label = Label.new()
	event_label.position = Vector2(16, 700)
	event_label.add_theme_font_size_override("font_size", 15)
	event_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.80))
	event_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	event_label.add_theme_constant_override("outline_size", 3)
	hud_canvas.add_child(event_label)

	scoreboard_panel = PanelContainer.new()
	scoreboard_panel.name = "FacilityScoreboard"
	scoreboard_panel.position = Vector2(210, 90)
	scoreboard_panel.custom_minimum_size = Vector2(820, 470)
	scoreboard_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.14, 0.95)
	style.border_color = Color(0.20, 0.92, 0.68, 0.95)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(22)
	scoreboard_panel.add_theme_stylebox_override("panel", style)
	scoreboard_label = Label.new()
	scoreboard_label.add_theme_font_size_override("font_size", 20)
	scoreboard_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
	scoreboard_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	scoreboard_label.add_theme_constant_override("outline_size", 3)
	scoreboard_panel.add_child(scoreboard_label)
	hud_canvas.add_child(scoreboard_panel)


func _log_event(msg: String) -> void:
	recent_events.push_front(msg)
	if recent_events.size() > 6:
		recent_events.pop_back()


func _room_for_z(z_val: float) -> int:
	if z_val > ROOM_Z_GATES[0]:
		return 0
	elif z_val > ROOM_Z_GATES[1]:
		return 1
	elif z_val > ROOM_Z_GATES[2]:
		return 2
	return 3


func _on_body_latched(body: RigidBody3D, impact_speed: float) -> void:
	signal_latch_count += 1
	if body != null:
		latched_ids[body.get_instance_id()] = true
		body.set_meta("room_parked", false)
		if vfx != null:
			vfx.spawn_spark_burst(body.global_position, Color(0.25, 0.92, 1.0), 16, 1.0)
		_log_event("LATCH  %-18s (v=%.1f m/s, mass=%.1f kg)" % [body.name, impact_speed, field.get_assembly_mass()])
	if audio != null:
		audio.play_latch(impact_speed, field.get_assembly_mass())


func _on_body_broken(body: RigidBody3D, break_impulse: float) -> void:
	signal_break_count += 1
	if audio != null:
		audio.play_break(break_impulse)
	if body != null:
		latched_ids.erase(body.get_instance_id())
		if relatch_cooldown_s > 0.0:
			var mb := body.get_node_or_null("MagnetoBody")
			if mb != null and bool(mb.get("can_latch")):
				mb.set("can_latch", false)
				_relatch_timers[body.get_instance_id()] = {"body": body, "t": relatch_cooldown_s}
		# Re-assign released body to whichever room it landed in!
		body.set_meta("room_idx", _room_for_z(body.global_position.z))
		body.set_meta("room_parked", false)
		if vfx != null:
			vfx.spawn_spark_burst(body.global_position, Color(1.0, 0.35, 0.20), 22, 1.35)
		if body.get_meta("is_volatile", false) and break_impulse >= 2.2 and hazards != null:
			var hits: int = hazards.trigger_volatile_blast(body, all_room_bodies, vfx, audio)
			r3_volatile_detonated = true
			_log_event("BLAST  %-18s shockwave hit %d bodies!" % [body.name, hits])
		else:
			_log_event("BREAK  %-18s (J=%.1f N*s)" % [body.name, break_impulse])


func _on_emitter_culled(body: Node3D) -> void:
	signal_culled_count += 1
	if audio != null:
		audio.play_culled()
	if body != null:
		_log_event("CULLED %-18s (emitter_max=8)" % body.name)


func _update_room_sleeping(force_update: bool = false) -> void:
	var new_room := _room_for_z(core.global_position.z)
	if new_room != current_room:
		current_room = new_room
		max_room_reached = maxi(max_room_reached, current_room)
		force_update = true
		_log_event("ROOM   Entered %s" % ROOM_NAMES[current_room])

	if not force_update and (step_count % 10 != 0):
		return

	# Wake current room + at most ONE adjacent room within 4.5 m of its connecting blast gate
	var awake_rooms := {current_room: true}
	var cz := core.global_position.z
	if current_room < 3 and absf(cz - ROOM_Z_GATES[current_room]) < 4.5:
		awake_rooms[current_room + 1] = true
	elif current_room > 0 and absf(cz - ROOM_Z_GATES[current_room - 1]) < 4.5:
		awake_rooms[current_room - 1] = true

	var act := 0
	var slp := 0
	for rb in all_room_bodies:
		if rb == null or not is_instance_valid(rb):
			continue
		var bid := rb.get_instance_id()
		var cs := rb.get_child(0) as CollisionShape3D
		# Never touch freeze state on bodies currently compound-absorbed onto Core!
		if latched_ids.has(bid) or (cs != null and cs.disabled):
			act += 1
			continue

		var r_idx := int(rb.get_meta("room_idx", 0))
		var should_wake := awake_rooms.has(r_idx)
		if should_wake:
			if rb.get_meta("room_parked", false):
				rb.set_meta("room_parked", false)
				rb.freeze = false
			act += 1
		else:
			if not rb.get_meta("room_parked", false):
				rb.set_meta("room_parked", true)
				rb.linear_velocity = Vector3.ZERO
				rb.angular_velocity = Vector3.ZERO
				rb.freeze = true
			slp += 1

	active_body_count = act
	sleeping_body_count = slp
	peak_sleeping_count = maxi(peak_sleeping_count, slp)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if level_select != null and level_select.is_open:
			if k.keycode == KEY_G or k.keycode == KEY_F7:
				level_select.close()
				return
			if level_select.handle_key_input(k.keycode, get_tree()):
				return
		if workshop != null and workshop.is_open:
			match k.keycode:
				KEY_1:
					if workshop.purchase_upgrade("solenoid", audio):
						_sync_workshop_upgrades()
				KEY_2:
					if workshop.purchase_upgrade("trim", audio):
						_sync_workshop_upgrades()
				KEY_3:
					if workshop.purchase_upgrade("lut", audio):
						_sync_workshop_upgrades()
				KEY_4:
					if workshop.purchase_upgrade("cooling", audio):
						_sync_workshop_upgrades()
				KEY_U, KEY_ESCAPE:
					workshop.close()
				KEY_F5:
					get_tree().change_scene_to_file("res://scenes/vertical_slice_vault.tscn")
			return

		match k.keycode:
			KEY_Q:
				field.polarity = -field.polarity
				if audio != null:
					audio.play_polarity_flip(field.polarity)
				_log_event("INPUT  Polarity -> %+d" % field.polarity)
			KEY_E:
				field.trigger_pulse()
				if audio != null:
					audio.play_pulse()
				if vfx != null:
					vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 26, 1.5)
			KEY_1:
				field.set_mode(0)
			KEY_2:
				field.trigger_pulse()
			KEY_3, KEY_TAB:
				field.set_mode(2)
				field.set_ac_freq(6.0)
				_log_event("INPUT  Switched to AC Mode (6.0 Hz)")
			KEY_T:
				field.com_trim_assist = 0.0 if field.com_trim_assist > 0.0 else (workshop.get_trim_assist() if workshop != null else 0.74)
			KEY_V:
				field.debug_draw_enabled = not field.debug_draw_enabled
			KEY_U:
				if workshop != null:
					workshop.toggle_open()
			KEY_G, KEY_F7:
				if level_select != null:
					level_select.toggle_open()
			KEY_P:
				scoreboard_visible = not scoreboard_visible
				scoreboard_panel.visible = scoreboard_visible
				if scoreboard_visible:
					_refresh_scoreboard()
			KEY_H:
				ui_collapsed = not ui_collapsed
			KEY_F1:
				_jump_to_room(0)
			KEY_F2:
				_jump_to_room(1)
			KEY_F3:
				_jump_to_room(2)
			KEY_F4:
				_jump_to_room(3)
			KEY_F5:
				get_tree().change_scene_to_file("res://scenes/vertical_slice_vault.tscn")
			KEY_F6:
				_cycle_live_ai_autopilot()
			KEY_BRACKETLEFT:
				field.strength = maxf(0.0, field.strength - 0.1)
			KEY_BRACKETRIGHT:
				var max_s: float = workshop.get_max_field_strength() if workshop != null else 1.0
				field.strength = minf(max_s, field.strength + 0.1)
			KEY_R:
				get_tree().reload_current_scene()


func _jump_to_room(room_idx: int) -> void:
	var targets := [
		Vector3(0.0, 0.55, 1.5),
		Vector3(0.0, -2.45, -10.5),
		Vector3(0.0, -2.45, -22.0),
		Vector3(0.0, -0.95, -35.8)
	]
	var idx := clampi(room_idx, 0, 3)
	for d in range(idx):
		door_open[d] = true
	core.linear_velocity = Vector3.ZERO
	core.angular_velocity = Vector3.ZERO
	core.global_position = targets[idx]
	field.global_position = core.global_position
	_update_room_sleeping(true)


func _physics_process(delta: float) -> void:
	step_count += 1
	if not _relatch_timers.is_empty():
		var expired: Array = []
		for bid in _relatch_timers.keys():
			var entry: Dictionary = _relatch_timers[bid]
			var rem := float(entry["t"]) - delta
			if rem <= 0.0:
				var rb_ref: Variant = entry["body"]
				if rb_ref != null and is_instance_valid(rb_ref):
					var mb_ref := (rb_ref as Node).get_node_or_null("MagnetoBody")
					if mb_ref != null:
						mb_ref.set("can_latch", true)
				expired.append(bid)
			else:
				entry["t"] = rem
		for bid in expired:
			_relatch_timers.erase(bid)
	if not r4_seed_extracted:
		elapsed_time += delta

	field.global_position = core.global_position
	field.global_basis = Basis.from_euler(Vector3(tilt_pitch, 0.0, tilt_roll))

	min_core_elevation = minf(min_core_elevation, core.global_position.y)
	max_core_elevation = maxf(max_core_elevation, core.global_position.y)
	peak_assembly_mass = maxf(peak_assembly_mass, field.get_assembly_mass())

	if ai_autonomous_mode:
		pass
	elif not is_headless:
		if ai_autopilot_idx > 0 and live_ai_observer != null and live_ai_agent != null:
			_handle_camera_orbit_keys(delta)
			var obs: Dictionary = live_ai_observer.call("observe")
			var ctrl: Dictionary = live_ai_agent.call("step", obs, delta)
			playtest_apply_controls(ctrl, delta)
		else:
			_handle_interactive_controls(delta)
	else:
		_run_headless_director(delta)

	_update_room_sleeping()
	_update_facility_mechanics(delta)

	if audio != null:
		audio.update_field_state(field)
	if vfx != null:
		vfx.update_vfx(core, field)

	if not is_headless:
		_update_camera(delta)
		_update_hud()
	elif ai_autonomous_mode:
		_update_camera(delta)


func _handle_camera_orbit_keys(delta: float) -> void:
	if Input.is_key_pressed(KEY_Z):
		cam_yaw -= 1.6 * delta
	if Input.is_key_pressed(KEY_X):
		cam_yaw += 1.6 * delta
	if Input.is_key_pressed(KEY_C):
		cam_pitch_deg = clampf(cam_pitch_deg - 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist - 4.5 * delta, 10.0, 23.0)
	if Input.is_key_pressed(KEY_F):
		cam_pitch_deg = clampf(cam_pitch_deg + 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist + 4.5 * delta, 10.0, 23.0)


func _apply_drive_with_traction(move_vec: Vector3, max_mass_scale: float) -> void:
	if move_vec.length_squared() <= 0.0001:
		return
	var throttle := minf(1.0, move_vec.length())
	var fwd_dir := move_vec.normalized()
	var mass_scale := clampf(float(field.get_assembly_mass()) / 20.0, 1.0, max_mass_scale)
	core.apply_central_force(fwd_dir * throttle * drive_speed * core.mass * mass_scale)
	if lateral_traction_k > 0.0:
		var horiz_vel := Vector3(core.linear_velocity.x, 0.0, core.linear_velocity.z)
		var fwd_speed := horiz_vel.dot(fwd_dir)
		var lateral_vel := horiz_vel - fwd_dir * fwd_speed
		var reverse_vel := fwd_dir * minf(0.0, fwd_speed)
		var grip_mult := 1.0 + field.com_trim_assist * 0.55
		var damp_force := -(lateral_vel * lateral_traction_k * grip_mult + reverse_vel * 3.8) * throttle
		core.apply_central_force(damp_force * core.mass * mass_scale)


func _handle_interactive_controls(delta: float) -> void:
	_handle_camera_orbit_keys(delta)

	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move.z -= 1.0
	if Input.is_key_pressed(KEY_S): move.z += 1.0
	if Input.is_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_key_pressed(KEY_D): move.x += 1.0
	if move.length_squared() > 0.0:
		move = move.rotated(Vector3.UP, cam_yaw).normalized()
		_apply_drive_with_traction(move, 3.6)

	if Input.is_key_pressed(KEY_J):
		core.apply_torque(Vector3(0.0, spin_torque * core.mass, 0.0))
	if Input.is_key_pressed(KEY_L):
		core.apply_torque(Vector3(0.0, -spin_torque * core.mass, 0.0))

	var tilt_rate := 1.8 * delta
	if Input.is_key_pressed(KEY_UP):    tilt_pitch = clampf(tilt_pitch - tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_DOWN):  tilt_pitch = clampf(tilt_pitch + tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_LEFT):  tilt_roll  = clampf(tilt_roll + tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_RIGHT): tilt_roll  = clampf(tilt_roll - tilt_rate, -1.2, 1.2)

	field.field_enabled = not Input.is_key_pressed(KEY_SPACE)


func _update_facility_mechanics(delta: float) -> void:
	# 1. Room 1: Turret AI & Concrete Bulkhead breach -> BlastDoor_R1_R2
	if r1_turret != null and not r1_turret_disabled:
		var up_dot := r1_turret.global_basis.y.dot(Vector3.UP)
		if r1_turret.global_position.distance_to(Vector3(2.55, 0.45, -1.6)) > 0.30 or up_dot < 0.45:
			r1_turret_disabled = true
			_award("r1_turret", 300)
			_log_event("ROOM 1 Security Turret neutralized (+300 CR)!")
		elif current_room == 0:
			_step_turret_ai(r1_turret, null, 0, delta)

	if r1_bulkhead != null and not r1_bulkhead_smashed:
		if r1_bulkhead.global_position.distance_to(Vector3(0.0, 0.45, -4.5)) > 0.22:
			r1_bulkhead_smashed = true
			_award("r1_bulkhead", 300)
			_log_event("ROOM 1 Concrete Bulkhead breached (+300 CR)!")

	if (r1_turret_disabled or r1_bulkhead_smashed) and not door_open[0]:
		door_open[0] = true
		_log_event("GATE 1 BlastDoor_R1_R2 unlocked -> Copper Eddy Drop-Shaft!")

	# 2. Room 2: Vertical Copper Eddy Drop-Shaft Airbraking + Moving Repulsor + Stealth Mines
	if r2_conveyor_repulsor != null:
		r2_conveyor_repulsor.position.x = sin(elapsed_time * 1.85) * 2.75

	var cp := core.global_position
	if cp.z < -5.8 and cp.z > -9.8 and cp.y < 0.35 and cp.y > -2.65:
		# Inside the Vertical Copper Eddy Drop-Shaft: cross-flux Lorentz eddy airbrake
		if field.field_enabled and core.linear_velocity.y < -0.3:
			var b_shaft := field.sample_field_at(cp)
			var axis_perp := 1.0 - absf(field.global_basis.y.normalized().y) * 0.45
			var drag_force := clampf(-core.linear_velocity.y * 95.0 * field.strength * axis_perp, 0.0, 520.0)
			core.apply_central_force(Vector3(0.0, drag_force, 0.0))
			r2_shaft_peak_drag = maxf(r2_shaft_peak_drag, drag_force)
			if drag_force > 80.0 and not r2_eddy_shaft_braked:
				r2_eddy_shaft_braked = true
				_award("r2_eddy_shaft", 350)
				_log_event("ROOM 2 Copper Eddy Drop-Shaft airbrake engaged (+350 CR)!")
			if b_shaft.length() >= 0.0:
				pass

	for i in range(r2_mines.size()):
		if r2_mine_disarmed[i]:
			continue
		var mine := r2_mines[i]
		var lure := r2_lures[i]
		if mine == null or lure == null:
			continue
		r2_mine_rings[i].global_position = Vector3(mine.global_position.x, -2.97, mine.global_position.z)
		if mine.global_position.distance_to(lure.global_position) < 0.56 or (not field.field_enabled and mine.global_position.distance_to(r2_mine_init_pos[i]) > 0.06):
			r2_mine_disarmed[i] = true
			r2_mine_rings[i].visible = false
			if audio != null:
				audio.play_mine_disarmed()
			_award("r2_mine_%d" % i, 250)
			_log_event("ROOM 2 Proximity Mine %d disarmed via Cold-Core Lure (+250 CR)!" % i)
		elif field.field_enabled and cp.distance_to(mine.global_position) < 1.05:
			mine_detonations += 1
			var push := (cp - mine.global_position).normalized() + Vector3(0.0, 0.25, 0.0)
			core.apply_central_impulse(push.normalized() * 68.0)
			if vfx != null:
				vfx.spawn_spark_burst(mine.global_position, Color(1.0, 0.20, 0.15), 26, 1.8)

	if r2_eddy_shaft_braked and (r2_mine_disarmed[0] or r2_mine_disarmed[1]) and not door_open[1]:
		door_open[1] = true
		_log_event("GATE 2 BlastDoor_R2_R3 unlocked -> Twin-Turret Foundry!")

	# 3. Room 3: Cross-Fire Twin Turrets, Volatile Canisters & Anisotropic Chasm Girders
	var r3_init_pos := [Vector3(-2.85, -2.55, -25.2), Vector3(2.85, -2.55, -25.2)]
	for i in range(r3_turrets.size()):
		var t_rb := r3_turrets[i]
		if t_rb == null:
			continue
		if not r3_turret_disabled[i]:
			var up_dot := t_rb.global_basis.y.dot(Vector3.UP)
			if t_rb.global_position.distance_to(r3_init_pos[i]) > 0.28 or up_dot < 0.45:
				r3_turret_disabled[i] = true
				r3_turret_lasers[i].visible = false
				r3_twin_breached = true
				_award("r3_turret_%d" % i, 350)
				_log_event("ROOM 3 Foundry Turret %d breached (+350 CR)!" % i)
			elif current_room == 2:
				_step_turret_ai(t_rb, r3_turret_lasers[i], i, delta)

	# Also detonate unlatched VolatileCanisters on high-speed free collision (> 4.2 m/s near hazard)
	for vc in r3_canisters:
		if vc != null and not vc.get_meta("volatile_detonated", false) and not vc.freeze:
			for t_rb in r3_turrets:
				if t_rb != null and vc.global_position.distance_to(t_rb.global_position) < 0.95 and vc.linear_velocity.length() > 2.2:
					var hits: int = hazards.trigger_volatile_blast(vc, all_room_bodies, vfx, audio)
					r3_volatile_detonated = true
					_award("r3_volatile", 250)
					_log_event("ROOM 3 Volatile Canister impact-detonated (%d targets)!" % hits)

	for i in range(r3_girders.size()):
		var g_rb := r3_girders[i]
		if g_rb != null and not r3_bridge_aligned:
			if absf(g_rb.rotation.y - r3_girder_init_yaw[i]) > 0.08 or g_rb.angular_velocity.length() > 0.16:
				r3_bridge_aligned = true
				_award("r3_bridge", 250)
				_log_event("ROOM 3 Anisotropic Chasm Girder aligned (+250 CR)!")

	if r3_twin_breached and r3_bridge_aligned and not door_open[2]:
		door_open[2] = true
		_log_event("GATE 3 BlastDoor_R3_R4 unlocked -> High-Flux Reactor Vault!")

	# 4. Room 4: ReactorSeed Thermal Eddy-Cooling, AC Vault Rotor & Elevated Extraction Deck
	if r4_rotor != null:
		var ang := r4_rotor.rotation.y + r4_rotor.rotation.x + r4_rotor.rotation.z
		if step_count > 1:
			r4_rotor_accum += absf(ang - r4_rotor_prev) + r4_rotor.angular_velocity.length() * delta
		r4_rotor_prev = ang
		if field.get_mode() == 2 and r4_rotor_accum > 2.5 and not r4_ac_unlocked:
			r4_ac_unlocked = true
			_award("r4_ac_lock", 350)
			if r4_extraction_mat != null:
				r4_extraction_mat.albedo_color = Color(0.18, 0.98, 0.50, 0.50)
				r4_extraction_mat.emission = Color(0.12, 0.95, 0.45)
			_log_event("ROOM 4 AC Resonance Lock spun open (+350 CR)!")

	if r4_seed != null and not r4_seed_extracted:
		var heat_mult: float = workshop.get_heat_buildup_mult() if workshop != null else 1.0
		var cool_mult: float = workshop.get_cooling_mult() if workshop != null else 1.0
		var cool_rate := 0.0
		for coil in r4_coils:
			if coil != null and minf(r4_seed.global_position.distance_to(coil.global_position), cp.distance_to(coil.global_position)) < 2.35:
				cool_rate = 28.0 * cool_mult
				seed_cooled_total += cool_rate * delta
				break
		seed_instability = clampf(seed_instability + (8.5 * heat_mult - cool_rate) * delta, 4.0, 100.0)

		if r4_ac_unlocked and cp.distance_to(r4_extraction_pos) < 1.75:
			r4_seed_extracted = true
			seed_instability = 0.0
			_award("r4_extracted", 600)
			if mine_detonations == 0:
				_award("ghost_bonus", 200)
			var haul_bonus := int(clampf(peak_assembly_mass - 20.0, 0.0, 45.0) * 25.0)
			_award("mass_haul", haul_bonus)
			if not run_credits_banked and workshop != null:
				run_credits_banked = true
				workshop.deposit_credits(salvage_credits, true)
			if audio != null:
				audio.play_extraction_complete()
			if vfx != null:
				vfx.spawn_spark_burst(cp + Vector3(0.0, 0.4, 0.0), Color(0.20, 1.0, 0.65), 32, 1.7)
			scoreboard_visible = true
			scoreboard_panel.visible = true
			_refresh_scoreboard()
			_log_event("EXTRACTED! +%d CR banked into Salvage Workshop!" % salvage_credits)

	# 5. Animate Sliding Physical Blast Doors & disable colliders when open
	for i in range(blast_doors.size()):
		var door := blast_doors[i]
		if door == null:
			continue
		var target_y := (door_base_y[i] - 2.1) if door_open[i] else door_base_y[i]
		door.position.y = lerpf(door.position.y, target_y, 8.0 * delta)
		var d_cs := door.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if d_cs != null:
			d_cs.disabled = door_open[i]

	# 6. Update Floating 3D Waypoint Beacon
	if waypoint_beacon != null:
		var wp_targets := [
			Vector3(0.0, 1.4, -4.5) if not door_open[0] else Vector3(0.0, 1.2, -6.5),
			Vector3(-1.25, -1.6, -15.6) if not door_open[1] else Vector3(0.0, -1.6, -20.2),
			Vector3(0.0, -1.3, -25.2) if not door_open[2] else Vector3(0.0, -0.3, -34.2),
			r4_extraction_pos + Vector3(0.0, 1.1, 0.0)
		]
		var bob := sin(elapsed_time * 5.0) * 0.12
		waypoint_beacon.global_position = waypoint_beacon.global_position.lerp(
			wp_targets[current_room] + Vector3(0.0, bob, 0.0), 9.0 * delta
		)
		waypoint_beacon.rotation.y += 2.4 * delta


func _step_turret_ai(t_rb: RigidBody3D, laser: MeshInstance3D, slot: int, delta: float) -> void:
	var muzzle := t_rb.global_position + Vector3(0.0, 0.22, 0.0)
	var to_core := core.global_position - muzzle
	var dist := to_core.length()
	var b_sense := field.sample_field_at(t_rb.global_position).length()
	if dist > 7.0 or (not field.field_enabled and b_sense < 1e-8):
		if laser != null:
			laser.visible = false
		return

	var head := t_rb.get_node_or_null("TurretSwivelHead") as Node3D
	if head != null and dist > 0.15:
		head.look_at(core.global_position, Vector3.UP)

	if laser != null and dist > 0.2:
		laser.visible = true
		laser.global_position = muzzle + to_core * 0.5
		laser.look_at(core.global_position, Vector3.UP)
		laser.scale.z = dist

	r3_turret_charge[slot] += delta / 0.90
	if r3_turret_charge[slot] >= 1.0:
		r3_turret_charge[slot] = 0.0
		if not hazards.slug_pool.is_empty():
			var slug: RigidBody3D = hazards.slug_pool[hazards.slug_cursor]
			hazards.slug_cursor = (hazards.slug_cursor + 1) % hazards.slug_pool.size()
			var s_cs := slug.get_child(0) as CollisionShape3D
			if s_cs != null and not s_cs.disabled:
				var dir := to_core.normalized()
				slug.visible = true
				slug.freeze = false
				slug.global_position = muzzle + dir * 0.50
				slug.linear_velocity = dir * 10.5
				slug.angular_velocity = Vector3.ZERO
				total_turret_shots += 1
				if audio != null:
					audio.play_turret_shot()


func _update_camera(delta: float) -> void:
	# Smooth diorama room-framing camera blending Core focus with active Room centerline
	var room_center_x := 0.0
	var blended_focus := Vector3(
		lerpf(core.global_position.x, room_center_x, 0.22),
		core.global_position.y,
		core.global_position.z
	)
	cam_focus_pos = cam_focus_pos.lerp(blended_focus, 7.5 * delta)
	var pitch_rad := deg_to_rad(cam_pitch_deg)
	var horiz := cos(pitch_rad) * cam_dist
	var vert := sin(pitch_rad) * cam_dist
	var offset := Vector3(sin(cam_yaw) * horiz, vert, cos(cam_yaw) * horiz)
	cam.global_position = cam.global_position.lerp(cam_focus_pos + offset, 7.0 * delta)
	cam.look_at(cam_focus_pos, Vector3.UP)


func _award(key: String, pts: int) -> void:
	if not awarded_flags.has(key):
		awarded_flags[key] = pts
		salvage_credits += pts


func _cycle_live_ai_autopilot() -> void:
	ai_autopilot_idx = (ai_autopilot_idx + 1) % ai_autopilot_personas.size()
	var p_name: String = ai_autopilot_personas[ai_autopilot_idx]
	if p_name == "":
		_log_event("AI     Live Autopilot OFF (Manual Control)")
		return
	if live_ai_observer == null:
		var obs_script: GDScript = load("res://addons/magneto_playtester/playtest_observer.gd") as GDScript
		var ag_script: GDScript = load("res://addons/magneto_playtester/persona_agent.gd") as GDScript
		live_ai_observer = obs_script.new()
		live_ai_observer.call("bind_scene", self)
		live_ai_agent = ag_script.new()
	live_ai_agent.call("configure", p_name, 3030 + ai_autopilot_idx)
	_log_event("AI     Live Autopilot -> %s" % p_name.to_upper())


func playtest_configure_autonomous(enabled: bool) -> void:
	ai_autonomous_mode = enabled
	if enabled and workshop != null:
		workshop.is_headless = true
		workshop.reset_for_testing()


func _resize_box_x(node: StaticBody3D, width_x: float) -> void:
	if node == null:
		return
	for ch in node.get_children():
		if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
			var b := ((ch as CollisionShape3D).shape as BoxShape3D).duplicate() as BoxShape3D
			b.size.x = width_x
			(ch as CollisionShape3D).shape = b
		elif ch is MeshInstance3D and (ch as MeshInstance3D).mesh is BoxMesh:
			var m := ((ch as MeshInstance3D).mesh as BoxMesh).duplicate() as BoxMesh
			m.size.x = width_x
			(ch as MeshInstance3D).mesh = m


func playtest_apply_tuning(tuning: Dictionary) -> void:
	if tuning.has("lateral_traction_k"):
		lateral_traction_k = maxf(0.0, float(tuning["lateral_traction_k"]))
	if tuning.has("relatch_cooldown_s"):
		relatch_cooldown_s = maxf(0.0, float(tuning["relatch_cooldown_s"]))
	if tuning.has("doorway_aperture_shift_m"):
		var shift := clampf(float(tuning["doorway_aperture_shift_m"]), 0.0, 1.2)
		var use_funnels := shift >= 0.25
		for fn_name: String in ["R1_FunnelW", "R1_FunnelE", "R2_FunnelW", "R2_FunnelE", "R3_FunnelW", "R3_FunnelE"]:
			var fn := get_node_or_null(fn_name) as StaticBody3D
			if fn != null:
				fn.visible = use_funnels
				for ch in fn.get_children():
					if ch is CollisionShape3D:
						(ch as CollisionShape3D).disabled = not use_funnels
		var half_ap := 1.70 + shift
		var specs := [
			["R1_NorthFrameW", "R1_NorthFrameE", "BlastDoor_R1_R2", 5.60],
			["R2_NorthFrameW", "R2_NorthFrameE", "BlastDoor_R2_R3", 5.60],
			["R3_NorthFrameW", "R3_NorthFrameE", "BlastDoor_R3_R4", 6.00]
		]
		for sp: Array in specs:
			var wall_x := float(sp[3])
			var frame_w := maxf(0.8, wall_x - half_ap)
			var frame_cx := (wall_x + half_ap) * 0.5
			var fw := get_node_or_null(String(sp[0])) as StaticBody3D
			var fe := get_node_or_null(String(sp[1])) as StaticBody3D
			var bd := get_node_or_null(String(sp[2])) as StaticBody3D
			if fw != null:
				fw.position.x = -frame_cx
				_resize_box_x(fw, frame_w)
			if fe != null:
				fe.position.x = frame_cx
				_resize_box_x(fe, frame_w)
			if bd != null:
				_resize_box_x(bd, half_ap * 2.0)
	if tuning.has("ramp_funnel_width_m"):
		var rw := clampf(float(tuning["ramp_funnel_width_m"]), 2.8, 11.6)
		var r3 := get_node_or_null("R3_AscentRamp") as StaticBody3D
		var r4 := get_node_or_null("R4_ExtractionRamp") as StaticBody3D
		_resize_box_x(r3, 4.2 if rw < 3.0 else 11.6)
		_resize_box_x(r4, rw)
	if tuning.has("camera_low_backwall"):
		var low_bw := bool(tuning["camera_low_backwall"])
		var target_h := 0.64 if low_bw else 1.60
		var bw := get_node_or_null("R1_BackWall") as StaticBody3D
		if bw != null:
			bw.position.y = target_h * 0.5
			for ch in bw.get_children():
				if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
					var b2 := ((ch as CollisionShape3D).shape as BoxShape3D).duplicate() as BoxShape3D
					b2.size.y = target_h
					(ch as CollisionShape3D).shape = b2
				elif ch is MeshInstance3D and (ch as MeshInstance3D).mesh is BoxMesh:
					var m2 := ((ch as MeshInstance3D).mesh as BoxMesh).duplicate() as BoxMesh
					m2.size.y = target_h
					(ch as MeshInstance3D).mesh = m2


func playtest_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "r1_exit_airlock",
			"verb": "navigate",
			"target_pos": Vector3(0.0, 0.55, 0.4),
			"completed": core.global_position.z <= 2.1,
			"priority": 0
		},
		{
			"id": "r1_breach_gate",
			"verb": "whip",
			"target_pos": r1_bulkhead.global_position if r1_bulkhead != null else Vector3(0.0, 0.45, -4.5),
			"completed": door_open[0],
			"priority": 1
		},
		{
			"id": "r1_enter_shaft",
			"verb": "navigate",
			"target_pos": Vector3(0.0, 0.25, -7.8),
			"completed": current_room >= 1,
			"priority": 2
		},
		{
			"id": "r2_eddy_shaft",
			"verb": "eddy_shaft",
			"target_pos": Vector3(0.0, -2.50, -8.5),
			"completed": r2_eddy_shaft_braked,
			"priority": 3
		},
		{
			"id": "r2_Mines",
			"verb": "stealth_mine",
			"target_pos": r2_mines[0].global_position if r2_mines.size() > 0 else Vector3(-1.25, -2.65, -15.6),
			"secondary_pos": r2_lures[0].global_position if r2_lures.size() > 0 else Vector3(-1.90, -2.65, -15.6),
			"completed": (r2_mine_disarmed[0] or r2_mine_disarmed[1]),
			"priority": 4
		},
		{
			"id": "r2_enter_foundry",
			"verb": "navigate",
			"target_pos": Vector3(0.0, -2.45, -21.8),
			"completed": current_room >= 2,
			"priority": 5
		},
		{
			"id": "r3_twin_turrets",
			"verb": "railgun",
			"target_pos": r3_turrets[0].global_position if r3_turrets.size() > 0 else Vector3(-2.85, -2.55, -25.2),
			"completed": r3_twin_breached,
			"priority": 6
		},
		{
			"id": "r3_aniso_bridge",
			"verb": "aniso",
			"target_pos": r3_girders[0].global_position if r3_girders.size() > 0 else Vector3(-3.3, -2.65, -28.2),
			"completed": r3_bridge_aligned,
			"priority": 7
		},
		{
			"id": "r3_enter_vault",
			"verb": "navigate",
			"target_pos": Vector3(0.0, -0.95, -35.8),
			"completed": current_room >= 3,
			"priority": 8
		},
		{
			"id": "r4_ac_lock",
			"verb": "ac_lock",
			"target_pos": r4_rotor.global_position if r4_rotor != null else Vector3(0.0, -1.05, -40.2),
			"completed": r4_ac_unlocked,
			"priority": 9
		},
		{
			"id": "r4_extract_seed",
			"verb": "extract",
			"target_pos": r4_extraction_pos,
			"secondary_pos": r4_seed.global_position if r4_seed != null else Vector3(-0.9, -1.08, -36.8),
			"completed": r4_seed_extracted,
			"priority": 10
		}
	]


func playtest_get_penalties() -> Dictionary:
	return {
		"mine_detonations": mine_detonations,
		"stealth_prompt_shown": mine_detonations >= 2,
		"turret_shots_fired": total_turret_shots,
		"seed_peak_instability": seed_instability,
		"credits_earned": salvage_credits
	}


func playtest_apply_controls(ctrl: Dictionary, delta: float) -> void:
	var drive_xz: Vector2 = ctrl.get("drive_xz", Vector2.ZERO)
	if drive_xz.length_squared() > 0.0001:
		var move3 := Vector3(drive_xz.x, 0.0, drive_xz.y)
		if move3.length() > 1.0:
			move3 = move3.normalized()
		_apply_drive_with_traction(move3, 3.6)

	var spin_val := clampf(float(ctrl.get("spin_yaw", 0.0)), -1.0, 1.0)
	if absf(spin_val) > 0.01:
		core.apply_torque(Vector3(0.0, spin_val * spin_torque * core.mass, 0.0))

	var tilt_target: Vector2 = ctrl.get("tilt_target", Vector2.ZERO)
	var max_step := 2.2 * delta
	tilt_pitch = move_toward(tilt_pitch, clampf(tilt_target.x, -1.2, 1.2), max_step)
	tilt_roll = move_toward(tilt_roll, clampf(tilt_target.y, -1.2, 1.2), max_step)

	field.field_enabled = bool(ctrl.get("field_enabled", true))
	var want_pol := -1 if int(ctrl.get("polarity", 1)) < 0 else 1
	if field.polarity != want_pol:
		field.polarity = want_pol
		if audio != null:
			audio.play_polarity_flip(field.polarity)

	var want_mode := int(ctrl.get("mode", 0))
	if want_mode == 2:
		field.set_mode(2)
		field.set_ac_freq(float(ctrl.get("ac_freq", 6.0)))
	elif field.get_mode() == 2 and want_mode == 0:
		field.set_mode(0)

	if bool(ctrl.get("trigger_pulse", false)):
		field.trigger_pulse()
		if audio != null:
			audio.play_pulse()
		if vfx != null:
			vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 20, 1.4)


func _refresh_scoreboard() -> void:
	if scoreboard_label == null:
		return
	var rank := "S-RANK (MASTER FACILITY BREACHER)" if salvage_credits >= 2500 else ("A-RANK" if salvage_credits >= 1800 else "B-RANK")
	var lines := PackedStringArray([
		"==============================================================",
		"   MAGNETOCORE — 4-ROOM CONNECTED FACILITY EXTRACTION REPORT  ",
		"==============================================================",
		"Status             : %s" % ("FACILITY EXTRACTED!" if r4_seed_extracted else "INFILTRATION ACTIVE"),
		"Rooms Reached      : %d / 4   |   Elapsed Time : %.1f s" % [max_room_reached + 1, elapsed_time],
		"3D Vertical Span   : %.2f m -> +%.2f m (Copper Drop-Shaft + Upper Vault)" % [min_core_elevation, max_core_elevation],
		"Peak Siege Clump   : %.1f kg   |   Emitter Culls : %d (cap=8)" % [peak_assembly_mass, signal_culled_count],
		"Physics Budget     : %d Total Prefabs (%d Active | Peak %d Sleeping)" % [
			prefabs.total_spawned, active_body_count, peak_sleeping_count
		],
		"--------------------------------------------------------------",
		"RUN SALVAGE HAUL   : %d CR   (Workshop Bank: %d CR)" % [
			salvage_credits, workshop.get_banked_credits() if workshop != null else 0
		],
		"TACTICAL RATING    : %s" % rank,
		"--------------------------------------------------------------",
		"[U] Open Salvage Workshop   [P] Close   [R] Replay   [F5] Vault / UAT Bay"
	])
	scoreboard_label.text = "\n".join(lines)


func _update_hud() -> void:
	var mode_names := ["DC", "PULSE (3x)", "AC (%.1f Hz)" % field.get_ac_freq()]
	var m_idx := clampi(field.get_mode(), 0, 2)
	var banked_val: int = workshop.get_banked_credits() if workshop != null else 0
	event_label.visible = not ui_collapsed

	var room_title: String = ROOM_NAMES[current_room]
	if ai_autopilot_idx > 0 and live_ai_agent != null:
		room_title += " | AI: %s [%s]" % [
			ai_autopilot_personas[ai_autopilot_idx].to_upper(),
			String(live_ai_agent.get("active_skill"))
		]

	if ui_collapsed:
		hud_label.text = "%s | Mass: %.1f kg | Active/Sleep: %d/%d | Run: %d CR (Bank: %d CR) | [H] Show UI | [F6] AI" % [
			room_title, field.get_assembly_mass(),
			active_body_count, sleeping_body_count, salvage_credits, banked_val
		]
		return

	var stealth_hint := " | [HOLD SPACE: COLD-CORE STEALTH!]" if (mine_detonations >= 2 and not door_open[1]) else ""
	var lines := PackedStringArray([
		"=== MAGNETOCORE: 4-ROOM FACILITY | %s%s ===" % [room_title, stealth_hint],
		"Facility   : Room %d/4 | Elev: %.2f m | Prefabs: %d (%d Awake, %d Asleep) | Run: %d CR (Bank: %d CR)" % [
			current_room + 1, core.global_position.y, prefabs.total_spawned,
			active_body_count, sleeping_body_count, salvage_credits, banked_val
		],
		"Core Field : %s | Strength: %3.0f%% | Polarity: %+d | Mode: %s | Trim: %.0f%%" % [
			"ACTIVE" if field.field_enabled else "DARK (STEALTH)",
			field.strength * 100.0, field.polarity, mode_names[m_idx], field.com_trim_assist * 100.0
		],
		"Chassis    : %.1f kg (Peak %.1f kg) | Latched: %d | Emitters: %d/8 (%d culled) | Shots: %d" % [
			field.get_assembly_mass(), peak_assembly_mass, field.get_latched_count(),
			field.get_emitters_active(), field.get_emitters_culled(), total_turret_shots
		],
		"",
		"[%s] R1. Exit Bare-Core Airlock & Breach Armory Turret or Bulkhead (Gate 1)" % ("X" if door_open[0] else " "),
		"[%s] R2. Eddy-Airbrake Down -3.0m Copper Drop-Shaft & Cold-Core Disarm Mine (Gate 2)" % ("X" if door_open[1] else " "),
		"[%s] R3. Breach Cross-Fire Twin Turrets / Volatile Canisters & Align Chasm I-Beam (Gate 3)" % ("X" if door_open[2] else " "),
		"[%s] R4. Eddy-Cool Reactor Seed, Spin 6Hz AC Lock & Climb to Upper Extraction Pad" % ("X" if r4_seed_extracted else " "),
		"Controls: [WASD] Drive [Z/X C/F] Cam [Arrows] Tilt [J/L] Spin [Q] Flip [E] Pulse [Space] Stealth [U] Workshop [F1-F4] Room [F5] UAT Bay [H] Hide"
	])
	hud_label.text = "\n".join(lines)
	event_label.text = "--- LIVE MULTI-ROOM FACILITY & SLEEPING FEED ---\n" + "\n".join(recent_events)


func _run_headless_director(_delta: float) -> void:
	# Automated 4-Room End-to-End Facility Verification Director (steps 1..380)
	# Stage 1 (steps 1..95): Exit Bare-Core Ventilation Airlock (z=4.6 -> z=-1.0) & gather Room 1 clump
	if step_count == 10:
		core.linear_velocity = Vector3(0.0, 0.0, -4.8)

	if step_count == 45:
		core.global_position = Vector3(0.2, 0.55, -0.6)
		core.linear_velocity = Vector3.ZERO

	# Stage 2 (step 95): Fire Polarity Railgun in Room 1 + Whip-breach Room 1 Bulkhead -> open Gate 1
	if step_count == 95:
		if active_body_count > 48 or sleeping_body_count < 25:
			print("[FACILITY] FAIL: Per-room sleeping out of bounds in Room 1 (active=%d, sleeping=%d)" % [
				active_body_count, sleeping_body_count
			])
			get_tree().quit(1)
			return
		field.polarity = -1
		field.trigger_pulse()
		# Displace R1 turret/bulkhead via Polarity Railgun kinetic volley
		r1_turret.apply_central_impulse(Vector3(18.0, 4.0, 0.0))
		r1_bulkhead.apply_central_impulse(Vector3(0.0, 2.0, -22.0))
		print("[FACILITY] step 95: Room 1 Armory clump mass=%.1f kg active=%d sleeping=%d" % [
			field.get_assembly_mass(), active_body_count, sleeping_body_count
		])

	# Stage 3 (step 125): Roll over the Vertical Copper Eddy Drop-Shaft lip (z=-7.6, y=0.2 -> -3.0 m)
	if step_count == 125:
		field.polarity = 1
		field.set_mode(0)
		core.global_position = Vector3(0.0, 0.15, -7.6)
		core.linear_velocity = Vector3(0.0, -3.2, 0.0)

	# Stage 4 (step 175): Cold-Core Stealth in Room 2 Mine Corridor so Pairwise Lures disarm Mines -> open Gate 2
	if step_count == 175:
		core.global_position = Vector3(0.0, -2.45, -14.8)
		core.linear_velocity = Vector3.ZERO
		field.field_enabled = false

	# Stage 5 (step 205): Enter Room 3 Twin-Turret Foundry, build 9+ emitter Siege Clump (testing emitter_max=8 cull),
	# detonate VolatileCanister shockwave, and align Anisotropic Chasm Girder -> open Gate 3
	if step_count == 205:
		core.global_position = Vector3(0.0, -2.45, -23.0)
		core.linear_velocity = Vector3.ZERO
		field.field_enabled = true
		field.polarity = 1

	if step_count == 255:
		# Fling VolatileCanister_0 into TwinTurret_0 to verify volatile blast shockwave + girder torque
		core.global_position = Vector3(-1.5, -2.45, -27.2)
		if r3_canisters.size() > 0 and r3_turrets.size() > 0:
			r3_canisters[0].freeze = false
			r3_canisters[0].global_position = r3_turrets[0].global_position + Vector3(0.45, 0.1, 0.0)
			r3_canisters[0].linear_velocity = Vector3(-5.5, 0.0, 0.0)

	# Stage 6 (step 290): Enter Room 4 Reactor Vault, latch ReactorSeed, cool near Copper Coils & spin 6Hz AC Lock
	if step_count == 290:
		core.global_position = Vector3(-0.4, -0.95, -37.2)
		core.linear_velocity = Vector3.ZERO
		field.field_enabled = true
		field.polarity = 1

	if step_count == 315:
		core.global_position = Vector3(0.0, -0.95, -39.2)
		core.linear_velocity = Vector3.ZERO
		field.set_mode(2)
		field.set_ac_freq(6.0)

	# Stage 7 (step 355): Climb 3D Vault Ramp onto Elevated Upper Extraction Pad (z=-45.2, y=+0.30 m)
	if step_count == 355:
		core.global_position = Vector3(0.0, 0.30, -45.2)
		core.linear_velocity = Vector3.ZERO

	# Final Verification (step 375)
	if step_count == 375:
		var all_gates_open: bool = door_open[0] and door_open[1] and door_open[2]
		var sleeping_budget_ok: bool = (
			prefabs.total_spawned >= 65
			and active_body_count <= 48
			and peak_sleeping_count >= 30
		)
		var workshop_banked_ok: bool = (
			workshop != null
			and run_credits_banked
			and workshop.get_banked_credits() >= 2000
		)
		print("[FACILITY] ===== MAGNETOCORE 4-ROOM FACILITY VERIFICATION =====")
		print("[FACILITY] Bare-Core Airlock    : narrow_duct_verified=%s" % str(airlock_verified_narrow))
		print("[FACILITY] Prefab Instantiation : total_prefabs=%d (>=65 across 4 rooms + slug pool)" % prefabs.total_spawned)
		print("[FACILITY] Room Physics Sleeper : active_now=%d peak_sleeping=%d budget_ok=%s" % [
			active_body_count, peak_sleeping_count, str(sleeping_budget_ok)
		])
		print("[FACILITY] Room 1 Armory Breach : gate1=%s turret=%s bulkhead=%s" % [
			str(door_open[0]), str(r1_turret_disabled), str(r1_bulkhead_smashed)
		])
		print("[FACILITY] Room 2 Eddy DropShaft: gate2=%s airbraked=%s (peak_drag=%.1f N) mines=%s/%s min_y=%.2f m" % [
			str(door_open[1]), str(r2_eddy_shaft_braked), r2_shaft_peak_drag,
			str(r2_mine_disarmed[0]), str(r2_mine_disarmed[1]), min_core_elevation
		])
		print("[FACILITY] Room 3 Twin Foundry  : gate3=%s volatile_blast=%s bridge_aligned=%s peak_mass=%.1f kg culls=%d" % [
			str(door_open[2]), str(r3_volatile_detonated), str(r3_bridge_aligned),
			peak_assembly_mass, signal_culled_count
		])
		print("[FACILITY] Room 4 Vault Extract : ac_unlocked=%s seed_cooled=%.1f extracted=%s" % [
			str(r4_ac_unlocked), seed_cooled_total, str(r4_seed_extracted)
		])
		print("[FACILITY] Salvage Workshop Bank: run_haul=%d CR banked=%d CR ok=%s" % [
			salvage_credits, workshop.get_banked_credits() if workshop != null else 0, str(workshop_banked_ok)
		])
		if workshop != null:
			workshop.reset_for_testing()
		if not airlock_verified_narrow or not all_gates_open or not sleeping_budget_ok:
			print("[FACILITY] FAIL: Multi-room gates, airlock, or per-room sleeping budget failed")
			get_tree().quit(1)
			return
		if not r2_eddy_shaft_braked or not r3_volatile_detonated or not r4_seed_extracted or not workshop_banked_ok:
			print("[FACILITY] FAIL: Eddy drop-shaft, volatile blast, extraction, or workshop banking failed")
			get_tree().quit(1)
			return
		print("[FACILITY] RESULT: PASS")
		get_tree().quit(0)
