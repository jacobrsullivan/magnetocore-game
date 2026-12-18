# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Layer 1 (60 Hz Motor Skills) + Layer 2 (Synthetic Player Personas) (`addons/magneto_playtester/`).
##
## Drives any `MagnetoForce` game exclusively through genuine PR-2 physical inputs
## (linear drive force, yaw spin torque, 3D dipole tilt, polarity flip, 3x pulse,
## AC resonance mode, and Cold-Core stealth) — zero teleportation.

const PERSONA_PRESETS := {
	"skirmisher": {
		"label": "Skirmisher (Tactical Speedrunner)",
		"target_clump_count": 5,
		"scavenge_radius": 4.2,
		"use_stealth": true,
		"use_dipole_tilt": true,
		"use_ac_mode": true,
		"use_polarity_flip": true,
		"use_pulse": true,
		"use_whip_spin": true,
		"use_eddy_brake": true,
		"use_scavenge": true,
		"drive_gain": 1.00,
		"random_flip_prob": 0.0,
		"aim_noise": 0.04
	},
	"hoarder": {
		"label": "Hoarder (Heavy Siege Clump Stress-Tester)",
		"target_clump_count": 12,
		"scavenge_radius": 6.2,
		"use_stealth": true,
		"use_dipole_tilt": true,
		"use_ac_mode": true,
		"use_polarity_flip": true,
		"use_pulse": true,
		"use_whip_spin": true,
		"use_eddy_brake": true,
		"use_scavenge": true,
		"drive_gain": 1.00,
		"random_flip_prob": 0.0,
		"aim_noise": 0.08
	},
	"novice": {
		"label": "Novice (No Stealth / No Tilt / Reactive Flips)",
		"target_clump_count": 3,
		"scavenge_radius": 3.5,
		"use_stealth": false,
		"use_dipole_tilt": false,
		"use_ac_mode": true,
		"use_polarity_flip": true,
		"use_pulse": true,
		"use_whip_spin": true,
		"use_eddy_brake": true,
		"use_scavenge": true,
		"drive_gain": 0.90,
		"random_flip_prob": 0.014,
		"aim_noise": 0.28
	}
}

var persona_id: String = "skirmisher"
var config: Dictionary = {}
var ablate_verb: String = ""
var rng := RandomNumberGenerator.new()

# Live decision & FSM state exposed to HUD and TelemetryCritic
var active_skill: String = "Idle"
var active_objective_id: String = "none"
var commanded_drive_xz: Vector2 = Vector2.ZERO
var intentional_release_timer: float = 0.0
var intentional_flip_timer: float = 0.0

var _tick: int = 0
var _stall_ticks: int = 0
var _unstuck_ticks: int = 0
var _unstuck_dir: Vector2 = Vector2.ZERO
var _railgun_hold_ticks: int = 0
var _whip_release_ticks: int = 0
var _pulse_cooldown: int = 0
var _verb_attempt_ticks: int = 0
var _seed_dock_ticks: int = 0
var _last_obj_id: String = ""


func configure(p_persona_id: String, seed_val: int = 1337, p_ablate_verb: String = "") -> void:
	persona_id = p_persona_id if PERSONA_PRESETS.has(p_persona_id) else "skirmisher"
	config = (PERSONA_PRESETS[persona_id] as Dictionary).duplicate(true)
	ablate_verb = p_ablate_verb
	rng.seed = seed_val

	if ablate_verb == "no_stealth":
		config["use_stealth"] = false
	elif ablate_verb == "no_polarity_flip":
		config["use_polarity_flip"] = false
	elif ablate_verb == "no_ac":
		config["use_ac_mode"] = false
	elif ablate_verb == "no_tilt":
		config["use_dipole_tilt"] = false
	elif ablate_verb == "no_pulse":
		config["use_pulse"] = false
	elif ablate_verb == "no_whip_spin":
		config["use_whip_spin"] = false
	elif ablate_verb == "no_eddy_brake":
		config["use_eddy_brake"] = false
	elif ablate_verb == "no_scavenge":
		config["use_scavenge"] = false
		config["target_clump_count"] = 0

	_tick = 0
	_stall_ticks = 0
	_unstuck_ticks = 0
	_railgun_hold_ticks = 0
	_whip_release_ticks = 0
	_pulse_cooldown = 0
	_verb_attempt_ticks = 0
	_seed_dock_ticks = 0
	_last_obj_id = ""
	intentional_release_timer = 0.0
	intentional_flip_timer = 0.0


func is_release_intentional() -> bool:
	return intentional_release_timer > 0.0 or intentional_flip_timer > 0.0


func step(obs: Dictionary, delta: float) -> Dictionary:
	_tick += 1
	if _pulse_cooldown > 0:
		_pulse_cooldown -= 1
	if intentional_release_timer > 0.0:
		intentional_release_timer = maxf(0.0, intentional_release_timer - delta)
	if intentional_flip_timer > 0.0:
		intentional_flip_timer = maxf(0.0, intentional_flip_timer - delta)

	var ctrl := {
		"drive_xz": Vector2.ZERO,
		"spin_yaw": 0.0,
		"tilt_target": Vector2.ZERO,
		"field_enabled": true,
		"polarity": 1,
		"mode": 0,
		"ac_freq": 6.0,
		"strength": 1.0,
		"trigger_pulse": false
	}

	if obs.is_empty() or not obs.has("core"):
		commanded_drive_xz = Vector2.ZERO
		return ctrl

	var c_obs: Dictionary = obs["core"]
	var c_pos: Vector3 = c_obs["pos"]
	var horiz_speed: float = float(c_obs["horiz_speed"])
	var latched_count: int = int(c_obs["latched_count"])
	var nearest: Array = obs["nearest_bodies"]
	var terrain: Dictionary = obs["terrain"]

	# 1. Pick highest-priority incomplete objective
	var obj := _select_active_objective(obs.get("objectives", []), c_pos)
	var obj_id := String(obj.get("id", "explore"))
	if obj_id != _last_obj_id:
		_last_obj_id = obj_id
		_verb_attempt_ticks = 0
		_seed_dock_ticks = 0
	else:
		_verb_attempt_ticks += 1
	active_objective_id = obj_id

	# 2. Hold active sub-second release windows (Polarity Railgun / Centrifugal Whip)
	if _railgun_hold_ticks > 0:
		_railgun_hold_ticks -= 1
		active_skill = "AimPolarityRailgun(Fire)"
		var t_pos: Vector3 = obj.get("target_pos", c_pos + Vector3.FORWARD)
		var hold_pos: Vector3 = obj.get("secondary_pos", t_pos)
		var hold_stop := 0.25 if obj.has("secondary_pos") else 2.2
		ctrl["polarity"] = -1
		ctrl["field_enabled"] = true
		ctrl["mode"] = 0
		ctrl["tilt_target"] = _compute_tilt_toward(c_pos, t_pos)
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], hold_pos, terrain, hold_stop)
		commanded_drive_xz = ctrl["drive_xz"]
		return ctrl

	if _whip_release_ticks > 0:
		_whip_release_ticks -= 1
		active_skill = "SpinCentrifugalWhip(Release)"
		ctrl["field_enabled"] = false
		intentional_release_timer = 0.65
		var t_pos2: Vector3 = obj.get("target_pos", c_pos)
		ctrl["drive_xz"] = -_dir_xz(c_pos, t_pos2) * 0.4
		commanded_drive_xz = ctrl["drive_xz"]
		return ctrl

	# 3. Opportunistic Hoarder / Pre-Objective Scavenging
	var want_clump := int(config["target_clump_count"]) if bool(config.get("use_scavenge", true)) else 0
	var verb := String(obj.get("verb", "navigate"))
	var strict_rail := (verb == "railgun" and bool(obj.get("strict_chasm", false)))
	var allow_scavenge := bool(config.get("use_scavenge", true)) and not strict_rail and (
		verb not in ["stealth_mine", "ac_lock", "extract", "eddy_shaft", "eddy_cool", "shed_duct", "hoist_climb", "caged_aniso"]
	)
	if allow_scavenge and latched_count < want_clump and _verb_attempt_ticks < 160:
		var free_mod := _find_latchable_module(nearest, -1, float(config["scavenge_radius"]), false, c_pos.y)
		if not free_mod.is_empty():
			active_skill = "ScavengeMaterial(%s)" % String(free_mod.get("prefab_id", "module"))
			ctrl["field_enabled"] = true
			ctrl["polarity"] = 1
			ctrl["mode"] = 0
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], free_mod["pos"], terrain, 0.15)
			_apply_unstuck_if_stalled(ctrl, horiz_speed, latched_count)
			_apply_novice_noise(ctrl)
			commanded_drive_xz = ctrl["drive_xz"]
			return ctrl

	# 4. Dispatch to the 7 Physics Motor Skills based on objective verb
	var target_pos: Vector3 = obj.get("target_pos", Vector3.ZERO)
	var secondary_pos: Vector3 = obj.get("secondary_pos", target_pos)

	match verb:
		"railgun":
			_skill_polarity_railgun(ctrl, c_obs, nearest, terrain, target_pos, obj)
		"whip":
			_skill_centrifugal_whip(ctrl, c_obs, nearest, terrain, target_pos, obj)
		"aniso":
			_skill_anisotropic_align(ctrl, c_obs, terrain, target_pos)
		"caged_aniso":
			_skill_caged_aniso_align(ctrl, c_obs, terrain, target_pos, secondary_pos)
		"eddy", "eddy_shaft":
			_skill_eddy_brake(ctrl, c_obs, terrain, target_pos, verb == "eddy_shaft")
		"eddy_cool":
			_skill_eddy_cool_payload(ctrl, c_obs, nearest, terrain, target_pos, secondary_pos)
		"ac_lock":
			_skill_ac_resonance(ctrl, c_obs, terrain, target_pos)
		"stealth_mine":
			_skill_cold_core_stealth(ctrl, c_obs, terrain, target_pos, secondary_pos)
		"ballast_plate":
			_skill_ballast_plate(ctrl, c_obs, nearest, terrain, target_pos, obj)
		"shed_duct":
			_skill_shed_duct(ctrl, c_obs, terrain, target_pos, secondary_pos)
		"hoist_climb":
			_skill_hoist_climb(ctrl, c_obs, nearest, terrain, target_pos, secondary_pos)
		"extract":
			_skill_extract_payload(ctrl, c_obs, nearest, terrain, target_pos, secondary_pos)
		_:
			active_skill = "RollTo"
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 0.35)

	_apply_unstuck_if_stalled(ctrl, horiz_speed, latched_count)
	_apply_novice_noise(ctrl)
	commanded_drive_xz = ctrl["drive_xz"]
	return ctrl


func _skill_polarity_railgun(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	target_pos: Vector3,
	obj: Dictionary = {}
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var dist := c_pos.distance_to(target_pos)
	var latched_mags := _count_latched_by_material(nearest, 2)
	var strict_chasm := bool(obj.get("strict_chasm", false))
	var standoff := float(obj.get("standoff_dist", 1.95))
	var fire_range := float(obj.get("fire_range", 3.25))

	# Need at least 1 latched PermanentMagnet dart (unless no_scavenge is ablated)
	if latched_mags == 0 and bool(config.get("use_scavenge", true)) and (strict_chasm or _verb_attempt_ticks < 210):
		var free_dart := _find_latchable_module(nearest, 2, 8.5, false, c_pos.y)
		if not free_dart.is_empty():
			active_skill = "ScavengeMaterial(rail_dart)"
			ctrl["polarity"] = 1
			ctrl["field_enabled"] = true
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], free_dart["pos"], terrain, 0.15)
			return

	if not bool(config["use_polarity_flip"]) or (not strict_chasm and latched_mags == 0 and _verb_attempt_ticks >= 210):
		# Ablated polarity flip or out of darts: fallback to Centrifugal Whip / Kinetic Ram
		_skill_centrifugal_whip(ctrl, c_obs, nearest, terrain, target_pos, obj)
		return

	active_skill = "AimPolarityRailgun"
	ctrl["tilt_target"] = _compute_tilt_toward(c_pos, target_pos)
	var aim_spot: Vector3 = obj.get("secondary_pos", target_pos)
	if obj.has("secondary_pos"):
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], aim_spot, terrain, 0.25)
	else:
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, standoff)

	var ready_to_fire := (c_pos.distance_to(aim_spot) < 1.35) if obj.has("secondary_pos") else (dist < fire_range)
	if ready_to_fire and latched_mags > 0 and _pulse_cooldown == 0:
		ctrl["polarity"] = -1
		ctrl["trigger_pulse"] = bool(config.get("use_pulse", true))
		_pulse_cooldown = 36
		_railgun_hold_ticks = 22
		intentional_flip_timer = 0.75


func _skill_centrifugal_whip(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	target_pos: Vector3,
	obj: Dictionary = {}
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var latched_count := int(c_obs["latched_count"])
	var yaw_spin := absf(float(c_obs["yaw_spin"]))
	var dist := c_pos.distance_to(target_pos)
	var allow_volatile := bool(obj.get("prefer_volatile", false))
	var min_weights := int(obj.get("min_whip_modules", 2))
	var has_latched_volatile := false
	if allow_volatile:
		for item_lv in nearest:
			var elv: Dictionary = item_lv
			if bool(elv.get("is_latched", false)) and bool(elv.get("is_volatile", false)):
				has_latched_volatile = true
				break

	var need_weight := (latched_count < min_weights) or (allow_volatile and not has_latched_volatile)
	if (latched_count == 0 or (need_weight and _verb_attempt_ticks < 240)) and bool(config.get("use_scavenge", true)):
		var weight := _find_latchable_module(nearest, 1, 8.5, allow_volatile, c_pos.y)
		if not weight.is_empty() and (latched_count < min_weights or bool(weight.get("is_volatile", false))):
			active_skill = "ScavengeMaterial(whip_weight)"
			ctrl["field_enabled"] = true
			ctrl["polarity"] = 1
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], weight["pos"], terrain, 0.15)
			return

	active_skill = "SpinCentrifugalWhip"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	var spin_dir := -1.0 if c_pos.x > 1.8 else 1.0
	ctrl["spin_yaw"] = spin_dir if bool(config.get("use_whip_spin", true)) else 0.0

	var standoff := float(obj.get("standoff_dist", 1.75))
	var release_range := float(obj.get("release_range", 2.65))
	var req_spin := float(obj.get("required_spin", 4.0))
	var stage_pos: Vector3 = obj.get("secondary_pos", target_pos)
	if obj.has("secondary_pos") and c_pos.distance_to(stage_pos) > 1.35 and dist > release_range:
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], stage_pos, terrain, 0.35)
		return
	var tangent := Vector2(-(target_pos.z - c_pos.z), target_pos.x - c_pos.x).normalized()
	if bool(config.get("use_whip_spin", true)) and yaw_spin < req_spin and dist < (release_range + 0.4):
		# Orbit at safe standoff while building angular velocity omega (avoids head-on wall slam)
		ctrl["drive_xz"] = tangent * 0.65 + _dir_xz(c_pos, stage_pos) * 0.35
	else:
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, standoff)

	if bool(config.get("use_stealth", true)):
		var spin_ok := (yaw_spin >= req_spin) if bool(config.get("use_whip_spin", true)) else (dist < standoff + 0.35)
		if (dist < release_range and spin_ok) or (not bool(config.get("use_whip_spin", true)) and dist < (standoff + 0.25)):
			ctrl["field_enabled"] = false
			_whip_release_ticks = 18
			intentional_release_timer = 0.65


func _skill_anisotropic_align(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	target_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var dist := c_pos.distance_to(target_pos)
	active_skill = "AnisoTorqueAlign"
	ctrl["field_enabled"] = true
	ctrl["mode"] = 0
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 1.45)
	if bool(config["use_dipole_tilt"]):
		ctrl["tilt_target"] = Vector2(sin(float(_tick) * 0.12) * 0.95, cos(float(_tick) * 0.12) * 0.95)
	if dist < 2.4 and _pulse_cooldown == 0 and bool(config.get("use_pulse", true)):
		ctrl["trigger_pulse"] = true
		_pulse_cooldown = 45


func _skill_caged_aniso_align(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	girder_pos: Vector3,
	standoff_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	active_skill = "CagedAnisoTiltAlign"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	ctrl["mode"] = 0
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], standoff_pos, terrain, 0.22)
	if bool(config.get("use_dipole_tilt", true)):
		# Project strong horizontal dipole flux across the equatorial cage gap toward North (-Z)
		ctrl["tilt_target"] = Vector2(-1.10, 0.0)
	if c_pos.distance_to(girder_pos) < 2.5 and _pulse_cooldown == 0 and bool(config.get("use_pulse", true)):
		ctrl["trigger_pulse"] = true
		_pulse_cooldown = 40


func _skill_eddy_brake(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	target_pos: Vector3,
	is_vertical_shaft: bool = false
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	active_skill = "EddyBrakeDescent"
	var eddy_on := bool(config.get("use_eddy_brake", true))
	if is_vertical_shaft and not eddy_on:
		# Ablated eddy brake: plunges down vertical shaft with Core field dark (unbraked free-fall)!
		ctrl["field_enabled"] = false
		intentional_release_timer = 0.35
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 0.2)
		return
	ctrl["field_enabled"] = true
	ctrl["mode"] = 0
	if bool(config["use_dipole_tilt"]):
		ctrl["tilt_target"] = Vector2(0.85, 0.0)
	# Sweep across the copper coil / drop-shaft zone to induce Lorentz eddy drag
	var sweep := Vector3(sin(float(_tick) * 0.08) * 0.95, 0.0, cos(float(_tick) * 0.06) * 0.45)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos + sweep, terrain, 0.15)


func _skill_eddy_cool_payload(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	coil_bank_pos: Vector3,
	seed_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var seed_latched := false
	for entry in nearest:
		var e: Dictionary = entry
		if String(e.get("prefab_id", "")) == "reactor_seed" and bool(e.get("is_latched", false)):
			seed_latched = true
			break
	if not seed_latched and c_pos.distance_to(seed_pos) > 0.85:
		active_skill = "ScavengeMaterial(reactor_seed)"
		ctrl["field_enabled"] = true
		ctrl["polarity"] = 1
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], seed_pos, terrain, 0.18)
		return
	if not bool(config.get("use_eddy_brake", true)):
		# Ablated eddy cooling: skips CopperEddyCoil station and holds away from coils!
		active_skill = "SkipEddyCooling(Ablated)"
		ctrl["field_enabled"] = true
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], seed_pos, terrain, 0.35)
		return
	active_skill = "EddyThermalCoolRun"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	if bool(config.get("use_dipole_tilt", true)):
		ctrl["tilt_target"] = Vector2(0.75, 0.0)
	var sweep := Vector3(sin(float(_tick) * 0.12) * 1.15, 0.0, cos(float(_tick) * 0.09) * 0.40)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], coil_bank_pos + sweep, terrain, 0.12)


func _skill_ballast_plate(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	plate_pos: Vector3,
	obj: Dictionary
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var cur_mass := float(c_obs["mass"])
	var req_mass := float(obj.get("required_mass_kg", 29.0))
	if cur_mass < req_mass and bool(config.get("use_scavenge", true)):
		var free_ferro := _find_latchable_module(nearest, 1, 9.5)
		if not free_ferro.is_empty():
			active_skill = "ScavengeMaterial(ballast_ferro)"
			ctrl["field_enabled"] = true
			ctrl["polarity"] = 1
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], free_ferro["pos"], terrain, 0.15)
			return
	active_skill = "LoadBallastPlate"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], plate_pos, terrain, 0.20)


func _skill_shed_duct(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	duct_exit_pos: Vector3,
	duct_entry_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var latched_count := int(c_obs["latched_count"])
	active_skill = "ShedArmorDuct"
	if latched_count > 0 and bool(config.get("use_stealth", true)):
		ctrl["field_enabled"] = false
		intentional_release_timer = 0.45
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], duct_entry_pos, terrain, 0.25)
		return
	if bool(config.get("use_stealth", true)) and c_pos.distance_to(duct_entry_pos) < 2.2:
		ctrl["field_enabled"] = false
		intentional_release_timer = 0.35
	else:
		ctrl["field_enabled"] = true
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], duct_exit_pos, terrain, 0.25, true)


func _skill_hoist_climb(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	pad_pos: Vector3,
	seed_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	if seed_pos != pad_pos:
		var seed_latched := false
		for entry in nearest:
			var e: Dictionary = entry
			if String(e.get("prefab_id", "")) == "reactor_seed" and bool(e.get("is_latched", false)):
				seed_latched = true
				break
		if not seed_latched:
			if c_pos.distance_to(seed_pos) < 1.45:
				_seed_dock_ticks += 1
			if _seed_dock_ticks >= 35 and int(c_obs["latched_count"]) > 0 and bool(config.get("use_stealth", true)):
				_seed_dock_ticks = -75
				active_skill = "ClearDockingSlot(reactor_seed)"
				ctrl["field_enabled"] = false
				_whip_release_ticks = 10
				intentional_release_timer = 0.45
				return
			active_skill = "ScavengeMaterial(reactor_seed)"
			ctrl["field_enabled"] = true
			ctrl["polarity"] = 1
			if bool(config.get("use_dipole_tilt", true)):
				ctrl["tilt_target"] = Vector2(-1.05, 0.0)
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], seed_pos, terrain, 0.05, true)
			return
	active_skill = "MagHoistClimb"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	ctrl["mode"] = 0
	if bool(config.get("use_dipole_tilt", true)):
		ctrl["tilt_target"] = Vector2(-1.05, 0.0)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], pad_pos, terrain, 0.22, true)


func _skill_ac_resonance(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	target_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var dist := c_pos.distance_to(target_pos)
	active_skill = "ACResonanceSpin"
	ctrl["field_enabled"] = true
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 1.35)
	if dist < 2.5 and bool(config["use_ac_mode"]):
		ctrl["mode"] = 2
		ctrl["ac_freq"] = 6.0
		intentional_flip_timer = 0.35
		if bool(config["use_dipole_tilt"]):
			ctrl["tilt_target"] = _compute_tilt_toward(c_pos, target_pos)


func _skill_cold_core_stealth(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	mine_pos: Vector3,
	lure_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var dist_mine := c_pos.distance_to(mine_pos)
	active_skill = "ColdCoreStealthPass"

	if bool(config["use_stealth"]) and dist_mine < 3.6:
		ctrl["field_enabled"] = false
		intentional_release_timer = 0.35
		# Approach from the Lure side so we nudge the Pairwise Lure within <0.85m of the Mine while dark!
		var lure_to_mine := lure_pos.distance_to(mine_pos)
		if lure_to_mine <= 0.85:
			var hold_spot := lure_pos + (lure_pos - mine_pos).normalized() * 0.85
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], hold_spot, terrain, 0.25)
		else:
			var push_behind_lure := lure_pos + (lure_pos - mine_pos).normalized() * 0.55
			var target := push_behind_lure if c_pos.distance_to(lure_pos) > 0.85 else (lure_pos.lerp(mine_pos, 0.68))
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target, terrain, 0.08)
	else:
		# Novice or ablated stealth: drives straight toward mine/lure with Core field ACTIVE!
		ctrl["field_enabled"] = true
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], mine_pos.lerp(lure_pos, 0.5), terrain, 0.2)


func _skill_extract_payload(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	pad_pos: Vector3,
	seed_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	# Check if ReactorSeed is already latched or nearby
	var seed_latched := false
	for entry in nearest:
		var e: Dictionary = entry
		if String(e.get("prefab_id", "")) == "reactor_seed" and bool(e.get("is_latched", false)):
			seed_latched = true
			break

	if not seed_latched and c_pos.distance_to(seed_pos) > 0.95 and _verb_attempt_ticks < 180:
		active_skill = "ScavengeMaterial(reactor_seed)"
		ctrl["field_enabled"] = true
		ctrl["polarity"] = 1
		ctrl["mode"] = 0
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], seed_pos, terrain, 0.2)
		return

	active_skill = "RollTo(ExtractionPad)"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	ctrl["mode"] = 0
	if bool(config["use_dipole_tilt"]) and pad_pos.y > c_pos.y + 0.25:
		# Tilt dipole upward to couple with overhead Mag-Hoist emitter on 3D ramps
		ctrl["tilt_target"] = Vector2(0.0, 0.0)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], pad_pos, terrain, 0.25, true)


func _select_active_objective(objectives: Array, c_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 1e9
	for item in objectives:
		var o: Dictionary = item
		if bool(o.get("completed", false)):
			continue
		var prio := float(o.get("priority", 5))
		var t_pos: Vector3 = o.get("target_pos", c_pos)
		var score := prio * 100.0 + c_pos.distance_to(t_pos)
		if score < best_score:
			best_score = score
			best = o
	return best


func _find_latchable_module(
	nearest: Array,
	req_material: int,
	max_dist: float,
	allow_volatile: bool = false,
	ref_y: float = -999.0
) -> Dictionary:
	if allow_volatile:
		for item_v in nearest:
			var ev: Dictionary = item_v
			if bool(ev.get("is_latched", false)) or not bool(ev.get("can_latch", false)):
				continue
			if ref_y > -900.0 and float((ev["pos"] as Vector3).y) < ref_y - 0.95:
				continue
			if float(ev.get("dist", 99.0)) <= max_dist and bool(ev.get("is_volatile", false)):
				return ev
	for item in nearest:
		var e: Dictionary = item
		if bool(e.get("is_latched", false)) or not bool(e.get("can_latch", false)):
			continue
		if ref_y > -900.0 and float((e["pos"] as Vector3).y) < ref_y - 0.95:
			continue
		if float(e.get("dist", 99.0)) > max_dist:
			continue
		if req_material >= 0 and int(e.get("material_class", -1)) != req_material:
			continue
		if not allow_volatile and bool(e.get("is_volatile", false)) and persona_id == "skirmisher" and req_material == 1:
			continue
		return e
	return {}


func _count_latched_by_material(nearest: Array, mat_cls: int) -> int:
	var cnt := 0
	for item in nearest:
		var e: Dictionary = item
		if bool(e.get("is_latched", false)) and int(e.get("material_class", -1)) == mat_cls:
			cnt += 1
	return cnt


func _dir_xz(from_pos: Vector3, to_pos: Vector3) -> Vector2:
	var d := Vector2(to_pos.x - from_pos.x, to_pos.z - from_pos.z)
	return d.normalized() if d.length_squared() > 1e-5 else Vector2.ZERO


func _drive_toward(
	c_pos: Vector3,
	c_vel: Vector3,
	target_pos: Vector3,
	terrain: Dictionary,
	stop_dist: float,
	climbing_ramp: bool = false
) -> Vector2:
	var to_xz := Vector2(target_pos.x - c_pos.x, target_pos.z - c_pos.z)
	var dist_xz := to_xz.length()
	var vel_xz := Vector2(c_vel.x, c_vel.z)

	var desired := Vector2.ZERO
	if dist_xz > stop_dist:
		var speed_factor := clampf((dist_xz - stop_dist) / 1.1, 0.45, 1.0)
		if climbing_ramp:
			speed_factor = 1.0
		desired = (to_xz / maxf(dist_xz, 0.001)) * speed_factor
	elif dist_xz < stop_dist * 0.72 and stop_dist > 0.8:
		desired = -(to_xz / maxf(dist_xz, 0.001)) * 0.45
	else:
		desired = -vel_xz * 0.22

	if not climbing_ramp:
		var repel: Vector2 = terrain.get("repel_vec", Vector2.ZERO)
		desired += repel * 0.35

	var gain := float(config.get("drive_gain", 1.0))
	if desired.length() > 1.0:
		desired = desired.normalized()
	return desired * gain


func _compute_tilt_toward(c_pos: Vector3, target_pos: Vector3) -> Vector2:
	if not bool(config.get("use_dipole_tilt", true)):
		return Vector2.ZERO
	var dir := _dir_xz(c_pos, target_pos)
	# Map XZ target direction onto (pitch, roll) Euler basis tilt
	return Vector2(clampf(dir.y * 0.95, -1.1, 1.1), clampf(-dir.x * 0.95, -1.1, 1.1))


func _apply_unstuck_if_stalled(ctrl: Dictionary, horiz_speed: float, latched_count: int) -> void:
	var cmd: Vector2 = ctrl["drive_xz"]
	if _unstuck_ticks > 0:
		_unstuck_ticks -= 1
		ctrl["drive_xz"] = _unstuck_dir
		# Skirmisher sheds oversized clump if jammed in a narrow gate; Hoarder stubbornly holds!
		if latched_count >= 6 and persona_id != "hoarder" and _unstuck_ticks > 12:
			ctrl["field_enabled"] = false
			intentional_release_timer = 0.3
		return

	if cmd.length() > 0.65 and horiz_speed < 0.20:
		_stall_ticks += 1
		if _stall_ticks >= 42:
			_stall_ticks = 0
			_unstuck_ticks = 22
			var side := 1.0 if (rng.randf() > 0.5) else -1.0
			var perp := Vector2(-cmd.y * side, cmd.x * side).normalized()
			_unstuck_dir = (-cmd.normalized() * 0.65 + perp * 0.75).normalized()
	else:
		_stall_ticks = maxi(0, _stall_ticks - 2)


func _apply_novice_noise(ctrl: Dictionary) -> void:
	var noise := float(config.get("aim_noise", 0.0))
	if noise > 0.01:
		var cmd: Vector2 = ctrl["drive_xz"]
		if cmd.length_squared() > 0.02:
			ctrl["drive_xz"] = cmd.rotated(rng.randf_range(-noise, noise))
	var flip_p := float(config.get("random_flip_prob", 0.0))
	if flip_p > 0.0 and rng.randf() < flip_p:
		ctrl["polarity"] = -1 if int(ctrl["polarity"]) > 0 else 1
		intentional_flip_timer = 0.25
