# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Progressive Single-Object User Orientation & UAT Suite for MagnetoCore: Breach & Salvage.
##
## Isolates ONE object type / capability per step in a distraction-free test bay so a human
## tester can discover, feel, and verify each physical interaction individually:
##   Step 1: Core Sphere Only      — Checker-pattern roll (WASD), spin (J/L), gimbal tilt (Arrows) & 3D Camera (Z/X, C/F)
##   Step 2: FerroArmor Only       — Ferromagnetic attraction, compound latching & polarity-invariant hold
##   Step 3: RailDart Only         — Permanent magnet dipole alignment & Polarity Railgun launch (Q + E)
##   Step 4: AnisoSteelGirder Only — Shape-anisotropy magnetic torque alignment (E-5)
##   Step 5: CopperEddyBrake Only  — Conductive Lorentz Eddy-Current braking & amber glow (MAT-5)
##   Step 6: ACVaultRotor Only     — 6.0 Hz AC Resonance Mode lockpicking (3 / Tab)
##   Step 7: ConcreteBulkhead      — Centrifugal Whip spin-throw breach (J/L + Space)
##   Step 8: FerroProximityMine    — Cold-Core Stealth (Space) + Pairwise Lure disarm (E-3)
##   Step 9: 3D Ramp & Mag-Hoist   — Multi-elevation 3D ramp climb + Overhead Hoist Emitter + Extraction
##   Step 10: BismuthCushion Only  — 5th Material Class: Diamagnetic repulsion (-grad B^2) in +1 & -1

const TOTAL_STEPS := 10
const PARK_BASE := Vector3(0.0, -35.0, -55.0)

var uat_active: bool = false
var ui_collapsed: bool = false
var current_step: int = 1
var pending_step: int = -1
var pending_full_mission: bool = false
var step_completed: Array[bool] = []
var steps_completed_count: int = 0

# Step-specific discovery telemetry
var step1_rolled_dist: float = 0.0
var step1_spun_rad: float = 0.0
var step1_tilted: bool = false
var step2_latched_two: bool = false
var step2_flipped_while_latched: bool = false
var step2_released: bool = false
var step3_dart_latched: bool = false
var step3_dart_launched: bool = false
var step4_girder_start_yaw: float = 0.0
var step5_copper_peak_glow: float = 0.0
var step5_copper_moved: bool = false
var step6_rotor_accum: float = 0.0
var step6_rotor_prev: float = 0.0
var step10_repelled_pos: bool = false
var step10_repelled_neg: bool = false
var step10_start_pos: Vector3 = Vector3(1.10, 0.30, 0.0)

# Scene references populated in setup()
var core: RigidBody3D
var field: MagnetoField
var armor_plates: Array[RigidBody3D] = []
var rail_darts: Array[RigidBody3D] = []
var bismuth_cushions: Array[RigidBody3D] = []
var dipole_lances: Array[RigidBody3D] = []
var volatile_canisters: Array[RigidBody3D] = []
var turret_body: RigidBody3D
var anisotropic_girder: RigidBody3D
var concrete_wall: RigidBody3D
var copper_ring: RigidBody3D
var ac_rotor: RigidBody3D
var stealth_lure: RigidBody3D
var stealth_mine: RigidBody3D
var reactor_seed: RigidBody3D
var wall_repulsor: StaticBody3D
var hoist_emitter: StaticBody3D
var upper_ramp: StaticBody3D
var upper_deck: StaticBody3D
var west_ramp: StaticBody3D
var west_catwalk: StaticBody3D
var bridge_pier_w: StaticBody3D
var bridge_pier_e: StaticBody3D
var east_plinth: StaticBody3D
var hazards: Node3D
var campaign: Node3D
var audio: Node
var vfx: Node3D

# Dedicated 3D Target Ring for Step 1 (Rolling & Spin Orientation)
var step1_target_ring: MeshInstance3D
var step1_target_mat: StandardMaterial3D

# UAT UI Overlay Panel
var uat_panel: PanelContainer
var uat_label: Label


func setup(
	p_core: RigidBody3D,
	p_field: MagnetoField,
	p_armor: Array[RigidBody3D],
	p_darts: Array[RigidBody3D],
	p_turret: RigidBody3D,
	p_girder: RigidBody3D,
	p_wall: RigidBody3D,
	p_copper: RigidBody3D,
	p_rotor: RigidBody3D,
	p_lure: RigidBody3D,
	p_mine: RigidBody3D,
	p_seed: RigidBody3D,
	p_wall_repulsor: StaticBody3D,
	p_scene_root: Node3D,
	p_hazards: Node3D,
	p_campaign: Node3D,
	p_audio: Node,
	p_vfx: Node3D,
	p_hud_canvas: CanvasLayer
) -> void:
	core = p_core
	field = p_field
	armor_plates = p_armor
	rail_darts = p_darts
	turret_body = p_turret
	anisotropic_girder = p_girder
	concrete_wall = p_wall
	copper_ring = p_copper
	ac_rotor = p_rotor
	stealth_lure = p_lure
	stealth_mine = p_mine
	reactor_seed = p_seed
	wall_repulsor = p_wall_repulsor
	hazards = p_hazards
	campaign = p_campaign
	audio = p_audio
	vfx = p_vfx

	hoist_emitter = p_scene_root.get_node_or_null("OverheadHoistEmitter") as StaticBody3D
	upper_ramp = p_scene_root.get_node_or_null("UpperVaultRamp") as StaticBody3D
	upper_deck = p_scene_root.get_node_or_null("UpperExtractionDeck") as StaticBody3D
	west_ramp = p_scene_root.get_node_or_null("WestMagClimbRamp") as StaticBody3D
	west_catwalk = p_scene_root.get_node_or_null("WestOverlookCatwalk") as StaticBody3D
	bridge_pier_w = p_scene_root.get_node_or_null("BridgePier_W") as StaticBody3D
	bridge_pier_e = p_scene_root.get_node_or_null("BridgePier_E") as StaticBody3D
	east_plinth = p_scene_root.get_node_or_null("EastTurretPlinth") as StaticBody3D

	step_completed.resize(TOTAL_STEPS + 1)
	for i in range(TOTAL_STEPS + 1):
		step_completed[i] = false

	# Step 1 floor target marker ring
	step1_target_ring = MeshInstance3D.new()
	step1_target_ring.name = "UATStep1TargetRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.75
	torus.outer_radius = 1.00
	step1_target_ring.mesh = torus
	step1_target_mat = StandardMaterial3D.new()
	step1_target_mat.albedo_color = Color(0.20, 0.95, 1.0, 0.75)
	step1_target_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	step1_target_mat.emission_enabled = true
	step1_target_mat.emission = Color(0.15, 0.85, 1.0)
	step1_target_mat.emission_energy_multiplier = 1.3
	step1_target_ring.material_override = step1_target_mat
	step1_target_ring.position = Vector3(0.0, 0.04, -2.2)
	step1_target_ring.visible = false
	add_child(step1_target_ring)

	if p_hud_canvas != null:
		_build_uat_ui(p_hud_canvas)


func register_extra_prefabs(
	p_bismuth: Array[RigidBody3D],
	p_lances: Array[RigidBody3D],
	p_canisters: Array[RigidBody3D]
) -> void:
	bismuth_cushions = p_bismuth
	dipole_lances = p_lances
	volatile_canisters = p_canisters


func _build_uat_ui(hud_canvas: CanvasLayer) -> void:
	uat_panel = PanelContainer.new()
	uat_panel.name = "UATOrientationPanel"
	uat_panel.position = Vector2(16, 68)
	uat_panel.custom_minimum_size = Vector2(560, 0)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.07, 0.13, 0.86)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.20, 0.88, 1.0, 0.90)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	uat_panel.add_theme_stylebox_override("panel", style)

	uat_label = Label.new()
	uat_label.custom_minimum_size = Vector2(536, 0)
	uat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	uat_label.add_theme_font_size_override("font_size", 16)
	uat_label.add_theme_color_override("font_color", Color(0.96, 0.99, 1.0))
	uat_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	uat_label.add_theme_constant_override("outline_size", 3)
	uat_panel.add_child(uat_label)
	uat_panel.visible = false
	hud_canvas.add_child(uat_panel)


func toggle_ui_collapsed() -> void:
	ui_collapsed = not ui_collapsed
	if uat_panel != null:
		uat_panel.visible = uat_active and not ui_collapsed


func start_uat_mode(step_idx: int = 1) -> void:
	uat_active = true
	if uat_panel != null:
		uat_panel.visible = not ui_collapsed
	request_step(step_idx)


func exit_to_full_mission() -> void:
	if field != null and field.get_latched_count() > 0:
		field.field_enabled = false
		pending_full_mission = true
		return
	_apply_full_mission_layout()


func request_step(step_idx: int) -> void:
	var clamped := clampi(step_idx, 1, TOTAL_STEPS)
	if field != null and field.get_latched_count() > 0:
		# Release any compound-latched bodies cleanly on this physics tick first
		field.field_enabled = false
		pending_step = clamped
		return
	_apply_step_layout(clamped)


func next_step() -> void:
	if current_step < TOTAL_STEPS:
		request_step(current_step + 1)
	else:
		exit_to_full_mission()


func prev_step() -> void:
	if current_step > 1:
		request_step(current_step - 1)


func reset_current_step() -> void:
	request_step(current_step)


func update_uat(delta: float, tilt_pitch: float, tilt_roll: float) -> void:
	if pending_full_mission:
		if field.get_latched_count() == 0:
			pending_full_mission = false
			_apply_full_mission_layout()
		return

	if pending_step > 0:
		if field.get_latched_count() == 0:
			var target := pending_step
			pending_step = -1
			_apply_step_layout(target)
		return

	if not uat_active:
		return

	_evaluate_active_step(delta, tilt_pitch, tilt_roll)
	_update_uat_panel()


func _park_rigid_body(rb: RigidBody3D, slot: int) -> void:
	if rb == null:
		return
	rb.visible = false
	rb.freeze = true
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.global_position = PARK_BASE + Vector3(float(slot) * 1.5, 0.0, 0.0)


func _place_rigid_body(rb: RigidBody3D, pos: Vector3, rot_rad: Vector3 = Vector3.ZERO) -> void:
	if rb == null:
		return
	rb.freeze = false
	rb.visible = true
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.global_position = pos
	rb.rotation = rot_rad


func _set_static_prop_active(sb: StaticBody3D, active: bool, active_pos: Vector3, slot: int) -> void:
	if sb == null:
		return
	sb.visible = active
	sb.global_position = active_pos if active else (PARK_BASE + Vector3(float(slot) * 2.0, -10.0, 0.0))


func _park_all_objects() -> void:
	var slot := 0
	for p in armor_plates:
		_park_rigid_body(p, slot)
		slot += 1
	for d in rail_darts:
		_park_rigid_body(d, slot)
		slot += 1
	_park_rigid_body(turret_body, slot); slot += 1
	_park_rigid_body(anisotropic_girder, slot); slot += 1
	_park_rigid_body(concrete_wall, slot); slot += 1
	_park_rigid_body(copper_ring, slot); slot += 1
	_park_rigid_body(ac_rotor, slot); slot += 1
	_park_rigid_body(stealth_lure, slot); slot += 1
	_park_rigid_body(stealth_mine, slot); slot += 1
	_park_rigid_body(reactor_seed, slot); slot += 1
	for bc in bismuth_cushions:
		_park_rigid_body(bc, slot)
		slot += 1
	for dl in dipole_lances:
		_park_rigid_body(dl, slot)
		slot += 1
	for vc in volatile_canisters:
		_park_rigid_body(vc, slot)
		slot += 1

	_set_static_prop_active(wall_repulsor, false, Vector3(3.4, 0.55, -2.5), 20)
	_set_static_prop_active(hoist_emitter, false, Vector3(-4.20, 2.45, 4.10), 21)
	_set_static_prop_active(upper_ramp, false, Vector3(0.0, 0.40, 3.65), 22)
	_set_static_prop_active(upper_deck, false, Vector3(0.0, 0.40, 5.05), 23)
	_set_static_prop_active(west_ramp, false, Vector3(-4.20, 0.58, 2.15), 24)
	_set_static_prop_active(west_catwalk, false, Vector3(-4.20, 0.60, 4.10), 25)
	_set_static_prop_active(bridge_pier_w, false, Vector3(-1.55, 0.22, -3.35), 26)
	_set_static_prop_active(bridge_pier_e, false, Vector3(1.55, 0.22, -3.35), 27)
	_set_static_prop_active(east_plinth, false, Vector3(3.65, 0.22, 0.0), 28)

	step1_target_ring.visible = false
	if hazards != null:
		hazards.turret_disabled = true
		if hazards.turret_laser != null:
			hazards.turret_laser.visible = false
		if hazards.mine_ring != null:
			hazards.mine_ring.visible = false
		if hazards.extraction_pad != null:
			hazards.extraction_pad.visible = false
		if hazards.upper_extraction_pad != null:
			hazards.upper_extraction_pad.visible = false
	if campaign != null and campaign.waypoint_beacon != null:
		campaign.waypoint_beacon.visible = false
		if campaign.gate_sector_1 != null:
			campaign.gate_sector_1.visible = false
		if campaign.gate_sector_2 != null:
			campaign.gate_sector_2.visible = false


func _apply_step_layout(step_idx: int) -> void:
	current_step = step_idx
	_park_all_objects()

	# Reset Core at center of the clean test bay
	core.linear_velocity = Vector3.ZERO
	core.angular_velocity = Vector3.ZERO
	core.global_position = Vector3(0.0, 0.55, 0.0)
	field.global_position = core.global_position
	field.field_enabled = true
	field.polarity = 1
	field.set_mode(0)
	field.strength = 1.0

	match current_step:
		1:
			# STEP 1: Core Sphere Only (Checker-pattern Roll, Spin, Gimbal Tilt & 3D Camera)
			step1_rolled_dist = 0.0
			step1_spun_rad = 0.0
			step1_tilted = false
			step1_target_ring.visible = true
		2:
			# STEP 2: FerroArmor Shield Discs Only (Attraction, Compound Latching & Polarity-Invariant Hold)
			step2_latched_two = false
			step2_flipped_while_latched = false
			step2_released = false
			for i in range(armor_plates.size()):
				var ang := float(i) * PI * 0.5 + 0.25
				_place_rigid_body(armor_plates[i], Vector3(cos(ang) * 1.65, 0.35, sin(ang) * 1.65))
		3:
			# STEP 3: RailDart Permanent Magnets Only (Two-Tone Dipole Alignment & Polarity Railgun Q + E)
			step3_dart_latched = false
			step3_dart_launched = false
			for i in range(rail_darts.size()):
				var z_off := -0.60 + float(i) * 0.40
				_place_rigid_body(rail_darts[i], Vector3(1.45, 0.35, z_off))
		4:
			# STEP 4: AnisoSteelGirder 3D I-Beam Only (Shape-Anisotropy Torque Alignment)
			_set_static_prop_active(bridge_pier_w, true, Vector3(-1.35, 0.22, -2.0), 26)
			_set_static_prop_active(bridge_pier_e, true, Vector3(1.35, 0.22, -2.0), 27)
			_place_rigid_body(anisotropic_girder, Vector3(0.0, 0.35, -2.0), Vector3(0.0, deg_to_rad(48.0), 0.0))
			step4_girder_start_yaw = anisotropic_girder.rotation.y
		5:
			# STEP 5: CopperEddyBrake Toroidal Coil Only (Conductive Lorentz Eddy Drag & Amber Glow)
			step5_copper_peak_glow = 0.0
			step5_copper_moved = false
			_place_rigid_body(copper_ring, Vector3(0.0, 0.35, -1.65))
		6:
			# STEP 6: ACVaultRotor Turbine Only (6.0 Hz AC Mode Resonance Spin)
			step6_rotor_accum = 0.0
			_place_rigid_body(ac_rotor, Vector3(0.0, 0.45, -1.75))
			step6_rotor_prev = ac_rotor.rotation.y
		7:
			# STEP 7: ConcreteBulkhead + 2 FerroArmor Throw Weights (Centrifugal Whip Spin-Throw)
			_place_rigid_body(concrete_wall, Vector3(-2.6, 0.45, 0.0))
			if armor_plates.size() >= 2:
				_place_rigid_body(armor_plates[0], Vector3(1.25, 0.35, -0.35))
				_place_rigid_body(armor_plates[1], Vector3(1.25, 0.35, 0.35))
		8:
			# STEP 8: FerroProximityMine + PairwiseLureMagnet Only (Cold-Core Stealth & Pairwise Disarm)
			_place_rigid_body(stealth_lure, Vector3(-1.95, 0.35, -1.85))
			_place_rigid_body(stealth_mine, Vector3(-1.25, 0.35, -1.85))
			if hazards != null:
				hazards.mine_disarmed = false
				hazards.mine_warning = false
				if hazards.mine_ring != null:
					hazards.mine_ring.visible = true
		9:
			# STEP 9: 3D Sloped Ramp + Elevated Extraction Deck + Overhead Mag-Hoist + Reactor Seed
			_set_static_prop_active(upper_ramp, true, Vector3(0.0, 0.40, 3.65), 22)
			_set_static_prop_active(upper_deck, true, Vector3(0.0, 0.40, 5.05), 23)
			_set_static_prop_active(hoist_emitter, true, Vector3(0.0, 2.35, 3.85), 21)
			_place_rigid_body(reactor_seed, Vector3(0.0, 0.40, 1.45))
			if hazards != null:
				hazards.extraction_complete = false
				if hazards.upper_extraction_pad != null:
					hazards.upper_extraction_pad.visible = true
		10:
			# STEP 10: BismuthCushion Only (5th Material Class: MATERIAL_DIAMAGNETIC Repulsion)
			step10_repelled_pos = false
			step10_repelled_neg = false
			if bismuth_cushions.size() >= 1:
				_place_rigid_body(bismuth_cushions[0], step10_start_pos)
			if bismuth_cushions.size() >= 2:
				_place_rigid_body(bismuth_cushions[1], Vector3(-1.10, 0.30, 0.0))

	_update_uat_panel()


func _apply_full_mission_layout() -> void:
	uat_active = false
	if uat_panel != null:
		uat_panel.visible = false
	step1_target_ring.visible = false

	core.linear_velocity = Vector3.ZERO
	core.angular_velocity = Vector3.ZERO
	core.global_position = Vector3(0.0, 0.55, 0.0)
	field.global_position = core.global_position
	field.field_enabled = true
	field.polarity = 1
	field.set_mode(0)

	for i in range(armor_plates.size()):
		var angle := float(i) * PI * 0.5 + 0.3
		_place_rigid_body(armor_plates[i], Vector3(cos(angle) * 1.35, 0.35, sin(angle) * 1.35))
	for i in range(rail_darts.size()):
		var z_off := -0.45 + float(i) * 0.30
		_place_rigid_body(rail_darts[i], Vector3(1.15, 0.35, z_off))

	_place_rigid_body(turret_body, Vector3(2.35, 0.45, 0.0))
	_place_rigid_body(anisotropic_girder, Vector3(0.0, 0.35, -2.1), Vector3(0.0, deg_to_rad(42.0), 0.0))
	_place_rigid_body(concrete_wall, Vector3(-2.6, 0.45, 0.0))
	_place_rigid_body(copper_ring, Vector3(0.0, 0.35, 1.85))
	_place_rigid_body(ac_rotor, Vector3(0.0, 0.45, 2.35))
	_place_rigid_body(stealth_lure, Vector3(-1.95, 0.35, -1.85))
	_place_rigid_body(stealth_mine, Vector3(-1.25, 0.35, -1.85))
	_place_rigid_body(reactor_seed, Vector3(-1.3, 0.40, -1.2))
	if bismuth_cushions.size() >= 1:
		_place_rigid_body(bismuth_cushions[0], Vector3(2.15, 0.30, 1.85))
	if bismuth_cushions.size() >= 2:
		_place_rigid_body(bismuth_cushions[1], Vector3(-2.15, 0.30, 1.85))
	if dipole_lances.size() >= 1:
		_place_rigid_body(dipole_lances[0], Vector3(-3.45, 0.35, 3.10))
	if volatile_canisters.size() >= 1:
		_place_rigid_body(volatile_canisters[0], Vector3(3.15, 0.38, 2.85))

	_set_static_prop_active(wall_repulsor, true, Vector3(3.4, 0.55, -2.5), 20)
	_set_static_prop_active(hoist_emitter, true, Vector3(-4.20, 2.45, 4.10), 21)
	_set_static_prop_active(upper_ramp, true, Vector3(0.0, 0.40, 3.65), 22)
	_set_static_prop_active(upper_deck, true, Vector3(0.0, 0.40, 5.05), 23)
	_set_static_prop_active(west_ramp, true, Vector3(-4.20, 0.58, 2.15), 24)
	_set_static_prop_active(west_catwalk, true, Vector3(-4.20, 0.60, 4.10), 25)
	_set_static_prop_active(bridge_pier_w, true, Vector3(-1.55, 0.22, -3.35), 26)
	_set_static_prop_active(bridge_pier_e, true, Vector3(1.55, 0.22, -3.35), 27)
	_set_static_prop_active(east_plinth, true, Vector3(3.65, 0.22, 0.0), 28)

	if hazards != null:
		hazards.turret_disabled = false
		hazards.mine_disarmed = false
		hazards.extraction_complete = false
		if hazards.mine_ring != null:
			hazards.mine_ring.visible = true
		if hazards.extraction_pad != null:
			hazards.extraction_pad.visible = true
		if hazards.upper_extraction_pad != null:
			hazards.upper_extraction_pad.visible = true
	if campaign != null and campaign.waypoint_beacon != null:
		campaign.waypoint_beacon.visible = true
		if campaign.gate_sector_1 != null:
			campaign.gate_sector_1.visible = true
		if campaign.gate_sector_2 != null:
			campaign.gate_sector_2.visible = true


func _evaluate_active_step(delta: float, tilt_pitch: float, tilt_roll: float) -> void:
	var newly_done := false
	match current_step:
		1:
			step1_rolled_dist += core.linear_velocity.length() * delta
			step1_spun_rad += absf(core.angular_velocity.y) * delta
			if absf(tilt_pitch) > 0.15 or absf(tilt_roll) > 0.15:
				step1_tilted = true
			var at_ring := core.global_position.distance_to(step1_target_ring.global_position) < 1.15
			if (at_ring or step1_rolled_dist > 2.0) and step1_spun_rad > 1.2 and step1_tilted:
				newly_done = true
		2:
			if field.get_latched_count() >= 2:
				step2_latched_two = true
				if field.polarity < 0:
					step2_flipped_while_latched = true
			if step2_latched_two and not field.field_enabled and field.get_latched_count() == 0:
				step2_released = true
			if step2_latched_two and step2_flipped_while_latched and step2_released:
				newly_done = true
		3:
			if field.get_latched_count() >= 1:
				step3_dart_latched = true
			for d in rail_darts:
				if step3_dart_latched and d.linear_velocity.length() > 3.0 and field.polarity < 0:
					step3_dart_launched = true
			if step3_dart_latched and step3_dart_launched:
				newly_done = true
		4:
			var yaw_delta := absf(anisotropic_girder.rotation.y - step4_girder_start_yaw)
			if yaw_delta > 0.15 or anisotropic_girder.angular_velocity.length() > 0.25:
				newly_done = true
		5:
			if copper_ring.linear_velocity.length() > 0.25 or copper_ring.global_position.distance_to(Vector3(0.0, 0.35, -1.65)) > 0.12:
				step5_copper_moved = true
			if vfx != null:
				step5_copper_peak_glow = maxf(step5_copper_peak_glow, vfx.max_eddy_glow_recorded)
			if step5_copper_moved:
				newly_done = true
		6:
			var ang := ac_rotor.rotation.y + ac_rotor.rotation.x + ac_rotor.rotation.z
			step6_rotor_accum += absf(ang - step6_rotor_prev) + ac_rotor.angular_velocity.length() * delta
			step6_rotor_prev = ang
			if field.get_mode() == 2 and step6_rotor_accum > 2.5:
				newly_done = true
		7:
			if concrete_wall.global_position.distance_to(Vector3(-2.6, 0.45, 0.0)) > 0.18:
				newly_done = true
		8:
			if hazards != null and hazards.mine_disarmed:
				newly_done = true
		9:
			if core.global_position.y > 1.20:
				newly_done = true
		10:
			if bismuth_cushions.size() >= 1:
				var moved := bismuth_cushions[0].global_position.distance_to(step10_start_pos) > 0.03
				if moved and field.polarity > 0:
					step10_repelled_pos = true
				if moved and field.polarity < 0:
					step10_repelled_neg = true
				if step10_repelled_pos and step10_repelled_neg:
					newly_done = true

	if newly_done and not step_completed[current_step]:
		step_completed[current_step] = true
		steps_completed_count += 1
		if audio != null:
			audio.play_mine_disarmed()


func _update_uat_panel() -> void:
	if uat_label == null:
		return

	var status_tag := "[PASS -> Enter/N]" if step_completed[current_step] else "[ACTIVE]"
	var title := ""
	var obj_desc := ""
	var instructions := ""
	var telemetry := ""

	match current_step:
		1:
			title = "STEP 1/10 : CHECKERED CORE ROLL, SPIN & GIMBAL"
			obj_desc = "Object : Core Sphere Only (8x4 Checker + Gold Equatorial Band)"
			instructions = "• [WASD] Roll to cyan ring  • [J/L] Spin sphere  • [Arrows] Tilt Dipole Ring  • [Z/X C/F] Orbit/Zoom Cam"
			telemetry = "Roll: %.1fm | Spin: %.1f rad | Tilted: %s" % [
				step1_rolled_dist, step1_spun_rad, "YES" if step1_tilted else "NO"
			]
		2:
			title = "STEP 2/10 : FERRO ATTRACTION & COMPOUND LATCH"
			obj_desc = "Object : FerroArmor Octagonal Discs Only (MATERIAL_FERRO)"
			instructions = "• Drive near >=2 discs to latch  • Press [Q] (Ferro holds in +1 & -1!)  • Hold [Space] to release"
			telemetry = "Latched >=2: %s | Flipped (Q): %s | Released (Space): %s" % [
				"YES" if step2_latched_two else "NO",
				"YES" if step2_flipped_while_latched else "NO",
				"YES" if step2_released else "NO"
			]
		3:
			title = "STEP 3/10 : PERMANENT MAGNETS & POLARITY RAILGUN"
			obj_desc = "Object : Two-Tone Conical RailDarts Only (MATERIAL_PERMANENT_MAGNET)"
			instructions = "• Latch a Crimson/Cobalt dart on +1  • Press [Q] (Flip to -1) + [E] (3x Pulse) to fire!"
			telemetry = "Dart Latched: %s | Fired via Q+E: %s" % [
				"YES" if step3_dart_latched else "NO",
				"YES" if step3_dart_launched else "NO"
			]
		4:
			title = "STEP 4/10 : ANISOTROPIC STEEL I-BEAM TORQUE"
			obj_desc = "Object : 3D Steel I-Beam Only (anisotropy = 0.85, unlatchable)"
			instructions = "• Drive near the angled I-Beam & tilt dipole [Arrows] to torque it into alignment"
			telemetry = "I-Beam Rotation Delta: %.1f deg (Target > 8.5 deg)" % [
				rad_to_deg(absf(anisotropic_girder.rotation.y - step4_girder_start_yaw))
			]
		5:
			title = "STEP 5/10 : CONDUCTIVE COPPER EDDY-CURRENT BRAKE"
			obj_desc = "Object : Toroidal Copper Induction Coil Only (MATERIAL_CONDUCTIVE)"
			instructions = "• Drive past or nudge the Copper Coil at speed to trigger Lorentz Eddy braking & amber glow"
			telemetry = "Moved Across Flux: %s | Speed: %.2f m/s" % [
				"YES" if step5_copper_moved else "NO", copper_ring.linear_velocity.length()
			]
		6:
			title = "STEP 6/10 : AC RESONANCE TURBINE LOCKPICKING"
			obj_desc = "Object : Two-Tone Cylindrical ACVaultRotor Only"
			instructions = "• Move within 2m of the rotor & press [3] or [Tab] (6 Hz AC Mode) to spin it open"
			telemetry = "Mode: %s | Rotor Spin: %.2f / 2.50 rad" % [
				"AC (6 Hz)" if field.get_mode() == 2 else "DC (Press 3)", step6_rotor_accum
			]
		7:
			title = "STEP 7/10 : CENTRIFUGAL WHIP CONCRETE BREACH"
			obj_desc = "Object : Inert ConcreteBulkhead + 2 FerroArmor Throw Weights"
			instructions = "• Latch weights, spin up [J/L], drive toward west wall, and cut field [Space] to whip-throw!"
			telemetry = "Spin: %.1f rad/s | Wall Moved: %.2f m (Target > 0.18 m)" % [
				core.angular_velocity.length(),
				concrete_wall.global_position.distance_to(Vector3(-2.6, 0.45, 0.0))
			]
		8:
			title = "STEP 8/10 : COLD-CORE STEALTH & PAIRWISE MINE LURE"
			obj_desc = "Object : Spiked Naval Mine + Pairwise Lure Magnet"
			instructions = "• Hold [Space] (Cold-Core Stealth) near the mine so pairwise magnet pull disarms it safely"
			telemetry = "Field: %s | Mine: %s" % [
				"ACTIVE" if field.field_enabled else "STEALTH (OFF)",
				"DISARMED!" if (hazards != null and hazards.mine_disarmed) else "ARMED"
			]
		9:
			title = "STEP 9/10 : 3D RAMP, OVERHEAD MAG-HOIST & EXTRACTION"
			obj_desc = "Object : 3D Sloped Ramp + Overhead Hoist (y=+2.35m) + Reactor Seed"
			instructions = "• Latch green ReactorSeed & climb south (+Z) up the 3D ramp onto the Upper Deck (y>=1.2m)"
			telemetry = "Core Elev: %.2f m (Target >= 1.20 m) | Steps Passed: %d / 10" % [
				core.global_position.y, steps_completed_count
			]
		10:
			title = "STEP 10/10 : DIAMAGNETIC BISMUTH CRYO-REPULSION"
			obj_desc = "Object : Stepped Iridescent BismuthCushion Only (MATERIAL_DIAMAGNETIC)"
			instructions = "• Drive close + Pulse [E] on +1, then Flip [Q] to -1: Diamagnets repel away in BOTH polarities!"
			telemetry = "Repelled on +1: %s | Repelled on -1: %s | Passed: %d / 10" % [
				"YES" if step10_repelled_pos else "NO",
				"YES" if step10_repelled_neg else "NO",
				steps_completed_count
			]

	var lines := PackedStringArray([
		"%s  %s" % [title, status_tag],
		obj_desc,
		instructions,
		"Status : %s" % telemetry,
		"Nav    : [Enter/N] Next | [B] Prev | [R] Reset | [M] Mission | [U] Workshop | [F5] 4-Room Facility | [H] Hide"
	])
	uat_label.text = "\n".join(lines)
