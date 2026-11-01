# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Tactile visual feedback ("Game Juice") for MagnetoCore: Breach & Salvage.
##
## Provides:
## 1. Ground-projected ShaderMaterial magnetic aura visualizing R_latch (0.75 m),
##    R_field (4.0 m), polarity (+1 Cyan / -1 Crimson-Magenta), Pulse/AC modulation,
##    tilted dipole axis lobe projection, and Cold-Core Stealth mode.
## 2. Two-tone North (Red) / South (Blue) composite dipole meshes for PermanentMagnet
##    bodies (R-4 mitigation).
## 3. Dynamic Eddy-Current amber glow on Conductive copper bodies proportional to
##    |B|^2 * |v_perp| via MagnetoField.sample_field_at() (E-3).
## 4. Induced-flux cyan emissive shimmer on Ferro bodies inside R_field.
## 5. Pooled CPUParticles3D spark bursts for latch, break, and breach impacts.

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

var is_headless: bool = false
var field_disc: MeshInstance3D
var field_shader_mat: ShaderMaterial
var core_mat: StandardMaterial3D
var core_axis_ring: MeshInstance3D

# Registered dynamic material entries for E-3 spatial field reactive shaders
var conductive_entries: Array[Dictionary] = []
var ferro_entries: Array[Dictionary] = []

# Pooled CPUParticles3D emitters for zero-stutter impact bursts
var particle_pool: Array[CPUParticles3D] = []
var pool_cursor: int = 0
var bursts_spawned: int = 0
var max_eddy_glow_recorded: float = 0.0


func setup(headless: bool, core_body: RigidBody3D) -> void:
	is_headless = headless

	# 1. Ground-projected magnetic field shader disc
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

	# 2. Core dipole axis indicator ring + dynamic Core material reference
	if core_body != null:
		for child in core_body.get_children():
			if child is MeshInstance3D:
				core_mat = child.material_override as StandardMaterial3D
				break

		core_axis_ring = MeshInstance3D.new()
		core_axis_ring.name = "DipoleAxisRing"
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.58
		cyl.bottom_radius = 0.58
		cyl.height = 0.06
		core_axis_ring.mesh = cyl
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color(0.95, 0.98, 1.0)
		ring_mat.metallic = 0.85
		ring_mat.roughness = 0.15
		ring_mat.emission_enabled = true
		ring_mat.emission = Color(0.25, 0.85, 1.0)
		ring_mat.emission_energy_multiplier = 0.9
		core_axis_ring.material_override = ring_mat
		add_child(core_axis_ring)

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

		var spark_mesh := BoxMesh.new()
		spark_mesh.size = Vector3(0.055, 0.055, 0.055)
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
	aniso: float
) -> void:
	if mat_class == MagnetoBody.MATERIAL_PERMANENT_MAGNET:
		# R-4 Mitigation: Two-Tone North (Crimson Red) + South (Cobalt Blue) split mesh
		# aligned with mom_axis, plus a crisp white equatorial polarity band.
		var axis := mom_axis.normalized()
		if axis.length_squared() < 0.01:
			axis = Vector3.UP

		var half_sz := sz
		var offset_vec := Vector3.ZERO
		var band_sz := sz
		if absf(axis.x) >= absf(axis.y) and absf(axis.x) >= absf(axis.z):
			half_sz.x = sz.x * 0.46
			offset_vec = Vector3(sz.x * 0.27 * signf(axis.x), 0.0, 0.0)
			band_sz = Vector3(sz.x * 0.08, sz.y * 1.02, sz.z * 1.02)
		elif absf(axis.y) >= absf(axis.x) and absf(axis.y) >= absf(axis.z):
			half_sz.y = sz.y * 0.46
			offset_vec = Vector3(0.0, sz.y * 0.27 * signf(axis.y), 0.0)
			band_sz = Vector3(sz.x * 1.02, sz.y * 0.08, sz.z * 1.02)
		else:
			half_sz.z = sz.z * 0.46
			offset_vec = Vector3(0.0, 0.0, sz.z * 0.27 * signf(axis.z))
			band_sz = Vector3(sz.x * 1.02, sz.y * 1.02, sz.z * 0.08)

		# North Pole (+moment_axis): Vivid Crimson Red
		var north_mi := MeshInstance3D.new()
		north_mi.name = "NorthPoleMesh"
		var north_box := BoxMesh.new()
		north_box.size = half_sz
		north_mi.mesh = north_box
		north_mi.position = offset_vec
		north_mi.material_override = _create_mat(
			Color(0.96, 0.16, 0.22), 0.55, 0.28, Color(0.85, 0.10, 0.16), 0.45
		)
		rb.add_child(north_mi)

		# South Pole (-moment_axis): Vivid Cobalt Blue
		var south_mi := MeshInstance3D.new()
		south_mi.name = "SouthPoleMesh"
		var south_box := BoxMesh.new()
		south_box.size = half_sz
		south_mi.mesh = south_box
		south_mi.position = -offset_vec
		south_mi.material_override = _create_mat(
			Color(0.12, 0.42, 0.96), 0.55, 0.28, Color(0.08, 0.30, 0.85), 0.45
		)
		rb.add_child(south_mi)

		# Equatorial Polarity Divider Stripe
		var band_mi := MeshInstance3D.new()
		band_mi.name = "PolarityDividerBand"
		var band_box := BoxMesh.new()
		band_box.size = band_sz
		band_mi.mesh = band_box
		band_mi.material_override = _create_mat(
			Color(0.94, 0.96, 1.0), 0.3, 0.2, Color(0.6, 0.65, 0.75), 0.25
		)
		rb.add_child(band_mi)
		return

	# Standard primary mesh for Ferro, Conductive, and Inert bodies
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

		# Visual longitudinal spine for anisotropic ferromagnetic beams (E-5)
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

	# 1. Follow Core with ground-projected field shader disc and dipole ring
	field_disc.global_position = Vector3(core_body.global_position.x, 0.025, core_body.global_position.z)
	if core_axis_ring != null:
		core_axis_ring.global_position = core_body.global_position
		core_axis_ring.global_basis = field.global_basis

	var mod_m := field.get_modulated_moment()
	var norm_strength := clampf(absf(mod_m) / 100.0, 0.0, 3.0)
	var up_axis := field.global_basis.y.normalized()

	field_shader_mat.set_shader_parameter("field_polarity", float(field.polarity))
	field_shader_mat.set_shader_parameter("field_strength", norm_strength)
	field_shader_mat.set_shader_parameter("field_mode", field.get_mode())
	field_shader_mat.set_shader_parameter("field_enabled", 1.0 if field.field_enabled else 0.0)
	field_shader_mat.set_shader_parameter("dipole_dir_xz", Vector2(up_axis.x, up_axis.z))

	# 2. Update Core avatar sphere emissive color (Cyan +1 / Crimson -1 / Dark Stealth)
	if core_mat != null:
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
			# Scale |B| (in microtesla range, mu0/4pi = 1e-7) and |v_perp| into visible amber eddy emission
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
