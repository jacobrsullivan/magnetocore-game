# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Shared Base Controller for Progressive Capability-Gated Campaign Levels (`L01`..`L05`).
##
## Consumes `addons/magnetoforce/` (`v0.3.0`) strictly through GDScript properties & signals
## (zero C++ modifications) and implements the full `magneto_playtest_adapter` + UAT manifest
## interface (`playtest_get_uat_manifest`) for automated Two-Sided Bot UAT Certification.

const MagnetoAudio = preload("res://scripts/magneto_audio.gd")
const MagnetoVFX = preload("res://scripts/magneto_vfx.gd")
const MagnetoHazards = preload("res://scripts/magneto_hazards.gd")
const MagnetoWorkshop = preload("res://scripts/magneto_workshop.gd")
const PrefabRegistry = preload("res://scripts/prefab_registry.gd")
const MagnetoLevelSelect = preload("res://scripts/level_select.gd")

# Overridden by subclasses before super._ready() or inside _level_configure()
var level_id: String = "L00"
var level_tier: int = 1
var level_title: String = "Capability Trial"
var level_subtitle: String = ""
var core_spawn_pos: Vector3 = Vector3(0.0, 0.55, 4.0)
var max_mass_drive_scale: float = 3.2
var base_drive_speed: float = 27.0
var base_spin_torque: float = 30.0
var cam_yaw: float = 0.0
var cam_pitch_deg: float = 47.0
var cam_dist: float = 15.0

var core: RigidBody3D
var field: MagnetoField
var cam: Camera3D
var cam_focus_pos: Vector3 = Vector3.ZERO
var audio: Node
var vfx: Node3D
var hazards: Node3D
var workshop: Node
var prefabs: RefCounted
var level_select: Node

var hud_canvas: CanvasLayer
var hud_label: Label
var event_label: Label
var banner_panel: PanelContainer
var banner_label: Label
var waypoint_beacon: MeshInstance3D

var is_headless: bool = false
var ui_collapsed: bool = false
var step_count: int = 0
var elapsed_time: float = 0.0
var level_complete: bool = false
var run_credits_banked: bool = false
var salvage_credits: int = 0
var awarded_flags: Dictionary = {}
var recent_events: Array[String] = []

var drive_speed: float = 27.0
var spin_torque: float = 30.0
var tilt_pitch: float = 0.0
var tilt_roll: float = 0.0
var lateral_traction_k: float = 5.4
var relatch_cooldown_s: float = 0.80
var spin_input_window: float = 0.0
var _relatch_timers: Dictionary = {}
var hoist_zones: Array[Dictionary] = []

# Telemetry & penalty counters
var signal_latch_count: int = 0
var signal_break_count: int = 0
var signal_culled_count: int = 0
var mine_detonations: int = 0
var total_turret_shots: int = 0
var seed_instability: float = 0.0
var peak_seed_instability: float = 0.0
var shaft_impact_faults: int = 0
var peak_assembly_mass: float = 20.0
var all_level_prefabs: Array[RigidBody3D] = []
var blast_doors: Array[Dictionary] = []

# Live AI Persona Autopilot ([F6] or --ai-live) & Standalone Headless Bot UAT
var live_ai_observer: RefCounted
var live_ai_agent: RefCounted
var ai_autopilot_personas := ["", "skirmisher", "hoarder", "novice"]
var ai_autopilot_idx: int = 0
var ai_autonomous_mode: bool = false
var _standalone_headless_max_ticks: int = 2800


func _ready() -> void:
	is_headless = DisplayServer.get_name() == "headless"
	_level_configure()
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

	_build_core_and_field()
	_level_build()
	_build_waypoint_beacon()

	audio.setup(is_headless)
	vfx.setup(is_headless, core)
	_setup_hud()
	workshop.setup(is_headless, hud_canvas)
	level_select.setup(hud_canvas, level_id)
	_sync_workshop_upgrades()

	if "--ai-live" in OS.get_cmdline_user_args():
		_cycle_live_ai_autopilot()

	# If launched directly via `godot --headless res://scenes/levels/level_XX.tscn`
	# (not hosted inside PlaytestRunner / UATCertifier), auto-run Skirmisher Bot UAT!
	var hosted := get_parent() != null and (
		get_parent().name == "PlaytestSuite" or get_parent().name == "UATCertifierSuite"
	)
	if is_headless and not hosted:
		Engine.physics_ticks_per_second = 360
		Engine.time_scale = 6.0
		workshop.reset_for_testing()
		_enable_standalone_headless_bot()


func _enable_standalone_headless_bot() -> void:
	var obs_script: GDScript = load("res://addons/magneto_playtester/playtest_observer.gd") as GDScript
	var ag_script: GDScript = load("res://addons/magneto_playtester/persona_agent.gd") as GDScript
	live_ai_observer = obs_script.new()
	live_ai_observer.call("bind_scene", self)
	live_ai_agent = ag_script.new()
	live_ai_agent.call("configure", "skirmisher", 700 + level_tier)
	ai_autopilot_idx = 1
	var manifest := playtest_get_uat_manifest()
	var par_s := float(manifest.get("par_seconds", 20.0))
	_standalone_headless_max_ticks = maxi(720, int(ceil(par_s * 60.0)) + 180)
	print("[%s] Standalone Headless Bot UAT started (%s, max_ticks=%d)" % [
		level_id, level_title, _standalone_headless_max_ticks
	])


func _sync_workshop_upgrades() -> void:
	if workshop == null or field == null:
		return
	workshop.apply_to_systems(field, null)
	drive_speed = maxf(base_drive_speed, float(workshop.get_drive_speed()))
	spin_torque = maxf(base_spin_torque, float(workshop.get_spin_torque()))


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.39, 0.50)
	env.ambient_light_energy = 0.90
	env.glow_enabled = not is_headless
	env.glow_intensity = 0.85
	env.glow_bloom = 0.20
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56.0, 28.0, 0.0)
	sun.light_energy = 1.65
	sun.shadow_enabled = not is_headless
	add_child(sun)

	cam = Camera3D.new()
	cam.name = "LevelCamera"
	cam.fov = 47.0
	cam.position = core_spawn_pos + Vector3(0.0, 10.5, 10.5)
	add_child(cam)
	cam.look_at(core_spawn_pos, Vector3.UP)


func _build_core_and_field() -> void:
	core = RigidBody3D.new()
	core.name = "Core"
	core.mass = 20.0
	core.position = core_spawn_pos
	core.continuous_cd = true
	core.linear_damp = 0.60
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


func _build_waypoint_beacon() -> void:
	waypoint_beacon = MeshInstance3D.new()
	waypoint_beacon.name = "LevelWaypointBeacon"
	var wp_cyl := CylinderMesh.new()
	wp_cyl.top_radius = 0.44
	wp_cyl.bottom_radius = 0.28
	wp_cyl.height = 0.14
	waypoint_beacon.mesh = wp_cyl
	waypoint_beacon.material_override = _make_mat(
		Color(0.20, 0.95, 0.75, 0.72), 0.2, 0.3, Color(0.15, 0.88, 0.65), true
	)
	add_child(waypoint_beacon)


func _setup_hud() -> void:
	hud_canvas = CanvasLayer.new()
	hud_canvas.name = "LevelHUD"
	add_child(hud_canvas)

	hud_label = Label.new()
	hud_label.position = Vector2(16, 12)
	hud_label.add_theme_font_size_override("font_size", 16)
	hud_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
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

	banner_panel = PanelContainer.new()
	banner_panel.position = Vector2(240, 260)
	banner_panel.custom_minimum_size = Vector2(760, 170)
	banner_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.10, 0.16, 0.94)
	style.border_color = Color(0.22, 0.95, 0.62, 0.96)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(18)
	banner_panel.add_theme_stylebox_override("panel", style)
	banner_label = Label.new()
	banner_label.add_theme_font_size_override("font_size", 20)
	banner_label.add_theme_color_override("font_color", Color(0.94, 1.0, 0.96))
	banner_panel.add_child(banner_label)
	hud_canvas.add_child(banner_panel)


func _make_mat(
	albedo: Color,
	metallic: float = 0.25,
	roughness: float = 0.65,
	emission: Color = Color.BLACK,
	alpha: bool = false
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.4
	return m


func _spawn_static_box(
	node_name: String,
	pos: Vector3,
	size_vec: Vector3,
	rot_deg: Vector3,
	col: Color,
	emission: Color = Color.BLACK,
	friction_val: float = -1.0
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	if friction_val >= 0.0:
		var pmat := PhysicsMaterial.new()
		pmat.friction = friction_val
		sb.physics_material_override = pmat
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_vec
	cs.shape = box
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_vec
	mi.mesh = mesh
	mi.material_override = _make_mat(col, 0.22, 0.72, emission)
	sb.add_child(mi)
	add_child(sb)
	return sb


func _spawn_blast_door(
	node_name: String,
	pos: Vector3,
	width_x: float,
	height_y: float,
	col: Color
) -> int:
	var sb := _spawn_static_box(
		node_name, pos, Vector3(width_x, height_y, 0.34),
		Vector3.ZERO, col, col * 0.9
	)
	var idx := blast_doors.size()
	blast_doors.append({
		"body": sb,
		"base_y": pos.y,
		"height_y": height_y,
		"open": false
	})
	return idx


func _set_door_open(door_idx: int, is_open_val: bool) -> void:
	if door_idx >= 0 and door_idx < blast_doors.size():
		(blast_doors[door_idx] as Dictionary)["open"] = is_open_val


func _is_door_open(door_idx: int) -> bool:
	if door_idx >= 0 and door_idx < blast_doors.size():
		return bool((blast_doors[door_idx] as Dictionary)["open"])
	return false


func _spawn_standalone_emitter(
	node_name: String,
	pos: Vector3,
	rot_deg: Vector3,
	strength_val: float,
	axis_vec: Vector3,
	col: Color
) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.28
	torus.outer_radius = 0.54
	mi.mesh = torus
	mi.material_override = _make_mat(col, 0.80, 0.20, col)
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


func _register_hoist_zone(
	center_pos: Vector3,
	radius_m: float,
	pull_dir: Vector3,
	pull_force_n: float,
	max_y_m: float = 99.0
) -> void:
	hoist_zones.append({
		"pos": center_pos,
		"radius": radius_m,
		"dir": pull_dir.normalized(),
		"force": pull_force_n,
		"max_y": max_y_m
	})


func _spawn_pad_ring(node_name: String, pos: Vector3, outer_r: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.18, outer_r - 0.28)
	torus.outer_radius = outer_r
	mi.mesh = torus
	mi.position = pos
	mi.material_override = _make_mat(Color(col.r, col.g, col.b, 0.55), 0.3, 0.3, col, true)
	add_child(mi)
	return mi


func _spawn_diegetic_laser_bar(
	node_name: String,
	pos: Vector3,
	size_vec: Vector3,
	col: Color,
	rot_deg: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size_vec
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.metallic = 0.10
	mat.roughness = 0.20
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.4
	mi.material_override = mat
	add_child(mi)
	return mi


func _set_laser_bar_state(
	bar: MeshInstance3D,
	col: Color,
	alpha_val: float = 0.78,
	energy: float = 2.4,
	is_vis: bool = true
) -> void:
	if bar == null:
		return
	bar.visible = is_vis
	if not is_vis:
		return
	var mat := bar.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(col.r, col.g, col.b, alpha_val)
		mat.emission = col
		mat.emission_energy_multiplier = energy


func _spawn_level_prefab(
	prefab_id: String,
	custom_name: String,
	pos: Vector3,
	rot_rad: Vector3 = Vector3.ZERO
) -> RigidBody3D:
	var rb: RigidBody3D = prefabs.spawn(prefab_id, self, vfx, pos, custom_name, rot_rad)
	if rb != null:
		all_level_prefabs.append(rb)
	return rb


func _award(key: String, pts: int) -> void:
	if not awarded_flags.has(key):
		awarded_flags[key] = pts
		salvage_credits += pts


func _log_event(msg: String) -> void:
	recent_events.push_front(msg)
	if recent_events.size() > 6:
		recent_events.pop_back()


func _on_body_latched(body: RigidBody3D, impact_speed: float) -> void:
	signal_latch_count += 1
	if audio != null:
		audio.play_latch(impact_speed, field.get_assembly_mass())
	if body != null and vfx != null:
		vfx.spawn_spark_burst(body.global_position, Color(0.25, 0.92, 1.0), 14, 1.0)
	if body != null:
		_log_event("LATCH  %-16s (mass=%.1f kg)" % [body.name, field.get_assembly_mass()])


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
			vfx.spawn_spark_burst(body.global_position, Color(1.0, 0.36, 0.18), 18, 1.3)
		if bool(body.get_meta("is_volatile", false)) and break_impulse >= 2.2 and hazards != null:
			var hits: int = hazards.trigger_volatile_blast(body, all_level_prefabs, vfx, audio)
			_level_on_volatile_blast(body.global_position, hits)
			_log_event("BLAST  %-16s detonated (%d hit)!" % [body.name, hits])
		else:
			_log_event("BREAK  %-16s (J=%.1f N*s)" % [body.name, break_impulse])


func _on_emitter_culled(body: Node3D) -> void:
	signal_culled_count += 1
	if audio != null:
		audio.play_culled()
	if body != null:
		_log_event("CULLED %-16s (emitter_max=8)" % body.name)


func _unhandled_input(event: InputEvent) -> void:
	if is_headless:
		return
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
					vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 24, 1.5)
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
			KEY_H:
				ui_collapsed = not ui_collapsed
			KEY_F5:
				get_tree().change_scene_to_file("res://scenes/vertical_slice_vault.tscn")
			KEY_F6:
				_cycle_live_ai_autopilot()
			KEY_N, KEY_ENTER, KEY_KP_ENTER:
				if level_complete and level_select != null:
					var nxt: String = level_select.next_level_path_for(level_id)
					if nxt != "":
						get_tree().change_scene_to_file(nxt)
			KEY_BRACKETLEFT:
				field.strength = maxf(0.0, field.strength - 0.1)
			KEY_BRACKETRIGHT:
				var max_s: float = workshop.get_max_field_strength() if workshop != null else 1.0
				field.strength = minf(max_s, field.strength + 0.1)
			KEY_R:
				get_tree().reload_current_scene()


func _physics_process(delta: float) -> void:
	step_count += 1
	if not level_complete:
		elapsed_time += delta
	spin_input_window = maxf(0.0, spin_input_window - delta)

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
	field.global_basis = Basis.from_euler(Vector3(tilt_pitch, 0.0, tilt_roll))
	peak_assembly_mass = maxf(peak_assembly_mass, field.get_assembly_mass())

	if ai_autonomous_mode:
		pass
	elif not is_headless:
		if ai_autopilot_idx > 0 and live_ai_observer != null and live_ai_agent != null:
			_handle_camera_orbit_keys(delta)
			var obs: Dictionary = live_ai_observer.call("observe")
			var ctrl: Dictionary = live_ai_agent.call("step", obs, delta)
			playtest_apply_controls(ctrl, delta)
		elif (workshop == null or not workshop.is_open) and (level_select == null or not level_select.is_open):
			_handle_interactive_controls(delta)
	else:
		# Standalone headless Bot UAT execution
		if live_ai_observer != null and live_ai_agent != null:
			var obs_h: Dictionary = live_ai_observer.call("observe")
			var ctrl_h: Dictionary = live_ai_agent.call("step", obs_h, delta)
			playtest_apply_controls(ctrl_h, delta)
			if level_complete:
				print("[%s] Completed all objectives in %.2f s (credits=%d CR, peak_mass=%.1f kg)" % [
					level_id, elapsed_time, salvage_credits, peak_assembly_mass
				])
				print("[%s] RESULT: PASS" % level_id)
				get_tree().quit(0)
				return
			elif step_count >= _standalone_headless_max_ticks:
				print("[%s] FAIL: Timeout at %.2f s with incomplete objectives" % [level_id, elapsed_time])
				get_tree().quit(1)
				return

	_apply_overhead_hoist_coupling()
	_animate_blast_doors(delta)
	_level_step(delta)
	_update_waypoint_and_completion()

	if audio != null:
		audio.update_field_state(field)
	if vfx != null:
		vfx.update_vfx(core, field)

	if not is_headless:
		_update_camera(delta)
		_update_hud()
	elif ai_autonomous_mode:
		_update_camera(delta)


func _apply_overhead_hoist_coupling() -> void:
	if not field.field_enabled or hoist_zones.is_empty():
		return
	var dipole_axis := field.global_basis.y.normalized()
	for hz: Dictionary in hoist_zones:
		var h_pos: Vector3 = hz["pos"]
		var h_rad := float(hz["radius"])
		var h_max_y := float(hz.get("max_y", 99.0))
		var dist := core.global_position.distance_to(h_pos)
		if dist < h_rad and core.global_position.y < h_max_y:
			var pull_dir: Vector3 = hz["dir"]
			# Coupling requires tilting the 3D dipole axis toward the hoist flux vector!
			var tilt_mag := Vector2(tilt_pitch, tilt_roll).length()
			var align := clampf((tilt_mag - 0.30) / 0.55, 0.0, 1.0)
			if align > 0.02:
				var falloff := clampf(1.0 - (dist / h_rad) * 0.35, 0.55, 1.0)
				var f_mag := float(hz["force"]) * align * falloff * field.strength
				var mass_ratio := clampf(float(field.get_assembly_mass()) / 20.0, 1.0, max_mass_drive_scale)
				core.apply_central_force(pull_dir * f_mag * mass_ratio)


func _animate_blast_doors(delta: float) -> void:
	for entry: Dictionary in blast_doors:
		var sb := entry["body"] as StaticBody3D
		if sb != null:
			var base_y := float(entry["base_y"])
			var h_y := float(entry["height_y"])
			var target_y := (base_y - h_y - 0.35) if bool(entry["open"]) else base_y
			sb.position.y = move_toward(sb.position.y, target_y, 3.8 * delta)


func _update_waypoint_and_completion() -> void:
	var objs := _level_get_objectives()
	var all_done := not objs.is_empty()
	var next_pos := core.global_position
	var found_next := false
	for o: Dictionary in objs:
		if not bool(o.get("completed", false)):
			all_done = false
			if not found_next:
				next_pos = o.get("target_pos", core.global_position)
				found_next = true
	if waypoint_beacon != null:
		waypoint_beacon.visible = found_next and not is_headless
		if found_next:
			waypoint_beacon.global_position = next_pos + Vector3(0.0, 1.30 + sin(elapsed_time * 3.8) * 0.16, 0.0)
			waypoint_beacon.rotation.y = elapsed_time * 2.1

	if all_done and not level_complete:
		level_complete = true
		_award("level_clear_bonus", 500 + level_tier * 150)
		if not run_credits_banked and workshop != null:
			run_credits_banked = true
			workshop.deposit_credits(salvage_credits, true)
		_log_event("CLEARED %s (+%d CR)!" % [level_title, salvage_credits])
		if banner_panel != null and banner_label != null and not is_headless and not ai_autonomous_mode:
			var nxt: String = String(level_select.next_level_path_for(level_id)) if level_select != null else ""
			var nxt_hint := "Press [Enter / N] for Next Level" if nxt != "" else "CAMPAIGN MASTERED! Press [G] for Level Select"
			banner_label.text = "\n".join([
				"=== %s CLEARED! ===" % level_title.to_upper(),
				"Time: %.1f s   |   Peak Clump: %.1f kg   |   Salvage Banked: +%d CR" % [
					elapsed_time, peak_assembly_mass, salvage_credits
				],
				"%s   |   [R] Replay   |   [U] Salvage Workshop" % nxt_hint
			])
			banner_panel.visible = true


func _handle_camera_orbit_keys(delta: float) -> void:
	if Input.is_key_pressed(KEY_Z):
		cam_yaw -= 1.6 * delta
	if Input.is_key_pressed(KEY_X):
		cam_yaw += 1.6 * delta
	if Input.is_key_pressed(KEY_C):
		cam_pitch_deg = clampf(cam_pitch_deg - 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist - 4.5 * delta, 9.5, 23.0)
	if Input.is_key_pressed(KEY_F):
		cam_pitch_deg = clampf(cam_pitch_deg + 24.0 * delta, 24.0, 68.0)
		cam_dist = clampf(cam_dist + 4.5 * delta, 9.5, 23.0)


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
		_apply_drive_with_traction(move, max_mass_drive_scale)

	var spin_mass_scale := clampf(float(field.get_assembly_mass()) / 24.0, 1.0, 1.85)
	if Input.is_key_pressed(KEY_J):
		spin_input_window = 1.80
		if core.angular_velocity.y < 5.6:
			core.apply_torque(Vector3(0.0, spin_torque * core.mass * spin_mass_scale, 0.0))
	if Input.is_key_pressed(KEY_L):
		spin_input_window = 1.80
		if core.angular_velocity.y > -5.6:
			core.apply_torque(Vector3(0.0, -spin_torque * core.mass * spin_mass_scale, 0.0))

	var tilt_rate := 1.9 * delta
	if Input.is_key_pressed(KEY_UP):    tilt_pitch = clampf(tilt_pitch - tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_DOWN):  tilt_pitch = clampf(tilt_pitch + tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_LEFT):  tilt_roll  = clampf(tilt_roll + tilt_rate, -1.2, 1.2)
	if Input.is_key_pressed(KEY_RIGHT): tilt_roll  = clampf(tilt_roll - tilt_rate, -1.2, 1.2)

	field.field_enabled = not Input.is_key_pressed(KEY_SPACE)


func _update_camera(delta: float) -> void:
	var blended := Vector3(
		lerpf(core.global_position.x, 0.0, 0.18),
		core.global_position.y,
		core.global_position.z
	)
	cam_focus_pos = cam_focus_pos.lerp(blended, 7.5 * delta)
	var pitch_rad := deg_to_rad(cam_pitch_deg)
	var horiz := cos(pitch_rad) * cam_dist
	var vert := sin(pitch_rad) * cam_dist
	var offset := Vector3(sin(cam_yaw) * horiz, vert, cos(cam_yaw) * horiz)
	cam.global_position = cam.global_position.lerp(cam_focus_pos + offset, 7.2 * delta)
	cam.look_at(cam_focus_pos, Vector3.UP)


func _update_hud() -> void:
	var mode_names := ["DC", "PULSE (3x)", "AC (%.1f Hz)" % field.get_ac_freq()]
	var m_idx := clampi(field.get_mode(), 0, 2)
	var banked_val: int = workshop.get_banked_credits() if workshop != null else 0
	event_label.visible = not ui_collapsed

	var title_str := "%s (Tier %d/5)" % [level_title, level_tier]
	if ai_autopilot_idx > 0 and live_ai_agent != null:
		title_str += " | BOT UAT: %s [%s]" % [
			ai_autopilot_personas[ai_autopilot_idx].to_upper(),
			String(live_ai_agent.get("active_skill"))
		]
	elif ai_autonomous_mode:
		title_str += " | BOT UAT CERTIFICATION"
	if mine_detonations >= 2 and not level_complete:
		title_str += " | HOLD [SPACE] STEALTH!"

	if ui_collapsed:
		hud_label.text = "%s | Mass: %.1f kg | Time: %.1fs | [G] Levels | [F6] Bot UAT | [H] Show UI" % [
			title_str, field.get_assembly_mass(), elapsed_time
		]
		return

	var lines := PackedStringArray([
		"=== MAGNETOCORE CAMPAIGN | %s ===" % title_str,
		"Capabilities : %s | Time: %.1f s | Run: %d CR (Bank: %d CR) | [G] Level Select [U] Workshop" % [
			level_subtitle, elapsed_time, salvage_credits, banked_val
		],
		"Core Field   : %s (%3.0f%%, %+d, %s) | Mass: %.1f kg (%d latched) | Tilt: (%.2f, %.2f) | Emitters: %d/8" % [
			"ACTIVE" if field.field_enabled else "STEALTH",
			field.strength * 100.0, field.polarity, mode_names[m_idx],
			field.get_assembly_mass(), field.get_latched_count(), tilt_pitch, tilt_roll,
			field.get_emitters_active()
		],
		_level_status_line()
	])
	for o: Dictionary in _level_get_objectives():
		lines.append("[%s] %s" % [
			"X" if bool(o.get("completed", false)) else " ",
			String(o.get("label", o.get("id", "Objective")))
		])
	lines.append("Controls: [WASD] Drive [Arrows] Tilt [J/L] Spin [Q] Flip [E] Pulse [Space] Stealth [3] AC [G] Levels [F6] Bot UAT [H] Hide")
	hud_label.text = "\n".join(lines)
	event_label.text = "--- LIVE CAPABILITY & BOT UAT TELEMETRY ---\n" + "\n".join(recent_events)


func _cycle_live_ai_autopilot() -> void:
	ai_autopilot_idx = (ai_autopilot_idx + 1) % ai_autopilot_personas.size()
	var p_name: String = ai_autopilot_personas[ai_autopilot_idx]
	if p_name == "":
		_log_event("BOT    Live UAT Autopilot OFF (Manual Control)")
		return
	if live_ai_observer == null:
		var obs_script: GDScript = load("res://addons/magneto_playtester/playtest_observer.gd") as GDScript
		var ag_script: GDScript = load("res://addons/magneto_playtester/persona_agent.gd") as GDScript
		live_ai_observer = obs_script.new()
		live_ai_observer.call("bind_scene", self)
		live_ai_agent = ag_script.new()
	live_ai_agent.call("configure", p_name, 5000 + level_tier * 10 + ai_autopilot_idx)
	_log_event("BOT    Live UAT Autopilot -> %s" % p_name.to_upper())


# =============================================================================
# MagnetoPlaytester Game-Agnostic Adapter Contract + Two-Sided UAT Manifest
# =============================================================================

func playtest_configure_autonomous(enabled: bool) -> void:
	ai_autonomous_mode = enabled
	if enabled and workshop != null:
		workshop.is_headless = true
		workshop.reset_for_testing()
		_sync_workshop_upgrades()


func playtest_apply_tuning(tuning: Dictionary) -> void:
	if tuning.has("lateral_traction_k"):
		lateral_traction_k = maxf(0.0, float(tuning["lateral_traction_k"]))
	if tuning.has("relatch_cooldown_s"):
		relatch_cooldown_s = maxf(0.0, float(tuning["relatch_cooldown_s"]))


func playtest_get_objectives() -> Array[Dictionary]:
	return _level_get_objectives()


func playtest_get_penalties() -> Dictionary:
	return {
		"mine_detonations": mine_detonations,
		"stealth_prompt_shown": mine_detonations >= 2,
		"turret_shots_fired": total_turret_shots,
		"seed_peak_instability": peak_seed_instability,
		"shaft_impact_faults": shaft_impact_faults,
		"credits_earned": salvage_credits
	}


func playtest_get_uat_manifest() -> Dictionary:
	return _level_get_uat_manifest()


func playtest_apply_controls(ctrl: Dictionary, delta: float) -> void:
	var drive_xz: Vector2 = ctrl.get("drive_xz", Vector2.ZERO)
	if drive_xz.length_squared() > 0.0001:
		var move3 := Vector3(drive_xz.x, 0.0, drive_xz.y)
		if move3.length() > 1.0:
			move3 = move3.normalized()
		_apply_drive_with_traction(move3, max_mass_drive_scale)

	var spin_val := clampf(float(ctrl.get("spin_yaw", 0.0)), -1.0, 1.0)
	if absf(spin_val) > 0.05:
		spin_input_window = 1.80
	if absf(spin_val) > 0.01 and absf(core.angular_velocity.y) < 5.6:
		var spin_mass_scale := clampf(float(field.get_assembly_mass()) / 24.0, 1.0, 1.85)
		core.apply_torque(Vector3(0.0, spin_val * spin_torque * core.mass * spin_mass_scale, 0.0))

	var tilt_target: Vector2 = ctrl.get("tilt_target", Vector2.ZERO)
	var max_step := 2.4 * delta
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


# =============================================================================
# Virtual Hooks Overridden by Each Progressive Level (`level_01..05.gd`)
# =============================================================================

func _level_configure() -> void:
	pass


func _level_build() -> void:
	pass


func _level_step(_delta: float) -> void:
	pass


func _level_on_volatile_blast(_origin: Vector3, _hits: int) -> void:
	pass


func _level_status_line() -> String:
	return "Status       : %s" % ("LEVEL CLEARED!" if level_complete else "TRIAL IN PROGRESS")


func _level_get_objectives() -> Array[Dictionary]:
	return []


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 20.0,
		"required_capabilities": []
	}
