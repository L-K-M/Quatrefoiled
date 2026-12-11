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


func button(index: JoyButton, device: int = 2) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.device = device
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
	game.sfx.stop_all()
	await create_timer(0.25).timeout
	game.free()
	print("run_flow: %d checks, %d failures" % [checks, failed])
	quit(1 if failed else 0)
