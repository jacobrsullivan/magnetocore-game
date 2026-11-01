# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## 3-Sector Campaign Progression, Blast Gates, Waypoint Beacons & Salvage Scoreboard (Track 1 Step 3).
##
## Structures the vertical slice into a 3-stage tactical heist campaign:
## - Sector 01: Perimeter Breach & Foundry Bay (Polarity Railgun + Centrifugal Whip)
## - Sector 02: Eddy Conduit & Stealth Minefield (Copper Eddy-Brake + Cold-Core Disarm + AC Lock)
## - Sector 03: Reactor Core Extraction & Escape (Thermal Eddy-Cooling + Vault Pad Extraction)

const SECTOR_NAMES := [
	"SECTOR 01: PERIMETER BREACH & FOUNDRY BAY",
	"SECTOR 02: EDDY CONDUIT & STEALTH MINEFIELD",
	"SECTOR 03: REACTOR SEED EXTRACTION & ESCAPE"
]

var current_sector: int = 1
var sectors_cleared: int = 0
var campaign_complete: bool = false
var elapsed_time: float = 0.0
var sector_split_times: Array[float] = [0.0, 0.0, 0.0]

# Salvage economy & scoring telemetry
var salvage_credits: int = 0
var peak_assembly_mass: float = 20.0
var awarded_flags: Dictionary = {}
var final_rank: String = "IN PROGRESS"

# 3D Blast Gates & Active Objective Waypoint Beacon
var gate_sector_1: MeshInstance3D
var gate_sector_2: MeshInstance3D
var gate_1_open: bool = false
var gate_2_open: bool = false
var waypoint_beacon: MeshInstance3D
var waypoint_mat: StandardMaterial3D

# Post-run Salvage Scoreboard UI
var scoreboard_panel: PanelContainer
var scoreboard_label: Label
var scoreboard_visible: bool = false


func setup(parent_canvas: CanvasLayer) -> void:
	# 1. Sector 01 -> 02 Perimeter Blast Gate visual arch
	gate_sector_1 = MeshInstance3D.new()
	gate_sector_1.name = "PerimeterBlastGate"
	var g1_mesh := BoxMesh.new()
	g1_mesh.size = Vector3(1.8, 1.1, 0.18)
	gate_sector_1.mesh = g1_mesh
	gate_sector_1.position = Vector3(0.0, 0.55, 1.05)
	gate_sector_1.material_override = _make_gate_mat(Color(0.85, 0.35, 0.15), Color(0.95, 0.25, 0.10))
	add_child(gate_sector_1)

	# 2. Sector 02 -> 03 Vault Containment Gate visual arch
	gate_sector_2 = MeshInstance3D.new()
	gate_sector_2.name = "VaultContainmentGate"
	var g2_mesh := BoxMesh.new()
	g2_mesh.size = Vector3(2.2, 1.2, 0.18)
	gate_sector_2.mesh = g2_mesh
	gate_sector_2.position = Vector3(0.0, 0.60, 2.05)
	gate_sector_2.material_override = _make_gate_mat(Color(0.75, 0.20, 0.55), Color(0.85, 0.15, 0.60))
	add_child(gate_sector_2)

	# 3. Floating 3D Waypoint Beacon guiding player to current Sector objective
	waypoint_beacon = MeshInstance3D.new()
	waypoint_beacon.name = "SectorWaypointBeacon"
	var wp_torus := CylinderMesh.new()
	wp_torus.top_radius = 0.48
	wp_torus.bottom_radius = 0.32
	wp_torus.height = 0.14
	waypoint_beacon.mesh = wp_torus
	waypoint_mat = StandardMaterial3D.new()
	waypoint_mat.albedo_color = Color(0.20, 0.95, 1.0, 0.65)
	waypoint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	waypoint_mat.emission_enabled = true
	waypoint_mat.emission = Color(0.15, 0.88, 1.0)
	waypoint_mat.emission_energy_multiplier = 1.6
	waypoint_beacon.material_override = waypoint_mat
	waypoint_beacon.position = Vector3(2.35, 1.35, 0.0)
	add_child(waypoint_beacon)

	# 4. Post-Run Salvage Scoreboard Overlay
	if parent_canvas != null:
		scoreboard_panel = PanelContainer.new()
		scoreboard_panel.name = "SalvageScoreboard"
		scoreboard_panel.position = Vector2(220, 95)
		scoreboard_panel.custom_minimum_size = Vector2(780, 460)
		scoreboard_panel.visible = false

		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.08, 0.14, 0.94)
		style.border_color = Color(0.20, 0.88, 1.0, 0.90)
		style.set_border_width_all(3)
		style.set_corner_radius_all(8)
		style.set_content_margin_all(22)
		scoreboard_panel.add_theme_stylebox_override("panel", style)

		scoreboard_label = Label.new()
		scoreboard_label.add_theme_font_size_override("font_size", 21)
		scoreboard_label.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0))
		scoreboard_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
		scoreboard_label.add_theme_constant_override("outline_size", 4)
		scoreboard_panel.add_child(scoreboard_label)
		parent_canvas.add_child(scoreboard_panel)


func update_campaign(
	delta: float,
	assembly_mass: float,
	obj_railgun: bool,
	obj_aniso: bool,
	obj_whip: bool,
	obj_eddy: bool,
	obj_ac: bool,
	obj_stealth: bool,
	obj_extracted: bool,
	mine_detonations: int,
	vfx: Node3D,
	audio: Node,
	waypoint_target: Vector3
) -> void:
	if not campaign_complete:
		elapsed_time += delta

	if assembly_mass > peak_assembly_mass:
		peak_assembly_mass = assembly_mass

	# Award incremental salvage credits for each tactical milestone
	_check_award("railgun", obj_railgun, 250)
	_check_award("aniso", obj_aniso, 200)
	_check_award("whip", obj_whip, 300)
	_check_award("eddy", obj_eddy, 250)
	_check_award("stealth", obj_stealth, 350)
	_check_award("ac_lock", obj_ac, 300)

	# Sector 01 -> Sector 02 Transition (Perimeter Breach complete)
	if not gate_1_open and obj_railgun and obj_aniso and obj_whip:
		gate_1_open = true
		sectors_cleared = maxi(sectors_cleared, 1)
		sector_split_times[0] = elapsed_time
		current_sector = maxi(current_sector, 2)
		if vfx != null:
			vfx.spawn_spark_burst(gate_sector_1.global_position, Color(0.25, 0.95, 1.0), 22, 1.3)
		if audio != null:
			audio.play_mine_disarmed()

	# Sector 02 -> Sector 03 Transition (Conduit & Vault Lock complete)
	if not gate_2_open and obj_eddy and obj_ac and obj_stealth:
		gate_2_open = true
		sectors_cleared = maxi(sectors_cleared, 2)
		sector_split_times[1] = elapsed_time
		current_sector = maxi(current_sector, 3)
		if vfx != null:
			vfx.spawn_spark_burst(gate_sector_2.global_position, Color(0.25, 1.0, 0.55), 24, 1.4)
		if audio != null:
			audio.play_mine_disarmed()

	# Sector 03 -> Campaign Complete (Reactor Seed Extracted)
	if not campaign_complete and obj_extracted:
		campaign_complete = true
		sectors_cleared = 3
		sector_split_times[2] = elapsed_time
		_check_award("extracted", true, 500)
		if mine_detonations == 0:
			_check_award("clean_stealth_bonus", true, 150)
		var mass_bonus := int(clampf(peak_assembly_mass - 20.0, 0.0, 40.0) * 25.0)
		_check_award("heavy_haul_bonus", true, mass_bonus)
		final_rank = _compute_rank()
		scoreboard_visible = true
		_refresh_scoreboard(mine_detonations)

	# Animate Blast Gates sliding open
	if gate_sector_1 != null:
		var target_y1 := -0.65 if gate_1_open else 0.55
		gate_sector_1.position.y = lerpf(gate_sector_1.position.y, target_y1, 8.0 * delta)
	if gate_sector_2 != null:
		var target_y2 := -0.70 if gate_2_open else 0.60
		gate_sector_2.position.y = lerpf(gate_sector_2.position.y, target_y2, 8.0 * delta)

	# Animate floating 3D Waypoint Beacon over active objective
	if waypoint_beacon != null:
		var bob := sin(elapsed_time * 5.0) * 0.12
		waypoint_beacon.global_position = waypoint_beacon.global_position.lerp(
			waypoint_target + Vector3(0.0, 1.15 + bob, 0.0), 10.0 * delta
		)
		waypoint_beacon.rotation.y += 2.4 * delta

	if scoreboard_panel != null:
		scoreboard_panel.visible = scoreboard_visible
		if scoreboard_visible:
			_refresh_scoreboard(mine_detonations)


func toggle_scoreboard(mine_detonations: int) -> void:
	scoreboard_visible = not scoreboard_visible
	if scoreboard_panel != null:
		scoreboard_panel.visible = scoreboard_visible
		if scoreboard_visible:
			_refresh_scoreboard(mine_detonations)


func jump_to_sector(sector_idx: int, core: RigidBody3D, field: MagnetoField) -> void:
	current_sector = clampi(sector_idx, 1, 3)
	if core == null or field == null:
		return
	match current_sector:
		1:
			core.global_position = Vector3(0.0, 0.55, 0.0)
		2:
			gate_1_open = true
			core.global_position = Vector3(-0.8, 0.55, -0.8)
		3:
			gate_1_open = true
			gate_2_open = true
			core.global_position = Vector3(0.0, 0.55, 1.35)
	core.linear_velocity = Vector3.ZERO
	core.angular_velocity = Vector3.ZERO
	field.global_position = core.global_position


func get_sector_banner() -> String:
	var idx := clampi(current_sector - 1, 0, 2)
	return SECTOR_NAMES[idx]


func _check_award(key: String, condition: bool, amount: int) -> void:
	if condition and not awarded_flags.has(key):
		awarded_flags[key] = amount
		salvage_credits += amount


func _compute_rank() -> String:
	if salvage_credits >= 2100:
		return "S-RANK (MASTER MAGNETO-SALVAGER)"
	elif salvage_credits >= 1600:
		return "A-RANK (VETERAN BREACHER)"
	elif salvage_credits >= 1000:
		return "B-RANK (FIELD TECHNICIAN)"
	return "C-RANK (ROOKIE SCRAPPER)"


func _refresh_scoreboard(mine_detonations: int) -> void:
	if scoreboard_label == null:
		return
	var rank_str := _compute_rank() if not campaign_complete else final_rank
	var lines := PackedStringArray([
		"==========================================================",
		"      MAGNETOCORE: BREACH & SALVAGE — CAMPAIGN REPORT     ",
		"==========================================================",
		"Status             : %s" % ("EXTRACTION COMPLETE!" if campaign_complete else "MISSION IN PROGRESS"),
		"Sectors Cleared    : %d / 3" % sectors_cleared,
		"Elapsed Heist Time : %.2f s (S1: %.1fs | S2: %.1fs | S3: %.1fs)" % [
			elapsed_time, sector_split_times[0], sector_split_times[1], sector_split_times[2]
		],
		"Peak Chassis Mass  : %.1f kg (Base 20.0 kg -> +%.1f kg Salvage Clump)" % [
			peak_assembly_mass, maxf(0.0, peak_assembly_mass - 20.0)
		],
		"Stealth Rating     : %s (%d Mine Detonations)" % [
			"GHOST (+150 CR)" if mine_detonations == 0 else "DETECTED", mine_detonations
		],
		"----------------------------------------------------------",
		"TOTAL SALVAGE HAUL : %d CR" % salvage_credits,
		"TACTICAL RATING    : %s" % rank_str,
		"----------------------------------------------------------",
		"[P] Close Report   [F1/F2/F3] Jump Sector 1-3   [R] Replay Campaign"
	])
	scoreboard_label.text = "\n".join(lines)


func _make_gate_mat(albedo: Color, emission: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(albedo.r, albedo.g, albedo.b, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.65
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = 0.95
	return m
