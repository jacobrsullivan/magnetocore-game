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

	_tick = 0
	_stall_ticks = 0
	_unstuck_ticks = 0
	_railgun_hold_ticks = 0
	_whip_release_ticks = 0
	_pulse_cooldown = 0
	_verb_attempt_ticks = 0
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
	else:
		_verb_attempt_ticks += 1
	active_objective_id = obj_id

	# 2. Hold active sub-second release windows (Polarity Railgun / Centrifugal Whip)
	if _railgun_hold_ticks > 0:
		_railgun_hold_ticks -= 1
		active_skill = "AimPolarityRailgun(Fire)"
		var t_pos: Vector3 = obj.get("target_pos", c_pos + Vector3.FORWARD)
		ctrl["polarity"] = -1
		ctrl["field_enabled"] = true
		ctrl["mode"] = 0
		ctrl["tilt_target"] = _compute_tilt_toward(c_pos, t_pos)
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], t_pos, terrain, 2.2)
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
	var want_clump := int(config["target_clump_count"])
	var verb := String(obj.get("verb", "navigate"))
	var allow_scavenge := verb not in ["stealth_mine", "ac_lock", "extract", "eddy_shaft"]
	if allow_scavenge and latched_count < want_clump and _verb_attempt_ticks < 160:
		var free_mod := _find_latchable_module(nearest, -1, float(config["scavenge_radius"]))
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
			_skill_polarity_railgun(ctrl, c_obs, nearest, terrain, target_pos)
		"whip":
			_skill_centrifugal_whip(ctrl, c_obs, nearest, terrain, target_pos)
		"aniso":
			_skill_anisotropic_align(ctrl, c_obs, terrain, target_pos)
		"eddy", "eddy_shaft":
			_skill_eddy_brake(ctrl, c_obs, terrain, target_pos)
		"ac_lock":
			_skill_ac_resonance(ctrl, c_obs, terrain, target_pos)
		"stealth_mine":
			_skill_cold_core_stealth(ctrl, c_obs, terrain, target_pos, secondary_pos)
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
	target_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var dist := c_pos.distance_to(target_pos)
	var latched_mags := _count_latched_by_material(nearest, 2)

	# Need at least 1 latched PermanentMagnet dart (or fallback to whip/ram after 210 ticks)
	if latched_mags == 0 and _verb_attempt_ticks < 210:
		var free_dart := _find_latchable_module(nearest, 2, 7.5)
		if not free_dart.is_empty():
			active_skill = "ScavengeMaterial(rail_dart)"
			ctrl["polarity"] = 1
			ctrl["field_enabled"] = true
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], free_dart["pos"], terrain, 0.15)
			return

	if not bool(config["use_polarity_flip"]) or (latched_mags == 0 and _verb_attempt_ticks >= 210):
		# Ablated polarity flip or out of darts: fallback to Centrifugal Whip / Kinetic Ram
		_skill_centrifugal_whip(ctrl, c_obs, nearest, terrain, target_pos)
		return

	active_skill = "AimPolarityRailgun"
	ctrl["tilt_target"] = _compute_tilt_toward(c_pos, target_pos)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 1.95)

	if dist < 3.05 and _pulse_cooldown == 0:
		ctrl["polarity"] = -1
		ctrl["trigger_pulse"] = true
		_pulse_cooldown = 36
		_railgun_hold_ticks = 22
		intentional_flip_timer = 0.75


func _skill_centrifugal_whip(
	ctrl: Dictionary,
	c_obs: Dictionary,
	nearest: Array,
	terrain: Dictionary,
	target_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	var latched_count := int(c_obs["latched_count"])
	var yaw_spin := absf(float(c_obs["yaw_spin"]))
	var dist := c_pos.distance_to(target_pos)

	if latched_count < 2 and _verb_attempt_ticks < 180:
		var weight := _find_latchable_module(nearest, 1, 8.0)
		if not weight.is_empty():
			active_skill = "ScavengeMaterial(whip_weight)"
			ctrl["field_enabled"] = true
			ctrl["polarity"] = 1
			ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], weight["pos"], terrain, 0.15)
			return

	active_skill = "SpinCentrifugalWhip"
	ctrl["field_enabled"] = true
	ctrl["polarity"] = 1
	ctrl["spin_yaw"] = 1.0

	var tangent := Vector2(-(target_pos.z - c_pos.z), target_pos.x - c_pos.x).normalized()
	if yaw_spin < 4.5 and dist < 2.85:
		# Orbit at safe standoff while building angular velocity omega (avoids head-on wall slam)
		ctrl["drive_xz"] = tangent * 0.80
	else:
		ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos, terrain, 1.75)

	if (dist < 2.65 and yaw_spin >= 4.0) or dist < 1.90:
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
	if dist < 2.4 and _pulse_cooldown == 0:
		ctrl["trigger_pulse"] = true
		_pulse_cooldown = 45


func _skill_eddy_brake(
	ctrl: Dictionary,
	c_obs: Dictionary,
	terrain: Dictionary,
	target_pos: Vector3
) -> void:
	var c_pos: Vector3 = c_obs["pos"]
	active_skill = "EddyBrakeDescent"
	ctrl["field_enabled"] = true
	ctrl["mode"] = 0
	if bool(config["use_dipole_tilt"]):
		ctrl["tilt_target"] = Vector2(0.85, 0.0)
	# Sweep across the copper coil / drop-shaft zone to induce Lorentz eddy drag
	var sweep := Vector3(sin(float(_tick) * 0.08) * 0.95, 0.0, cos(float(_tick) * 0.06) * 0.45)
	ctrl["drive_xz"] = _drive_toward(c_pos, c_obs["vel"], target_pos + sweep, terrain, 0.15)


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


func _find_latchable_module(nearest: Array, req_material: int, max_dist: float) -> Dictionary:
	for item in nearest:
		var e: Dictionary = item
		if bool(e.get("is_latched", false)) or not bool(e.get("can_latch", false)):
			continue
		if float(e.get("dist", 99.0)) > max_dist:
			continue
		if req_material >= 0 and int(e.get("material_class", -1)) != req_material:
			continue
		# Only Novice/Hoarder blindly grab fragile volatile canisters when scavenging armor
		if bool(e.get("is_volatile", false)) and persona_id == "skirmisher" and req_material == 1:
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
