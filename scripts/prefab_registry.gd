# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Central `.tscn` Prefab Catalog & Factory for MagnetoCore: Breach & Salvage (Track 3).
##
## Loads all 14 reusable `.tscn` module and hazard scenes from `res://scenes/prefabs/`
## and instantiates them with deterministic naming, PR-1 CCD verification, and 3D VFX.

const PREFAB_PATHS := {
	# Salvageable & Tactical Modules (6 archetypes covering all playable roles & materials)
	"ferro_armor":       "res://scenes/prefabs/modules/ferro_armor.tscn",
	"rail_dart":         "res://scenes/prefabs/modules/rail_dart.tscn",
	"dipole_lance":      "res://scenes/prefabs/modules/dipole_lance.tscn",
	"volatile_canister": "res://scenes/prefabs/modules/volatile_canister.tscn",
	"bismuth_cushion":   "res://scenes/prefabs/modules/bismuth_cushion.tscn",
	"pairwise_lure":     "res://scenes/prefabs/modules/pairwise_lure.tscn",
	# Facility Hazards, Mechanisms & Payloads (8 archetypes)
	"security_turret":   "res://scenes/prefabs/hazards/security_turret.tscn",
	"turret_slug":       "res://scenes/prefabs/hazards/turret_slug.tscn",
	"aniso_girder":      "res://scenes/prefabs/hazards/aniso_girder.tscn",
	"concrete_bulkhead": "res://scenes/prefabs/hazards/concrete_bulkhead.tscn",
	"copper_eddy_coil":  "res://scenes/prefabs/hazards/copper_eddy_coil.tscn",
	"ac_vault_rotor":    "res://scenes/prefabs/hazards/ac_vault_rotor.tscn",
	"proximity_mine":    "res://scenes/prefabs/hazards/proximity_mine.tscn",
	"reactor_seed":      "res://scenes/prefabs/hazards/reactor_seed.tscn",
}

var _packed_cache: Dictionary = {}
var total_spawned: int = 0
var spawned_by_id: Dictionary = {}


func preload_all() -> void:
	for pid: String in PREFAB_PATHS.keys():
		if not _packed_cache.has(pid):
			var path: String = PREFAB_PATHS[pid]
			_packed_cache[pid] = load(path) as PackedScene


func get_registered_count() -> int:
	return PREFAB_PATHS.size()


func spawn(
	prefab_id: String,
	parent: Node3D,
	vfx: Node3D,
	pos: Vector3,
	custom_name: String = "",
	rot_rad: Vector3 = Vector3.ZERO
) -> RigidBody3D:
	if not _packed_cache.has(prefab_id):
		if not PREFAB_PATHS.has(prefab_id):
			push_error("[PrefabRegistry] Unknown prefab_id: %s" % prefab_id)
			return null
		_packed_cache[prefab_id] = load(PREFAB_PATHS[prefab_id]) as PackedScene

	var scene: PackedScene = _packed_cache[prefab_id] as PackedScene
	if scene == null:
		push_error("[PrefabRegistry] Failed to load PackedScene for: %s" % prefab_id)
		return null

	var rb: RigidBody3D = scene.instantiate() as RigidBody3D
	if custom_name != "":
		rb.name = custom_name
	rb.position = pos
	rb.rotation = rot_rad
	if rb.has_method("initialize_prefab"):
		rb.call("initialize_prefab", vfx)
	parent.add_child(rb)

	total_spawned += 1
	spawned_by_id[prefab_id] = int(spawned_by_id.get(prefab_id, 0)) + 1
	return rb
