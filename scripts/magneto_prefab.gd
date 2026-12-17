# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RigidBody3D
## Reusable Dynamic Prefab Base for MagnetoCore: Breach & Salvage (Track 3).
##
## Attached to the root RigidBody3D of every `.tscn` prefab under `scenes/prefabs/`.
## Guarantees PR-1 Continuous Collision Detection (`continuous_cd = true`), constructs
## the matching Jolt 3D `CollisionShape3D` (`SphereShape3D`, `CylinderShape3D`,
## `CapsuleShape3D`, or `BoxShape3D`), attaches a configured `MagnetoBody` child node,
## and builds the 3D composite visual silhouette via `MagnetoVFX`.

@export var prefab_id: String = "generic_module"
@export var category: String = "module"
@export var shape_kind: int = 0
@export var collider_size: Vector3 = Vector3(0.35, 0.35, 0.35)
@export var body_mass: float = 2.0
@export var base_color: Color = Color(0.55, 0.62, 0.70)
@export_enum("Inert:0", "Ferro:1", "PermanentMagnet:2", "Conductive:3", "Diamagnetic:4") var material_class: int = 1
@export var can_latch: bool = true
@export var break_force_scale: float = 1.0
@export var anisotropy: float = 0.0
@export var moment: float = 0.0
@export var moment_axis: Vector3 = Vector3.UP
@export var emitter_strength: float = 0.0
@export var is_volatile: bool = false
@export var volatile_blast_radius: float = 2.4
@export var volatile_blast_impulse: float = 26.0

var _initialized: bool = false
var volatile_detonated: bool = false


func _ready() -> void:
	if not _initialized:
		initialize_prefab(null)


func initialize_prefab(vfx: Node3D) -> void:
	if _initialized:
		return
	_initialized = true

	# PR-1 invariant: CCD is mandatory on EVERY dynamic body that can enter the magnetic field
	continuous_cd = true
	mass = body_mass
	linear_damp = 0.4
	angular_damp = 2.5 if shape_kind == 8 else 0.5
	set_meta("prefab_id", prefab_id)
	set_meta("prefab_category", category)
	set_meta("is_volatile", is_volatile)

	# 1. Build genuine 3D Jolt collision primitive (CollisionShape3D must be child index 0)
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	if shape_kind == 2:
		# RAIL_DART -> CapsuleShape3D
		var cap := CapsuleShape3D.new()
		cap.radius = minf(collider_size.x, collider_size.z) * 0.52
		cap.height = maxf(collider_size.y * 1.25, cap.radius * 2.04)
		cs.shape = cap
	elif shape_kind in [1, 3, 6, 7, 9, 14]:
		# FERRO_ARMOR, TURRET, COPPER_COIL, AC_ROTOR, LURE_MAGNET, VOLATILE_CANISTER -> CylinderShape3D
		var cyl := CylinderShape3D.new()
		cyl.radius = collider_size.x * 0.56
		cyl.height = collider_size.y
		cs.shape = cyl
	elif shape_kind == 11:
		# TURRET SLUG -> compact SphereShape3D
		var slug_sph := SphereShape3D.new()
		slug_sph.radius = collider_size.x * 0.50
		cs.shape = slug_sph
	elif shape_kind in [8, 10]:
		# NAVAL_MINE, REACTOR_SEED -> SphereShape3D
		var sph := SphereShape3D.new()
		sph.radius = collider_size.x * 0.58
		cs.shape = sph
	else:
		# GIRDER, BULKHEAD, BISMUTH_CUSHION, DIPOLE_LANCE, generic -> BoxShape3D
		var box := BoxShape3D.new()
		box.size = collider_size
		cs.shape = box
	add_child(cs)

	# 2. Build 3D composite visual silhouette
	if vfx != null:
		vfx.build_body_visuals(
			self, collider_size, base_color, material_class, moment_axis, anisotropy, shape_kind
		)
	else:
		var mi := MeshInstance3D.new()
		mi.name = "BodyMesh"
		var mesh := BoxMesh.new()
		mesh.size = collider_size
		mi.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = base_color
		mat.metallic = 0.5
		mat.roughness = 0.35
		mi.material_override = mat
		add_child(mi)

	# 3. Attach MagnetoBody node (MagnetoForce v0.3.0 GDExtension)
	var mb := MagnetoBody.new()
	mb.name = "MagnetoBody"
	mb.material_class = material_class
	mb.auto_geometry = true
	mb.can_latch = can_latch
	mb.break_force_scale = break_force_scale
	mb.anisotropy = anisotropy
	mb.moment = moment
	mb.moment_axis = moment_axis
	mb.emitter_strength = emitter_strength
	mb.emitter_axis = moment_axis
	add_child(mb)
