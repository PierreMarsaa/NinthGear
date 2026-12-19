class_name NiteloreAudio
extends Node

## 100% Procedural Audio Engine:
## - Real-time multi-harmonic EngineVoice synthesizer (AudioStreamGenerator)
## - Real-time 128 BPM Synthwave MusicConductor (AudioStreamGenerator)
## - 18 Pre-baked procedural AudioStreamWAV race & UI SFX clips
## Ported from com_crabware_nitelore_galaxy_clone/js/audio.js.

const MIX_RATE := 44100.0
const MIX_RATE_I := 44100
const MASTER_GAIN := 0.9
const BPM := 128.0

var music_enabled: bool = true
var sfx_enabled: bool = true
var music_volume: float = 0.34
var sfx_volume: float = 0.55
var music_intensity: float = 0.35
var track_seed: int = 0

var _engine_player: AudioStreamPlayer
var _engine_pb: AudioStreamGeneratorPlayback
var _music_player: AudioStreamPlayer
var _music_pb: AudioStreamGeneratorPlayback
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _sfx_clips: Dictionary = {}

class Biquad:
	extends RefCounted
	var b0: float = 1.0
	var b1: float = 0.0
	var b2: float = 0.0
	var a1: float = 0.0
	var a2: float = 0.0
	var z1: float = 0.0
	var z2: float = 0.0

	func configure(kind: String, freq: float, q: float, sample_rate: float) -> void:
		var fc := clampf(freq, 20.0, sample_rate * 0.45)
		var qv := maxf(0.1, q)
		var w0 := TAU * fc / sample_rate
		var cos_w := cos(w0)
		var sin_w := sin(w0)
		var alpha := sin_w / (2.0 * qv)
		var inv_a0 := 1.0 / (1.0 + alpha)
		if kind == "highpass":
			b0 = ((1.0 + cos_w) * 0.5) * inv_a0
			b1 = -(1.0 + cos_w) * inv_a0
			b2 = ((1.0 + cos_w) * 0.5) * inv_a0
		elif kind == "bandpass":
			b0 = alpha * inv_a0
			b1 = 0.0
			b2 = -alpha * inv_a0
		else:
			# lowpass
			b0 = ((1.0 - cos_w) * 0.5) * inv_a0
			b1 = (1.0 - cos_w) * inv_a0
			b2 = ((1.0 - cos_w) * 0.5) * inv_a0
		a1 = (-2.0 * cos_w) * inv_a0
		a2 = (1.0 - alpha) * inv_a0

	func process(x: float) -> float:
		var y := b0 * x + z1
		z1 = b1 * x - a1 * y + z2
		z2 = b2 * x - a2 * y
		return y


# Engine DSP state
var _eng_active: bool = false
var _eng_target_freq: float = 65.0
var _eng_freq: float = 65.0
var _eng_cluster_ratio: float = 1.017
var _eng_aux_ratio: float = 1.5
var _eng_cutoff: float = 420.0
var _eng_cutoff_cur: float = 420.0
var _eng_wind_freq: float = 800.0
var _eng_wind_freq_cur: float = 800.0
var _eng_wind_gain: float = 0.0
var _eng_wind_gain_cur: float = 0.0
var _eng_out_gain: float = 0.0
var _eng_target_gain: float = 0.0
var _eng_phase_m: float = 0.0
var _eng_phase_c: float = 0.0
var _eng_phase_a: float = 0.0
var _eng_filter := Biquad.new()
var _eng_wind_filter := Biquad.new()

# Music sequencer DSP state
var _step_samples: float = 0.0
var _sample_accum: float = 0.0
var _step_index: int = 0
var _voices: Array[Dictionary] = []

const BASS_ROOTS := [38, 38, 41, 41, 34, 34, 36, 36]
const ARP_SCALE := [0, 7, 12, 15, 19, 15, 12, 7]


func _ready() -> void:
	_step_samples = MIX_RATE * 60.0 / BPM / 4.0
	_eng_filter.configure("lowpass", 420.0, 3.2, MIX_RATE)
	_eng_wind_filter.configure("bandpass", 800.0, 1.1, MIX_RATE)
	_setup_players()
	_prebake_sfx()


func _setup_players() -> void:
	var eng_gen := AudioStreamGenerator.new()
	eng_gen.mix_rate = MIX_RATE
	eng_gen.buffer_length = 0.12
	_engine_player = AudioStreamPlayer.new()
	_engine_player.stream = eng_gen
	_engine_player.volume_db = linear_to_db(maxf(0.001, sfx_volume * MASTER_GAIN)) if sfx_enabled else -80.0
	add_child(_engine_player)
	_engine_player.play()
	_engine_pb = _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

	var mus_gen := AudioStreamGenerator.new()
	mus_gen.mix_rate = MIX_RATE
	mus_gen.buffer_length = 0.12
	_music_player = AudioStreamPlayer.new()
	_music_player.stream = mus_gen
	_music_player.volume_db = linear_to_db(maxf(0.001, music_volume * MASTER_GAIN)) if music_enabled else -80.0
	add_child(_music_player)
	_music_player.play()
	_music_pb = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback

	for i in 10:
		var p := AudioStreamPlayer.new()
		p.volume_db = linear_to_db(maxf(0.001, sfx_volume * MASTER_GAIN)) if sfx_enabled else -80.0
		add_child(p)
		_sfx_players.append(p)


func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if _music_player != null:
		_music_player.volume_db = linear_to_db(maxf(0.001, music_volume * MASTER_GAIN)) if music_enabled else -80.0


func set_sfx_enabled(enabled: bool) -> void:
	sfx_enabled = enabled
	var db := linear_to_db(maxf(0.001, sfx_volume * MASTER_GAIN)) if sfx_enabled else -80.0
	if _engine_player != null:
		_engine_player.volume_db = db
		if not sfx_enabled:
			_eng_target_gain = 0.0
	for p in _sfx_players:
		p.volume_db = db


func set_music_intensity(intensity: float, seed_val: int = 0) -> void:
	music_intensity = clampf(intensity, 0.15, 1.0)
	track_seed = seed_val


func update_engine(ship: ShipState, active: bool) -> void:
	if not active or not sfx_enabled or ship == null or ship.wreck_timer > 0.0:
		_eng_active = false
		_eng_target_gain = 0.0
		return

	_eng_active = true
	var v: Dictionary = ship.spec["voice"]
	var speed_norm := clampf(ship.speed / maxf(10.0, ship.cruise_speed()), 0.0, 1.65)
	var boost_norm := ship.boost_intensity
	_eng_target_freq = maxf(35.0, float(v["base_hz"]) + float(v["span_hz"]) * speed_norm * 0.72 + float(v["boost_hz"]) * boost_norm)
	_eng_cluster_ratio = float(v["cluster_ratio"])
	_eng_aux_ratio = float(v["aux_ratio"])
	_eng_cutoff = 280.0 + speed_norm * 1150.0 + boost_norm * 1400.0 + (400.0 if ship.airborne else 0.0)
	_eng_wind_freq = 550.0 + speed_norm * 1600.0 + boost_norm * 900.0
	_eng_wind_gain = 0.03 + speed_norm * 0.14 + boost_norm * 0.16
	_eng_target_gain = 0.14 + speed_norm * 0.13 + boost_norm * 0.09


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_fill_engine_buffer(delta)
	_fill_music_buffer()


func _fill_engine_buffer(_delta: float) -> void:
	if _engine_pb == null:
		return
	var avail := _engine_pb.get_frames_available()
	if avail <= 0:
		return
	var count := mini(avail, 2048)
	# Exact WebAudio setTargetAtTime coefficients: 1 - exp(-1 / (MIX_RATE * tau))
	var k_gain := 1.0 - exp(-1.0 / (MIX_RATE * 0.06))
	var k_off := 1.0 - exp(-1.0 / (MIX_RATE * 0.08))
	var k_freq := 1.0 - exp(-1.0 / (MIX_RATE * 0.04))
	var k_cut := 1.0 - exp(-1.0 / (MIX_RATE * 0.05))
	for i in count:
		_eng_out_gain += (_eng_target_gain - _eng_out_gain) * (k_gain if _eng_active else k_off)
		if _eng_out_gain < 0.0005 and not _eng_active:
			_engine_pb.push_frame(Vector2.ZERO)
			continue
		_eng_freq += (_eng_target_freq - _eng_freq) * k_freq
		_eng_cutoff_cur += (_eng_cutoff - _eng_cutoff_cur) * k_cut
		_eng_wind_freq_cur += (_eng_wind_freq - _eng_wind_freq_cur) * k_gain
		_eng_wind_gain_cur += (_eng_wind_gain - _eng_wind_gain_cur) * k_gain
		if (i & 63) == 0:
			_eng_filter.configure("lowpass", _eng_cutoff_cur, 3.2, MIX_RATE)
			_eng_wind_filter.configure("bandpass", _eng_wind_freq_cur, 1.1, MIX_RATE)

		_eng_phase_m = fmod(_eng_phase_m + _eng_freq / MIX_RATE, 1.0)
		_eng_phase_c = fmod(_eng_phase_c + (_eng_freq * _eng_cluster_ratio) / MIX_RATE, 1.0)
		_eng_phase_a = fmod(_eng_phase_a + (_eng_freq * _eng_aux_ratio) / MIX_RATE, 1.0)

		var saw_m := _eng_phase_m * 2.0 - 1.0
		var saw_c := _eng_phase_c * 2.0 - 1.0
		var tri_a := 1.0 - 4.0 * absf(_eng_phase_a - 0.5)
		var osc_mix := saw_m * 0.24 + saw_c * 0.18 + tri_a * 0.22
		var eng_sig := _eng_filter.process(osc_mix)

		var noise := randf() * 2.0 - 1.0
		var wind_sig := _eng_wind_filter.process(noise) * _eng_wind_gain_cur
		var sample := clampf((eng_sig + wind_sig) * _eng_out_gain, -0.95, 0.95)
		_engine_pb.push_frame(Vector2(sample, sample))


func _midi_to_hz(m: int) -> float:
	return 440.0 * pow(2.0, float(m - 69) / 12.0)


func _schedule_music_step(step: int) -> void:
	if not music_enabled:
		return
	var bar := (step / 16) % 4
	var sub := step % 16
	var root: int = BASS_ROOTS[bar * 2 + (1 if sub >= 8 else 0)] + (track_seed % 3) * 2
	var intensity := music_intensity
	var step_sec := 60.0 / BPM / 4.0

	var bass_note := root + 12 if (sub % 4 == 2) else root
	_spawn_voice("bass", _midi_to_hz(bass_note), step_sec * 0.85, 0.24 * (0.55 + intensity * 0.45), 320.0 + intensity * 920.0)

	if sub % 4 == 0 and intensity > 0.25:
		_spawn_voice("kick", 145.0, 0.18, 0.42 * intensity, 0.0)
	if (sub == 4 or sub == 12) and intensity > 0.45:
		_spawn_voice("snare", 1100.0, 0.15, 0.24 * intensity, 0.0)
	if sub % 2 == 1 and intensity > 0.50:
		_spawn_voice("hat", 6500.0, 0.045, (0.11 if sub % 4 == 3 else 0.06) * intensity, 0.0)

	var arp_off: int = ARP_SCALE[(step + track_seed) % ARP_SCALE.size()]
	if intensity > 0.30 and (sub % 2 == 0 or intensity > 0.65):
		_spawn_voice("arp", _midi_to_hz(root + 24 + arp_off), step_sec * 0.72, 0.085 * (0.4 + intensity * 0.6), 2200.0)

	if sub == 0:
		for n_off in [12, 15, 19]:
			_spawn_voice("pad", _midi_to_hz(root + n_off), step_sec * 15.5, 0.038, 750.0)


func _spawn_voice(kind: String, freq: float, dur: float, amp: float, cutoff: float) -> void:
	if _voices.size() > 28:
		_voices.pop_front()
	var flt := Biquad.new()
	if kind == "bass":
		flt.configure("lowpass", cutoff * 1.4, 0.7071, MIX_RATE)
	elif kind == "arp":
		flt.configure("lowpass", 2200.0, 0.7071, MIX_RATE)
	elif kind == "pad":
		flt.configure("lowpass", 750.0, 0.7071, MIX_RATE)
	elif kind == "snare" or kind == "hat":
		flt.configure("highpass", freq, 0.7071, MIX_RATE)
	_voices.append({
		"kind": kind,
		"freq": freq,
		"dur": dur,
		"age": 0.0,
		"sample_idx": 0,
		"amp": amp,
		"cutoff": cutoff,
		"phase": 0.0,
		"flt": flt,
	})


func _fill_music_buffer() -> void:
	if _music_pb == null:
		return
	var avail := _music_pb.get_frames_available()
	if avail <= 0:
		return
	var count := mini(avail, 2048)
	var dt := 1.0 / MIX_RATE

	for _i in count:
		_sample_accum += 1.0
		if _sample_accum >= _step_samples:
			_sample_accum -= _step_samples
			_schedule_music_step(_step_index)
			_step_index = (_step_index + 1) % 64

		if not music_enabled:
			_music_pb.push_frame(Vector2.ZERO)
			continue

		var mix := 0.0
		for v_idx in range(_voices.size() - 1, -1, -1):
			var v := _voices[v_idx]
			var age := float(v["age"]) + dt
			var dur := float(v["dur"])
			if age >= dur:
				_voices.remove_at(v_idx)
				continue
			v["age"] = age
			var s_idx := int(v["sample_idx"])
			v["sample_idx"] = s_idx + 1
			var t := age / dur
			var kind: String = v["kind"]
			var amp := float(v["amp"])
			var flt: Biquad = v["flt"]
			var s := 0.0

			if kind == "bass":
				var ph := fmod(float(v["phase"]) + float(v["freq"]) * dt, 1.0)
				v["phase"] = ph
				var raw := ph * 2.0 - 1.0
				if (s_idx & 31) == 0:
					var cut0 := float(v["cutoff"]) * 1.4
					var cut1 := maxf(120.0, float(v["cutoff"]) * 0.45)
					var cut := cut0 * pow(cut1 / maxf(20.0, cut0), t)
					flt.configure("lowpass", cut, 0.7071, MIX_RATE)
				var lp := flt.process(raw)
				var env := (0.001 + (amp - 0.001) * (age / 0.008)) if age < 0.008 else amp * pow(0.001 / maxf(0.001, amp), (age - 0.008) / maxf(0.001, dur - 0.008))
				s = lp * clampf(env, 0.0, amp)
			elif kind == "arp":
				var ph := fmod(float(v["phase"]) + float(v["freq"]) * dt, 1.0)
				v["phase"] = ph
				var raw := 1.0 if ph < 0.5 else -1.0
				var lp := flt.process(raw)
				var env := (0.001 + (amp - 0.001) * (age / 0.006)) if age < 0.006 else amp * pow(0.001 / maxf(0.001, amp), (age - 0.006) / maxf(0.001, dur - 0.006))
				s = lp * clampf(env, 0.0, amp)
			elif kind == "pad":
				var ph := fmod(float(v["phase"]) + float(v["freq"]) * dt, 1.0)
				v["phase"] = ph
				var raw := ph * 2.0 - 1.0
				var lp := flt.process(raw)
				var hold_end := maxf(0.18, dur - 0.25)
				var env := 0.0
				if age < 0.18:
					env = 0.001 + (amp - 0.001) * (age / 0.18)
				elif age < hold_end:
					env = amp - (amp * 0.15) * ((age - 0.18) / maxf(0.001, hold_end - 0.18))
				else:
					var rel_start := amp * 0.85
					env = rel_start * pow(0.001 / maxf(0.001, rel_start), (age - hold_end) / maxf(0.001, dur - hold_end))
				s = lp * clampf(env, 0.0, amp)
			elif kind == "kick":
				var f_cur := 145.0 * pow(38.0 / 145.0, minf(1.0, age / 0.11))
				var ph := fmod(float(v["phase"]) + f_cur * dt, 1.0)
				v["phase"] = ph
				s = sin(ph * TAU) * amp * pow(0.001 / maxf(0.001, amp), t)
			elif kind == "snare" or kind == "hat":
				var x := randf() * 2.0 - 1.0
				var y := flt.process(x)
				s = y * amp * pow(0.001 / maxf(0.001, amp), t)
			mix += s

		mix = clampf(mix, -0.95, 0.95)
		_music_pb.push_frame(Vector2(mix, mix))


# =========================================================================
# Pre-baked Procedural SFX Clips (18 clips matching js/audio.js)
# =========================================================================
func _prebake_sfx() -> void:
	_sfx_clips["ui_click"] = _bake_layers([_tone_layer(680.0, 960.0, 0.055, "triangle", 0.14, 0.0)])
	_sfx_clips["countdown"] = _bake_layers([_tone_layer(440.0, 440.0, 0.16, "triangle", 0.22, 0.0)])
	_sfx_clips["countdown_go"] = _bake_layers([
		_tone_layer(880.0, 880.0, 0.36, "sawtooth", 0.24, 0.0),
		_tone_layer(1320.0, 1320.0, 0.36, "triangle", 0.18, 0.0),
	])
	_sfx_clips["boost"] = _bake_layers([
		_tone_layer(160.0, 620.0, 0.34, "sawtooth", 0.24, 0.0),
		_noise_layer(0.32, 950.0, "bandpass", 0.28),
	])
	_sfx_clips["boost_pad"] = _bake_layers([
		_tone_layer(420.0, 1240.0, 0.20, "triangle", 0.24, 0.0),
		_tone_layer(630.0, 1680.0, 0.18, "sine", 0.14, 0.03),
	])
	_sfx_clips["jump"] = _bake_layers([_tone_layer(240.0, 740.0, 0.24, "sine", 0.18, 0.0)])
	_sfx_clips["land"] = _bake_layers([_tone_layer(120.0, 45.0, 0.14, "sine", 0.24, 0.0)])
	_sfx_clips["wall_hit"] = _bake_layers([
		_noise_layer(0.14, 2400.0, "bandpass", 0.24),
		_tone_layer(180.0, 75.0, 0.11, "sawtooth", 0.18, 0.0),
	])
	_sfx_clips["item_pickup"] = _bake_layers([
		_tone_layer(523.0, 523.0, 0.08, "triangle", 0.18, 0.00),
		_tone_layer(659.0, 659.0, 0.08, "triangle", 0.18, 0.06),
		_tone_layer(1046.0, 1046.0, 0.15, "triangle", 0.20, 0.12),
	])
	_sfx_clips["missile"] = _bake_layers([
		_tone_layer(780.0, 220.0, 0.32, "sawtooth", 0.24, 0.0),
		_noise_layer(0.28, 1200.0, "highpass", 0.22),
	])
	_sfx_clips["pulse_shot"] = _bake_layers([_tone_layer(1480.0, 460.0, 0.075, "square", 0.12, 0.0)])
	_sfx_clips["shield"] = _bake_layers([
		_tone_layer(330.0, 990.0, 0.28, "sine", 0.20, 0.0),
		_tone_layer(495.0, 1485.0, 0.28, "triangle", 0.14, 0.05),
	])
	_sfx_clips["drop_hazard"] = _bake_layers([_tone_layer(280.0, 110.0, 0.14, "square", 0.18, 0.0)])
	_sfx_clips["explosion"] = _bake_layers([
		_tone_layer(150.0, 32.0, 0.42, "sawtooth", 0.30, 0.0),
		_noise_layer(0.45, 520.0, "lowpass", 0.36),
	])
	_sfx_clips["coin"] = _bake_layers([_tone_layer(988.0, 1318.0, 0.11, "sine", 0.16, 0.0)])
	_sfx_clips["lap"] = _bake_layers([
		_tone_layer(523.0, 523.0, 0.16, "triangle", 0.20, 0.0),
		_tone_layer(659.0, 659.0, 0.16, "triangle", 0.20, 0.07),
		_tone_layer(784.0, 784.0, 0.16, "triangle", 0.20, 0.14),
	])
	_sfx_clips["final_lap"] = _bake_layers([
		_tone_layer(587.0, 587.0, 0.16, "triangle", 0.20, 0.0),
		_tone_layer(740.0, 740.0, 0.16, "triangle", 0.20, 0.07),
		_tone_layer(880.0, 880.0, 0.16, "triangle", 0.20, 0.14),
		_tone_layer(1175.0, 1175.0, 0.16, "triangle", 0.20, 0.21),
	])
	_sfx_clips["finish"] = _bake_layers([
		_tone_layer(523.0, 523.0, 0.28, "sawtooth", 0.18, 0.0),
		_tone_layer(659.0, 659.0, 0.28, "sawtooth", 0.18, 0.08),
		_tone_layer(784.0, 784.0, 0.28, "sawtooth", 0.18, 0.16),
		_tone_layer(1046.0, 1046.0, 0.28, "sawtooth", 0.18, 0.24),
		_tone_layer(1318.0, 1318.0, 0.28, "sawtooth", 0.18, 0.32),
	])


func _tone_layer(f0: float, f1: float, dur: float, wave: String, amp: float, delay: float) -> PackedFloat32Array:
	var n_delay := int(delay * MIX_RATE)
	var n_dur := int(dur * MIX_RATE)
	var atk_n := maxi(1, int(0.01 * MIX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(n_delay + n_dur)
	var phase := 0.0
	for i in n_dur:
		var t := float(i) / float(maxi(1, n_dur))
		var freq := f0 if absf(f1 - f0) < 0.01 else f0 * pow(maxf(20.0, f1) / f0, t)
		phase = fmod(phase + freq / MIX_RATE, 1.0)
		var raw := 0.0
		if wave == "sine":
			raw = sin(phase * TAU)
		elif wave == "triangle":
			raw = 1.0 - 4.0 * absf(phase - 0.5)
		elif wave == "square":
			raw = 1.0 if phase < 0.5 else -1.0
		else:
			raw = phase * 2.0 - 1.0
		var env := 0.0
		if i < atk_n:
			env = 0.001 + (amp - 0.001) * (float(i) / float(atk_n))
		else:
			var rel_t := float(i - atk_n) / float(maxi(1, n_dur - atk_n))
			env = amp * pow(0.001 / maxf(0.001, amp), rel_t)
		buf[n_delay + i] = raw * clampf(env, 0.0, amp)
	return buf


func _noise_layer(dur: float, freq: float, flt_type: String, amp: float) -> PackedFloat32Array:
	var n_dur := int(dur * MIX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(n_dur)
	var flt := Biquad.new()
	flt.configure(flt_type, freq, 1.0 if flt_type == "bandpass" else 0.7071, MIX_RATE)
	for i in n_dur:
		var t := float(i) / float(maxi(1, n_dur))
		var x := randf() * 2.0 - 1.0
		var s := flt.process(x)
		buf[i] = clampf(s * amp * pow(0.001 / maxf(0.001, amp), t), -1.0, 1.0)
	return buf


func _bake_layers(layers: Array) -> AudioStreamWAV:
	var max_len := 1
	for l in layers:
		max_len = maxi(max_len, (l as PackedFloat32Array).size())
	var bytes := PackedByteArray()
	bytes.resize(max_len * 2)
	for i in max_len:
		var sum := 0.0
		for l in layers:
			var arr: PackedFloat32Array = l
			if i < arr.size():
				sum += arr[i]
		var s16 := clampi(roundi(clampf(sum, -1.0, 1.0) * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, s16)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE_I
	wav.stereo = false
	wav.data = bytes
	return wav


func _play_clip(clip_name: String) -> void:
	if not sfx_enabled or _sfx_players.is_empty():
		return
	var clip: AudioStreamWAV = _sfx_clips.get(clip_name, null)
	if clip == null:
		return
	var p := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	p.stream = clip
	p.volume_db = linear_to_db(maxf(0.001, sfx_volume * MASTER_GAIN))
	p.play()


func play_ui_click() -> void: _play_clip("ui_click")
func play_countdown(is_go: bool) -> void: _play_clip("countdown_go" if is_go else "countdown")
func play_boost() -> void: _play_clip("boost")
func play_boost_pad() -> void: _play_clip("boost_pad")
func play_jump() -> void: _play_clip("jump")
func play_land() -> void: _play_clip("land")
func play_wall_hit() -> void: _play_clip("wall_hit")
func play_item_pickup() -> void: _play_clip("item_pickup")
func play_missile() -> void: _play_clip("missile")
func play_pulse_shot() -> void: _play_clip("pulse_shot")
func play_shield() -> void: _play_clip("shield")
func play_drop_hazard() -> void: _play_clip("drop_hazard")
func play_explosion() -> void: _play_clip("explosion")
func play_coin() -> void: _play_clip("coin")
func play_lap(is_final: bool) -> void: _play_clip("final_lap" if is_final else "lap")
func play_finish() -> void: _play_clip("finish")
