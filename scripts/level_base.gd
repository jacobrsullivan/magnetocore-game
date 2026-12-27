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
var status_panel: PanelContainer
var status_panel_style: StyleBoxFlat
var status_title_lbl: Label
var status_badge_lbl: Label
var status_meta_lbl: Label
var status_nav_lbl: Label
var coach_panel: PanelContainer
var coach_panel_style: StyleBoxFlat
var coach_step_lbl: Label
var coach_title_lbl: Label
var coach_hint_lbl: Label
var coach_keys_box: HFlowContainer
var coach_prog_bar: ProgressBar
var coach_prog_fill_style: StyleBoxFlat
var coach_prog_lbl: Label
var toast_panel: PanelContainer
var toast_panel_style: StyleBoxFlat
var toast_label: Label
var minimal_hint_lbl: Label
var waypoint_beacon: Node3D
var cam_kick_offset: Vector3 = Vector3.ZERO
var _hud_accum: float = 0.10

var is_headless: bool = false
var ui_collapsed: bool = false
var hud_mode: int = 0 # 0 = Clean Player HUD (default), 1 = Pro Telemetry, 2 = Minimal Cinematic
var toast_timer: float = 0.0
var _last_ctrl_snapshot: Dictionary = {}
var unlocked_controls: Dictionary = {
	"drive": true,
	"polarity": true,
	"pulse": true,
	"spin": true,
	"stealth": true,
	"ac": true,
	"tilt": true,
	"workshop": true
}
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
var _web_js_window: Variant = null

const ONBOARDING_ZONE_ANALYTICS := {
	"l0_z1_scale": {"zone_index": "1", "zone_name": "Zone 1: Snap & Mass Scale"},
	"l0_z2_railgun": {"zone_index": "2", "zone_name": "Zone 2: Polarity Railgun Arcade"},
	"l0_z3_whip": {"zone_index": "3", "zone_name": "Zone 3: Centrifugal Whip Bowling"},
	"l0_z4_stealth": {"zone_index": "4", "zone_name": "Zone 4: Ghost Mode Stealth Hall"},
	"l0_z5a_feather": {"zone_index": "5A", "zone_name": "Zone 5A: Copper Eddy Feather-Drop"},
	"l0_z5b_ac": {"zone_index": "5B", "zone_name": "Zone 5B: AC Resonance Turbine"},
	"l0_z6_graduate": {"zone_index": "6", "zone_name": "Zone 6: Overhead Hoist & Graduation"}
}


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

	_emit_web_analytics("level_start", {
		"level_id": level_id,
		"level_title": level_title,
		"level_tier": level_tier
	})
	_notify_web_first_frame_ready()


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
	MagnetoVFX.configure_tactical_environment(self, is_headless)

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
	waypoint_beacon = vfx.create_waypoint_beacon()
	add_child(waypoint_beacon)


func _setup_hud() -> void:
	hud_canvas = CanvasLayer.new()
	hud_canvas.name = "LevelHUD"
	add_child(hud_canvas)

	# 1. Pro Telemetry Labels (visible only in hud_mode == 1 via [H])
	hud_label = Label.new()
	hud_label.position = Vector2(16, 12)
	hud_label.visible = false
	hud_label.add_theme_font_size_override("font_size", 15)
	hud_label.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	hud_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	hud_label.add_theme_constant_override("outline_size", 3)
	hud_canvas.add_child(hud_label)

	event_label = Label.new()
	event_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	event_label.position = Vector2(16, -180)
	event_label.visible = false
	event_label.add_theme_font_size_override("font_size", 14)
	event_label.add_theme_color_override("font_color", Color(0.55, 0.95, 0.80))
	event_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	event_label.add_theme_constant_override("outline_size", 3)
	hud_canvas.add_child(event_label)

	# 2. Clean Player HUD — Compact Top-Left Magnetic Status Card (fixed compact width, never blocks center!)
	status_panel = PanelContainer.new()
	status_panel.name = "CleanStatusCard"
	status_panel.position = Vector2(16, 14)
	status_panel.custom_minimum_size = Vector2(348, 0)
	status_panel_style = StyleBoxFlat.new()
	status_panel_style.bg_color = Color(0.04, 0.08, 0.14, 0.88)
	status_panel_style.border_color = Color(0.16, 0.88, 1.0, 0.92)
	status_panel_style.set_border_width_all(2)
	status_panel_style.set_corner_radius_all(10)
	status_panel_style.content_margin_left = 14
	status_panel_style.content_margin_right = 14
	status_panel_style.content_margin_top = 10
	status_panel_style.content_margin_bottom = 10
	status_panel.add_theme_stylebox_override("panel", status_panel_style)

	var status_vbox := VBoxContainer.new()
	status_vbox.add_theme_constant_override("separation", 4)
	status_title_lbl = Label.new()
	status_title_lbl.add_theme_font_size_override("font_size", 15)
	status_title_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	status_vbox.add_child(status_title_lbl)

	status_badge_lbl = Label.new()
	status_badge_lbl.add_theme_font_size_override("font_size", 15)
	status_badge_lbl.add_theme_color_override("font_color", Color(0.18, 0.92, 1.0))
	status_vbox.add_child(status_badge_lbl)

	status_meta_lbl = Label.new()
	status_meta_lbl.add_theme_font_size_override("font_size", 13)
	status_meta_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.95))
	status_vbox.add_child(status_meta_lbl)

	status_nav_lbl = Label.new()
	status_nav_lbl.add_theme_font_size_override("font_size", 12)
	status_nav_lbl.add_theme_color_override("font_color", Color(0.52, 0.66, 0.80))
	status_vbox.add_child(status_nav_lbl)

	status_panel.add_child(status_vbox)
	hud_canvas.add_child(status_panel)

	# 3. Clean Player HUD — Compact Top-Right Goal & Live Keycap Coach Card (fixed 412 px width!)
	coach_panel = PanelContainer.new()
	coach_panel.name = "GoalCoachCard"
	coach_panel.anchor_left = 1.0
	coach_panel.anchor_right = 1.0
	coach_panel.anchor_top = 0.0
	coach_panel.anchor_bottom = 0.0
	coach_panel.offset_left = -428.0
	coach_panel.offset_right = -16.0
	coach_panel.offset_top = 14.0
	coach_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	coach_panel.custom_minimum_size = Vector2(412, 0)

	coach_panel_style = StyleBoxFlat.new()
	coach_panel_style.bg_color = Color(0.04, 0.08, 0.14, 0.90)
	coach_panel_style.border_color = Color(0.22, 0.94, 0.66, 0.92)
	coach_panel_style.set_border_width_all(2)
	coach_panel_style.set_corner_radius_all(10)
	coach_panel_style.content_margin_left = 15
	coach_panel_style.content_margin_right = 15
	coach_panel_style.content_margin_top = 11
	coach_panel_style.content_margin_bottom = 12
	coach_panel.add_theme_stylebox_override("panel", coach_panel_style)

	var coach_vbox := VBoxContainer.new()
	coach_vbox.add_theme_constant_override("separation", 6)

	coach_step_lbl = Label.new()
	coach_step_lbl.add_theme_font_size_override("font_size", 12)
	coach_step_lbl.add_theme_color_override("font_color", Color(0.28, 0.96, 0.70))
	coach_vbox.add_child(coach_step_lbl)

	coach_title_lbl = Label.new()
	coach_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coach_title_lbl.custom_minimum_size = Vector2(380, 0)
	coach_title_lbl.add_theme_font_size_override("font_size", 17)
	coach_title_lbl.add_theme_color_override("font_color", Color(0.97, 0.99, 1.0))
	coach_vbox.add_child(coach_title_lbl)

	coach_hint_lbl = Label.new()
	coach_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coach_hint_lbl.custom_minimum_size = Vector2(380, 0)
	coach_hint_lbl.add_theme_font_size_override("font_size", 13)
	coach_hint_lbl.add_theme_color_override("font_color", Color(0.73, 0.87, 0.98))
	coach_vbox.add_child(coach_hint_lbl)

	coach_keys_box = HFlowContainer.new()
	coach_keys_box.custom_minimum_size = Vector2(380, 0)
	coach_keys_box.add_theme_constant_override("h_separation", 6)
	coach_keys_box.add_theme_constant_override("v_separation", 6)
	coach_vbox.add_child(coach_keys_box)

	var prog_vbox := VBoxContainer.new()
	prog_vbox.add_theme_constant_override("separation", 3)
	coach_prog_bar = ProgressBar.new()
	coach_prog_bar.min_value = 0.0
	coach_prog_bar.max_value = 1.0
	coach_prog_bar.value = 0.0
	coach_prog_bar.show_percentage = false
	coach_prog_bar.custom_minimum_size = Vector2(380, 9)
	var prog_bg := StyleBoxFlat.new()
	prog_bg.bg_color = Color(0.10, 0.16, 0.24, 0.95)
	prog_bg.set_corner_radius_all(4)
	coach_prog_bar.add_theme_stylebox_override("background", prog_bg)
	coach_prog_fill_style = StyleBoxFlat.new()
	coach_prog_fill_style.bg_color = Color(0.22, 0.94, 0.64, 0.96)
	coach_prog_fill_style.set_corner_radius_all(4)
	coach_prog_bar.add_theme_stylebox_override("fill", coach_prog_fill_style)
	prog_vbox.add_child(coach_prog_bar)

	coach_prog_lbl = Label.new()
	coach_prog_lbl.add_theme_font_size_override("font_size", 12)
	coach_prog_lbl.add_theme_color_override("font_color", Color(0.62, 0.94, 0.78))
	prog_vbox.add_child(coach_prog_lbl)
	coach_vbox.add_child(prog_vbox)

	coach_panel.add_child(coach_vbox)
	hud_canvas.add_child(coach_panel)

	# 4. Celebratory Milestone / Power-Unlock Toast Pill (bottom-center, zero overlap on narrow windows!)
	toast_panel = PanelContainer.new()
	toast_panel.name = "UnlockToast"
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 1.0
	toast_panel.anchor_bottom = 1.0
	toast_panel.offset_left = -210.0
	toast_panel.offset_right = 210.0
	toast_panel.offset_top = -58.0
	toast_panel.offset_bottom = -16.0
	toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_panel.visible = false
	toast_panel_style = StyleBoxFlat.new()
	toast_panel_style.bg_color = Color(0.05, 0.14, 0.18, 0.95)
	toast_panel_style.border_color = Color(0.28, 0.98, 0.68, 0.98)
	toast_panel_style.set_border_width_all(2)
	toast_panel_style.set_corner_radius_all(18)
	toast_panel_style.content_margin_left = 18
	toast_panel_style.content_margin_right = 18
	toast_panel_style.content_margin_top = 8
	toast_panel_style.content_margin_bottom = 8
	toast_panel.add_theme_stylebox_override("panel", toast_panel_style)
	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 15)
	toast_label.add_theme_color_override("font_color", Color(0.95, 1.0, 0.97))
	toast_panel.add_child(toast_label)
	hud_canvas.add_child(toast_panel)

	# 5. Minimal / Cinematic Corner Whisper (hud_mode == 2)
	minimal_hint_lbl = Label.new()
	minimal_hint_lbl.position = Vector2(16, 12)
	minimal_hint_lbl.visible = false
	minimal_hint_lbl.add_theme_font_size_override("font_size", 13)
	minimal_hint_lbl.add_theme_color_override("font_color", Color(0.70, 0.82, 0.94, 0.82))
	minimal_hint_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	minimal_hint_lbl.add_theme_constant_override("outline_size", 2)
	hud_canvas.add_child(minimal_hint_lbl)

	# 6. Centered Victory / Level Clear Modal Banner
	banner_panel = PanelContainer.new()
	banner_panel.anchor_left = 0.5
	banner_panel.anchor_right = 0.5
	banner_panel.anchor_top = 0.5
	banner_panel.anchor_bottom = 0.5
	banner_panel.offset_left = -370.0
	banner_panel.offset_right = 370.0
	banner_panel.offset_top = -92.0
	banner_panel.offset_bottom = 92.0
	banner_panel.custom_minimum_size = Vector2(740, 174)
	banner_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.10, 0.16, 0.95)
	style.border_color = Color(0.22, 0.95, 0.62, 0.96)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(20)
	banner_panel.add_theme_stylebox_override("panel", style)
	banner_label = Label.new()
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.add_theme_font_size_override("font_size", 19)
	banner_label.add_theme_color_override("font_color", Color(0.94, 1.0, 0.96))
	banner_panel.add_child(banner_label)
	hud_canvas.add_child(banner_panel)


func show_toast(msg: String, accent: Color = Color(0.25, 0.96, 0.66), duration_s: float = 2.8) -> void:
	toast_timer = duration_s
	if toast_panel != null and toast_label != null and not is_headless:
		toast_label.text = msg
		toast_panel_style.border_color = accent
		toast_label.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.55))
		toast_panel.visible = true


func unlock_control(ctrl_key: String, toast_msg: String = "") -> void:
	var was_unlocked := bool(unlocked_controls.get(ctrl_key, true))
	unlocked_controls[ctrl_key] = true
	if not was_unlocked and toast_msg != "":
		show_toast(toast_msg, Color(1.0, 0.84, 0.26), 3.0)
		if audio != null:
			audio.play_mine_disarmed()


func unlock_all_controls(toast_msg: String = "") -> void:
	for k: String in unlocked_controls.keys():
		unlocked_controls[k] = true
	if toast_msg != "":
		show_toast(toast_msg, Color(0.25, 0.94, 1.0), 2.4)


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
	mi.material_override = vfx.get_arena_material(col, emission)
	sb.add_child(mi)
	add_child(sb)
	return sb


func _attach_anti_vault_cap(
	sb: StaticBody3D,
	body_height_y: float,
	span_x: float = 16.0,
	cap_height: float = 6.0
) -> CollisionShape3D:
	if sb == null:
		return null
	if sb.physics_material_override == null:
		var pmat := PhysicsMaterial.new()
		pmat.friction = 0.0
		pmat.bounce = 0.0
		sb.physics_material_override = pmat
	var cap_cs := CollisionShape3D.new()
	cap_cs.name = "AntiVaultShield"
	var cap_box := BoxShape3D.new()
	cap_box.size = Vector3(span_x, cap_height, 0.42)
	cap_cs.shape = cap_box
	cap_cs.position = Vector3(0.0, body_height_y * 0.5 + cap_height * 0.5, 0.0)
	sb.add_child(cap_cs)
	return cap_cs


func _spawn_blast_door(
	node_name: String,
	pos: Vector3,
	width_x: float,
	height_y: float,
	col: Color
) -> int:
	var sb := _spawn_static_box(
		node_name, pos, Vector3(width_x, height_y, 0.34),
		Vector3.ZERO, col, col * 0.9, 0.0
	)
	var strip_mi: MeshInstance3D = vfx.decorate_blast_door(sb, width_x, height_y, col)
	var shield_cs := _attach_anti_vault_cap(sb, height_y, width_x + 12.0, 6.0)
	var idx := blast_doors.size()
	blast_doors.append({
		"body": sb,
		"shield": shield_cs,
		"strip": strip_mi,
		"base_y": pos.y,
		"height_y": height_y,
		"open": false
	})
	return idx


func _set_door_open(door_idx: int, is_open_val: bool) -> void:
	if door_idx >= 0 and door_idx < blast_doors.size():
		var entry := blast_doors[door_idx] as Dictionary
		var was_open := bool(entry.get("open", false))
		entry["open"] = is_open_val
		var shield_cs := entry.get("shield") as CollisionShape3D
		if shield_cs != null:
			shield_cs.disabled = is_open_val
		if is_open_val and not was_open:
			var strip_mi := entry.get("strip") as MeshInstance3D
			if strip_mi != null and strip_mi.material_override is StandardMaterial3D:
				var smat := strip_mi.material_override as StandardMaterial3D
				var open_col := Color(0.16, 0.98, 0.58)
				smat.albedo_color = open_col
				smat.emission = open_col
			var sb := entry.get("body") as StaticBody3D
			if sb != null and vfx != null:
				vfx.spawn_pulse_shockwave(sb.global_position, Color(0.18, 0.98, 0.62), 6.2, 0.44)
			trigger_camera_kick(0.025)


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
	vfx.decorate_standalone_emitter(sb, Vector3.ZERO, col)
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
	var is_mine := node_name.to_lower().contains("mine")
	var mi: MeshInstance3D = vfx.create_sensor_ring(node_name, pos, outer_r, col, is_mine)
	add_child(mi)
	return mi


func _set_sensor_ring_disarmed(ring: MeshInstance3D) -> void:
	if ring == null:
		return
	if ring.material_override is ShaderMaterial:
		var sm := ring.material_override as ShaderMaterial
		sm.set_shader_parameter("is_mine_sensor", 0.0)
		sm.set_shader_parameter("ring_color", Vector3(0.18, 0.96, 0.56))
	else:
		ring.material_override = _make_mat(Color(0.16, 0.95, 0.48, 0.34), 0.2, 0.5, Color(0.12, 0.88, 0.44), true)


func trigger_camera_kick(mag_m: float = 0.028) -> void:
	if is_headless or ai_autonomous_mode:
		return
	var clamped := clampf(mag_m, 0.005, 0.04)
	var ang := float(step_count % 17) * 1.13
	cam_kick_offset = Vector3(cos(ang) * clamped, clamped * 0.55, sin(ang) * clamped)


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


func _notify_web_first_frame_ready() -> void:
	if not OS.has_feature("web") or is_headless:
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if _web_js_window == null:
		_web_js_window = JavaScriptBridge.get_interface("window")
	if _web_js_window != null:
		_web_js_window.magnetoNotifyFirstFrameReady(level_id)


func _emit_web_analytics(event_name: String, payload: Dictionary) -> void:
	if not OS.has_feature("web") or is_headless or ai_autonomous_mode:
		return
	if _web_js_window == null:
		_web_js_window = JavaScriptBridge.get_interface("window")
	if _web_js_window != null:
		_web_js_window.magnetoTrack(event_name, JSON.stringify(payload))


func _award(key: String, pts: int) -> void:
	if not awarded_flags.has(key):
		awarded_flags[key] = pts
		salvage_credits += pts
		if key != "level_clear_bonus":
			if ONBOARDING_ZONE_ANALYTICS.has(key):
				var zmeta: Dictionary = ONBOARDING_ZONE_ANALYTICS[key]
				_emit_web_analytics("onboarding_zone_clear", {
					"level_id": level_id,
					"level_title": level_title,
					"zone_index": String(zmeta["zone_index"]),
					"zone_name": String(zmeta["zone_name"]),
					"credits": pts,
					"elapsed_s": snappedf(elapsed_time, 0.1)
				})
			else:
				_emit_web_analytics("objective_clear", {
					"level_id": level_id,
					"level_title": level_title,
					"zone_name": key,
					"credits": pts,
					"elapsed_s": snappedf(elapsed_time, 0.1)
				})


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
			trigger_camera_kick(0.036)
			_log_event("BLAST  %-16s detonated (%d hit)!" % [body.name, hits])
		else:
			if break_impulse >= 3.0:
				trigger_camera_kick(0.022)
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
				if not bool(unlocked_controls.get("polarity", true)):
					return
				field.polarity = -field.polarity
				if audio != null:
					audio.play_polarity_flip(field.polarity)
				_log_event("INPUT  Polarity -> %+d" % field.polarity)
			KEY_E:
				if not bool(unlocked_controls.get("pulse", true)):
					return
				field.trigger_pulse()
				if audio != null:
					audio.play_pulse()
				if vfx != null:
					vfx.spawn_spark_burst(core.global_position, Color(1.0, 0.85, 0.25), 24, 1.5)
				trigger_camera_kick(0.024)
			KEY_1:
				if bool(unlocked_controls.get("ac", true)) or bool(unlocked_controls.get("pulse", true)):
					field.set_mode(0)
			KEY_2:
				if not bool(unlocked_controls.get("pulse", true)):
					return
				field.trigger_pulse()
			KEY_3, KEY_TAB:
				if not bool(unlocked_controls.get("ac", true)):
					return
				field.set_mode(2)
				field.set_ac_freq(6.0)
				_log_event("INPUT  Switched to AC Mode (6.0 Hz)")
			KEY_T:
				field.com_trim_assist = 0.0 if field.com_trim_assist > 0.0 else (workshop.get_trim_assist() if workshop != null else 0.74)
			KEY_V:
				field.debug_draw_enabled = not field.debug_draw_enabled
			KEY_U:
				if (bool(unlocked_controls.get("workshop", true)) or level_complete) and workshop != null:
					workshop.toggle_open()
			KEY_G, KEY_F7:
				if level_select != null:
					level_select.toggle_open()
			KEY_H:
				hud_mode = (hud_mode + 1) % 3
				ui_collapsed = (hud_mode == 2)
			KEY_F8:
				unlock_all_controls("All Controls Unlocked!")
			KEY_F9:
				if vfx != null:
					var q_lbl: String = vfx.cycle_quality_tier()
					show_toast("Visual Quality: %s" % q_lbl, Color(0.24, 0.92, 1.0), 2.2)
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
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
		if toast_timer <= 0.0 and toast_panel != null:
			toast_panel.visible = false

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
	if ai_autonomous_mode:
		_update_camera(delta)


func _process(delta: float) -> void:
	if is_headless or core == null or field == null:
		return
	if vfx != null:
		vfx.update_vfx(core, field)
	if not ai_autonomous_mode:
		_update_camera(delta)
	_hud_accum += delta
	if ai_autonomous_mode or _hud_accum >= 0.05:
		_hud_accum = 0.0
		_update_hud()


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
		unlock_all_controls()
		if audio != null:
			audio.play_extraction_complete()
		_award("level_clear_bonus", 1000 if level_tier == 0 else (500 + level_tier * 150))
		if not run_credits_banked and workshop != null:
			run_credits_banked = true
			workshop.deposit_credits(salvage_credits, true)
		_emit_web_analytics("level_complete", {
			"level_id": level_id,
			"level_title": level_title,
			"level_tier": level_tier,
			"elapsed_s": snappedf(elapsed_time, 0.1),
			"salvage_cr": salvage_credits,
			"peak_mass_kg": snappedf(peak_assembly_mass, 0.1),
			"mine_detonations": mine_detonations,
			"ai_persona": ai_autopilot_personas[ai_autopilot_idx] if ai_autopilot_idx > 0 else "human"
		})
		_log_event("CLEARED %s (+%d CR)!" % [level_title, salvage_credits])
		if banner_panel != null and banner_label != null and not is_headless and not ai_autonomous_mode:
			var nxt: String = String(level_select.next_level_path_for(level_id)) if level_select != null else ""
			var nxt_hint := "Press [Enter / N] to Launch Next Mission" if nxt != "" else "CAMPAIGN MASTERED! Press [G] for Level Select"
			banner_label.text = "\n".join([
				"MISSION COMPLETE  •  %s" % level_title.to_upper(),
				"Clear Time: %.1f s   •   Peak Clump: %.1f kg   •   Salvage Banked: +%d CR" % [
					elapsed_time, peak_assembly_mass, salvage_credits
				],
				"%s   |   [U] Upgrade Core   |   [R] Replay" % nxt_hint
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
	_last_ctrl_snapshot.clear()
	_handle_camera_orbit_keys(delta)
	if bool(unlocked_controls.get("drive", true)):
		var move := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): move.z -= 1.0
		if Input.is_key_pressed(KEY_S): move.z += 1.0
		if Input.is_key_pressed(KEY_A): move.x -= 1.0
		if Input.is_key_pressed(KEY_D): move.x += 1.0
		if move.length_squared() > 0.0:
			move = move.rotated(Vector3.UP, cam_yaw).normalized()
			_apply_drive_with_traction(move, max_mass_drive_scale)

	if bool(unlocked_controls.get("spin", true)):
		var spin_mass_scale := clampf(float(field.get_assembly_mass()) / 24.0, 1.0, 1.85)
		if Input.is_key_pressed(KEY_J):
			spin_input_window = 1.80
			if core.angular_velocity.y < 5.6:
				core.apply_torque(Vector3(0.0, spin_torque * core.mass * spin_mass_scale, 0.0))
		if Input.is_key_pressed(KEY_L):
			spin_input_window = 1.80
			if core.angular_velocity.y > -5.6:
				core.apply_torque(Vector3(0.0, -spin_torque * core.mass * spin_mass_scale, 0.0))

	if bool(unlocked_controls.get("tilt", true)):
		var tilt_rate := 1.9 * delta
		if Input.is_key_pressed(KEY_UP):    tilt_pitch = clampf(tilt_pitch - tilt_rate, -1.2, 1.2)
		if Input.is_key_pressed(KEY_DOWN):  tilt_pitch = clampf(tilt_pitch + tilt_rate, -1.2, 1.2)
		if Input.is_key_pressed(KEY_LEFT):  tilt_roll  = clampf(tilt_roll + tilt_rate, -1.2, 1.2)
		if Input.is_key_pressed(KEY_RIGHT): tilt_roll  = clampf(tilt_roll - tilt_rate, -1.2, 1.2)

	if bool(unlocked_controls.get("stealth", true)):
		field.field_enabled = not Input.is_key_pressed(KEY_SPACE)
	else:
		field.field_enabled = true


func _update_camera(delta: float) -> void:
	var blended := Vector3(
		lerpf(core.global_position.x, 0.0, 0.18),
		core.global_position.y,
		core.global_position.z
	)
	cam_focus_pos = cam_focus_pos.lerp(blended, 7.5 * delta)
	cam_kick_offset = cam_kick_offset.move_toward(Vector3.ZERO, 0.24 * delta)
	var pitch_rad := deg_to_rad(cam_pitch_deg)
	var horiz := cos(pitch_rad) * cam_dist
	var vert := sin(pitch_rad) * cam_dist
	var offset := Vector3(sin(cam_yaw) * horiz, vert, cos(cam_yaw) * horiz)
	cam.global_position = cam.global_position.lerp(cam_focus_pos + offset, 7.2 * delta) + cam_kick_offset
	cam.look_at(cam_focus_pos, Vector3.UP)


func _update_hud() -> void:
	var mode_names := ["DC", "PULSE (3x)", "AC (%.1f Hz)" % field.get_ac_freq()]
	var m_idx := clampi(field.get_mode(), 0, 2)
	var banked_val: int = workshop.get_banked_credits() if workshop != null else 0

	var tier_tag := "ONBOARDING" if level_tier == 0 else ("Tier %d/5" % level_tier)
	var title_str := "%s (%s)" % [level_title, tier_tag]
	if ai_autopilot_idx > 0 and live_ai_agent != null:
		title_str += " • AI: %s" % ai_autopilot_personas[ai_autopilot_idx].to_upper()
	elif ai_autonomous_mode:
		title_str += " • BOT UAT"

	var show_clean := (hud_mode == 0)
	var show_pro := (hud_mode == 1)
	var show_min := (hud_mode == 2)
	if status_panel != null:
		status_panel.visible = show_clean
	if coach_panel != null:
		coach_panel.visible = show_clean and not level_complete
	if hud_label != null:
		hud_label.visible = show_pro
	if event_label != null:
		event_label.visible = show_pro
	if minimal_hint_lbl != null:
		minimal_hint_lbl.visible = show_min

	if show_min:
		minimal_hint_lbl.text = "%s   •   [G] Levels   [H] Show HUD" % level_title
		return

	if show_clean:
		_update_clean_player_hud(title_str, banked_val)
		return

	# Pro Telemetry Mode (hud_mode == 1)
	var lines := PackedStringArray([
		"=== MAGNETOCORE PRO TELEMETRY | %s ===" % title_str,
		"Capabilities : %s | Time: %.1f s | Run: %d CR (Bank: %d CR) | [G] Level Select [U] Workshop [H] HUD Mode" % [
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
	lines.append("Controls: [WASD] Drive [Arrows] Tilt [J/L] Spin [Q] Flip [E] Pulse [Space] Stealth [3] AC [G] Levels [F6] Bot UAT [H] HUD Mode")
	hud_label.text = "\n".join(lines)
	event_label.text = "--- LIVE CAPABILITY & BOT UAT TELEMETRY ---\n" + "\n".join(recent_events)


func _update_clean_player_hud(title_str: String, banked_val: int) -> void:
	var badge_text := "[ON] MAGNET  •  BLUE ATTRACT (+)"
	var badge_col := Color(0.18, 0.90, 1.0)
	if not field.field_enabled:
		badge_text = "[OFF] GHOST STEALTH  •  MAGNET DARK"
		badge_col = Color(0.55, 0.74, 0.92)
	elif field.get_mode() == 1:
		var p_word := "REPEL BLAST (-)" if field.polarity < 0 else "ATTRACT SURGE (+)"
		badge_text = "[3x] PULSE BOOST  •  %s" % p_word
		badge_col = Color(1.0, 0.84, 0.24)
	elif field.get_mode() == 2:
		badge_text = "[AC] RESONANCE WAVE  •  %.0f Hz" % field.get_ac_freq()
		badge_col = Color(0.82, 0.42, 1.0)
	elif field.polarity < 0:
		badge_text = "[ON] MAGNET  •  RED REPEL (-)"
		badge_col = Color(1.0, 0.28, 0.54)

	status_panel_style.border_color = Color(badge_col.r, badge_col.g, badge_col.b, 0.92)
	status_title_lbl.text = title_str
	status_badge_lbl.text = badge_text
	status_badge_lbl.add_theme_color_override("font_color", badge_col)

	var total_cr := banked_val if run_credits_banked else (banked_val + salvage_credits)
	status_meta_lbl.text = "Attached: %d pcs (%.0f kg)   •   Salvage: %d CR" % [
		field.get_latched_count(), field.get_assembly_mass(), total_cr
	]
	var nav_items := PackedStringArray(["[G] Levels", "[R] Retry", "[H] HUD"])
	if bool(unlocked_controls.get("workshop", true)):
		nav_items.append("[U] Upgrades")
	nav_items.append("[F6] Watch AI")
	status_nav_lbl.text = "   ".join(nav_items)

	if level_complete or coach_panel == null:
		return

	var card := _level_get_coach_card()
	if card.is_empty():
		card = _build_default_coach_card()

	coach_step_lbl.text = String(card.get("step", "CURRENT GOAL"))
	coach_title_lbl.text = String(card.get("title", "Reach the glowing Extraction Ring"))
	coach_hint_lbl.text = String(card.get("hint", "Follow the floating emerald beacon."))

	var accent: Color = card.get("accent", Color(0.24, 0.94, 0.66))
	coach_panel_style.border_color = Color(accent.r, accent.g, accent.b, 0.92)
	coach_step_lbl.add_theme_color_override("font_color", accent)
	coach_prog_fill_style.bg_color = accent
	coach_prog_bar.value = clampf(float(card.get("progress", 0.0)), 0.0, 1.0)
	coach_prog_lbl.text = String(card.get("progress_text", ""))

	var key_specs: Array = card.get("keys", [])
	_rebuild_keycap_chips(key_specs)


func _is_control_tag_pressed(tag: String) -> bool:
	var drv: Vector2 = _last_ctrl_snapshot.get("drive_xz", Vector2.ZERO)
	match tag:
		"drive":
			return (
				Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A)
				or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D)
				or drv.length() > 0.15
			)
		"polarity":
			return Input.is_key_pressed(KEY_Q) or field.polarity < 0
		"pulse":
			return Input.is_key_pressed(KEY_E) or field.get_mode() == 1
		"spin":
			return (
				Input.is_key_pressed(KEY_J) or Input.is_key_pressed(KEY_L)
				or absf(float(_last_ctrl_snapshot.get("spin_yaw", 0.0))) > 0.1
			)
		"stealth":
			return Input.is_key_pressed(KEY_SPACE) or (not field.field_enabled)
		"ac":
			return Input.is_key_pressed(KEY_3) or Input.is_key_pressed(KEY_TAB) or field.get_mode() == 2
		"tilt":
			var tt: Vector2 = _last_ctrl_snapshot.get("tilt_target", Vector2.ZERO)
			return (
				Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_DOWN)
				or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)
				or Vector2(tilt_pitch, tilt_roll).length() > 0.28 or tt.length() > 0.25
			)
		"camera":
			return (
				Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_X)
				or Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_F)
			)
	return false


func _rebuild_keycap_chips(specs: Array) -> void:
	if coach_keys_box == null:
		return
	while coach_keys_box.get_child_count() > specs.size():
		var extra := coach_keys_box.get_child(coach_keys_box.get_child_count() - 1)
		coach_keys_box.remove_child(extra)
		extra.queue_free()
	while coach_keys_box.get_child_count() < specs.size():
		var chip := PanelContainer.new()
		var c_style := StyleBoxFlat.new()
		c_style.set_border_width_all(1)
		c_style.set_corner_radius_all(6)
		c_style.content_margin_left = 8
		c_style.content_margin_right = 8
		c_style.content_margin_top = 4
		c_style.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", c_style)
		var c_lbl := Label.new()
		c_lbl.add_theme_font_size_override("font_size", 12)
		chip.add_child(c_lbl)
		coach_keys_box.add_child(chip)

	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		var chip_node := coach_keys_box.get_child(i) as PanelContainer
		var chip_style := chip_node.get_theme_stylebox("panel") as StyleBoxFlat
		var chip_lbl := chip_node.get_child(0) as Label
		var is_lit := _is_control_tag_pressed(String(spec.get("tag", "")))
		if is_lit:
			chip_style.bg_color = Color(0.10, 0.42, 0.30, 0.98)
			chip_style.border_color = Color(0.32, 1.0, 0.68, 1.0)
			chip_lbl.add_theme_color_override("font_color", Color(0.95, 1.0, 0.96))
		else:
			chip_style.bg_color = Color(0.09, 0.14, 0.22, 0.95)
			chip_style.border_color = Color(0.34, 0.56, 0.80, 0.85)
			chip_lbl.add_theme_color_override("font_color", Color(0.84, 0.93, 1.0))
		chip_lbl.text = "%s %s" % [String(spec.get("key", "")), String(spec.get("label", ""))]


func _build_default_coach_card() -> Dictionary:
	var objs := _level_get_objectives()
	var total := maxi(1, objs.size())
	var done_cnt := 0
	var active_obj: Dictionary = {}
	for o: Dictionary in objs:
		if bool(o.get("completed", false)):
			done_cnt += 1
		elif active_obj.is_empty():
			active_obj = o

	if active_obj.is_empty():
		return {
			"step": "MISSION COMPLETE",
			"title": "All goals cleared!",
			"hint": "Press [Enter] for the next level or [U] to upgrade your Core.",
			"keys": [],
			"progress": 1.0,
			"progress_text": "%d / %d Goals Completed" % [total, total]
		}

	var verb := String(active_obj.get("verb", "navigate"))
	var raw_lbl := String(active_obj.get("label", "Advance to the next zone"))
	# Strip leading numbering like "1. " for cleaner presentation
	if raw_lbl.length() > 3 and raw_lbl[1] == "." and raw_lbl[2] == " ":
		raw_lbl = raw_lbl.substr(3)

	var hint := "Follow the glowing emerald waypoint beacon."
	var keys: Array = [{"key": "[WASD]", "label": "Roll", "tag": "drive"}]
	var prog := float(done_cnt) / float(total)
	var prog_txt := "Goal %d of %d" % [mini(done_cnt + 1, total), total]

	match verb:
		"ballast_plate":
			var req_m := float(active_obj.get("required_mass_kg", 30.0))
			hint = "Roll over steel discs to snap them on, then park on the glowing scale ring."
			prog = clampf((field.get_assembly_mass() - 20.0) / maxf(1.0, req_m - 20.0), 0.0, 1.0)
			prog_txt = "Magnetic Scale: %.1f / %.1f kg" % [field.get_assembly_mass(), req_m]
		"railgun":
			hint = "Snap red/blue Rail-Darts in Attract (+), aim at target, then press [Q] + [E] to fire!"
			keys.append({"key": "[Q]", "label": "Repel", "tag": "polarity"})
			keys.append({"key": "[E]", "label": "3x Shot", "tag": "pulse"})
		"caged_aniso":
			hint = "Park by the cage and hold [Arrow Keys] to tilt your magnetic beam across the gap."
			keys.append({"key": "[ARROWS]", "label": "Tilt Beam", "tag": "tilt"})
		"whip":
			hint = "Snap grey steel plates, hold [J] or [L] to spin fast, then tap [Space] to sling them!"
			keys.append({"key": "[J / L]", "label": "Spin Up", "tag": "spin"})
			keys.append({"key": "[SPACE]", "label": "Release", "tag": "stealth"})
			prog = clampf(absf(core.angular_velocity.y) / 3.4, 0.0, 1.0)
			prog_txt = "Whip Spin Speed: %3.0f%%" % (prog * 100.0)
		"shed_duct", "stealth_mine":
			hint = "Hold [Space] to turn off your magnet and glide past sensors & mines undetected."
			keys.append({"key": "[Hold SPACE]", "label": "Ghost Mode", "tag": "stealth"})
		"ac_lock":
			hint = "Move near the violet turbines and press [3] (or [Tab]) for 6 Hz AC Resonance Waves."
			keys.append({"key": "[3 / Tab]", "label": "AC Wave", "tag": "ac"})
		"eddy_shaft", "eddy_cool":
			hint = "Keep your magnet ON near copper coils to induce smooth magnetic eddy braking & cooling."
			if verb == "eddy_cool":
				prog = clampf((100.0 - seed_instability) / 68.0, 0.0, 1.0)
				prog_txt = "Seed Temperature: %.0f%% (Target <= 32%%)" % seed_instability
		"hoist_climb":
			hint = "Hold [Up Arrow] on the glass ramp to lock onto the overhead magnetic hoist rings!"
			keys.append({"key": "[ARROWS]", "label": "Tilt Hoist", "tag": "tilt"})

	if mine_detonations >= 2:
		hint = "Mine detected your active magnet! Hold [SPACE] to go dark and disarm it safely."

	return {
		"step": "GOAL %d OF %d" % [mini(done_cnt + 1, total), total],
		"title": raw_lbl,
		"hint": hint,
		"keys": keys,
		"progress": prog,
		"progress_text": prog_txt
	}


func _cycle_live_ai_autopilot() -> void:
	ai_autopilot_idx = (ai_autopilot_idx + 1) % ai_autopilot_personas.size()
	var p_name: String = ai_autopilot_personas[ai_autopilot_idx]
	_emit_web_analytics("ai_autopilot_toggle", {
		"level_id": level_id,
		"level_title": level_title,
		"ai_persona": p_name if p_name != "" else "off"
	})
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
	_last_ctrl_snapshot = ctrl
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


func _level_get_coach_card() -> Dictionary:
	return {}


func _level_get_uat_manifest() -> Dictionary:
	return {
		"level_id": level_id,
		"tier": level_tier,
		"title": level_title,
		"par_seconds": 20.0,
		"required_capabilities": []
	}
