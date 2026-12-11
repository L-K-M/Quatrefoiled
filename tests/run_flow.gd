extends SceneTree
## Headless checks for the menus, match setup and controller hotplug.
## Run: godot --headless --path . -s tests/run_flow.gd

const Main = preload("res://src/game/main.gd")
const Settings = preload("res://src/game/settings.gd")
const OptionList = preload("res://src/ui/option_list.gd")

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
	key(KEY_ESCAPE)
	check(game.paused and ui.mode() == "pause", "escape pauses play again")
	button(JOY_BUTTON_DPAD_DOWN)
	var round_before = game.round
	button(JOY_BUTTON_A)
	check(game.paused and game.round == round_before and ui._list.items[1].label == "Press again to restart", "one press of Restart only asks again")
	ui._list._process(3.1)
	check(game.paused and ui._list.items[1].label == "Restart match", "the restart prompt times out")
	button(JOY_BUTTON_A)
	check(game.paused and game.round == round_before and ui._list.items[1].label == "Press again to restart", "after the timeout one press only asks again")
	button(JOY_BUTTON_DPAD_DOWN)
	check(ui._list.items[1].label == "Restart match", "moving the focus puts the Restart label back")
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
