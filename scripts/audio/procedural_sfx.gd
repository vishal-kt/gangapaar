# ProceduralSfx — 100% offline procedural 16-bit PCM AudioStreamWAV generator.
# Produces tiny, pleasant mobile SFX & gentle outdoor ambient loop with zero external assets.
# Zero autoload dependencies so it is cleanly unit-testable headless.
class_name ProceduralSfx
extends RefCounted

const SAMPLE_RATE: int = 22050


static func build_bank() -> Dictionary:
	return {
		"ui_tap": _make_tone(620.0, 480.0, 0.055, 0.22, false),
		"ui_confirm": _make_chime(523.25, 659.25, 0.14, 0.24),
		"ui_error": _make_tone(210.0, 145.0, 0.18, 0.28, false),
		"footstep": _make_noise_burst(0.065, 0.18, 0.45),
		"jump": _make_tone(240.0, 420.0, 0.12, 0.20, false),
		"land": _make_noise_burst(0.095, 0.25, 0.72),
		"interact": _make_chime(440.0, 587.33, 0.13, 0.22),
		"shop_buy": _make_chime(659.25, 880.0, 0.18, 0.25),
		"save_done": _make_chime(587.33, 783.99, 0.22, 0.22),
		"ambient_town": _make_ambient_loop(2.0, 0.08),
		"engine_idle": _make_engine_loop(0.65, 0.16),
		"vehicle_mount": _make_tone(180.0, 340.0, 0.14, 0.22, false),
		"vehicle_dismount": _make_tone(300.0, 140.0, 0.14, 0.20, false),
		"vehicle_brake": _make_noise_burst(0.11, 0.16, 0.58),
	}


static func _make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var count: int = samples.size()
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(count * 2)
	for i: int in range(count):
		var s: float = clampf(samples[i], -1.0, 1.0)
		var q: int = clampi(int(round(s * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, q)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	else:
		wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return wav


static func _make_tone(
	freq_start: float,
	freq_end: float,
	duration: float,
	gain: float,
	loop: bool
) -> AudioStreamWAV:
	var count: int = maxi(16, int(round(duration * float(SAMPLE_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var freq: float = lerpf(freq_start, freq_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = sin(t * PI) if not loop else 1.0
		buf[i] = sin(phase) * gain * env
	return _make_wav(buf, loop)


static func _make_chime(
	freq_a: float,
	freq_b: float,
	duration: float,
	gain: float
) -> AudioStreamWAV:
	var count: int = maxi(16, int(round(duration * float(SAMPLE_RATE))))
	var half: int = maxi(1, int(count / 2))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var freq: float = freq_a if i < half else freq_b
		phase += TAU * freq / float(SAMPLE_RATE)
		var local_t: float = float(i if i < half else i - half) / float(maxi(1, half))
		var env: float = (1.0 - local_t) * minf(1.0, local_t * 10.0) * (1.0 - t * 0.25)
		buf[i] = sin(phase) * gain * env
	return _make_wav(buf, false)


static func _make_noise_burst(duration: float, gain: float, lowpass_alpha: float) -> AudioStreamWAV:
	var count: int = maxi(16, int(round(duration * float(SAMPLE_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 43051
	var lp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(maxi(1, count - 1))
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp = lp + (raw - lp) * clampf(lowpass_alpha, 0.05, 1.0)
		var env: float = (1.0 - t) * (1.0 - t) * minf(1.0, t * 18.0)
		buf[i] = lp * gain * env
	return _make_wav(buf, false)


static func _make_ambient_loop(duration: float, gain: float) -> AudioStreamWAV:
	# Gentle warm outdoor breeze bed designed to loop seamlessly on mobile speakers.
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 202605
	var lp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var raw: float = rng.randf_range(-1.0, 1.0)
		lp = lp + (raw - lp) * 0.035
		var swell: float = 0.65 + 0.35 * sin(t * TAU)
		buf[i] = (lp * 2.2 + sin(t * TAU * 110.0) * 0.04) * gain * swell
	return _make_wav(buf, true)


static func _make_engine_loop(duration: float, gain: float) -> AudioStreamWAV:
	# Soft 4-stroke commuter motorcycle thump loop using exact integer cycles for click-free looping.
	var count: int = maxi(64, int(round(duration * float(SAMPLE_RATE))))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var base_cycles: float = 40.0 # ~61.5 Hz idle fundamental over 0.65 s
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var ph: float = t * TAU * base_cycles
		var pulse: float = 0.55 + 0.45 * sin(t * TAU * 10.0)
		var tone: float = sin(ph) * 0.65 + sin(ph * 2.0) * 0.25 + sin(ph * 3.0) * 0.10
		buf[i] = tone * pulse * gain
	return _make_wav(buf, true)
