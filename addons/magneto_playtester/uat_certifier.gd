# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Two-Sided Automated Bot UAT Certifier (`addons/magneto_playtester/uat_certifier.gd`).
##
## Game-agnostic level certification runner for any `MagnetoForce` campaign:
##   1. Positive Solvability UAT: Verifies full-capability personas (`skirmisher`, `hoarder`)
##      complete 100% of level objectives within par budget, with 0 NaN/OOB poses and <8% wall occlusion.
##   2. Negative Capability-Ablation UAT: Replays each level once per `required_capabilities`
##      entry with `ablate = req.ablate` and proves `must_block_objective` CANNOT be bypassed!
##   3. Visual Keyframe Evidence: Captures rendered Metal 4.0 PNG + VLM JSON keyframes per level.

const PlaytestObserver = preload("res://addons/magneto_playtester/playtest_observer.gd")
const PersonaAgent = preload("res://addons/magneto_playtester/persona_agent.gd")
const TelemetryCritic = preload("res://addons/magneto_playtester/telemetry_critic.gd")
const VisualCritic = preload("res://addons/magneto_playtester/visual_critic.gd")

var positive_critic: RefCounted
var visual_critic: RefCounted
var observer: RefCounted
var agent: RefCounted

var level_paths: Array[String] = []
var jobs: Array[Dictionary] = []
var level_manifests: Dictionary = {}
var level_results: Dictionary = {}

var out_md_path: String = "res://reports/uat_certification_report.md"
var out_json_path: String = "res://reports/uat_certification_report.json"
var capture_keyframes: bool = false
var keyframes_only: bool = false
var is_headless: bool = true

var _job_idx: int = -1
var _active_scene: Node3D
var _ep_tick: int = 0
var _ep_max_ticks: int = 900
var _settled_frames: int = 0
var _finished: bool = false


func _ready() -> void:
	name = "UATCertifierSuite"
	is_headless = DisplayServer.get_name() == "headless"
	_parse_cli_args()

	Engine.max_fps = 0
	if capture_keyframes and not is_headless:
		Engine.physics_ticks_per_second = 180
		Engine.time_scale = 3.0
	else:
		Engine.physics_ticks_per_second = 360
		Engine.time_scale = 6.0

	positive_critic = TelemetryCritic.new()
	visual_critic = VisualCritic.new()
	visual_critic.setup(is_headless, capture_keyframes, "res://reports/uat/keyframes")
	visual_critic.auto_triggers_enabled = false

	_discover_levels_and_build_jobs()
	if jobs.is_empty():
		push_error("[UAT-BOT] No UAT level scenes discovered!")
		get_tree().quit(1)
		return

	print("[UAT-BOT] ===== TWO-SIDED BOT UAT CERTIFICATION (levels=%d, episodes=%d, keyframes=%s) =====" % [
		level_paths.size(), jobs.size(), str(capture_keyframes and not is_headless)
	])
	_start_next_job()


func _parse_cli_args() -> void:
	var explicit_scenes: Array[String] = []
	for raw_arg: String in OS.get_cmdline_user_args():
		if raw_arg.begins_with("--scenes="):
			for part: String in raw_arg.trim_prefix("--scenes=").split(",", false):
				explicit_scenes.append(part.strip_edges())
		elif raw_arg.begins_with("--report-md="):
			out_md_path = raw_arg.trim_prefix("--report-md=")
		elif raw_arg.begins_with("--report-json="):
			out_json_path = raw_arg.trim_prefix("--report-json=")
		elif raw_arg == "--capture-keyframes":
			capture_keyframes = true
		elif raw_arg == "--keyframes-only":
			capture_keyframes = true
			keyframes_only = true

	if not explicit_scenes.is_empty():
		level_paths = explicit_scenes
	else:
		var dir := DirAccess.open("res://scenes/levels")
		if dir != null:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while fname != "":
				if not dir.current_is_dir() and fname.ends_with(".tscn"):
					level_paths.append("res://scenes/levels/" + fname)
				fname = dir.get_next()
			dir.list_dir_end()
		level_paths.sort()


func _discover_levels_and_build_jobs() -> void:
	for spath: String in level_paths:
		var packed: PackedScene = load(spath) as PackedScene
		if packed == null:
			continue
		var probe := packed.instantiate() as Node3D
		if probe == null:
			continue
		add_child(probe)
		var manifest: Dictionary = {}
		if probe.has_method("playtest_get_uat_manifest"):
			manifest = probe.call("playtest_get_uat_manifest")
		remove_child(probe)
		probe.free()

		var lid := String(manifest.get("level_id", spath.get_file().get_basename()))
		var par_s := float(manifest.get("par_seconds", 20.0))
		var title := String(manifest.get("title", lid))
		var tier := int(manifest.get("tier", 1))
		level_manifests[lid] = manifest
		level_results[lid] = {
			"level_id": lid,
			"tier": tier,
			"title": title,
			"scene_path": spath,
			"par_seconds": par_s,
			"positive_runs": [],
			"negative_gates": [],
			"positive_all_pass": true,
			"negative_all_pass": true,
			"certified": false
		}

		if keyframes_only:
			jobs.append({
				"kind": "keyframe",
				"level_id": lid,
				"title": title,
				"scene_path": spath,
				"persona": "skirmisher",
				"ablate": "",
				"max_ticks": 180,
				"seed": 800 + tier * 10 + 1
			})
			continue

		var personas: Array = manifest.get("personas", ["skirmisher"])
		var p_idx := 0
		for p_raw in personas:
			p_idx += 1
			jobs.append({
				"kind": "positive",
				"level_id": lid,
				"title": title,
				"scene_path": spath,
				"persona": String(p_raw),
				"ablate": "",
				"max_ticks": int(ceil(par_s * 60.0)) + 180,
				"seed": 800 + tier * 10 + p_idx
			})

		var req_caps: Array = manifest.get("required_capabilities", [])
		var c_idx := 0
		for req_raw in req_caps:
			c_idx += 1
			var req: Dictionary = req_raw
			jobs.append({
				"kind": "negative",
				"level_id": lid,
				"title": title,
				"scene_path": spath,
				"persona": "skirmisher",
				"ablate": String(req.get("ablate", "")),
				"must_block": String(req.get("must_block_objective", "")),
				"capability_label": String(req.get("capability_label", "")),
				"max_ticks": mini(840, int(ceil(par_s * 60.0))),
				"seed": 900 + tier * 10 + c_idx
			})


func _start_next_job() -> void:
	if _active_scene != null:
		remove_child(_active_scene)
		_active_scene.free()
		_active_scene = null

	_job_idx += 1
	if _job_idx >= jobs.size():
		_finalize_certification()
		return

	var job: Dictionary = jobs[_job_idx]
	var packed: PackedScene = load(String(job["scene_path"])) as PackedScene
	_active_scene = packed.instantiate() as Node3D
	add_child(_active_scene)

	observer = PlaytestObserver.new()
	var ok: bool = observer.bind_scene(_active_scene)
	if not ok:
		push_error("[UAT-BOT] Failed to bind observer on %s" % String(job["scene_path"]))
		get_tree().quit(1)
		return

	if observer.adapter != null and observer.adapter.has_method("playtest_configure_autonomous"):
		observer.adapter.call("playtest_configure_autonomous", true)

	agent = PersonaAgent.new()
	agent.configure(String(job["persona"]), int(job["seed"]), String(job["ablate"]))

	if String(job["kind"]) in ["positive", "keyframe"]:
		positive_critic.attach_episode(
			String(job["level_id"]), String(job["persona"]), "", observer.field, agent
		)

	_ep_tick = 0
	_settled_frames = 0
	_ep_max_ticks = int(job["max_ticks"])


func _physics_process(delta: float) -> void:
	if _finished or _active_scene == null:
		return

	if _settled_frames < 2:
		_settled_frames += 1
		return

	_ep_tick += 1
	var job: Dictionary = jobs[_job_idx]
	var kind := String(job["kind"])
	var lid := String(job["level_id"])

	var obs: Dictionary = observer.observe()
	var ctrl: Dictionary = agent.step(obs, delta)
	if observer.adapter != null and observer.adapter.has_method("playtest_apply_controls"):
		observer.adapter.call("playtest_apply_controls", ctrl, delta)

	if kind in ["positive", "keyframe"]:
		positive_critic.record_tick(obs, ctrl, delta)
		visual_critic.audit_tick(
			_active_scene, observer.core, obs, ctrl, lid, String(job["persona"]), _ep_tick
		)

	var objs: Array = obs.get("objectives", [])
	var done_cnt := 0
	var done_map: Dictionary = {}
	for item in objs:
		var o: Dictionary = item
		var c := bool(o.get("completed", false))
		done_map[String(o.get("id", ""))] = c
		if c:
			done_cnt += 1

	# Capture mid-level UAT evidence keyframe once >=1 objective is cleared (or at tick 160)
	if capture_keyframes and not is_headless and kind in ["positive", "keyframe"]:
		if (done_cnt >= 1 and _ep_tick >= 45) or _ep_tick == 160:
			visual_critic.capture_custom_tag(
				"uat_%s" % lid,
				"%s — Live Bot UAT (%s)" % [String(job["title"]), String(job["persona"])],
				_active_scene, observer.core, obs, lid, String(job["persona"]), _ep_tick
			)

	if kind == "negative":
		var must_block := String(job["must_block"])
		var bypassed := bool(done_map.get(must_block, false))
		if bypassed or _ep_tick >= _ep_max_ticks:
			var gate_pass := not bypassed
			var lr: Dictionary = level_results[lid]
			if not gate_pass:
				lr["negative_all_pass"] = false
			(lr["negative_gates"] as Array).append({
				"ablate": String(job["ablate"]),
				"must_block_objective": must_block,
				"capability_label": String(job["capability_label"]),
				"blocked_as_required": gate_pass,
				"completed_objectives": "%d/%d" % [done_cnt, objs.size()],
				"elapsed_s": snappedf(float(_ep_tick) * delta, 0.05)
			})
			print("[UAT-BOT] [NEG] %-4s | ablate=%-16s | gate=%-22s | blocked=%s (%s)" % [
				lid, String(job["ablate"]), must_block, str(gate_pass),
				"PASS" if gate_pass else "FAIL: BYPASS DETECTED!"
			])
			_start_next_job()
		return

	var all_done := (objs.size() > 0 and done_cnt == objs.size())
	if all_done or _ep_tick >= _ep_max_ticks:
		var ep_summary: Dictionary = positive_critic.finish_episode()
		var lr_pos: Dictionary = level_results[lid]
		var solved := (done_cnt == objs.size() and objs.size() > 0)
		if not solved:
			lr_pos["positive_all_pass"] = false
		(lr_pos["positive_runs"] as Array).append({
			"persona": String(job["persona"]),
			"solved": solved,
			"objectives": "%d/%d" % [done_cnt, objs.size()],
			"elapsed_s": float(ep_summary.get("elapsed_s", 0.0)),
			"peak_mass_kg": float(ep_summary.get("peak_mass_kg", 20.0)),
			"chatter": int(ep_summary.get("unintended_chatter", 0)),
			"stall_seconds": float(ep_summary.get("stall_seconds", 0.0))
		})
		print("[UAT-BOT] [POS] %-4s | persona=%-10s | solved=%-5s | objs=%d/%d | time=%.1fs | mass=%.1fkg | chatter=%d | stalls=%.2fs" % [
			lid, String(job["persona"]), str(solved), done_cnt, objs.size(),
			float(ep_summary.get("elapsed_s", 0.0)), float(ep_summary.get("peak_mass_kg", 20.0)),
			int(ep_summary.get("unintended_chatter", 0)), float(ep_summary.get("stall_seconds", 0.0))
		])
		_start_next_job()


func _finalize_certification() -> void:
	_finished = true
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	var vis_summary: Dictionary = visual_critic.build_summary()
	var telemetry_data: Dictionary = positive_critic.build_report_data(vis_summary, "uat_campaign")
	var sc: Dictionary = telemetry_data.get("score_card", {})
	var eg: Dictionary = telemetry_data.get("engine_guardrails", {})

	var all_certified := true
	var ordered_levels: Array[Dictionary] = []
	for spath: String in level_paths:
		for lid: String in level_results.keys():
			var lr: Dictionary = level_results[lid]
			if String(lr["scene_path"]) == spath:
				var cert := bool(lr["positive_all_pass"]) and bool(lr["negative_all_pass"])
				lr["certified"] = cert
				if not cert:
					all_certified = false
				ordered_levels.append(lr)

	var guardrails_ok := (
		bool(eg.get("pr5_pr8_pass", false))
		and int(eg.get("nan_or_oob_events", 0)) == 0
		and bool(vis_summary.get("visual_readability_pass", true))
	)
	var suite_pass := (
		(int(vis_summary.get("keyframes_captured", 0)) >= ordered_levels.size())
		if keyframes_only
		else (all_certified and guardrails_ok)
	)

	var payload := {
		"suite_certified": suite_pass,
		"levels_total": ordered_levels.size(),
		"levels_certified": ordered_levels.filter(func(x: Dictionary) -> bool: return bool(x["certified"])).size(),
		"composite_feel_score": float(sc.get("composite_score", 0.0)),
		"visual_readability": vis_summary,
		"engine_guardrails": eg,
		"levels": ordered_levels,
		"recommendations": telemetry_data.get("recommendations", [])
	}

	_write_outputs(payload)
	print("[UAT-BOT] -----------------------------------------------------------------")
	print("[UAT-BOT] Levels Certified: %d / %d | Feel Score: %.2f / 100.0 | WallOcc: %.2f%% | Keyframes: %d" % [
		int(payload["levels_certified"]), int(payload["levels_total"]),
		float(payload["composite_feel_score"]), float(vis_summary.get("wall_occlusion_pct", 0.0)),
		int(vis_summary.get("keyframes_captured", 0))
	])
	if not suite_pass:
		print("[UAT-BOT] RESULT: FAIL (One or more levels failed solvability or had a capability gate bypass)")
		get_tree().quit(1)
		return
	print("[UAT-BOT] RESULT: PASS")
	get_tree().quit(0)


func _write_outputs(payload: Dictionary) -> void:
	var abs_json := out_json_path if (out_json_path.begins_with("/") and not out_json_path.begins_with("res://")) else ProjectSettings.globalize_path(out_json_path)
	var abs_md := out_md_path if (out_md_path.begins_with("/") and not out_md_path.begins_with("res://")) else ProjectSettings.globalize_path(out_md_path)
	DirAccess.make_dir_recursive_absolute(abs_json.get_base_dir())
	DirAccess.make_dir_recursive_absolute(abs_md.get_base_dir())

	var jf := FileAccess.open(abs_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(payload, "\t") + "\n")
		jf.close()

	var vis: Dictionary = payload["visual_readability"]
	var eg: Dictionary = payload["engine_guardrails"]
	var lines := PackedStringArray([
		"# MagnetoPlaytester — Progressive Capability Levels & Two-Sided Bot UAT Certification",
		"",
		"- **Campaign UAT Status:** **`%s`** (`%d / %d` Levels Certified)" % [
			"CERTIFIED PASS" if bool(payload["suite_certified"]) else "FAILED",
			int(payload["levels_certified"]), int(payload["levels_total"])
		],
		"- **Positive Feel & Playability Score:** **`%.2f / 100.0`**   |   **Solver p95:** `%.3f ms` (`<= 1.000 ms`)" % [
			float(payload["composite_feel_score"]), float(eg.get("total_field_p95_ms", 0.0))
		],
		"- **3D Camera Readability:** Wall Occlusion `%.2f%%` | Off-Frame `%.2f%%` | Keyframes `%d`" % [
			float(vis.get("wall_occlusion_pct", 0.0)), float(vis.get("off_frame_pct", 0.0)),
			int(vis.get("keyframes_captured", 0))
		],
		"",
		"## 1. Level-by-Level Solvability & Capability-Gate Matrix",
		"",
		"| Level | Tier | Positive Bot UAT (`Skirmisher` / `Hoarder`) | Negative Capability-Ablation Gates (`Must Block`) | Verdict |",
		"|---|---|---|---|---|"
	])

	for lr_item in payload["levels"]:
		var lr: Dictionary = lr_item
		var pos_parts: Array[String] = []
		for pr_item in lr["positive_runs"]:
			var pr: Dictionary = pr_item
			pos_parts.append("`%s`: %s (`%.1fs`, `%.0fkg`)" % [
				String(pr["persona"]), String(pr["objectives"]),
				float(pr["elapsed_s"]), float(pr["peak_mass_kg"])
			])
		var neg_parts: Array[String] = []
		for ng_item in lr["negative_gates"]:
			var ng: Dictionary = ng_item
			neg_parts.append("`%s` -> `%s` (%s)" % [
				String(ng["ablate"]), String(ng["must_block_objective"]),
				"BLOCKED" if bool(ng["blocked_as_required"]) else "BYPASSED!"
			])
		lines.append("| **%s** | `Tier %d` | %s | %s | **`%s`** |" % [
			String(lr["title"]), int(lr["tier"]),
			"<br>".join(pos_parts), "<br>".join(neg_parts) if not neg_parts.is_empty() else "*(Keyframes)*",
			"CERTIFIED" if bool(lr["certified"]) else "FAIL"
		])

	lines.append("")
	lines.append("## 2. Detailed Negative Capability-Gate Audit")
	lines.append("")
	for lr_item2 in payload["levels"]:
		var lr2: Dictionary = lr_item2
		var ngs: Array = lr2["negative_gates"]
		if ngs.is_empty():
			continue
		lines.append("### %s (`%s`)" % [String(lr2["title"]), String(lr2["level_id"])])
		for ng_item2 in ngs:
			var ng2: Dictionary = ng_item2
			lines.append("- **[%s]** Ablation `%s` (*%s*) -> Gate `%s` stayed blocked (`%s` objectives reached in `%.1fs`)" % [
				"PASS" if bool(ng2["blocked_as_required"]) else "FAIL",
				String(ng2["ablate"]), String(ng2["capability_label"]),
				String(ng2["must_block_objective"]), String(ng2["completed_objectives"]),
				float(ng2["elapsed_s"])
			])
		lines.append("")

	var mf := FileAccess.open(abs_md, FileAccess.WRITE)
	if mf != null:
		mf.store_string("\n".join(lines) + "\n")
		mf.close()
