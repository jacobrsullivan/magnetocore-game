# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends SceneTree
## Repeatable Metal / Forward+ visual & physics frame-budget benchmark probe.
## Run: `godot --path . --script res://tools/bench_visual_budget.gd`

const SCENES := [
	"res://scenes/levels/level_00_onboarding.tscn",
	"res://scenes/levels/level_05_master_crucible.tscn",
	"res://scenes/multi_room_facility.tscn"
]

var scene_idx: int = 0
var current_inst: Node = null
var frames: int = 0
var proc_ms: Array[float] = []
var phys_ms: Array[float] = []
var draws: Array[float] = []
var objs: Array[float] = []
var prims: Array[float] = []
var results: Array[Dictionary] = []


func _initialize() -> void:
	_load_next_scene()


func _load_next_scene() -> void:
	if current_inst != null:
		root.remove_child(current_inst)
		current_inst.free()
		current_inst = null
	if scene_idx >= SCENES.size():
		print("VISUAL_BENCH_JSON:" + JSON.stringify(results))
		quit(0)
		return
	var packed := load(SCENES[scene_idx]) as PackedScene
	current_inst = packed.instantiate()
	root.add_child(current_inst)
	if current_inst.has_method("_cycle_live_ai_autopilot"):
		current_inst.call("_cycle_live_ai_autopilot")
	frames = 0
	proc_ms.clear()
	phys_ms.clear()
	draws.clear()
	objs.clear()
	prims.clear()


func _count_unique_materials(node: Node, seen: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override != null:
			seen[mi.material_override.get_rid()] = true
		elif mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var sm := mi.mesh.surface_get_material(s)
				if sm != null:
					seen[sm.get_rid()] = true
	for c in node.get_children():
		_count_unique_materials(c, seen)


func _process(_delta: float) -> bool:
	if current_inst == null:
		return false
	frames += 1
	if frames > 24:
		proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objs.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if frames >= 144:
		proc_ms.sort()
		phys_ms.sort()
		draws.sort()
		var n := proc_ms.size()
		var p50 := int(n * 0.50)
		var p95 := mini(n - 1, int(n * 0.95))
		var seen_mats := {}
		_count_unique_materials(current_inst, seen_mats)
		results.append({
			"scene": SCENES[scene_idx].get_file(),
			"samples": n,
			"process_p50_ms": snappedf(proc_ms[p50], 0.001),
			"process_p95_ms": snappedf(proc_ms[p95], 0.001),
			"physics_p50_ms": snappedf(phys_ms[p50], 0.001),
			"physics_p95_ms": snappedf(phys_ms[p95], 0.001),
			"draw_calls_p50": int(draws[p50]),
			"objects": int(objs[objs.size() - 1]),
			"primitives": int(prims[prims.size() - 1]),
			"unique_material_rids": seen_mats.size()
		})
		scene_idx += 1
		_load_next_scene()
	return false
