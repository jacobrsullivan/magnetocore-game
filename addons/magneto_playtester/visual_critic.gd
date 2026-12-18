# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends RefCounted
## Visual Readability, Camera-Occlusion & Keyframe VLM Capture Critic (`addons/magneto_playtester/` — Phase 2).
##
## Audits 3D visual clarity in any `MagnetoForce` scene:
##   1. Camera-to-Core static wall occlusion checks (Jolt 3D raycast).
##   2. Compound-clump occlusion of the `DipoleAxisRing` gimbal indicator (`R-4`).
##   3. Viewport safe-frame margin auditing (`12%..88%` screen-space bounds).
##   4. High-entropy rendered PNG keyframe capture (`reports/keyframes/*.png`) +
##      ground-truth 2D projected bounding & material metadata JSON sidecars.

const GIMBAL_OFFSETS := [
	Vector3(0.58, 0.0, 0.0),
	Vector3(-0.58, 0.0, 0.0),
	Vector3(0.0, 0.58, 0.0),
	Vector3(0.0, 0.0, 0.58)
]

var capture_enabled: bool = false
var auto_triggers_enabled: bool = true
var is_headless: bool = true
var output_dir_res: String = "res://reports/keyframes"

var total_samples: int = 0
var wall_occluded_samples: int = 0
var gimbal_heavily_occluded_samples: int = 0
var off_frame_samples: int = 0

var captured_keyframes: Array[Dictionary] = []
var _triggered_tags: Dictionary = {}


func setup(headless: bool, enable_screenshots: bool, out_dir: String = "res://reports/keyframes") -> void:
	is_headless = headless
	capture_enabled = enable_screenshots and not headless
	output_dir_res = out_dir
	if capture_enabled:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_dir_res))


func audit_tick(
	scene_root: Node3D,
	core: RigidBody3D,
	obs: Dictionary,
	ctrl: Dictionary,
	scene_label: String,
	persona_id: String,
	tick_idx: int
) -> void:
	if scene_root == null or core == null or obs.is_empty():
		return

	var vp := scene_root.get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		cam = _find_camera(scene_root)
	if cam == null:
		return

	# 1. Sample 3D camera line-of-sight & viewport framing every 6 ticks (10 Hz)
	if tick_idx % 6 == 0:
		_sample_camera_readability(cam, core, vp)

	# 2. Check high-entropy gameplay triggers for rendered PNG + VLM JSON keyframe capture
	if capture_enabled and auto_triggers_enabled and tick_idx >= 12:
		_check_keyframe_triggers(vp, cam, core, obs, ctrl, scene_label, persona_id, tick_idx)


func capture_custom_tag(
	tag: String,
	caption: String,
	scene_root: Node3D,
	core: RigidBody3D,
	obs: Dictionary,
	scene_label: String,
	persona_id: String,
	tick_idx: int
) -> bool:
	if not capture_enabled or _triggered_tags.has(tag) or scene_root == null or core == null:
		return false
	var vp := scene_root.get_viewport()
	if vp == null:
		return false
	var cam := vp.get_camera_3d()
	if cam == null:
		cam = _find_camera(scene_root)
	if cam == null:
		return false
	_capture_keyframe(tag, caption, vp, cam, core, obs, scene_label, persona_id, tick_idx)
	return _triggered_tags.has(tag)


func _find_camera(node: Node) -> Camera3D:
	if node is Camera3D:
		return node as Camera3D
	for child in node.get_children():
		var c := _find_camera(child)
		if c != null:
			return c
	return null


func _sample_camera_readability(cam: Camera3D, core: RigidBody3D, vp: Viewport) -> void:
	total_samples += 1
	var cam_pos := cam.global_position
	var core_pos := core.global_position

	# Viewport safe-frame check (10%..90% of screen)
	var vp_size := vp.get_visible_rect().size
	if vp_size.x > 10.0 and vp_size.y > 10.0:
		if cam.is_position_behind(core_pos):
			off_frame_samples += 1
		else:
			var uv := cam.unproject_position(core_pos) / vp_size
			if uv.x < 0.10 or uv.x > 0.90 or uv.y < 0.10 or uv.y > 0.90:
				off_frame_samples += 1

	var world := core.get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var space := world.direct_space_state

	# Ray 1: Static wall occlusion between Camera3D and Core center
	var q_core := PhysicsRayQueryParameters3D.create(cam_pos, core_pos)
	q_core.exclude = [core.get_rid()]
	var hit_core := space.intersect_ray(q_core)
	if not hit_core.is_empty():
		var col_obj: Object = hit_core.get("collider")
		if col_obj is StaticBody3D:
			wall_occluded_samples += 1

	# Rays 2..5: How much of the DipoleAxisRing (r=0.58m) is blocked by latched clump / walls?
	var blocked_gimbal_pts := 0
	for off: Vector3 in GIMBAL_OFFSETS:
		var pt := core_pos + off
		var q_g := PhysicsRayQueryParameters3D.create(cam_pos, pt)
		var hit_g := space.intersect_ray(q_g)
		if not hit_g.is_empty():
			var hit_p: Vector3 = hit_g["position"]
			if hit_p.distance_to(pt) > 0.14:
				blocked_gimbal_pts += 1
	if blocked_gimbal_pts >= 3:
		gimbal_heavily_occluded_samples += 1


func _check_keyframe_triggers(
	vp: Viewport,
	cam: Camera3D,
	core: RigidBody3D,
	obs: Dictionary,
	ctrl: Dictionary,
	scene_label: String,
	persona_id: String,
	tick_idx: int
) -> void:
	var c_obs: Dictionary = obs.get("core", {})
	var latched := int(c_obs.get("latched_count", 0))
	var c_pos: Vector3 = c_obs.get("pos", Vector3.ZERO)
	var mode := int(c_obs.get("mode", 0))
	var pulsed := bool(ctrl.get("trigger_pulse", false))

	if not _triggered_tags.has("kf_01_heavy_clump") and latched >= 7:
		_capture_keyframe("kf_01_heavy_clump", "Heavy Multi-Material Clump (>=7 Latched)", vp, cam, core, obs, scene_label, persona_id, tick_idx)
	elif not _triggered_tags.has("kf_02_polarity_railgun") and pulsed and int(ctrl.get("polarity", 1)) < 0:
		_capture_keyframe("kf_02_polarity_railgun", "Polarity Railgun 3x Pulse Volley", vp, cam, core, obs, scene_label, persona_id, tick_idx)
	elif not _triggered_tags.has("kf_03_vertical_3d_shaft") and scene_label == "MultiRoomFacility" and c_pos.y < -1.1:
		_capture_keyframe("kf_03_vertical_3d_shaft", "3D Vertical Copper Eddy Drop-Shaft & Lower Conduit", vp, cam, core, obs, scene_label, persona_id, tick_idx)
	elif not _triggered_tags.has("kf_04_ac_resonance_vault") and mode == 2:
		_capture_keyframe("kf_04_ac_resonance_vault", "6.0 Hz AC Resonance Lock & Elevated Vault", vp, cam, core, obs, scene_label, persona_id, tick_idx)


func _capture_keyframe(
	tag: String,
	caption: String,
	vp: Viewport,
	cam: Camera3D,
	core: RigidBody3D,
	obs: Dictionary,
	scene_label: String,
	persona_id: String,
	tick_idx: int
) -> void:
	var tex := vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return

	_triggered_tags[tag] = true
	var png_res := "%s/%s.png" % [output_dir_res, tag]
	var json_res := "%s/%s.json" % [output_dir_res, tag]
	var abs_png := ProjectSettings.globalize_path(png_res)
	var abs_json := ProjectSettings.globalize_path(json_res)
	img.save_png(abs_png)

	# Compute quick image luminance & contrast stats (stride-sampled for zero lag)
	var lum_sum := 0.0
	var lum_sq_sum := 0.0
	var bright_px := 0
	var sample_cnt := 0
	var w := img.get_width()
	var h := img.get_height()
	for y in range(0, h, 16):
		for x in range(0, w, 16):
			var px := img.get_pixel(x, y)
			var lum := 0.2126 * px.r + 0.7152 * px.g + 0.0722 * px.b
			lum_sum += lum
			lum_sq_sum += lum * lum
			if lum > 0.45:
				bright_px += 1
			sample_cnt += 1

	var mean_lum := lum_sum / float(maxi(1, sample_cnt))
	var std_lum := sqrt(maxf(0.0, lum_sq_sum / float(maxi(1, sample_cnt)) - mean_lum * mean_lum))

	# Project nearby magnetic objects into 2D screen coordinates for VLM spatial grounding
	var projected_objects: Array[Dictionary] = []
	var mat_histogram := {"0": 0, "1": 0, "2": 0, "3": 0, "4": 0}
	for item in obs.get("nearest_bodies", []):
		var e: Dictionary = item
		var p3: Vector3 = e["pos"]
		var m_key := str(int(e.get("material_class", 0)))
		mat_histogram[m_key] = int(mat_histogram.get(m_key, 0)) + 1
		if not cam.is_position_behind(p3):
			var p2 := cam.unproject_position(p3)
			projected_objects.append({
				"name": e["name"],
				"prefab_id": e["prefab_id"],
				"material_class": int(e["material_class"]),
				"is_latched": bool(e["is_latched"]),
				"screen_xy": [int(round(p2.x)), int(round(p2.y))]
			})

	var c_obs: Dictionary = obs.get("core", {})
	var core_2d := cam.unproject_position(core.global_position)
	var meta := {
		"tag": tag,
		"caption": caption,
		"png_path": png_res,
		"scene": scene_label,
		"persona": persona_id,
		"tick": tick_idx,
		"resolution": [w, h],
		"mean_luminance": snappedf(mean_lum, 0.001),
		"contrast_std": snappedf(std_lum, 0.001),
		"emissive_highlight_ratio": snappedf(float(bright_px) / float(maxi(1, sample_cnt)), 0.001),
		"core_screen_xy": [int(round(core_2d.x)), int(round(core_2d.y))],
		"core_mass_kg": snappedf(float(c_obs.get("mass", 20.0)), 0.1),
		"latched_count": int(c_obs.get("latched_count", 0)),
		"polarity": int(c_obs.get("polarity", 1)),
		"mode": int(c_obs.get("mode", 0)),
		"material_class_counts": mat_histogram,
		"visible_objects": projected_objects
	}

	var jf := FileAccess.open(abs_json, FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(meta, "\t") + "\n")
		jf.close()

	captured_keyframes.append(meta)


func build_summary() -> Dictionary:
	var denom := float(maxi(1, total_samples))
	var wall_occ_pct := (float(wall_occluded_samples) / denom) * 100.0
	var gimbal_occ_pct := (float(gimbal_heavily_occluded_samples) / denom) * 100.0
	var off_frame_pct := (float(off_frame_samples) / denom) * 100.0
	return {
		"samples": total_samples,
		"wall_occlusion_pct": snappedf(wall_occ_pct, 0.01),
		"gimbal_clump_occlusion_pct": snappedf(gimbal_occ_pct, 0.01),
		"off_frame_pct": snappedf(off_frame_pct, 0.01),
		"keyframes_captured": captured_keyframes.size(),
		"keyframes": captured_keyframes,
		"visual_readability_pass": (wall_occ_pct < 8.0 and off_frame_pct < 5.0)
	}
