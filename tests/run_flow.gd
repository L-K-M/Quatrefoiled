extends SceneTree
## Headless checks for the menus, match setup and controller hotplug.
## Run: godot --headless --path . -s tests/run_flow.gd

const Main = preload("res://src/game/main.gd")
const Settings = preload("res://src/game/settings.gd")

class MemorySettings extends Settings:
	func save() -> void:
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


func button(index: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.device = 2
	event.pressed = true
	root.push_input(event)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	root.push_input(event)


func run() -> void:
	var game := Main.new()
	root.add_child(game)
	game.settings = MemorySettings.new()
	game._enter_title()
	var ui := game.screens
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_DPAD_DOWN)
	button(JOY_BUTTON_A)
	check(ui.mode() == "settings" and ui._list.items.size() == 9, "settings opens from the title with a gamepad")
	button(JOY_BUTTON_B)
	check(ui.mode() == "title", "B returns from settings")
	button(JOY_BUTTON_A)
	check(ui.mode() == "lobby", "A opens the lobby")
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
	game._on_joy_changed(23, true)
	check(game.seats[0] == keyboard, "connecting a gamepad preserves an occupied keyboard")
	var controller = game.devices.back()
	controller.join_pressed = true
	game._lobby_input()
	controller.join_pressed = false
	key(KEY_ENTER)
	check(game.state == Main.PLAYING and game.contest.target == 5 and game.bots[2].level == 2, "start uses the displayed target and difficulty")
	game._on_joy_changed(23, false)
	check(game.seats[0] == keyboard and game.bots[0] == null, "disconnect preserves the other human")
	check(game.seats[1] == null and game.bots[1] != null, "a bot takes over the disconnected seat")
	game._physics_process(1.0 / 60)
	key(KEY_ESCAPE)
	check(game.paused and ui.mode() == "pause", "escape pauses play")
	button(JOY_BUTTON_B)
	check(not game.paused and ui.mode() == "", "B resumes play")
	var ranks: Array[int] = [1, 2, 3, 4]
	game._on_round_over(ranks)
	check(ui.mode() == "results" and ui._list.items.size() == 4, "results show all four cumulative scores")
	button(JOY_BUTTON_A)
	check(game.state == Main.PLAYING, "A starts the next round")
	game._on_round_over(ranks)
	button(JOY_BUTTON_A)
	check(game.state == Main.MATCH_END, "the target brings up the match winner")
	button(JOY_BUTTON_A)
	check(game.state == Main.LOBBY and game.seats[0] == keyboard, "A returns to the lobby with seats preserved")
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
