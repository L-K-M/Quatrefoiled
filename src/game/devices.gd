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
	var number := 0
	var title := ""
	var help := ""
	var keys: Array = []
	var pad := Pad.new()            # held directions, one-shot buttons
	var join_pressed := false       # one-shot: keyboard hard drop or gamepad A
	var back_pressed := false       # one-shot: swap
	var pause_pressed := false      # one-shot: Start or P (Esc is left to the menus)
	var _prev := {}
	var _stick := 0


static func make_keyboard(layout: int) -> Device:
	var d := Device.new()
	d.kind = KEYBOARD
	d.id = layout
	d.title = LAYOUTS[layout].title
	d.help = LAYOUTS[layout].help
	d.keys = LAYOUTS[layout].keys
	return d


## `number` is the pad's place among those present (see next_pad_number()).
static func make_gamepad(joy: int, number: int = 1) -> Device:
	var d := Device.new()
	d.kind = GAMEPAD
	d.id = joy
	d.number = number
	d.title = "Gamepad %d" % number
	d.help = "Stick or D-pad move   A turn   B turn back   X drop   Y swap"
	return d


## The lowest gamepad number from 1 up not used by a device in `devices`.
static func next_pad_number(devices: Array) -> int:
	var used := {}
	for d in devices:
		if d is Device and d.kind == GAMEPAD:
			used[d.number] = true
	var number := 1
	while used.has(number):
		number += 1
	return number


## The keyboard layouts plus a device for every connected gamepad.
static func scan() -> Array:
	var out: Array = []
	for i in LAYOUTS.size():
		out.append(make_keyboard(i))
	var pads := Input.get_connected_joypads()
	for n in pads.size():
		out.append(make_gamepad(pads[n], n + 1))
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
	d.pad.rot_cw = cw and not was.get("cw", false)
	d.pad.rot_ccw = ccw and not was.get("ccw", false)
	d.pad.hard = hard and not was.get("hard", false)
	d.pad.swap = swap and not was.get("swap", false)
	d.join_pressed = join and not was.get("join", false)
	d.back_pressed = d.pad.swap
	d.pause_pressed = pause and not was.get("pause", false)
	d._prev = now
