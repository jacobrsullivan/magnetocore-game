# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node
## In-Game Progressive Campaign & Bot UAT Level Selector Overlay (`[G]` / `[F7]`).
##
## Attaches to any scene's HUD `CanvasLayer` so the player can jump between
## Progressive Capability Levels `L01..L05`, the 10-Step Single-Object UAT Bay,
## and the 4-Room Facility Heist, or press `[F6]` inside any level to watch Live Bot UAT.

const LEVEL_CATALOG := [
	{
		"key": KEY_0,
		"alt_key": KEY_KP_0,
		"num": "0",
		"id": "L00",
		"title": "Level 00 (Start Here): Magnetic Proving Grounds — Onboarding",
		"caps": "Guided 6-Zone Tutorial — Progressive Controls, Arcade Railgun, Whip Bowling & Sky-Hoist",
		"path": "res://scenes/levels/level_00_onboarding.tscn"
	},
	{
		"key": KEY_1,
		"alt_key": KEY_KP_1,
		"num": "1",
		"id": "L01",
		"title": "Level 01 (Tier 1): Chasm Foundry",
		"caps": "Compound Latching (WASD) + Polarity Railgun (Q + E 3x Pulse)",
		"path": "res://scenes/levels/level_01_chasm_foundry.tscn"
	},
	{
		"key": KEY_2,
		"num": "2",
		"id": "L02",
		"title": "Level 02 (Tier 2): Torque & Demolition",
		"caps": "3D Dipole Tilt (Arrows) + Caged Aniso Torque + Centrifugal Whip (J/L + Space)",
		"path": "res://scenes/levels/level_02_torque_demolition.tscn"
	},
	{
		"key": KEY_3,
		"num": "3",
		"id": "L03",
		"title": "Level 03 (Tier 3): Silent Conduit",
		"caps": "Bare-Core Duct Shedding + Cold-Core Stealth (Space) + 6Hz AC Lock (3/Tab)",
		"path": "res://scenes/levels/level_03_silent_conduit.tscn"
	},
	{
		"key": KEY_4,
		"num": "4",
		"id": "L04",
		"title": "Level 04 (Tier 4): Cryo Drop-Shaft & Hoist",
		"caps": "Copper Eddy Airbrake + Bismuth Bumpers + Thermal Cooling + 28-deg Mag-Hoist",
		"path": "res://scenes/levels/level_04_cryo_hoist.tscn"
	},
	{
		"key": KEY_5,
		"num": "5",
		"id": "L05",
		"title": "Level 05 (Tier 5): Master Crucible Gauntlet",
		"caps": "All 8 Capabilities Chained Across 3 Rooms + Volatile Breach + 8-Emitter Cap",
		"path": "res://scenes/levels/level_05_master_crucible.tscn"
	},
	{
		"key": KEY_6,
		"num": "6",
		"id": "UAT",
		"title": "10-Step Single-Object UAT Bay & Vault Sandbox",
		"caps": "Isolated 1-object-per-step orientation (Steps 1-10) + Open Vault Campaign",
		"path": "res://scenes/vertical_slice_vault.tscn"
	},
	{
		"key": KEY_7,
		"num": "7",
		"id": "FACILITY",
		"title": "4-Room Connected Facility Heist (74 Prefabs)",
		"caps": "Open multi-route 4-room heist with Per-Room Physics Sleeping",
		"path": "res://scenes/multi_room_facility.tscn"
	}
]

var is_open: bool = false
var panel: PanelContainer
var label: Label
var current_level_id: String = ""


func setup(parent_canvas: CanvasLayer, active_id: String = "") -> void:
	current_level_id = active_id
	if parent_canvas == null:
		return

	panel = PanelContainer.new()
	panel.name = "LevelSelectPanel"
	panel.position = Vector2(140, 56)
	panel.custom_minimum_size = Vector2(960, 548)
	panel.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.14, 0.96)
	style.border_color = Color(0.18, 0.88, 0.98, 0.95)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)

	label = Label.new()
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 3)
	panel.add_child(label)
	parent_canvas.add_child(panel)
	_refresh_text()


func toggle_open() -> void:
	is_open = not is_open
	if panel != null:
		panel.visible = is_open
	if is_open:
		_refresh_text()


func close() -> void:
	is_open = false
	if panel != null:
		panel.visible = false


func handle_key_input(keycode: Key, tree: SceneTree) -> bool:
	if not is_open:
		return false
	if keycode == KEY_ESCAPE or keycode == KEY_C:
		close()
		return true
	for entry: Dictionary in LEVEL_CATALOG:
		if int(entry["key"]) == int(keycode) or int(entry.get("alt_key", -1)) == int(keycode):
			close()
			tree.change_scene_to_file(String(entry["path"]))
			return true
	return true


func next_level_path_for(level_id: String) -> String:
	for i in range(LEVEL_CATALOG.size()):
		var entry: Dictionary = LEVEL_CATALOG[i]
		if String(entry["id"]) == level_id and i + 1 < 6:
			return String((LEVEL_CATALOG[i + 1] as Dictionary)["path"])
	return ""


func _refresh_text() -> void:
	if label == null:
		return
	var lines := PackedStringArray([
		"======================================================================",
		"   MAGNETOCORE — PROGRESSIVE CAPABILITY CAMPAIGN & BOT UAT SELECTOR   ",
		"======================================================================",
		""
	])
	for entry: Dictionary in LEVEL_CATALOG:
		var marker := ">>" if String(entry["id"]) == current_level_id else "  "
		lines.append("%s [%s] %s" % [marker, String(entry["num"]), String(entry["title"])])
		lines.append("       Required Capabilities: %s" % String(entry["caps"]))
	lines.append("")
	lines.append("----------------------------------------------------------------------")
	lines.append("Press [0-7] to Launch Level   |   [F6] In-Level Live Bot UAT   |   [G / Esc] Close")
	label.text = "\n".join(lines)
