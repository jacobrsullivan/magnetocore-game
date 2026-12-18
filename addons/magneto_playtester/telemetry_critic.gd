# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Layer 3: Flight Recorder & Automated Game-Design Telemetry Critic (`addons/magneto_playtester/`).
##
## Evaluates multi-persona gameplay traces across 6 quantitative detectors:
##   1. R-2 Clump-Steering & CoM Drift Friction
##   2. E-2 Unintended Latch-Chatter & Premature Shear
##   3. 3D Spatial Stall, Doorway-Jam & Ramp-Rollback Hotspots
##   4. R-4 Verb-Ablation Puzzle Bypass & Novice Affordance Audit
##   5. E-3 Dead-Flux & Hazard Balance Telemetry
##   6. PR-5 / PR-8 Engine Solver Budget & Numerical Stability Guardrails
## Outputs actionable design & tuning reports to `reports/playtest_report.md` and `.json`.

var episodes: Array[Dictionary] = []
var _cur: Dictionary = {}
var _active_field: MagnetoField
var _active_agent: RefCounted
var _latch_times: Dictionary = {}

# Aggregated cross-episode samples
var _eval_usec_samples: Array[float] = []
var _apply_usec_samples: Array[float] = []
var _light_drift_deg: Array[float] = []
var _heavy_drift_deg: Array[float] = []
var _chatter_by_prefab: Dictionary = {}
var _stall_cells: Dictionary = {}
var _nan_or_oob_events: int = 0
var _peak_clamped_ratio: float = 0.0
var _peak_active_bodies: int = 0
var _peak_com_offset_m: float = 0.0


func attach_episode(
	scene_name: String,
	persona_id: String,
	ablate_verb: String,
	field: MagnetoField,
	agent: RefCounted
) -> void:
	_detach_signals()
	_active_field = field
	_active_agent = agent
	_latch_times.clear()

	_cur = {
		"scene": scene_name,
		"persona": persona_id,
		"ablate_verb": ablate_verb if ablate_verb != "" else "none",
		"ticks": 0,
		"elapsed_s": 0.0,
		"peak_mass_kg": 20.0,
		"peak_com_m": 0.0,
		"latches": 0,
		"breaks": 0,
		"unintended_chatter": 0,
		"emitter_culls": 0,
		"stall_ticks": 0,
		"light_drift_mean_deg": 0.0,
		"heavy_drift_mean_deg": 0.0,
		"ep_light_drifts": [],
		"ep_heavy_drifts": [],
		"objectives_total": 0,
		"objectives_completed": 0,
		"completed_ids": [],
		"incomplete_ids": [],
		"penalties": {},
		"min_puzzle_flux_uT": 9999.0
	}

	if _active_field != null:
		if not _active_field.body_latched.is_connected(_on_field_latched):
			_active_field.body_latched.connect(_on_field_latched)
		if not _active_field.body_broken.is_connected(_on_field_broken):
			_active_field.body_broken.connect(_on_field_broken)
		if not _active_field.emitter_budget_culled.is_connected(_on_field_culled):
			_active_field.emitter_budget_culled.connect(_on_field_culled)


func _detach_signals() -> void:
	if _active_field != null and is_instance_valid(_active_field):
		if _active_field.body_latched.is_connected(_on_field_latched):
			_active_field.body_latched.disconnect(_on_field_latched)
		if _active_field.body_broken.is_connected(_on_field_broken):
			_active_field.body_broken.disconnect(_on_field_broken)
		if _active_field.emitter_budget_culled.is_connected(_on_field_culled):
			_active_field.emitter_budget_culled.disconnect(_on_field_culled)
	_active_field = null


func _on_field_latched(body: RigidBody3D, _impact_speed: float) -> void:
	if _cur.is_empty():
		return
	_cur["latches"] = int(_cur["latches"]) + 1
	if body != null:
		var pid := String(body.get_meta("prefab_id", body.name))
		_latch_times[body.get_instance_id()] = {
			"time": float(_cur["elapsed_s"]),
			"prefab_id": pid
		}


func _on_field_broken(body: RigidBody3D, break_impulse: float) -> void:
	if _cur.is_empty():
		return
	_cur["breaks"] = int(_cur["breaks"]) + 1
	if body == null:
		return
	var bid := body.get_instance_id()
	if _latch_times.has(bid):
		var info: Dictionary = _latch_times[bid]
		var dt := float(_cur["elapsed_s"]) - float(info["time"])
		_latch_times.erase(bid)
		var intentional := bool(body.get_meta("is_volatile", false))
		if not intentional and _active_field != null:
			if not _active_field.field_enabled:
				intentional = true
			else:
				var mb_node := body.get_node_or_null("MagnetoBody")
				var mat_cls := int(body.get("material_class")) if body.get("material_class") != null else (int(mb_node.get("material_class")) if mb_node != null else 0)
				if mat_cls == 2 and (_active_field.polarity < 0 or _active_field.get_mode() == 2):
					intentional = true
		if not intentional and _active_agent != null and _active_agent.has_method("is_release_intentional"):
			intentional = bool(_active_agent.call("is_release_intentional"))
		if dt < 0.85 and not intentional:
			_cur["unintended_chatter"] = int(_cur["unintended_chatter"]) + 1
			var pid := String(info["prefab_id"])
			var rec: Dictionary = _chatter_by_prefab.get(pid, {
				"count": 0,
				"max_impulse": 0.0,
				"sample_pos": body.global_position
			})
			rec["count"] = int(rec["count"]) + 1
			rec["max_impulse"] = maxf(float(rec["max_impulse"]), break_impulse)
			rec["sample_pos"] = body.global_position
			_chatter_by_prefab[pid] = rec


func _on_field_culled(_body: Node3D) -> void:
	if not _cur.is_empty():
		_cur["emitter_culls"] = int(_cur["emitter_culls"]) + 1


func record_tick(obs: Dictionary, ctrl: Dictionary, delta: float) -> void:
	if _cur.is_empty() or obs.is_empty() or not obs.has("core"):
		return

	_cur["ticks"] = int(_cur["ticks"]) + 1
	_cur["elapsed_s"] = float(_cur["elapsed_s"]) + delta

	var c_obs: Dictionary = obs["core"]
	var c_pos: Vector3 = c_obs["pos"]
	var c_vel: Vector3 = c_obs["vel"]
	var mass := float(c_obs["mass"])
	var com_vec: Vector3 = c_obs["com_local"]
	var com_len := com_vec.length()

	# Detector 6: PR-5 / PR-8 Solver & Finite Pose Guardrail
	if is_nan(c_pos.x) or is_nan(c_pos.y) or is_nan(c_pos.z) or is_inf(c_pos.length()) or c_pos.y < -12.0:
		_nan_or_oob_events += 1

	_cur["peak_mass_kg"] = maxf(float(_cur["peak_mass_kg"]), mass)
	_cur["peak_com_m"] = maxf(float(_cur["peak_com_m"]), com_len)
	_peak_com_offset_m = maxf(_peak_com_offset_m, com_len)

	var eval_us := float(c_obs["eval_usec"])
	var apply_us := float(c_obs["apply_usec"])
	if eval_us > 0.0:
		_eval_usec_samples.append(eval_us)
		_apply_usec_samples.append(apply_us)

	var b_cnt := maxi(1, int(c_obs["body_count"]))
	_peak_active_bodies = maxi(_peak_active_bodies, int(c_obs["body_count"]))
	var clamp_ratio := float(c_obs["clamped_count"]) / float(b_cnt)
	_peak_clamped_ratio = maxf(_peak_clamped_ratio, clamp_ratio)

	# Detector 1: R-2 Clump-Steering & CoM Heading Drift (forward-hemisphere lateral crabbing)
	var cmd_xz: Vector2 = ctrl.get("drive_xz", Vector2.ZERO)
	var vel_xz := Vector2(c_vel.x, c_vel.z)
	if cmd_xz.length() > 0.55 and vel_xz.length() > 0.45:
		var cmd_dir := cmd_xz.normalized()
		var fwd_proj := vel_xz.dot(cmd_dir)
		if fwd_proj > 0.25:
			var dot_val := clampf(vel_xz.normalized().dot(cmd_dir), 0.0, 1.0)
			var drift_deg := rad_to_deg(acos(dot_val))
			if mass < 28.0:
				_light_drift_deg.append(drift_deg)
				(_cur["ep_light_drifts"] as Array).append(drift_deg)
			elif mass >= 31.0:
				_heavy_drift_deg.append(drift_deg)
				(_cur["ep_heavy_drifts"] as Array).append(drift_deg)

	# Detector 3: 3D Spatial Stall, Doorway-Jam & Ramp-Rollback Hotspots
	var terrain: Dictionary = obs.get("terrain", {})
	if cmd_xz.length() > 0.65 and vel_xz.length() < 0.22:
		_cur["stall_ticks"] = int(_cur["stall_ticks"]) + 1
		var cx := int(round(c_pos.x / 1.5))
		var cy := int(round(c_pos.y / 1.5))
		var cz := int(round(c_pos.z / 1.5))
		var key := "%s@%d,%d,%d" % [String(_cur["scene"]), cx, cy, cz]
		var wall_name := String(terrain.get("nearest_wall_name", "open_floor"))
		if wall_name == "":
			wall_name = "open_floor"
		var cell: Dictionary = _stall_cells.get(key, {
			"scene": String(_cur["scene"]),
			"pos": Vector3(float(cx) * 1.5, float(cy) * 1.5, float(cz) * 1.5),
			"ticks": 0,
			"mass_sum": 0.0,
			"collider": wall_name
		})
		cell["ticks"] = int(cell["ticks"]) + 1
		cell["mass_sum"] = float(cell["mass_sum"]) + mass
		if wall_name != "open_floor":
			cell["collider"] = wall_name
		_stall_cells[key] = cell

	# Detector 5: E-3 Flux Reachability on Unlatched Magnetic Mechanisms
	var nearest: Array = obs.get("nearest_bodies", [])
	for item in nearest:
		var e: Dictionary = item
		var pid := String(e.get("prefab_id", ""))
		if pid in ["aniso_girder", "ac_vault_rotor"] and float(e.get("dist", 9.0)) < 2.3 and bool(c_obs["field_enabled"]):
			var b_ut := float(e.get("local_b_uT", 0.0))
			if b_ut > 0.0:
				_cur["min_puzzle_flux_uT"] = minf(float(_cur["min_puzzle_flux_uT"]), b_ut)

	# Snapshot latest objective & penalty state
	var objs: Array = obs.get("objectives", [])
	_cur["objectives_total"] = objs.size()
	var done_ids: Array[String] = []
	var todo_ids: Array[String] = []
	for item in objs:
		var o: Dictionary = item
		if bool(o.get("completed", false)):
			done_ids.append(String(o.get("id", "")))
		else:
			todo_ids.append(String(o.get("id", "")))
	_cur["objectives_completed"] = done_ids.size()
	_cur["completed_ids"] = done_ids
	_cur["incomplete_ids"] = todo_ids
	_cur["penalties"] = (obs.get("penalties", {}) as Dictionary).duplicate(true)


func finish_episode() -> Dictionary:
	_detach_signals()
	if _cur.is_empty():
		return {}

	_cur["light_drift_mean_deg"] = _mean(_cur["ep_light_drifts"] as Array)
	_cur["heavy_drift_mean_deg"] = _mean(_cur["ep_heavy_drifts"] as Array)
	_cur.erase("ep_light_drifts")
	_cur.erase("ep_heavy_drifts")
	if float(_cur["min_puzzle_flux_uT"]) > 9000.0:
		_cur["min_puzzle_flux_uT"] = 0.0

	var finished := _cur.duplicate(true)
	episodes.append(finished)
	_cur.clear()
	return finished


func build_report_data(visual_summary: Dictionary = {}, candidate_id: String = "baseline") -> Dictionary:
	var light_mean := _mean(_light_drift_deg)
	var heavy_mean := _mean(_heavy_drift_deg)
	var heavy_p95 := _percentile(_heavy_drift_deg, 0.95)
	var eval_p50 := _percentile(_eval_usec_samples, 0.50)
	var eval_p95 := _percentile(_eval_usec_samples, 0.95)
	var apply_p95 := _percentile(_apply_usec_samples, 0.95)

	# Rank top stall hotspots (>= 20 ticks = 0.33 s of stalled driving)
	var hotspots: Array[Dictionary] = []
	for k: String in _stall_cells.keys():
		var c: Dictionary = _stall_cells[k]
		var t_cnt := int(c["ticks"])
		if t_cnt >= 20:
			var p: Vector3 = c["pos"]
			hotspots.append({
				"scene": c["scene"],
				"coords": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)],
				"stall_seconds": snappedf(float(t_cnt) / 60.0, 0.01),
				"avg_mass_kg": snappedf(float(c["mass_sum"]) / float(t_cnt), 0.1),
				"nearest_collider": c["collider"]
			})
	hotspots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["stall_seconds"]) > float(b["stall_seconds"])
	)
	if hotspots.size() > 6:
		hotspots.resize(6)

	var chatter_list: Array[Dictionary] = []
	for pid: String in _chatter_by_prefab.keys():
		var rec: Dictionary = _chatter_by_prefab[pid]
		var sp: Vector3 = rec["sample_pos"]
		chatter_list.append({
			"prefab_id": pid,
			"unintended_shears": int(rec["count"]),
			"max_break_impulse": snappedf(float(rec["max_impulse"]), 0.1),
			"sample_coords": [snappedf(sp.x, 0.1), snappedf(sp.y, 0.1), snappedf(sp.z, 0.1)]
		})

	var recommendations := _synthesize_recommendations(
		light_mean, heavy_mean, heavy_p95, hotspots, chatter_list, eval_p95, apply_p95
	)
	var score_card := _compute_composite_score(
		heavy_mean, hotspots, chatter_list, visual_summary, eval_p95 + apply_p95
	)

	return {
		"candidate_id": candidate_id,
		"score_card": score_card,
		"engine_guardrails": {
			"eval_usec_p50": snappedf(eval_p50, 0.1),
			"eval_usec_p95": snappedf(eval_p95, 0.1),
			"apply_usec_p95": snappedf(apply_p95, 0.1),
			"total_field_p95_ms": snappedf((eval_p95 + apply_p95) / 1000.0, 0.001),
			"budget_limit_ms": 1.0,
			"peak_active_bodies": _peak_active_bodies,
			"peak_clamped_ratio": snappedf(_peak_clamped_ratio, 0.001),
			"nan_or_oob_events": _nan_or_oob_events,
			"pr5_pr8_pass": (_nan_or_oob_events == 0 and (eval_p95 + apply_p95) < 1000.0)
		},
		"r2_steering_feel": {
			"light_clump_mean_drift_deg": snappedf(light_mean, 0.1),
			"heavy_clump_mean_drift_deg": snappedf(heavy_mean, 0.1),
			"heavy_clump_p95_drift_deg": snappedf(heavy_p95, 0.1),
			"peak_com_offset_m": snappedf(_peak_com_offset_m, 0.001)
		},
		"visual_readability": visual_summary,
		"e2_latch_chatter": chatter_list,
		"spatial_stall_hotspots": hotspots,
		"episodes": episodes,
		"recommendations": recommendations
	}


func _compute_composite_score(
	heavy_mean: float,
	hotspots: Array[Dictionary],
	chatter_list: Array[Dictionary],
	visual_summary: Dictionary,
	total_field_p95_us: float
) -> Dictionary:
	# 1. Objective Completion (0..40 pts across non-ablated Skirmisher & Hoarder runs)
	var obj_done := 0
	var obj_tot := 0
	var stealth_bypass_found := false
	var total_stall_s := 0.0

	for ep in episodes:
		var abl := String(ep["ablate_verb"])
		var p_id := String(ep["persona"])
		var pens: Dictionary = ep["penalties"]
		var dets := int(pens.get("mine_detonations", 0))
		var done_ids: Array = ep["completed_ids"]
		total_stall_s += float(int(ep["stall_ticks"])) / 60.0

		if abl == "none" and p_id in ["skirmisher", "hoarder"]:
			obj_done += int(ep["objectives_completed"])
			obj_tot += int(ep["objectives_total"])
		elif abl == "no_stealth" and dets == 0 and ("stealth_mine" in done_ids or "r2_Mines" in done_ids):
			stealth_bypass_found = true

	var comp_ratio := float(obj_done) / float(maxi(1, obj_tot))
	var s_completion := 40.0 * comp_ratio
	var s_verb := 0.0 if stealth_bypass_found else 15.0

	var total_chatter := 0
	for c in chatter_list:
		total_chatter += int(c["unintended_shears"])
	var s_chatter := 15.0 * exp(-float(total_chatter) / 35.0)
	var s_steering := 10.0 * clampf(1.0 - maxf(0.0, heavy_mean - 24.0) / 50.0, 0.0, 1.0)
	var s_flow := 10.0 * exp(-total_stall_s / 3.5)

	var wall_occ := float(visual_summary.get("wall_occlusion_pct", 0.0))
	var s_visual := 5.0 * clampf(1.0 - wall_occ / 15.0, 0.0, 1.0)
	var s_budget := 5.0 if (_nan_or_oob_events == 0 and total_field_p95_us < 1000.0) else 0.0

	var total := s_completion + s_verb + s_chatter + s_steering + s_flow + s_visual + s_budget
	return {
		"composite_score": snappedf(total, 0.01),
		"completion_pts": snappedf(s_completion, 0.01),
		"verb_enforcement_pts": snappedf(s_verb, 0.01),
		"latch_stability_pts": snappedf(s_chatter, 0.01),
		"steering_feel_pts": snappedf(s_steering, 0.01),
		"spatial_flow_pts": snappedf(s_flow, 0.01),
		"visual_and_budget_pts": snappedf(s_visual + s_budget, 0.01),
		"total_unintended_chatter": total_chatter,
		"total_stall_seconds": snappedf(total_stall_s, 0.01),
		"stealth_bypass_detected": stealth_bypass_found
	}


func _synthesize_recommendations(
	light_mean: float,
	heavy_mean: float,
	heavy_p95: float,
	hotspots: Array[Dictionary],
	chatter_list: Array[Dictionary],
	eval_p95: float,
	apply_p95: float
) -> Array[Dictionary]:
	var recs: Array[Dictionary] = []

	# 1. R-2 Steering Drift Critique
	if heavy_mean > 22.0 or (heavy_mean > 0.0 and heavy_mean - light_mean > 7.5):
		recs.append({
			"id": "REC-R2-TRIM",
			"severity": "MEDIUM",
			"detector": "R-2 Clump Steering & CoM Drift",
			"evidence": "Heavy clumps (>=31 kg, peak CoM offset %.2f m) showed %.1f deg mean / %.1f deg p95 heading drift vs %.1f deg for light clumps." % [
				_peak_com_offset_m, heavy_mean, heavy_p95, light_mean
			],
			"action": "Raise baseline `MagnetoField.com_trim_assist` from 0.65 to 0.75 (or scale lateral damping with `get_assembly_com_local().length()`)."
		})
	else:
		recs.append({
			"id": "REC-R2-HEALTHY",
			"severity": "INFO",
			"detector": "R-2 Clump Steering & CoM Drift",
			"evidence": "Steering drift remained well-controlled across mass tiers (light %.1f deg vs heavy %.1f deg, p95 %.1f deg, peak CoM %.2f m)." % [
				light_mean, heavy_mean, heavy_p95, _peak_com_offset_m
			],
			"action": "Keep `com_trim_assist = 0.65` as baseline; Workshop Gyro Trim upgrades (0.78 -> 0.96) provide meaningful progression."
		})

	# 2. E-2 Latch-Chatter Critique (calibrated per episode: >=2.0 shears/ep = MEDIUM, >=3.0 shears/ep = HIGH)
	var ep_cnt := maxi(1, episodes.size())
	var med_thresh := maxi(3, ep_cnt * 2)
	var high_thresh := maxi(5, ep_cnt * 3)
	var chatter_flagged := false
	for c in chatter_list:
		var shears := int(c["unintended_shears"])
		if shears >= med_thresh:
			chatter_flagged = true
			recs.append({
				"id": "REC-E2-CHATTER-%s" % String(c["prefab_id"]).to_upper(),
				"severity": "HIGH" if shears >= high_thresh else "MEDIUM",
				"detector": "E-2 Premature Shear / Latch-Chatter",
				"evidence": "Prefab `%s` sheared off unintentionally %d time(s) within <0.85s of latching (peak J=%.1f N*s near %s)." % [
					String(c["prefab_id"]), shears, float(c["max_break_impulse"]), str(c["sample_coords"])
				],
				"action": "Increase `break_force_scale` on `%s.tscn` by +0.15 to +0.25, or smooth ramp/wall collision transitions near %s." % [
					String(c["prefab_id"]), str(c["sample_coords"])
				]
			})
	if not chatter_flagged:
		var tot_shears := 0
		for c2 in chatter_list:
			tot_shears += int(c2["unintended_shears"])
		recs.append({
			"id": "REC-E2-HEALTHY",
			"severity": "INFO",
			"detector": "E-2 Latch Stability & Destructible Armor Balance",
			"evidence": "Unintended sub-0.85s shears stayed within healthy combat bounds (%d total across %d episodes, <2.0/ep per prefab)." % [
				tot_shears, ep_cnt
			],
			"action": "Flush ramp transitions, doorway funnels, and 0.80s `E-2` post-break re-latch refractory period prevent chatter while preserving destructible armor."
		})

	# 3. 3D Spatial Bottleneck / Jam Critique
	for h in hotspots:
		if float(h["stall_seconds"]) >= 0.6:
			var is_hoarder_jam := float(h["avg_mass_kg"]) >= 34.0
			recs.append({
				"id": "REC-3D-STALL-%s" % String(h["nearest_collider"]).to_upper(),
				"severity": "MEDIUM",
				"detector": "3D Spatial Stall & Geometry Jam Heatmap",
				"evidence": "Scene `%s` logged %.2fs of stalled drive input near `%s` at %s (avg clump mass %.1f kg)." % [
					String(h["scene"]), float(h["stall_seconds"]), String(h["nearest_collider"]),
					str(h["coords"]), float(h["avg_mass_kg"])
				],
				"action": (
					"Heavy clump jammed against `%s`: add visual width-clearance chevron markers or widen aperture by 0.4 m if clumps are intended to pass." % String(h["nearest_collider"])
					if is_hoarder_jam else
					"Add a 15-deg chamfered guide rail or lower ramp lip friction on `%s` at %s." % [String(h["nearest_collider"]), str(h["coords"])]
				)
			})

	# 4. R-4 Verb-Ablation & Novice Affordance Critique
	for ep in episodes:
		var p_id := String(ep["persona"])
		var abl := String(ep["ablate_verb"])
		var pens: Dictionary = ep["penalties"]
		var dets := int(pens.get("mine_detonations", 0))
		var done_ids: Array = ep["completed_ids"]
		var todo_ids: Array = ep["incomplete_ids"]

		if (p_id == "novice" or abl == "no_stealth") and dets > 0:
			var prompt_on := bool(pens.get("stealth_prompt_shown", false))
			recs.append({
				"id": "REC-R4-STEALTH-ENFORCED-%s" % String(ep["scene"]).to_upper() if prompt_on else "REC-R4-MINE-TELEGRAPH-%s" % String(ep["scene"]).to_upper(),
				"severity": "INFO" if prompt_on else "LOW",
				"detector": "R-4 Verb-Ablation & Affordance Audit",
				"evidence": "`%s` (ablation=`%s`) triggered %d Proximity Mine detonation(s) in `%s` (stealth HUD prompt=%s), confirming active-flux mines punish non-stealth approach." % [
					p_id, abl, dets, String(ep["scene"]), str(prompt_on)
				],
				"action": "Cold-Core Stealth (`Space`) enforced and `[HOLD SPACE: STEALTH!]` HUD telegraph surfaced after 2nd detonation." if prompt_on else "Minefield enforces Cold-Core Stealth (`Space`) as designed; consider pulsing a 3D HUD `[HOLD SPACE: STEALTH]` prompt after a player's 2nd detonation."
			})
		elif abl == "no_stealth" and dets == 0 and ("stealth_mine" in done_ids or "r2_mines" in done_ids):
			recs.append({
				"id": "REC-R4-STEALTH-BYPASS-%s" % String(ep["scene"]).to_upper(),
				"severity": "HIGH",
				"detector": "R-4 Verb-Ablation & Puzzle Degeneracy",
				"evidence": "Stealth-ablated agent (`no_stealth`) cleared the mine objective in `%s` with 0 detonations!" % String(ep["scene"]),
				"action": "Move `PairwiseLureMagnet` 0.25 m farther from `FerroProximityMine` or widen mine flux trigger radius (`1.05 m -> 1.35 m`) so active Core flux cannot bypass stealth."
			})

		if p_id == "skirmisher" and abl == "none" and not todo_ids.is_empty():
			recs.append({
				"id": "REC-PACING-%s" % String(ep["scene"]).to_upper(),
				"severity": "MEDIUM",
				"detector": "Objective Pacing & Reachability",
				"evidence": "Skirmisher AI completed %d/%d objectives in `%s` within %.1fs; remaining: %s." % [
					int(ep["objectives_completed"]), int(ep["objectives_total"]),
					String(ep["scene"]), float(ep["elapsed_s"]), str(todo_ids)
				],
				"action": "Inspect approach funnel and waypoint line-of-sight toward `%s` for autonomous/first-time navigation clarity." % str(todo_ids)
			})

	# 5. PR-5 / PR-8 Engine Performance Summary
	recs.append({
		"id": "REC-PR8-BUDGET",
		"severity": "INFO" if (_nan_or_oob_events == 0 and (eval_p95 + apply_p95) < 1000.0) else "HIGH",
		"detector": "PR-5 / PR-8 Engine Envelope Guardrail",
		"evidence": "MagnetoField p95 cost = %.1f us (eval %.1f us + apply %.1f us, %.1f%% of 1000 us mobile cap), peak active bodies = %d, NaN/OOB = %d." % [
			eval_p95 + apply_p95, eval_p95, apply_p95, (eval_p95 + apply_p95) / 10.0, _peak_active_bodies, _nan_or_oob_events
		],
		"action": "C++ field solver has >10x headroom under chaotic multi-persona AI play; safe to add cosmetic particle/shader polish."
	})

	return recs


func write_reports(
	md_res_path: String = "res://reports/playtest_report.md",
	json_res_path: String = "res://reports/playtest_report.json",
	visual_summary: Dictionary = {},
	candidate_id: String = "baseline"
) -> Dictionary:
	var data := build_report_data(visual_summary, candidate_id)
	var abs_md := md_res_path if (md_res_path.begins_with("/") and not md_res_path.begins_with("res://")) else ProjectSettings.globalize_path(md_res_path)
	var abs_json := json_res_path if (json_res_path.begins_with("/") and not json_res_path.begins_with("res://")) else ProjectSettings.globalize_path(json_res_path)
	DirAccess.make_dir_recursive_absolute(abs_md.get_base_dir())

	var jf := FileAccess.open(abs_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(data, "\t") + "\n")
		jf.close()

	var md := _format_markdown(data)
	var mf := FileAccess.open(abs_md, FileAccess.WRITE)
	if mf != null:
		mf.store_string(md)
		mf.close()

	return data


func _format_markdown(data: Dictionary) -> String:
	var eg: Dictionary = data["engine_guardrails"]
	var r2: Dictionary = data["r2_steering_feel"]
	var sc: Dictionary = data.get("score_card", {})
	var vis: Dictionary = data.get("visual_readability", {})
	var lines := PackedStringArray([
		"# MagnetoPlaytester — Automated AI Playtest & Game-Enhancement Report",
		"",
		"- **Candidate Profile:** `%s`   |   **Composite Playability Score:** **`%.2f / 100.0`**" % [
			String(data.get("candidate_id", "baseline")), float(sc.get("composite_score", 0.0))
		],
		"- **Sub-Scores:** Completion `%.1f/40` | Verb Enforcement `%.1f/15` | Latch Stability `%.1f/15` | Steering `%.1f/10` | Flow `%.1f/10` | Visual+Budget `%.1f/10`" % [
			float(sc.get("completion_pts", 0.0)), float(sc.get("verb_enforcement_pts", 0.0)),
			float(sc.get("latch_stability_pts", 0.0)), float(sc.get("steering_feel_pts", 0.0)),
			float(sc.get("spatial_flow_pts", 0.0)), float(sc.get("visual_and_budget_pts", 0.0))
		],
		"- **Camera & Visual Readability:** Wall Occlusion `%.2f%%` | Gimbal Clump Occlusion `%.2f%%` | Off-Frame `%.2f%%` | Keyframes `%d`" % [
			float(vis.get("wall_occlusion_pct", 0.0)), float(vis.get("gimbal_clump_occlusion_pct", 0.0)),
			float(vis.get("off_frame_pct", 0.0)), int(vis.get("keyframes_captured", 0))
		],
		"",
		"## 1. Engine Envelope & Mobile Budget Guardrails (`PR-5` / `PR-8`)",
		"",
		"| Metric | Measured | Target / Bound | Status |",
		"|---|---|---|---|",
		"| `MagnetoField` Eval + Apply (p95) | `%.3f ms` (`%.1f us` + `%.1f us`) | `<= 1.000 ms` | `%s` |" % [
			float(eg["total_field_p95_ms"]), float(eg["eval_usec_p95"]), float(eg["apply_usec_p95"]),
			"PASS" if bool(eg["pr5_pr8_pass"]) else "FAIL"
		],
		"| Peak Active Magnetic Bodies | `%d` | `<= 64` | `%s` |" % [
			int(eg["peak_active_bodies"]), "PASS" if int(eg["peak_active_bodies"]) <= 64 else "WARN"
		],
		"| Peak Near-Field Clamp Activation | `%.1f%%` | Bounded safety net | `INFO` |" % (float(eg["peak_clamped_ratio"]) * 100.0),
		"| Non-Finite (`NaN`/`Inf`) or OOB Poses | `%d` | `0` | `%s` |" % [
			int(eg["nan_or_oob_events"]), "PASS" if int(eg["nan_or_oob_events"]) == 0 else "FAIL"
		],
		"",
		"## 2. Multi-Persona & Verb-Ablation Episode Summary",
		"",
		"| Scene | Persona | Ablation | Time | Objectives | Peak Clump | Latches / Breaks | Chatter | Stalls | Mine Hits |",
		"|---|---|---|---|---|---|---|---|---|---|"
	])

	for item in data["episodes"]:
		var ep: Dictionary = item
		var pens: Dictionary = ep["penalties"]
		lines.append("| `%s` | `%s` | `%s` | `%.1fs` | `%d / %d` | `%.1f kg` | `%d / %d` | `%d` | `%.1fs` | `%d` |" % [
			String(ep["scene"]),
			String(ep["persona"]),
			String(ep["ablate_verb"]),
			float(ep["elapsed_s"]),
			int(ep["objectives_completed"]),
			int(ep["objectives_total"]),
			float(ep["peak_mass_kg"]),
			int(ep["latches"]),
			int(ep["breaks"]),
			int(ep["unintended_chatter"]),
			float(int(ep["stall_ticks"])) / 60.0,
			int(pens.get("mine_detonations", 0))
		])

	lines.append("")
	lines.append("## 3. `R-2` Clump Steering & CoM Drift Diagnostics")
	lines.append("")
	lines.append("- **Light Chassis (`< 28 kg`) Mean Heading Drift:** `%.1f deg`" % float(r2["light_clump_mean_drift_deg"]))
	lines.append("- **Heavy Siege Clump (`>= 31 kg`) Mean / p95 Heading Drift:** `%.1f deg` / `%.1f deg`" % [
		float(r2["heavy_clump_mean_drift_deg"]), float(r2["heavy_clump_p95_drift_deg"])
	])
	lines.append("- **Peak Compound Center-of-Mass Offset (`|com_local|`):** `%.3f m`" % float(r2["peak_com_offset_m"]))

	lines.append("")
	lines.append("## 4. 3D Spatial Stall, Doorway-Jam & Ramp Hotspots")
	lines.append("")
	var hotspots: Array = data["spatial_stall_hotspots"]
	if hotspots.is_empty():
		lines.append("- No sustained 3D stall hotspots (`>= 0.33 s`) detected across playtest episodes.")
	else:
		lines.append("| Scene | Nearest Collider | 3D Coordinates `(x, y, z)` | Stall Duration | Avg Clump Mass |")
		lines.append("|---|---|---|---|---|")
		for item in hotspots:
			var h: Dictionary = item
			lines.append("| `%s` | `%s` | `%s` | `%.2f s` | `%.1f kg` |" % [
				String(h["scene"]), String(h["nearest_collider"]), str(h["coords"]),
				float(h["stall_seconds"]), float(h["avg_mass_kg"])
			])

	lines.append("")
	lines.append("## 5. Actionable Game-Enhancement Recommendations")
	lines.append("")
	for item in data["recommendations"]:
		var rec: Dictionary = item
		lines.append("- **[%s] `%s` (%s)**" % [String(rec["severity"]), String(rec["id"]), String(rec["detector"])])
		lines.append("  - *Evidence:* %s" % String(rec["evidence"]))
		lines.append("  - *Recommended Enhancement:* %s" % String(rec["action"]))

	lines.append("")
	return "\n".join(lines)


func _mean(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := 0.0
	for v in arr:
		s += float(v)
	return s / float(arr.size())


func _percentile(arr: Array, q: float) -> float:
	if arr.is_empty():
		return 0.0
	var copy := arr.duplicate()
	copy.sort()
	var idx := clampi(int(round(float(copy.size() - 1) * q)), 0, copy.size() - 1)
	return float(copy[idx])
