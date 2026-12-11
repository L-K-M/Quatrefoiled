extends Node
## Sound. Every effect is synthesised when the game starts (glass is a few
## inharmonic partials with a fast decay), so the project ships no audio
## files. Effects sit in the hall through a reverb bus; each window has its
## own speakers so that a shatter is heard where it happens.

const RATE := 22050
const SEATS := 4
const VOICES := 6
const PAD_RATE := 11025
const PAD_SECONDS := 12.0
const PAD_LEVEL := -15.0
const PAD_CHORDS: Array = [
	[110.0, 164.81, 220.0, 277.18],
	[87.31, 130.81, 174.61, 261.63],
	[98.0, 146.83, 196.0, 293.66],
	[82.41, 123.47, 164.81, 246.94],
]

var _streams := {}
var _built_streams := {}
var _voices: Array = []          # [seat][voice] of AudioStreamPlayer3D
var _seat_next: Array[int] = [0, 0, 0, 0]
var _center_voices: Array[AudioStreamPlayer] = []
var _center_next := 0
var _pads: Array = []            # one looping AudioStreamPlayer per chord
var _pad_streams: Array = []
var _pad_tween: Tween
var _sfx_task := -1
var _pad_task := -1
var _pad_timer := 0.0
var _pad_index := 0
var _stopped := false


func _ready() -> void:
	_setup_buses()
	_build_ui_streams()
	for i in PAD_CHORDS.size():
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.volume_db = -60.0
		add_child(player)
		_pads.append(player)
	for v in VOICES:
		var center := AudioStreamPlayer.new()
		center.bus = "Effects"
		add_child(center)
		_center_voices.append(center)
	for seat in SEATS:
		var row: Array = []
		for v in VOICES:
			var player := AudioStreamPlayer3D.new()
			player.bus = "Effects"
			player.unit_size = 14.0
			player.max_distance = 60.0
			player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			player.panning_strength = 0.8
			player.position = Vector3((seat - 1.5) * 3.3, 3.0, 0.5)
			add_child(player)
			row.append(player)
		_voices.append(row)
	_sfx_task = WorkerThreadPool.add_task(_build_game_streams)
	_pad_task = WorkerThreadPool.add_task(_build_pads)


func _build_pads() -> void:
	var streams: Array = []
	for chord: Array in PAD_CHORDS:
		streams.append(_pad_stream(chord))
	_pad_streams = streams


func _pad_stream(chord: Array) -> AudioStreamWAV:
	var count := int(PAD_SECONDS * PAD_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	buf.fill(0.0)
	for k in chord.size():
		var f: float = round(float(chord[k]) * PAD_SECONDS) / PAD_SECONDS
		var step := TAU * f / PAD_RATE
		var cw := cos(step)
		var sw := sin(step)
		var s_val := 0.0
		var c_val := 1.0
		var sw_step := TAU * float(k + 1) / float(count)
		var sw_cw := cos(sw_step)
		var sw_sw := sin(sw_step)
		var sw_s := 0.0
		var sw_c := 1.0
		for i in count:
			var swell := 0.8 + 0.2 * sw_s
			var h2 := 2.0 * s_val * c_val
			var h3 := s_val * (3.0 - 4.0 * s_val * s_val)
			buf[i] += swell * (s_val + 0.22 * h2 + 0.08 * h3)
			var ns := s_val * cw + c_val * sw
			c_val = c_val * cw - s_val * sw
			s_val = ns
			var nss := sw_s * sw_cw + sw_c * sw_sw
			sw_c = sw_c * sw_cw - sw_s * sw_sw
			sw_s = nss
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(buf[i] * 0.16, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = PAD_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	stream.data = data
	return stream


func stop_all() -> void:
	_stopped = true
	set_process(false)
	if _pad_tween != null and _pad_tween.is_valid():
		_pad_tween.kill()
	_pad_tween = null
	for player: AudioStreamPlayer in _pads:
		player.stop()
		player.stream = null
	for player: AudioStreamPlayer in _center_voices:
		player.stop()
		player.stream = null
	for row: Array in _voices:
		for player: AudioStreamPlayer3D in row:
			player.stop()
			player.stream = null


func _exit_tree() -> void:
	if _sfx_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_sfx_task)
		_sfx_task = -1
	if _pad_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_pad_task)
		_pad_task = -1
	stop_all()


func _harvest_sfx(blocking: bool = false) -> void:
	if _sfx_task < 0:
		return
	if not blocking and not WorkerThreadPool.is_task_completed(_sfx_task):
		return
	WorkerThreadPool.wait_for_task_completion(_sfx_task)
	_sfx_task = -1
	for key in _built_streams:
		_streams[key] = _built_streams[key]
	_built_streams = {}


func _process(delta: float) -> void:
	_harvest_sfx()
	if _pad_task >= 0:
		if not WorkerThreadPool.is_task_completed(_pad_task):
			return
		WorkerThreadPool.wait_for_task_completion(_pad_task)
		_pad_task = -1
	if _pads[0].stream == null:
		for i in _pads.size():
			_pads[i].stream = _pad_streams[i]
			_pads[i].play()
		_pad_index = 0
		_pad_timer = 0.0
		_pads[0].volume_db = PAD_LEVEL
		return
	_pad_timer += delta
	if _pad_timer < PAD_SECONDS:
		return
	_pad_timer = 0.0
	var previous := _pad_index
	_pad_index = (_pad_index + 1) % _pads.size()
	if _pad_tween != null and _pad_tween.is_valid():
		_pad_tween.kill()
	_pad_tween = create_tween()
	_pad_tween.set_parallel(true)
	_pad_tween.tween_property(_pads[previous], "volume_db", -60.0, 4.0)
	_pad_tween.tween_property(_pads[_pad_index], "volume_db", PAD_LEVEL, 4.0)


func _setup_buses() -> void:
	for bus_name: String in ["Effects", "Music"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")
	var fx := AudioServer.get_bus_index("Effects")
	var reverb := AudioEffectReverb.new()
	reverb.room_size = 0.85
	reverb.damping = 0.35
	reverb.spread = 0.9
	reverb.wet = 0.22
	reverb.dry = 1.0
	reverb.hipass = 0.15
	AudioServer.add_bus_effect(fx, reverb)


func set_volumes(master: float, effects: float, music: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Effects"), linear_to_db(maxf(effects, 0.0001)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(music, 0.0001)))
	AudioServer.set_bus_mute(0, master <= 0.001)


func _synth(partials: Array, duration: float, noise_amp: float = 0.0, noise_decay: float = 20.0, noise_lp: float = 0.5, attack: float = 0.002) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	buf.fill(0.0)
	for p: Array in partials:
		var freq: float = float(p[0])
		var amp0: float = float(p[1])
		var decay: float = float(p[2])
		var delay: float = float(p[3])
		var start_i := maxi(0, int(ceil(delay * RATE)))
		if start_i >= count:
			continue
		var dt0 := float(start_i) / RATE - delay
		var amp := amp0 * exp(-dt0 * decay)
		var decay_mul := exp(-decay / RATE)
		var step := TAU * freq / RATE
		var cw := cos(step)
		var sw := sin(step)
		var s_val := sin(TAU * freq * dt0)
		var c_val := cos(TAU * freq * dt0)
		for i in range(start_i, count):
			if amp < 1e-5:
				break
			buf[i] += amp * s_val
			var next_s := s_val * cw + c_val * sw
			c_val = c_val * cw - s_val * sw
			s_val = next_s
			amp *= decay_mul
	if noise_amp > 0.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242 + partials.size() * 31 + int(duration * 1000.0)
		var low := 0.0
		var n_amp := noise_amp
		var n_mul := exp(-noise_decay / RATE)
		for i in count:
			if n_amp < 1e-5:
				break
			low += (rng.randf_range(-1.0, 1.0) - low) * noise_lp
			buf[i] += low * n_amp
			n_amp *= n_mul
	var data := PackedByteArray()
	data.resize(count * 2)
	var attack_samples := mini(count, int(attack * RATE))
	if attack_samples > 0:
		var inv_attack := 1.0 / (attack * RATE)
		for i in attack_samples:
			buf[i] *= float(i) * inv_attack
	for i in count:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream


func _glass(count: int, gain: float, length: float, base: float = 1.0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + count
	var partials: Array = []
	for i in count:
		partials.append([base * rng.randf_range(1900.0, 7400.0), gain * rng.randf_range(0.08, 0.2), rng.randf_range(10.0, 30.0), rng.randf_range(0.0, 0.04)])
	return _synth(partials, length, 0.3 * gain * 3.0, 26.0, 0.9)


func _build_ui_streams() -> void:
	_streams["ui_move"] = _synth([[1500.0, 0.08, 60.0, 0.0]], 0.04)
	_streams["ui_ok"] = _synth([[880.0, 0.14, 20.0, 0.0], [1320.0, 0.1, 24.0, 0.05]], 0.22)
	_streams["ui_back"] = _synth([[520.0, 0.14, 22.0, 0.0]], 0.15)


func _build_game_streams() -> void:
	var out := {}
	out["tick"] = _synth([], 0.03, 0.22, 190.0, 0.6)
	out["turn"] = _synth([[2100.0, 0.1, 95.0, 0.0]], 0.04, 0.14, 210.0, 0.7)
	out["set"] = _synth([[140.0, 0.5, 38.0, 0.0], [220.0, 0.25, 55.0, 0.0]], 0.12, 0.2, 90.0, 0.3)
	out["drop"] = _synth([[90.0, 0.7, 30.0, 0.0], [180.0, 0.3, 45.0, 0.0]], 0.16, 0.25, 70.0, 0.25)
	out["swap"] = _synth([[880.0, 0.12, 40.0, 0.0], [1175.0, 0.1, 45.0, 0.03]], 0.09)
	out["shatter1"] = _glass(5, 0.9, 0.32)
	out["shatter2"] = _glass(7, 1.0, 0.45, 0.9)
	out["shatter3"] = _glass(9, 1.1, 0.6, 0.8)
	out["shatter4"] = _glass(12, 1.2, 0.85, 0.7)
	out["whoosh"] = _synth([], 0.5, 0.28, 6.0, 0.12, 0.16)
	out["land"] = _synth([[70.0, 0.6, 22.0, 0.0], [105.0, 0.35, 30.0, 0.0]], 0.3, 0.5, 30.0, 0.2)
	out["foiled"] = _synth([[392.0, 0.26, 7.0, 0.0], [554.37, 0.24, 8.0, 0.1], [1108.7, 0.07, 14.0, 0.1], [277.18, 0.2, 5.0, 0.22]], 0.95, 0.06, 40.0, 0.5)
	out["deflect"] = _synth([[1320.0, 0.25, 12.0, 0.0], [1980.0, 0.18, 16.0, 0.0], [2640.0, 0.1, 22.0, 0.0]], 0.3)
	var crash: Array = [[60.0, 0.8, 6.0, 0.0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in 16:
		crash.append([rng.randf_range(1500.0, 8000.0), rng.randf_range(0.05, 0.14), rng.randf_range(3.0, 9.0), rng.randf_range(0.0, 0.25)])
	out["out"] = _synth(crash, 1.6, 0.7, 5.0, 0.8)
	out["tide"] = _synth([[110.0, 0.5, 1.2, 0.0], [220.5, 0.3, 1.6, 0.0], [331.0, 0.2, 2.2, 0.0], [441.0, 0.12, 3.0, 0.0], [552.0, 0.08, 4.0, 0.0]], 3.0, 0.05, 3.0, 0.2, 0.01)
	out["count"] = _synth([[660.0, 0.3, 9.0, 0.0]], 0.18)
	out["go"] = _synth([[990.0, 0.3, 6.0, 0.0], [1485.0, 0.15, 8.0, 0.0]], 0.5)
	out["win"] = _synth([[1046.5, 0.22, 4.0, 0.0], [1318.5, 0.2, 4.0, 0.12], [1568.0, 0.2, 4.0, 0.24], [2093.0, 0.22, 3.0, 0.36]], 1.6)
	_built_streams = out


func has_sound(sound: String) -> bool:
	_harvest_sfx()
	return _streams.has(sound)


func play(sound: String, seat: int = -1, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if _stopped:
		return
	_harvest_sfx()
	var stream: AudioStreamWAV = _streams.get(sound)
	if stream == null:
		return
	if seat < 0:
		var center: AudioStreamPlayer = _center_voices[_center_next]
		_center_next = (_center_next + 1) % VOICES
		center.stream = stream
		center.volume_db = volume_db - 1.0
		center.pitch_scale = pitch
		center.play()
		return
	var s := clampi(seat, 0, SEATS - 1)
	var row: Array = _voices[s]
	var idx: int = _seat_next[s]
	_seat_next[s] = (idx + 1) % VOICES
	var player: AudioStreamPlayer3D = row[idx]
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()
