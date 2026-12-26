class_name SledAudio
extends Node
## Placeholder sound made in code: runners, wind, paws, panting, and impacts.
## Recorded audio can replace each stream later without touching the race.

const RATE := 22050

var _runners: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _panting: AudioStreamPlayer
var _paws: Array[AudioStreamPlayer] = []
var _thud: AudioStreamPlayer
var _tone: AudioStreamPlayer
var _whistle: AudioStreamPlayer
var _voices := {}
var _crack: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _raining := false
var _step := 0.0
var _next_paw := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 5
	_runners = _player(_noise_loop(2.0, 0.42, 0.06), -60.0)
	_wind = _player(_noise_loop(4.0, 0.035, 0.0), -24.0)
	_panting = _player(_pant_loop(), -60.0)
	for i in 4:
		_paws.append(_player(_hit(0.07, 0.22, 55.0), -20.0))
	_thud = _player(_hit(0.4, 0.1, 13.0), -4.0)
	_tone = _player(_chime(), -12.0)
	_whistle = _player(_call(), -14.0)
	_voices = {&"howl": _player(_howl(), -15.0), &"bark": _player(_bark(), -13.0)}
	_crack = _player(_ice_crack(), -8.0)
	_rain = _player(_noise_loop(1.5, 0.9, 0.5), -60.0)
	for loop: AudioStreamPlayer in [_runners, _wind, _panting, _rain]:
		loop.play()


func set_weather(conditions: Conditions) -> void:
	_raining = conditions.weather == &"freezing_rain"


func follow(dt: float, sim: SledSim) -> void:
	var speed := sim.speed()
	var scrape := clampf(speed / 14.0, 0.0, 1.0) * (0.0 if sim.airborne else 1.0)
	scrape += (absf(sim.slide) * 0.25 + sim.brake * 0.4) * clampf(speed / 5.0, 0.0, 1.0)
	_fade(_runners, scrape * 0.32, dt)
	_runners.pitch_scale = clampf(0.6 + speed * 0.04 + (0.35 if sim.on_ice else 0.0) - maxf(sim.powder, sim.soft) * 0.25, 0.3, 2.0)
	_fade(_wind, 0.12 + speed * speed * 0.0016 + sim.wind.length() * 0.045, dt)
	_wind.pitch_scale = 1.0 + sim.wind.length() * 0.025
	_fade(_rain, 0.07 if _raining else 0.0, dt)
	_fade(_panting, 0.05 + (1.0 - sim.stamina) * 0.16, dt)
	_panting.pitch_scale = 0.9 + (1.0 - sim.stamina) * 0.35
	_step += dt * clampf(speed * 1.15, 0.0, 15.0)
	if _step >= 1.0:
		_step -= 1.0
		if speed > 1.0 and not sim.on_ice:
			var paw := _paws[_next_paw]
			_next_paw = (_next_paw + 1) % _paws.size()
			paw.pitch_scale = _rng.randf_range(0.8, 1.25)
			paw.volume_db = _rng.randf_range(-25.0, -19.0)
			paw.play()


func thud(strength: float) -> void:
	_thud.pitch_scale = lerpf(1.5, 0.8, strength)
	_thud.volume_db = lerpf(-16.0, -2.0, strength)
	_thud.play()


## Ice that gives way.
func crack(strength: float) -> void:
	_crack.pitch_scale = lerpf(1.4, 0.85, strength)
	_crack.volume_db = lerpf(-14.0, -4.0, strength)
	_crack.play()


## The musher's call: two rising notes.
func whistle() -> void:
	_whistle.play()


## A dog's voice, howl or bark. Big dogs sound lower.
func voice(kind: StringName, size: float) -> void:
	var player: AudioStreamPlayer = _voices[kind]
	player.pitch_scale = clampf(1.0 + (1.0 - size) * 2.2, 0.6, 1.5) * _rng.randf_range(0.97, 1.03)
	player.play()


func chime(pitch := 1.0) -> void:
	_tone.pitch_scale = pitch
	_tone.play()


func _fade(player: AudioStreamPlayer, level: float, dt: float) -> void:
	var now := db_to_linear(player.volume_db)
	player.volume_db = linear_to_db(maxf(lerpf(now, level, 1.0 - exp(-8.0 * dt)), 0.0001))


func _player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume
	add_child(player)
	return player


## Filtered noise. `low` is the smoothing factor, `cut` removes rumble.
func _noise_loop(seconds: float, low: float, cut: float) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var blend := RATE / 4
	var raw := PackedFloat32Array()
	var smooth := 0.0
	var rumble := 0.0
	var peak := 0.001
	for i in count + blend:
		smooth += (_rng.randf_range(-1.0, 1.0) - smooth) * low
		rumble += (smooth - rumble) * cut
		raw.append(smooth - rumble)
		peak = maxf(peak, absf(raw[-1]))
	# Cross-fade the tail into the head so that the loop has no click.
	for i in blend:
		var t := float(i) / blend
		raw[i] = raw[i] * sqrt(t) + raw[count + i] * sqrt(1.0 - t)
	raw.resize(count)
	return _wave(raw, 0.8 / peak, true)


func _pant_loop() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var smooth := 0.0
	var count := int(RATE * 0.62)
	for i in count:
		var t := float(i) / count
		var out := pow(maxf(sin(t * TAU), 0.0), 1.5)
		var back := pow(maxf(-sin(t * TAU), 0.0), 2.0) * 0.45
		smooth += (_rng.randf_range(-1.0, 1.0) - smooth) * (0.3 if t < 0.5 else 0.5)
		raw.append(smooth * (out + back))
	return _wave(raw, 1.1, true)


func _hit(seconds: float, low: float, decay: float) -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var smooth := 0.0
	for i in int(seconds * RATE):
		var t := float(i) / RATE
		smooth += (_rng.randf_range(-1.0, 1.0) - smooth) * low
		raw.append((smooth * 1.6 + sin(TAU * 70.0 * t) * 0.5) * exp(-t * decay) * minf(t * 600.0, 1.0))
	return _wave(raw, 0.9, false)


## A sharp snap, then a falling ping, as a sheet of ice makes.
func _ice_crack() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var phase := 0.0
	for i in int(0.7 * RATE):
		var t := float(i) / RATE
		phase += TAU * (420.0 + 1900.0 * exp(-t * 16.0)) / RATE
		var snap := _rng.randf_range(-1.0, 1.0) * exp(-t * 55.0)
		var chips := _rng.randf_range(-1.0, 1.0) * exp(-t * 9.0) * (1.0 if fposmod(t * 23.0, 1.0) < 0.12 else 0.0)
		raw.append(snap + sin(phase) * exp(-t * 9.0) * 0.45 + chips * 0.5)
	return _wave(raw, 0.8, false)


func _chime() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	for i in int(0.5 * RATE):
		var t := float(i) / RATE
		raw.append((sin(TAU * 523.25 * t) + 0.35 * sin(TAU * 1569.7 * t) * exp(-t * 20.0)) * exp(-t * 8.0) * minf(t * 400.0, 1.0))
	return _wave(raw, 0.6, false)


func _call() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var phase := 0.0
	for i in int(0.42 * RATE):
		var t := float(i) / RATE
		var second := t > 0.17
		var into := t - 0.17 if second else t
		phase += TAU * ((1500.0 + into * 1600.0) if second else 1350.0) / RATE
		var shape := smoothstep(0.0, 0.02, into) * (1.0 - smoothstep(0.17, 0.25, into) if second else 1.0 - smoothstep(0.1, 0.15, into))
		raw.append((sin(phase) + _rng.randf_range(-0.12, 0.12)) * shape)
	return _wave(raw, 0.6, false)


func _howl() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var phase := 0.0
	const LONG := 1.7
	for i in int(LONG * RATE):
		var t := float(i) / RATE / LONG
		# The note climbs, holds with a slow waver, and falls away.
		var note := lerpf(300.0, 520.0, smoothstep(0.0, 0.22, t)) - 150.0 * smoothstep(0.68, 1.0, t)
		note *= 1.0 + 0.012 * sin(t * 48.0)
		phase += TAU * note / RATE
		var tone := sin(phase) + 0.45 * sin(phase * 2.0) + 0.22 * sin(phase * 3.0) + 0.08 * sin(phase * 4.0)
		raw.append(tone * smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.7, 1.0, t)))
	return _wave(raw, 0.5, false)


func _bark() -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	var phase := 0.0
	var smooth := 0.0
	for i in int(0.2 * RATE):
		var t := float(i) / RATE
		phase += TAU * (260.0 + 420.0 * exp(-t * 22.0) * smoothstep(0.0, 0.02, t)) / RATE
		smooth += (_rng.randf_range(-1.0, 1.0) - smooth) * 0.4
		var tone := signf(sin(phase)) * 0.35 + sin(phase * 2.0) * 0.4 + smooth * 0.9
		raw.append(tone * smoothstep(0.0, 0.012, t) * exp(-t * 17.0))
	return _wave(raw, 0.9, false)


func _wave(samples: PackedFloat32Array, gain: float, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32000.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = bytes
	if looped:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = samples.size()
	return wave
