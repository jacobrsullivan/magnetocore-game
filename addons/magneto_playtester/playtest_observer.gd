# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Universal Magnetic State & 3D Jolt Terrain Observer (`addons/magneto_playtester/`).
##
## Game-agnostic perception layer for any scene containing a `MagnetoField` node.
## Combines `MagnetoField` telemetry, egocentric K-nearest magnetic body descriptors,
## 16-ray 3D Jolt obstacle/drop-shaft sensing, and optional duck-typed adapter goals.

const MAX_NEAREST_BODIES := 24
const RAY_DIRECTIONS := 16
const WALL_RAY_LEN := 2.4
const DROP_PROBE_DIST := 1.45
const DROP_RAY_DEPTH := 2.2

var scene_root: Node3D
var adapter: Node
var field: MagnetoField
var core: RigidBody3D
var _tracked_bodies: Array[RigidBody3D] = []
var _scan_counter: int = 0


func bind_scene(root: Node3D) -> bool:
	scene_root = root
	field = _find_magneto_field(root)
	if field == null:
		return false

	var core_node := field.get_node_or_null(field.core_body)
	if core_node is RigidBody3D:
		core = core_node as RigidBody3D
	elif field.get_parent() is RigidBody3D:
		core = field.get_parent() as RigidBody3D
	else:
		core = _find_named_rigid_body(root, "Core")

	adapter = _find_adapter(root)
	_refresh_tracked_bodies()
	return core != null


func _find_magneto_field(node: Node) -> MagnetoField:
	if node is MagnetoField:
		return node as MagnetoField
	for child in node.get_children():
		var found := _find_magneto_field(child)
		if found != null:
			return found
	return null


func _find_named_rigid_body(node: Node, target_name: String) -> RigidBody3D:
	if node is RigidBody3D and node.name == target_name:
		return node as RigidBody3D
	for child in node.get_children():
		var found := _find_named_rigid_body(child, target_name)
		if found != null:
			return found
	return null


func _find_adapter(root: Node) -> Node:
	if root.has_method("playtest_get_objectives"):
		return root
	if root.is_inside_tree():
		var grp := root.get_tree().get_nodes_in_group("magneto_playtest_adapter")
		for n in grp:
			if root.is_ancestor_of(n) or n == root:
				return n
	return null


func _refresh_tracked_bodies() -> void:
	_tracked_bodies.clear()
	if scene_root == null:
		return
	_collect_magnetic_bodies(scene_root)


func _collect_magnetic_bodies(node: Node) -> void:
	if node is RigidBody3D and node != core:
		var rb := node as RigidBody3D
		if rb.has_node("MagnetoBody") or rb.has_meta("magneto_material"):
			_tracked_bodies.append(rb)
	for child in node.get_children():
		_collect_magnetic_bodies(child)


func observe() -> Dictionary:
	if core == null or field == null or not is_instance_valid(core):
		return {}

	_scan_counter += 1
	if _scan_counter % 60 == 1:
		_refresh_tracked_bodies()

	var c_pos := core.global_position
	var c_vel := core.linear_velocity
	var c_ang := core.angular_velocity
	var dipole_axis := field.global_basis.y.normalized()

	var core_obs := {
		"pos": c_pos,
		"vel": c_vel,
		"speed": c_vel.length(),
		"horiz_speed": Vector2(c_vel.x, c_vel.z).length(),
		"ang_vel": c_ang,
		"yaw_spin": c_ang.y,
		"mass": field.get_assembly_mass(),
		"com_local": field.get_assembly_com_local(),
		"latched_count": field.get_latched_count(),
		"strength": field.strength,
		"polarity": field.polarity,
		"mode": field.get_mode(),
		"ac_freq": field.get_ac_freq(),
		"field_enabled": field.field_enabled,
		"dipole_axis": dipole_axis,
		"emitters_active": field.get_emitters_active(),
		"emitters_culled": field.get_emitters_culled(),
		"pairwise_active": field.get_pairwise_active(),
		"clamped_count": field.get_clamped_count(),
		"body_count": field.get_body_count(),
		"eval_usec": field.get_last_eval_usec(),
		"apply_usec": field.get_last_apply_usec()
	}

	var nearest := _observe_nearest_bodies(c_pos)
	var terrain := _observe_terrain_rays(c_pos)
	var objectives: Array = []
	var penalties: Dictionary = {}
	if adapter != null:
		if adapter.has_method("playtest_get_objectives"):
			objectives = adapter.call("playtest_get_objectives")
		if adapter.has_method("playtest_get_penalties"):
			penalties = adapter.call("playtest_get_penalties")

	return {
		"core": core_obs,
		"nearest_bodies": nearest,
		"terrain": terrain,
		"objectives": objectives,
		"penalties": penalties
	}


func _observe_nearest_bodies(c_pos: Vector3) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for rb in _tracked_bodies:
		if rb == null or not is_instance_valid(rb) or not rb.visible:
			continue
		if rb.get_meta("room_parked", false):
			continue
		var cs := rb.get_node_or_null("CollisionShape3D") as CollisionShape3D
		var is_latched := rb.freeze or (cs == null) or cs.disabled
		var b_pos := rb.global_position
		var d := c_pos.distance_to(b_pos)
		if d > 10.0 and not is_latched:
			continue

		var mat_cls := int(rb.get_meta("magneto_material", 0))
		var can_l := bool(rb.get_meta("magneto_can_latch", false))
		var b_scale := float(rb.get_meta("magneto_break_scale", 1.0))
		var aniso := float(rb.get_meta("magneto_anisotropy", 0.0))
		var prefab_id := String(rb.get_meta("prefab_id", rb.name))
		var is_vol := bool(rb.get_meta("is_volatile", false))

		candidates.append({
			"body": rb,
			"name": rb.name,
			"prefab_id": prefab_id,
			"pos": b_pos,
			"rel_pos": b_pos - c_pos,
			"dist": d,
			"vel": rb.linear_velocity,
			"material_class": mat_cls,
			"is_latched": is_latched,
			"can_latch": can_l,
			"break_force_scale": b_scale,
			"anisotropy": aniso,
			"is_volatile": is_vol
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	if candidates.size() > MAX_NEAREST_BODIES:
		candidates.resize(MAX_NEAREST_BODIES)

	# Enrich K-nearest with live sample_field_at() microtesla readings (E-3)
	for entry in candidates:
		var b_vec := field.sample_field_at(entry["pos"] as Vector3)
		entry["local_b_uT"] = b_vec.length() * 1e6

	return candidates


func _observe_terrain_rays(c_pos: Vector3) -> Dictionary:
	var world := core.get_world_3d()
	if world == null:
		return {"min_wall_dist": WALL_RAY_LEN, "repel_vec": Vector2.ZERO, "nearest_wall_name": "", "drop_dirs": 0}

	var space := world.direct_space_state
	if space == null:
		return {"min_wall_dist": WALL_RAY_LEN, "repel_vec": Vector2.ZERO, "nearest_wall_name": "", "drop_dirs": 0}

	var exclude: Array[RID] = [core.get_rid()]
	var min_wall := WALL_RAY_LEN
	var nearest_wall_name := ""
	var repel_xz := Vector2.ZERO
	var drop_dirs := 0

	for i in range(RAY_DIRECTIONS):
		var ang := float(i) * (TAU / float(RAY_DIRECTIONS))
		var dir3 := Vector3(cos(ang), 0.0, sin(ang))

		var wall_q := PhysicsRayQueryParameters3D.create(c_pos, c_pos + dir3 * WALL_RAY_LEN)
		wall_q.exclude = exclude
		var hit := space.intersect_ray(wall_q)
		if not hit.is_empty():
			var collider_obj: Object = hit.get("collider")
			# Ignore free dynamic salvage modules when measuring static wall/doorway clearance
			if collider_obj is StaticBody3D or collider_obj is AnimatableBody3D:
				var hit_pos: Vector3 = hit["position"]
				var d := c_pos.distance_to(hit_pos)
				if d < min_wall:
					min_wall = d
					nearest_wall_name = String((collider_obj as Node).name)
				if d < 1.35:
					var push := (1.35 - d) / 1.35
					repel_xz -= Vector2(dir3.x, dir3.z) * push

		# Downward probe every 45 deg to sense drop-shafts or ledge edges
		if i % 2 == 0:
			var probe_origin := c_pos + dir3 * DROP_PROBE_DIST
			var drop_q := PhysicsRayQueryParameters3D.create(
				probe_origin, probe_origin + Vector3(0.0, -DROP_RAY_DEPTH, 0.0)
			)
			drop_q.exclude = exclude
			var floor_hit := space.intersect_ray(drop_q)
			if floor_hit.is_empty():
				drop_dirs += 1

	return {
		"min_wall_dist": min_wall,
		"repel_vec": repel_xz,
		"nearest_wall_name": nearest_wall_name,
		"drop_dirs": drop_dirs
	}
