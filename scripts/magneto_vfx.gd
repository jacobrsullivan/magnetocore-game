# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node3D
## Tactile Industrial Clean-Room Visuals, Shared GPU Shaders & Zero-Physics-Tax VFX
## for MagnetoCore: Breach & Salvage (Desktop Metal Forward+ & Browser WebGL2 gl_compatibility).
##
## Architecture:
## - Phase A: ACES filmic tonemapping, once-baked ProceduralSky IBL cubemap reflections (0 ms/frame),
##   key + shadowless cool-rim directional lighting, right-sized low-poly meshes, and pooled GPU
##   materials driven by 4 global shader uniforms (`magneto_core_pos`, `magneto_dipole_axis`,
##   `magneto_field_params`, `magneto_field_extra`) — eliminating per-body CPU FFI loops for
##   ferromagnetic and diamagnetic bodies.
## - Phase B: Shared triplanar world-space `ARENA_ARCH_SHADER` (anti-aliased 1.0 m / 0.25 m tactical
##   grid, panel seams, fwidth() geometric edge bevels, -Y chasm depth shading, Core contact AO, and
##   true 3D surface-projected R_field = 4.0 m electromagnetic waves), segmented gunmetal blast doors
##   with recessed status strips, radar-sweep mine rings, and 3D holographic waypoint beacons.
## - Phase C: 3D North-to-South dipole meridian flux ribbons, standalone environmental emitter halos,
##   4 pooled GPU shockwave quads (0 CPU particles), 2-triangle billboard plasma sparks, and
##   velocity-aligned kinetic ribbon wakes on high-speed Rail-Darts & Centrifugal Whip plates.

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

# =============================================================================
# 1. Shared Triplanar Industrial Architecture + 3D Surface-Projected Field Shader
# =============================================================================
const ARENA_ARCH_SHADER_CODE := """
shader_type spatial;

global uniform vec3 magneto_core_pos;
global uniform vec3 magneto_dipole_axis;
global uniform vec4 magneto_field_params;
global uniform vec4 magneto_field_extra;

uniform vec3 base_albedo = vec3(0.12, 0.15, 0.21);
uniform vec3 trim_emission = vec3(0.0, 0.0, 0.0);
uniform float base_metallic = 0.28;
uniform float base_roughness = 0.54;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float aa_grid_line(vec2 coord, float scale, float thickness) {
	vec2 p = coord * scale;
	vec2 fw = max(fwidth(p), vec2(0.0005));
	vec2 g = abs(fract(p - 0.5) - 0.5) / fw;
	float d = min(g.x, g.y);
	return 1.0 - smoothstep(0.0, thickness, d);
}

void fragment() {
	vec3 wn = normalize(v_world_nrm);
	vec3 abs_n = abs(wn);
	float is_floor = smoothstep(0.55, 0.78, abs_n.y);

	// 1. Tactical Clean-Room Floor Grid (1.0m major + 0.25m sub-grid + subtle tile checker)
	float g_major = aa_grid_line(v_world_pos.xz, 1.0, 1.35);
	float g_minor = aa_grid_line(v_world_pos.xz, 4.0, 1.05);
	float tile_parity = mod(floor(v_world_pos.x) + floor(v_world_pos.z), 2.0);

	// 2. Vertical Wall Structural Panel Seams (2.0m bays + horizontal dado seam)
	vec2 wall_uv = (abs_n.x > abs_n.z) ? v_world_pos.zy : v_world_pos.xy;
	float w_bay = aa_grid_line(vec2(wall_uv.x * 0.5, wall_uv.y * 0.6667), 1.0, 1.25);

	// 3. Automatic Screen-Space Geometric Edge Bevel Highlight (zero extra geometry!)
	float nrm_edge = clamp(length(fwidth(wn)) * 1.45, 0.0, 1.0);

	// 4. Vertical Chasm & Drop-Shaft Depth Gradient (darkens smoothly below y = -0.6 m)
	float depth_t = clamp((v_world_pos.y + 0.65) / 3.4, 0.0, 1.0);
	float depth_mul = mix(0.46, 1.0, depth_t);

	vec3 floor_col = base_albedo * mix(0.94, 1.06, tile_parity);
	floor_col = mix(floor_col, base_albedo * 1.26 + vec3(0.02, 0.04, 0.07), g_minor * 0.26);
	floor_col = mix(floor_col, base_albedo * 1.55 + vec3(0.04, 0.08, 0.13), g_major * 0.52);

	vec3 wall_col = base_albedo * mix(1.0, 0.72, w_bay * 0.65);
	vec3 surf_col = mix(wall_col, floor_col, is_floor) * depth_mul;
	surf_col += vec3(0.07, 0.11, 0.16) * nrm_edge * depth_mul;

	// 5. Analytical Core Contact Grounding AO Shadow right under the rolling Core
	vec3 rel = v_world_pos - magneto_core_pos;
	float dist_xz = length(rel.xz);
	float dist_3d = length(rel);
	if (rel.y < -0.10 && rel.y > -1.35 && wn.y > 0.5) {
		float contact_ao = smoothstep(0.66, 0.05, dist_xz) * smoothstep(-1.35, -0.35, rel.y);
		surf_col *= mix(1.0, 0.34, contact_ao);
	}

	// 6. True 3D Surface-Projected Electromagnetic Field (conforms to ramps, walls & cliff lips!)
	float pol = magneto_field_params.x;
	float strength = magneto_field_params.y;
	float r_field = max(magneto_field_params.z, 0.5);
	float f_enabled = magneto_field_params.w;
	float r_latch = magneto_field_extra.x;
	float f_mode = magneto_field_extra.y;

	vec3 cyan_n = vec3(0.10, 0.88, 1.00);
	vec3 crim_s = vec3(1.00, 0.18, 0.48);
	vec3 viol_ac = vec3(0.76, 0.34, 1.00);
	vec3 field_col = (pol >= 0.0) ? cyan_n : crim_s;
	if (f_mode > 1.5) {
		field_col = mix(field_col, viol_ac, 0.5 + 0.5 * sin(TIME * 18.0));
	}

	vec3 field_em = vec3(0.0);
	float vert_gate = smoothstep(2.6, 0.35, abs(rel.y));
	if (dist_3d < r_field * 1.08 && vert_gate > 0.01) {
		float outer_ring = smoothstep(0.075, 0.0, abs(dist_3d - r_field));
		float ang = atan(rel.z, rel.x);
		float dash = smoothstep(-0.1, 0.1, sin(ang * 18.0));
		if (f_enabled < 0.5) {
			float st_e = outer_ring * dash * 0.28 * vert_gate;
			field_em = vec3(0.28, 0.52, 0.70) * st_e;
		} else {
			float speed = (f_mode > 0.5 && f_mode < 1.5) ? 8.2 : 3.4;
			float phase = dist_3d * 4.6 + TIME * speed * pol;
			if (f_mode > 1.5) {
				phase = dist_3d * 5.2 + sin(TIME * 12.0) * 3.0;
			}
			float rw = max(0.0, 0.5 + 0.5 * sin(phase));
			float ripples = rw * rw * rw;
			float falloff = clamp(1.0 - (dist_3d / r_field), 0.0, 1.0);

			vec2 tilt_xz = magneto_dipole_axis.xz;
			float tilt_len = length(tilt_xz);
			float lobe = 1.0;
			if (tilt_len > 0.05 && dist_xz > 0.05) {
				float align = abs(dot(normalize(rel.xz), normalize(tilt_xz)));
				lobe = 1.0 + tilt_len * align * 0.95;
			}
			float grid_lit = mix(0.35, 1.0, max(g_major, g_minor * 0.55) * is_floor + w_bay * (1.0 - is_floor));
			float s_vis = clamp(strength, 0.25, 2.6);
			float e_amt = (
				outer_ring * 0.82
				+ ripples * falloff * 0.28 * s_vis * lobe * grid_lit
				+ (falloff * falloff * sqrt(falloff)) * 0.16 * s_vis * grid_lit
			) * vert_gate;
			field_em = field_col * e_amt;
		}
	}

	// Subtle accent trim (calibrated <= 0.65 so large structural surfaces never blow out in WebGL2)
	vec3 accent_em = trim_emission * (0.18 + 0.42 * nrm_edge);

	ALBEDO = surf_col;
	METALLIC = clamp(base_metallic + nrm_edge * 0.18, 0.0, 0.92);
	ROUGHNESS = clamp(mix(base_roughness, base_roughness * 0.78, tile_parity * is_floor) - g_major * 0.08, 0.14, 0.92);
	EMISSION = field_em + accent_em;
}
"""

# =============================================================================
# 2. Near-Core Tactical Capture Horizon Reticle (`R_latch = 0.75 m` + Tilt Vector)
# =============================================================================
const FIELD_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform float r_latch = 0.75;
uniform float r_field = 4.0;
uniform float disc_half_size = 1.65;
uniform float field_polarity = 1.0;
uniform float field_strength = 1.0;
uniform int field_mode = 0;
uniform float field_enabled = 1.0;
uniform vec2 dipole_dir_xz = vec2(0.0, 0.0);

void fragment() {
	vec2 local_xz = (UV - vec2(0.5)) * (disc_half_size * 2.0);
	float r = length(local_xz);
	if (r > 1.55 || r < 0.34) {
		discard;
	}

	vec3 cyan_north = vec3(0.12, 0.90, 1.00);
	vec3 crimson_south = vec3(1.00, 0.20, 0.50);
	vec3 ac_violet = vec3(0.78, 0.36, 1.00);
	vec3 base_col = (field_polarity >= 0.0) ? cyan_north : crimson_south;
	if (field_mode == 2) {
		base_col = mix(base_col, ac_violet, 0.5 + 0.5 * sin(TIME * 18.0));
	}

	float latch_ring = smoothstep(0.038, 0.0, abs(r - r_latch));
	float inner_halo = smoothstep(0.025, 0.0, abs(r - 0.56));
	float ang = atan(local_xz.y, local_xz.x);
	float ticks = smoothstep(0.82, 0.96, cos(ang * 12.0)) * smoothstep(0.11, 0.0, abs(r - (r_latch + 0.09)));

	// Directional tilt chevron when player tilts [Arrow Keys]
	float tilt_len = length(dipole_dir_xz);
	float tilt_arc = 0.0;
	if (tilt_len > 0.06 && r > 0.60) {
		float dir_align = dot(normalize(local_xz), normalize(dipole_dir_xz));
		tilt_arc = smoothstep(0.72, 0.98, dir_align) * smoothstep(0.055, 0.0, abs(r - 1.18)) * clamp(tilt_len * 1.4, 0.0, 1.0);
	}

	if (field_enabled < 0.5) {
		float dash = step(0.0, sin(ang * 16.0));
		ALBEDO = vec3(0.35, 0.58, 0.76);
		ALPHA = clamp((latch_ring * dash * 0.42 + inner_halo * 0.22), 0.0, 0.50);
	} else {
		float s_vis = clamp(field_strength, 0.25, 2.4);
		float alpha = latch_ring * 0.88 + ticks * 0.55 + inner_halo * 0.45 + tilt_arc * 0.95;
		ALBEDO = base_col * (0.85 + 0.30 * s_vis);
		ALPHA = clamp(alpha, 0.0, 0.90);
	}
}
"""

# =============================================================================
# 3. Upgraded Hero Core Avatar 8x4 Spherical Checker + Brushed Carbon-Titanium Shader
# =============================================================================
const CORE_CHECKER_SHADER_CODE := """
shader_type spatial;

uniform float field_polarity = 1.0;
uniform float field_strength = 1.0;
uniform float field_enabled = 1.0;
uniform int field_mode = 0;

varying vec3 v_local_nrm;

void vertex() {
	v_local_nrm = normalize(VERTEX);
}

void fragment() {
	vec3 n = normalize(v_local_nrm);
	float lon = atan(n.z, n.x);
	float lat = asin(clamp(n.y, -1.0, 1.0));

	float u_cell = floor((lon / 3.14159265 + 1.0) * 4.0);
	float v_cell = floor((lat / 1.57079632 + 1.0) * 2.0);
	float checker = mod(u_cell + v_cell, 2.0);

	// Subtle recessed bevel line along checker borders
	float u_frac = abs(fract((lon / 3.14159265 + 1.0) * 4.0) - 0.5);
	float v_frac = abs(fract((lat / 1.57079632 + 1.0) * 2.0) - 0.5);
	float tile_groove = smoothstep(0.45, 0.495, max(u_frac, v_frac));

	float equator_band = smoothstep(0.062, 0.022, abs(n.y));
	float meridian_band = smoothstep(0.048, 0.016, abs(n.x)) * step(0.0, n.z);

	// Brushed micro-ring sheen on dark carbon-titanium tiles
	float brush = 0.5 + 0.5 * sin(lat * 96.0);
	vec3 dark_tile = vec3(0.06, 0.085, 0.135) * mix(0.92, 1.10, brush);
	vec3 bright_north = vec3(0.12, 0.86, 1.00);
	vec3 bright_south = vec3(1.00, 0.22, 0.48);
	vec3 bright_ac = vec3(0.76, 0.34, 1.00);
	vec3 bright_stealth = vec3(0.34, 0.42, 0.52);

	vec3 active_col = (field_polarity >= 0.0) ? bright_north : bright_south;
	if (field_mode == 2) {
		active_col = mix(active_col, bright_ac, 0.5 + 0.5 * sin(TIME * 18.0));
	}
	vec3 bright_tile = (field_enabled < 0.5) ? bright_stealth : active_col;

	vec3 col = mix(dark_tile, bright_tile, checker);
	col *= (1.0 - tile_groove * 0.38);
	vec3 seam_col = (field_enabled < 0.5) ? vec3(0.58, 0.66, 0.76) : vec3(1.00, 0.90, 0.42);
	float seam_mask = clamp(equator_band * 0.88 + meridian_band * 0.78, 0.0, 1.0);
	col = mix(col, seam_col, seam_mask);

	float fresnel = pow(max(0.0001, 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)), 2.6);
	ALBEDO = col;
	METALLIC = mix(0.88, 0.35, checker);
	ROUGHNESS = mix(0.24, 0.14, checker);
	float em_scale = (field_enabled < 0.5) ? 0.12 : (0.42 + clamp(field_strength, 0.0, 2.4) * 0.32);
	EMISSION = (col * checker * 0.52 + seam_col * seam_mask * 0.48 + bright_tile * fresnel * 0.95) * em_scale;
}
"""

# =============================================================================
# 4. Unified GPU Reactive Ferromagnetic & Iridescent Bismuth Shader (0 CPU FFI!)
# =============================================================================
const REACTIVE_BODY_SHADER_CODE := """
shader_type spatial;

global uniform vec3 magneto_core_pos;
global uniform vec4 magneto_field_params;
global uniform vec4 magneto_field_extra;

uniform int is_bismuth = 0;
uniform vec3 base_albedo = vec3(0.46, 0.54, 0.64);
uniform vec3 base_accent = vec3(0.15, 0.78, 1.00);
uniform float base_accent_energy = 0.06;
uniform float metallic_val = 0.84;
uniform float roughness_val = 0.25;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float dist = length(v_world_pos - magneto_core_pos);
	float r_field = max(magneto_field_params.z, 0.5);
	float f_enabled = magneto_field_params.w;

	if (is_bismuth == 1) {
		float phase = (1.0 - ndv) * 6.2831853 + v_world_pos.y * 4.5;
		vec3 irid = vec3(
			0.32 + 0.30 * cos(phase + 0.0),
			0.68 + 0.28 * cos(phase + 2.094),
			0.88 + 0.12 * cos(phase + 4.188)
		);
		float prox = clamp(1.0 - dist / r_field, 0.0, 1.0) * f_enabled;
		float fres = pow(max(0.0001, 1.0 - ndv), 2.2);

		ALBEDO = irid * 0.78;
		METALLIC = 0.92;
		ROUGHNESS = 0.13;
		EMISSION = irid * (0.26 + fres * 0.45 + prox * prox * 0.95);
	} else {
		float edge = clamp(length(fwidth(normalize(v_world_nrm))) * 1.25, 0.0, 1.0);
		float fresnel = pow(max(0.0001, 1.0 - ndv), 2.8);
		float pol = magneto_field_params.x;
		float strength = magneto_field_params.y;
		float r_latch = magneto_field_extra.x;

		vec3 pol_col = (pol >= 0.0) ? vec3(0.14, 0.88, 1.00) : vec3(1.00, 0.22, 0.50);
		float prox = clamp(1.0 - dist / r_field, 0.0, 1.0);
		float latched_boost = smoothstep(r_latch + 0.55, r_latch - 0.05, dist);
		float induced = f_enabled * clamp(strength, 0.0, 2.4) * (prox * prox * 0.65 + latched_boost * 0.75);

		ALBEDO = base_albedo + vec3(0.08, 0.11, 0.15) * edge;
		METALLIC = metallic_val;
		ROUGHNESS = clamp(roughness_val - edge * 0.06, 0.12, 0.85);
		EMISSION = base_accent * base_accent_energy + pol_col * induced * (0.22 + fresnel * 0.95 + edge * 0.45);
	}
}
"""

# =============================================================================
# 5. Radar-Sweep Mine Sensor & Holographic Goal Pad Shader (Phase B)
# =============================================================================
const SENSOR_RING_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;

global uniform vec4 magneto_field_params;

uniform vec3 ring_color = vec3(0.20, 0.92, 0.72);
uniform float is_mine_sensor = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);

	if (is_mine_sensor > 0.5) {
		float f_on = magneto_field_params.w;
		vec3 live_col = vec3(1.00, 0.20, 0.16);
		vec3 safe_col = vec3(0.24, 0.72, 0.92);
		vec3 col = mix(safe_col, live_col, f_on);

		float outer = smoothstep(0.045, 0.0, abs(r - 0.95));
		float mid_r = smoothstep(0.025, 0.0, abs(r - 0.62)) * step(0.0, sin(ang * 12.0));
		float inner = smoothstep(0.030, 0.0, abs(r - 0.28));
		float sweep_ang = mod(ang - TIME * (1.2 + 2.6 * f_on), 6.2831853);
		float sweep = smoothstep(1.35, 0.0, sweep_ang) * (1.0 - smoothstep(0.94, 0.98, r)) * mix(0.18, 0.52, f_on);
		float dash = mix(step(0.0, sin(ang * 16.0)), 1.0, f_on);

		float alpha = outer * dash * mix(0.45, 0.88, f_on) + mid_r * 0.40 + inner * 0.48 + sweep * 0.36;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.88);
	} else {
		float outer = smoothstep(0.065, 0.0, abs(r - 0.93));
		float inner = smoothstep(0.040, 0.0, abs(r - 0.72));
		float ticks = smoothstep(0.75, 0.96, cos(ang * 8.0 + TIME * 1.6)) * smoothstep(0.08, 0.0, abs(r - 0.83));
		float pulse = smoothstep(0.07, 0.0, abs(r - (0.92 - fract(TIME * 0.65) * 0.58))) * 0.35;
		float core_fill = smoothstep(0.95, 0.15, r) * 0.10;
		ALBEDO = ring_color * 1.12;
		ALPHA = clamp(outer * 0.85 + inner * 0.55 + ticks * 0.65 + pulse + core_fill, 0.0, 0.88);
	}
}
"""

# =============================================================================
# 6. 3D Dipole Meridian Flux Ribbon & GPU Shockwave / Plasma Spark Shaders (Phase C)
# =============================================================================
const DIPOLE_FLUX_RIBBON_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

global uniform vec4 magneto_field_params;
global uniform vec4 magneto_field_extra;

uniform float phase_offset = 0.0;

varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	float pol = magneto_field_params.x;
	float strength = magneto_field_params.y;
	float f_on = magneto_field_params.w;
	float f_mode = magneto_field_extra.y;

	vec3 cyan_n = vec3(0.14, 0.90, 1.00);
	vec3 crim_s = vec3(1.00, 0.20, 0.52);
	vec3 viol_ac = vec3(0.78, 0.38, 1.00);
	vec3 col = (pol >= 0.0) ? cyan_n : crim_s;
	if (f_mode > 1.5) {
		col = mix(col, viol_ac, 0.5 + 0.5 * sin(TIME * 18.0));
	}

	float ang = atan(v_local_pos.y, v_local_pos.x);
	if (f_on < 0.5) {
		float stealth_dash = smoothstep(0.65, 0.92, sin(ang * 10.0 + phase_offset));
		ALBEDO = vec3(0.32, 0.55, 0.74);
		ALPHA = stealth_dash * 0.16;
	} else {
		float spd = (f_mode > 0.5 && f_mode < 1.5) ? 10.5 : 4.8;
		float wave = max(0.0, 0.5 + 0.5 * sin(ang * 4.0 - TIME * spd * pol + phase_offset));
		float packet = wave * wave * wave;
		float s_vis = clamp(strength, 0.3, 2.5);
		ALBEDO = col * (0.95 + 0.45 * s_vis);
		ALPHA = clamp((0.10 + packet * 0.56) * min(1.3, s_vis), 0.0, 0.78);
	}
}
"""

const SHOCKWAVE_RING_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec3 wave_color = vec3(0.20, 0.92, 1.00);
uniform float progress = 1.0;

void fragment() {
	if (progress >= 0.999) {
		discard;
	}
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float inv_p = clamp(1.0 - progress, 0.0, 1.0);
	float target_r = mix(0.12, 0.96, 1.0 - inv_p * inv_p);
	float width = mix(0.14, 0.035, progress);
	float ring = smoothstep(width, 0.0, abs(r - target_r));
	float fade = inv_p * sqrt(inv_p);
	ALBEDO = mix(wave_color, vec3(1.0), ring * 0.45 * fade);
	ALPHA = clamp(ring * fade * 0.92, 0.0, 0.95);
}
"""

const SPARK_BILLBOARD_SHADER_CODE := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
}

void fragment() {
	float d = length((UV - vec2(0.5)) * 2.0);
	if (d > 1.0) {
		discard;
	}
	float inv_d = clamp(1.0 - d, 0.0, 1.0);
	float glow = inv_d * inv_d;
	float hot_core = smoothstep(0.38, 0.0, d);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), hot_core * 0.65);
	ALPHA = glow * COLOR.a;
}
"""

var is_headless: bool = false
var quality_tier: int = 2 # 2 = High (Desktop), 1 = Balanced (Web/Mobile), toggled live via [F9]

var field_disc: MeshInstance3D
var field_shader_mat: ShaderMaterial
var core_mat: StandardMaterial3D
var core_checker_mat: ShaderMaterial
var core_checker_applied: bool = false
var core_axis_ring: MeshInstance3D
var core_north_cap: MeshInstance3D
var core_south_cap: MeshInstance3D
var flux_meridians: Array[MeshInstance3D] = []

# Process-wide static Shader cache (compiled lazily on first mesh assignment & reused at 0 ms across level switches!)
static var _s_arena_shader: Shader
static var _s_reactive_body_shader: Shader
static var _s_sensor_shader: Shader
static var _s_flux_ribbon_shader: Shader
static var _s_shockwave_shader: Shader
static var _s_field_shader: Shader
static var _s_core_checker_shader: Shader
static var _s_spark_shader: Shader

var _arena_mat_pool: Dictionary = {}
var _pbr_mat_pool: Dictionary = {}
var _ferro_mat_pool: Dictionary = {}
var _bismuth_shared_mat: ShaderMaterial

# Dynamic tracking (Conductive copper coils + high-speed projectile trails)
var conductive_entries: Array[Dictionary] = []
var ferro_entries: Array[Dictionary] = []
var diamagnetic_entries: Array[Dictionary] = []
var projectile_candidates: Array[RigidBody3D] = []
var distinct_3d_shapes_built: int = 0

# Pooled 2-triangle billboard spark bursts + 4 zero-CPU GPU shockwave quads + 6 velocity trails
var particle_pool: Array[CPUParticles3D] = []
var pool_cursor: int = 0
var shockwave_pool: Array[Dictionary] = []
var shockwave_cursor: int = 0
var trail_pool: Array[MeshInstance3D] = []
var bursts_spawned: int = 0
var max_eddy_glow_recorded: float = 0.0

var _prev_polarity: int = 1
var _prev_mode: int = 0


static func configure_tactical_environment(host: Node3D, headless: bool) -> Dictionary:
	## Configures ACES filmic tonemapping, once-baked ProceduralSky IBL specular cubemap
	## (0.00 ms runtime cost), dark clean-room slate backdrop, shadowed key sun, and
	## shadowless cool architectural rim light across both Metal Forward+ and WebGL2.
	var env := Environment.new()

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.04, 0.075, 0.145)
	sky_mat.sky_horizon_color = Color(0.13, 0.24, 0.38)
	sky_mat.sky_curve = 0.11
	sky_mat.ground_bottom_color = Color(0.015, 0.024, 0.042)
	sky_mat.ground_horizon_color = Color(0.08, 0.15, 0.24)
	sky_mat.ground_curve = 0.06
	sky_mat.sun_angle_max = 24.0
	sky_mat.sun_curve = 0.09

	var sky := Sky.new()
	sky.sky_material = sky_mat
	var is_web := OS.has_feature("web")
	sky.process_mode = Sky.PROCESS_MODE_REALTIME if is_web else Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if is_web else Sky.RADIANCE_SIZE_128

	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.032, 0.048, 0.082)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.76
	env.ambient_light_color = Color(0.16, 0.24, 0.36)
	env.ambient_light_energy = 0.48
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.6

	env.glow_enabled = not headless
	env.glow_intensity = 0.58
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 0.96

	var we := WorldEnvironment.new()
	we.name = "TacticalWorldEnvironment"
	we.environment = env
	host.add_child(we)

	var key_sun := DirectionalLight3D.new()
	key_sun.name = "KeyDirectionalLight"
	key_sun.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	key_sun.light_color = Color(0.98, 0.96, 0.93)
	key_sun.light_energy = 1.50
	key_sun.shadow_enabled = not headless
	key_sun.directional_shadow_max_distance = 62.0
	key_sun.shadow_blur = 1.20
	host.add_child(key_sun)

	var rim_fill := DirectionalLight3D.new()
	rim_fill.name = "CoolRimFillLight"
	rim_fill.rotation_degrees = Vector3(-32.0, -146.0, 0.0)
	rim_fill.light_color = Color(0.42, 0.70, 0.98)
	rim_fill.light_energy = 0.44
	rim_fill.shadow_enabled = false
	host.add_child(rim_fill)

	return {"world_env": we, "key_light": key_sun, "rim_light": rim_fill}


static func _get_arena_shader() -> Shader:
	if _s_arena_shader == null:
		_s_arena_shader = Shader.new()
		_s_arena_shader.code = ARENA_ARCH_SHADER_CODE
	return _s_arena_shader


static func _get_reactive_body_shader() -> Shader:
	if _s_reactive_body_shader == null:
		_s_reactive_body_shader = Shader.new()
		_s_reactive_body_shader.code = REACTIVE_BODY_SHADER_CODE
	return _s_reactive_body_shader


static func _get_sensor_shader() -> Shader:
	if _s_sensor_shader == null:
		_s_sensor_shader = Shader.new()
		_s_sensor_shader.code = SENSOR_RING_SHADER_CODE
	return _s_sensor_shader


static func _get_flux_ribbon_shader() -> Shader:
	if _s_flux_ribbon_shader == null:
		_s_flux_ribbon_shader = Shader.new()
		_s_flux_ribbon_shader.code = DIPOLE_FLUX_RIBBON_SHADER_CODE
	return _s_flux_ribbon_shader


static func _get_shockwave_shader() -> Shader:
	if _s_shockwave_shader == null:
		_s_shockwave_shader = Shader.new()
		_s_shockwave_shader.code = SHOCKWAVE_RING_SHADER_CODE
	return _s_shockwave_shader


static func _get_field_shader() -> Shader:
	if _s_field_shader == null:
		_s_field_shader = Shader.new()
		_s_field_shader.code = FIELD_SHADER_CODE
	return _s_field_shader


static func _get_core_checker_shader() -> Shader:
	if _s_core_checker_shader == null:
		_s_core_checker_shader = Shader.new()
		_s_core_checker_shader.code = CORE_CHECKER_SHADER_CODE
	return _s_core_checker_shader


static func _get_spark_shader() -> Shader:
	if _s_spark_shader == null:
		_s_spark_shader = Shader.new()
		_s_spark_shader.code = SPARK_BILLBOARD_SHADER_CODE
	return _s_spark_shader


func setup(headless: bool, core_body: RigidBody3D) -> void:
	is_headless = headless
	quality_tier = 1 if (OS.has_feature("web") or OS.has_feature("mobile")) else 2

	# 1. Near-Core Tactical Capture Horizon Reticle (R_latch = 0.75 m + Tilt Arc)
	field_disc = MeshInstance3D.new()
	field_disc.name = "GroundFieldAura"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.3, 3.3)
	field_disc.mesh = plane

	field_shader_mat = ShaderMaterial.new()
	field_shader_mat.shader = _get_field_shader()
	field_disc.material_override = field_shader_mat
	field_disc.position = Vector3(0.0, 0.028, 0.0)
	add_child(field_disc)

	# 2. Core 3D spherical checker-pattern shader + chrome gimbal ring + 3D dipole flux ribbons
	if core_body != null:
		for child in core_body.get_children():
			if child is MeshInstance3D:
				var mi := child as MeshInstance3D
				if mi.mesh is SphereMesh:
					var sph := mi.mesh as SphereMesh
					sph.radial_segments = 40
					sph.rings = 20
				core_checker_mat = ShaderMaterial.new()
				core_checker_mat.shader = _get_core_checker_shader()
				mi.material_override = core_checker_mat
				core_checker_applied = true
				break

		core_axis_ring = MeshInstance3D.new()
		core_axis_ring.name = "DipoleAxisRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.535
		torus.outer_radius = 0.595
		torus.rings = 32
		torus.ring_segments = 12
		core_axis_ring.mesh = torus
		core_axis_ring.material_override = _get_pooled_pbr_mat(
			Color(0.88, 0.94, 1.0), 0.92, 0.14, Color(0.20, 0.82, 1.0), 0.55
		)
		add_child(core_axis_ring)

		core_north_cap = MeshInstance3D.new()
		core_north_cap.name = "CoreNorthBeacon"
		var n_cone := CylinderMesh.new()
		n_cone.top_radius = 0.018
		n_cone.bottom_radius = 0.13
		n_cone.height = 0.21
		n_cone.radial_segments = 16
		n_cone.rings = 1
		core_north_cap.mesh = n_cone
		core_north_cap.position = Vector3(0.0, 0.62, 0.0)
		core_north_cap.material_override = _get_pooled_pbr_mat(
			Color(1.0, 0.18, 0.28), 0.65, 0.20, Color(1.0, 0.15, 0.25), 1.05
		)
		core_axis_ring.add_child(core_north_cap)

		core_south_cap = MeshInstance3D.new()
		core_south_cap.name = "CoreSouthBeacon"
		var s_cyl := CylinderMesh.new()
		s_cyl.top_radius = 0.11
		s_cyl.bottom_radius = 0.055
		s_cyl.height = 0.17
		s_cyl.radial_segments = 16
		s_cyl.rings = 1
		core_south_cap.mesh = s_cyl
		core_south_cap.position = Vector3(0.0, -0.60, 0.0)
		core_south_cap.material_override = _get_pooled_pbr_mat(
			Color(0.14, 0.48, 1.0), 0.65, 0.20, Color(0.10, 0.40, 0.95), 1.05
		)
		core_axis_ring.add_child(core_south_cap)

		# 3D Crossed North-to-South Dipole Meridian Flux Ribbons (Phase C)
		flux_meridians.clear()
		var meridian_mesh := TorusMesh.new()
		meridian_mesh.inner_radius = 0.74
		meridian_mesh.outer_radius = 0.775
		meridian_mesh.rings = 32
		meridian_mesh.ring_segments = 8
		for idx in range(2):
			var mer := MeshInstance3D.new()
			mer.name = "DipoleFluxMeridian_%d" % idx
			mer.mesh = meridian_mesh
			mer.rotation_degrees = Vector3(90.0, float(idx) * 90.0, 0.0)
			var fmat := ShaderMaterial.new()
			fmat.shader = _get_flux_ribbon_shader()
			fmat.set_shader_parameter("phase_offset", float(idx) * 1.5708)
			mer.material_override = fmat
			core_axis_ring.add_child(mer)
			flux_meridians.append(mer)

	# 3. Pooled 2-Triangle Billboard Plasma Spark Emitters (cuts 589k tris -> 288 tris!)
	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.13, 0.13)
	var spark_smat := ShaderMaterial.new()
	spark_smat.shader = _get_spark_shader()
	spark_quad.material = spark_smat

	for i in range(6):
		var p := CPUParticles3D.new()
		p.name = "SparkBurst_%d" % i
		p.emitting = false
		p.one_shot = true
		p.amount = 16
		p.lifetime = 0.30
		p.explosiveness = 0.95
		p.direction = Vector3.UP
		p.spread = 128.0
		p.gravity = Vector3(0.0, -9.8, 0.0)
		p.initial_velocity_min = 2.4
		p.initial_velocity_max = 6.2
		p.mesh = spark_quad
		add_child(p)
		particle_pool.append(p)

	# 4. Pooled Zero-CPU GPU Shockwave Quads (4 reusable radial wave planes)
	var wave_plane := PlaneMesh.new()
	wave_plane.size = Vector2(1.0, 1.0)
	for i in range(4):
		var wmi := MeshInstance3D.new()
		wmi.name = "ShockwaveQuad_%d" % i
		wmi.mesh = wave_plane
		wmi.visible = false
		var wmat := ShaderMaterial.new()
		wmat.shader = _get_shockwave_shader()
		wmat.set_shader_parameter("progress", 1.0)
		wmi.material_override = wmat
		add_child(wmi)
		shockwave_pool.append({"mesh": wmi, "mat": wmat, "t": 1.0, "dur": 0.42, "max_scale": 6.5})

	# 5. Pooled High-Velocity Kinetic Wake Streaks (for launched Rail-Darts & flung Whip plates)
	var trail_box := BoxMesh.new()
	trail_box.size = Vector3(0.11, 0.04, 1.0)
	var trail_mat := StandardMaterial3D.new()
	trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	trail_mat.albedo_color = Color(0.32, 0.90, 1.0, 0.58)
	for i in range(6):
		var tmi := MeshInstance3D.new()
		tmi.name = "KineticWake_%d" % i
		tmi.mesh = trail_box
		tmi.material_override = trail_mat
		tmi.visible = false
		add_child(tmi)
		trail_pool.append(tmi)


func cycle_quality_tier() -> String:
	quality_tier = 1 if quality_tier == 2 else 2
	var show_extra := (quality_tier >= 2)
	for mer in flux_meridians:
		if mer != null:
			mer.visible = show_extra
	return "HIGH (Desktop Fidelity)" if quality_tier >= 2 else "BALANCED (Low-Compute Web/Mobile)"


func get_arena_material(albedo: Color, emission: Color = Color.BLACK, metallic: float = 0.28, roughness: float = 0.54) -> ShaderMaterial:
	var key := "%d_%d_%d__%d_%d_%d__%d_%d" % [
		int(round(albedo.r * 40.0)), int(round(albedo.g * 40.0)), int(round(albedo.b * 40.0)),
		int(round(emission.r * 25.0)), int(round(emission.g * 25.0)), int(round(emission.b * 25.0)),
		int(round(metallic * 20.0)), int(round(roughness * 20.0))
	]
	if _arena_mat_pool.has(key):
		return _arena_mat_pool[key] as ShaderMaterial
	var sm := ShaderMaterial.new()
	sm.shader = _get_arena_shader()
	sm.set_shader_parameter("base_albedo", Vector3(albedo.r, albedo.g, albedo.b))
	sm.set_shader_parameter("trim_emission", Vector3(emission.r, emission.g, emission.b))
	sm.set_shader_parameter("base_metallic", metallic)
	sm.set_shader_parameter("base_roughness", roughness)
	_arena_mat_pool[key] = sm
	return sm


func _get_pooled_pbr_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission: Color,
	emission_energy: float
) -> StandardMaterial3D:
	var key := "%d_%d_%d_%d_%d_%d_%d_%d_%d" % [
		int(round(albedo.r * 40.0)), int(round(albedo.g * 40.0)), int(round(albedo.b * 40.0)),
		int(round(metallic * 20.0)), int(round(roughness * 20.0)),
		int(round(emission.r * 20.0)), int(round(emission.g * 20.0)), int(round(emission.b * 20.0)),
		int(round(emission_energy * 20.0))
	]
	if _pbr_mat_pool.has(key):
		return _pbr_mat_pool[key] as StandardMaterial3D
	var m := _create_mat(albedo, metallic, roughness, emission, emission_energy)
	_pbr_mat_pool[key] = m
	return m


func _get_pooled_ferro_mat(
	base_col: Color,
	accent_col: Color = Color(0.15, 0.78, 1.0),
	accent_energy: float = 0.06,
	metallic: float = 0.84,
	roughness: float = 0.25
) -> ShaderMaterial:
	var key := "%d_%d_%d_%d_%d_%d_%d" % [
		int(round(base_col.r * 30.0)), int(round(base_col.g * 30.0)), int(round(base_col.b * 30.0)),
		int(round(accent_col.r * 20.0)), int(round(accent_col.g * 20.0)), int(round(accent_col.b * 20.0)),
		int(round(accent_energy * 25.0))
	]
	if _ferro_mat_pool.has(key):
		return _ferro_mat_pool[key] as ShaderMaterial
	var sm := ShaderMaterial.new()
	sm.shader = _get_reactive_body_shader()
	sm.set_shader_parameter("is_bismuth", 0)
	sm.set_shader_parameter("base_albedo", Vector3(base_col.r, base_col.g, base_col.b))
	sm.set_shader_parameter("base_accent", Vector3(accent_col.r, accent_col.g, accent_col.b))
	sm.set_shader_parameter("base_accent_energy", accent_energy)
	sm.set_shader_parameter("metallic_val", metallic)
	sm.set_shader_parameter("roughness_val", roughness)
	_ferro_mat_pool[key] = sm
	return sm


func _get_bismuth_mat() -> ShaderMaterial:
	if _bismuth_shared_mat == null:
		_bismuth_shared_mat = ShaderMaterial.new()
		_bismuth_shared_mat.shader = _get_reactive_body_shader()
		_bismuth_shared_mat.set_shader_parameter("is_bismuth", 1)
	return _bismuth_shared_mat


func decorate_blast_door(sb: StaticBody3D, width_x: float, height_y: float, accent_col: Color) -> MeshInstance3D:
	## Replaces a monolithic glowing door box with a dark gunmetal segmented industrial
	## blast shutter + recessed glowing status light strip (zero collision change!).
	for c in sb.get_children():
		if c is MeshInstance3D:
			sb.remove_child(c)
			c.free()

	var shutter_mat := _get_pooled_pbr_mat(Color(0.11, 0.14, 0.20), 0.82, 0.30, Color.BLACK, 0.0)
	var frame_mat := _get_pooled_pbr_mat(Color(0.18, 0.22, 0.30), 0.88, 0.24, Color.BLACK, 0.0)
	var sill_mat := _get_pooled_pbr_mat(Color(0.24, 0.20, 0.14), 0.55, 0.45, accent_col * 0.35, 0.25)

	# Twin recessed shutter leaves with central seam
	var leaf_w := maxf(0.4, (width_x - 0.10) * 0.5)
	for side in [-1.0, 1.0]:
		var leaf_mi := MeshInstance3D.new()
		var lbox := BoxMesh.new()
		lbox.size = Vector3(leaf_w, height_y * 0.86, 0.26)
		leaf_mi.mesh = lbox
		leaf_mi.position = Vector3(side * (leaf_w * 0.5 + 0.03), 0.0, 0.0)
		leaf_mi.material_override = shutter_mat
		sb.add_child(leaf_mi)

	# Heavy upper header & lower hazard sill
	for y_s in [-1.0, 1.0]:
		var rail_mi := MeshInstance3D.new()
		var rbox := BoxMesh.new()
		rbox.size = Vector3(width_x, height_y * 0.11, 0.34)
		rail_mi.mesh = rbox
		rail_mi.position = Vector3(0.0, y_s * (height_y * 0.445), 0.0)
		rail_mi.material_override = frame_mat if y_s > 0.0 else sill_mat
		sb.add_child(rail_mi)

	# Thin recessed horizontal status light strip (~7% area, unique per door so it turns emerald on open!)
	var strip_mi := MeshInstance3D.new()
	strip_mi.name = "DoorStatusStrip"
	var sbox := BoxMesh.new()
	sbox.size = Vector3(width_x * 0.88, 0.11, 0.355)
	strip_mi.mesh = sbox
	strip_mi.position = Vector3(0.0, height_y * 0.10, 0.0)
	strip_mi.material_override = _create_mat(accent_col, 0.25, 0.18, accent_col, 1.15)
	sb.add_child(strip_mi)
	return strip_mi


func create_sensor_ring(node_name: String, pos: Vector3, outer_r: float, col: Color, is_mine: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var plane := PlaneMesh.new()
	plane.size = Vector2(outer_r * 2.12, outer_r * 2.12)
	mi.mesh = plane
	mi.position = pos
	var sm := ShaderMaterial.new()
	sm.shader = _get_sensor_shader()
	sm.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
	sm.set_shader_parameter("is_mine_sensor", 1.0 if is_mine else 0.0)
	mi.material_override = sm
	return mi


func create_waypoint_beacon() -> Node3D:
	## Sleek 3D Rotating Diamond Hologram + Gyro Ring + Vertical Projection Stem.
	var root_wp := Node3D.new()
	root_wp.name = "LevelWaypointBeacon"

	var diamond_mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.56
	sph.radial_segments = 4
	sph.rings = 2
	diamond_mi.mesh = sph
	diamond_mi.material_override = _get_pooled_pbr_mat(
		Color(0.18, 0.98, 0.72), 0.45, 0.15, Color(0.15, 0.92, 0.66), 1.15
	)
	root_wp.add_child(diamond_mi)

	var ring_mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.34
	tor.outer_radius = 0.385
	tor.rings = 24
	tor.ring_segments = 8
	ring_mi.mesh = tor
	ring_mi.rotation_degrees = Vector3(22.0, 0.0, 18.0)
	ring_mi.material_override = _get_pooled_pbr_mat(
		Color(0.28, 0.96, 1.0), 0.75, 0.18, Color(0.16, 0.85, 0.95), 0.85
	)
	root_wp.add_child(ring_mi)
	return root_wp


func decorate_standalone_emitter(sb: StaticBody3D, rot_deg: Vector3, col: Color) -> void:
	var housing := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.27
	torus.outer_radius = 0.52
	torus.rings = 24
	torus.ring_segments = 12
	housing.mesh = torus
	housing.rotation_degrees = rot_deg
	housing.material_override = _get_pooled_pbr_mat(Color(0.18, 0.22, 0.28), 0.90, 0.22, col, 0.55)
	sb.add_child(housing)

	# Visible directional flux halo ring showing active environmental magnetic field!
	var halo := MeshInstance3D.new()
	halo.name = "EmitterFluxHalo"
	var h_tor := TorusMesh.new()
	h_tor.inner_radius = 0.66
	h_tor.outer_radius = 0.70
	h_tor.rings = 24
	h_tor.ring_segments = 8
	halo.mesh = h_tor
	halo.rotation_degrees = rot_deg
	halo.material_override = _get_pooled_pbr_mat(col, 0.4, 0.18, col, 1.05)
	sb.add_child(halo)


func spawn_pulse_shockwave(world_pos: Vector3, col: Color, max_diameter: float = 7.2, duration_s: float = 0.42) -> void:
	if is_headless or shockwave_pool.is_empty():
		return
	var slot: Dictionary = shockwave_pool[shockwave_cursor]
	shockwave_cursor = (shockwave_cursor + 1) % shockwave_pool.size()
	var wmi := slot["mesh"] as MeshInstance3D
	var wmat := slot["mat"] as ShaderMaterial
	slot["t"] = 0.0
	slot["dur"] = maxf(0.16, duration_s)
	slot["max_scale"] = max_diameter
	wmi.global_position = world_pos + Vector3(0.0, 0.06, 0.0)
	wmi.scale = Vector3(max_diameter, 1.0, max_diameter)
	wmat.set_shader_parameter("wave_color", Vector3(col.r, col.g, col.b))
	wmat.set_shader_parameter("progress", 0.0)
	wmi.visible = true


func build_body_visuals(
	rb: RigidBody3D,
	sz: Vector3,
	base_col: Color,
	mat_class: int,
	_mom_axis: Vector3,
	aniso: float,
	shape_kind: int = ShapeKind.BOX
) -> void:
	if shape_kind != ShapeKind.BOX:
		distinct_3d_shapes_built += 1

	match shape_kind:
		ShapeKind.RAIL_DART:
			_build_rail_dart(rb, sz)
			projectile_candidates.append(rb)
			return
		ShapeKind.AC_ROTOR:
			_build_ac_rotor(rb, sz)
			return
		ShapeKind.LURE_MAGNET:
			_build_lure_magnet(rb, sz)
			return
		ShapeKind.FERRO_ARMOR:
			_build_ferro_armor(rb, sz, base_col)
			projectile_candidates.append(rb)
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
			projectile_candidates.append(rb)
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

	if mat_class == MagnetoBody.MATERIAL_PERMANENT_MAGNET:
		_build_lure_magnet(rb, sz)
		return

	var mi := MeshInstance3D.new()
	mi.name = "BodyMesh"
	var mesh := BoxMesh.new()
	mesh.size = sz
	mi.mesh = mesh

	if mat_class == MagnetoBody.MATERIAL_CONDUCTIVE:
		var cond_mat := _create_mat(base_col, 0.86, 0.20, Color(1.0, 0.55, 0.10), 0.12)
		mi.material_override = cond_mat
		rb.add_child(mi)
		conductive_entries.append({"body": rb, "mat": cond_mat})
	elif mat_class == MagnetoBody.MATERIAL_FERRO:
		mi.material_override = _get_pooled_ferro_mat(base_col)
		rb.add_child(mi)
		if aniso > 0.1:
			var spine_mi := MeshInstance3D.new()
			spine_mi.name = "AnisoFluxSpine"
			var spine_box := BoxMesh.new()
			spine_box.size = Vector3(sz.x * 0.96, sz.y * 1.04, sz.z * 0.22)
			spine_mi.mesh = spine_box
			spine_mi.material_override = _get_pooled_pbr_mat(
				Color(0.30, 0.88, 1.0), 0.82, 0.18, Color(0.15, 0.75, 1.0), 0.55
			)
			rb.add_child(spine_mi)
	else:
		mi.material_override = _get_pooled_pbr_mat(base_col, 0.22, 0.72, Color.BLACK, 0.0)
		rb.add_child(mi)


func _build_rail_dart(rb: RigidBody3D, sz: Vector3) -> void:
	var rad := minf(sz.x, sz.z) * 0.45
	var h := sz.y

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cone := CylinderMesh.new()
	n_cone.top_radius = rad * 0.16
	n_cone.bottom_radius = rad
	n_cone.height = h * 0.50
	n_cone.radial_segments = 16
	n_cone.rings = 1
	north_mi.mesh = n_cone
	north_mi.position = Vector3(0.0, h * 0.26, 0.0)
	north_mi.material_override = _get_pooled_pbr_mat(
		Color(0.96, 0.16, 0.24), 0.72, 0.20, Color(0.92, 0.12, 0.20), 0.55
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad
	s_cyl.bottom_radius = rad * 1.14
	s_cyl.height = h * 0.46
	s_cyl.radial_segments = 16
	s_cyl.rings = 1
	south_mi.mesh = s_cyl
	south_mi.position = Vector3(0.0, -h * 0.25, 0.0)
	south_mi.material_override = _get_pooled_pbr_mat(
		Color(0.12, 0.46, 0.98), 0.72, 0.20, Color(0.08, 0.34, 0.90), 0.55
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = rad * 1.08
	b_cyl.bottom_radius = rad * 1.08
	b_cyl.height = h * 0.10
	b_cyl.radial_segments = 16
	b_cyl.rings = 1
	band_mi.mesh = b_cyl
	band_mi.material_override = _get_pooled_pbr_mat(
		Color(0.94, 0.97, 1.0), 0.85, 0.16, Color(0.55, 0.72, 0.90), 0.30
	)
	rb.add_child(band_mi)


func _build_ac_rotor(rb: RigidBody3D, sz: Vector3) -> void:
	var rad := sz.y * 0.42
	var half_len := sz.x * 0.48

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cyl := CylinderMesh.new()
	n_cyl.top_radius = rad
	n_cyl.bottom_radius = rad
	n_cyl.height = half_len
	n_cyl.radial_segments = 18
	n_cyl.rings = 1
	north_mi.mesh = n_cyl
	north_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	north_mi.position = Vector3(half_len * 0.52, 0.0, 0.0)
	north_mi.material_override = _get_pooled_pbr_mat(
		Color(0.96, 0.16, 0.26), 0.72, 0.20, Color(0.90, 0.12, 0.22), 0.55
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad
	s_cyl.bottom_radius = rad
	s_cyl.height = half_len
	s_cyl.radial_segments = 18
	s_cyl.rings = 1
	south_mi.mesh = s_cyl
	south_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	south_mi.position = Vector3(-half_len * 0.52, 0.0, 0.0)
	south_mi.material_override = _get_pooled_pbr_mat(
		Color(0.12, 0.46, 0.98), 0.72, 0.20, Color(0.08, 0.34, 0.90), 0.55
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var hub := CylinderMesh.new()
	hub.top_radius = rad * 1.26
	hub.bottom_radius = rad * 1.26
	hub.height = sz.y * 1.15
	hub.radial_segments = 18
	hub.rings = 1
	band_mi.mesh = hub
	band_mi.material_override = _get_pooled_pbr_mat(
		Color(0.90, 0.95, 1.0), 0.88, 0.16, Color(0.68, 0.40, 1.0), 0.45
	)
	rb.add_child(band_mi)


func _build_lure_magnet(rb: RigidBody3D, sz: Vector3) -> void:
	var rad := sz.y * 0.44
	var half_len := sz.x * 0.46

	var north_mi := MeshInstance3D.new()
	north_mi.name = "NorthPoleMesh"
	var n_cyl := CylinderMesh.new()
	n_cyl.top_radius = rad * 0.85
	n_cyl.bottom_radius = rad
	n_cyl.height = half_len
	n_cyl.radial_segments = 16
	n_cyl.rings = 1
	north_mi.mesh = n_cyl
	north_mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	north_mi.position = Vector3(half_len * 0.52, 0.0, 0.0)
	north_mi.material_override = _get_pooled_pbr_mat(
		Color(0.96, 0.18, 0.24), 0.68, 0.22, Color(0.88, 0.10, 0.18), 0.50
	)
	rb.add_child(north_mi)

	var south_mi := MeshInstance3D.new()
	south_mi.name = "SouthPoleMesh"
	var s_cyl := CylinderMesh.new()
	s_cyl.top_radius = rad * 0.85
	s_cyl.bottom_radius = rad
	s_cyl.height = half_len
	s_cyl.radial_segments = 16
	s_cyl.rings = 1
	south_mi.mesh = s_cyl
	south_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	south_mi.position = Vector3(-half_len * 0.52, 0.0, 0.0)
	south_mi.material_override = _get_pooled_pbr_mat(
		Color(0.14, 0.46, 0.98), 0.68, 0.22, Color(0.08, 0.30, 0.88), 0.50
	)
	rb.add_child(south_mi)

	var band_mi := MeshInstance3D.new()
	band_mi.name = "PolarityDividerBand"
	var ring := TorusMesh.new()
	ring.inner_radius = rad * 0.76
	ring.outer_radius = rad * 1.14
	ring.rings = 20
	ring.ring_segments = 10
	band_mi.mesh = ring
	band_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	band_mi.material_override = _get_pooled_pbr_mat(
		Color(0.92, 0.96, 1.0), 0.82, 0.18, Color(0.55, 0.75, 0.95), 0.35
	)
	rb.add_child(band_mi)


func _build_ferro_armor(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col, Color(0.15, 0.82, 1.0), 0.07, 0.86, 0.23)

	var disc_mi := MeshInstance3D.new()
	disc_mi.name = "BodyMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = sz.x * 0.48
	cyl.bottom_radius = sz.x * 0.54
	cyl.height = sz.y * 0.72
	cyl.radial_segments = 8
	cyl.rings = 1
	disc_mi.mesh = cyl
	disc_mi.material_override = ferro_mat
	rb.add_child(disc_mi)

	var rim_mi := MeshInstance3D.new()
	rim_mi.name = "ArmorRim"
	var torus := TorusMesh.new()
	torus.inner_radius = sz.x * 0.36
	torus.outer_radius = sz.x * 0.52
	torus.rings = 12
	torus.ring_segments = 8
	rim_mi.mesh = torus
	rim_mi.material_override = _get_pooled_pbr_mat(Color(0.24, 0.30, 0.38), 0.92, 0.20, Color.BLACK, 0.0)
	rb.add_child(rim_mi)


func _build_turret(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col, Color(0.96, 0.44, 0.12), 0.18, 0.80, 0.28)

	var base_mi := MeshInstance3D.new()
	base_mi.name = "BodyMesh"
	var ped := CylinderMesh.new()
	ped.top_radius = sz.x * 0.42
	ped.bottom_radius = sz.x * 0.54
	ped.height = sz.y * 0.58
	ped.radial_segments = 8
	ped.rings = 1
	base_mi.mesh = ped
	base_mi.position = Vector3(0.0, -sz.y * 0.18, 0.0)
	base_mi.material_override = _get_pooled_pbr_mat(Color(0.22, 0.26, 0.34), 0.88, 0.26, Color.BLACK, 0.0)
	rb.add_child(base_mi)

	var head := Node3D.new()
	head.name = "TurretSwivelHead"
	head.position = Vector3(0.0, sz.y * 0.18, 0.0)
	rb.add_child(head)

	var dome_mi := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = sz.x * 0.40
	dome.height = sz.y * 0.48
	dome.radial_segments = 20
	dome.rings = 10
	dome_mi.mesh = dome
	dome_mi.material_override = ferro_mat
	head.add_child(dome_mi)

	var barrel_mat := _get_pooled_pbr_mat(Color(0.16, 0.20, 0.26), 0.92, 0.18, Color(1.0, 0.35, 0.10), 0.35)
	for side in [-1.0, 1.0]:
		var barrel_mi := MeshInstance3D.new()
		var b_cyl := CylinderMesh.new()
		b_cyl.top_radius = 0.045
		b_cyl.bottom_radius = 0.060
		b_cyl.height = 0.46
		b_cyl.radial_segments = 12
		b_cyl.rings = 1
		barrel_mi.mesh = b_cyl
		barrel_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		barrel_mi.position = Vector3(side * 0.11, 0.02, -0.24)
		barrel_mi.material_override = barrel_mat
		head.add_child(barrel_mi)


func _build_girder(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col, Color(0.18, 0.82, 1.0), 0.08, 0.84, 0.26)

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
	spine_box.size = Vector3(sz.x * 0.98, sz.y * 0.24, sz.z * 0.36)
	spine_mi.mesh = spine_box
	spine_mi.material_override = _get_pooled_pbr_mat(
		Color(0.28, 0.90, 1.0), 0.86, 0.18, Color(0.15, 0.82, 1.0), 0.65
	)
	rb.add_child(spine_mi)


func _build_bulkhead(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "BodyMesh"
	var box := BoxMesh.new()
	box.size = Vector3(sz.x, sz.y * 0.88, sz.z)
	wall_mi.mesh = box
	wall_mi.position = Vector3(0.0, -sz.y * 0.06, 0.0)
	wall_mi.material_override = _get_pooled_pbr_mat(base_col * 0.82, 0.20, 0.78, Color.BLACK, 0.0)
	rb.add_child(wall_mi)

	var stripe_mi := MeshInstance3D.new()
	var s_box := BoxMesh.new()
	s_box.size = Vector3(sz.x * 1.025, sz.y * 0.16, sz.z * 1.015)
	stripe_mi.mesh = s_box
	stripe_mi.position = Vector3(0.0, sz.y * 0.12, 0.0)
	stripe_mi.material_override = _get_pooled_pbr_mat(Color(0.95, 0.66, 0.12), 0.35, 0.45, Color(0.90, 0.50, 0.05), 0.30)
	rb.add_child(stripe_mi)

	var rebar_mat := _get_pooled_pbr_mat(Color(0.42, 0.46, 0.52), 0.88, 0.32, Color.BLACK, 0.0)
	for z_off in [-0.35, 0.0, 0.35]:
		var rebar_mi := MeshInstance3D.new()
		var r_cyl := CylinderMesh.new()
		r_cyl.top_radius = 0.025
		r_cyl.bottom_radius = 0.025
		r_cyl.height = sz.y * 0.28
		r_cyl.radial_segments = 10
		r_cyl.rings = 1
		rebar_mi.mesh = r_cyl
		rebar_mi.position = Vector3(0.0, sz.y * 0.44, z_off * sz.z)
		rebar_mi.material_override = rebar_mat
		rb.add_child(rebar_mi)


func _build_copper_coil(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var cond_mat := _create_mat(base_col, 0.90, 0.17, Color(1.0, 0.54, 0.10), 0.14)
	conductive_entries.append({"body": rb, "mat": cond_mat})

	var torus_mi := MeshInstance3D.new()
	torus_mi.name = "BodyMesh"
	var torus := TorusMesh.new()
	torus.inner_radius = sz.x * 0.24
	torus.outer_radius = sz.x * 0.54
	torus.rings = 22
	torus.ring_segments = 12
	torus_mi.mesh = torus
	torus_mi.material_override = cond_mat
	rb.add_child(torus_mi)

	var core_mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = sz.x * 0.28
	cyl.bottom_radius = sz.x * 0.28
	cyl.height = sz.y * 0.95
	cyl.radial_segments = 16
	cyl.rings = 1
	core_mi.mesh = cyl
	core_mi.material_override = _get_pooled_pbr_mat(Color(0.18, 0.21, 0.26), 0.65, 0.36, Color.BLACK, 0.0)
	rb.add_child(core_mi)


func _build_naval_mine(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col * 0.88, Color(0.96, 0.20, 0.24), 0.16, 0.82, 0.26)

	var sph_mi := MeshInstance3D.new()
	sph_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	var r := sz.x * 0.48
	sph.radius = r
	sph.height = r * 2.0
	sph.radial_segments = 20
	sph.rings = 10
	sph_mi.mesh = sph
	sph_mi.material_override = ferro_mat
	rb.add_child(sph_mi)

	var spike_mat := _get_pooled_pbr_mat(Color(0.88, 0.20, 0.22), 0.75, 0.24, Color(0.95, 0.16, 0.16), 0.55)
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
		sp_cyl.radial_segments = 10
		sp_cyl.rings = 1
		sp_mi.mesh = sp_cyl
		sp_mi.rotation_degrees = rot
		sp_mi.material_override = spike_mat
		rb.add_child(sp_mi)


func _build_reactor_seed(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var r := sz.x * 0.46
	var seed_mat := _get_pooled_pbr_mat(base_col, 0.65, 0.18, base_col, 0.85)

	var core_mi := MeshInstance3D.new()
	core_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	sph.radius = r * 0.78
	sph.height = r * 1.56
	sph.radial_segments = 24
	sph.rings = 12
	core_mi.mesh = sph
	core_mi.material_override = seed_mat
	rb.add_child(core_mi)

	var cage_mat := _get_pooled_pbr_mat(Color(0.32, 0.40, 0.50), 0.92, 0.18, Color(0.15, 0.88, 0.62), 0.35)
	for rot in [Vector3(45.0, 0.0, 0.0), Vector3(0.0, 0.0, 45.0)]:
		var cage_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r * 0.86
		torus.outer_radius = r * 1.05
		torus.rings = 20
		torus.ring_segments = 10
		cage_mi.mesh = torus
		cage_mi.rotation_degrees = rot
		cage_mi.material_override = cage_mat
		rb.add_child(cage_mi)


func _build_slug(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col, Color(1.0, 0.52, 0.14), 0.50, 0.88, 0.18)

	var sph_mi := MeshInstance3D.new()
	sph_mi.name = "BodyMesh"
	var sph := SphereMesh.new()
	var r := sz.x * 0.50
	sph.radius = r
	sph.height = r * 2.0
	sph.radial_segments = 16
	sph.rings = 8
	sph_mi.mesh = sph
	sph_mi.material_override = ferro_mat
	rb.add_child(sph_mi)


func _build_bismuth_cushion(rb: RigidBody3D, sz: Vector3, _base_col: Color) -> void:
	var bmat := _get_bismuth_mat()
	var tiers := [
		{"name": "BismuthStepBase", "scale": Vector3(1.00, 0.36, 1.00), "y": -sz.y * 0.30},
		{"name": "BismuthStepMid",  "scale": Vector3(0.72, 0.34, 0.72), "y":  0.00},
		{"name": "BismuthStepPeak", "scale": Vector3(0.44, 0.32, 0.44), "y":  sz.y * 0.28}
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
		mi.material_override = bmat
		rb.add_child(mi)


func _build_dipole_lance(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var ferro_mat := _get_pooled_ferro_mat(base_col, Color(0.20, 0.88, 1.0), 0.22, 0.86, 0.20)
	var r := minf(sz.y, sz.z) * 0.36

	var shaft_mi := MeshInstance3D.new()
	shaft_mi.name = "LanceShaftMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = r * 0.75
	cyl.bottom_radius = r
	cyl.height = sz.x * 0.78
	cyl.radial_segments = 16
	cyl.rings = 1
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
	cone.radial_segments = 16
	cone.rings = 1
	tip_mi.mesh = cone
	tip_mi.position = Vector3(sz.x * 0.42, 0.0, 0.0)
	tip_mi.rotation_degrees = Vector3(0.0, 0.0, -90.0)
	tip_mi.material_override = _get_pooled_pbr_mat(Color(0.20, 0.95, 1.0), 0.75, 0.15, Color(0.15, 0.90, 1.0), 0.95)
	rb.add_child(tip_mi)

	var coil_mat := _get_pooled_pbr_mat(Color(0.95, 0.55, 0.20), 0.90, 0.18, Color(1.0, 0.50, 0.12), 0.35)
	for x_off in [-sz.x * 0.18, sz.x * 0.14]:
		var coil_mi := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r * 0.85
		torus.outer_radius = r * 1.28
		torus.rings = 16
		torus.ring_segments = 8
		coil_mi.mesh = torus
		coil_mi.position = Vector3(x_off, 0.0, 0.0)
		coil_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		coil_mi.material_override = coil_mat
		rb.add_child(coil_mi)


func _build_volatile_canister(rb: RigidBody3D, sz: Vector3, base_col: Color) -> void:
	var plasma_mat := _get_pooled_pbr_mat(base_col, 0.38, 0.16, Color(1.0, 0.42, 0.08), 1.05)
	var core_mi := MeshInstance3D.new()
	core_mi.name = "VolatilePlasmaCore"
	var cyl := CylinderMesh.new()
	var r := sz.x * 0.42
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = sz.y * 0.78
	cyl.radial_segments = 16
	cyl.rings = 1
	core_mi.mesh = cyl
	core_mi.material_override = plasma_mat
	rb.add_child(core_mi)

	var cap_mat := _get_pooled_ferro_mat(Color(0.24, 0.28, 0.36), Color(0.95, 0.35, 0.08), 0.18, 0.88, 0.22)
	for y_sign in [-1.0, 1.0]:
		var cap_mi := MeshInstance3D.new()
		var cap_cyl := CylinderMesh.new()
		cap_cyl.top_radius = r * 1.12
		cap_cyl.bottom_radius = r * 1.12
		cap_cyl.height = sz.y * 0.16
		cap_cyl.radial_segments = 16
		cap_cyl.rings = 1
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
	p.amount = clampi(count, 6, 28)
	p.color = col
	p.initial_velocity_min = 2.2 * speed_scale
	p.initial_velocity_max = 5.8 * speed_scale
	p.restart()
	p.emitting = true
	if speed_scale >= 1.35:
		spawn_pulse_shockwave(world_pos, col, clampf(2.4 * speed_scale, 2.5, 7.6), 0.38)


func update_vfx(core_body: RigidBody3D, field: MagnetoField) -> void:
	if core_body == null or field == null:
		return

	var core_pos := core_body.global_position
	var mod_m := field.get_modulated_moment()
	var norm_strength := clampf(absf(mod_m) / 100.0, 0.0, 3.0)
	var up_axis := field.global_basis.y.normalized()
	var cur_mode := field.get_mode()
	var cur_pol := field.polarity
	var f_en := 1.0 if field.field_enabled else 0.0

	# 1. Broadcast 4 Global Shader Uniforms to all GPU arena & material shaders in O(1)!
	if not is_headless:
		RenderingServer.global_shader_parameter_set("magneto_core_pos", core_pos)
		RenderingServer.global_shader_parameter_set("magneto_dipole_axis", up_axis)
		RenderingServer.global_shader_parameter_set(
			"magneto_field_params",
			Vector4(float(cur_pol), norm_strength, 4.0, f_en)
		)
		RenderingServer.global_shader_parameter_set(
			"magneto_field_extra",
			Vector4(0.75, float(cur_mode), field.get_ac_freq(), float(quality_tier))
		)

		# Automatic Zero-CPU GPU Shockwave on Polarity Flip [Q] or 3x Pulse Shot [E]
		if cur_pol != _prev_polarity and field.field_enabled:
			var pcol := Color(0.14, 0.90, 1.0) if cur_pol >= 0 else Color(1.0, 0.20, 0.50)
			spawn_pulse_shockwave(core_pos, pcol, 5.4, 0.34)
		if cur_mode == 1 and _prev_mode != 1:
			var bcol := Color(0.28, 0.95, 1.0) if cur_pol >= 0 else Color(1.0, 0.38, 0.55)
			spawn_pulse_shockwave(core_pos, bcol, 8.2, 0.44)
	_prev_polarity = cur_pol
	_prev_mode = cur_mode

	# 2. Update Near-Core Capture Reticle & 3D Gimbal + Dipole Flux Meridians
	if not is_headless:
		field_disc.global_position = Vector3(core_pos.x, core_pos.y - 0.472, core_pos.z)
		if core_axis_ring != null:
			core_axis_ring.global_position = core_pos
			core_axis_ring.global_basis = field.global_basis
			if core_north_cap != null and core_south_cap != null:
				var pol_sign := 1.0 if cur_pol >= 0 else -1.0
				core_north_cap.position.y = 0.62 * pol_sign
				core_north_cap.rotation_degrees.x = 0.0 if pol_sign > 0.0 else 180.0
				core_south_cap.position.y = -0.60 * pol_sign

		field_shader_mat.set_shader_parameter("field_polarity", float(cur_pol))
		field_shader_mat.set_shader_parameter("field_strength", norm_strength)
		field_shader_mat.set_shader_parameter("field_mode", cur_mode)
		field_shader_mat.set_shader_parameter("field_enabled", f_en)
		field_shader_mat.set_shader_parameter("dipole_dir_xz", Vector2(up_axis.x, up_axis.z))

		if core_checker_mat != null:
			core_checker_mat.set_shader_parameter("field_polarity", float(cur_pol))
			core_checker_mat.set_shader_parameter("field_strength", norm_strength)
			core_checker_mat.set_shader_parameter("field_enabled", f_en)
			core_checker_mat.set_shader_parameter("field_mode", cur_mode)

		_step_shockwaves_and_trails(core_body.get_process_delta_time())

	# 3. Distance-Gated Conductive Copper Eddy-Current Glow (|B|^2 * |v_perp|, E-3)
	# Only 2-6 copper coils exist per scene; gating to <= 5.2 m skips distant sleeping rooms!
	for entry in conductive_entries:
		var rb := entry["body"] as RigidBody3D
		var mat := entry["mat"] as StandardMaterial3D
		if rb != null and is_instance_valid(rb) and mat != null:
			if rb.global_position.distance_squared_to(core_pos) > 27.0:
				mat.emission_energy_multiplier = 0.14
				continue
			var b_vec := field.sample_field_at(rb.global_position)
			var b_mag := b_vec.length()
			var v_self := rb.linear_velocity
			var v_rel := v_self - core_body.linear_velocity
			var v_eff := v_self if v_self.length_squared() >= v_rel.length_squared() else v_rel
			var v_perp_mag := v_eff.length()
			if b_mag > 1e-6:
				var b_hat := b_vec / b_mag
				v_perp_mag = (v_eff - b_hat * v_eff.dot(b_hat)).length()
			var b_norm := b_mag * 2.5e5
			var eddy_power := clampf(b_norm * b_norm * v_perp_mag * 0.45, 0.0, 3.5)
			max_eddy_glow_recorded = maxf(max_eddy_glow_recorded, eddy_power)
			mat.emission_energy_multiplier = 0.14 + eddy_power


func _step_shockwaves_and_trails(dt: float) -> void:
	var step_dt := clampf(dt, 0.004, 0.05)
	for slot: Dictionary in shockwave_pool:
		var t := float(slot["t"])
		if t < 1.0:
			t = minf(1.0, t + step_dt / float(slot["dur"]))
			slot["t"] = t
			var wmi := slot["mesh"] as MeshInstance3D
			var wmat := slot["mat"] as ShaderMaterial
			wmat.set_shader_parameter("progress", t)
			if t >= 1.0:
				wmi.visible = false

	var used_trails := 0
	if quality_tier >= 1 and not projectile_candidates.is_empty():
		for rb in projectile_candidates:
			if used_trails >= trail_pool.size():
				break
			if rb == null or not is_instance_valid(rb) or rb.freeze:
				continue
			var spd := rb.linear_velocity.length()
			if spd > 6.6:
				var tmi := trail_pool[used_trails]
				used_trails += 1
				var dir := rb.linear_velocity / spd
				var streak_len := clampf(spd * 0.11, 0.55, 2.1)
				tmi.visible = true
				tmi.scale = Vector3(1.0, 1.0, streak_len)
				var tail_pos := rb.global_position - dir * (streak_len * 0.55)
				var up_ref := Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.94 else Vector3.UP
				tmi.look_at_from_position(tail_pos, tail_pos + dir, up_ref)
	for k in range(used_trails, trail_pool.size()):
		trail_pool[k].visible = false


func clear_dynamic_entries() -> void:
	conductive_entries.clear()
	ferro_entries.clear()
	diamagnetic_entries.clear()
	projectile_candidates.clear()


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
