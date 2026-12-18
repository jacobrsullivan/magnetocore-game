# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Multi-Persona, Parameter-Sweep & Visual-Critic Batch AI Playtest Runner (`addons/magneto_playtester/`).
##
## Supports user CLI arguments (`-- --candidate=<json> --report-json=<path> --report-md=<path> --capture-keyframes`):
##   - Headless parameter sweeping at 6x faster-than-realtime (360 ticks/s, time_scale = 6.0 -> exact 1/60s dt).
##   - Rendered keyframe & camera-occlusion visual critique (`--capture-keyframes`).

const PlaytestObserver := preload("res://addons/magneto_playtester/playtest_observer.gd")
const PersonaAgent := preload("res://addons/magneto_playtester/persona_agent.gd")
const TelemetryCritic := preload("res://addons/magneto_playtester/telemetry_critic.gd")
const ParameterInjector := preload("res://addons/magneto_playtester/parameter_injector.gd")
const VisualCritic := preload("res://addons/magneto_playtester/visual_critic.gd")

const FULL_SCHEDULE := [
	{
		"scene_label": "VaultSlice",
		"scene_path": "res://scenes/vertical_slice_vault.tscn",
		"persona": "skirmisher",
		"ablate": "",
		"max_ticks": 720,
		"seed": 101
	},
	{
		"scene_label": "VaultSlice",
		"scene_path": "res://scenes/vertical_slice_vault.tscn",
		"persona": "hoarder",
		"ablate": "",
		"max_ticks": 720,
		"seed": 202
	},
	{
		"scene_label": "VaultSlice",
		"scene_path": "res://scenes/vertical_slice_vault.tscn",
		"persona": "novice",
		"ablate": "",
		"max_ticks": 600,
		"seed": 303
	},
	{
		"scene_label": "VaultSlice",
		"scene_path": "res://scenes/vertical_slice_vault.tscn",
		"persona": "skirmisher",
		"ablate": "no_stealth",
		"max_ticks": 540,
		"seed": 404
	},
	{
		"scene_label": "MultiRoomFacility",
		"scene_path": "res://scenes/multi_room_facility.tscn",
		"persona": "skirmisher",
		"ablate": "",
		"max_ticks": 1260,
		"seed": 505
	},
	{
		"scene_label": "MultiRoomFacility",
		"scene_path": "res://scenes/multi_room_facility.tscn",
		"persona": "hoarder",
		"ablate": "",
		"max_ticks": 1260,
		"seed": 606
	}
]

const KEYFRAME_SCHEDULE := [
	{
		"scene_label": "VaultSlice",
		"scene_path": "res://scenes/vertical_slice_vault.tscn",
		"persona": "skirmisher",
		"ablate": "",
		"max_ticks": 480,
		"seed": 101
	},
	{
		"scene_label": "MultiRoomFacility",
		"scene_path": "res://scenes/multi_room_facility.tscn",
		"persona": "hoarder",
		"ablate": "",
		"max_ticks": 720,
		"seed": 606
	}
]

var critic: RefCounted
var visual_critic: RefCounted
var observer: RefCounted
var agent: RefCounted

var schedule: Array = []
var candidate_data: Dictionary = {"candidate_id": "baseline"}
var candidate_id: String = "baseline"
var out_md_path: String = "res://reports/playtest_report.md"
var out_json_path: String = "res://reports/playtest_report.json"
var capture_keyframes: bool = false
var is_headless: bool = true

var current_ep_idx: int = -1
var current_scene: Node3D
var ep_ticks: int = 0
var ep_max_ticks: int = 0
var cooldown_ticks: int = 0
var logged_delta_check: bool = false


func _ready() -> void:
	is_headless = DisplayServer.get_name() == "headless"
	var keyframes_only := false

	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--candidate="):
			var c_path := arg.trim_prefix("--candidate=")
			candidate_data = ParameterInjector.load_candidate_json(c_path)
			candidate_id = String(candidate_data.get("candidate_id", "custom"))
		elif arg.begins_with("--report-json="):
			out_json_path = arg.trim_prefix("--report-json=")
		elif arg.begins_with("--report-md="):
			out_md_path = arg.trim_prefix("--report-md=")
		elif arg == "--capture-keyframes":
			capture_keyframes = true
		elif arg == "--keyframes-only":
			capture_keyframes = true
			keyframes_only = true

	schedule = KEYFRAME_SCHEDULE.duplicate(true) if keyframes_only else FULL_SCHEDULE.duplicate(true)

	if capture_keyframes and not is_headless:
		# 3x rendered speed so Metal renders crisp Forward+ frames for PNG capture while keeping dt = 1/60s
		Engine.max_fps = 180
		Engine.physics_ticks_per_second = 180
		Engine.time_scale = 3.0
	else:
		# 6x faster-than-realtime simulation while preserving exact delta = 6.0 / 360.0 = 1/60 s!
		Engine.max_fps = 0
		Engine.physics_ticks_per_second = 360
		Engine.time_scale = 6.0

	critic = TelemetryCritic.new()
	visual_critic = VisualCritic.new()
	visual_critic.setup(is_headless, capture_keyframes)

	print("[PLAYTEST] ===== MAGNETOPLAYTESTER SUITE (candidate=%s, episodes=%d, keyframes=%s) =====" % [
		candidate_id, schedule.size(), str(capture_keyframes and not is_headless)
	])
	_start_next_episode()


func _start_next_episode() -> void:
	current_ep_idx += 1
	if current_ep_idx >= schedule.size():
		_finalize_and_quit()
		return

	var spec: Dictionary = schedule[current_ep_idx]
	var packed := load(String(spec["scene_path"])) as PackedScene
	if packed == null:
		push_error("[PLAYTEST] Could not load scene: %s" % String(spec["scene_path"]))
		get_tree().quit(1)
		return

	current_scene = packed.instantiate() as Node3D
	current_scene.set("ai_autonomous_mode", true)
	add_child(current_scene)
	if current_scene.has_method("playtest_configure_autonomous"):
		current_scene.call("playtest_configure_autonomous", true)

	observer = PlaytestObserver.new()
	if not observer.bind_scene(current_scene):
		push_error("[PLAYTEST] Failed to bind PlaytestObserver to MagnetoField/Core")
		get_tree().quit(1)
		return

	# Inject Phase 2 candidate parameter & level overrides
	ParameterInjector.apply_candidate(current_scene, observer.field, observer.adapter, candidate_data)

	agent = PersonaAgent.new()
	agent.configure(String(spec["persona"]), int(spec["seed"]), String(spec["ablate"]))
	critic.attach_episode(
		String(spec["scene_label"]),
		String(spec["persona"]),
		String(spec["ablate"]),
		observer.field,
		agent
	)

	ep_ticks = 0
	ep_max_ticks = int(spec["max_ticks"])


func _physics_process(delta: float) -> void:
	if not logged_delta_check:
		logged_delta_check = true
		print("[PLAYTEST] Physics sub-step delta = %.6f s (target 0.016667 s)" % delta)

	if cooldown_ticks > 0:
		cooldown_ticks -= 1
		if cooldown_ticks == 0:
			_start_next_episode()
		return

	if current_scene == null or not is_instance_valid(current_scene):
		return

	ep_ticks += 1
	var spec: Dictionary = schedule[current_ep_idx]
	var obs: Dictionary = observer.observe()
	var ctrl: Dictionary = agent.step(obs, delta)
	if current_scene.has_method("playtest_apply_controls"):
		current_scene.call("playtest_apply_controls", ctrl, delta)
	critic.record_tick(obs, ctrl, delta)
	visual_critic.audit_tick(
		current_scene,
		observer.core,
		obs,
		ctrl,
		String(spec["scene_label"]),
		String(spec["persona"]),
		ep_ticks
	)

	var all_done := false
	var objs: Array = obs.get("objectives", [])
	if not objs.is_empty():
		all_done = true
		for item in objs:
			if not bool((item as Dictionary).get("completed", false)):
				all_done = false
				break

	if all_done or ep_ticks >= ep_max_ticks:
		var summary: Dictionary = critic.finish_episode()
		var pens: Dictionary = summary.get("penalties", {})
		print("[PLAYTEST] Ep %d/%d %-17s | persona=%-10s ablate=%-10s | objs=%d/%d | peak_mass=%.1fkg | chatter=%d | stalls=%.2fs | mine_hits=%d" % [
			current_ep_idx + 1,
			schedule.size(),
			String(summary["scene"]),
			String(summary["persona"]),
			String(summary["ablate_verb"]),
			int(summary["objectives_completed"]),
			int(summary["objectives_total"]),
			float(summary["peak_mass_kg"]),
			int(summary["unintended_chatter"]),
			float(int(summary["stall_ticks"])) / 60.0,
			int(pens.get("mine_detonations", 0))
		])

		remove_child(current_scene)
		current_scene.queue_free()
		current_scene = null
		observer = null
		agent = null
		cooldown_ticks = 4


func _finalize_and_quit() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60

	var vis_summary: Dictionary = visual_critic.build_summary()
	var report: Dictionary = critic.write_reports(
		out_md_path,
		out_json_path,
		vis_summary,
		candidate_id
	)
	var eg: Dictionary = report["engine_guardrails"]
	var sc: Dictionary = report["score_card"]

	print("[PLAYTEST] -----------------------------------------------------------------")
	print("[PLAYTEST] Candidate=%s | Composite Score=%.2f / 100.0 | Chatter=%d | Stalls=%.2fs | StealthBypass=%s | WallOcc=%.2f%% | Keyframes=%d" % [
		candidate_id,
		float(sc["composite_score"]),
		int(sc["total_unintended_chatter"]),
		float(sc["total_stall_seconds"]),
		str(sc["stealth_bypass_detected"]),
		float(vis_summary["wall_occlusion_pct"]),
		int(vis_summary["keyframes_captured"])
	])

	if not bool(eg["pr5_pr8_pass"]) or critic.episodes.size() < schedule.size():
		print("[PLAYTEST] RESULT: FAIL")
		get_tree().quit(1)
		return

	print("[PLAYTEST] RESULT: PASS")
	get_tree().quit(0)
