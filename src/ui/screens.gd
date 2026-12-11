extends Control
## Everything drawn over the hall: the title, the lobby, help, settings,
## the pause menu, results, and the few words of the in-game HUD.

const OptionList = preload("res://src/ui/option_list.gd")
const Palette = preload("res://src/view/palette.gd")

signal title_pressed
signal play_pressed
signal quit_pressed
signal start_pressed
signal resume_pressed
signal restart_pressed
signal leave_pressed
signal settings_changed
signal confirm_pressed
signal rematch_pressed
signal seat_clicked(seat: int)

var _dim: ColorRect
var _panel: Control
var _hud_bar: ColorRect
var _hud_round: Label
var _hud_target: Label
var _hud_tide: Label
var _hud_center: Label
var _heading: Label
var _sub: Label
var _body: Label
var _controls_body: Label
var _help_divider: ColorRect
var _list: OptionList
var _hint_bg: ColorRect
var _hint: Label
var _mark: Control
var _center_time := 0.0
var _mode := ""
var _return_to := ""
var _saved_lobby_hint := ""
var _settings: RefCounted
var _display: Font
var _text: Font
var _seats: Array = []
var _seat_rows: Array[int] = []
var _skill_row := 0
var _target_row := 0
var _start_row := 0
var _fullscreen_row := 0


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


class MenuFrame extends Control:
	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, Color(0.032, 0.035, 0.048, 0.86))
		draw_rect(rect, Color(0.76, 0.60, 0.30, 0.72), false, 1.5)
		var inner := rect.grow(-6.0)
		draw_rect(inner, Color(0.76, 0.60, 0.30, 0.28), false, 1.0)
		var corners := [
			Vector2(6.0, 6.0),
			Vector2(size.x - 6.0, 6.0),
			Vector2(size.x - 6.0, size.y - 6.0),
			Vector2(6.0, size.y - 6.0),
		]
		var brass := Color(0.88, 0.72, 0.38, 0.85)
		for c: Vector2 in corners:
			var pts := PackedVector2Array([c + Vector2(0, -4.5), c + Vector2(4.5, 0), c + Vector2(0, 4.5), c + Vector2(-4.5, 0)])
			draw_colored_polygon(pts, brass)


const HELP_RULES := "BUILDING & SWAPPING
Fill a row with glass to shatter it. Two pieces sit on your cutting table: one falling and one waiting. Swap them at any time; the piece you put back falls next.

COLOUR TARGETING
The glass colour finishing a row chooses your target. Ruby flies to Ruby, Sapphire to Sapphire, Emerald to Emerald, Amber to Amber. Clear glass splits across surviving rivals.

TRAY & DEFLECTION
Incoming cullet waits 1.2s in your side tray before rising on your next set. Clearing rows breaks waiting cullet first—a single row defends without flying; chains and multi-row clears send the rest back.

THE TIDE & SCORING
At 1:06 the tide lifts every window, accelerating to 0.75s. Last window standing wins the round (4, 3, 2, 1 pts)."

const HELP_CONTROLS := "SOLO KEYBOARD (ONE PLAYER)
Arrows or A / D — Move        Down or S — Soft drop
Up, W or X — Turn CW          Z, Q or , — Turn CCW
Space — Hard drop               Shift, C or E — Swap

SHARED KEYBOARD (2–4 PLAYERS)
Keyboard A   A/D · S · W/Q · Space · E
Keyboard B   Arrows · Down · Up/, · / · M
Keyboard C   J/L · K · I/U · N · H
Keyboard D   Numpad 4/6 · 5 · 8/7 · 0 · 9

GAMEPAD
Stick / D-pad move · A/B turn · X/RT drop · Y/LT swap

SHORTCUTS
Esc / P / Start — Pause    Cmd+, — Settings
Ctrl+Cmd+F / F11 — Fullscreen    Cmd+R — Restart"


func _ready() -> void:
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

	_hud_bar = ColorRect.new()
	_hud_bar.color = Color(0.02, 0.024, 0.032, 0.72)
	_hud_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_hud_bar, Control.PRESET_TOP_WIDE, 0.0, 0.0, 0.0, 52.0)
	_hud_bar.visible = false

	_hud_round = _label(_display, 23, Color(0.93, 0.82, 0.55))
	_place(_hud_round, Control.PRESET_CENTER_TOP, -460, 11, -140, 46)
	_hud_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_round.visible = false

	_hud_target = _label(_display, 23, Color(0.86, 0.80, 0.66))
	_place(_hud_target, Control.PRESET_CENTER_TOP, -140, 11, 140, 46)
	_hud_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_target.visible = false

	_hud_tide = _label(_display, 23, Color(0.93, 0.82, 0.55))
	_place(_hud_tide, Control.PRESET_CENTER_TOP, 140, 11, 460, 46)
	_hud_tide.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hud_tide.visible = false

	_hud_center = _label(_display, 84, Color(1.0, 0.92, 0.72))
	_place(_hud_center, Control.PRESET_CENTER, -800, -70, 800, 70)
	_hud_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hud_center.visible = false

	_panel = MenuFrame.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_panel, Control.PRESET_CENTER, -340, -180, 340, 220)
	_panel.visible = false

	_heading = _label(_display, 86, Color(0.96, 0.83, 0.50))
	_place(_heading, Control.PRESET_CENTER, -900, -355, 900, -235)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_sub = _label(_text, 28, Color(0.88, 0.84, 0.76))
	_place(_sub, Control.PRESET_CENTER, -900, -235, 900, -185)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_body = _label(_text, 21, Color(0.90, 0.87, 0.80))
	_place(_body, Control.PRESET_CENTER, -590, -290, -24, 290)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.visible = false

	_help_divider = ColorRect.new()
	_help_divider.color = Color(0.76, 0.60, 0.30, 0.35)
	_help_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_help_divider, Control.PRESET_CENTER, -1, -286, 1, 280)
	_help_divider.visible = false

	_controls_body = _label(_text, 21, Color(0.90, 0.87, 0.80))
	_place(_controls_body, Control.PRESET_CENTER, 24, -290, 590, 290)
	_controls_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_controls_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_controls_body.visible = false

	_mark = FoilMark.new()
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 4:
		_mark.tints.append(Palette.seat_color(k).linear_to_srgb().lerp(Color(1.0, 1.0, 1.0), 0.08))
	_place(_mark, Control.PRESET_CENTER, -26, -172, 26, -120)
	_mark.visible = false

	_list = OptionList.new()
	_list.font = _text
	_list.font_size = 31
	_list.row_height = 50.0
	_place(_list, Control.PRESET_CENTER, -320, -170, 320, 430)
	_list.changed.connect(_on_changed)

	_hint_bg = ColorRect.new()
	_hint_bg.color = Color(0.025, 0.028, 0.038, 0.72)
	_hint_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_hint_bg, Control.PRESET_BOTTOM_WIDE, 0.0, -76.0, 0.0, 0.0)
	_hint_bg.visible = false

	_hint = _label(_text, 25, Color(0.90, 0.87, 0.80))
	_place(_hint, Control.PRESET_CENTER_BOTTOM, -860, -168, 860, -20)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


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


func _process(delta: float) -> void:
	if _center_time > 0.0:
		_center_time -= delta
		_hud_center.modulate.a = clampf(_center_time / 0.4, 0.0, 1.0)
		if _center_time <= 0.0:
			_hud_center.visible = false


func mode() -> String:
	return _mode


func _seat_swatch(seat: int) -> Color:
	return Palette.seat_color(seat).linear_to_srgb().lerp(Color(1.0, 1.0, 1.0), 0.14)


func _set_panel(half_w: float, top: float, bottom: float) -> void:
	_panel.offset_left = -half_w
	_panel.offset_right = half_w
	_panel.offset_top = top
	_panel.offset_bottom = bottom
	_panel.visible = true
	_panel.queue_redraw()


func _set_list_rect(half_w: float, top: float, bottom: float, row_h: float = 50.0) -> void:
	_list.offset_left = -half_w
	_list.offset_right = half_w
	_list.offset_top = top
	_list.offset_bottom = bottom
	_list.row_height = row_h


func _set_heading_pos(top: float, font_size: int) -> void:
	_heading.add_theme_font_size_override("font_size", font_size)
	_heading.offset_top = top
	_heading.offset_bottom = top + float(font_size) + 28.0
	_sub.offset_top = _heading.offset_bottom - 8.0
	_sub.offset_bottom = _sub.offset_top + 44.0


func _update_hint_band(text: String) -> void:
	_hint.text = text
	var show := text != ""
	_hint.visible = show
	_hint_bg.visible = show
	if show:
		var line_count := text.count("\n") + 1
		_hint_bg.offset_top = -(38.0 + float(line_count) * 32.0)


func _open(mode: String, dim: float) -> void:
	_mode = mode
	_dim.color = Color(0.0, 0.0, 0.0, dim)
	_list.clear()
	_list.visible = true
	_list.set_process_unhandled_input(mode != "results")
	_list.accept_enabled = true
	_body.visible = false
	_controls_body.visible = false
	_help_divider.visible = false
	_heading.visible = true
	_sub.visible = true
	_hud_center.visible = false
	_center_time = 0.0
	_mark.visible = mode == "title"


func hide_all() -> void:
	_mode = ""
	_dim.color = Color(0.0, 0.0, 0.0, 0.0)
	_panel.visible = false
	_list.visible = false
	_list.clear()
	_heading.visible = false
	_sub.visible = false
	_body.visible = false
	_controls_body.visible = false
	_help_divider.visible = false
	_hint.visible = false
	_hint_bg.visible = false
	_mark.visible = false


func show_title(settings: RefCounted) -> void:
	_settings = settings
	_open("title", 0.45)
	_set_heading_pos(-350.0, 86)
	_heading.text = "QUATREFOILED"
	_sub.text = "A falling-glass contest for up to four players"
	_mark.offset_top = -178.0
	_mark.offset_bottom = -126.0
	_list.centered = true
	_set_list_rect(210.0, -90.0, 140.0, 54.0)
	_set_panel(240.0, -108.0, 146.0)
	_list.add_action("Play", func(): play_pressed.emit())
	_list.add_action("How to play", func(): show_help("title"))
	_list.add_action("Settings", func(): show_settings(_settings, "title"))
	_list.add_action("Quit", func(): quit_pressed.emit())
	_update_hint_band("Arrows or D-pad to choose   ·   Enter or A to confirm")


func show_lobby(settings: RefCounted, seats: Array, ready_hint: String) -> void:
	_settings = settings
	_seats = seats
	_saved_lobby_hint = ready_hint
	_open("lobby", 0.52)
	_list.accept_enabled = false
	_set_heading_pos(-385.0, 70)
	_heading.text = "TAKE A SEAT"
	_sub.text = "Press Space, /, N, Numpad 0, gamepad A, or click a window to join"
	_set_list_rect(320.0, -206.0, 160.0, 50.0)
	_set_panel(355.0, -224.0, 166.0)
	_seat_rows = []
	for i in 4:
		_seat_rows.append(_list.add_text("%s window" % Palette.SEAT_NAMES[i], _seat_text(i), _seat_swatch(i), func(): seat_clicked.emit(i)))
	_skill_row = _list.add_option("Bot skill", ["Easy", "Normal", "Hard"], settings.bot_level)
	_target_row = _list.add_option("Match length", ["First to 5", "First to 10", "First to 15"], settings.target_index)
	_start_row = _list.add_action(_start_label(), func(): start_pressed.emit())
	_list.focus = _skill_row
	_update_hint_band(ready_hint)


func _start_label() -> String:
	return "Watch bots play" if _seats.count(null) == _seats.size() else "Start match"


func _seat_text(seat: int) -> String:
	var d = _seats[seat]
	return d.title if d != null else "Bot"


func refresh_lobby(ready_hint: String) -> void:
	if _mode != "lobby":
		return
	_saved_lobby_hint = ready_hint
	for i in 4:
		_list.set_text(_seat_rows[i], _seat_text(i))
	_list.set_label(_start_row, _start_label())
	_update_hint_band(ready_hint)


func show_help(return_to: String) -> void:
	_return_to = return_to
	_open("help", 0.68)
	_set_heading_pos(-425.0, 66)
	_heading.text = "HOW TO PLAY"
	_sub.text = ""
	_sub.visible = false
	_body.text = HELP_RULES
	_body.visible = true
	_controls_body.text = HELP_CONTROLS
	_controls_body.visible = true
	_help_divider.visible = true
	_set_panel(624.0, -314.0, 304.0)
	_list.centered = true
	_set_list_rect(140.0, 322.0, 378.0, 52.0)
	_list.add_action("Back", func(): _go_back())
	_update_hint_band("Enter, A, Esc or B to go back")


func show_settings(settings: RefCounted, return_to: String) -> void:
	_settings = settings
	_return_to = return_to
	_open("settings", 0.68)
	_set_heading_pos(-405.0, 68)
	_heading.text = "SETTINGS"
	_sub.text = ""
	_sub.visible = false
	_set_list_rect(320.0, -278.0, 174.0, 48.0)
	_set_panel(355.0, -296.0, 176.0)
	var steps: Array = []
	for i in 11:
		steps.append("%d%%" % (i * 10))
	_list.add_option("Volume", steps, int(round(settings.master * 10.0)))
	_list.add_option("Effects", steps, int(round(settings.effects * 10.0)))
	_list.add_option("Music", steps, int(round(settings.music * 10.0)))
	_list.add_option("Quality", ["Low", "Medium", "High", "Ultra"], settings.quality)
	_fullscreen_row = _list.add_option("Fullscreen", ["Off", "On"], 1 if settings.fullscreen else 0)
	_list.add_option("Screen shake", ["Off", "Gentle", "Full"], int(round(settings.shake * 2.0)))
	_list.add_option("Reduce flashing", ["Off", "On"], 1 if settings.reduce_flash else 0)
	_list.add_option("Strong glass marks", ["Off", "On"], 1 if settings.strong_marks else 0)
	_list.add_action("Back", func(): _go_back())
	_update_hint_band("Left / Right or scroll to change   ·   Esc or B to go back")


func sync_fullscreen(enabled: bool) -> void:
	if _mode == "settings":
		_list.set_option(_fullscreen_row, int(enabled))


func show_pause(settings: RefCounted) -> void:
	_settings = settings
	_open("pause", 0.6)
	_set_heading_pos(-320.0, 74)
	_heading.text = "PAUSED"
	_sub.text = ""
	_sub.visible = false
	_list.centered = true
	_set_list_rect(210.0, -165.0, 115.0, 54.0)
	_set_panel(240.0, -183.0, 125.0)
	_list.add_action("Resume", func(): resume_pressed.emit())
	_list.add_action("Restart match", func(): restart_pressed.emit())
	_list.add_action("How to play", func(): show_help("pause"))
	_list.add_action("Settings", func(): show_settings(_settings, "pause"))
	_list.add_action("Leave match", func(): leave_pressed.emit())
	_update_hint_band("Esc, B or Start to resume")


func show_results(heading: String, target: int, rows: Array, hint: String) -> void:
	_open("results", 0.56)
	_set_heading_pos(-345.0, 68)
	_heading.text = heading
	_sub.text = "Match standings   ·   First to %d" % target
	_set_list_rect(380.0, -162.0, 86.0, 58.0)
	_set_panel(415.0, -180.0, 92.0)
	for row: Array in rows:
		var swatch := _seat_swatch(int(row[2])) if row.size() > 2 else Color(0, 0, 0, 0)
		_list.add_text(row[0], row[1], swatch)
	_update_hint_band(hint)


func clear_center() -> void:
	_center_time = 0.0
	_hud_center.visible = false


func set_hint(text: String) -> void:
	_update_hint_band(text)


func set_hud(top: String) -> void:
	var show := top != ""
	_hud_bar.visible = show
	_hud_round.visible = false
	_hud_target.visible = show
	_hud_tide.visible = false
	_hud_target.text = top


func set_hud_parts(round_text: String, target_text: String, tide_text: String, tide_urgent: bool = false) -> void:
	var show := round_text != "" or target_text != "" or tide_text != ""
	_hud_bar.visible = show
	_hud_round.visible = show
	_hud_target.visible = show
	_hud_tide.visible = show
	_hud_round.text = round_text
	_hud_target.text = target_text
	_hud_tide.text = tide_text
	_hud_tide.add_theme_color_override("font_color", Color(1.0, 0.52, 0.28) if tide_urgent else Color(0.93, 0.82, 0.55))


func flash_center(text: String, seconds: float = 1.2) -> void:
	_hud_center.text = text
	_hud_center.visible = true
	_hud_center.modulate.a = 1.0
	_center_time = seconds


func _go_back() -> void:
	if _return_to == "pause":
		show_pause(_settings)
	elif _return_to == "lobby":
		show_lobby(_settings, _seats, _saved_lobby_hint)
	else:
		show_title(_settings)


func _on_changed(index: int) -> void:
	if _mode == "lobby":
		if index == _skill_row:
			_settings.bot_level = _list.option_value(index)
		elif index == _target_row:
			_settings.target_index = _list.option_value(index)
		_settings.save()
		return
	if _mode != "settings":
		return
	var s = _settings
	match index:
		0: s.master = _list.option_value(index) / 10.0
		1: s.effects = _list.option_value(index) / 10.0
		2: s.music = _list.option_value(index) / 10.0
		3: s.quality = _list.option_value(index)
		4: s.fullscreen = _list.option_value(index) == 1
		5: s.shake = _list.option_value(index) / 2.0
		6: s.reduce_flash = _list.option_value(index) == 1
		7: s.strong_marks = _list.option_value(index) == 1
	settings_changed.emit()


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
				title_pressed.emit()
				get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not _list.accept_enabled:
		if event is InputEventKey and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
			start_pressed.emit()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and _mode == "results":
		confirm_pressed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R and _mode == "results":
		rematch_pressed.emit()
		get_viewport().set_input_as_handled()
