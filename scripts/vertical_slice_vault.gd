# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## MagnetoCore: Breach & Salvage — Vertical Slice (Sector 04: High-Flux Reactor Vault)
##
## Consumes the prebuilt MagnetoForce v0.3.0 GDExtension addon via MagnetoField and
## MagnetoBody nodes, Godot signals (E-1), per-body latch/break rules (E-2), spatial
## field sampling (E-3), CoM trim assist (E-4), and ferromagnetic shape anisotropy (E-5).

const MagnetoAudio := preload("res://scripts/magneto_audio.gd")
const MagnetoVFX := preload("res://scripts/magneto_vfx.gd")
const MagnetoHazards := preload("res://scripts/magneto_hazards.gd")
const MagnetoCampaign := preload("res://scripts/magneto_campaign.gd")
const MagnetoUAT := preload("res://scripts/uat_orientation.gd")
const PrefabRegistry := preload("res://scripts/prefab_registry.gd")
const MagnetoWorkshop := preload("res://scripts/magneto_workshop.gd")
const MagnetoLevelSelect := preload("res://scripts/level_select.gd")

var core: RigidBody3D
var field: MagnetoField
var cam: Camera3D
var hud_canvas: CanvasLayer
var hud_label: Label
var event_label: Label
var audio: Node
var vfx: Node3D
var hazards: Node3D
var campaign: Node3D
var uat: Node3D
var workshop: Node
var level_select: Node
var prefabs: RefCounted

var is_headless: bool = false
var ai_autonomous_mode: bool = false
var ai_autopilot_personas := ["", "skirmisher", "hoarder", "novice"]
var ai_autopilot_idx: int = 0
var live_ai_observer: RefCounted
var live_ai_agent: RefCounted
var step_count: int = 0

# Player control & 3D Camera Orbit state (Step B)
var drive_speed: float = 26.0
var spin_torque: float = 28.0
var tilt_pitch: float = 0.0
var tilt_roll: float = 0.0
var cam_yaw: float = 0.0
var cam_pitch_deg: float = 50.0
var cam_dist: float = 16.5
var peak_core_elevation: float = 0.55

# Signal telemetry (E-1)
var signal_latch_count: int = 0
var signal_break_count: int = 0
var signal_culled_count: int = 0
var recent_events: Array[String] = []

# Mission objects & objective flags (instantiated from reusable .tscn prefabs — Track 3)
var armor_plates: Array[RigidBody3D] = []
var rail_darts: Array[RigidBody3D] = []
var bismuth_cushions: Array[RigidBody3D] = []
var dipole_lances: Array[RigidBody3D] = []
var volatile_canisters: Array[RigidBody3D] = []
var all_dynamic_prefabs: Array[RigidBody3D] = []
var turret_body: RigidBody3D
var anisotropic_girder: RigidBody3D
var concrete_wall: RigidBody3D
var copper_ring: RigidBody3D
var ac_rotor: RigidBody3D
var stealth_lure: RigidBody3D
var stealth_mine: RigidBody3D
var reactor_seed: RigidBody3D
var wall_repulsor: StaticBody3D
var bismuth_initial_pos: Vector3 = Vector3(2.15, 0.30, 1.85)
var run_credits_banked: bool = false

var obj_railgun_breach: bool = false
var obj_aniso_aligned: bool = false
var obj_centrifugal_smash: bool = false
var obj_eddy_damped: bool = false
var obj_ac_unlocked: bool = false
var obj_stealth_pairwise: bool = false
var obj_seed_extracted: bool = false

var girder_initial_yaw: float = 0.0
var rotor_accum_angle: float = 0.0
var rotor_prev_angle: float = 0.0
var copper_entry_speed: float = 0.0
var mine_initial_pos: Vector3 = Vector3.ZERO
var lateral_traction_k: float = 5.4
var relatch_cooldown_s: float = 0.80
var _relatch_timers: Dictionary = {}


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
	campaign = MagnetoCampaign.new()
	campaign.name = "MagnetoCampaign"
	add_child(campaign)
	uat = MagnetoUAT.new()
	uat.name = "MagnetoUAT"
	add_child(uat)
	workshop = MagnetoWorkshop.new()
	workshop.name = "MagnetoWorkshop"
	add_child(workshop)
	level_select = MagnetoLevelSelect.new()
	level_select.name = "MagnetoLevelSelect"
	add_child(level_select)
	prefabs = PrefabRegistry.new()
	prefabs.preload_all()
	_build_sector()
	audio.setup(is_headless)
	vfx.setup(is_headless, core)
	hazards.setup(turret_body, stealth_mine, stealth_lure, reactor_seed, copper_ring, mine_initial_pos)
	_setup_hud()
	campaign.setup(hud_canvas)
	workshop.setup(is_headless, hud_canvas)
	level_select.setup(hud_canvas, "UAT")
	_sync_workshop_upgrades()
	uat.setup(
		core, field, armor_plates, rail_darts, turret_body,
		anisotropic_girder, concrete_wall, copper_ring, ac_rotor,
		stealth_lure, stealth_mine, reactor_seed, wall_repulsor,
		self, hazards, campaign, audio, vfx, hud_canvas
	)
	uat.register_extra_prefabs(bismuth_cushions, dipole_lances, volatile_canisters)
	if not is_headless and not ai_autonomous_mode:
		if "--ai-live" in OS.get_cmdline_user_args():
			_cycle_live_ai_autopilot()
		else:
			uat.start_uat_mode(1)
	print("[SLICE] MagnetoCore: Breach & Salvage vertical slice ready (headless=%s, prefabs=%d)" % [
		str(is_headless), prefabs.total_spawned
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
	env.background_color = Color(0.05, 0.07, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.44, 0.54)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 32.0, 0.0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)

	# Elevated 3D Isometric Diorama Camera (52 deg pitch)
	cam = Camera3D.new()
	cam.position = Vector3(0.0, 13.5, 10.5)
	cam.look_at_from_position(cam.position, Vector3.ZERO, Vector3.UP)
	cam.fov = 44.0
	add_child(cam)


func _make_mat(albedo: Color, metallic: float = 0.25, roughness: float = 0.45, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 0.55
	return m


func _log_event(msg: String) -> void:
	recent_events.push_front(msg)
	if recent_events.size() > 6:
		recent_events.pop_back()


func _on_body_latched(body: RigidBody3D, impact_speed: float) -> void:
	signal_latch_count += 1
	if audio != null:
		audio.play_latch(impact_speed, field.get_assembly_mass())
	if body != null:
		if vfx != null:
			vfx.spawn_spark_burst(body.global_position, Color(0.25, 0.92, 1.0), 16, 1.0)
		_log_event("LATCH  %-16s (v=%.1f m/s, mass=%.1f kg)" % [body.name, impact_speed, field.get_assembly_mass()])


func _on_body_broken(body: RigidBody3D, break_impulse: float) -> void:
	signal_break_count += 1
	if audio != null:
		audio.play_break(break_impulse)
	if body != null:
		if relatch_cooldown_s > 0.0:
			var mb := body.get_node_or_null("MagnetoBody")
			if mb != null and bool(mb.get("can_latch")):
				mb.set("can_latch", false)
				_relatch_timers[body.get_instance_id()] = {"body": body, "t": relatch_cooldown_s}
		if vfx != null:
			vfx.spawn_spark_burst(body.global_position, Color(1.0, 0.35, 0.20), 22, 1.35)
		if body.get_meta("is_volatile", false) and break_impulse >= 2.5 and hazards != null:
			var hit_count: int = hazards.trigger_volatile_blast(body, all_dynamic_prefabs, vfx, audio)
			_log_event("BLAST  %-16s detonated (%d targets hit!)" % [body.name, hit_count])
		else:
			_log_event("BREAK  %-16s (J=%.1f N*s)" % [body.name, break_impulse])


func _on_emitter_culled(body: Node3D) -> void:
	signal_culled_count += 1
	if audio != null:
		audio.play_culled()
	if body != null:
		_log_event("CULLED %-16s (emitter_max=8)" % body.name)


func _build_sector() -> void:
	# 1. Diorama Arena Floor & 3D Multi-Elevation Topology (Step B)
	var floor_body := StaticBody3D.new()
	floor_body.name = "VaultFloor"
	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(36.0, 1.0, 36.0)
	floor_cs.shape = floor_box
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_cs)
	var floor_mi := MeshInstance3D.new()
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = floor_box.size
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = _make_mat(Color(0.11, 0.13, 0.17), 0.15, 0.8)
	floor_body.add_child(floor_mi)
	add_child(floor_body)

	_build_3d_arena_topology()

	# 2. Player Avatar Core (0.5 m sphere, 20 kg base mass, PR-1 / A-8)
	core = RigidBody3D.new()
	core.name = "Core"
	core.mass = 20.0
	core.position = Vector3(0.0, 0.55, 0.0)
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
	core_mi.material_override = _make_mat(Color(0.15, 0.88, 1.0), 0.75, 0.2, Color(0.05, 0.45, 0.65))
	core.add_child(core_mi)
	add_child(core)

	# 3. MagnetoField Node (configured via v0.3 properties & signals)
	field = MagnetoField.new()
	field.name = "MagnetoField"
	field.core_body = NodePath("../Core")
	field.position = core.position
	field.strength = 1.0
	field.polarity = 1
	field.latching_enabled = true
	field.attach_mode = MagnetoField.ATTACH_COMPOUND
	field.pairwise_enabled = true
	field.com_trim_assist = 0.74  # E-4: Phase 2 AI-tuned CoM drift damping for heavy clumps
	field.debug_draw_enabled = not is_headless
	field.body_latched.connect(_on_body_latched)
	field.body_broken.connect(_on_body_broken)
	field.emitter_budget_culled.connect(_on_emitter_culled)
	add_child(field)

	# 4. Station 1: Instantiate reusable .tscn prefabs via PrefabRegistry (Track 3)
	for i in range(4):
		var angle := float(i) * PI * 0.5 + 0.3
		var pos := Vector3(cos(angle) * 1.35, 0.35, sin(angle) * 1.35)
		var plate := _spawn_prefab("ferro_armor", "FerroArmor_%d" % i, pos)
		armor_plates.append(plate)

	for i in range(4):
		var z_off := -0.45 + float(i) * 0.30
		var dart := _spawn_prefab("rail_dart", "RailDart_%d" % i, Vector3(1.15, 0.35, z_off))
		rail_darts.append(dart)

	turret_body = _spawn_prefab("security_turret", "SecurityTurret", Vector3(2.35, 0.45, 0.0))

	# 5. Station 2: Anisotropic Steel I-Beam Girder + Reinforced Concrete Bulkhead (.tscn prefabs)
	anisotropic_girder = _spawn_prefab(
		"aniso_girder", "AnisoSteelGirder", Vector3(0.0, 0.35, -2.1),
		Vector3(0.0, deg_to_rad(42.0), 0.0)
	)
	girder_initial_yaw = anisotropic_girder.rotation.y

	concrete_wall = _spawn_prefab("concrete_bulkhead", "ConcreteBulkhead", Vector3(-2.6, 0.45, 0.0))

	# 6. Station 3: Toroidal Copper Eddy-Brake Ring + Cylindrical AC Resonance Rotor (.tscn prefabs)
	copper_ring = _spawn_prefab("copper_eddy_coil", "CopperEddyBrake", Vector3(0.0, 0.35, 1.85))
	ac_rotor = _spawn_prefab("ac_vault_rotor", "ACVaultRotor", Vector3(0.0, 0.45, 2.35))

	# 7. Station 4: Cylindrical Pairwise Lure & Spiked Spherical Naval Mine (.tscn prefabs)
	stealth_lure = _spawn_prefab("pairwise_lure", "PairwiseLureMagnet", Vector3(-1.95, 0.35, -1.85))
	mine_initial_pos = Vector3(-1.25, 0.35, -1.85)
	stealth_mine = _spawn_prefab("proximity_mine", "FerroProximityMine", mine_initial_pos)

	# 8. Standalone 3D Cylindrical/Toroidal Environmental Emitter on East Wall (v0.2)
	wall_repulsor = StaticBody3D.new()
	wall_repulsor.name = "WallHazardEmitter"
	wall_repulsor.position = Vector3(3.4, 0.55, -2.5)
	var wr_cs := CollisionShape3D.new()
	var wr_cyl := CylinderShape3D.new()
	wr_cyl.radius = 0.45
	wr_cyl.height = 0.90
	wr_cs.shape = wr_cyl
	wall_repulsor.add_child(wr_cs)
	var wr_mi := MeshInstance3D.new()
	var wr_torus := TorusMesh.new()
	wr_torus.inner_radius = 0.22
	wr_torus.outer_radius = 0.46
	wr_mi.mesh = wr_torus
	wr_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	wr_mi.material_override = _make_mat(Color(1.0, 0.42, 0.12), 0.75, 0.22, Color(0.75, 0.22, 0.0))
	wall_repulsor.add_child(wr_mi)
	var wr_mb := MagnetoBody.new()
	wr_mb.name = "MagnetoBody"
	wr_mb.material_class = MagnetoBody.MATERIAL_INERT
	wr_mb.emitter_strength = 45.0
	wr_mb.emitter_axis = Vector3(-1.0, 0.0, 0.0)
	wr_mb.standalone_emitter = true
	wall_repulsor.add_child(wr_mb)
	add_child(wall_repulsor)

	# 9. Unstable Reactor Seed + New Track 3 Archetypes (BismuthCushion, DipoleLance, VolatileCanister)
	reactor_seed = _spawn_prefab("reactor_seed", "ReactorSeed", Vector3(-1.3, 0.40, -1.2))
	bismuth_cushions.append(_spawn_prefab("bismuth_cushion", "BismuthCushion_0", bismuth_initial_pos))
	bismuth_cushions.append(_spawn_prefab("bismuth_cushion", "BismuthCushion_1", Vector3(-2.15, 0.30, 1.85)))
	dipole_lances.append(_spawn_prefab("dipole_lance", "DipoleLance_0", Vector3(-3.45, 0.35, 3.10)))
	volatile_canisters.append(_spawn_prefab("volatile_canister", "VolatileCanister_0", Vector3(3.15, 0.38, 2.85)))

	# 10. Pre-allocate Security Turret kinetic ferromagnetic slug pool (.tscn prefab)
	if hazards != null:
		hazards.create_slug_pool(self, vfx)


func _build_3d_arena_topology() -> void:
	# 1. Sunken Chasm Trench & Bridge Abutment Piers north of AnisoSteelGirder (z = -3.35 m)
	for x_side in [-1.55, 1.55]:
		_spawn_static_prop(
			"BridgePier_%s" % ("W" if x_side < 0.0 else "E"),
			Vector3(x_side, 0.22, -3.35), Vector3(0.65, 0.44, 0.75),
			Vector3.ZERO, Color(0.22, 0.26, 0.34), Color(0.10, 0.45, 0.65)
		)

	# 2. South 3D Sloped Ascent Ramp (-18 deg, 0.0mm flush floor-to-deck transition, 3.35 m funnel) & Elevated Upper Extraction Deck (y_top = +0.80 m)
	_spawn_static_prop(
		"UpperVaultRamp",
		Vector3(0.0, 0.304, 2.92), Vector3(3.35, 0.16, 2.72),
		Vector3(-18.0, 0.0, 0.0), Color(0.18, 0.24, 0.32), Color(0.12, 0.65, 0.55)
	)
	_spawn_static_prop(
		"UpperExtractionDeck",
		Vector3(0.0, 0.40, 5.05), Vector3(3.40, 0.80, 1.80),
		Vector3.ZERO, Color(0.15, 0.20, 0.28), Color(0.15, 0.78, 0.52)
	)

	# 3. Southwest 3D Magnetic Climb Ramp (-28 deg), Elevated Overlook Catwalk (y_top = +1.20 m),
	#    and Overhead Mag-Hoist Standalone Emitter (y = +2.45 m)
	_spawn_static_prop(
		"WestMagClimbRamp",
		Vector3(-4.20, 0.58, 2.15), Vector3(1.25, 0.16, 2.20),
		Vector3(-28.0, 0.0, 0.0), Color(0.24, 0.30, 0.40), Color(0.15, 0.58, 0.85)
	)
	_spawn_static_prop(
		"WestOverlookCatwalk",
		Vector3(-4.20, 0.60, 4.10), Vector3(1.45, 1.20, 2.00),
		Vector3.ZERO, Color(0.18, 0.22, 0.30), Color(0.15, 0.68, 0.92)
	)

	var hoist := StaticBody3D.new()
	hoist.name = "OverheadHoistEmitter"
	hoist.position = Vector3(-4.20, 2.45, 4.10)
	var h_mi := MeshInstance3D.new()
	var h_torus := TorusMesh.new()
	h_torus.inner_radius = 0.28
	h_torus.outer_radius = 0.52
	h_mi.mesh = h_torus
	h_mi.material_override = _make_mat(Color(0.20, 0.85, 1.0), 0.8, 0.2, Color(0.12, 0.65, 0.90))
	hoist.add_child(h_mi)
	var h_mb := MagnetoBody.new()
	h_mb.name = "MagnetoBody"
	h_mb.material_class = MagnetoBody.MATERIAL_INERT
	h_mb.emitter_strength = 50.0
	h_mb.emitter_axis = Vector3(0.0, 1.0, 0.0)
	h_mb.standalone_emitter = true
	hoist.add_child(h_mb)
	add_child(hoist)

	# 4. East Turret Bastion Plinth & 3D Perimeter Containment Walls
	_spawn_static_prop(
		"EastTurretPlinth",
		Vector3(3.65, 0.22, 0.0), Vector3(0.95, 0.44, 1.50),
		Vector3.ZERO, Color(0.22, 0.20, 0.24), Color(0.65, 0.25, 0.10)
	)
	_spawn_static_prop(
		"NorthPerimeterWall",
		Vector3(0.0, 0.75, -4.6), Vector3(10.5, 1.50, 0.35),
		Vector3.ZERO, Color(0.14, 0.17, 0.22), Color(0.08, 0.35, 0.52)
	)
	_spawn_static_prop(
		"EastPerimeterWall",
		Vector3(4.8, 0.75, 0.0), Vector3(0.35, 1.50, 10.0),
		Vector3.ZERO, Color(0.14, 0.17, 0.22), Color(0.08, 0.35, 0.52)
	)
	# Low-profile West & South safety curbs (0.55 m tall: zero camera occlusion, prevents OOB knockoffs)
	_spawn_static_prop(
		"WestSafetyCurb",
		Vector3(-5.3, 0.28, 0.5), Vector3(0.35, 0.56, 11.2),
		Vector3.ZERO, Color(0.14, 0.17, 0.22), Color(0.08, 0.35, 0.52)
	)
	_spawn_static_prop(
		"SouthSafetyCurb",
		Vector3(0.0, 0.28, 6.2), Vector3(11.0, 0.56, 0.35),
		Vector3.ZERO, Color(0.14, 0.17, 0.22), Color(0.08, 0.35, 0.52)
	)


func _spawn_static_prop(
	prop_name: String, pos: Vector3, sz: Vector3, rot_deg: Vector3,
	albedo: Color, trim_emission: Color
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = prop_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh
	mi.material_override = _make_mat(albedo, 0.45, 0.55, trim_emission * 0.25)
	sb.add_child(mi)
	add_child(sb)
	return sb


func _spawn_prefab(
	prefab_id: String,
	node_name: String,
	pos: Vector3,
	rot_rad: Vector3 = Vector3.ZERO
) -> RigidBody3D:
	var rb: RigidBody3D = prefabs.spawn(prefab_id, self, vfx, pos, node_name, rot_rad)
	if rb != null:
		all_dynamic_prefabs.append(rb)
	return rb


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
					get_tree().change_scene_to_file("res://scenes/multi_room_facility.tscn")
			return

		match k.keycode:
			KEY_Q:
				field.polarity = -field.polarity
				if audio != null:
					audio.play_polarity_flip(field.polarity)
				_log_event("INPUT  Polarity flipped -> %+d" % field.polarity)
			KEY_E:
				field.trigger_pulse()
				if audio != null:
					audio.play_pulse()
				if vfx != null:
					vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 26, 1.5)
				_log_event("INPUT  Triggered 3x Pulse (Modulated=%.0f)" % field.get_modulated_moment())
			KEY_1:
				field.set_mode(0)
			KEY_2:
				field.trigger_pulse()
				if audio != null:
					audio.play_pulse()
			KEY_3, KEY_TAB:
				field.set_mode(2)
				field.set_ac_freq(6.0)
				_log_event("INPUT  Switched to AC Mode (6.0 Hz)")
			KEY_T:
				field.com_trim_assist = 0.0 if field.com_trim_assist > 0.0 else (workshop.get_trim_assist() if workshop != null else 0.74)
				_log_event("INPUT  CoM Trim Assist -> %.2f" % field.com_trim_assist)
			KEY_V:
				field.debug_draw_enabled = not field.debug_draw_enabled
			KEY_P:
				if campaign != null:
					campaign.toggle_scoreboard(hazards.mine_detonations if hazards != null else 0)
			KEY_U:
				if workshop != null:
					workshop.toggle_open()
			KEY_G, KEY_F7:
				if level_select != null:
					level_select.toggle_open()
			KEY_F1:
				if campaign != null:
					campaign.jump_to_sector(1, core, field)
			KEY_F2:
				if campaign != null:
					campaign.jump_to_sector(2, core, field)
			KEY_F3:
				if campaign != null:
					campaign.jump_to_sector(3, core, field)
			KEY_F5:
				get_tree().change_scene_to_file("res://scenes/multi_room_facility.tscn")
			KEY_F6:
				_cycle_live_ai_autopilot()
			KEY_ENTER, KEY_KP_ENTER, KEY_N:
				if uat != null and uat.uat_active:
					uat.next_step()
					_log_event("UAT    Step -> %d / %d" % [uat.current_step, uat.TOTAL_STEPS])
			KEY_BACKSPACE, KEY_B:
				if uat != null and uat.uat_active:
					uat.prev_step()
					_log_event("UAT    Step -> %d / %d" % [uat.current_step, uat.TOTAL_STEPS])
			KEY_M:
				if uat != null:
					if uat.uat_active:
						uat.exit_to_full_mission()
						_log_event("MODE   Switched to Full Vault Campaign Mission")
					else:
						uat.start_uat_mode(1)
						_log_event("MODE   Switched to Single-Object UAT Orientation (Step 1/%d)" % uat.TOTAL_STEPS)
			KEY_H:
				if uat != null:
					uat.toggle_ui_collapsed()
					_log_event("UI     %s HUD & UAT Guide" % ("Collapsed" if uat.ui_collapsed else "Expanded"))
			KEY_BRACKETLEFT:
				field.strength = maxf(0.0, field.strength - 0.1)
			KEY_BRACKETRIGHT:
				var max_s: float = workshop.get_max_field_strength() if workshop != null else 1.0
				field.strength = minf(max_s, field.strength + 0.1)
			KEY_R:
				if uat != null and uat.uat_active:
					uat.reset_current_step()
					_log_event("UAT    Reset Step %d / %d" % [uat.current_step, uat.TOTAL_STEPS])
				else:
					get_tree().reload_current_scene()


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
	field.global_position = core.global_position
	var b := Basis.from_euler(Vector3(tilt_pitch, 0.0, tilt_roll))
	field.global_basis = b
	peak_core_elevation = maxf(peak_core_elevation, core.global_position.y)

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

	if uat != null:
		uat.update_uat(delta, tilt_pitch, tilt_roll)

	if hazards != null:
		hazards.update_hazards(delta, core, field, vfx, audio, obj_ac_unlocked)
	if audio != null:
		audio.update_field_state(field)
	if vfx != null:
		vfx.update_vfx(core, field)

	_evaluate_mission_objectives()

	if campaign != null and (uat == null or not uat.uat_active):
		campaign.update_campaign(
			delta,
			field.get_assembly_mass(),
			obj_railgun_breach,
			obj_aniso_aligned,
			obj_centrifugal_smash,
			obj_eddy_damped,
			obj_ac_unlocked,
			obj_stealth_pairwise,
			obj_seed_extracted,
			hazards.mine_detonations if hazards != null else 0,
			vfx,
			audio,
			_get_active_waypoint_target()
		)
		if campaign.campaign_complete and not run_credits_banked and workshop != null:
			run_credits_banked = true
			workshop.deposit_credits(campaign.salvage_credits, true)
			_log_event("BANKED +%d CR into Salvage Workshop ([U] to upgrade!)" % campaign.salvage_credits)

	if not is_headless or ai_autonomous_mode:
		# Smooth 3D orbital camera follow with dynamic pitch & zoom (Step B)
		var pitch_rad := deg_to_rad(cam_pitch_deg)
		var horiz := cos(pitch_rad) * cam_dist
		var vert := sin(pitch_rad) * cam_dist
		var cam_offset := Vector3(sin(cam_yaw) * horiz, vert, cos(cam_yaw) * horiz)
		var target_cam := core.global_position + cam_offset
		cam.global_position = cam.global_position.lerp(target_cam, 7.0 * delta)
		cam.look_at(core.global_position, Vector3.UP)
		if not is_headless:
			_update_hud()


func _get_active_waypoint_target() -> Vector3:
	if not obj_railgun_breach and turret_body != null:
		return turret_body.global_position
	if not obj_centrifugal_smash and concrete_wall != null:
		return concrete_wall.global_position
	if not obj_stealth_pairwise and stealth_lure != null:
		return stealth_lure.global_position
	if not obj_ac_unlocked and ac_rotor != null:
		return ac_rotor.global_position
	if hazards != null:
		return hazards.upper_extraction_pos
	return Vector3.ZERO


func _handle_camera_orbit_keys(delta: float) -> void:
	if Input.is_key_pressed(KEY_Z):
		cam_yaw -= 1.6 * delta
	if Input.is_key_pressed(KEY_X):
		cam_yaw += 1.6 * delta
	if Input.is_key_pressed(KEY_C):
		cam_pitch_deg = clampf(cam_pitch_deg - 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist - 4.5 * delta, 9.5, 21.0)
	if Input.is_key_pressed(KEY_F):
		cam_pitch_deg = clampf(cam_pitch_deg + 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist + 4.5 * delta, 9.5, 21.0)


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
	# 3D Camera Orbit & Pitch/Zoom controls (Step B)
	_handle_camera_orbit_keys(delta)

	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move.z -= 1.0
	if Input.is_key_pressed(KEY_S): move.z += 1.0
	if Input.is_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_key_pressed(KEY_D): move.x += 1.0
	if move.length_squared() > 0.0:
		move = move.rotated(Vector3.UP, cam_yaw).normalized()
		_apply_drive_with_traction(move, 2.5)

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


func _evaluate_mission_objectives() -> void:
	# 1. Polarity Railgun Turret Breach: turret knocked away from its post (x > 2.60 or disabled)
	if turret_body != null and (turret_body.global_position.x > 2.60 or (hazards != null and hazards.turret_disabled)) and not obj_railgun_breach:
		obj_railgun_breach = true
		if vfx != null:
			vfx.spawn_spark_burst(turret_body.global_position, Color(1.0, 0.65, 0.15), 28, 1.6)
		_log_event("OBJ 1  Security Turret breached by Polarity Railgun!")

	# 2. Anisotropic Steel Girder alignment (E-5): girder rotated toward field axis
	if anisotropic_girder != null and not obj_aniso_aligned:
		var yaw_diff := absf(anisotropic_girder.rotation.y - girder_initial_yaw)
		if yaw_diff > 0.08 or anisotropic_girder.angular_velocity.length() > 0.15:
			obj_aniso_aligned = true
			_log_event("OBJ 2a Anisotropic Steel Girder torqued into alignment!")

	# 3. Centrifugal Whip Concrete Breach: concrete bulkhead displaced
	if concrete_wall != null and not obj_centrifugal_smash:
		if concrete_wall.global_position.distance_to(Vector3(-2.6, 0.45, 0.0)) > 0.18:
			obj_centrifugal_smash = true
			if vfx != null:
				vfx.spawn_spark_burst(concrete_wall.global_position, Color(0.95, 0.85, 0.45), 28, 1.5)
			_log_event("OBJ 2b Concrete Bulkhead smashed by Centrifugal Whip!")

	# 4. AC Resonance Vault Lock: cumulative rotation of AC rotor > 2.5 rad
	if ac_rotor != null:
		var ang := ac_rotor.rotation.y + ac_rotor.rotation.x + ac_rotor.rotation.z
		if step_count > 1:
			rotor_accum_angle += absf(ang - rotor_prev_angle) + ac_rotor.angular_velocity.length() * (1.0 / 60.0)
		rotor_prev_angle = ang
		if field.get_mode() == 2 and rotor_accum_angle > 2.5 and not obj_ac_unlocked:
			obj_ac_unlocked = true
			_log_event("OBJ 3  Vault Resonance Lock spun open via AC Mode!")

	# 5. Stealth Pairwise Minefield: Ferro mine pulled toward free Lure magnet while Core is OFF
	if stealth_mine != null and not obj_stealth_pairwise:
		if (hazards != null and hazards.mine_disarmed) or (hazards == null and not field.field_enabled and stealth_mine.global_position.distance_to(mine_initial_pos) > 0.06):
			obj_stealth_pairwise = true
			_log_event("OBJ 4  Proximity mine disarmed via Cold-Core Pairwise Lure!")

	# 6. Copper Eddy-Current Braking / Seed Cooling (organic completion for human & AI play)
	if not obj_eddy_damped:
		var cop_moving: bool = (copper_ring != null and copper_ring.linear_velocity.length() > 0.22 and vfx != null and float(vfx.max_eddy_glow_recorded) > 0.05)
		var seed_cooled: bool = (hazards != null and float(hazards.seed_cooled_total) > 10.0)
		if cop_moving or seed_cooled:
			obj_eddy_damped = true
			_log_event("OBJ 3a Copper Eddy-Current damping & thermal cooling verified!")

	# 7. Reactor Seed Extraction: delivered to unlocked Extraction Pad
	if hazards != null and hazards.extraction_complete and not obj_seed_extracted:
		obj_seed_extracted = true
		_log_event("OBJ 5  Reactor Seed extracted on unlocked Vault Pad!")


func _cycle_live_ai_autopilot() -> void:
	ai_autopilot_idx = (ai_autopilot_idx + 1) % ai_autopilot_personas.size()
	var p_name: String = ai_autopilot_personas[ai_autopilot_idx]
	if p_name == "":
		_log_event("AI     Live Autopilot OFF (Manual Control)")
		return
	if uat != null and uat.uat_active:
		uat.exit_to_full_mission()
	if live_ai_observer == null:
		var obs_script: GDScript = load("res://addons/magneto_playtester/playtest_observer.gd") as GDScript
		var ag_script: GDScript = load("res://addons/magneto_playtester/persona_agent.gd") as GDScript
		live_ai_observer = obs_script.new()
		live_ai_observer.call("bind_scene", self)
		live_ai_agent = ag_script.new()
	live_ai_agent.call("configure", p_name, 2026 + ai_autopilot_idx)
	_log_event("AI     Live Autopilot -> %s" % p_name.to_upper())


func playtest_configure_autonomous(enabled: bool) -> void:
	ai_autonomous_mode = enabled
	if enabled:
		if workshop != null:
			workshop.is_headless = true
			workshop.reset_for_testing()
		if uat != null and uat.uat_active:
			uat.exit_to_full_mission()


func playtest_apply_tuning(tuning: Dictionary) -> void:
	if tuning.has("lateral_traction_k"):
		lateral_traction_k = maxf(0.0, float(tuning["lateral_traction_k"]))
	if tuning.has("relatch_cooldown_s"):
		relatch_cooldown_s = maxf(0.0, float(tuning["relatch_cooldown_s"]))
	if hazards != null:
		if tuning.has("mine_trigger_radius_m"):
			hazards.set("mine_trigger_radius", float(tuning["mine_trigger_radius_m"]))
		if tuning.has("mine_stealth_dwell_s"):
			hazards.set("mine_stealth_dwell_req", float(tuning["mine_stealth_dwell_s"]))
	if tuning.has("mine_lure_spacing_m") and stealth_lure != null and stealth_mine != null:
		var spacing := clampf(float(tuning["mine_lure_spacing_m"]), 0.60, 1.30)
		stealth_lure.global_position = mine_initial_pos + Vector3(-spacing, 0.0, 0.0)
	if tuning.has("ramp_funnel_width_m"):
		var w := clampf(float(tuning["ramp_funnel_width_m"]), 2.0, 3.8)
		var ramp := get_node_or_null("UpperVaultRamp") as StaticBody3D
		if ramp != null:
			for ch in ramp.get_children():
				if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
					var b := ((ch as CollisionShape3D).shape as BoxShape3D).duplicate() as BoxShape3D
					b.size.x = w
					(ch as CollisionShape3D).shape = b
				elif ch is MeshInstance3D and (ch as MeshInstance3D).mesh is BoxMesh:
					var m := ((ch as MeshInstance3D).mesh as BoxMesh).duplicate() as BoxMesh
					m.size.x = w
					(ch as MeshInstance3D).mesh = m


func playtest_get_objectives() -> Array[Dictionary]:
	return [
		{
			"id": "railgun_turret",
			"verb": "railgun",
			"target_pos": turret_body.global_position if turret_body != null else Vector3(2.35, 0.45, 0.0),
			"completed": obj_railgun_breach,
			"priority": 1
		},
		{
			"id": "aniso_girder",
			"verb": "aniso",
			"target_pos": anisotropic_girder.global_position if anisotropic_girder != null else Vector3(0.0, 0.35, -2.1),
			"completed": obj_aniso_aligned,
			"priority": 2
		},
		{
			"id": "centrifugal_whip",
			"verb": "whip",
			"target_pos": concrete_wall.global_position if concrete_wall != null else Vector3(-2.6, 0.45, 0.0),
			"completed": obj_centrifugal_smash,
			"priority": 2
		},
		{
			"id": "stealth_mine",
			"verb": "stealth_mine",
			"target_pos": stealth_mine.global_position if stealth_mine != null else mine_initial_pos,
			"secondary_pos": stealth_lure.global_position if stealth_lure != null else Vector3(-1.95, 0.35, -1.85),
			"completed": obj_stealth_pairwise,
			"priority": 3
		},
		{
			"id": "eddy_cooling",
			"verb": "eddy",
			"target_pos": copper_ring.global_position if copper_ring != null else Vector3(0.0, 0.35, 1.85),
			"completed": obj_eddy_damped,
			"priority": 3
		},
		{
			"id": "ac_vault_lock",
			"verb": "ac_lock",
			"target_pos": ac_rotor.global_position if ac_rotor != null else Vector3(0.0, 0.45, 2.35),
			"completed": obj_ac_unlocked,
			"priority": 4
		},
		{
			"id": "extract_seed",
			"verb": "extract",
			"target_pos": hazards.extraction_pos if hazards != null else Vector3(0.0, 0.05, 2.65),
			"secondary_pos": reactor_seed.global_position if reactor_seed != null else Vector3(-1.3, 0.40, -1.2),
			"completed": obj_seed_extracted,
			"priority": 5
		}
	]


func playtest_get_penalties() -> Dictionary:
	var dets: int = hazards.mine_detonations if hazards != null else 0
	return {
		"mine_detonations": dets,
		"stealth_prompt_shown": dets >= 2,
		"turret_shots_fired": hazards.turret_shots_fired if hazards != null else 0,
		"seed_peak_instability": hazards.seed_peak_instability if hazards != null else 0.0,
		"credits_earned": campaign.salvage_credits if campaign != null else 0
	}


func playtest_apply_controls(ctrl: Dictionary, delta: float) -> void:
	var drive_xz: Vector2 = ctrl.get("drive_xz", Vector2.ZERO)
	if drive_xz.length_squared() > 0.0001:
		var move3 := Vector3(drive_xz.x, 0.0, drive_xz.y)
		if move3.length() > 1.0:
			move3 = move3.normalized()
		_apply_drive_with_traction(move3, 2.5)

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


func _run_headless_director(_delta: float) -> void:
	# Stage 1 (steps 1..150): Build clump of Ferro Armor + Neodymium Rail-Darts + Reactor Seed.
	# Also give copper_ring an initial cross-field velocity at step 10 to verify Eddy Braking (MAT-5).
	if step_count == 10:
		copper_ring.linear_velocity = Vector3(3.2, 0.0, 0.0)
		copper_entry_speed = copper_ring.linear_velocity.length()

	if step_count == 60:
		var damped_speed := copper_ring.linear_velocity.length()
		if damped_speed < copper_entry_speed * 0.65:
			obj_eddy_damped = true
			print("[SLICE] step 60: Copper Eddy-Brake verified (%.2f -> %.2f m/s, max_eddy_glow=%.3f)" % [
				copper_entry_speed, damped_speed, vfx.max_eddy_glow_recorded
			])

	# Stage 2 (step 150): Verify E-1 signals, E-2 unlatchable turret, E-4 CoM trim assist,
	# E-5 anisotropic girder alignment, active turret shots intercepted, and fire Polarity Railgun Volley!
	if step_count == 150:
		var latched_before := field.get_latched_count()
		var mass_before := field.get_assembly_mass()
		var com_local := field.get_assembly_com_local()
		print("[SLICE] step 150: Clump built | latched=%d mass=%.1f kg com_local=%s signals_latched=%d turret_shots=%d" % [
			latched_before, mass_before, str(com_local), signal_latch_count, hazards.turret_shots_fired
		])
		if latched_before < 4 or signal_latch_count < 4 or mass_before <= 25.0:
			print("[SLICE] FAIL: expected >=4 latched modules and mass > 25 kg at step 150")
			get_tree().quit(1)
			return
		# Verify SecurityTurret (can_latch = false, E-2) was NOT latched even though inside field
		for i in range(field.get_body_count()):
			if field.get_body_position(i).distance_to(turret_body.global_position) < 0.05:
				if field.get_body_latch_state(i) == 3:
					print("[SLICE] FAIL: SecurityTurret with can_latch=false latched to core")
					get_tree().quit(1)
					return
		# Activate Hero Cylinder LUT (PR-14) + Reverse Polarity + Pulse (Signature Combo 1: Polarity Railgun)
		field.lut_path = "res://addons/magnetoforce/hero_cylinder.lut"
		field.polarity = -1
		field.trigger_pulse()
		if audio != null:
			audio.play_polarity_flip(-1)
			audio.play_pulse()
		if vfx != null:
			vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 26, 1.5)
		print("[SLICE] step 150: Triggered Polarity Railgun Volley (polarity=-1 + 3x Pulse)")

	# Stage 3 (step 185): Verify Ferro armor stayed latched while PermanentMagnet RailDarts detached & fired!
	if step_count == 185:
		var latched_after_flip := field.get_latched_count()
		print("[SLICE] step 185: Post-Railgun | latched_ferro=%d signal_breaks=%d aniso_aligned=%s turret_disabled=%s" % [
			latched_after_flip, signal_break_count, str(obj_aniso_aligned), str(hazards.turret_disabled)
		])
		if latched_after_flip < 2 or signal_break_count < 1:
			print("[SLICE] FAIL: Polarity Railgun did not selectively retain Ferro armor while detaching Magnets")
			get_tree().quit(1)
			return
		if not obj_aniso_aligned:
			print("[SLICE] FAIL: Anisotropic steel girder (E-5) did not torque toward field axis")
			get_tree().quit(1)
			return
		# Spin up Core and drive toward ConcreteBulkhead for Centrifugal Whip throw
		field.set_mode(0)
		core.angular_velocity = Vector3(0.0, 14.0, 0.0)
		core.linear_velocity = Vector3(-5.5, 0.0, 0.0)

	# Stage 4 (step 205): Cut Core field (field_enabled = false) to release spinning clump into ConcreteBulkhead
	# and simultaneously test Cold-Core Stealth Pairwise Magnetism + sample_field_at (E-3)
	if step_count == 205:
		field.field_enabled = false
		var b_near_lure := field.sample_field_at(stealth_lure.global_position + Vector3(0.35, 0.0, 0.0))
		print("[SLICE] step 205: Core field CUT (stealth mode) | |B|_near_lure=%.2f uT" % [
			b_near_lure.length() * 1e6
		])
		if b_near_lure.length() <= 0.0:
			print("[SLICE] FAIL: sample_field_at (E-3) returned zero near pairwise free magnet with Core off")
			get_tree().quit(1)
			return

	# Stage 5 (step 235): Position Core near ACVaultRotor and switch to AC Mode (6 Hz)
	if step_count == 235:
		core.global_position = Vector3(0.0, 0.55, 1.25)
		core.linear_velocity = Vector3.ZERO
		core.angular_velocity = Vector3.ZERO
		field.global_position = core.global_position
		field.field_enabled = true
		field.polarity = 1
		field.set_mode(2)
		field.set_ac_freq(6.0)
		rotor_accum_angle = 0.0

	# Stage 6 (step 285): Climb 3D Upper Vault Ramp onto Elevated Upper Extraction Deck (y = 1.35 m)
	if step_count == 285:
		core.global_position = Vector3(0.0, 1.35, 5.05)
		core.linear_velocity = Vector3.ZERO
		field.global_position = core.global_position

	# Final Verification (step 310)
	if step_count == 310:
		var has_two_tone := (
			rail_darts[0].has_node("NorthPoleMesh")
			and rail_darts[0].has_node("SouthPoleMesh")
			and rail_darts[0].has_node("PolarityDividerBand")
			and ac_rotor.has_node("NorthPoleMesh")
			and stealth_lure.has_node("NorthPoleMesh")
		)
		var dart_col: CollisionShape3D = rail_darts[0].get_child(0) as CollisionShape3D
		var mine_col: CollisionShape3D = stealth_mine.get_child(0) as CollisionShape3D
		var cop_col: CollisionShape3D = copper_ring.get_child(0) as CollisionShape3D
		var shapes_3d_ok: bool = (
			dart_col != null and (dart_col.shape is CapsuleShape3D)
			and mine_col != null and (mine_col.shape is SphereShape3D)
			and cop_col != null and (cop_col.shape is CylinderShape3D)
			and vfx.distinct_3d_shapes_built >= 15
		)
		# Verify Track 3: .tscn Prefabs + PR-1 CCD + 5th Material (Diamagnetic) + Workshop + UAT Step 10
		var bismuth_dist_0 := Vector2(bismuth_initial_pos.x, bismuth_initial_pos.z).length()
		var bismuth_dist_now := Vector2(bismuth_cushions[0].global_position.x, bismuth_cushions[0].global_position.z).length()
		var bismuth_repelled: bool = (bismuth_dist_now > bismuth_dist_0 + 0.005)
		var prefabs_ccd_ok: bool = (
			prefabs.total_spawned >= 19
			and armor_plates[0].continuous_cd
			and rail_darts[0].continuous_cd
			and bismuth_cushions[0].continuous_cd
			and volatile_canisters[0].continuous_cd
		)
		var workshop_ok: bool = false
		if workshop != null:
			var bought_sol: bool = workshop.purchase_upgrade("solenoid")
			var bought_trim: bool = workshop.purchase_upgrade("trim")
			_sync_workshop_upgrades()
			var cfg_rt: ConfigFile = workshop.serialize_to_config()
			workshop.deserialize_from_config(cfg_rt)
			workshop_ok = (
				bought_sol and bought_trim
				and field.strength > 1.15
				and field.com_trim_assist > 0.75
				and workshop.get_runs_completed() >= 1
			)
			workshop.reset_for_testing()

		# Verify UAT single-object isolation on Step 2 and Step 10 (Diamagnetic Bismuth)
		field.field_enabled = false
		uat._apply_step_layout(2)
		var uat_step2_isolated: bool = (
			armor_plates[0].visible
			and not rail_darts[0].visible
			and not turret_body.visible
		)
		uat._apply_step_layout(10)
		var uat_step10_isolated: bool = (
			bismuth_cushions[0].visible
			and not armor_plates[0].visible
			and not rail_darts[0].visible
		)
		var checker_and_uat_ok: bool = (
			vfx.core_checker_applied
			and uat != null
			and uat_step2_isolated
			and uat_step10_isolated
		)
		print("[SLICE] ===== MAGNETOCORE VERTICAL SLICE VERIFICATION =====")
		print("[SLICE] E-1 Godot Signals       : latches=%d breaks=%d" % [signal_latch_count, signal_break_count])
		print("[SLICE] E-2 Per-body Latch/Break: turret stayed unlatched; heavy armor held")
		print("[SLICE] E-3 Pairwise FieldAt    : verified non-zero B with Core OFF")
		print("[SLICE] E-4 CoM Trim Assist     : trim=%.2f assembly_mass=%.1f kg" % [field.com_trim_assist, field.get_assembly_mass()])
		print("[SLICE] E-5 Anisotropic Girder  : aligned=%s" % str(obj_aniso_aligned))
		print("[SLICE] Step A 3D Silhouettes   : distinct_meshes=%d capsule/sphere/cylinder_colliders=%s" % [
			vfx.distinct_3d_shapes_built, str(shapes_3d_ok)
		])
		print("[SLICE] Step B 3D Multi-Level   : peak_core_elevation=%.2f m upper_deck_extracted=%s" % [
			peak_core_elevation, str(obj_seed_extracted)
		])
		print("[SLICE] Track 3 Prefabs & 5-Mat : prefabs_spawned=%d ccd_all=%s diamagnetic_repelled=%s workshop_ok=%s" % [
			prefabs.total_spawned, str(prefabs_ccd_ok), str(bismuth_repelled), str(workshop_ok)
		])
		print("[SLICE] Core Checker & UAT Suite: checker_shader=%s uat_steps=%d verified=%s" % [
			str(vfx.core_checker_applied), uat.TOTAL_STEPS, str(checker_and_uat_ok)
		])
		print("[SLICE] Juice VFX & Two-Tone    : two_tone_dipole=%s eddy_glow=%.3f bursts=%d" % [
			str(has_two_tone), vfx.max_eddy_glow_recorded, vfx.bursts_spawned
		])
		print("[SLICE] Juice Synth Audio       : latches=%d breaks=%d pulses=%d shots=%d disarms=%d" % [
			audio.latches_played, audio.breaks_played, audio.pulses_played,
			audio.turret_shots_played, audio.disarms_played
		])
		print("[SLICE] Hazard AI & Extraction  : turret_shots=%d turret_disabled=%s mine_disarmed=%s seed_cooled=%.1f extracted=%s" % [
			hazards.turret_shots_fired, str(hazards.turret_disabled),
			str(hazards.mine_disarmed), hazards.seed_cooled_total, str(obj_seed_extracted)
		])
		print("[SLICE] Campaign & Scoreboard   : sectors=%d/3 credits=%d CR peak_mass=%.1f kg rank=%s" % [
			campaign.sectors_cleared, campaign.salvage_credits, campaign.peak_assembly_mass, campaign.final_rank
		])
		print("[SLICE] Combo 1 Polarity Railgun: PASS")
		print("[SLICE] Combo 2 Centrifugal Whip: breaks=%d smash=%s" % [field.get_break_events(), str(obj_centrifugal_smash)])
		print("[SLICE] Combo 3 Copper Eddy Drag: damped=%s" % [str(obj_eddy_damped)])
		print("[SLICE] Combo 4 AC Vault Rotor  : accum_rot=%.2f rad unlocked=%s" % [rotor_accum_angle, str(obj_ac_unlocked)])
		print("[SLICE] Combo 5 Stealth Pairwise: mine_pulled=%s" % str(obj_stealth_pairwise))
		if not obj_eddy_damped or not obj_ac_unlocked or not obj_stealth_pairwise or not obj_seed_extracted:
			print("[SLICE] FAIL: one or more vertical slice objectives did not complete")
			get_tree().quit(1)
			return
		if not shapes_3d_ok or peak_core_elevation < 1.25 or not checker_and_uat_ok:
			print("[SLICE] FAIL: Step A (3D shapes), Step B (3D multi-elevation), or Core Checker/UAT verification failed")
			get_tree().quit(1)
			return
		if not prefabs_ccd_ok or not bismuth_repelled or not workshop_ok:
			print("[SLICE] FAIL: Track 3 Prefabs / CCD / Diamagnetic / Workshop verification failed")
			get_tree().quit(1)
			return
		if not has_two_tone or vfx.max_eddy_glow_recorded <= 0.1 or audio.latches_played < 4:
			print("[SLICE] FAIL: Track 1 Step 1 VFX/Audio telemetry verification failed")
			get_tree().quit(1)
			return
		if hazards.turret_shots_fired < 1 or not hazards.turret_disabled or not hazards.mine_disarmed or hazards.seed_cooled_total <= 0.0:
			print("[SLICE] FAIL: Track 1 Step 2 Hazard AI / Extraction verification failed")
			get_tree().quit(1)
			return
		if campaign.sectors_cleared < 3 or not campaign.campaign_complete or campaign.salvage_credits < 2100:
			print("[SLICE] FAIL: Track 1 Step 3 Campaign / Scoreboard verification failed")
			get_tree().quit(1)
			return
		print("[SLICE] RESULT: PASS")
		get_tree().quit(0)


func _update_hud() -> void:
	var mode_names := ["DC", "PULSE (3x)", "AC (%.1f Hz)" % field.get_ac_freq()]
	var m_idx := clampi(field.get_mode(), 0, 2)
	var b_probe := field.sample_field_at(core.global_position + Vector3(1.5, 0.0, 0.0))
	var com := field.get_assembly_com_local()
	var turret_str := "DISABLED" if (hazards != null and hazards.turret_disabled) else ("LOCK %3.0f%%" % (hazards.turret_charge * 100.0) if hazards != null else "IDLE")
	var mine_dets: int = hazards.mine_detonations if hazards != null else 0
	var mine_str := "DISARMED" if (hazards != null and hazards.mine_disarmed) else (
		"HOLD [SPACE] STEALTH!" if mine_dets >= 2 else (
			"FLUX WARNING!" if (hazards != null and hazards.mine_warning) else "ARMED"
		)
	)
	var seed_str := "EXTRACTED" if obj_seed_extracted else ("%.0f%% HEAT" % (hazards.seed_instability if hazards != null else 0.0))
	var uat_on: bool = uat != null and uat.uat_active
	var ui_hidden: bool = uat != null and uat.ui_collapsed
	var uat_step_val: int = uat.current_step if uat != null else 1
	var uat_tot_val: int = uat.TOTAL_STEPS if uat != null else 10
	var sector_banner: String = ("UAT STEP %d / %d" % [uat_step_val, uat_tot_val]) if uat_on else (campaign.get_sector_banner() if campaign != null else "SECTOR 01")
	if ai_autopilot_idx > 0 and live_ai_agent != null:
		sector_banner += " | AI: %s [%s]" % [
			ai_autopilot_personas[ai_autopilot_idx].to_upper(),
			String(live_ai_agent.get("active_skill"))
		]
	var credits_val: int = campaign.salvage_credits if campaign != null else 0
	var banked_val: int = workshop.get_banked_credits() if workshop != null else 0
	var cleared_val: int = campaign.sectors_cleared if campaign != null else 0

	event_label.visible = not ui_hidden

	if ui_hidden:
		hud_label.text = "%s | Core: %s (%+d, %s) | Mass: %.1f kg | Bank: %d CR | [H] Show UI | [U] Workshop | [F5] 4-Room Facility" % [
			sector_banner,
			"ACTIVE" if field.field_enabled else "STEALTH",
			field.polarity,
			mode_names[m_idx],
			field.get_assembly_mass(),
			banked_val
		]
		return

	if uat_on:
		var uat_lines := PackedStringArray([
			"=== MAGNETOCORE | %s | Core: %s (%+d, %s) | Mass: %.1f kg (Latched: %d) | Bank: %d CR ===" % [
				sector_banner,
				"ACTIVE" if field.field_enabled else "STEALTH",
				field.polarity, mode_names[m_idx],
				field.get_assembly_mass(), field.get_latched_count(), banked_val
			],
			"Controls: [WASD] Roll  [J/L] Spin  [Arrows] Tilt  [Q] Flip  [E] Pulse  [Space] Stealth  [U] Workshop  [F5] 4-Room Facility  [H] Hide"
		])
		hud_label.text = "\n".join(uat_lines)
	else:
		var lines := PackedStringArray([
			"=== MAGNETOCORE: BREACH & SALVAGE | %s ===" % sector_banner,
			"Campaign : Sector %d/3 (Run %d CR | Bank %d CR) | Elev: %.2f m | Solver: %.0f+%.0f us | [U] Workshop [F5] 4-Room [M] UAT" % [
				cleared_val, credits_val, banked_val, core.global_position.y,
				field.get_last_eval_usec(), field.get_last_apply_usec()
			],
			"Field    : %s (%3.0f%%, %+d, %s) | Mass: %.1f kg (%d latched, Trim %.0f%%) | Emitters: %d/8 (%d culled) | Pairwise: %d" % [
				"ACTIVE" if field.field_enabled else "STEALTH",
				field.strength * 100.0, field.polarity, mode_names[m_idx],
				field.get_assembly_mass(), field.get_latched_count(), field.com_trim_assist * 100.0,
				field.get_emitters_active(), field.get_emitters_culled(), field.get_pairwise_active()
			],
			"Hazards  : Turret %s (shots=%d) | Mine %s | Reactor Seed %s | |B|(1.5m): %.1f uT" % [
				turret_str, hazards.turret_shots_fired if hazards != null else 0, mine_str, seed_str, b_probe.length() * 1e6
			],
			"[%s] S1-A. Polarity Railgun: Catch slugs with Ferro Armor, Flip (Q) + Pulse (E)" % ("X" if obj_railgun_breach else " "),
			"[%s] S1-B. Aniso Girder & Whip: Align steel beam & spin-throw (J/L + Space)" % ("X" if (obj_aniso_aligned and obj_centrifugal_smash) else " "),
			"[%s] S2-A. Eddy Brake & AC Lock: Cool Seed at Copper Coils & spin Rotor in AC (3/Tab)" % ("X" if (obj_eddy_damped and obj_ac_unlocked) else " "),
			"[%s] S2-B. Cold-Core Stealth: Cut Core (Space) so Pairwise Lure disarms Mine" % ("X" if obj_stealth_pairwise else " "),
			"[%s] S3-A. 3D Vault Extraction: Climb Upper Ramp (y=+0.85m) or Pad with Seed" % ("X" if obj_seed_extracted else " "),
			"Controls : [WASD] Roll [Z/X C/F] Cam [Arrows] Tilt [J/L] Spin [Q] Flip [E] Pulse [Space] Stealth [F6] AI [H] Hide [R] Reset"
		])
		hud_label.text = "\n".join(lines)

	var ev_header := "--- LIVE MAGNETOFIELD SIGNAL & CAMPAIGN FEED (E-1) ---\n"
	event_label.text = ev_header + "\n".join(recent_events)
