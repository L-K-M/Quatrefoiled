extends RefCounted
## Input devices: four keyboard layouts and every connected gamepad. Each
## device reports held directions and one-shot presses for the game, plus
## one-shot presses for the menus.

const Pad = preload("res://src/core/pad.gd")

const KEYBOARD := 0
const GAMEPAD := 1

const LAYOUTS: Array = [
	{
		"title": "Keyboard A", "keys": [KEY_A, KEY_D, KEY_S, KEY_W, KEY_Q, KEY_SPACE, KEY_E],
		"help": "A / D move   S soft drop   W turn   Q turn back   Space drop   E swap",
	},
	{
		"title": "Keyboard B", "keys": [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_COMMA, KEY_SLASH, KEY_M],
		"help": "Arrows move   Down soft drop   Up turn   , turn back   / drop   M swap",
	},
	{
		"title": "Keyboard C", "keys": [KEY_J, KEY_L, KEY_K, KEY_I, KEY_U, KEY_N, KEY_H],
		"help": "J / L move   K soft drop   I turn   U turn back   N drop   H swap",
	},
	{
		"title": "Keyboard D", "keys": [KEY_KP_4, KEY_KP_6, KEY_KP_5, KEY_KP_8, KEY_KP_7, KEY_KP_0, KEY_KP_9],
		"help": "Numpad 4 / 6 move   5 soft drop   8 turn   7 turn back   0 drop   9 swap",
	},
]
const LEFT := 0
const RIGHT := 1
const SOFT := 2
const CW := 3
const CCW := 4
const HARD := 5
const SWAP := 6


class Device:
	var kind := 0
	var id := 0
	var title := ""
	var help := ""
	var keys: Array = []
	var pad := Pad.new()            # held directions, one-shot buttons
	var join_pressed := false       # one-shot: keyboard hard drop or gamepad A
	var back_pressed := false       # one-shot: swap
	var pause_pressed := false      # one-shot: Start or P (Esc is left to the menus)
	var _prev := {}
	var _stick := 0
	var _tapped := {}             # one-shot buttons pressed since the last poll


static func make_keyboard(layout: int) -> Device:
	var d := Device.new()
	d.kind = KEYBOARD
	d.id = layout
	d.title = LAYOUTS[layout].title
	d.help = LAYOUTS[layout].help
	d.keys = LAYOUTS[layout].keys
	return d


static func make_gamepad(joy: int) -> Device:
	var d := Device.new()
	d.kind = GAMEPAD
	d.id = joy
	d.title = "Gamepad %d" % (joy + 1)
	d.help = "Stick or D-pad move   A turn   B turn back   X drop   Y swap"
	return d


## The keyboard layouts plus a device for every connected gamepad.
static func scan() -> Array:
	var out: Array = []
	for i in LAYOUTS.size():
		out.append(make_keyboard(i))
	var pads := Input.get_connected_joypads()
	for n in pads.size():
		out.append(make_gamepad(pads[n]))
	return out


## Godot supplies gamepad directions, but its default confirm/back are keyboard-only.
static func bind_menu_buttons() -> void:
	for action: String in ["ui_accept", "ui_cancel"]:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = JOY_BUTTON_A if action == "ui_accept" else JOY_BUTTON_B
		if not InputMap.action_has_event(action, event):
			InputMap.action_add_event(action, event)


static func _button(d: Device, button: int) -> bool:
	return Input.is_joy_button_pressed(d.id, button)


## Remembers the one-shot game buttons an input event presses, so that the
## next poll() reports them even if they were let go before it: a tap that
## falls between two ticks, or inside a hitch where several ticks run on one
## input snapshot, still turns, drops or swaps. Fed by TapLatch.
static func note(devices: Array, event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null:
		if not key.pressed or key.echo:
			return
		for d: Device in devices:
			if d.kind != KEYBOARD:
				continue
			match d.keys.find(key.physical_keycode):
				CW: d._tapped["cw"] = true
				CCW: d._tapped["ccw"] = true
				HARD:
					d._tapped["hard"] = true
					d._tapped["join"] = true
				SWAP: d._tapped["swap"] = true
			if key.physical_keycode == KEY_P:
				d._tapped["pause"] = true
		return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	for d: Device in devices:
		if d.kind != GAMEPAD or d.id != button.device:
			continue
		match button.button_index:
			JOY_BUTTON_A:
				d._tapped["cw"] = true
				d._tapped["join"] = true
			JOY_BUTTON_RIGHT_SHOULDER: d._tapped["cw"] = true
			JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER: d._tapped["ccw"] = true
			JOY_BUTTON_X, JOY_BUTTON_DPAD_UP: d._tapped["hard"] = true
			JOY_BUTTON_Y: d._tapped["swap"] = true
			JOY_BUTTON_START: d._tapped["pause"] = true


## Reads the device. Call once per game tick: the one-shot flags are true
## only on the tick the button went down.
static func poll(d: Device) -> void:
	var left := false
	var right := false
	var soft := false
	var cw := false
	var ccw := false
	var hard := false
	var swap := false
	var pause := false
	var join := false
	if d.kind == KEYBOARD:
		left = Input.is_physical_key_pressed(d.keys[LEFT])
		right = Input.is_physical_key_pressed(d.keys[RIGHT])
		soft = Input.is_physical_key_pressed(d.keys[SOFT])
		cw = Input.is_physical_key_pressed(d.keys[CW])
		ccw = Input.is_physical_key_pressed(d.keys[CCW])
		hard = Input.is_physical_key_pressed(d.keys[HARD])
		swap = Input.is_physical_key_pressed(d.keys[SWAP])
		join = hard
		pause = Input.is_physical_key_pressed(KEY_P)
	else:
		var x := Input.get_joy_axis(d.id, JOY_AXIS_LEFT_X)
		var y := Input.get_joy_axis(d.id, JOY_AXIS_LEFT_Y)
		if x > 0.5:
			d._stick = 1
		elif x < -0.5:
			d._stick = -1
		elif absf(x) < 0.3:
			d._stick = 0
		left = d._stick < 0 or _button(d, JOY_BUTTON_DPAD_LEFT)
		right = d._stick > 0 or _button(d, JOY_BUTTON_DPAD_RIGHT)
		soft = y > 0.6 or _button(d, JOY_BUTTON_DPAD_DOWN)
		cw = _button(d, JOY_BUTTON_A) or _button(d, JOY_BUTTON_RIGHT_SHOULDER)
		ccw = _button(d, JOY_BUTTON_B) or _button(d, JOY_BUTTON_LEFT_SHOULDER)
		hard = _button(d, JOY_BUTTON_X) or _button(d, JOY_BUTTON_DPAD_UP) or Input.get_joy_axis(d.id, JOY_AXIS_TRIGGER_RIGHT) > 0.6
		swap = _button(d, JOY_BUTTON_Y) or Input.get_joy_axis(d.id, JOY_AXIS_TRIGGER_LEFT) > 0.6
		join = _button(d, JOY_BUTTON_A)
		pause = _button(d, JOY_BUTTON_START)
	var now := {"cw": cw, "ccw": ccw, "hard": hard, "swap": swap, "pause": pause, "join": join}
	var was: Dictionary = d._prev
	d.pad.left = left
	d.pad.right = right
	d.pad.soft = soft
	var tapped: Dictionary = d._tapped
	d.pad.rot_cw = (cw and not was.get("cw", false)) or tapped.has("cw")
	d.pad.rot_ccw = (ccw and not was.get("ccw", false)) or tapped.has("ccw")
	d.pad.hard = (hard and not was.get("hard", false)) or tapped.has("hard")
	d.pad.swap = (swap and not was.get("swap", false)) or tapped.has("swap")
	d.join_pressed = (join and not was.get("join", false)) or tapped.has("join")
	d.back_pressed = d.pad.swap
	d.pause_pressed = (pause and not was.get("pause", false)) or tapped.has("pause")
	d._prev = now
	d._tapped = {}
