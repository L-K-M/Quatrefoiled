extends RefCounted
## Player settings, kept in user://quatrefoiled.cfg.

const PATH := "user://quatrefoiled.cfg"
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
const TARGETS: Array[int] = [5, 10, 15]
const WINDOW_MODES: Array[String] = ["Windowed", "Borderless", "Fullscreen"]
const FPS_CAPS: Array[int] = [60, 120, 0]
const FPS_NAMES: Array[String] = ["60", "120", "Unlimited"]

var master := 0.8
var effects := 0.9
var music := 0.5
var quality := 2
var window_mode := 0           # 0 windowed, 1 borderless, 2 fullscreen
var vsync := true
var fps_cap := 1               # index into FPS_CAPS
var shake := 1.0
var reduce_flash := false
var strong_marks := false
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
	window_mode = clampi(int(cfg.get_value("video", "window_mode", window_mode)), 0, 2)
	# migrate the old fullscreen flag from before there was a window mode
	if cfg.has_section_key("video", "fullscreen") and cfg.get_value("video", "fullscreen", false):
		window_mode = 2
	vsync = cfg.get_value("video", "vsync", vsync)
	fps_cap = clampi(int(cfg.get_value("video", "fps_cap", fps_cap)), 0, 2)
	shake = clampf(cfg.get_value("video", "shake", shake), 0.0, 1.0)
	reduce_flash = cfg.get_value("access", "reduce_flash", reduce_flash)
	strong_marks = cfg.get_value("access", "strong_marks", strong_marks)
	bot_level = clampi(int(cfg.get_value("match", "bot_level", bot_level)), 0, 2)
	target_index = clampi(int(cfg.get_value("match", "target_index", target_index)), 0, 2)
	return true


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master)
	cfg.set_value("audio", "effects", effects)
	cfg.set_value("audio", "music", music)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_cap", fps_cap)
	cfg.set_value("video", "shake", shake)
	cfg.set_value("access", "reduce_flash", reduce_flash)
	cfg.set_value("access", "strong_marks", strong_marks)
	cfg.set_value("match", "bot_level", bot_level)
	cfg.set_value("match", "target_index", target_index)
	cfg.save(PATH)


## The default quality for this machine: handhelds and Linux desktops start
## one step down, everything else on High.
static func default_quality() -> int:
	if OS.has_feature("linux"):
		return 1
	return 2
