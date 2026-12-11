extends RefCounted
## Player settings, kept in user://quatrefoiled.cfg.

const PATH := "user://quatrefoiled.cfg"
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
const TARGETS: Array[int] = [5, 10, 15]

var master := 0.8
var effects := 0.9
var music := 0.5
var quality := 2
var fullscreen := false
var shake := 1.0
var reduce_flash := false
var strong_marks := false
var rumble := true
var bot_level := 1
var target_index := 1


## Reads the saved settings. Returns false when there are none yet.
func load_file() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return false
	master = clampf(cfg.get_value("audio", "master", master), 0.0, 1.0)
	effects = clampf(cfg.get_value("audio", "effects", effects), 0.0, 1.0)
	music = clampf(cfg.get_value("audio", "music", music), 0.0, 1.0)
	quality = clampi(int(cfg.get_value("video", "quality", quality)), 0, 3)
	fullscreen = cfg.get_value("video", "fullscreen", fullscreen)
	shake = clampf(cfg.get_value("video", "shake", shake), 0.0, 1.0)
	reduce_flash = cfg.get_value("access", "reduce_flash", reduce_flash)
	strong_marks = cfg.get_value("access", "strong_marks", strong_marks)
	rumble = cfg.get_value("access", "rumble", rumble)
	bot_level = clampi(int(cfg.get_value("match", "bot_level", bot_level)), 0, 2)
	target_index = clampi(int(cfg.get_value("match", "target_index", target_index)), 0, 2)
	return true


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "effects", effects)
	cfg.set_value("audio", "music", music)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "shake", shake)
	cfg.set_value("access", "reduce_flash", reduce_flash)
	cfg.set_value("access", "strong_marks", strong_marks)
	cfg.set_value("access", "rumble", rumble)
	cfg.set_value("match", "bot_level", bot_level)
	cfg.set_value("match", "target_index", target_index)
	cfg.save(PATH)


## The default quality for this machine: handhelds and Linux desktops start
## one step down, everything else on High.
static func default_quality() -> int:
	if OS.has_feature("linux"):
		return 1
	return 2
