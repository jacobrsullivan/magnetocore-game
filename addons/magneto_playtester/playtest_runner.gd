# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Multi-Persona & Verb-Ablation Batch AI Playtest Runner (`addons/magneto_playtester/`).
##
## Runs 6 autonomous 60 Hz Jolt physics playtest episodes (zero teleportation) across
## `vertical_slice_vault.tscn` and `multi_room_facility.tscn` at 6x faster-than-realtime
## (360 physics ticks/sec with time_scale = 6.0 -> exact 1/60s physics step fidelity),
## then invokes `TelemetryCritic` to write `reports/playtest_report.md` and `.json`.

const PlaytestObserver := preload("res://addons/magneto_playtester/playtest_observer.gd")
const PersonaAgent := preload("res://addons/magneto_playtester/persona_agent.gd")
const TelemetryCritic := preload("res://addons/magneto_playtester/telemetry_critic.gd")

const EPISODE_SCHEDULE := [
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
		"max_ticks": 1080,
		"seed": 505
	},
	{
		"scene_label": "MultiRoomFacility",
		"scene_path": "res://scenes/multi_room_facility.tscn",
		"persona": "hoarder",
		"ablate": "",
		"max_ticks": 960,
		"seed": 606
	}
]

var critic: RefCounted
var observer: RefCounted
var agent: RefCounted

var current_ep_idx: int = -1
var current_scene: Node3D
var ep_ticks: int = 0
var ep_max_ticks: int = 0
var cooldown_ticks: int = 0
var logged_delta_check: bool = false


func _ready() -> void:
	# 6x faster-than-realtime simulation while preserving exact delta = 6.0 / 360.0 = 1/60 s!
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 360
	Engine.time_scale = 6.0

	critic = TelemetryCritic.new()
	print("[PLAYTEST] ===== MAGNETOPLAYTESTER PHASE 1 MULTI-PERSONA SUITE =====")
	print("[PLAYTEST] Scheduled %d episodes across VaultSlice & MultiRoomFacility (6x fast-forward @ exact 1/60s dt)" % EPISODE_SCHEDULE.size())
	_start_next_episode()


func _start_next_episode() -> void:
	current_ep_idx += 1
	if current_ep_idx >= EPISODE_SCHEDULE.size():
		_finalize_and_quit()
		return

	var spec: Dictionary = EPISODE_SCHEDULE[current_ep_idx]
	var packed := load(String(spec["scene_path"])) as PackedScene
	if packed == null:
		push_error("[PLAYTEST] Could not load scene: %s" % String(spec["scene_path"]))
		get_tree().quit(1)
		return

	current_scene = packed.instantiate() as Node3D
	# Enable autonomous mode BEFORE add_child() so _ready() skips UAT isolation and CI teleport director
	current_scene.set("ai_autonomous_mode", true)
	add_child(current_scene)
	if current_scene.has_method("playtest_configure_autonomous"):
		current_scene.call("playtest_configure_autonomous", true)

	observer = PlaytestObserver.new()
	if not observer.bind_scene(current_scene):
		push_error("[PLAYTEST] Failed to bind PlaytestObserver to MagnetoField/Core")
		get_tree().quit(1)
		return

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
	var obs: Dictionary = observer.observe()
	var ctrl: Dictionary = agent.step(obs, delta)
	if current_scene.has_method("playtest_apply_controls"):
		current_scene.call("playtest_apply_controls", ctrl, delta)
	critic.record_tick(obs, ctrl, delta)

	# Early finish if every objective in the scene has been completed!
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
			EPISODE_SCHEDULE.size(),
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

	var report: Dictionary = critic.write_reports(
		"res://reports/playtest_report.md",
		"res://reports/playtest_report.json"
	)
	var eg: Dictionary = report["engine_guardrails"]
	var recs: Array = report["recommendations"]

	print("[PLAYTEST] -----------------------------------------------------------------")
	print("[PLAYTEST] Reports written: reports/playtest_report.md & reports/playtest_report.json")
	print("[PLAYTEST] Engine Guardrails: p95=%.3f ms (limit 1.0 ms) | NaN/OOB=%d | recommendations=%d" % [
		float(eg["total_field_p95_ms"]), int(eg["nan_or_oob_events"]), recs.size()
	])
	for item in recs:
		var r: Dictionary = item
		print("[PLAYTEST]   [%s] %s: %s" % [String(r["severity"]), String(r["id"]), String(r["evidence"])])

	if not bool(eg["pr5_pr8_pass"]) or critic.episodes.size() < EPISODE_SCHEDULE.size():
		print("[PLAYTEST] RESULT: FAIL")
		get_tree().quit(1)
		return

	print("[PLAYTEST] RESULT: PASS")
	get_tree().quit(0)
