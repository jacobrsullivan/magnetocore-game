# SPDX-FileCopyrightText: 2026 Jacob Sullivan
# SPDX-License-Identifier: Apache-2.0
extends Node
## Real-time procedural audio synthesizer for MagnetoCore: Breach & Salvage.
##
## Driven by MagnetoField v0.3 signals (body_latched, body_broken, emitter_budget_culled)
## and continuous field telemetry (get_modulated_moment, get_mode, polarity, field_enabled).
## Requires zero external binary audio assets and safely no-ops in headless mode while
## preserving full event counters for automated verification.

const MIX_RATE: float = 22050.0
const BUFFER_LEN: float = 0.08

var is_headless: bool = false
var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback

# Continuous Core drone state
var hum_phase: float = 0.0
var lfo_phase: float = 0.0
var target_hum_amp: float = 0.0
var current_hum_amp: float = 0.0
var current_polarity: int = 1
var current_mode: int = 0
var current_ac_freq: float = 6.0

# Transient voice envelopes
var latch_env: float = 0.0
var latch_freq: float = 240.0
var latch_phase: float = 0.0

var break_env: float = 0.0
var break_freq: float = 480.0
var break_phase: float = 0.0

var pulse_env: float = 0.0
var pulse_phase: float = 0.0
var pulse_time: float = 0.0

var flip_env: float = 0.0
var flip_freq: float = 720.0
var flip_phase: float = 0.0

var cull_env: float = 0.0
var cull_phase: float = 0.0

var shot_env: float = 0.0
var shot_freq: float = 640.0
var shot_phase: float = 0.0

var chime_env: float = 0.0
var chime_freq: float = 523.25
var chime_phase: float = 0.0

# Deterministic PRNG state for metallic impact noise burst
var rng_state: int = 0x5A17C0DE

# Telemetry counters (verified in headless & interactive runs)
var latches_played: int = 0
var breaks_played: int = 0
var pulses_played: int = 0
var flips_played: int = 0
var culls_played: int = 0
var turret_shots_played: int = 0
var disarms_played: int = 0
var extractions_played: int = 0


func setup(headless: bool) -> void:
	is_headless = headless
	if is_headless:
		return

	player = AudioStreamPlayer.new()
	player.name = "MagnetoSynthPlayer"
	player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	player.volume_db = -6.0
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = BUFFER_LEN
	player.stream = gen
	add_child(player)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback


func update_field_state(field: MagnetoField) -> void:
	if field == null:
		return
	current_polarity = field.polarity
	current_mode = field.get_mode()
	current_ac_freq = field.get_ac_freq()
	if not field.field_enabled:
		target_hum_amp = 0.0
	else:
		var norm_m := clampf(absf(field.get_modulated_moment()) / 100.0, 0.0, 3.0)
		target_hum_amp = clampf(norm_m * 0.16, 0.0, 0.38)


func play_latch(impact_speed: float, assembly_mass: float) -> void:
	latches_played += 1
	var speed_gain := clampf(impact_speed / 3.5, 0.28, 1.0)
	latch_env = maxf(latch_env, speed_gain)
	# Heavier chassis assemblies produce a deeper, chunkier metallic clank
	var mass_factor := clampf(20.0 / maxf(assembly_mass, 20.0), 0.55, 1.0)
	latch_freq = 250.0 * mass_factor


func play_break(break_impulse: float) -> void:
	breaks_played += 1
	var imp_gain := clampf(break_impulse / 16.0, 0.35, 1.0)
	break_env = maxf(break_env, imp_gain)
	break_freq = 520.0


func play_pulse() -> void:
	pulses_played += 1
	pulse_env = 1.0
	pulse_time = 0.0


func play_polarity_flip(new_polarity: int) -> void:
	flips_played += 1
	flip_env = 0.75
	flip_freq = 760.0 if new_polarity > 0 else 520.0


func play_culled() -> void:
	culls_played += 1
	cull_env = 0.65


func play_turret_shot() -> void:
	turret_shots_played += 1
	shot_env = 0.85
	shot_freq = 680.0


func play_mine_disarmed() -> void:
	disarms_played += 1
	chime_env = 0.75
	chime_freq = 587.33


func play_extraction_complete() -> void:
	extractions_played += 1
	chime_env = 1.0
	chime_freq = 783.99


func _process(_delta: float) -> void:
	if is_headless or playback == null:
		return

	var frames := playback.get_frames_available()
	if frames <= 0:
		return

	var inv_rate := 1.0 / MIX_RATE
	for _i in range(frames):
		# 1. Smooth Core electromagnetic hum (55 Hz + 110 Hz + 165 Hz harmonics)
		current_hum_amp = lerpf(current_hum_amp, target_hum_amp, 0.008)
		var base_freq := 55.0 if current_polarity > 0 else 49.0
		if current_mode == 2:
			lfo_phase = fmod(lfo_phase + current_ac_freq * inv_rate, 1.0)
			base_freq += sin(lfo_phase * TAU) * 14.0
		hum_phase = fmod(hum_phase + base_freq * inv_rate, 1.0)
		var hum_sig := (
			sin(hum_phase * TAU) * 0.65
			+ sin(hum_phase * TAU * 2.0) * 0.25
			+ sin(hum_phase * TAU * 3.0) * 0.10
		) * current_hum_amp

		# 2. Metallic clank transient on body_latched (inharmonic FM bell + noise burst)
		var latch_sig := 0.0
		if latch_env > 0.001:
			latch_phase = fmod(latch_phase + latch_freq * inv_rate, 1.0)
			rng_state = int((rng_state * 1664525 + 1013904223) & 0x7FFFFFFF)
			var noise := (float(rng_state) / float(0x3FFFFFFF)) - 1.0
			var fm := sin(latch_phase * TAU * 2.41) * 1.8
			latch_sig = (
				sin(latch_phase * TAU + fm) * 0.65
				+ sin(latch_phase * TAU * 3.83) * 0.25
				+ noise * latch_env * 0.30
			) * latch_env * 0.55
			latch_env *= 0.9965

		# 3. Magnetic shear snap on body_broken (fast downward pitch drop)
		var break_sig := 0.0
		if break_env > 0.001:
			break_freq = maxf(95.0, break_freq * 0.9982)
			break_phase = fmod(break_phase + break_freq * inv_rate, 1.0)
			break_sig = (
				sin(break_phase * TAU) * 0.70
				+ sin(break_phase * TAU * 2.75) * 0.30
			) * break_env * 0.50
			break_env *= 0.9972

		# 4. High-voltage capacitor railgun discharge on trigger_pulse()
		var pulse_sig := 0.0
		if pulse_env > 0.001:
			pulse_time += inv_rate
			var sweep_f := 110.0 + 680.0 * exp(-pulse_time * 9.0)
			pulse_phase = fmod(pulse_phase + sweep_f * inv_rate, 1.0)
			pulse_sig = (
				sin(pulse_phase * TAU) * 0.65
				+ sin(pulse_phase * TAU * 0.5) * 0.35
			) * pulse_env * 0.55
			pulse_env *= 0.9980

		# 5. Polarity flip phase-click
		var flip_sig := 0.0
		if flip_env > 0.001:
			flip_phase = fmod(flip_phase + flip_freq * inv_rate, 1.0)
			flip_sig = sin(flip_phase * TAU) * flip_env * 0.35
			flip_env *= 0.9920

		# 6. Emitter budget culled warning chirp
		var cull_sig := 0.0
		if cull_env > 0.001:
			var cf := 880.0 if cull_env > 0.32 else 660.0
			cull_phase = fmod(cull_phase + cf * inv_rate, 1.0)
			cull_sig = sin(cull_phase * TAU) * cull_env * 0.25
			cull_env *= 0.9960

		# 7. Security Turret kinetic coilgun shot
		var shot_sig := 0.0
		if shot_env > 0.001:
			shot_freq = maxf(120.0, shot_freq * 0.9970)
			shot_phase = fmod(shot_phase + shot_freq * inv_rate, 1.0)
			shot_sig = (sin(shot_phase * TAU) * 0.75 + sin(shot_phase * TAU * 3.1) * 0.25) * shot_env * 0.45
			shot_env *= 0.9955

		# 8. Objective disarm / extraction harmonic chime
		var chime_sig := 0.0
		if chime_env > 0.001:
			var note_f := chime_freq if chime_env > 0.45 else chime_freq * 1.25
			chime_phase = fmod(chime_phase + note_f * inv_rate, 1.0)
			chime_sig = (sin(chime_phase * TAU) * 0.70 + sin(chime_phase * TAU * 2.0) * 0.30) * chime_env * 0.35
			chime_env *= 0.9975

		var sample := clampf(
			hum_sig + latch_sig + break_sig + pulse_sig + flip_sig + cull_sig + shot_sig + chime_sig,
			-0.95, 0.95
		)
		playback.push_frame(Vector2(sample, sample))
