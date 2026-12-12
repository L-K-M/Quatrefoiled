extends Control
## Everything drawn over the hall: the title, the lobby, help, settings,
## the pause menu, results, and the few words of the in-game HUD.

const Settings = preload("res://src/game/settings.gd")
const OptionList = preload("res://src/ui/option_list.gd")
const Palette = preload("res://src/view/palette.gd")
const Devices = preload("res://src/game/devices.gd")

signal title_pressed
signal play_pressed
signal quit_pressed
signal start_pressed
signal resume_pressed
signal restart_pressed
signal leave_pressed
signal settings_changed
signal confirm_pressed
signal moved
signal lobby_cancel(device_id: int)
signal seat_clicked(seat: int)

var _dim: ColorRect
var _panel: Panel
var _panel_style: StyleBoxFlat
var _heading: Label
var _sub: Label
var _body: Label
var _controls_body: Label
var _help_divider: ColorRect
var _honours: Label
var _settings_plate: Panel
var _list: OptionList
var _hint: Label
var _hud_top: Label
var _hud_center: Label
var _mark: Control
var _center_time := 0.0
var _hud_paused := false
var _mode := ""
# When the results screen last opened. Confirms are ignored for a moment after
# that, so a player still pressing drop (Space) or turn (A) as a round ends
# does not skip the standings, or the champion.
var _results_since := 0
var _results_actions := false
const RESULTS_GRACE_MS := 600
var _return_focus := 0
var _return_to := ""
var _lobby_ready_hint := ""
var _settings: RefCounted
var sfx: Node                      # the sound bank, set by the game; may be null in tests
var _display: Font
var _text: Font
var _seats: Array = []
var _seat_rows: Array[int] = []
var _skill_row := 0
var _target_row := 0
var _start_row := 0
var _window_mode_row := 0
var _scale_row := 0

## Four glass foils in the four seat colours, leaded together: the game's mark.
class FoilMark extends Control:
	var tints: Array[Color] = []

	func _draw() -> void:
		var lobe := minf(size.x, size.y) * 0.25 - 2.0
		var centre := size * 0.5
		var lead := Color(0.05, 0.052, 0.058)
		for k in 4:
			var dir := Vector2(cos(PI * 0.5 * k), sin(PI * 0.5 * k))
			var points := PackedVector2Array([centre])
			for i in 17:
				var a := PI * 0.5 * k - PI * 0.5 + PI * float(i) / 16.0
				points.append(centre + dir * lobe + Vector2(cos(a), sin(a)) * lobe)
			draw_colored_polygon(points, tints[k])
			points.append(centre)
			draw_polyline(points, lead, 2.5, true)


const HELP_RULES := "RULES
Keep your window standing. Fill a row with glass to shatter it. You can swap the falling piece with the one waiting on your table. The piece you put back falls next.

The glass that finishes a row chooses your rival. Ruby glass sends shards to Ruby. Clear glass divides them among surviving rivals.

Incoming shards wait in the tray beside your window. Clear rows to break them before they rise from below. One row is enough to defend. Clear several at once, or on consecutive drops, to send shards back.

At 1:06 the tide starts lifting every stack. The last window standing wins the round. First through fourth place earn 4, 3, 2 and 1 point. Reach the match target to win."


const HELP_CONTROLS := "SOLO KEYBOARD
Move left / right	← / → or A / D
Soft drop	Down or S
Turn / turn back	Up, W or X / Z, Q or comma
Hard drop	Space
Swap	Shift, C or E

SHARED KEYBOARD
	Move · Soft drop · Turn / back · Drop · Swap
%s

GAMEPAD
Move / soft drop	Stick or D-pad
Turn / turn back	A or RB / B or LB
Hard drop / swap	X, RT or D-pad Up / Y or LT

SHORTCUTS
Pause	Esc, P or Start
Full screen	F11"


func _ready() -> void:
	get_window().dpi_changed.connect(_on_dpi_changed)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display = _variation("res://assets/fonts/Cinzel-VF.ttf", 600, 6)
	_text = _variation("res://assets/fonts/EBGaramond-VF.ttf", 500, 0)

	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.offset_left = 0.0
	_dim.offset_top = 0.0
	_dim.offset_right = 0.0
	_dim.offset_bottom = 0.0
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	# A dark pane of glass leaded over the hall, so the words sit on a
	# readable surface instead of fighting the bright windows.
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.026, 0.028, 0.036, 0.90)
	_panel_style.border_width_left = 2
	_panel_style.border_width_top = 2
	_panel_style.border_width_right = 2
	_panel_style.border_width_bottom = 2
	_panel_style.border_color = Color(0.62, 0.50, 0.26, 0.50)
	_panel_style.corner_radius_top_left = 16
	_panel_style.corner_radius_top_right = 16
	_panel_style.corner_radius_bottom_left = 16
	_panel_style.corner_radius_bottom_right = 16
	_panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_panel_style.shadow_size = 18
	_panel_style.shadow_offset = Vector2(0.0, 6.0)
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel", _panel_style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)

	_hud_top = _label(_display, 24, Color(0.93, 0.82, 0.55))
	_place(_hud_top, Control.PRESET_CENTER_TOP, -600, 12, 600, 50)
	_hud_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_top.visible = false

	_hud_center = _label(_display, 84, Color(1.0, 0.92, 0.72))
	_place(_hud_center, Control.PRESET_CENTER, -800, -70, 800, 70)
	_hud_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_center.visible = false

	_heading = _label(_display, 96, Color(0.96, 0.83, 0.50))
	_place(_heading, Control.PRESET_CENTER_TOP, -900, 96, 900, 236)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_sub = _label(_text, 30, Color(0.86, 0.82, 0.74))
	_place(_sub, Control.PRESET_CENTER_TOP, -900, 236, 900, 290)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_body = _label(_text, 27, Color(0.90, 0.87, 0.80))
	_place(_body, Control.PRESET_CENTER, -688, -425, -105, 315)
	_body.custom_maximum_size.x = 583.0
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.visible = false

	_controls_body = _label(_text, 25, Color(0.90, 0.87, 0.80))
	_controls_body.add_theme_constant_override("line_spacing", 0)
	_controls_body.tab_stops = PackedFloat32Array([246.0])
	_place(_controls_body, Control.PRESET_CENTER, -42, -425, 688, 390)
	_controls_body.visible = false

	_help_divider = ColorRect.new()
	_help_divider.color = _panel_style.border_color
	_help_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_help_divider, Control.PRESET_CENTER, -76, -425, -74, 390)
	_help_divider.visible = false

	_honours = _label(_text, 27, Color(0.93, 0.85, 0.66))
	_place(_honours, Control.PRESET_CENTER_BOTTOM, -700, -250, 700, -112)
	_honours.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_honours.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_honours.visible = false

	_mark = FoilMark.new()
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 4:
		_mark.tints.append(Palette.seat_color(k).linear_to_srgb().lerp(Color(1.0, 1.0, 1.0), 0.08))
	_place(_mark, Control.PRESET_CENTER_TOP, -28, 298, 28, 354)
	_mark.visible = false

	_settings_plate = Panel.new()
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.075, 0.070, 0.065)
	plate.border_color = Color(0.31, 0.26, 0.18)
	plate.set_border_width_all(2)
	_settings_plate.add_theme_stylebox_override("panel", plate)
	_settings_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_plate.hide()
	_place(_settings_plate, Control.PRESET_CENTER, -354, -186, 354, 296)

	_list = OptionList.new()
	_list.font = _text
	_list.font_size = 32
	_list.row_height = 50.0
	_place(_list, Control.PRESET_CENTER, -330, -170, 330, 430)
	_list.changed.connect(_on_changed)
	_list.moved.connect(_on_moved)
	_list.activated.connect(_on_activated)

	_hint = _label(_text, 27, Color(0.90, 0.87, 0.80))
	_place(_hint, Control.PRESET_CENTER_BOTTOM, -800, -100, 800, -28)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Adds a control under a layout preset, with its edges given as offsets
## from the preset's anchor.
func _place(control: Control, preset: Control.LayoutPreset, left: float, top: float, right: float, bottom: float) -> void:
	control.set_anchors_preset(preset)
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom
	add_child(control)


func _variation(path: String, weight: int, spacing: int) -> Font:
	var base: FontFile = load(path)
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {"wght": weight}
	fv.spacing_glyph = spacing
	return fv


func _label(font: Font, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 8)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func set_hud_paused(value: bool) -> void:
	_hud_paused = value


func _process(delta: float) -> void:
	if _hud_paused:
		return
	if _center_time > 0.0:
		_center_time -= delta
		_hud_center.modulate.a = clampf(_center_time / 0.4, 0.0, 1.0)
		if _center_time <= 0.0:
			_hud_center.visible = false


func mode() -> String:
	return _mode


func _open(mode: String, dim: float) -> void:
	_mode = mode
	_dim.color = Color(0.0, 0.0, 0.0, dim)
	_settings_plate.visible = mode == "settings"
	_list.clear()
	_list.visible = true
	_list.set_process_unhandled_input(mode != "results")
	_list.accept_enabled = true
	_list.offset_left = -330.0
	_list.offset_right = 330.0
	_list.offset_top = -170.0
	_list.offset_bottom = 430.0
	_body.visible = false
	_controls_body.visible = false
	_help_divider.visible = false
	_honours.visible = false
	_heading.visible = true
	_sub.visible = true
	_hint.visible = true
	_hud_center.visible = false
	_center_time = 0.0
	_mark.visible = mode == "title"
	_place_panel(mode)


## Sizes the dark pane behind the content of each screen. Offsets are from
## the screen centre, in the 1920x1080 canvas.
func _place_panel(mode: String) -> void:
	match mode:
		"title":
			_set_panel(-440, -470, 440, 140)
		"lobby":
			# the 5-line hint of a full four-seat lobby grows up from the bottom
			_set_panel(-440, -470, 440, 300)
		"settings":
			_set_panel(-440, -470, 440, 360)
		"pause":
			_set_panel(-440, -470, 440, 180)
		"help":
			_set_panel(-728, -470, 728, 440)
		"results":
			# "SAPPHIRE TAKES THE ROUND" is about 1590 px wide
			_set_panel(-840, -470, 840, 200)
		_:
			_panel.visible = false


func _set_panel(left: float, top: float, right: float, bottom: float) -> void:
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = left
	_panel.offset_top = top
	_panel.offset_right = right
	_panel.offset_bottom = bottom
	_panel.visible = true


func hide_all() -> void:
	_mode = ""
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_settings_plate.hide()
	_panel.visible = false
	_list.visible = false
	_list.clear()
	_heading.visible = false
	_sub.visible = false
	_body.visible = false
	_controls_body.visible = false
	_help_divider.visible = false
	_honours.visible = false
	_hint.visible = false
	_mark.visible = false


func show_title(settings: RefCounted) -> void:
	_settings = settings
	_open("title", 0.42)
	_heading.text = "QUATREFOILED"
	_sub.text = "A falling-glass contest for up to four players"
	_list.add_action("Play", func(): play_pressed.emit())
	_list.add_action("How to play", func(): show_help("title"))
	_list.add_action("Settings", func(): show_settings(_settings, "title"))
	_list.add_action("Quit", func(): quit_pressed.emit())
	_hint.text = "Arrows or D-pad to choose   Enter or A to confirm"


func show_lobby(settings: RefCounted, seats: Array, ready_hint: String) -> void:
	_settings = settings
	_seats = seats
	_lobby_ready_hint = ready_hint
	_open("lobby", 0.5)
	_list.accept_enabled = false
	_heading.text = "TAKE A SEAT"
	_sub.text = _lobby_sub()
	_seat_rows = []
	for i in 4:
		var swatch := Palette.seat_color(i).linear_to_srgb()
		_seat_rows.append(_list.add_text(
			"%s window" % Palette.SEAT_NAMES[i], _seat_text(i), swatch, func(): seat_clicked.emit(i)
		))
	_skill_row = _list.add_option("Bot skill", ["Easy", "Normal", "Hard"], settings.bot_level)
	_target_row = _list.add_option("Match length", ["First to 5", "First to 10", "First to 15"], settings.target_index)
	_start_row = _list.add_action(_start_label(), func(): start_pressed.emit())
	_list.focus = _skill_row
	_hint.text = ready_hint


## Read from the keyboard layout each time, like the seat help in the hint.
func _lobby_sub() -> String:
	return "Click a seat, or join with %s, %s, %s, %s or gamepad A." % [
		Devices.join_label(0), Devices.join_label(1), Devices.join_label(2), Devices.join_label(3),
	]


func _start_label() -> String:
	return "Watch bots play" if _seats.count(null) == _seats.size() else "Start match"


func _seat_text(seat: int) -> String:
	var d = _seats[seat]
	return d.title if d != null else "Bot"


func refresh_lobby(ready_hint: String) -> void:
	_lobby_ready_hint = ready_hint
	if _mode != "lobby":
		return
	for i in 4:
		_list.set_text(_seat_rows[i], _seat_text(i))
	_list.set_label(_start_row, _start_label())
	_sub.text = _lobby_sub()
	_hint.text = ready_hint


func show_help(return_to: String) -> void:
	_return_to = return_to
	_return_focus = _list.focus
	_open("help", 0.72)
	_heading.visible = false
	_sub.visible = false
	_body.text = HELP_RULES
	_body.visible = true
	_controls_body.text = HELP_CONTROLS % _shared_keyboard_controls()
	if OS.get_name() == "macOS":
		_controls_body.text += " or Ctrl+Cmd+F or Cmd+Return
Lobby / Settings	Cmd+L / Cmd+,
Pause / Restart / Help	Cmd+P / Cmd+R / Cmd+/"
	_controls_body.visible = true
	_help_divider.visible = true
	_list.offset_left = -709.0
	_list.offset_right = -105.0
	_list.offset_top = 337.0
	_list.offset_bottom = 387.0
	_list.add_action("Back", func(): _go_back())
	_hint.text = "Enter, A, Esc or B to go back"


func _shared_keyboard_controls() -> String:
	var rows: PackedStringArray = []
	for layout: Dictionary in Devices.LAYOUTS:
		var keys: Array = layout.keys.map(Devices.key_label)
		if layout.keys[Devices.LEFT] == KEY_KP_4:
			keys[Devices.LEFT] = "Numpad " + keys[Devices.LEFT]
		if layout.keys[Devices.LEFT] == KEY_LEFT:
			keys[Devices.LEFT] = "←"
			keys[Devices.RIGHT] = "→"
		rows.append("%s	%s / %s · %s · %s / %s · %s · %s" % ([layout.title] + keys))
	return "\n".join(rows)


func show_settings(settings: RefCounted, return_to: String) -> void:
	_settings = settings
	_return_to = return_to
	_return_focus = _list.focus
	_open("settings", 0.72)
	_heading.text = "SETTINGS"
	_sub.text = ""
	var steps: Array = []
	for i in 11:
		steps.append("%d%%" % (i * 10))
	_list.add_option("Volume", steps, int(round(settings.master * 10.0)))
	_list.add_option("Effects", steps, int(round(settings.effects * 10.0)))
	_list.add_option("Music", steps, int(round(settings.music * 10.0)))
	_list.add_option("Quality", ["Low", "Medium", "High", "Ultra"], settings.quality)
	_window_mode_row = _list.add_option("Window mode", Settings.WINDOW_MODES, settings.window_mode)
	_list.add_option("Vsync", ["Off", "On"], 1 if settings.vsync else 0)
	_list.add_option("FPS cap", Settings.FPS_NAMES, settings.fps_cap)
	var scales := Array(Settings.RENDER_SCALES).duplicate()
	scales[0] = _auto_scale_label()
	_scale_row = _list.add_option("Render scale", scales, settings.render_scale)
	_list.add_option("Screen shake", ["Off", "Gentle", "Full"], int(round(settings.shake * 2.0)))
	_list.add_option("Reduce flashing", ["Off", "On"], 1 if settings.reduce_flash else 0)
	_list.add_option("Strong glass marks", ["Off", "On"], 1 if settings.strong_marks else 0)
	_list.add_option("Rumble", ["Off", "On"], 1 if settings.rumble else 0)
	_list.add_action("Back", func(): _go_back())
	_hint.text = "Left or right adjusts   Esc or B goes back"


## What Auto resolves to on the screen the window is on now.
func _auto_scale_label() -> String:
	return "Auto (%d%%)" % roundi(Settings.render_fraction(0) * 100.0)


## The window moved to a screen with another scale: Settings, if open, shows
## what Auto now means there.
func _on_dpi_changed() -> void:
	if _mode == "settings":
		_list.items[_scale_row].values[0] = _auto_scale_label()
		_list.queue_redraw()


func sync_window_mode(mode: int) -> void:
	if _mode == "settings":
		_list.set_option(_window_mode_row, mode)


func show_pause(settings: RefCounted) -> void:
	_settings = settings
	_open("pause", 0.6)
	_heading.text = "PAUSED"
	_sub.text = ""
	_list.add_action("Resume", func(): resume_pressed.emit())
	_list.add_action("How to play", func(): show_help("pause"))
	_list.add_confirm_action("Restart match", "Press again to restart", func(): restart_pressed.emit())
	_list.add_action("Settings", func(): show_settings(_settings, "pause"))
	_list.add_confirm_action("Leave match", "Press again to leave", func(): leave_pressed.emit())
	_hint.text = "Esc, B or Start to resume"


## rows: [label, value] or [label, value, detail]. honours are lines shown
## on the floor of the hall, under the windows. `fresh` is false when the
## same standings come back (after a pause): the confirm grace is then not
## started again. `actions` is an optional list of {label, action} for a
## results screen the player chooses from; with none, the screen is read-only
## and confirms on the confirm button.
func show_results(heading: String, target: int, rows: Array, hint: String, honours: Array = [], fresh := true, actions: Array = []) -> void:
	_open("results", 0.55)
	_honours.text = "\n".join(honours)
	_honours.visible = not honours.is_empty()
	_list.offset_left = -440.0      # room for each glazier's figures
	_list.offset_right = 440.0
	if fresh:
		_results_since = Time.get_ticks_msec()
	_heading.text = heading
	_sub.text = "Match standings   ·   First to %d" % target
	for row: Array in rows:
		if row.size() > 2:
			_list.add_detail_text(row[0], row[1], row[2])
		else:
			_list.add_text(row[0], row[1])
	# With no actions the screen is read-only and confirms on the confirm
	# button; with actions the list takes the confirm button instead.
	_results_actions = not actions.is_empty()
	if _results_actions:
		_list.set_process_unhandled_input(true)
		for a: Dictionary in actions:
			_list.add_action(a.label, a.action)
		_list.focus = rows.size()
		# A held or double-pressed confirm must not pick an action at once.
		_list.accept_enabled = false
		get_tree().create_timer(RESULTS_GRACE_MS / 1000.0).timeout.connect(func(): _list.accept_enabled = true)
	_hint.text = hint


func add_results_detail(detail: String) -> void:
	_sub.text += "\n" + detail


## Drops the message in the middle of the screen at once.
func clear_center() -> void:
	_center_time = 0.0
	_hud_center.visible = false


func set_hint(text: String) -> void:
	_hint.text = text


## A line at the foot of the screen during play; menus keep their own hints.
## Set every frame, so that it also comes back after a menu.
func set_play_hint(text: String) -> void:
	if _mode != "" or (_hint.text == text and _hint.visible == (text != "")):
		return
	_hint.text = text
	_hint.visible = text != ""


func set_hud(top: String) -> void:
	_hud_top.text = top
	_hud_top.visible = top != ""


## A short message in the middle of the screen that fades out.
func flash_center(text: String, seconds: float = 1.2) -> void:
	_hud_center.text = text
	_hud_center.visible = true
	_hud_center.modulate.a = 1.0
	_center_time = seconds


## Plays a menu sound if a sound bank is attached.
func _play(sound: String, volume_db: float = 0.0) -> void:
	if sfx != null:
		sfx.play(sound, -1, volume_db)


func _on_moved(_index: int) -> void:
	_play("ui_move", -4.0)


func _on_activated(index: int) -> void:
	# Back plays its own sound, so it does not double up.
	if index >= 0 and index < _list.items.size() and _list.items[index].label == "Back":
		return
	_play("ui_ok")


func _go_back() -> void:
	_play("ui_back")
	if _return_to == "pause":
		show_pause(_settings)
	elif _return_to == "lobby":
		show_lobby(_settings, _seats, _lobby_ready_hint)
	else:
		show_title(_settings)
	_list.focus = _return_focus


func _on_changed(index: int) -> void:
	if _mode == "lobby":
		if index == _skill_row:
			_settings.bot_level = _list.option_value(index)
		elif index == _target_row:
			_settings.target_index = _list.option_value(index)
		settings_changed.emit()
		return
	if _mode != "settings":
		return
	_play("ui_move", -4.0)
	var s = _settings
	match index:
		0: s.master = _list.option_value(index) / 10.0
		1: s.effects = _list.option_value(index) / 10.0
		2: s.music = _list.option_value(index) / 10.0
		3: s.quality = _list.option_value(index)
		4: s.window_mode = _list.option_value(index)
		5: s.vsync = _list.option_value(index) == 1
		6: s.fps_cap = _list.option_value(index)
		7: s.render_scale = _list.option_value(index)
		8: s.shake = _list.option_value(index) / 2.0
		9: s.reduce_flash = _list.option_value(index) == 1
		10: s.strong_marks = _list.option_value(index) == 1
		11: s.rumble = _list.option_value(index) == 1
	settings_changed.emit()
	if index == 0:
		# give the ear something to judge the new level by
		_play("ui_ok", -6.0)


## A click anywhere on the results goes on, as Enter or A does.
func _input(event: InputEvent) -> void:
	if _mode == "results" and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		confirm_pressed.emit()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		match _mode:
			"help", "settings":
				_go_back()
				get_viewport().set_input_as_handled()
			"pause":
				resume_pressed.emit()
				get_viewport().set_input_as_handled()
			"lobby":
				if event is InputEventJoypadButton:
					lobby_cancel.emit(event.device)
				else:
					title_pressed.emit()
				get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and _mode == "lobby" and not _list.accept_enabled:
		# in the lobby the confirm button belongs to joining; Enter is the keyboard's start key
		if event is InputEventKey and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
			start_pressed.emit()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and _mode == "results" and not _results_actions:
		get_viewport().set_input_as_handled()
		if Time.get_ticks_msec() - _results_since >= RESULTS_GRACE_MS:
			confirm_pressed.emit()
