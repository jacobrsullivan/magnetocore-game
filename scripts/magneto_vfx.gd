# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Tactile visual feedback ("Game Juice") & 3D Silhouette Builder for MagnetoCore: Breach & Salvage.
##
## Provides:
## 1. 3D Elevation-tracking ShaderMaterial magnetic aura visualizing R_latch (0.75 m),
##    R_field (4.0 m), polarity (+1 Cyan / -1 Crimson-Magenta), Pulse/AC modulation,
##    tilted dipole axis lobe projection, and Cold-Core Stealth mode, plus a 3D Dipole
##    Gimbal Ring with North/South pole caps.
## 2. Purpose-built 3D silhouettes (Step A): Capsule/Conical Rail-Darts, Octagonal Beveled
##    Ferro Shield Plates, Articulated Tripod Sentry Turret, 3D Structural I-Beam Girder,
##    Toroidal Copper Induction Coil, Cylindrical Turbine Rotor, Spiked Spherical Naval
##    Mines/Slugs, and Gyro-Caged Spherical Reactor Seed.
## 3. Dynamic Eddy-Current amber glow on Conductive copper bodies proportional to
##    |B|^2 * |v_perp| via MagnetoField.sample_field_at() (E-3).
## 4. Induced-flux cyan emissive shimmer on Ferro bodies inside R_field.
## 5. Pooled CPUParticles3D spark bursts for latch, break, and breach impacts.

enum ShapeKind {
	BOX = 0,
	FERRO_ARMOR = 1,
	RAIL_DART = 2,
	TURRET = 3,
	GIRDER = 4,
	BULKHEAD = 5,
	COPPER_COIL = 6,
	AC_ROTOR = 7,
	NAVAL_MINE = 8,
	LURE_MAGNET = 9,
	REACTOR_SEED = 10,
	SLUG = 11,
	BISMUTH_CUSHION = 12,
	DIPOLE_LANCE = 13,
	VOLATILE_CANISTER = 14
}

const FIELD_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform float r_latch = 0.75;
uniform float r_field = 4.0;
uniform float disc_half_size = 4.5;
uniform float field_polarity = 1.0;
uniform float field_strength = 1.0;
uniform int field_mode = 0;
uniform float field_enabled = 1.0;
uniform vec2 dipole_dir_xz = vec2(0.0, 0.0);

void fragment() {
	vec2 local_xz = (UV - vec2(0.5)) * (disc_half_size * 2.0);
	float r = length(local_xz);

	if (r > r_field * 1.06) {
		discard;
	}

	vec3 cyan_north = vec3(0.10, 0.88, 1.00);
	vec3 crimson_south = vec3(1.00, 0.16, 0.48);
	vec3 ac_violet = vec3(0.75, 0.32, 1.00);
	vec3 base_col = (field_polarity >= 0.0) ? cyan_north : crimson_south;
	if (field_mode == 2) {
		base_col = mix(base_col, ac_violet, 0.5 + 0.5 * sin(TIME * 18.0));
	}

	// Crisp outer R_field (4.0 m) ring and inner R_latch (0.75 m) capture horizon ring
	float outer_ring = smoothstep(0.07, 0.0, abs(r - r_field));
	float latch_ring = smoothstep(0.045, 0.0, abs(r - r_latch));

	// Azimuthal angle for dashed stealth ring and directional dipole lobes
	float ang = atan(local_xz.y, local_xz.x);
	float dash = step(0.0, sin(ang * 16.0));

	if (field_enabled < 0.5) {
		// Cold-Core Stealth mode: dim dashed tactical perimeter ring
		float stealth_alpha = (outer_ring * dash * 0.28 + latch_ring * 0.35);
		ALBEDO = vec3(0.30, 0.52, 0.68);
		ALPHA = clamp(stealth_alpha, 0.0, 0.45);
	} else {
		// Animated radial flux waves (inward for +1 North, outward for -1 South)
		float speed = (field_mode == 1) ? 7.5 : 3.2;
		float phase = r * 4.5 + TIME * speed * field_polarity;
		if (field_mode == 2) {
			phase = r * 5.0 + sin(TIME * 12.0) * 3.0;
		}
		float ripples = pow(max(0.0, 0.5 + 0.5 * sin(phase)), 3.0);
		float radial_falloff = clamp(1.0 - (r / r_field), 0.0, 1.0);

		// Directional lobe brightening when Core dipole axis is tilted
		float tilt_len = length(dipole_dir_xz);
		float lobe_boost = 1.0;
		if (tilt_len > 0.05 && r > 0.05) {
			vec2 dir_n = normalize(dipole_dir_xz);
			float align = abs(dot(normalize(local_xz), dir_n));
			lobe_boost = 1.0 + tilt_len * align * 0.85;
		}

		float strength_vis = clamp(field_strength, 0.2, 2.5);
		float alpha = (
			outer_ring * 0.65
			+ latch_ring * 0.85
			+ ripples * radial_falloff * 0.24 * strength_vis * lobe_boost
			+ pow(radial_falloff, 2.2) * 0.14 * strength_vis
		);
		ALBEDO = base_col * (0.9 + 0.35 * strength_vis);
		ALPHA = clamp(alpha, 0.0, 0.85);
	}
}
"""

const CORE_CHECKER_SHADER_CODE := """
shader_type spatial;

uniform float field_polarity = 1.0;
uniform float field_strength = 1.0;
uniform float field_enabled = 1.0;

varying vec3 v_local_nrm;

void vertex() {
	v_local_nrm = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(v_local_nrm);
	// Spherical longitude (-PI..PI) and latitude (-PI/2..PI/2) locked to object space
	float lon = atan(n.z, n.x);
	float lat = asin(clamp(n.y, -1.0, 1.0));

	// 8 longitude sectors x 4 latitude bands = high-contrast spherical checkerboard
	float u_cell = floor((lon / 3.14159265 + 1.0) * 4.0);
	float v_cell = floor((lat / 1.57079632 + 1.0) * 2.0);
	float checker = mod(u_cell + v_cell, 2.0);

	// Crisp equatorial band and prime-meridian seam for unambiguous roll & spin readability
	float equator_band = smoothstep(0.065, 0.025, abs(n.y));
	float meridian_band = smoothstep(0.050, 0.018, abs(n.x)) * step(0.0, n.z);

	vec3 dark_tile = vec3(0.08, 0.11, 0.17);
	vec3 bright_north = vec3(0.16, 0.90, 1.00);
	vec3 bright_south = vec3(1.00, 0.24, 0.50);
	vec3 bright_stealth = vec3(0.42, 0.50, 0.60);

	vec3 bright_tile = (field_enabled < 0.5)
		? bright_stealth
		: ((field_polarity >= 0.0) ? bright_north : bright_south);

	vec3 col = mix(dark_tile, bright_tile, checker);
	// Gold-white equatorial stripe & bright meridian tick
	vec3 seam_col = (field_enabled < 0.5) ? vec3(0.65, 0.72, 0.80) : vec3(1.00, 0.92, 0.45);
	col = mix(col, seam_col, clamp(equator_band * 0.85 + meridian_band * 0.75, 0.0, 1.0));

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = col;
	METALLIC = mix(0.75, 0.30, checker);
	ROUGHNESS = mix(0.28, 0.18, checker);
	float em_scale = (field_enabled < 0.5) ? 0.15 : (0.45 + clamp(field_strength, 0.0, 2.5) * 0.35);
	EMISSION = (col * checker * 0.55 + seam_col * equator_band * 0.45 + bright_tile * fresnel * 0.85) * em_scale;
}
"""

var is_headless: bool = false
var field_disc: MeshInstance3D
var field_shader_mat: ShaderMaterial
var core_mat: StandardMaterial3D
var core_checker_mat: ShaderMaterial
var core_checker_applied: bool = false
var core_axis_ring: MeshInstance3D
var core_north_cap: MeshInstance3D
var core_south_cap: MeshInstance3D

# Registered dynamic material entries for E-3 spatial field reactive shaders
var conductive_entries: Array[Dictionary] = []
var ferro_entries: Array[Dictionary] = []
var diamagnetic_entries: Array[Dictionary] = []
var distinct_3d_shapes_built: int = 0

# Pooled CPUParticles3D emitters for zero-stutter impact bursts
var particle_pool: Array[CPUParticles3D] = []
var pool_cursor: int = 0
var bursts_spawned: int = 0
var max_eddy_glow_recorded: float = 0.0


func setup(headless: bool, core_body: RigidBody3D) -> void:
	is_headless = headless

	# 1. Elevation-tracking magnetic field shader disc
	field_disc = MeshInstance3D.new()
	field_disc.name = "GroundFieldAura"
	var plane := PlaneMesh.new()
	plane.size = Vector2(9.0, 9.0)
	field_disc.mesh = plane

	var sh := Shader.new()
	sh.code = FIELD_SHADER_CODE
	field_shader_mat = ShaderMaterial.new()
	field_shader_mat.shader = sh
	field_disc.material_override = field_shader_mat
	field_disc.position = Vector3(0.0, 0.025, 0.0)
	add_child(field_disc)

	# 2. Core 3D spherical checker-pattern shader + dipole gimbal ring + North/South pole caps
	if core_body != null:
		for child in core_body.get_children():
			if child is MeshInstance3D:
				var checker_sh := Shader.new()
				checker_sh.code = CORE_CHECKER_SHADER_CODE
				core_checker_mat = ShaderMaterial.new()
				core_checker_mat.shader = checker_sh
				child.material_override = core_checker_mat
				core_checker_applied = true
				break

		core_axis_ring = MeshInstance3D.new()
		core_axis_ring.name = "DipoleAxisRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.53
		torus.outer_radius = 0.60
		torus.rings = 24
		torus.ring_segments = 16
		core_axis_ring.mesh = torus
		core_axis_ring.material_override = _create_mat(
			Color(0.95, 0.98, 1.0), 0.85, 0.15, Color(0.25, 0.85, 1.0), 0.9
		)
		add_child(core_axis_ring)

		# North (+Y) & South (-Y) 3D pole beacons on the gimbal ring
		core_north_cap = MeshInstance3D.new()
		core_north_cap.name = "CoreNorthBeacon"
		var n_cone := CylinderMesh.new()
		n_cone.top_radius = 0.02
		n_cone.bottom_radius = 0.14
		n_cone.height = 0.22
		core_north_cap.mesh = n_cone
		core_north_cap.position = Vector3(0.0, 0.62, 0.0)
		core_north_cap.material_override = _create_mat(
			Color(1.0, 0.18, 0.28), 0.6, 0.2, Color(1.0, 0.15, 0.25), 1.4
		)
		core_axis_ring.add_child(core_north_cap)

		core_south_cap = MeshInstance3D.new()
		core_south_cap.name = "CoreSouthBeacon"
		var s_cyl := CylinderMesh.new()
		s_cyl.top_radius = 0.12
		s_cyl.bottom_radius = 0.06
		s_cyl.height = 0.18
		core_south_cap.mesh = s_cyl
		core_south_cap.position = Vector3(0.0, -0.60, 0.0)
		core_south_cap.material_override = _create_mat(
			Color(0.14, 0.48, 1.0), 0.6, 0.2, Color(0.10, 0.40, 0.95), 1.4
		)
		core_axis_ring.add_child(core_south_cap)

	# 3. Pre-allocate pooled CPUParticles3D burst emitters
	for i in range(8):
		var p := CPUParticles3D.new()
		p.name = "SparkBurst_%d" % i
		p.emitting = false
		p.one_shot = true
		p.amount = 18
		p.lifetime = 0.32
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 125.0
		p.gravity = Vector3(0.0, -9.8, 0.0)
		p.initial_velocity_min = 2.2
		p.initial_velocity_max = 5.8

		var spark_mesh := SphereMesh.new()
		spark_mesh.radius = 0.035
		spark_mesh.height = 0.07
		var spark_mat := StandardMaterial3D.new()
		spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_mat.vertex_color_use_as_albedo = true
		spark_mesh.material = spark_mat
		p.mesh = spark_mesh
		add_child(p)
		particle_pool.append(p)


func build_body_visuals(
	rb: RigidBody3D,
	sz: Vector3,
	base_col: Color,
	mat_class: int,
	mom_axis: Vector3,
	aniso: float,
	shape_kind: int = ShapeKind.BOX
) -> void:
	if shape_kind != ShapeKind.BOX:
		distinct_3d_shapes_built += 1

	match shape_kind:
		ShapeKind.RAIL_DART:
			_build_rail_dart(rb, sz)
			return
		ShapeKind.AC_ROTOR:
			_build_ac_rotor(rb, sz)
			return
		ShapeKind.LURE_MAGNET:
			_build_lure_magnet(rb, sz)
			return
		ShapeKind.FERRO_ARMOR:
			_build_ferro_armor(rb, sz, base_col)
			return
		ShapeKind.TURRET:
			_build_turret(rb, sz, base_col)
			return
		ShapeKind.GIRDER:
			_build_girder(rb, sz, base_col)
			return
		ShapeKind.BULKHEAD:
			_build_bulkhead(rb, sz, base_col)
			return
		ShapeKind.COPPER_COIL:
			_build_copper_coil(rb, sz, base_col)
			return
		ShapeKind.NAVAL_MINE:
			_build_naval_mine(rb, sz, base_col)
			return
		ShapeKind.REACTOR_SEED:
			_build_reactor_seed(rb, sz, base_col)
			return
		ShapeKind.SLUG:
			_build_slug(rb, sz, base_col)
			return
		ShapeKind.BISMUTH_CUSHION:
			_build_bismuth_cushion(rb, sz, base_col)
			return
		ShapeKind.DIPOLE_LANCE:
			_build_dipole_lance(rb, sz, base_col)
			return
		ShapeKind.VOLATILE_CANISTER:
			_build_volatile_canister(rb, sz, base_col)
			return

	# Fallback for generic PermanentMagnet or Box bodies
	if mat_class == MagnetoBody.MATERIAL_PERMANENT_MAGNET:
		_build_lure_magnet(rb, sz)
		return

	var mi := MeshInstance3D.new()
	mi.name = "BodyMesh"
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh

	if mat_class == MagnetoBody.MATERIAL_CONDUCTIVE:
		var cond_mat := _create_mat(base_col, 0.82, 0.22, Color(1.0, 0.55, 0.10), 0.10)
		mi.material_override = cond_mat
		rb.add_child(mi)
		conductive_entries.append({"body": rb, "mat": cond_mat})
	elif mat_class == MagnetoBody.MATERIAL_FERRO:
		var ferro_mat := _create_mat(base_col, 0.72, 0.32, Color(0.15, 0.75, 1.0), 0.05)
		mi.material_override = ferro_mat
		rb.add_child(mi)
		ferro_entries.append({"body": rb, "mat": ferro_mat})
		if aniso > 0.1:
			var spine_mi := MeshInstance3D.new()
			spine_mi.name = "AnisoFluxSpine"
			var spine_box := BoxMesh.new()
			spine_box.size = Vector3(sz.x * 0.96, sz.y * 1.04, sz.z * 0.22)
			spine_mi.mesh = spine_box
			spine_mi.material_override = _create_mat(
				Color(0.30, 0.88, 1.0), 0.8, 0.2, Color(0.15, 0.75, 1.0), 0.55
			)
			rb.add_child(spine_mi)
	else:
		mi.material_override = _create_mat(base_col, 0.20, 0.75, Color.BLACK, 0.0)
		rb.add_child(mi)


func _build_rail_dart(rb: RigidBody3D, sz: Vector3) -> void:
	# 3D Conical/Cylindrical Neodymium Rail-Dart (North=Crimson Nose, South=Cobalt Tail)
	var rad := minf(sz.x, sz.z) * 0.45
	var h := sz.y

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cone := CylinderMesh.new()
	n_cone.top_radius = rad * 0.18
	n_cone.bottom_radius = rad
	n_cone.height = h * 0.50
	north_mi.mesh = n_cone
	north_mi.position = Vector3(0.0, h * 0.26, 0.0)
	north_mi.material_override = _create_mat(
		Color(0.98, 0.16, 0.22), 0.65, 0.22, Color(0.90, 0.10, 0.18), 0.55
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad
	s_cyl.bottom_radius = rad * 1.12
	s_cyl.height = h * 0.46
	south_mi.mesh = s_cyl
	south_mi.position = Vector3(0.0, -h * 0.25, 0.0)
	south_mi.material_override = _create_mat(
		Color(0.12, 0.44, 0.98), 0.65, 0.22, Color(0.08, 0.32, 0.88), 0.55
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = rad * 1.06
	b_cyl.bottom_radius = rad * 1.06
	b_cyl.height = h * 0.10
	band_mi.mesh = b_cyl
	band_mi.material_override = _create_mat(
		Color(0.96, 0.98, 1.0), 0.35, 0.18, Color(0.65, 0.72, 0.85), 0.35
	)
	rb.add_child(band_mi)


func _build_ac_rotor(rb: RigidBody3D, sz: Vector3) -> void:
	# 3D Cylindrical Two-Tone Turbine / Bar-Magnet Rotor along X axis with central hub
	var rad := sz.y * 0.42
	var half_len := sz.x * 0.48

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cyl := CylinderMesh.new()
	n_cyl.top_radius = rad
	n_cyl.bottom_radius = rad
	n_cyl.height = half_len
	north_mi.mesh = n_cyl
	north_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	north_mi.position = Vector3(half_len * 0.52, 0.0, 0.0)
	north_mi.material_override = _create_mat(
		Color(0.98, 0.16, 0.24), 0.65, 0.22, Color(0.90, 0.12, 0.20), 0.60
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad
	s_cyl.bottom_radius = rad
	s_cyl.height = half_len
	south_mi.mesh = s_cyl
	south_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	south_mi.position = Vector3(-half_len * 0.52, 0.0, 0.0)
	south_mi.material_override = _create_mat(
		Color(0.12, 0.44, 0.98), 0.65, 0.22, Color(0.08, 0.32, 0.88), 0.60
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var hub := CylinderMesh.new()
	hub.top_radius = rad * 1.25
	hub.bottom_radius = rad * 1.25
	hub.height = sz.y * 1.15
	band_mi.mesh = hub
	band_mi.material_override = _create_mat(
		Color(0.95, 0.98, 1.0), 0.75, 0.18, Color(0.55, 0.75, 1.0), 0.40
	)
	rb.add_child(band_mi)


func _build_lure_magnet(rb: RigidBody3D, sz: Vector3) -> void:
	# 3D Cylindrical Dipole Lure Capsule along X axis with vertical beacon ring
	var rad := sz.y * 0.44
	var half_len := sz.x * 0.46

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cyl := CylinderMesh.new()
	n_cyl.top_radius = rad * 0.85
	n_cyl.bottom_radius = rad
	n_cyl.height = half_len
	north_mi.mesh = n_cyl
	north_mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	north_mi.position = Vector3(half_len * 0.52, 0.0, 0.0)
	north_mi.material_override = _create_mat(
		Color(0.98, 0.18, 0.24), 0.60, 0.25, Color(0.88, 0.10, 0.18), 0.55
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad * 0.85
	s_cyl.bottom_radius = rad
	s_cyl.height = half_len
	south_mi.mesh = s_cyl
	s_cyl.radial_segments = 16
	south_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	south_mi.position = Vector3(-half_len * 0.52, 0.0, 0.0)
	south_mi.material_override = _create_mat(
		Color(0.14, 0.44, 0.98), 0.60, 0.25, Color(0.08, 0.30, 0.88), 0.55
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var ring := TorusMesh.new()
	ring.inner_radius = rad * 0.75
	ring.outer_radius = rad * 1.15
	band_mi.mesh = ring
	band_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	band_mi.material_override = _create_mat(
		Color(0.95, 0.98, 1.0), 0.4, 0.2, Color(0.65, 0.75, 0.90), 0.35
	)
	rb.add_child(band_mi)


func _build_ferro_armor(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Octagonal Reactive Shield Disc + Beveled Rim + Induced-Flux Core Cap
	var ferro_mat := _create_mat(base_col, 0.82, 0.26, Color(0.15, 0.78, 1.0), 0.08)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var disc_mi := MeshInstance3D.new()
	disc_mi.name = "BodyMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = sz.x * 0.48
	cyl.bottom_radius = sz.x * 0.54
	cyl.height = sz.y * 0.72
	cyl.radial_segments = 8
	disc_mi.mesh = cyl
	disc_mi.material_override = ferro_mat
	rb.add_child(disc_mi)

	var rim_mi := MeshInstance3D.new()
	rim_mi.name = "ArmorRim"
	var torus := TorusMesh.new()
	torus.inner_radius = sz.x * 0.36
	torus.outer_radius = sz.x * 0.52
	torus.rings = 8
	torus.ring_segments = 8
	rim_mi.mesh = torus
	rim_mi.material_override = _create_mat(Color(0.32, 0.38, 0.46), 0.9, 0.2, Color.BLACK, 0.0)
	rb.add_child(rim_mi)


func _build_turret(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Octagonal Armored Base + Swiveling Dome Head + Dual Rail Barrels
	var ferro_mat := _create_mat(base_col, 0.75, 0.30, Color(0.95, 0.45, 0.12), 0.20)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var base_mi := MeshInstance3D.new()
	base_mi.name = "BodyMesh"
	var ped := CylinderMesh.new()
	ped.top_radius = sz.x * 0.42
	ped.bottom_radius = sz.x * 0.54
	ped.height = sz.y * 0.58
	ped.radial_segments = 8
	base_mi.mesh = ped
	base_mi.position = Vector3(0.0, -sz.y * 0.18, 0.0)
	base_mi.material_override = _create_mat(Color(0.28, 0.32, 0.38), 0.85, 0.28, Color.BLACK, 0.0)
	rb.add_child(base_mi)

	var head := Node3D.new()
	head.name = "TurretSwivelHead"
	head.position = Vector3(0.0, sz.y * 0.18, 0.0)
	rb.add_child(head)

	var dome_mi := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = sz.x * 0.40
	dome.height = sz.y * 0.48
	dome_mi.mesh = dome
	dome_mi.material_override = ferro_mat
	head.add_child(dome_mi)

	for side in [-1.0, 1.0]:
		var barrel_mi := MeshInstance3D.new()
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.045
		b_cyl.bottom_radius = 0.060
		b_cyl.height = 0.46
		barrel_mi.mesh = b_cyl
		barrel_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		barrel_mi.position = Vector3(side * 0.11, 0.02, -0.24)
		barrel_mi.material_override = _create_mat(
			Color(0.18, 0.22, 0.26), 0.9, 0.2, Color(1.0, 0.35, 0.10), 0.35
		)
		head.add_child(barrel_mi)


func _build_girder(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# True 3D Structural Steel I-Beam Truss (Top/Bottom Flanges + Web + Anisotropic Spine)
	var ferro_mat := _create_mat(base_col, 0.80, 0.28, Color(0.15, 0.78, 1.0), 0.08)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var web_mi := MeshInstance3D.new()
	web_mi.name = "BodyMesh"
	var web := BoxMesh.new()
	web.size = Vector3(sz.x, sz.y * 0.76, sz.z * 0.24)
	web_mi.mesh = web
	web_mi.material_override = ferro_mat
	rb.add_child(web_mi)

	for y_sign in [-1.0, 1.0]:
		var flange_mi := MeshInstance3D.new()
		var fl := BoxMesh.new()
		fl.size = Vector3(sz.x, sz.y * 0.20, sz.z)
		flange_mi.mesh = fl
		flange_mi.position = Vector3(0.0, y_sign * (sz.y * 0.40), 0.0)
		flange_mi.material_override = ferro_mat
		rb.add_child(flange_mi)

	var spine_mi := MeshInstance3D.new()
	spine_mi.name = "AnisoFluxSpine"
	var spine_box := BoxMesh.new()
	spine_box.size = Vector3(sz.x * 0.98, sz.y * 0.26, sz.z * 0.38)
	spine_mi.mesh = spine_box
	spine_mi.material_override = _create_mat(
		Color(0.28, 0.90, 1.0), 0.85, 0.18, Color(0.15, 0.80, 1.0), 0.65
	)
	rb.add_child(spine_mi)


func _build_bulkhead(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Reinforced Concrete Blast Barrier with Hazard Stripes & Top Rebar Rods
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "BodyMesh"
	var box := BoxMesh.new()
	box.size = Vector3(sz.x, sz.y * 0.88, sz.z)
	wall_mi.mesh = box
	wall_mi.position = Vector3(0.0, -sz.y * 0.06, 0.0)
	wall_mi.material_override = _create_mat(base_col, 0.15, 0.82, Color.BLACK, 0.0)
	rb.add_child(wall_mi)

	var stripe_mi := MeshInstance3D.new()
	var s_box := BoxMesh.new()
	s_box.size = Vector3(sz.x * 1.03, sz.y * 0.18, sz.z * 1.01)
	stripe_mi.mesh = s_box
	stripe_mi.position = Vector3(0.0, sz.y * 0.12, 0.0)
	stripe_mi.material_override = _create_mat(Color(0.95, 0.65, 0.10), 0.2, 0.6, Color(0.5, 0.3, 0.0), 0.25)
	rb.add_child(stripe_mi)

	for z_off in [-0.35, 0.0, 0.35]:
		var rebar_mi := MeshInstance3D.new()
		var r_cyl := CylinderMesh.new()
		r_cyl.top_radius = 0.025
		r_cyl.bottom_radius = 0.025
		r_cyl.height = sz.y * 0.28
		rebar_mi.mesh = r_cyl
		rebar_mi.position = Vector3(0.0, sz.y * 0.44, z_off * sz.z)
		rebar_mi.material_override = _create_mat(Color(0.45, 0.38, 0.32), 0.7, 0.5, Color.BLACK, 0.0)
		rb.add_child(rebar_mi)


func _build_copper_coil(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Toroidal Copper Induction Coil (TorusMesh + Central Ceramic Core)
	var cond_mat := _create_mat(base_col, 0.88, 0.18, Color(1.0, 0.55, 0.10), 0.12)
	conductive_entries.append({"body": rb, "mat": cond_mat})

	var torus_mi := MeshInstance3D.new()
	torus_mi.name = "BodyMesh"
	var torus := TorusMesh.new()
	torus.inner_radius = sz.x * 0.24
	torus.outer_radius = sz.x * 0.54
	torus.rings = 20
	torus.ring_segments = 16
	torus_mi.mesh = torus
	torus_mi.material_override = cond_mat
	rb.add_child(torus_mi)

	var core_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = sz.x * 0.28
	cyl.bottom_radius = sz.x * 0.28
	cyl.height = sz.y * 0.95
	core_mi.mesh = cyl
	core_mi.material_override = _create_mat(Color(0.20, 0.22, 0.26), 0.5, 0.4, Color.BLACK, 0.0)
	rb.add_child(core_mi)


func _build_naval_mine(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Spiked Spherical Proximity Mine (SphereMesh + 3 Orthogonal Contact Horn Cylinders)
	var ferro_mat := _create_mat(base_col, 0.78, 0.28, Color(0.95, 0.20, 0.25), 0.15)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var sph_mi := MeshInstance3D.new()
	sph_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	var r := sz.x * 0.48
	sph.radius = r
	sph.height = r * 2.0
	sph_mi.mesh = sph
	sph_mi.material_override = ferro_mat
	rb.add_child(sph_mi)

	var spike_rotations := [
		Vector3(0.0, 0.0, 0.0),
		Vector3(90.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 90.0)
	]
	for rot in spike_rotations:
		var sp_mi := MeshInstance3D.new()
		var sp_cyl := CylinderMesh.new()
		sp_cyl.top_radius = 0.022
		sp_cyl.bottom_radius = 0.022
		sp_cyl.height = r * 2.55
		sp_mi.mesh = sp_cyl
		sp_mi.rotation_degrees = rot
		sp_mi.material_override = _create_mat(
			Color(0.85, 0.22, 0.22), 0.7, 0.3, Color(0.9, 0.15, 0.15), 0.35
		)
		rb.add_child(sp_mi)


func _build_reactor_seed(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Spherical Reactor Core Suspended Inside Orthogonal Gyroscopic Containment Rings
	var r := sz.x * 0.46
	var seed_mat := _create_mat(base_col, 0.65, 0.20, base_col, 0.75)

	var core_mi := MeshInstance3D.new()
	core_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	sph.radius = r * 0.78
	sph.height = r * 1.56
	core_mi.mesh = sph
	core_mi.material_override = seed_mat
	rb.add_child(core_mi)

	for rot in [Vector3(45.0, 0.0, 0.0), Vector3(0.0, 0.0, 45.0)]:
		var cage_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r * 0.86
		torus.outer_radius = r * 1.05
		torus.rings = 18
		torus.ring_segments = 12
		cage_mi.mesh = torus
		cage_mi.rotation_degrees = rot
		cage_mi.material_override = _create_mat(
			Color(0.35, 0.42, 0.50), 0.90, 0.20, Color(0.15, 0.85, 0.60), 0.30
		)
		rb.add_child(cage_mi)


func _build_slug(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Spherical Ferromagnetic Kinetic Slug with Glowing Equatorial Band
	var ferro_mat := _create_mat(base_col, 0.85, 0.20, Color(1.0, 0.55, 0.15), 0.55)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var sph_mi := MeshInstance3D.new()
	sph_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	var r := sz.x * 0.50
	sph.radius = r
	sph.height = r * 2.0
	sph_mi.mesh = sph
	sph_mi.material_override = ferro_mat
	rb.add_child(sph_mi)


func _build_bismuth_cushion(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Iridescent Stepped Bismuth Hopper Crystal (MATERIAL_DIAMAGNETIC, R-4)
	var dia_mat_base := _create_mat(base_col, 0.88, 0.14, Color(0.28, 0.95, 0.92), 0.25)
	var dia_mat_mid := _create_mat(Color(0.62, 0.42, 0.95), 0.90, 0.12, Color(0.55, 0.35, 1.0), 0.30)
	var dia_mat_top := _create_mat(Color(0.32, 0.96, 0.86), 0.92, 0.10, Color(0.35, 1.0, 0.90), 0.40)
	diamagnetic_entries.append({"body": rb, "mat": dia_mat_top})

	var tiers := [
		{"name": "BismuthStepBase", "scale": Vector3(1.00, 0.36, 1.00), "y": -sz.y * 0.30, "mat": dia_mat_base},
		{"name": "BismuthStepMid",  "scale": Vector3(0.72, 0.34, 0.72), "y":  0.00,         "mat": dia_mat_mid},
		{"name": "BismuthStepPeak", "scale": Vector3(0.44, 0.32, 0.44), "y":  sz.y * 0.28,  "mat": dia_mat_top}
	]
	for t in tiers:
		var mi := MeshInstance3D.new()
		mi.name = t["name"]
		var box := BoxMesh.new()
		var sc: Vector3 = t["scale"]
		box.size = Vector3(sz.x * sc.x, sz.y * sc.y, sz.z * sc.z)
		mi.mesh = box
		mi.position = Vector3(0.0, float(t["y"]), 0.0)
		mi.rotation_degrees = Vector3(0.0, 15.0 if t["name"] == "BismuthStepMid" else 0.0, 0.0)
		mi.material_override = t["mat"]
		rb.add_child(mi)


func _build_dipole_lance(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Elongated Anisotropic Ferro-Concentrator Lance (+X easy axis, high emitter reach)
	var ferro_mat := _create_mat(base_col, 0.85, 0.22, Color(0.20, 0.88, 1.0), 0.25)
	ferro_entries.append({"body": rb, "mat": ferro_mat})

	var shaft_mi := MeshInstance3D.new()
	shaft_mi.name = "LanceShaftMesh"
	var cyl := CylinderMesh.new()
	var r := minf(sz.y, sz.z) * 0.36
	cyl.top_radius = r * 0.75
	cyl.bottom_radius = r
	cyl.height = sz.x * 0.78
	shaft_mi.mesh = cyl
	shaft_mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	shaft_mi.material_override = ferro_mat
	rb.add_child(shaft_mi)

	var tip_mi := MeshInstance3D.new()
	tip_mi.name = "LanceFocusTip"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = r * 0.95
	cone.height = sz.x * 0.26
	tip_mi.mesh = cone
	tip_mi.position = Vector3(sz.x * 0.42, 0.0, 0.0)
	tip_mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	tip_mi.material_override = _create_mat(Color(0.20, 0.95, 1.0), 0.70, 0.15, Color(0.15, 0.90, 1.0), 1.15)
	rb.add_child(tip_mi)

	for x_off in [-sz.x * 0.18, sz.x * 0.14]:
		var coil_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r * 0.85
		torus.outer_radius = r * 1.28
		coil_mi.mesh = torus
		coil_mi.position = Vector3(x_off, 0.0, 0.0)
		coil_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		coil_mi.material_override = _create_mat(Color(0.95, 0.55, 0.20), 0.88, 0.20, Color(1.0, 0.50, 0.12), 0.35)
		rb.add_child(coil_mi)


func _build_volatile_canister(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	# 3D Pressurized Cryo-Flux Volatile Canister (E-2 fragile break_force_scale = 0.30)
	var plasma_mat := _create_mat(base_col, 0.35, 0.15, Color(1.0, 0.42, 0.08), 1.35)
	var core_mi := MeshInstance3D.new()
	core_mi.name = "VolatilePlasmaCore"
	var cyl := CylinderMesh.new()
	var r := sz.x * 0.42
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = sz.y * 0.78
	core_mi.mesh = cyl
	core_mi.material_override = plasma_mat
	rb.add_child(core_mi)

	var cap_mat := _create_mat(Color(0.26, 0.30, 0.36), 0.88, 0.24, Color(0.95, 0.35, 0.08), 0.20)
	ferro_entries.append({"body": rb, "mat": cap_mat})
	for y_sign in [-1.0, 1.0]:
		var cap_mi := MeshInstance3D.new()
		var cap_cyl := CylinderMesh.new()
		cap_cyl.top_radius = r * 1.12
		cap_cyl.bottom_radius = r * 1.12
		cap_cyl.height = sz.y * 0.16
		cap_mi.mesh = cap_cyl
		cap_mi.position = Vector3(0.0, y_sign * sz.y * 0.38, 0.0)
		cap_mi.material_override = cap_mat
		rb.add_child(cap_mi)


func spawn_spark_burst(world_pos: Vector3, col: Color, count: int = 16, speed_scale: float = 1.0) -> void:
	bursts_spawned += 1
	if is_headless or particle_pool.is_empty():
		return
	var p := particle_pool[pool_cursor]
	pool_cursor = (pool_cursor + 1) % particle_pool.size()
	p.global_position = world_pos
	p.amount = clampi(count, 6, 32)
	p.color = col
	p.initial_velocity_min = 2.0 * speed_scale
	p.initial_velocity_max = 5.5 * speed_scale
	p.restart()
	p.emitting = true


func update_vfx(core_body: RigidBody3D, field: MagnetoField) -> void:
	if core_body == null or field == null:
		return

	# 1. Follow Core in full 3D (X, Y, Z) across both elevated decks (+Y) and drop-shafts (-Y)
	var aura_y := core_body.global_position.y - 0.475
	field_disc.global_position = Vector3(core_body.global_position.x, aura_y, core_body.global_position.z)
	if core_axis_ring != null:
		core_axis_ring.global_position = core_body.global_position
		core_axis_ring.global_basis = field.global_basis
		if core_north_cap != null and core_south_cap != null:
			var pol_sign := 1.0 if field.polarity >= 0 else -1.0
			core_north_cap.position.y = 0.62 * pol_sign
			core_north_cap.rotation_degrees.x = 0.0 if pol_sign > 0.0 else 180.0
			core_south_cap.position.y = -0.60 * pol_sign

	var mod_m := field.get_modulated_moment()
	var norm_strength := clampf(absf(mod_m) / 100.0, 0.0, 3.0)
	var up_axis := field.global_basis.y.normalized()

	field_shader_mat.set_shader_parameter("field_polarity", float(field.polarity))
	field_shader_mat.set_shader_parameter("field_strength", norm_strength)
	field_shader_mat.set_shader_parameter("field_mode", field.get_mode())
	field_shader_mat.set_shader_parameter("field_enabled", 1.0 if field.field_enabled else 0.0)
	field_shader_mat.set_shader_parameter("dipole_dir_xz", Vector2(up_axis.x, up_axis.z))

	# 2. Update Core avatar sphere checker shader uniforms (Cyan +1 / Crimson -1 / Dark Stealth)
	if core_checker_mat != null:
		core_checker_mat.set_shader_parameter("field_polarity", float(field.polarity))
		core_checker_mat.set_shader_parameter("field_strength", norm_strength)
		core_checker_mat.set_shader_parameter("field_enabled", 1.0 if field.field_enabled else 0.0)
	elif core_mat != null:
		if not field.field_enabled:
			core_mat.albedo_color = Color(0.22, 0.28, 0.36)
			core_mat.emission = Color(0.05, 0.10, 0.15)
			core_mat.emission_energy_multiplier = 0.25
		elif field.polarity >= 0:
			core_mat.albedo_color = Color(0.15, 0.88, 1.0)
			core_mat.emission = Color(0.08, 0.65, 0.95)
			core_mat.emission_energy_multiplier = 0.55 + norm_strength * 0.45
		else:
			core_mat.albedo_color = Color(1.0, 0.20, 0.48)
			core_mat.emission = Color(0.90, 0.10, 0.35)
			core_mat.emission_energy_multiplier = 0.55 + norm_strength * 0.45

	# 3. Update Conductive copper bodies with dynamic Eddy-Current glow (|B|^2 * |v_perp|, E-3)
	for entry in conductive_entries:
		var rb := entry["body"] as RigidBody3D
		var mat := entry["mat"] as StandardMaterial3D
		if rb != null and is_instance_valid(rb) and mat != null:
			var b_vec := field.sample_field_at(rb.global_position)
			var b_mag := b_vec.length()
			var v := rb.linear_velocity
			var v_perp_mag := v.length()
			if b_mag > 1e-6:
				var b_hat := b_vec / b_mag
				v_perp_mag = (v - b_hat * v.dot(b_hat)).length()
			var b_norm := b_mag * 2.5e5
			var eddy_power := clampf(b_norm * b_norm * v_perp_mag * 0.45, 0.0, 3.5)
			max_eddy_glow_recorded = maxf(max_eddy_glow_recorded, eddy_power)
			mat.emission_energy_multiplier = 0.12 + eddy_power

	# 4. Update Ferromagnetic bodies with induced-flux shimmer proportional to |B| (E-3)
	for entry in ferro_entries:
		var rb := entry["body"] as RigidBody3D
		var mat := entry["mat"] as StandardMaterial3D
		if rb != null and is_instance_valid(rb) and mat != null:
			var b_mag := field.sample_field_at(rb.global_position).length()
			var flux_glow := clampf(b_mag * 2.0e5 * 0.35, 0.04, 1.15)
			mat.emission_energy_multiplier = flux_glow

	# 5. Update Diamagnetic bismuth crystals with cryo-frost shimmer when repelled down -grad(B^2)
	for entry in diamagnetic_entries:
		var rb := entry["body"] as RigidBody3D
		var mat := entry["mat"] as StandardMaterial3D
		if rb != null and is_instance_valid(rb) and mat != null:
			var b_mag := field.sample_field_at(rb.global_position).length()
			var frost_glow := clampf(0.30 + b_mag * 2.4e5 * 0.55, 0.30, 1.85)
			mat.emission_energy_multiplier = frost_glow


func clear_dynamic_entries() -> void:
	conductive_entries.clear()
	ferro_entries.clear()
	diamagnetic_entries.clear()


func _create_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission: Color,
	emission_energy: float
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m
