# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Active Enemy AI, Hazard Telegraphs & Extraction Loop (Track 1 Step 2).
##
## Manages:
## 1. SecurityTurret AI: flux/proximity target tracking, laser sight telegraph,
##    periodic ferromagnetic kinetic slug firing (intercepted by Core magnetic armor),
##    and breach disablement.
## 2. FerroProximityMine state machine: E-3 sample_field_at() flux sensor, ground danger
##    ring, active-field detonation hazard, and Cold-Core Pairwise Lure disarm.
## 3. ReactorSeed thermal instability gauge, CopperEddyBrake passive eddy-cooling,
##    and AC-Vault-gated Extraction Zone pad.

var turret_body: RigidBody3D
var stealth_mine: RigidBody3D
var stealth_lure: RigidBody3D
var reactor_seed: RigidBody3D
var copper_ring: RigidBody3D

var mine_initial_pos: Vector3 = Vector3.ZERO

# 1. Security Turret AI & Kinetic Slug Pool
var turret_disabled: bool = false
var turret_charge: float = 0.0
var turret_fire_interval: float = 0.95
var turret_laser: MeshInstance3D
var turret_laser_mat: StandardMaterial3D
var turret_beacon_mat: StandardMaterial3D
var slug_pool: Array[RigidBody3D] = []
var slug_cursor: int = 0
var turret_shots_fired: int = 0

# 2. Proximity Mine Telegraph & Disarm State
var mine_disarmed: bool = false
var mine_warning: bool = false
var mine_detonations: int = 0
var mine_trigger_radius: float = 1.42
var mine_stealth_dwell_req: float = 0.40
var _mine_stealth_dwell: float = 0.0
var _mine_blast_cooldown: float = 0.0
var mine_ring: MeshInstance3D
var mine_ring_mat: StandardMaterial3D
var mine_beacon_mat: StandardMaterial3D

# 3. Reactor Seed Thermal Instability & Extraction Pad
var seed_instability: float = 18.0
var seed_peak_instability: float = 18.0
var seed_cooled_total: float = 0.0
var cooling_rate_mult: float = 1.0
var heat_buildup_mult: float = 1.0
var volatile_blasts_triggered: int = 0
var seed_mat: StandardMaterial3D
var extraction_pad: MeshInstance3D
var upper_extraction_pad: MeshInstance3D
var extraction_pad_mat: StandardMaterial3D
var extraction_pos: Vector3 = Vector3(0.0, 0.03, 2.65)
var upper_extraction_pos: Vector3 = Vector3(0.0, 0.85, 5.05)
var extraction_complete: bool = false


func create_slug_pool(parent_scene: Node3D, vfx: Node3D, count: int = 3) -> void:
	# Pre-allocate spherical ferromagnetic kinetic slugs from the reusable .tscn prefab
	# parked outside R_field so MagnetoField registers them deterministically at startup.
	var slug_scene: PackedScene = load("res://scenes/prefabs/hazards/turret_slug.tscn") as PackedScene
	for i in range(count):
		var rb: RigidBody3D = slug_scene.instantiate() as RigidBody3D
		rb.name = "TurretSlug_%d" % i
		rb.position = Vector3(14.0, 0.30, -12.0 + float(i) * 1.2)
		if rb.has_method("initialize_prefab"):
			rb.call("initialize_prefab", vfx)
		rb.linear_damp = 0.25
		rb.angular_damp = 0.40
		rb.visible = false
		parent_scene.add_child(rb)
		slug_pool.append(rb)


func trigger_volatile_blast(
	canister: RigidBody3D,
	candidates: Array[RigidBody3D],
	vfx: Node3D,
	audio: Node
) -> int:
	if canister == null or not is_instance_valid(canister):
		return 0
	if canister.get_meta("volatile_detonated", false):
		return 0
	canister.set_meta("volatile_detonated", true)
	volatile_blasts_triggered += 1

	var origin := canister.global_position
	var radius := 2.6
	var blast_imp := 28.0
	var affected := 0
	for target in candidates:
		if target == null or not is_instance_valid(target) or target == canister:
			continue
		if target.freeze:
			continue
		var delta_pos := target.global_position - origin
		var d := delta_pos.length()
		if d < radius and d > 0.02:
			var falloff := clampf(1.0 - (d / radius), 0.25, 1.0)
			var dir := (delta_pos / d + Vector3(0.0, 0.25, 0.0)).normalized()
			target.apply_central_impulse(dir * blast_imp * falloff)
			affected += 1

	if vfx != null:
		vfx.spawn_spark_burst(origin, Color(1.0, 0.48, 0.10), 32, 2.0)
	if audio != null:
		audio.play_break(26.0)
	return affected


func setup(
	p_turret: RigidBody3D,
	p_mine: RigidBody3D,
	p_lure: RigidBody3D,
	p_seed: RigidBody3D,
	p_copper: RigidBody3D,
	p_mine_init: Vector3
) -> void:
	turret_body = p_turret
	stealth_mine = p_mine
	stealth_lure = p_lure
	reactor_seed = p_seed
	copper_ring = p_copper
	mine_initial_pos = p_mine_init

	# 1. Turret targeting laser sight & top status beacon
	turret_laser = MeshInstance3D.new()
	turret_laser.name = "TurretLaserSight"
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(0.035, 0.035, 1.0)
	turret_laser.mesh = beam_mesh
	turret_laser_mat = _make_emissive_mat(Color(1.0, 0.35, 0.15), Color(1.0, 0.22, 0.10), 1.8)
	turret_laser.material_override = turret_laser_mat
	add_child(turret_laser)

	if turret_body != null:
		var beacon := MeshInstance3D.new()
		beacon.name = "TurretBeacon"
		var sph := SphereMesh.new()
		sph.radius = 0.16
		sph.height = 0.32
		beacon.mesh = sph
		beacon.position = Vector3(0.0, 0.45, 0.0)
		turret_beacon_mat = _make_emissive_mat(Color(1.0, 0.25, 0.10), Color(1.0, 0.20, 0.05), 2.0)
		beacon.material_override = turret_beacon_mat
		turret_body.add_child(beacon)

	# 2. Proximity Mine hazard ring & beacon
	mine_ring = MeshInstance3D.new()
	mine_ring.name = "MineDangerRing"
	var ring_cyl := CylinderMesh.new()
	ring_cyl.top_radius = 1.05
	ring_cyl.bottom_radius = 1.05
	ring_cyl.height = 0.02
	mine_ring.mesh = ring_cyl
	mine_ring_mat = _make_emissive_mat(Color(0.95, 0.18, 0.22, 0.35), Color(0.95, 0.12, 0.18), 0.85, true)
	mine_ring.material_override = mine_ring_mat
	mine_ring.position = Vector3(mine_initial_pos.x, 0.02, mine_initial_pos.z)
	add_child(mine_ring)

	if stealth_mine != null:
		var m_beacon := MeshInstance3D.new()
		m_beacon.name = "MineBeacon"
		var m_sph := SphereMesh.new()
		m_sph.radius = 0.11
		m_sph.height = 0.22
		m_beacon.mesh = m_sph
		m_beacon.position = Vector3(0.0, 0.22, 0.0)
		mine_beacon_mat = _make_emissive_mat(Color(1.0, 0.15, 0.20), Color(1.0, 0.10, 0.15), 2.2)
		m_beacon.material_override = mine_beacon_mat
		stealth_mine.add_child(m_beacon)

	# 3. Reactor Seed material reference & Extraction Zone Pad
	if reactor_seed != null:
		for child in reactor_seed.get_children():
			if child is MeshInstance3D:
				seed_mat = child.material_override as StandardMaterial3D
				break

	extraction_pad = MeshInstance3D.new()
	extraction_pad.name = "ExtractionZonePad"
	var pad_cyl := CylinderMesh.new()
	pad_cyl.top_radius = 1.15
	pad_cyl.bottom_radius = 1.15
	pad_cyl.height = 0.03
	extraction_pad.mesh = pad_cyl
	extraction_pad_mat = _make_emissive_mat(Color(0.95, 0.45, 0.12, 0.42), Color(0.95, 0.38, 0.08), 0.9, true)
	extraction_pad.material_override = extraction_pad_mat
	extraction_pad.position = extraction_pos
	add_child(extraction_pad)

	upper_extraction_pad = MeshInstance3D.new()
	upper_extraction_pad.name = "UpperExtractionZonePad"
	var u_torus := TorusMesh.new()
	u_torus.inner_radius = 0.85
	u_torus.outer_radius = 1.15
	upper_extraction_pad.mesh = u_torus
	upper_extraction_pad.material_override = extraction_pad_mat
	upper_extraction_pad.position = upper_extraction_pos
	add_child(upper_extraction_pad)


func update_hazards(
	delta: float,
	core: RigidBody3D,
	field: MagnetoField,
	vfx: Node3D,
	audio: Node,
	ac_unlocked: bool
) -> void:
	if core == null or field == null:
		return

	_update_turret(delta, core, field, vfx, audio)
	_update_proximity_mine(delta, core, field, vfx, audio)
	_update_seed_and_extraction(delta, core, vfx, audio, ac_unlocked)


func _update_turret(
	delta: float,
	core: RigidBody3D,
	field: MagnetoField,
	vfx: Node3D,
	audio: Node
) -> void:
	if turret_body == null:
		return

	# Check if turret was breached (displaced past x > 2.60 or knocked flat)
	var up_dot := turret_body.global_basis.y.dot(Vector3.UP)
	if not turret_disabled and (turret_body.global_position.x > 2.60 or up_dot < 0.35):
		turret_disabled = true
		turret_laser.visible = false
		if turret_beacon_mat != null:
			turret_beacon_mat.albedo_color = Color(0.25, 0.28, 0.32)
			turret_beacon_mat.emission_energy_multiplier = 0.0

	if turret_disabled:
		return

	var muzzle_pos := turret_body.global_position + Vector3(-0.35, 0.15, 0.0)
	var to_core := core.global_position - muzzle_pos
	var dist := to_core.length()

	# Turret tracks Core when within 6.0 m and senses Core flux via sample_field_at (E-3)
	var b_at_turret := field.sample_field_at(turret_body.global_position).length()
	var can_track := dist < 6.0 and (field.field_enabled or b_at_turret > 1e-8)

	if not can_track or dist < 0.2:
		turret_laser.visible = false
		turret_charge = maxf(0.0, turret_charge - delta * 0.5)
		return

	# Update 3D swivel head & laser sight beam between turret muzzle and Core
	if turret_body.has_node("TurretSwivelHead"):
		var head := turret_body.get_node("TurretSwivelHead") as Node3D
		if head != null:
			head.look_at(core.global_position, Vector3.UP)
	turret_laser.visible = true
	var mid := muzzle_pos + to_core * 0.5
	turret_laser.global_position = mid
	turret_laser.look_at_from_position(mid, core.global_position, Vector3.UP)
	turret_laser.scale = Vector3(1.0, 1.0, dist)

	turret_charge += delta / turret_fire_interval
	var charge_ratio := clampf(turret_charge, 0.0, 1.0)
	if turret_laser_mat != null:
		var beam_col := Color(1.0, 0.65, 0.15).lerp(Color(1.0, 0.10, 0.20), charge_ratio)
		turret_laser_mat.albedo_color = beam_col
		turret_laser_mat.emission = beam_col
		turret_laser_mat.emission_energy_multiplier = 1.2 + charge_ratio * 2.2

	if turret_charge >= 1.0:
		turret_charge = 0.0
		_fire_turret_slug(muzzle_pos, to_core.normalized(), vfx, audio)


func _fire_turret_slug(muzzle_pos: Vector3, aim_dir: Vector3, vfx: Node3D, audio: Node) -> void:
	if slug_pool.is_empty():
		return
	var slug := slug_pool[slug_cursor]
	slug_cursor = (slug_cursor + 1) % slug_pool.size()

	# Only recycle a slug if it isn't currently latched to the Core
	slug.visible = true
	slug.global_position = muzzle_pos + aim_dir * 0.25
	slug.linear_velocity = aim_dir * 4.8
	slug.angular_velocity = Vector3.ZERO
	turret_shots_fired += 1

	if audio != null:
		audio.play_turret_shot()
	if vfx != null:
		vfx.spawn_spark_burst(muzzle_pos, Color(1.0, 0.45, 0.15), 14, 1.2)


func _update_proximity_mine(
	delta: float,
	core: RigidBody3D,
	field: MagnetoField,
	vfx: Node3D,
	audio: Node
) -> void:
	if stealth_mine == null:
		return

	mine_ring.global_position = Vector3(stealth_mine.global_position.x, 0.02, stealth_mine.global_position.z)

	if mine_disarmed:
		return

	if _mine_blast_cooldown > 0.0:
		_mine_blast_cooldown = maxf(0.0, _mine_blast_cooldown - delta)

	var dist_to_core := core.global_position.distance_to(stealth_mine.global_position)
	if not field.field_enabled:
		_mine_stealth_dwell += delta
	else:
		_mine_stealth_dwell = 0.0

	# Check Cold-Core Stealth Pairwise Disarm: sustained Cold-Core Stealth near mine + pairwise pull
	var pulled_to_lure := stealth_mine.global_position.distance_to(mine_initial_pos) > 0.06
	if mine_stealth_dwell_req > 0.0:
		pulled_to_lure = pulled_to_lure and (dist_to_core < 3.6)

	if not field.field_enabled and _mine_stealth_dwell >= mine_stealth_dwell_req and pulled_to_lure:
		mine_disarmed = true
		mine_warning = false
		if mine_ring_mat != null:
			mine_ring_mat.albedo_color = Color(0.15, 0.95, 0.48, 0.32)
			mine_ring_mat.emission = Color(0.10, 0.85, 0.40)
		if mine_beacon_mat != null:
			mine_beacon_mat.albedo_color = Color(0.15, 1.0, 0.45)
			mine_beacon_mat.emission = Color(0.10, 0.90, 0.40)
		if audio != null:
			audio.play_mine_disarmed()
		if vfx != null:
			vfx.spawn_spark_burst(stealth_mine.global_position, Color(0.20, 1.0, 0.55), 18, 1.1)
		return

	# Check active-field proximity warning & detonation (with 0.75s shockwave recharge cooldown)
	var b_at_mine := field.sample_field_at(stealth_mine.global_position).length()
	mine_warning = field.field_enabled and (dist_to_core < 2.2 or b_at_mine > 8e-6)

	if mine_ring_mat != null:
		var pulse_e := 1.6 if mine_warning else 0.75
		mine_ring_mat.emission_energy_multiplier = pulse_e

	if field.field_enabled and dist_to_core < mine_trigger_radius and _mine_blast_cooldown <= 0.0:
		# Detonate magnetic shockwave! Push Core away with cooldown to prevent multi-frame launch
		_mine_blast_cooldown = 0.75
		mine_detonations += 1
		var push_dir := (core.global_position - stealth_mine.global_position).normalized()
		push_dir.y = 0.2
		core.apply_central_impulse(push_dir.normalized() * 75.0)
		if vfx != null:
			vfx.spawn_spark_burst(stealth_mine.global_position, Color(1.0, 0.20, 0.15), 28, 1.8)
		if audio != null:
			audio.play_break(22.0)


func _update_seed_and_extraction(
	delta: float,
	core: RigidBody3D,
	vfx: Node3D,
	audio: Node,
	ac_unlocked: bool
) -> void:
	if reactor_seed == null:
		return

	# 1. Thermal instability rises slowly, but cools rapidly near CopperEddyBrake
	if not extraction_complete:
		var heat_rate := 9.5 * heat_buildup_mult
		var cool_rate := 0.0
		if copper_ring != null:
			var d_copper := reactor_seed.global_position.distance_to(copper_ring.global_position)
			var d_core_copper := core.global_position.distance_to(copper_ring.global_position)
			if minf(d_copper, d_core_copper) < 2.25:
				cool_rate = 26.0 * cooling_rate_mult
				seed_cooled_total += cool_rate * delta

		seed_instability = clampf(seed_instability + (heat_rate - cool_rate) * delta, 5.0, 100.0)
		seed_peak_instability = maxf(seed_peak_instability, seed_instability)

		# Vent thermal spike if instability hits 100%
		if seed_instability >= 99.5:
			seed_instability = 35.0
			if vfx != null:
				vfx.spawn_spark_burst(reactor_seed.global_position, Color(1.0, 0.35, 0.15), 24, 1.5)

	if seed_mat != null:
		var t := clampf(seed_instability / 100.0, 0.0, 1.0)
		var col := Color(0.20, 1.0, 0.52).lerp(Color(1.0, 0.28, 0.15), t)
		seed_mat.albedo_color = col
		seed_mat.emission_enabled = true
		seed_mat.emission = col
		seed_mat.emission_energy_multiplier = 0.45 + t * 1.6

	# 2. Update Extraction Zone Pad (unlocks when ACVaultRotor Objective 3 completes)
	if extraction_pad_mat != null:
		if extraction_complete:
			extraction_pad_mat.albedo_color = Color(0.15, 1.0, 0.85, 0.55)
			extraction_pad_mat.emission = Color(0.15, 1.0, 0.85)
			extraction_pad_mat.emission_energy_multiplier = 1.8
		elif ac_unlocked:
			extraction_pad_mat.albedo_color = Color(0.18, 0.98, 0.48, 0.45)
			extraction_pad_mat.emission = Color(0.12, 0.92, 0.42)
			extraction_pad_mat.emission_energy_multiplier = 1.35
		else:
			extraction_pad_mat.albedo_color = Color(0.95, 0.42, 0.12, 0.38)
			extraction_pad_mat.emission = Color(0.95, 0.35, 0.08)
			extraction_pad_mat.emission_energy_multiplier = 0.85

	if ac_unlocked and not extraction_complete:
		var d_seed := Vector2(reactor_seed.global_position.x - extraction_pos.x, reactor_seed.global_position.z - extraction_pos.z).length()
		var d_core := Vector2(core.global_position.x - extraction_pos.x, core.global_position.z - extraction_pos.z).length()
		var d_upper := core.global_position.distance_to(upper_extraction_pos)
		if minf(minf(d_seed, d_core), d_upper) < 1.65:
			extraction_complete = true
			seed_instability = 0.0
			if audio != null:
				audio.play_extraction_complete()
			if vfx != null:
				vfx.spawn_spark_burst(core.global_position + Vector3(0.0, 0.4, 0.0), Color(0.20, 1.0, 0.65), 30, 1.6)


func _make_emissive_mat(
	albedo: Color,
	emission: Color,
	energy: float,
	transparent: bool = false
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = 0.3
	m.roughness = 0.35
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m
