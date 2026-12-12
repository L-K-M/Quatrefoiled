extends Node3D
## Quatrefoiled: match flow, input, and the glue between rules, view and sound.

const Defs = preload("res://src/core/defs.gd")
const Round = preload("res://src/core/round.gd")
const Match = preload("res://src/core/match.gd")
const Bot = preload("res://src/core/bot.gd")
const Devices = preload("res://src/game/devices.gd")
const TapLatch = preload("res://src/game/tap_latch.gd")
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
const STANDINGS_DELAY := 2.0       # seconds the end of a round stays in view before the standings
const CHOOSE_HINT := "Arrows choose   ·   Enter or A confirms"
const MIN_WINDOW := Vector2i(960, 540)
const DESIGN_SIZE := Vector2i(1920, 1080)   # the window size the project asks for
const BACKGROUND_FPS := 20         # frame rate while another app has the focus
const POINTER_IDLE := 1.5          # seconds without mouse motion before play hides the pointer
const FAST_FORWARD := 6            # ticks per tick while the bots' end game is sped up
const RESUME_TICKS := 90           # a short count before play continues after a pause
const COUNT_RESUME_STEP := 30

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
var _lean := 0.0
var _lean_seat := -1
var _shake_time := 0.0
var _shake_noise := FastNoiseLite.new()
var _result_timer := 0.0
var _standings_delay := 0.0
var _ko_beat_timer := 0.0
var _pending_round_ranks: Array[int] = []
var _attract_timer := 0.0
var _last_clear := {}
var _watch: Array = []
var _count_shown := 0
var _background := false
var _focus_fps := 0
var _pointer_idle := 0.0
var _mode_settle: Timer
var _fast_forward := false
var _resume_ticks := 0
var _tide_shown := false
var _result_heading := ""
var _final_foiled := ""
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
var _debug_callout := ""


func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_quit)
	_rng.randomize()
	_shake_noise.frequency = 1.0
	_shake_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_shake_noise.seed = 12345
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
	screens.sfx = sfx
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
	screens.lobby_cancel.connect(_on_lobby_cancel)
	screens.seat_clicked.connect(_on_lobby_seat_clicked)
	for i in 4:
		var view := WindowView.new()
		add_child(view)
		view.setup(i)
		views.append(view)
	devices = Devices.scan()
	add_child(TapLatch.new(devices, _solo_keyboard))
	Devices.bind_menu_buttons()
	Input.joy_connection_changed.connect(_on_joy_changed)
	_setup_native_menu()
	_start_round(true)
	_apply_settings()
	_fit_window()
	_mode_settle = Timer.new()
	_mode_settle.one_shot = true
	_mode_settle.wait_time = 0.5
	_mode_settle.timeout.connect(_sync_fullscreen_setting)
	add_child(_mode_settle)
	get_window().size_changed.connect(_on_window_size_changed)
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
	if _debug_callout != "":
		# look-dev: seat:sent:combo:target[,seat:sent:combo:target...], attack
		# callouts above windows and target frames on them, round held still
		if _speed == 1:
			_speed = 0
		for item in _debug_callout.split(","):
			var parts := item.split(":")
			var seat := int(parts[0])
			var text := "+%s" % parts[1]
			if int(parts[2]) >= 2:
				text = "CHAIN x%s  %s" % [parts[2], text]
			views[seat].show_callout(text, Palette.seat_color(seat))
			views[int(parts[3])].show_target(Palette.seat_color(seat))


## Stops the sound first, so that the audio server has let go of what was
## playing by the time the engine shuts down.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	set_process(false)
	set_physics_process(false)
	_stop_rumble()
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
		elif arg.begins_with("--callout="):
			_debug_callout = arg.substr(10)


## A windowed game opens at 16:9, as large as the screen's free area allows.
## When the screen has no room for the 1920x1080 the project asks for, the
## system shrinks the window to the free area (macOS opens it zoomed, other
## systems clamp it) and its shape is lost, so that is refitted too. Any
## other size was chosen (--resolution) and is kept.
func _fit_window() -> void:
	if Engine.is_embedded_in_editor():
		return
	if settings.window_mode == 2:
		get_window().min_size = MIN_WINDOW
		return
	var free := DisplayServer.screen_get_usable_rect()
	if free.size.x <= 0 or free.size.y <= 0:
		return
	var size := DisplayServer.window_get_size()
	# Zoomed by the system only when 1920x1080 had no room; a window zoomed
	# on a screen that has room was asked for (--maximized) and is kept.
	var zoomed := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED and _no_room(free)
	if size != DESIGN_SIZE and not zoomed and not _squeezed(free):
		get_window().min_size = MIN_WINDOW.min(size)
		return
	if zoomed:
		# Leaving the zoomed state is animated by the system and would undo a
		# size set before it ends, so wait until the window has kept one size
		# for a moment, whatever the frame rate. A window still changing after
		# a second (an unusual animation, or someone dragging it) is left as
		# it is rather than fought over.
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var start := Time.get_ticks_msec()
		var still_since := start
		var last := DisplayServer.window_get_size()
		var settled := false
		while Time.get_ticks_msec() - start < 1000:
			await get_tree().process_frame
			var now := DisplayServer.window_get_size()
			if now != last or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				still_since = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - still_since >= 150:
				settled = true
				break
			last = now
		if not settled or _quitting or settings.window_mode == 2 or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
			return
	# The free area has to hold the title bar and borders too. The position
	# set is that of the content, which sits inset from the window's corner.
	var frame := DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
	var inset := DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()
	var room := Vector2(free.size - frame)
	var scale := minf(minf(room.x / DESIGN_SIZE.x, room.y / DESIGN_SIZE.y) * 0.96, 1.0)
	var want := Vector2i(int(DESIGN_SIZE.x * scale), int(DESIGN_SIZE.y * scale))
	get_window().min_size = MIN_WINDOW.min(want)
	DisplayServer.window_set_size(want)
	DisplayServer.window_set_position(free.position + (free.size - want - frame) / 2 + inset)


## The system shrank the 1920x1080 window to fit the free area: on every
## axis where that size (with the title bar and borders) does not fit, the
## window's frame now fills the free area, and on the others the window kept
## the size asked for. A size chosen with --resolution that fits is never
## mistaken for that.
func _squeezed(free: Rect2i) -> bool:
	var size := DisplayServer.window_get_size()
	var outer := DisplayServer.window_get_size_with_decorations()
	var asked := DESIGN_SIZE + outer - size
	var overflows := false
	for axis in 2:
		if asked[axis] > free.size[axis]:
			overflows = true
			if outer[axis] < free.size[axis] - 2:
				return false
		elif absi(size[axis] - DESIGN_SIZE[axis]) > 2:
			return false
	return overflows


## 1920x1080, with the title bar and borders, does not fit the free area.
func _no_room(free: Rect2i) -> bool:
	var asked := DESIGN_SIZE + DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
	return asked.x > free.size.x or asked.y > free.size.y


func _apply_settings() -> void:
	sfx.set_volumes(settings.master, settings.effects, settings.music)
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.window_mode == 2 else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, settings.window_mode == 1)
	if settings.window_mode == 1:
		# a borderless window has no frame to move or resize it, so fill the screen
		var free := DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(free.position)
		DisplayServer.window_set_size(free.size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = Settings.FPS_CAPS[settings.fps_cap]
	stage.apply_quality(settings.quality)
	stage.flare_scale = 0.35 if settings.reduce_flash else 1.0
	stage.apply_render_scale(settings.render_scale)
	for view in views:
		view.apply_quality(settings.quality)
		view.shake_scale = settings.shake
		view.set_marks(settings.strong_marks)
		view.set_flash(0.2 if settings.reduce_flash else 1.0)


func _on_settings_changed() -> void:
	_apply_settings()
	settings.save()
	if state == LOBBY:
		_sync_lobby_plaques()


## macOS reports a window's new size before its new mode while it goes in
## or out of full screen, so the mode is compared once the window has
## settled.
func _on_window_size_changed() -> void:
	_mode_settle.start()


## The window went full screen (or left it) by other means, such as the
## green button: keep the Fullscreen setting in step with it.
func _sync_fullscreen_setting() -> void:
	if settings == null:
		return
	var mode := DisplayServer.window_get_mode()
	var fullscreen := mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if fullscreen == (settings.window_mode == 2):
		return
	settings.window_mode = 2 if fullscreen else 0
	if screens != null:
		screens.sync_window_mode(settings.window_mode)
	settings.save()


## A short shake on the pad in this seat, when there is one.
func _rumble(seat: int, weak: float, strong: float, seconds: float) -> void:
	if attract or not settings.rumble:
		return
	if seat < 0 or seat >= seats.size():
		return
	var d = seats[seat]
	if d == null or d.kind != Devices.GAMEPAD:
		return
	Input.start_joy_vibration(d.id, weak, strong, seconds)


## Shakes every gamepad seat, for events that belong to the whole hall.
func _rumble_all(weak: float, strong: float, seconds: float) -> void:
	for i in 4:
		_rumble(i, weak, strong, seconds)


## Stops any shake, so a pad does not buzz on after a pause or a quit.
func _stop_rumble() -> void:
	for i in 4:
		var d = seats[i]
		if d != null and d.kind == Devices.GAMEPAD:
			Input.stop_joy_vibration(d.id)


func _on_joy_changed(id: int, connected: bool) -> void:
	if connected:
		for d in devices:
			if d.kind == Devices.GAMEPAD and d.id == id:
				return
		devices.append(Devices.make_gamepad(id, Devices.next_pad_number(devices)))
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

func _sync_visual_pause() -> void:
	fx.paused = paused
	screens.set_hud_paused(paused)
	for view in views:
		view.paused = paused


func _enter_title() -> void:
	state = TITLE
	paused = false
	_sync_visual_pause()
	seats = [null, null, null, null]
	if round == null or not attract or round.state == Round.OVER:
		_start_round(true)
	for view in views:
		view.set_caption("")
	screens.show_title(settings)
	screens.set_hud("")


func _enter_lobby() -> void:
	state = LOBBY
	paused = false
	_sync_visual_pause()
	# A button that opened the lobby must be released before it can join.
	for d in devices:
		Devices.flush(d)
	if round == null or not attract or round.state == Round.OVER:
		_start_round(true)
	settings.save()
	_sync_lobby_plaques()
	screens.show_lobby(settings, seats, _lobby_hint())
	screens.set_hud("")


func _sync_lobby_plaques() -> void:
	for i in seats.size():
		var caption: String = seats[i].title.to_upper() if seats[i] != null else "BOT  %s" % BOT_NAMES[settings.bot_level]
		views[i].set_caption(caption)


func _on_lobby_seat_clicked(seat: int) -> void:
	if state != LOBBY or seat < 0 or seat >= seats.size():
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


func _keyboard_seat_count() -> int:
	var count := 0
	for d in seats:
		if d != null and d.kind == Devices.KEYBOARD:
			count += 1
	return count


func _solo_keyboard() -> Devices.Device:
	if state == PLAYING and _keyboard_seat_count() == 1:
		for d in seats:
			if d != null and d.kind == Devices.KEYBOARD:
				return d
	return null


func _lobby_hint() -> String:
	var lines: Array[String] = []
	var keyboard_count := _keyboard_seat_count()
	for d in seats:
		if d != null:
			if d.kind == Devices.KEYBOARD and keyboard_count == 1:
				lines.append("Keyboard (Solo):  %s" % Devices.SOLO_HELP)
				continue
			# read the keyboard's labels now: the input source may have changed
			var help: String = Devices.layout_help(d.keys) if d.kind == Devices.KEYBOARD else d.help
			var label: String = d.title
			if d.kind == Devices.GAMEPAD:
				var joy_name := Input.get_joy_name(d.id)
				if joy_name != "":
					label = "%s (%s)" % [d.title, joy_name]
			lines.append("%s:  %s" % [label, help])
	lines.append("Enter or Start begins the match   ·   Swap or B leaves your seat   ·   Esc goes back")
	return "\n".join(lines)


func _start_match() -> void:
	settings.save()
	contest = Match.new()
	contest.reset(Settings.TARGETS[settings.target_index])
	state = PLAYING
	paused = false
	_sync_visual_pause()
	_start_round(false)
	screens.hide_all()


## Starts a round. Behind the menus the hall keeps playing a bot round.
func _start_round(p_attract: bool) -> void:
	attract = p_attract
	if not attract:
		# a press that started the match or the round (a second Start, or P)
		# does not carry into it
		var solo := _solo_keyboard()
		for d in devices:
			Devices.flush(d, d == solo)
	_resume_ticks = 0
	_seed = _fixed_seed if _fixed_seed >= 0 else _rng.randi()
	round = Round.new()
	round.setup(_seed)
	bots = []
	_last_clear = {}
	_watch = []
	_count_shown = 0
	_tide_shown = false
	_final_foiled = ""
	for i in 4:
		var caption := ""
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
		# Seed the move watcher with the piece already on the table, so the first
		# tick of a round does not read as a move and click.
		var w = round.players[i].well
		_watch.append([w.px, w.rot, round.players[i].pieces, w.pid])


func _set_paused(value: bool) -> void:
	if state == TITLE or state == LOBBY:
		return
	if paused and not value:
		_hold_for_resume()
	paused = value
	_sync_visual_pause()
	if paused:
		_stop_rumble()
		screens.show_pause(settings)
	elif state == ROUND_END and _standings_delay > 0.0:
		screens.hide_all()
	elif state == ROUND_END or state == MATCH_END:
		_show_standings(CHOOSE_HINT if state == MATCH_END else "", false)
	else:
		screens.hide_all()


func _on_round_over(ranks: Array[int]) -> void:
	_ko_beat_timer = 0.0
	_pending_round_ranks = []
	for i in views.size():
		views[i].refresh()
		stage.set_foil_state(i, ranks[i] == 1, 0.0, ranks[i] == 1)
	if attract:
		_clear_window_labels()
		_attract_timer = 5.0
		return
	contest.record(ranks, round.players)
	for i in 4:
		views[i].set_score(contest.scores[i])
	state = ROUND_END
	_result_timer = 10.0
	# The last shatter, its placing and any FOILED stay readable for a moment
	# before the standings cover the windows.
	_standings_delay = STANDINGS_DELAY
	var winner: int = ranks.find(1)
	sfx.play("win", winner, -2.0)
	_result_heading = "%s TAKES THE ROUND" % Palette.SEAT_NAMES[winner].to_upper()
	screens.set_hud("")


func _clear_window_labels() -> void:
	for view in views:
		view.status_label.visible = false
		view.clear_foiled()


## Placings and points, with what each glazier did: in the round just
## played, or over the whole match at its end, followed by its honours.
func _show_standings(hint: String, fresh := true) -> void:
	var rows: Array = []
	var whole := state == MATCH_END
	for seat: int in contest.standings():
		var gain: int = Defs.POINTS_BY_RANK[contest.last_ranks[seat]]
		var p = round.players[seat]
		var figures := [contest.rows[seat], contest.sent[seat], contest.broken[seat]] if whole else [p.lines, p.sent, p.deflected]
		rows.append(["%d.  %s" % [rows.size() + 1, Palette.SEAT_NAMES[seat]],
			"%d %s   (+%d)" % [contest.scores[seat], "pt" if contest.scores[seat] == 1 else "pts", gain],
			"%d %s  ·  %d sent  ·  %d broken" % [figures[0], "row" if figures[0] == 1 else "rows", figures[1], figures[2]]])
	var honours: Array = []
	if whole:
		for award: Array in contest.awards():
			var rows_word := "row" if award[2] == 1 else "rows"
			var amount: String = ["%d " + rows_word, "%d " + rows_word + " broken", "%d in a row"][["Most cullet sent", "Best defence", "Longest chain"].find(award[0])] % award[2]
			honours.append("%s   ·   %s, %s" % [award[0], Palette.SEAT_NAMES[award[1]], amount])
	var actions: Array = []
	if state == MATCH_END:
		actions = [
			{"label": "Rematch", "action": func(): _start_match()},
			{"label": "Back to lobby", "action": func(): _enter_lobby()},
		]
	screens.show_results(_result_heading, contest.target, rows, hint, honours, fresh, actions)
	if state == ROUND_END and _final_foiled != "":
		screens.add_results_detail(_final_foiled)


func _after_results() -> void:
	if state == ROUND_END:
		if contest.finished():
			state = MATCH_END
			var champion: int = contest.champion()
			sfx.play("win", champion, 0.0)
			_result_heading = "%s WINS THE MATCH" % Palette.SEAT_NAMES[champion].to_upper()
			_show_standings(CHOOSE_HINT)
		else:
			state = PLAYING
			_start_round(false)
			screens.hide_all()
	elif state == MATCH_END:
		_enter_lobby()


# ---- the game loop ----------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if round == null:
		return
	var solo := _solo_keyboard()
	for d in devices:
		Devices.poll(d, d == solo)
	if state == LOBBY and screens.mode() == "lobby":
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
	if _resume_ticks > 0 and state == PLAYING:
		_count_resume()
		return
	if state == PLAYING or state == TITLE or state == LOBBY:
		_fast_forward = _fast_forward_ready() and _fast_forward_held()
		for n in _speed * (FAST_FORWARD if _fast_forward else 1):
			_step_round()


## Once every human is out of the round, the bots' end game can be sped up
## instead of watched at full length.
func _fast_forward_ready() -> bool:
	if state != PLAYING or paused or attract or round == null or round.state != Round.PLAYING:
		return false
	if screens.mode() != "":
		return false
	var alive := 0
	for i in 4:
		if round.players[i].alive:
			if seats[i] != null:
				return false
			alive += 1
	return alive >= 2


## Enter, keypad Enter or A on any gamepad. Space is Keyboard A's drop key.
func _fast_forward_held() -> bool:
	if Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER):
		return true
	for d in devices:
		if d.kind == Devices.GAMEPAD and Input.is_joy_button_pressed(d.id, JOY_BUTTON_A):
			return true
	return false


func _update_fast_forward_hint() -> void:
	screens.set_play_hint("Hold Enter or A to fast-forward" if _fast_forward_ready() else "")
## Play continues after a short count, so that everyone has their hands back
## on the controls, and a button still held from the menu (Space or A on
## Resume, B to leave the menu) is not taken as a new press in the game:
## every device starts again from what is held now.
func _hold_for_resume() -> void:
	var solo := _solo_keyboard()
	for d in devices:
		Devices.flush(d, d == solo)
	if state == PLAYING and round != null and round.state == Round.PLAYING:
		_resume_ticks = RESUME_TICKS


func _count_resume() -> void:
	if _resume_ticks % COUNT_RESUME_STEP == 0:
		sfx.play("count")
		screens.flash_center(str(_resume_ticks / COUNT_RESUME_STEP), 0.45)
	_resume_ticks -= 1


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


## Gamepad B in the lobby: leave your own seat, or go back only when no one is seated.
func _on_lobby_cancel(device_id: int) -> void:
	if state != LOBBY:
		return
	for i in seats.size():
		var d = seats[i]
		if d != null and d.kind == Devices.GAMEPAD and d.id == device_id:
			seats[i] = null
			sfx.play("ui_back")
			_sync_lobby_plaques()
			screens.refresh_lobby(_lobby_hint())
			return
	if seats.count(null) == seats.size():
		_enter_title()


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
## `pid` identifies the piece in play: a spawn or a swap changes it, so those
## ticks never masquerade as a move.
func _sounds_of_play() -> void:
	if attract:
		return
	for i in 4:
		if bots[i] != null:
			continue
		var p = round.players[i]
		var w = p.well
		var seen: Array = _watch[i]      # [px, rot, pieces, pid]
		var fresh: bool = w.pid != seen[3]
		if w.has_piece and p.clear_timer == 0 and not fresh:
			if w.rot != seen[1]:
				sfx.play("turn", i, -14.0)
			elif w.px != seen[0]:
				sfx.play("tick", i, -17.0)
		seen[0] = w.px
		seen[1] = w.rot
		seen[3] = w.pid
		if p.pieces != seen[2]:
			seen[2] = p.pieces
			if p.pieces > 0:
				sfx.play("drop" if seats[i].pad.hard else "set", i, -9.0)
				_rumble(i, 0.08, 0.0, 0.03)


func _on_event(e: Dictionary) -> void:
	var quiet := attract
	# fast-forward keeps only the shatter of a whole window audible
	var hushed := quiet or _fast_forward
	match e.type:
		"go":
			_count_shown = 4
			if not quiet:
				sfx.play("go")
				screens.flash_center("GO", 0.8)
			_rumble_all(0.15, 0.0, 0.1)
		"spawn":
			views[e.player].refresh()
			views[e.player].snap_piece()
		"swap":
			views[e.player].refresh()
			views[e.player].snap_piece()
			if not hushed:
				sfx.play("swap", e.player, -8.0)
		"clear":
			views[e.player].refresh()
			var rows: Array = e.rows
			_last_clear[e.player] = rows
			var hit: int = mini(rows.size(), 4)
			_rumble(e.player, 0.15 + 0.08 * hit, 0.0, 0.06 + 0.04 * hit)
			for y: int in rows:
				if y < Defs.WELL_H:
					fx.burst(views[e.player].row_position(y), 2.0, Palette.GLASS[e.color], 9)
			if not hushed:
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
				var to: Vector3 = views[s[0]].tray_position(int(round(maxf(round.players[s[0]].tray_rows() - s[1] * 0.5, 0.5))))
				fx.volley(from, 2.0, to, color, s[1])
			if e.cancelled > 0:
				fx.deflect(views[e.from].tray_position(round.players[e.from].tray_rows()), color, e.cancelled)
				if not hushed:
					sfx.play("deflect", e.from, -8.0)
			if e.sent > 0:
				var text := "+%d" % e.sent
				if e.combo >= 2:
					text = "CHAIN x%d  %s" % [e.combo, text]
				views[e.from].show_callout(text, color)
				for s: Array in e.shares:
					views[s[0]].show_target(color)
				if e.sent >= 3:
					stage.flare(0.25 * minf(e.sent, 8))
				if not hushed:
					sfx.play("whoosh", e.from, -5.0)
		"cullet":
			views[e.player].refresh()
			views[e.player].jolt(e.rows)
			stage.flare(0.12 * minf(e.rows, 6))
			_rumble(e.player, minf(0.30 + 0.06 * e.rows, 0.8), minf(0.20 + 0.06 * e.rows, 0.9), minf(0.12 + 0.04 * e.rows, 0.6))
			if e.from >= 0:
				views[e.player].show_foiled(e.rows, e.from)
				if bots[e.player] == null:
					_lean_seat = e.player
					_lean = 1.0
			_shake += 0.04 * e.rows
			if not hushed:
				sfx.play("land", e.player, -4.0 + minf(e.rows, 6) * 0.5)
				if e.from >= 0 and e.rows >= 2:
					sfx.play("foiled", e.player, -9.0 + minf(e.rows, 6) * 0.9, 1.0 - 0.03 * minf(e.rows, 6))
		"tide":
			for view in views:
				view.refresh()
				view.jolt(1)
			stage.flare(0.3)
			_rumble_all(0.2, 0.1, 0.18)
			_shake += 0.2
			if not hushed:
				sfx.play("tide", -1, -4.0)
			if not quiet and not _tide_shown:
				_tide_shown = true
				screens.flash_center("THE TIDE RISES", 1.6)
		"out":
			for view in views:
				view.refresh()
			_rumble(e.player, 0.6, 1.0, 0.7)
			views[e.player].set_out(e.rank)
			if e.rank == 2 and not quiet:
				var culprit: int = views[e.player].recent_foiled_by()
				if culprit >= 0:
					_final_foiled = "%s finished 2nd · Foiled by %s" % [
						Palette.SEAT_NAMES[e.player], Palette.SEAT_NAMES[culprit]]
			views[e.player].hold_foiled()
			stage.set_foil_state(e.player, false, 0.0, false)
			var colors: Array = []
			var w = round.players[e.player].well
			for i in Defs.WELL_W * Defs.WELL_H:
				colors.append(Palette.GLASS[w.cells[i]] if w.cells[i] != Defs.EMPTY else Palette.seat_color(e.player) * 0.4)
			fx.shatter_window(Vector3(Layout.window_x(e.player) - 1.0, Layout.SILL, Layout.GLASS_Z), Layout.CELL, Defs.WELL_W, Defs.WELL_H, colors)
			stage.flare(1.2)
			_shake += 0.7
			if not quiet:
				sfx.play("out", e.player)
				screens.flash_center("%s SHATTERED" % Palette.SEAT_NAMES[e.player].to_upper(), 1.4)
		"round_over":
			if attract:
				_on_round_over(e.ranks)
			else:
				_pending_round_ranks = e.ranks.duplicate()
				_ko_beat_timer = 1.35
				var winner: int = e.ranks.find(1)
				if winner >= 0:
					stage.set_foil_state(winner, true, 0.0, true)


func _process(delta: float) -> void:
	if round == null:
		return
	_frame += 1
	_update_pointer(delta)
	_update_fast_forward_hint()
	if not paused:
		_shake = move_toward(_shake, 0.0, delta * 2.2)
		_shake_time += delta
		_lean = move_toward(_lean, 0.0, delta * 1.1)
		# Large noise coordinates lose precision after long sessions. Start
		# over only between impacts, when the change of phase is invisible.
		if _shake == 0.0 and _shake_time >= 3600.0:
			_shake_time = 0.0
		var amount := minf(_shake, 1.5) * 0.012 * settings.shake
		var lean_x := 0.0
		if _lean > 0.0 and _lean_seat >= 0:
			lean_x = Layout.window_x(_lean_seat) * 0.045 * _lean * settings.shake
		stage.camera.h_offset = lean_x + _shake_noise.get_noise_2d(_shake_time * 12.0, 0.0) * amount
		stage.camera.v_offset = _shake_noise.get_noise_2d(_shake_time * 12.0, 73.0) * amount
		if round.state == Round.PLAYING:
			for i in 4:
				var p = round.players[i]
				if p.alive:
					var h: int = p.well.max_height()
					var danger := clampf(float(h - 14) / 5.0, 0.0, 1.0)
					stage.set_foil_state(i, true, danger, false)
	if paused:
		pass
	elif _ko_beat_timer > 0.0:
		_ko_beat_timer -= delta * _speed
		if _ko_beat_timer <= 0.0:
			_on_round_over(_pending_round_ranks)
	elif state == PLAYING:
		_update_hud()
	elif state == ROUND_END and _standings_delay > 0.0:
		_standings_delay -= delta * _speed
		if _standings_delay <= 0.0:
			_clear_window_labels()
			_show_standings("")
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
			if state == LOBBY:
				_sync_lobby_plaques()
	stage.set_menu_focus(screens.mode() != "")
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
	var tide := "THE TIDE IS RISING"
	if round.play_ticks < first:
		var left := ceili((first - round.play_ticks) / 60.0)
		tide = "TIDE IN %d:%02d" % [left / 60, left % 60]
	screens.set_hud("ROUND %d      FIRST TO %d      %s" % [contest.rounds_played + 1, contest.target, tide])


## F11, or the Mac full-screen shortcuts Control-Command-F and Command-Return.
func _is_fullscreen_key(event: InputEventKey) -> bool:
	if event.physical_keycode == KEY_F11:
		return true
	if not event.meta_pressed:
		return false
	return event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] or (event.ctrl_pressed and event.physical_keycode == KEY_F)


func _toggle_fullscreen() -> void:
	settings.window_mode = 0 if settings.window_mode == 2 else 2
	screens.sync_window_mode(settings.window_mode)
	_on_settings_changed()


## Taken as a shortcut, before the menus, which would read Command-Return
## as Enter.
func _shortcut_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and _is_fullscreen_key(event):
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()


enum GameMenu { LOBBY, PAUSE, RESTART, SETTINGS }


func _setup_native_menu() -> void:
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		return
	if not Engine.has_singleton("NativeMenu") or not NativeMenu.has_feature(NativeMenu.FEATURE_GLOBAL_MENU):
		return
	var bar := MenuBar.new()
	bar.prefer_global_menu = true
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var game_menu := PopupMenu.new()
	game_menu.name = "Game"
	game_menu.add_item("Lobby", GameMenu.LOBBY, KEY_MASK_META | KEY_L)
	game_menu.add_item("Pause / Resume", GameMenu.PAUSE, KEY_MASK_META | KEY_P)
	game_menu.add_item("Restart Match", GameMenu.RESTART, KEY_MASK_META | KEY_R)
	game_menu.add_separator()
	game_menu.add_item("Settings…", GameMenu.SETTINGS, KEY_MASK_META | KEY_COMMA)
	game_menu.id_pressed.connect(_on_game_menu)
	bar.add_child(game_menu)

	var view_menu := PopupMenu.new()
	view_menu.name = "View"
	view_menu.add_item("Toggle Full Screen", 0, KEY_MASK_CTRL | KEY_MASK_META | KEY_F)
	view_menu.id_pressed.connect(func(_id: int): _toggle_fullscreen())
	bar.add_child(view_menu)

	var help_menu := PopupMenu.new()
	help_menu.name = "Help"
	help_menu.system_menu_id = NativeMenu.HELP_MENU_ID
	help_menu.add_item("How to Play", 0, KEY_MASK_META | KEY_SLASH)
	help_menu.id_pressed.connect(func(_id: int): _open_help_shortcut())
	bar.add_child(help_menu)
	add_child(bar)

	# Keep Settings in the standard macOS application menu as well.
	var app_menu := NativeMenu.get_system_menu(NativeMenu.APPLICATION_MENU_ID)
	if app_menu.is_valid():
		NativeMenu.add_item(app_menu, "Settings…", _open_settings_from_menu, _open_settings_from_menu, null, KEY_MASK_META | KEY_COMMA)


func _on_game_menu(id: int) -> void:
	match id:
		GameMenu.LOBBY: _enter_lobby()
		GameMenu.PAUSE: _toggle_pause_shortcut()
		GameMenu.RESTART: _restart_shortcut()
		GameMenu.SETTINGS: _open_settings_shortcut()


func _toggle_pause_shortcut() -> void:
	if state in [PLAYING, ROUND_END, MATCH_END]:
		_set_paused(not paused)


func _restart_shortcut() -> void:
	if state in [PLAYING, ROUND_END, MATCH_END]:
		_start_match()


func _open_settings_from_menu(_tag: Variant = null) -> void:
	_open_settings_shortcut()


## Settings and Help return to the screen from which they were opened.
func _shortcut_return_to() -> String:
	match screens.mode():
		"title": return "title"
		"lobby": return "lobby"
		"", "results", "pause":
			if state in [PLAYING, ROUND_END, MATCH_END]:
				if not paused:
					_set_paused(true)
				return "pause"
	return ""


func _open_settings_shortcut() -> void:
	var return_to := _shortcut_return_to()
	if return_to != "":
		screens.show_settings(settings, return_to)


func _open_help_shortcut() -> void:
	var return_to := _shortcut_return_to()
	if return_to != "":
		screens.show_help(return_to)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _is_fullscreen_key(event):
			_toggle_fullscreen()
		elif event.physical_keycode == KEY_ESCAPE and (screens.mode() == "" or screens.mode() == "results") and state in [PLAYING, ROUND_END, MATCH_END]:
			_set_paused(true)
		elif event.meta_pressed and OS.get_name() == "macOS":
			var code: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
			match code:
				KEY_L: _enter_lobby()
				KEY_COMMA: _open_settings_shortcut()
				KEY_P: _toggle_pause_shortcut()
				KEY_R: _restart_shortcut()
				KEY_SLASH: _open_help_shortcut()
				_: return
		else:
			return
		get_viewport().set_input_as_handled()


func _has_human_player() -> bool:
	return seats.count(null) < seats.size()


## Keep the match paused after focus returns. Only app focus affects the FPS cap.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _background:
		_background = true
		_focus_fps = Engine.max_fps
		Engine.max_fps = BACKGROUND_FPS
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _background:
		_background = false
		Engine.max_fps = _focus_fps

	if paused or _quitting:
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if state == PLAYING and _has_human_player():
			_set_paused(true)
		elif state == ROUND_END and what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			_set_paused(true)


## The pointer is hidden over the hall while a round is played and the mouse
## rests; any motion brings it back, and menus always show it.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer_idle = 0.0


func _update_pointer(delta: float) -> void:
	_pointer_idle += delta
	var resting: bool = _pointer_idle > POINTER_IDLE and not paused and state == PLAYING and screens.mode() == ""
	var mode := Input.MOUSE_MODE_HIDDEN if resting else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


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
