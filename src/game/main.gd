extends Node3D
## Quatrefoiled: match flow, input, and the glue between rules, view and sound.

const Defs = preload("res://src/core/defs.gd")
const Round = preload("res://src/core/round.gd")
const Match = preload("res://src/core/match.gd")
const Bot = preload("res://src/core/bot.gd")
const Devices = preload("res://src/game/devices.gd")
const Settings = preload("res://src/game/settings.gd")
const Sfx = preload("res://src/game/sfx.gd")
const Stage = preload("res://src/view/stage.gd")
const WindowView = preload("res://src/view/window_view.gd")
const Fx = preload("res://src/view/fx.gd")
const Screens = preload("res://src/ui/screens.gd")
const Palette = preload("res://src/view/palette.gd")
const Layout = preload("res://src/view/layout.gd")

const TITLE := 0
const LOBBY := 1
const PLAYING := 2
const ROUND_END := 3
const MATCH_END := 4
const BOT_NAMES: Array[String] = ["EASY", "NORMAL", "HARD"]
const COUNT_TICKS := 60

var settings: Settings
var stage: Node3D
var fx: Node3D
var sfx: Node
var screens: Control
var views: Array = []
var round: Round
var contest: Match
var bots: Array = []
var devices: Array = []
var seats: Array = [null, null, null, null]
var state := TITLE
var paused := false
var _quitting := false
var attract := true

var _seed := 1
var _shake := 0.0
var _result_timer := 0.0
var _attract_timer := 0.0
var _last_clear := {}
var _watch: Array = []
var _count_shown := 0
var _tide_shown := false
var _result_heading := ""
var _rng := RandomNumberGenerator.new()

# Development options, after "--" on the command line.
var _shot_path := ""
var _shot_frame := 0
var _shots_prefix := ""
var _shot_frames: Array[int] = []
var _frame := 0
var _skip := 0
var _speed := 1
var _fixed_seed := -1
var _demo := false
var _menu_shot := ""
var _debug_tray := 0
var _debug_foiled := ""


func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_quit)
	_rng.randomize()
	settings = Settings.new()
	if not settings.load_file():
		settings.quality = Settings.default_quality()
	stage = Stage.new()
	_parse_args()
	add_child(stage)
	fx = Fx.new()
	add_child(fx)
	sfx = Sfx.new()
	add_child(sfx)
	var layer := CanvasLayer.new()
	add_child(layer)
	var post := ColorRect.new()
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.offset_left = 0.0
	post.offset_top = 0.0
	post.offset_right = 0.0
	post.offset_bottom = 0.0
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_material := ShaderMaterial.new()
	post_material.shader = load("res://src/view/shaders/post.gdshader")
	post.material = post_material
	layer.add_child(post)
	screens = Screens.new()
	layer.add_child(screens)
	screens.title_pressed.connect(_enter_title)
	screens.play_pressed.connect(_enter_lobby)
	screens.quit_pressed.connect(_quit)
	screens.start_pressed.connect(_start_match)
	screens.resume_pressed.connect(_set_paused.bind(false))
	screens.restart_pressed.connect(_start_match)
	screens.leave_pressed.connect(_enter_lobby)
	screens.settings_changed.connect(_on_settings_changed)
	screens.confirm_pressed.connect(_after_results)
	screens.rematch_pressed.connect(_on_rematch_pressed)
	screens.seat_clicked.connect(_on_lobby_seat_clicked)
	for i in 4:
		var view := WindowView.new()
		add_child(view)
		view.setup(i)
		views.append(view)
	devices = Devices.scan()
	Devices.bind_menu_buttons()
	Input.joy_connection_changed.connect(_on_joy_changed)
	_setup_native_menu()
	_start_round(true)
	_apply_settings()
	_fit_window()
	if _demo:
		_start_match()
	else:
		_enter_title()
	if _menu_shot != "":
		_show_menu_shot()
	for t in _skip:
		_step_round()
	if _skip > 0:
		screens.clear_center()      # a countdown that began during the skip would still be fading
	if _debug_tray > 0:
		# look-dev: rows of cullet waiting in the first window's tray
		round.players[0].add_pending(_debug_tray, round.tick + 6000, 1)
	if _debug_foiled != "":
		# look-dev: seat:rows:from[,seat:rows:from...], FOILED announcements on
		# windows, with the round held still so a shot shows what was asked for
		if _speed == 1:
			_speed = 0
		for view in views:
			view.clear_foiled()
		for item in _debug_foiled.split(","):
			var parts := item.split(":")
			views[int(parts[0])].show_foiled(int(parts[1]), int(parts[2]))


## Stops the sound first, so that the audio server has let go of what was
## playing by the time the engine shuts down.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	set_process(false)
	set_physics_process(false)
	sfx.stop_all()
	# Start the drain interval on a fresh frame, even after a long startup frame.
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	get_tree().quit()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--shot-frame="):
			_shot_frame = int(arg.substr(13))
		elif arg.begins_with("--skip="):
			_skip = int(arg.substr(7))
		elif arg.begins_with("--shots="):
			_shots_prefix = arg.substr(8)
		elif arg.begins_with("--shot-frames="):
			for part in arg.substr(14).split(","):
				_shot_frames.append(int(part))
		elif arg.begins_with("--speed="):
			_speed = maxi(1, int(arg.substr(8)))
		elif arg.begins_with("--seed="):
			_fixed_seed = int(arg.substr(7))
		elif arg.begins_with("--menu="):
			_menu_shot = arg.substr(7)
		elif arg == "--demo":
			_demo = true
		elif arg == "--no-candles":
			stage.candles_enabled = false
		elif arg.begins_with("--tray="):
			_debug_tray = int(arg.substr(7))
		elif arg.begins_with("--foiled="):
			_debug_foiled = arg.substr(9)


## A windowed game opens at 16:9, as large as the screen's free area allows.
func _fit_window() -> void:
	if settings.fullscreen or DisplayServer.window_get_size() != Vector2i(1920, 1080):
		return
	var free := DisplayServer.screen_get_usable_rect()
	var scale := minf(minf(free.size.x / 1920.0, free.size.y / 1080.0), 1.0) * 0.96
	var want := Vector2i(int(1920.0 * scale), int(1080.0 * scale))
	DisplayServer.window_set_size(want)
	DisplayServer.window_set_position(free.position + (free.size - want) / 2)


func _apply_settings() -> void:
	sfx.set_volumes(settings.master, settings.effects, settings.music)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	stage.apply_quality(settings.quality)
	for view in views:
		view.apply_quality(settings.quality)
		view.shake_scale = settings.shake
		view.set_marks(settings.strong_marks)
		view.set_flash(0.2 if settings.reduce_flash else 1.0)


func _on_settings_changed() -> void:
	_apply_settings()
	settings.save()


func _on_joy_changed(id: int, connected: bool) -> void:
	if connected:
		devices.append(Devices.make_gamepad(id))
		return
	for d in devices:
		if d.kind != Devices.GAMEPAD or d.id != id:
			continue
		devices.erase(d)
		var seat := seats.find(d)
		if seat >= 0:
			seats[seat] = null
			if not attract:
				bots[seat] = Bot.new(round.players[seat], round, settings.bot_level, _seed * 31 + seat + 1)
				views[seat].set_caption("BOT  %s" % BOT_NAMES[settings.bot_level])
			if state == LOBBY:
				_sync_lobby_plaques()
				screens.refresh_lobby(_lobby_hint())
		return


# ---- flow -----------------------------------------------------------------

func _setup_native_menu() -> void:
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		return
	if not Engine.has_singleton("NativeMenu") or not NativeMenu.has_feature(NativeMenu.FEATURE_GLOBAL_MENU):
		return
	var bar := MenuBar.new()
	bar.prefer_global_menu = true
	bar.size = Vector2.ZERO
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)

	var game_menu := PopupMenu.new()
	game_menu.name = "Game"
	game_menu.add_item("Lobby", 1, KEY_MASK_META | KEY_L)
	game_menu.add_item("Pause / Resume", 2, KEY_MASK_META | KEY_P)
	game_menu.add_item("Restart Match", 3, KEY_MASK_META | KEY_R)
	game_menu.add_separator()
	game_menu.add_item("Settings…", 4, KEY_MASK_META | KEY_COMMA)
	game_menu.id_pressed.connect(_on_game_menu)
	bar.add_child(game_menu)

	var view_menu := PopupMenu.new()
	view_menu.name = "View"
	view_menu.add_item("Toggle Full Screen", 1, KEY_MASK_META | KEY_MASK_CTRL | KEY_F)
	view_menu.id_pressed.connect(_on_view_menu)
	bar.add_child(view_menu)

	var help_menu := PopupMenu.new()
	help_menu.name = "Help"
	help_menu.add_item("How to Play", 1, KEY_MASK_META | KEY_SLASH)
	help_menu.id_pressed.connect(_on_help_menu)
	bar.add_child(help_menu)


func _on_game_menu(id: int) -> void:
	match id:
		1:
			_enter_lobby()
		2:
			_toggle_pause_shortcut()
		3:
			_restart_shortcut()
		4:
			_open_settings_shortcut()


func _on_view_menu(id: int) -> void:
	if id == 1:
		_toggle_fullscreen()


func _on_help_menu(id: int) -> void:
	if id == 1:
		_open_help_shortcut()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if state == PLAYING and not paused and _has_human_player():
			_set_paused(true)


func _has_human_player() -> bool:
	for s in seats:
		if s != null:
			return true
	return false


func _keyboard_seat_count() -> int:
	var n := 0
	for s in seats:
		if s != null and s.kind == Devices.KEYBOARD:
			n += 1
	return n


func _toggle_fullscreen() -> void:
	settings.fullscreen = not settings.fullscreen
	screens.sync_fullscreen(settings.fullscreen)
	_on_settings_changed()


func _toggle_pause_shortcut() -> void:
	if state in [PLAYING, ROUND_END, MATCH_END]:
		_set_paused(not paused)


func _restart_shortcut() -> void:
	if state in [PLAYING, ROUND_END, MATCH_END]:
		_start_match()


func _open_settings_shortcut() -> void:
	if screens.mode() == "settings":
		return
	if state == TITLE:
		screens.show_settings(settings, "title")
	elif state == LOBBY:
		screens.show_settings(settings, "lobby")
	elif state in [PLAYING, ROUND_END, MATCH_END]:
		if not paused:
			_set_paused(true)
		screens.show_settings(settings, "pause")


func _open_help_shortcut() -> void:
	if screens.mode() == "help":
		return
	if state == TITLE:
		screens.show_help("title")
	elif state == LOBBY:
		screens.show_help("lobby")
	elif state in [PLAYING, ROUND_END, MATCH_END]:
		if not paused:
			_set_paused(true)
		screens.show_help("pause")


func _sync_lobby_plaques() -> void:
	if state != LOBBY:
		return
	for i in 4:
		var caption: String = seats[i].title.to_upper() if seats[i] != null else "BOT  %s" % BOT_NAMES[settings.bot_level]
		views[i].set_caption(caption)


func _on_lobby_seat_clicked(seat: int) -> void:
	if state != LOBBY or seat < 0 or seat >= 4:
		return
	if seats[seat] != null:
		seats[seat] = null
		sfx.play("ui_back")
	else:
		for d in devices:
			if not seats.has(d):
				seats[seat] = d
				sfx.play("ui_ok")
				break
	_sync_lobby_plaques()
	screens.refresh_lobby(_lobby_hint())


func _on_rematch_pressed() -> void:
	if state == MATCH_END:
		_start_match()


func _enter_title() -> void:
	state = TITLE
	paused = false
	seats = [null, null, null, null]
	if round == null or not attract or round.state == Round.OVER:
		_start_round(true)
	else:
		for i in 4:
			views[i].set_caption(Palette.SEAT_NAMES[i].to_upper())
	screens.show_title(settings)
	screens.set_hud("")


func _enter_lobby() -> void:
	state = LOBBY
	paused = false
	for d in devices:
		Devices.poll(d)
	if round == null or not attract or round.state == Round.OVER:
		_start_round(true)
	settings.save()
	_sync_lobby_plaques()
	screens.show_lobby(settings, seats, _lobby_hint())
	screens.set_hud("")


func _lobby_hint() -> String:
	var lines: Array[String] = []
	var kb_count := _keyboard_seat_count()
	for d in seats:
		if d != null:
			if d.kind == Devices.KEYBOARD and kb_count == 1:
				lines.append("Keyboard (Solo):  %s" % Devices.SOLO_HELP)
			else:
				lines.append("%s:  %s" % [d.title, d.help])
	lines.append("Enter or Start begins the match   ·   Swap leaves seat   ·   Esc or B goes back")
	return "\n".join(lines)


func _start_match() -> void:
	settings.save()
	contest = Match.new()
	contest.reset(Settings.TARGETS[settings.target_index])
	state = PLAYING
	paused = false
	_start_round(false)
	screens.hide_all()


## Starts a round. Behind the menus the hall keeps playing a bot round.
func _start_round(p_attract: bool) -> void:
	attract = p_attract
	_seed = _fixed_seed if _fixed_seed >= 0 else _rng.randi()
	round = Round.new()
	round.setup(_seed)
	bots = []
	_last_clear = {}
	_watch = []
	_count_shown = 0
	_tide_shown = false
	for i in 4:
		var caption := Palette.SEAT_NAMES[i].to_upper()
		var score := 0
		if attract:
			bots.append(Bot.new(round.players[i], round, Bot.NORMAL, _seed * 31 + i + 1))
		elif seats[i] != null:
			caption = seats[i].title.to_upper()
			bots.append(null)
			score = contest.scores[i]
		else:
			caption = "BOT  %s" % BOT_NAMES[settings.bot_level]
			bots.append(Bot.new(round.players[i], round, settings.bot_level, _seed * 31 + i + 1))
			score = contest.scores[i]
		views[i].bind(round.players[i], caption, score)
		_watch.append([0, 0])


func _set_paused(value: bool) -> void:
	if state == TITLE or state == LOBBY:
		return
	paused = value
	if paused:
		screens.show_pause(settings)
	elif state == ROUND_END or state == MATCH_END:
		_show_standings("Enter or A returns to the lobby" if state == MATCH_END else "")
	else:
		screens.hide_all()


func _on_round_over(ranks: Array[int]) -> void:
	for view in views:
		view.refresh()
		view.status_label.visible = false
		view.clear_foiled()
	if attract:
		_attract_timer = 5.0
		return
	contest.record(ranks)
	for i in 4:
		views[i].set_score(contest.scores[i])
	state = ROUND_END
	_result_timer = 10.0
	var winner: int = ranks.find(1)
	sfx.play("win", winner, -2.0)
	_result_heading = "%s TAKES THE ROUND" % Palette.SEAT_NAMES[winner].to_upper()
	_show_standings("")
	screens.set_hud("")


func _show_standings(hint: String) -> void:
	var rows: Array = []
	for seat: int in contest.standings():
		var gain: int = Defs.POINTS_BY_RANK[contest.last_ranks[seat]]
		var p = round.players[seat]
		var stats := "%d %s (+%d)   ·   %dL  %dS" % [
			contest.scores[seat],
			"pt" if contest.scores[seat] == 1 else "pts",
			gain,
			p.lines,
			p.sent,
		]
		rows.append(["%d.  %s" % [rows.size() + 1, Palette.SEAT_NAMES[seat]], stats, seat])
	screens.show_results(_result_heading, contest.target, rows, hint)


func _after_results() -> void:
	if state == ROUND_END:
		if contest.finished():
			state = MATCH_END
			var champion: int = contest.champion()
			sfx.play("win", champion, 0.0)
			_result_heading = "%s WINS THE MATCH" % Palette.SEAT_NAMES[champion].to_upper()
			_show_standings("Enter or A for lobby   ·   R for rematch")
		else:
			state = PLAYING
			_start_round(false)
			screens.hide_all()
	elif state == MATCH_END:
		_enter_lobby()


func _physics_process(_delta: float) -> void:
	if round == null:
		return
	var solo_kb := state == PLAYING and _keyboard_seat_count() == 1
	for d in devices:
		Devices.poll(d, solo_kb and seats.has(d))
	if state == LOBBY:
		_lobby_input()
	elif state == PLAYING or state == ROUND_END or state == MATCH_END:
		for d in devices:
			if d.pause_pressed:
				_set_paused(not paused)
				break
		if paused:
			return
	if paused:
		return
	if state == PLAYING or state == TITLE or state == LOBBY:
		for n in _speed:
			_step_round()


func _lobby_input() -> void:
	var changed := false
	for d in devices:
		if d.join_pressed and not seats.has(d):
			var free: int = seats.find(null)
			if free >= 0:
				seats[free] = d
				sfx.play("ui_ok")
				changed = true
		elif d.back_pressed and seats.has(d):
			seats[seats.find(d)] = null
			sfx.play("ui_back")
			changed = true
		elif d.pause_pressed and d.kind == Devices.GAMEPAD:
			_start_match()
			return
	if changed:
		_sync_lobby_plaques()
		screens.refresh_lobby(_lobby_hint())


func _step_round() -> void:
	var pads: Array = []
	for i in 4:
		pads.append(bots[i].poll() if bots[i] != null else seats[i].pad)
	round.step(pads)
	for e: Dictionary in round.events:
		_on_event(e)
	round.events.clear()
	_sounds_of_play()


## Clicks for a human player's moves and the sound of a piece being set.
func _sounds_of_play() -> void:
	if attract:
		return
	for i in 4:
		if bots[i] != null:
			continue
		var p = round.players[i]
		var w = p.well
		var seen: Array = _watch[i]
		if w.has_piece and p.clear_timer == 0:
			if w.rot != seen[1]:
				sfx.play("turn", i, -14.0)
			elif w.px != seen[0]:
				sfx.play("tick", i, -17.0)
		seen[0] = w.px
		seen[1] = w.rot
		if seen.size() < 3:
			seen.append(p.pieces)
		elif p.pieces != seen[2]:
			seen[2] = p.pieces
			if p.pieces > 0:
				sfx.play("drop" if seats[i].pad.hard else "set", i, -9.0)


func _on_event(e: Dictionary) -> void:
	var quiet := attract
	match e.type:
		"go":
			_count_shown = 4
			if not quiet:
				sfx.play("go")
				screens.flash_center("GO", 0.8)
		"spawn":
			views[e.player].refresh()
			views[e.player].snap_piece()
		"swap":
			views[e.player].refresh()
			views[e.player].snap_piece()
			if not quiet:
				sfx.play("swap", e.player, -8.0)
		"clear":
			views[e.player].refresh()
			var rows: Array = e.rows
			_last_clear[e.player] = rows
			for y: int in rows:
				if y < Defs.WELL_H:
					fx.burst(views[e.player].row_position(y), 2.0, Palette.GLASS[e.color], 9)
			if not quiet:
				sfx.play("shatter%d" % mini(rows.size(), 4), e.player, -3.0, 1.0 + 0.06 * mini(round.players[e.player].combo - 1, 5))
		"volley":
			views[e.from].refresh()
			var color: Color = Palette.GLASS[e.color]
			var rows: Array = _last_clear.get(e.from, [0])
			var middle := 0
			for r: int in rows:
				middle += r
			middle = int(float(middle) / maxf(rows.size(), 1.0))
			var from: Vector3 = views[e.from].row_position(mini(middle, Defs.WELL_H - 1))
			for s: Array in e.shares:
				var to: Vector3 = views[s[0]].tray_position(round.players[s[0]].tray_rows() + s[1] * 0.5)
				fx.volley(from, 2.0, to, color, s[1])
			if e.cancelled > 0:
				fx.deflect(views[e.from].tray_position(round.players[e.from].tray_rows()), color, e.cancelled)
				if not quiet:
					sfx.play("deflect", e.from, -8.0)
			if e.sent > 0 and not quiet:
				sfx.play("whoosh", e.from, -5.0)
		"cullet":
			views[e.player].refresh()
			views[e.player].jolt(e.rows)
			if e.from >= 0:
				views[e.player].show_foiled(e.rows, e.from)
			_shake += 0.04 * e.rows
			if not quiet:
				sfx.play("land", e.player, -4.0 + minf(e.rows, 6) * 0.5)
				if e.from >= 0 and e.rows >= 2:
					sfx.play("foiled", e.player, -9.0 + minf(e.rows, 6) * 0.9, 1.0 - 0.03 * minf(e.rows, 6))
		"tide":
			for view in views:
				view.refresh()
				view.jolt(1)
			_shake += 0.2
			if not quiet:
				sfx.play("tide", -1, -4.0)
				if not _tide_shown:
					_tide_shown = true
					screens.flash_center("THE TIDE RISES", 1.6)
		"out":
			for view in views:
				view.refresh()
			views[e.player].set_out(e.rank)
			views[e.player].hold_foiled()
			var colors: Array = []
			var w = round.players[e.player].well
			for i in Defs.WELL_W * Defs.WELL_H:
				colors.append(Palette.GLASS[w.cells[i]] if w.cells[i] != Defs.EMPTY else Palette.seat_color(e.player) * 0.4)
			fx.shatter_window(Vector3(Layout.window_x(e.player) - 1.0, Layout.SILL, Layout.GLASS_Z), Layout.CELL, Defs.WELL_W, Defs.WELL_H, colors)
			_shake += 0.7
			if not quiet:
				sfx.play("out", e.player)
				screens.flash_center("%s SHATTERED" % Palette.SEAT_NAMES[e.player].to_upper(), 1.4)
		"round_over":
			_on_round_over(e.ranks)


func _process(delta: float) -> void:
	if round == null:
		return
	_frame += 1
	_shake = move_toward(_shake, 0.0, delta * 2.2)
	var amount := minf(_shake, 1.5) * 0.012 * settings.shake
	stage.camera.h_offset = _rng.randf_range(-amount, amount)
	stage.camera.v_offset = _rng.randf_range(-amount, amount)
	if paused:
		pass
	elif state == PLAYING:
		_update_hud()
	elif state == ROUND_END:
		_result_timer -= delta * _speed
		if contest.finished():
			screens.set_hint("Enter or A for the result")
		else:
			screens.set_hint("Next round in %d" % ceili(maxf(_result_timer, 0.0)))
		if _result_timer <= 0.0:
			_after_results()
	elif attract and round.state == Round.OVER:
		_attract_timer -= delta
		if _attract_timer <= 0.0:
			_start_round(true)
	if _shot_path != "" and _frame >= _shot_frame:
		var path := _shot_path
		_shot_path = ""
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		await _quit()
	elif _shots_prefix != "" and _shot_frames.has(_frame):
		var path := "%s_%04d.png" % [_shots_prefix, _frame]
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		print("shot %s at frame %d, %.0f fps, state %d" % [path, _frame, Engine.get_frames_per_second(), state])


func _update_hud() -> void:
	if round.state == Round.COUNTDOWN:
		var n := 3 - round.tick / COUNT_TICKS
		if n != _count_shown and n >= 1:
			_count_shown = n
			sfx.play("count")
			screens.flash_center(str(n), 0.9)
	var first := Defs.TIDE_START_TICKS + Defs.TIDE_FIRST_GAP_TICKS
	var tide := "TIDE WAVE %d" % maxi(round.tide_count, 1)
	var urgent := true
	if round.play_ticks < first:
		var left := ceili((first - round.play_ticks) / 60.0)
		tide = "TIDE IN %d:%02d" % [left / 60, left % 60]
		urgent = left <= 10
	screens.set_hud_parts("ROUND %d" % (contest.rounds_played + 1), "FIRST TO %d" % contest.target, tide, urgent)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var is_fullscreen_key: bool = (
			event.physical_keycode == KEY_F11
			or (event.physical_keycode == KEY_F and event.meta_pressed and event.ctrl_pressed)
			or (event.physical_keycode == KEY_ENTER and event.alt_pressed)
		)
		if is_fullscreen_key:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_COMMA and event.meta_pressed:
			_open_settings_shortcut()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_P and event.meta_pressed:
			_toggle_pause_shortcut()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_R and event.meta_pressed:
			_restart_shortcut()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_ESCAPE and (screens.mode() == "" or screens.mode() == "results") and state in [PLAYING, ROUND_END, MATCH_END]:
			_set_paused(true)
			get_viewport().set_input_as_handled()


# ---- development ----------------------------------------------------------

func _show_menu_shot() -> void:
	match _menu_shot:
		"title":
			_enter_title()
		"lobby":
			_enter_lobby()
			seats[0] = devices[0]
			seats[2] = devices[4] if devices.size() > 4 else null
			_sync_lobby_plaques()
			screens.refresh_lobby(_lobby_hint())
		"help":
			_enter_title()
			screens.show_help("title")
		"settings":
			_enter_title()
			screens.show_settings(settings, "title")
		"pause":
			_start_match()
			_set_paused(true)
