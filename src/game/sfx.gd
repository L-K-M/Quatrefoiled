extends Node
## Sound. Every effect is synthesised when the game starts (glass is a few
## inharmonic partials with a fast decay), so the project ships no audio
## files. Effects sit in the hall through a reverb bus; each window has its
## own speakers so that a shatter is heard where it happens, and sounds
## that belong to no window (menus, the count-in, the tide) come from the
## middle of the hall.

const RATE := 22050
const SEATS := 4
const VOICES := 6
const HALL_VOICES := 4
const CLICKS: Array[String] = ["tick", "turn"]   # tiny move clicks, one voice of their own per window
const PEAK := 0.9                  # loud effects are scaled down to this instead of clipping
const RELEASE := 0.008             # seconds of fade at the end of every effect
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
var _built := {}                 # effects made on a worker thread, taken over when it is done
var _effects_task := -1
var _voices: Array = []          # [seat][voice] of AudioStreamPlayer3D
var _started: Array = []         # [seat][voice] order in which each voice last started
var _clicks: Array = []          # [seat] AudioStreamPlayer3D for move and turn clicks
var _hall: Array = []            # AudioStreamPlayer for sounds in the middle
var _hall_started: Array = []
var _order := 0
var _pads: Array = []            # one looping AudioStreamPlayer per chord
var _pad_streams: Array = []
var _pad_task := -1
var _pad_timer := 0.0
var _pad_index := 0


func _ready() -> void:
	_setup_buses()
	_effects_task = WorkerThreadPool.add_task(_build_streams)
	for i in PAD_CHORDS.size():
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.volume_db = -60.0
		add_child(player)
		_pads.append(player)
	for seat in SEATS:
		var row: Array = []
		for v in VOICES:
			row.append(_window_speaker(seat))
		_voices.append(row)
		_started.append([0, 0, 0, 0, 0, 0])
		_clicks.append(_window_speaker(seat))
	for v in HALL_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = "Effects"
		add_child(player)
		_hall.append(player)
		_hall_started.append(0)
	_pad_task = WorkerThreadPool.add_task(_build_pads)


func _window_speaker(seat: int) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = "Effects"
	player.unit_size = 14.0
	player.max_distance = 60.0
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.panning_strength = 0.8
	player.position = Vector3((seat - 1.5) * 3.3, 3.0, 0.5)
	add_child(player)
	return player


## The music is a slow organ pad that moves through four chords. Each chord
## is a loop whose partials are whole cycles long, so it repeats seamlessly.
func _build_pads() -> void:
	var streams: Array = []
	for chord: Array in PAD_CHORDS:
		streams.append(_pad_stream(chord))
	_pad_streams = streams


func _pad_stream(chord: Array) -> AudioStreamWAV:
	var count := int(PAD_SECONDS * PAD_RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var freqs: Array[float] = []
	for f: float in chord:
		freqs.append(round(f * PAD_SECONDS) / PAD_SECONDS)
	for i in count:
		var t := float(i) / PAD_RATE
		var s := 0.0
		for k in freqs.size():
			var f := freqs[k]
			var swell := 0.8 + 0.2 * sin(TAU * (k + 1) * t / PAD_SECONDS)
			s += swell * (sin(TAU * f * t) + 0.22 * sin(TAU * 2.0 * f * t) + 0.08 * sin(TAU * 3.0 * f * t))
		data.encode_s16(i * 2, int(clampf(s * 0.16, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = PAD_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	stream.data = data
	return stream


## Stops everything that is playing.
func stop_all() -> void:
	set_process(false)
	for player: AudioStreamPlayer in _pads:
		player.stop()
		player.stream = null
	for row: Array in _voices:
		for player: AudioStreamPlayer3D in row:
			player.stop()
			player.stream = null
	for player in _clicks + _hall:
		player.stop()
		player.stream = null


func _exit_tree() -> void:
	if _effects_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_effects_task)
	if _pad_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_pad_task)
	stop_all()


func _process(delta: float) -> void:
	if _effects_task >= 0 and WorkerThreadPool.is_task_completed(_effects_task):
		WorkerThreadPool.wait_for_task_completion(_effects_task)
		_effects_task = -1
		_streams = _built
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
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_pads[previous], "volume_db", -60.0, 4.0)
	tween.tween_property(_pads[_pad_index], "volume_db", PAD_LEVEL, 4.0)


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


## partials: [frequency, amplitude, decay per second, delay in seconds].
## Every effect fades out over its last few milliseconds, so that it ends
## without a click, and one that would peak above PEAK is scaled down to it
## rather than clipped.
func _synth(partials: Array, duration: float, noise_amp: float = 0.0, noise_decay: float = 20.0, noise_lp: float = 0.5, attack: float = 0.002) -> AudioStreamWAV:
	var count := int(duration * RATE)
	var wave := PackedFloat32Array()
	wave.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + partials.size() * 31 + int(duration * 1000.0)
	var low := 0.0
	var peak := 0.0
	for i in count:
		var t := float(i) / RATE
		var s := 0.0
		for p: Array in partials:
			var dt: float = t - float(p[3])
			if dt >= 0.0:
				s += float(p[1]) * exp(-dt * float(p[2])) * sin(TAU * float(p[0]) * dt)
		if noise_amp > 0.0:
			low += (rng.randf_range(-1.0, 1.0) - low) * noise_lp
			s += low * noise_amp * exp(-t * noise_decay)
		s *= minf(t / attack, 1.0) * clampf((duration - t) / RELEASE, 0.0, 1.0)
		wave[i] = s
		peak = maxf(peak, absf(s))
	var gain := PEAK / peak if peak > PEAK else 1.0
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		data.encode_s16(i * 2, int(clampf(wave[i] * gain, -1.0, 1.0) * 32767.0))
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


## Runs on a worker thread: the effects go into _built, and _process makes
## them playable once all are done.
func _build_streams() -> void:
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
	# two notes a tritone apart, falling: the sound of being foiled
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
	out["ui_move"] = _synth([[1500.0, 0.08, 60.0, 0.0]], 0.04)
	out["ui_ok"] = _synth([[880.0, 0.14, 20.0, 0.0], [1320.0, 0.1, 24.0, 0.05]], 0.22)
	out["ui_back"] = _synth([[520.0, 0.14, 22.0, 0.0]], 0.15)
	out["win"] = _synth([[1046.5, 0.22, 4.0, 0.0], [1318.5, 0.2, 4.0, 0.12], [1568.0, 0.2, 4.0, 0.24], [2093.0, 0.22, 3.0, 0.36]], 1.6)
	_built = out


## Plays an effect at a window (seat 0..3) or, with seat -1, in the middle.
## A new sound takes a free voice, or else the one that started longest ago,
## so that a burst of short sounds does not cut off a long one; the move and
## turn clicks have a voice of their own at every window.
func play(sound: String, seat: int = -1, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var stream: AudioStreamWAV = _streams.get(sound)
	if stream == null:
		return
	var player   # an AudioStreamPlayer3D at a window, or an AudioStreamPlayer in the middle
	if seat < 0 or seat >= SEATS:
		player = _hall[_take(_hall, _hall_started)]
	elif sound in CLICKS:
		player = _clicks[seat]
	else:
		player = _voices[seat][_take(_voices[seat], _started[seat])]
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


func _take(pool: Array, started: Array) -> int:
	var oldest := 0
	for i in pool.size():
		if not pool[i].playing:
			oldest = i
			break
		if started[i] < started[oldest]:
			oldest = i
	_order += 1
	started[oldest] = _order
	return oldest
