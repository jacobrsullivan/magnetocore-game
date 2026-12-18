# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Declarative Runtime Parameter & Level Tuning Injector (`addons/magneto_playtester/` — Phase 2).
##
## Applies candidate JSON override sheets (`field_overrides`, `prefab_overrides`,
## `adapter_tuning`) to any `MagnetoForce` scene at episode startup without mutating
## source `.tscn` files on disk during closed-loop optimization sweeps.


static func load_candidate_json(path_str: String) -> Dictionary:
	if path_str == "":
		return {"candidate_id": "baseline"}
	var resolved := path_str
	if path_str.begins_with("res://") or path_str.begins_with("user://"):
		resolved = ProjectSettings.globalize_path(path_str)
	if not FileAccess.file_exists(resolved):
		push_warning("[ParameterInjector] Candidate JSON not found: %s" % resolved)
		return {"candidate_id": "baseline"}
	var txt := FileAccess.get_file_as_string(resolved)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {"candidate_id": "baseline"}


static func apply_candidate(
	scene_root: Node3D,
	field: MagnetoField,
	adapter: Node,
	candidate: Dictionary
) -> Dictionary:
	var applied := {
		"candidate_id": String(candidate.get("candidate_id", "baseline")),
		"field_keys": 0,
		"prefabs_modified": 0,
		"adapter_keys": 0
	}
	if candidate.is_empty():
		return applied

	# 1. Universal MagnetoField overrides
	var f_ov: Dictionary = candidate.get("field_overrides", {})
	if field != null and not f_ov.is_empty():
		for k: String in f_ov.keys():
			field.set(k, f_ov[k])
			applied["field_keys"] = int(applied["field_keys"]) + 1

	# 2. Universal Prefab / MagnetoBody overrides across all dynamic bodies in scene
	var p_ov: Dictionary = candidate.get("prefab_overrides", {})
	if scene_root != null and not p_ov.is_empty():
		applied["prefabs_modified"] = _apply_prefab_tree(scene_root, p_ov)

	# 3. Optional per-game level/hazard tuning hook on the playtest adapter
	var a_ov: Dictionary = candidate.get("adapter_tuning", {})
	if adapter != null and not a_ov.is_empty() and adapter.has_method("playtest_apply_tuning"):
		adapter.call("playtest_apply_tuning", a_ov)
		applied["adapter_keys"] = a_ov.size()

	return applied


static func _apply_prefab_tree(node: Node, p_ov: Dictionary) -> int:
	var modified := 0
	if node is RigidBody3D:
		var rb := node as RigidBody3D
		var pid := String(rb.get_meta("prefab_id", ""))
		if pid != "" and p_ov.has(pid):
			var spec: Dictionary = p_ov[pid]
			if spec.has("body_mass"):
				rb.mass = float(spec["body_mass"])
			var mb := rb.get_node_or_null("MagnetoBody")
			for prop_k: String in spec.keys():
				if prop_k == "body_mass":
					continue
				if mb != null:
					mb.set(prop_k, spec[prop_k])
				if prop_k == "break_force_scale":
					rb.set_meta("magneto_break_scale", float(spec[prop_k]))
				elif prop_k == "emitter_strength":
					rb.set_meta("magneto_emitter", float(spec[prop_k]))
				elif prop_k == "anisotropy":
					rb.set_meta("magneto_anisotropy", float(spec[prop_k]))
			modified += 1

	for child in node.get_children():
		modified += _apply_prefab_tree(child, p_ov)
	return modified
