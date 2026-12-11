extends RefCounted
## Player settings, kept in user://quatrefoiled.cfg.

const PATH := "user://quatrefoiled.cfg"
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
const RENDER_SCALES: Array[String] = ["Auto", "100%", "75%", "50%"]
const FRAME_RATES: Array[String] = ["Match display", "60 fps", "30 fps"]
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
var render_scale := 0           # an index into RENDER_SCALES
var shake := 1.0
var reduce_flash := false
var strong_marks := false
var rumble := true
var bot_level := 1
var target_index := 1


## The share of the window's resolution the hall is drawn at for a
## RENDER_SCALES choice. Auto is 60% on a Retina screen, a little above its
## point resolution, and full size elsewhere.
static func render_fraction(choice: int) -> float:
	if choice == 0:
		return auto_fraction(DisplayServer.screen_get_scale())
	return [1.0, 1.0, 0.75, 0.5][choice]


## Auto for a screen scale: 60% of a 2x backing resolution, but never below
## the point resolution, so a 150% screen is drawn at two thirds; 1x and
## anything below 1.5x at full size.
static func auto_fraction(screen_scale: float) -> float:
	if screen_scale < 1.5:
		return 1.0
	return maxf(0.6, 1.0 / screen_scale)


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
	render_scale = clampi(int(cfg.get_value("video", "render_scale", render_scale)), 0, RENDER_SCALES.size() - 1)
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
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_cap", fps_cap)
	cfg.set_value("video", "render_scale", render_scale)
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
