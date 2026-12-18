# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node
## Salvage Workshop & Persistent Meta-Progression Hangar for MagnetoCore: Breach & Salvage (Track 3).
##
## Converts Salvage Credits (`CR`) earned in single-arena or multi-room runs into persistent
## Core hardware upgrades that map 1:1 onto honest MagnetoForce v0.3.0 physics parameters:
##   1. Overwound Solenoid (`solenoid`) : field.strength cap (1.00 -> 1.55) & Core drive force
##   2. Gyro Trim Servos   (`trim`)     : field.com_trim_assist (0.65 -> 0.96) & spin torque
##   3. Cryo-Cylinder LUT  (`lut`)      : Equips offline Magpylib `hero_cylinder.lut` from frame 1
##   4. Eddy Heat-Sink Fins(`cooling`)  : Multiplies Copper eddy thermal cooling (1.0x -> 2.4x)
##
## Persists to `user://salvage_profile.cfg` on interactive desktop/mobile sessions and falls
## back cleanly to an in-memory session store during `--headless` automated verification.

const SAVE_PATH := "user://salvage_profile.cfg"

const UPGRADE_CATALOG := {
	"solenoid": {
		"key": "1",
		"title": "Overwound Solenoid Coil",
		"max_tier": 3,
		"costs": [400, 800, 1300],
		"desc": "Boosts peak dipole moment (100% -> 155%) & heavy-clump drive thrust"
	},
	"trim": {
		"key": "2",
		"title": "Gyroscopic CoM Trim Servos",
		"max_tier": 3,
		"costs": [350, 700, 1100],
		"desc": "Upgrades CoM Trim Assist (65% -> 96%) & Centrifugal Whip spin torque"
	},
	"lut": {
		"key": "3",
		"title": "Cryo-Cylinder Hero LUT Core",
		"max_tier": 1,
		"costs": [900],
		"desc": "Loads Magpylib axisymmetric hero_cylinder.lut near-field from frame 1"
	},
	"cooling": {
		"key": "4",
		"title": "Copper-Fin Eddy Heat Sink",
		"max_tier": 3,
		"costs": [350, 700, 1100],
		"desc": "Accelerates ReactorSeed eddy-cooling (1.0x -> 2.4x) & slows heat gain"
	}
}

const UPGRADE_ORDER := ["solenoid", "trim", "lut", "cooling"]

# Shared in-memory store across scene switches within a process (and headless runs)
static var _session_store: Dictionary = {
	"loaded_from_disk": false,
	"banked_credits": 0,
	"lifetime_credits": 0,
	"runs_completed": 0,
	"tiers": {
		"solenoid": 0,
		"trim": 0,
		"lut": 0,
		"cooling": 0
	}
}

var is_headless: bool = false
var is_open: bool = false
var panel: PanelContainer
var label: Label
var status_flash: String = ""


func setup(headless: bool, parent_canvas: CanvasLayer) -> void:
	is_headless = headless
	if not is_headless and not bool(_session_store["loaded_from_disk"]):
		_load_from_disk()

	if parent_canvas != null:
		_build_workshop_ui(parent_canvas)


func _build_workshop_ui(parent_canvas: CanvasLayer) -> void:
	panel = PanelContainer.new()
	panel.name = "SalvageWorkshopPanel"
	panel.position = Vector2(160, 76)
	panel.custom_minimum_size = Vector2(880, 480)
	panel.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.07, 0.13, 0.95)
	style.border_color = Color(0.98, 0.72, 0.22, 0.95)
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)

	label = Label.new()
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.92))
	label.add_theme_constant_override("outline_size", 3)
	panel.add_child(label)
	parent_canvas.add_child(panel)


func toggle_open() -> void:
	is_open = not is_open
	if panel != null:
		panel.visible = is_open
	if is_open:
		refresh_ui()


func close() -> void:
	is_open = false
	if panel != null:
		panel.visible = false


func get_banked_credits() -> int:
	return int(_session_store["banked_credits"])


func get_lifetime_credits() -> int:
	return int(_session_store["lifetime_credits"])


func get_runs_completed() -> int:
	return int(_session_store["runs_completed"])


func get_tier(upgrade_id: String) -> int:
	var tiers: Dictionary = _session_store["tiers"]
	return int(tiers.get(upgrade_id, 0))


func get_next_cost(upgrade_id: String) -> int:
	if not UPGRADE_CATALOG.has(upgrade_id):
		return -1
	var entry: Dictionary = UPGRADE_CATALOG[upgrade_id]
	var tier := get_tier(upgrade_id)
	var max_t := int(entry["max_tier"])
	if tier >= max_t:
		return -1
	var costs: Array = entry["costs"]
	return int(costs[tier])


func deposit_credits(amount: int, completed_run: bool = false) -> void:
	if amount > 0:
		_session_store["banked_credits"] = int(_session_store["banked_credits"]) + amount
		_session_store["lifetime_credits"] = int(_session_store["lifetime_credits"]) + amount
	if completed_run:
		_session_store["runs_completed"] = int(_session_store["runs_completed"]) + 1
	_save_to_disk()
	if is_open:
		refresh_ui()


func purchase_upgrade(upgrade_id: String, audio: Node = null) -> bool:
	if not UPGRADE_CATALOG.has(upgrade_id):
		return false
	var cost := get_next_cost(upgrade_id)
	if cost < 0:
		status_flash = "MAX TIER REACHED: %s" % String(UPGRADE_CATALOG[upgrade_id]["title"])
		refresh_ui()
		return false
	var banked := get_banked_credits()
	if banked < cost:
		status_flash = "INSUFFICIENT SALVAGE: Need %d CR (Have %d CR)" % [cost, banked]
		if audio != null and audio.has_method("play_culled"):
			audio.call("play_culled")
		refresh_ui()
		return false

	_session_store["banked_credits"] = banked - cost
	var tiers: Dictionary = _session_store["tiers"]
	tiers[upgrade_id] = int(tiers.get(upgrade_id, 0)) + 1
	status_flash = "INSTALLED: %s (Tier %d)!" % [
		String(UPGRADE_CATALOG[upgrade_id]["title"]), int(tiers[upgrade_id])
	]
	if audio != null and audio.has_method("play_extraction_complete"):
		audio.call("play_extraction_complete")
	_save_to_disk()
	refresh_ui()
	return true


func get_max_field_strength() -> float:
	var t := get_tier("solenoid")
	var table := [1.00, 1.18, 1.36, 1.55]
	return float(table[clampi(t, 0, 3)])


func get_drive_speed() -> float:
	var t := get_tier("solenoid")
	var table := [26.0, 28.5, 31.0, 34.0]
	return float(table[clampi(t, 0, 3)])


func get_trim_assist() -> float:
	var t := get_tier("trim")
	var table := [0.74, 0.83, 0.91, 0.97]
	return float(table[clampi(t, 0, 3)])


func get_spin_torque() -> float:
	var t := get_tier("trim")
	var table := [28.0, 33.0, 38.0, 44.0]
	return float(table[clampi(t, 0, 3)])


func has_hero_lut() -> bool:
	return get_tier("lut") >= 1


func get_cooling_mult() -> float:
	var t := get_tier("cooling")
	var table := [1.00, 1.45, 1.90, 2.40]
	return float(table[clampi(t, 0, 3)])


func get_heat_buildup_mult() -> float:
	var t := get_tier("cooling")
	var table := [1.00, 0.82, 0.65, 0.50]
	return float(table[clampi(t, 0, 3)])


func apply_to_systems(field: MagnetoField, hazards: Node3D) -> Dictionary:
	var max_str := get_max_field_strength()
	var trim_val := get_trim_assist()
	var lut_on := has_hero_lut()
	if field != null:
		field.strength = max_str
		field.com_trim_assist = trim_val
		if lut_on and field.lut_path == "":
			field.lut_path = "res://addons/magnetoforce/hero_cylinder.lut"
		elif not lut_on and field.lut_path != "":
			field.lut_path = ""
	if hazards != null:
		hazards.set("cooling_rate_mult", get_cooling_mult())
		hazards.set("heat_buildup_mult", get_heat_buildup_mult())
	return {
		"max_strength": max_str,
		"drive_speed": get_drive_speed(),
		"com_trim_assist": trim_val,
		"spin_torque": get_spin_torque(),
		"hero_lut": lut_on,
		"cooling_mult": get_cooling_mult()
	}


func reset_for_testing() -> void:
	_session_store["banked_credits"] = 0
	_session_store["lifetime_credits"] = 0
	_session_store["runs_completed"] = 0
	_session_store["tiers"] = {
		"solenoid": 0,
		"trim": 0,
		"lut": 0,
		"cooling": 0
	}


func serialize_to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "banked_credits", get_banked_credits())
	cfg.set_value("profile", "lifetime_credits", get_lifetime_credits())
	cfg.set_value("profile", "runs_completed", get_runs_completed())
	for uid: String in UPGRADE_ORDER:
		cfg.set_value("upgrades", uid, get_tier(uid))
	return cfg


func deserialize_from_config(cfg: ConfigFile) -> void:
	_session_store["banked_credits"] = int(cfg.get_value("profile", "banked_credits", 0))
	_session_store["lifetime_credits"] = int(cfg.get_value("profile", "lifetime_credits", 0))
	_session_store["runs_completed"] = int(cfg.get_value("profile", "runs_completed", 0))
	var tiers: Dictionary = _session_store["tiers"]
	for uid: String in UPGRADE_ORDER:
		var max_t := int(UPGRADE_CATALOG[uid]["max_tier"])
		tiers[uid] = clampi(int(cfg.get_value("upgrades", uid, 0)), 0, max_t)


func _load_from_disk() -> void:
	_session_store["loaded_from_disk"] = true
	if is_headless or not FileAccess.file_exists(SAVE_PATH):
		return
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		deserialize_from_config(cfg)


func _save_to_disk() -> void:
	if is_headless:
		return
	var cfg := serialize_to_config()
	cfg.save(SAVE_PATH)


func refresh_ui() -> void:
	if label == null:
		return
	var lines := PackedStringArray([
		"======================================================================",
		"         MAGNETOCORE SALVAGE WORKSHOP & CORE UPGRADE HANGAR           ",
		"======================================================================",
		"Banked Salvage : %d CR   |   Lifetime Haul : %d CR   |   Heists : %d" % [
			get_banked_credits(), get_lifetime_credits(), get_runs_completed()
		],
		"Active Core    : Field %.0f%% | Drive %.1f | Trim %.0f%% | Spin %.0f | LUT: %s | Cooling %.2fx" % [
			get_max_field_strength() * 100.0,
			get_drive_speed(),
			get_trim_assist() * 100.0,
			get_spin_torque(),
			"EQUIPPED" if has_hero_lut() else "STANDARD",
			get_cooling_mult()
		],
		"----------------------------------------------------------------------"
	])

	for uid: String in UPGRADE_ORDER:
		var entry: Dictionary = UPGRADE_CATALOG[uid]
		var t := get_tier(uid)
		var max_t := int(entry["max_tier"])
		var cost := get_next_cost(uid)
		var cost_str := ("[%s] Buy: %d CR" % [String(entry["key"]), cost]) if cost >= 0 else "[MAXED]"
		lines.append("[%s] %-28s | Tier %d/%d | %s" % [
			String(entry["key"]), String(entry["title"]), t, max_t, cost_str
		])
		lines.append("    -> %s" % String(entry["desc"]))

	lines.append("----------------------------------------------------------------------")
	if status_flash != "":
		lines.append("Workshop Log   : %s" % status_flash)
	lines.append("Controls       : [1-4] Purchase Upgrade | [U / Esc] Close Hangar | [F5] Switch Facility / Sandbox")
	label.text = "\n".join(lines)
