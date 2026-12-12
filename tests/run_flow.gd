extends SceneTree
## Headless checks for the menus, match setup and controller hotplug.
## Run: godot --headless --path . -s tests/run_flow.gd

const Main = preload("res://src/game/main.gd")
const Round = preload("res://src/core/round.gd")
const Settings = preload("res://src/game/settings.gd")
const OptionList = preload("res://src/ui/option_list.gd")
const Devices = preload("res://src/game/devices.gd")

class MemorySettings extends Settings:
	var saves := 0

	func save() -> void:
		saves += 1


## Records the effects the game asks for, so audio behaviour can be checked
## without a sound device.
class SoundLog extends Node:
	var played: Array[String] = []

	func play(sound: String, _seat: int = -1, _volume_db: float = 0.0, _pitch: float = 1.0) -> void:
		played.append(sound)

	func set_volumes(_master: float, _effects: float, _music: float) -> void:
		pass

	func stop_all() -> void:
		pass

var failed := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", description)


func button(index: JoyButton, device: int = 2) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.device = device
	event.pressed = true
	root.push_input(event)


func key(code: Key, ctrl := false, meta := false, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.meta_pressed = meta
	event.echo = echo
	event.pressed = true
	root.push_input(event)


## Waits this long in real time: headless frames can run ahead of the clock.
func wall_clock(ms: int) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < ms:
		await process_frame


func run() -> void:
	for i in Devices.LAYOUTS.size():
		var d := Devices.make_keyboard(i)
		check(d.help != "", "layout %d has help text" % i)
		var keys: Array = Devices.LAYOUTS[i].keys
		for j in keys.size():
			var code: int = keys[j]
			var label := Devices.key_label(code)
			check(label != "", "layout %d key %d has a name" % [i, code])
			# Layout B names directions as Arrows/Down/Up; Space is named as Space.
			if i == 1 and j <= Devices.SOFT:
				continue
			if code == KEY_SPACE:
				check(d.help.contains("Space"), "layout %d help names Space" % i)
			else:
				check(d.help.contains(label), "layout %d help names %s" % [i, label])
		check(Devices.join_label(i) != "", "layout %d has a join label" % i)

	var keyboards := [Devices.make_keyboard(0), Devices.make_keyboard(1)]
	var solo: Devices.Device = keyboards[0]
	var tap := InputEventKey.new()
	tap.physical_keycode = KEY_X
	tap.pressed = true
	Devices.note(keyboards, tap, solo)
	Devices.poll(solo, true)
	check(solo.pad.rot_cw, "a solo rotation alias registers even between polls")
	Devices.poll(solo, true)
	check(not solo.pad.rot_cw, "a solo rotation tap fires only once")
	Devices.note(keyboards, tap)
	Devices.poll(solo)
	check(not solo.pad.rot_cw, "the extra rotation key stays inactive on a shared keyboard")

	var game := Main.new()
	root.add_child(game)
	game.settings = MemorySettings.new()
	test_final_foiled(game)
	game._enter_title()
	var ui := game.screens
	# A click anywhere on the results goes on, as Enter or A does.
	var confirms := [0]
	ui.confirm_pressed.connect(func(): confirms[0] += 1)
	ui.show_results("TEST", 5, [["1.  Ruby", "4 pts", "3 rows  ·  2 sent  ·  1 broken"]], "", ["Most cullet sent   ·   Ruby, 2 rows"])
	check(ui._honours.visible and ui._list.items[0].detail != "", "results show each glazier's figures and the honours")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(20, 20)
	root.push_input(click)
	check(confirms[0] == 1, "a click on the results goes on")
	game._enter_title()
	check(not ui._honours.visible, "other screens hide the honours")
	game._open_settings_from_menu()
	check(ui.mode() == "settings", "Settings from the app menu opens on the title")
	key(KEY_ESCAPE)
	check(ui.mode() == "title", "and goes back to the title")
	ui.show_help("title")
	game._open_settings_from_menu()
	check(ui.mode() == "help", "Settings from the app menu leaves Help alone")
	key(KEY_ESCAPE)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_A)
	check(ui.mode() == "settings" and ui._list.items.size() == 13, "settings opens from the title with a gamepad")
	check(ui._settings_plate.visible, "the plate is visible in settings")
	key(KEY_ENTER, false, true)
	check(game.settings.window_mode == 2 and ui._list.option_value(ui._window_mode_row) == 2, "Command-Return turns fullscreen on")
	key(KEY_F, true, true)
	check(game.settings.window_mode == 0 and ui._list.option_value(ui._window_mode_row) == 0, "Control-Command-F turns fullscreen off")
	key(KEY_F11)
	check(game.settings.window_mode == 2 and ui._list.option_value(ui._window_mode_row) == 2, "F11 turns fullscreen on")
	key(KEY_F)
	key(KEY_F, true)
	key(KEY_F, false, true)
	key(KEY_F11, false, false, true)
	check(game.settings.window_mode == 2, "plain F, half a chord and key echo do not toggle fullscreen")
	var saves: int = (game.settings as MemorySettings).saves
	game.get_window().size_changed.emit()
	check(game.settings.window_mode == 2 and game._mode_settle.time_left > 0.0, "a size change waits for the window to settle")
	game._mode_settle.stop()
	game._mode_settle.timeout.emit()
	check(game.settings.window_mode == 0 and ui._list.option_value(ui._window_mode_row) == 0 and game.settings.saves == saves + 1, "the settled window's mode updates the setting and saves")
	game._mode_settle.timeout.emit()
	check(game.settings.window_mode == 0 and game.settings.saves == saves + 1, "a matching mode does not save again")
	button(JOY_BUTTON_B)
	check(ui.mode() == "title" and ui._list.focus == 2, "B returns focus to Settings")
	check(not ui._settings_plate.visible, "the plate is hidden after returning to the title")
	button(JOY_BUTTON_DPAD_UP)
	button(JOY_BUTTON_A)
	check(ui.mode() == "help", "How to play opens from the title")
	key(KEY_ESCAPE)
	check(ui.mode() == "title" and ui._list.focus == 1, "Esc returns focus to How to play")
	button(JOY_BUTTON_DPAD_UP)
	button(JOY_BUTTON_A)
	check(ui.mode() == "lobby", "A opens the lobby")
	# B on a seated gamepad leaves that seat; B goes back to the title only
	# when nobody is seated.
	game._on_joy_changed(30, true)
	var pad_a = game.devices.back()
	game._on_joy_changed(31, true)
	var pad_b = game.devices.back()
	for pad in [pad_a, pad_b]:
		pad.join_pressed = true
		game._lobby_input()
		pad.join_pressed = false
	button(JOY_BUTTON_B, 32)
	check(game.state == Main.LOBBY and game.seats.has(pad_a) and game.seats.has(pad_b), "B on an unseated gamepad does nothing while seats are taken")
	button(JOY_BUTTON_B, 30)
	check(game.state == Main.LOBBY and not game.seats.has(pad_a) and game.seats.has(pad_b), "B on a seated gamepad leaves its seat and keeps the others")
	button(JOY_BUTTON_B, 31)
	check(game.state == Main.LOBBY and not game.seats.has(pad_b), "B leaves the last seat and stays in the lobby")
	button(JOY_BUTTON_B, 31)
	check(game.state == Main.TITLE, "B returns to the title when no seat is taken")
	game._on_joy_changed(30, false)
	game._on_joy_changed(31, false)
	key(KEY_ENTER)
	check(ui.mode() == "lobby", "the lobby opens again")
	key(KEY_ESCAPE)
	check(game.state == Main.TITLE, "escape returns from lobby to title")
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_DOWN)
	key(KEY_LEFT)
	check(game.settings.bot_level == 2 and game.settings.target_index == 0, "lobby options update the match settings")
	var keyboard = game.devices[0]
	keyboard.join_pressed = true
	game._lobby_input()
	keyboard.join_pressed = false
	key(KEY_W)
	check(keyboard._tapped.has("cw"), "a key press reaches the tap latch before any tick")
	Main.Devices.poll(keyboard)
	game._on_joy_changed(23, true)
	check(game.seats[0] == keyboard, "connecting a gamepad preserves an occupied keyboard")
	var controller = game.devices.back()
	check(controller.title == "Gamepad 1", "a newly connected pad takes the lowest free number")
	game._on_joy_changed(23, true)
	var count_23 := 0
	for d in game.devices:
		if d.kind == Devices.GAMEPAD and d.id == 23:
			count_23 += 1
	check(count_23 == 1, "a duplicate connect event is ignored")
	game._on_joy_changed(30, true)
	var pad_30 = null
	for d in game.devices:
		if d.kind == Devices.GAMEPAD and d.id == 30:
			pad_30 = d
	check(pad_30 != null and pad_30.title == "Gamepad 2", "the next pad takes the next free number")
	game._on_joy_changed(23, false)
	game._on_joy_changed(24, true)
	var pad_24 = null
	for d in game.devices:
		if d.kind == Devices.GAMEPAD and d.id == 24:
			pad_24 = d
	check(pad_24 != null and pad_24.title == "Gamepad 1", "a reconnected pad reuses the lowest free number")
	game._on_joy_changed(24, false)
	game._on_joy_changed(30, false)
	game._on_joy_changed(23, true)
	controller = game.devices.back()
	controller.join_pressed = true
	game._lobby_input()
	controller.join_pressed = false
	key(KEY_P)
	key(KEY_ENTER)
	check(game.state == Main.PLAYING and game.contest.target == 5 and game.bots[2].level == 2, "start uses the displayed target and difficulty")
	game._on_event({"type": "volley", "from": 0, "color": 1, "lines": 2, "combo": 3, "total": 4, "cancelled": 0, "sent": 4, "spotless": false, "shares": [[2, 4]]})
	check(game.views[0].callout_label.visible and game.views[0].callout_label.text == "CHAIN x3  +4", "a volley shows +N and the chain on the sending window")
	check(game.views[2]._target_scrim.visible, "a volley outlines the receiving window")
	check(game.stage._flare > 0.0, "a big volley flares the candles")
	game._on_event({"type": "cullet", "player": 0, "rows": 3, "from": 2})
	check(game._lean > 0.0 and game._lean_seat == 0, "cullet landing leans the camera to a foiled human")
	game.views[0].clear_callouts()
	game.views[2].clear_callouts()
	check(not game.views[0].callout_label.visible and not game.views[2]._target_scrim.visible, "callouts clear on reset")
	game._physics_process(1.0 / 60)
	check(not game.paused, "a pause pressed in the lobby does not pause the new match")
	game._on_joy_changed(23, false)
	check(game.seats[0] == keyboard and game.bots[0] == null, "disconnect preserves the other human")
	check(game.seats[1] == null and game.bots[1] != null, "a bot takes over the disconnected seat")
	game.settings.render_scale = 3
	game.settings.fps_cap = 0
	game._apply_settings()
	check(game.get_viewport().scaling_3d_scale == 0.5 and Engine.max_fps == 60, "the render scale and frame cap reach the viewport")
	game.settings.render_scale = 0
	game.settings.fps_cap = 2
	game._apply_settings()
	check(game.get_viewport().scaling_3d_scale == Settings.render_fraction(0) and Engine.max_fps == 0, "Auto and Unlimited put them back")
	ui.show_settings(game.settings, "pause")
	ui._list.items[ui._scale_row].values[0] = "Auto (stale)"
	ui.get_window().dpi_changed.emit()
	check(ui._list.items[ui._scale_row].values[0] == "Auto (%d%%)" % roundi(Settings.render_fraction(0) * 100.0), "open Settings show what Auto means on a new screen")
	ui.hide_all()
	game._physics_process(1.0 / 60)
	var fps_before := Engine.max_fps
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.paused and ui.mode() == "pause" and Engine.max_fps == Main.BACKGROUND_FPS, "switching to another app pauses the match and slows drawing")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(game.paused and Engine.max_fps == fps_before, "coming back restores the frame rate and leaves the match paused")
	button(JOY_BUTTON_B)
	key(KEY_ESCAPE)
	check(game.paused and ui.mode() == "pause", "escape pauses play")
	check(game.fx.paused and game.views[0].paused, "pausing freezes shard and window visual timers")
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_A)
	check(ui.mode() == "settings", "Settings opens from pause")
	button(JOY_BUTTON_B)
	check(ui.mode() == "pause" and ui._list.focus == 3, "returning from Settings restores pause focus")
	button(JOY_BUTTON_B)
	check(not game.paused and ui.mode() == "" and not game.fx.paused and not game.views[0].paused, "B resumes play and visuals")
	check(not game.paused and ui.mode() == "", "B resumes play")
	# Settings… (Command-comma) from the application menu.
	game._open_settings_from_menu()
	check(game.paused and ui.mode() == "settings", "Settings from the app menu pauses a match and opens Settings")
	key(KEY_ESCAPE)
	check(game.paused and ui.mode() == "pause", "Settings opened from the app menu goes back to the pause menu")
	game._open_settings_from_menu()
	check(ui.mode() == "settings", "Settings from the app menu opens from the pause menu too")
	key(KEY_ESCAPE)
	button(JOY_BUTTON_B)
	check(not game.paused and ui.mode() == "", "play resumes after Settings from the app menu")
	var v0 = game.views[0]
	v0.show_foiled(1, 2)
	v0._update_foiled(1.0)
	check(not v0.foiled_label.visible and v0._foiled_from == 2, "banner fade hides FOILED without erasing attribution")
	v0.hold_foiled()
	check(v0.foiled_label.visible and v0.foiled_by_label.text == "BY EMERALD", "hold_foiled still attributes a knockout within 2.5 seconds after fade")
	v0.clear_foiled()
	key(KEY_ESCAPE)
	check(game.paused and ui.mode() == "pause", "escape pauses play again")
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_DPAD_DOWN)
	var round_before = game.round
	button(JOY_BUTTON_A)
	check(game.paused and game.round == round_before and ui._list.items[2].label == "Press again to restart", "one press of Restart only asks again")
	ui._list._process(3.1)
	check(game.paused and ui._list.items[2].label == "Restart match", "the restart prompt times out")
	button(JOY_BUTTON_A)
	check(game.paused and game.round == round_before and ui._list.items[2].label == "Press again to restart", "after the timeout one press only asks again")
	button(JOY_BUTTON_DPAD_DOWN)
	check(ui._list.items[2].label == "Restart match", "moving the focus puts the Restart label back")
	button(JOY_BUTTON_DPAD_UP)
	button(JOY_BUTTON_A)
	check(game.paused and game.round == round_before, "after moving the focus one press only asks again")
	button(JOY_BUTTON_A)
	check(game.state == Main.PLAYING and not game.paused and ui.mode() == "" and game.round != round_before, "a second press of Restart restarts the match")
	var list := OptionList.new()
	var acted := [0]
	list.add_confirm_action("Reset", "Press again to reset", func(): acted[0] += 1)
	list._activate()
	list._activate()
	check(acted[0] == 1 and list.items[0].label == "Reset", "a confirmed row that stays open shows its own label again")
	list.free()
	key(KEY_ESCAPE)
	key(KEY_SPACE)
	game._physics_process(1.0 / 60)
	check(not game.paused and not keyboard.pad.hard, "Space on Resume resumes without dropping Keyboard A's piece")
	# Once every human is out, holding Enter runs the bots' end game faster.
	game.round.state = Round.PLAYING
	check(not game._fast_forward_ready(), "no fast-forward while a human still plays")
	game.round.eliminate(game.round.players[0])
	game._process(1.0 / 60)
	check(game._fast_forward_ready() and ui._hint.visible and ui._hint.text.contains("fast-forward"), "fast-forward is offered once every human is out")
	game._set_paused(true)
	game._set_paused(false)
	for i in Main.RESUME_TICKS:
		game._physics_process(1.0 / 60)
	game._process(1.0 / 60)
	check(ui._hint.visible and ui._hint.text.contains("fast-forward"), "the offer comes back after a pause")
	var contest_before = game.contest
	var tick_before: int = game.round.tick
	var enter := InputEventKey.new()
	enter.physical_keycode = KEY_ENTER
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	Input.flush_buffered_events()
	game._physics_process(1.0 / 60)
	check(game.round.tick - tick_before == Main.FAST_FORWARD and game.contest == contest_before, "holding Enter runs the round faster")
	var release: InputEventKey = enter.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	tick_before = game.round.tick
	game._physics_process(1.0 / 60)
	check(game.round.tick - tick_before == 1, "letting go returns to normal speed")
	# Resuming waits for a short count, and the Space that chose Resume is
	# not taken as Keyboard A's drop.
	game.round.state = Round.PLAYING
	var seat0 = game.round.players[0]
	var pieces_before: int = seat0.pieces
	var resume_tick: int = game.round.tick
	key(KEY_ESCAPE)
	var space := InputEventKey.new()
	space.physical_keycode = KEY_SPACE
	space.keycode = KEY_SPACE
	space.pressed = true
	Input.parse_input_event(space)        # held, as the devices see it
	Input.flush_buffered_events()
	if game.paused:
		root.push_input(space.duplicate())   # and seen by the menu
	check(not game.paused, "Space on Resume resumes play")
	for i in Main.RESUME_TICKS - 1:
		game._physics_process(1.0 / 60)
	check(game.round.tick == resume_tick, "play waits for the resume count")
	for i in 3:
		game._physics_process(1.0 / 60)
	check(game.round.tick > resume_tick and seat0.pieces == pieces_before, "the Space that resumed play does not drop the piece")
	var space_release: InputEventKey = space.duplicate()
	space_release.pressed = false
	Input.parse_input_event(space_release)
	Input.flush_buffered_events()
	var ranks: Array[int] = [1, 2, 3, 4]
	game._on_round_over(ranks)
	var ended_contest = game.contest
	ui._list.accept_enabled = false   # as the lobby leaves it when nobody pauses during the round
	button(JOY_BUTTON_A)
	key(KEY_ENTER)
	check(game.state == Main.ROUND_END and ui.mode() == "" and game.contest == ended_contest, "the end of a round stays in view, and A or Enter does not skip it")
	game._process(Main.STANDINGS_DELAY + 0.05)
	check(ui.mode() == "results" and ui._list.items.size() == 4, "results show all four cumulative scores")
	key(KEY_SPACE)
	button(JOY_BUTTON_A)
	check(game.state == Main.ROUND_END and ui.mode() == "results", "a drop or turn pressed as the round ends does not skip the standings")
	await wall_clock(650)
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(not game.paused and ui.mode() == "results", "a pause on the standings returns to them")
	button(JOY_BUTTON_A)
	check(game.state == Main.PLAYING, "A starts the next round, straight after a pause too")
	game._on_round_over(ranks)
	game._process(Main.STANDINGS_DELAY + 0.05)
	await wall_clock(650)
	button(JOY_BUTTON_A)
	key(KEY_SPACE)
	check(game.state == Main.MATCH_END and ui.mode() == "results", "a double press brings up the match winner and stays there")
	check(ui._list.items.size() == 6, "the match result offers rematch and back to lobby")
	await wall_clock(650)
	var sent_before: Array[int] = game.contest.sent.duplicate()
	var broken_before: Array[int] = game.contest.broken.duplicate()
	game.contest.sent = [1, 0, 0, 0] as Array[int]
	game.contest.broken = [0, 1, 0, 0] as Array[int]
	game._show_standings("")
	check("1 row\n" in ui._honours.text + "\n" and "1 row broken" in ui._honours.text and not "1 rows" in ui._honours.text, "an honour of one row says row")
	game.contest.sent = sent_before
	game.contest.broken = broken_before
	game._show_standings("")
	await wall_clock(650)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_A)
	check(game.state == Main.LOBBY and game.seats[0] == keyboard, "back to lobby returns with seats preserved")
	game.stage.fit_camera(Vector2(1920, 1080))
	check(game.stage.camera.keep_aspect == Camera3D.KEEP_WIDTH, "16:9 keeps horizontal camera aspect")
	game.stage.fit_camera(Vector2(1280, 800))
	check(game.stage.camera.keep_aspect == Camera3D.KEEP_WIDTH, "16:10 keeps horizontal camera aspect")
	game.stage.fit_camera(Vector2(2560, 1080))
	check(game.stage.camera.keep_aspect == Camera3D.KEEP_HEIGHT and absf(game.stage.camera.fov - 30.425) < 0.05, "ultrawide switches to vertical camera aspect to avoid clipping arches")
	check(game.state == Main.LOBBY and game.seats[0] == keyboard, "A returns to the lobby with seats preserved")
	# Send a mouse press through the lobby's actual row and signal.
	click = click.duplicate()
	click.position = ui._list.get_global_transform_with_canvas() * Vector2(60, ui._list.row_height * 2.5)
	var mouse_release := click.duplicate() as InputEventMouseButton
	mouse_release.pressed = false
	root.push_input(mouse_release, true)
	root.push_input(click, true)
	check(game.seats[2] == game.devices[1] and game.views[2].who_label.text == "KEYBOARD B", "clicking an open seat claims the first free device and updates its plaque")
	check(ui._list.items[ui._seat_rows[2]].values[0] == "Keyboard B", "the clicked row shows the claimed device")
	root.push_input(mouse_release, true)
	root.push_input(click, true)
	root.push_input(mouse_release, true)
	check(game.seats[2] == null and game.views[2].who_label.text.begins_with("BOT  "), "clicking an occupied seat frees it and restores its bot plaque")
	var lobby_hint: String = ui._hint.text
	if OS.get_name() == "macOS":
		key(KEY_COMMA, false, true)
	else:
		game._open_settings_shortcut()
	check(ui.mode() == "settings", "the Settings shortcut opens from the lobby")
	button(JOY_BUTTON_B)
	check(ui.mode() == "lobby" and ui._hint.text == lobby_hint, "Back from Settings restores the lobby and its controls hint")

	game._start_match()
	if OS.get_name() == "macOS":
		var pause_chord := InputEventKey.new()
		pause_chord.keycode = KEY_P
		pause_chord.physical_keycode = KEY_P
		pause_chord.meta_pressed = true
		pause_chord.pressed = true
		Input.parse_input_event(pause_chord)
		Input.flush_buffered_events()
		check(Input.is_physical_key_pressed(KEY_P), "Cmd+P leaves P physically held during the next poll")
		game._physics_process(0.0)
		check(game.paused and ui.mode() == "pause", "held P from Cmd+P does not immediately resume the paused game")
		var pause_release := pause_chord.duplicate() as InputEventKey
		pause_release.pressed = false
		pause_release.meta_pressed = false
		Input.parse_input_event(pause_release)
		Input.flush_buffered_events()
		game._set_paused(false)
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(game.paused and ui.mode() == "pause", "losing window focus pauses a match with a human in it")
	game._set_paused(false)
	var foreground_fps := Engine.max_fps
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.paused and ui.mode() == "pause", "losing app focus pauses a match with a human in it")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(game.paused and Engine.max_fps == foreground_fps, "returning focus restores the frame cap and leaves the match paused")
	game._enter_lobby()
	game.seats[0] = null
	game._start_match()
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(not game.paused, "an all-bot match keeps playing when the window loses focus")
	game.seats[0] = keyboard
	game._enter_lobby()
	# A burst of clicks and sets at a window does not cut off its shatter, and
	# sounds that belong to no window play in the middle of the hall.
	var sfx = game.sfx
	for i in 300:
		if not sfx._streams.is_empty():
			break
		await process_frame
	var shatter = sfx._streams["shatter4"]
	sfx.play("shatter4", 0)
	for i in 12:
		sfx.play("tick", 0)
	for i in 5:
		sfx.play("set", 0)
	var kept := false
	for p in sfx._voices[0]:
		kept = kept or (p.stream == shatter and p.playing)
	check(kept, "clicks and sets at a window do not cut off its shatter")
	sfx.play("count")
	var middle := false
	for p in sfx._hall:
		middle = middle or p.stream == sfx._streams["count"]
	check(middle, "the count-in plays in the middle of the hall")

	# A screen with a single focusable row must not chirp when Up or Down
	# wraps onto the row it is already on.
	var moves := [0]
	ui._list.moved.connect(func(_index): moves[0] += 1)
	ui.show_help("title")
	button(JOY_BUTTON_DPAD_DOWN)
	check(moves[0] == 0, "a lone focusable row does not emit moved")

	# A piece that has just spawned must not read as a move and click.
	var real_sfx = game.sfx
	var log := SoundLog.new()
	game.sfx = log
	ui.sfx = log
	game._start_round(false)
	game.round.state = Round.PLAYING
	game._step_round()
	check(not log.played.has("tick") and not log.played.has("turn"), "a fresh piece makes no move sound (got %s)" % [log.played])
	game.seats[0].pad.right = true
	game._step_round()
	game.seats[0].pad.right = false
	check(log.played.has("tick"), "a real move still clicks (got %s)" % [log.played])
	game.sfx = real_sfx
	ui.sfx = real_sfx
	log.free()
	# Shake: the camera moves smoothly, and a jolted window springs
	# down and settles back on its base.
	# A steady strong shake over two seconds at 60 fps: each frame's offset
	# follows on from the last (fresh random offsets would not correlate).
	game.settings.shake = 1.0
	var offsets: Array[float] = []
	for i in 120:
		game._shake = 1.5
		game._process(1.0 / 60.0)
		offsets.append(game.stage.camera.h_offset)
	var mean := 0.0
	for v in offsets:
		mean += v / offsets.size()
	var lagged := 0.0
	var spread := 0.0
	for i in offsets.size():
		spread += (offsets[i] - mean) * (offsets[i] - mean)
		if i > 0:
			lagged += (offsets[i] - mean) * (offsets[i - 1] - mean)
	check(spread > 0.0 and lagged / spread > 0.5, "strong camera shake moves smoothly from frame to frame (r = %.2f)" % (lagged / maxf(spread, 0.000001)))
	game.settings.shake = 0.0
	game._process(1.0 / 60.0)
	check(game.stage.camera.h_offset == 0.0 and game.stage.camera.v_offset == 0.0, "camera does not move when shake is off")
	game.settings.shake = 1.0
	# FastNoiseLite narrows coordinates to single precision. After days
	# of uptime consecutive frames can otherwise sample the same point.
	game._shake_time = 100.0 * 3600.0
	game._shake = 0.0
	game._process(1.0 / 60.0)
	var repeats := 0
	for i in 120:
		var previous: float = game.stage.camera.h_offset
		game._shake = 1.5
		game._process(1.0 / 60.0)
		if game.stage.camera.h_offset == previous:
			repeats += 1
	check(repeats < 3, "camera samples stay distinct after long uptime (%d repeats)" % repeats)
	game._shake = 0.0
	var view = game.views[0]
	view.shake_scale = 1.0
	view.jolt(4)
	var dipped := false
	var deepest := 0.0
	var turns := 0
	var last_y: float = view.position.y
	var last_step := 0.0
	for i in 36:
		view._process(1.0 / 60.0)
		if view.position.y < view._base_position.y:
			dipped = true
			deepest = maxf(deepest, view._base_position.y - view.position.y)
		var step: float = view.position.y - last_y
		if absf(step) > 0.0001:
			if last_step != 0.0 and signf(step) != signf(last_step):
				turns += 1
			last_step = step
		last_y = view.position.y
	check(dipped and deepest > 0.01 and deepest < 0.025, "jolted window dips down by about the old maximum")
	check(turns <= 4, "jolted window swings back like a spring, not jitter (%d turns)" % turns)
	check(absf(view.position.y - view._base_position.y) < 0.0005, "jolted window is back on its base after 0.6 s")
	view.shake_scale = 0.0
	view.jolt(4)
	var still := true
	for i in 36:
		view._process(1.0 / 60.0)
		if view.position != view._base_position:
			still = false
	check(still, "window does not move when shake is off")
	view.shake_scale = 1.0
	for i in 60:
		view._process(1.0 / 60.0)
	# At 10 fps the spring keeps time: settled after 0.6 s as at 60 fps.
	view.jolt(4)
	for i in 6:
		view._process(0.1)
	check(absf(view.position.y - view._base_position.y) < 0.0005, "a jolt settles as fast at 10 fps")
	# Kicks close together add up, but never dip deeper than the strongest
	# single kick from rest: not when many land before a frame (fast-forward,
	# --skip), nor when one lands near the bottom of a dip.
	var floor_depth: float = view._jolt_floor
	view.jolt(1)
	var small := 0.0
	for i in 36:
		view._process(1.0 / 60.0)
		small = maxf(small, view._base_position.y - view.position.y)
	view.jolt(1)
	view._process(1.0 / 60.0)
	view.jolt(1)
	var twice := 0.0
	for i in 36:
		view._process(1.0 / 60.0)
		twice = maxf(twice, view._base_position.y - view.position.y)
	check(twice > small * 1.5, "two kicks a frame apart dip deeper than one (%.3f m, %.3f m)" % [twice, small])
	for i in 20:
		view.jolt(6)
	var pile := 0.0
	for i in 36:
		view._process(1.0 / 60.0)
		pile = maxf(pile, view._base_position.y - view.position.y)
	view.jolt(8)
	for i in 36:
		view._process(1.0 / 60.0)
		pile = maxf(pile, view._base_position.y - view.position.y)
		if i == 1 or i == 3:
			view.jolt(8)
	check(floor_depth > 0.02 and pile <= floor_depth + 0.0001, "kicks piling up dip no deeper than the strongest one (%.4f m, at most %.4f m)" % [pile, floor_depth])
	# A high-refresh display and uneven frames must use the same dip limit.
	var peak := 0.0
	var deltas := [0.0051, 0.008, 0.011]
	for rate in [144, 240, 0]:
		for i in 60:
			var dt: float = 1.0 / rate if rate else deltas[i % deltas.size()]
			if i % 3 == 0:
				view.jolt(8)
			view._process(dt)
			peak = maxf(peak, view._base_position.y - view.position.y)
	check(peak <= floor_depth + 0.00001, "off-grid jolts stay within the single-kick depth (%.5f m, at most %.5f m)" % [peak, floor_depth])
	for i in 60:
		view._process(1.0 / 60.0)
	# A change of the setting shows at once on a jolt in progress.
	view.jolt(4)
	view._process(1.0 / 60.0)
	view._process(1.0 / 60.0)
	var full_offset: float = view.position.y - view._base_position.y
	view.shake_scale = 0.5
	view._process(0.0)
	check(absf(full_offset) > 0.01 and is_equal_approx(view.position.y - view._base_position.y, full_offset * 0.5), "a gentler setting halves a jolt in progress")
	view.shake_scale = 1.0
	for i in 60:
		view._process(1.0 / 60.0)
	game.sfx.stop_all()
	await create_timer(0.25).timeout
	game.free()
	print("run_flow: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)


func test_final_foiled(game: Main) -> void:
	game._start_match()
	game._on_event({"type": "out", "player": 2, "rank": 3})
	game._on_event({"type": "cullet", "player": 1, "rows": 4, "from": 0})
	game._on_event({"type": "out", "player": 1, "rank": 2})
	var ranks: Array[int] = [1, 2, 3, 4]
	game._on_round_over(ranks)
	game._process(Main.STANDINGS_DELAY + 0.05)
	check(game.screens._sub.text.contains("Sapphire finished 2nd · Foiled by Ruby"),
		"results give the final top-out an unobstructed placing and attacker")
	game._after_results()
	game._on_event({"type": "out", "player": 1, "rank": 2})
	game._on_round_over(ranks)
	game._process(Main.STANDINGS_DELAY + 0.05)
	check(not game.screens._sub.text.contains("Foiled by"), "a natural top-out has no attacker in results")
	game._enter_title()
	game._on_event({"type": "cullet", "player": 1, "rows": 4, "from": 0})
	game._on_event({"type": "out", "player": 1, "rank": 2})
	game._on_round_over(ranks)
	check(not game.views[1].foiled_label.visible and not game.views[1].status_label.visible,
		"the attract mode clears result labels behind the title")
