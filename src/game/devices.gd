extends RefCounted
## Input devices: four keyboard layouts and every connected gamepad. Each
## device reports held directions and one-shot presses for the game, plus
## one-shot presses for the menus.

const Pad = preload("res://src/core/pad.gd")

const KEYBOARD := 0
const GAMEPAD := 1

const LAYOUTS: Array = [
	{"title": "Keyboard A", "keys": [KEY_A, KEY_D, KEY_S, KEY_W, KEY_Q, KEY_SPACE, KEY_E]},
	{"title": "Keyboard B", "keys": [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_COMMA, KEY_SLASH, KEY_M]},
	{"title": "Keyboard C", "keys": [KEY_J, KEY_L, KEY_K, KEY_I, KEY_U, KEY_N, KEY_H]},
	{"title": "Keyboard D", "keys": [KEY_KP_4, KEY_KP_6, KEY_KP_5, KEY_KP_8, KEY_KP_7, KEY_KP_0, KEY_KP_9]},
]
const SOLO_HELP := "Arrows or WASD move   ·   Up / W / X turn   ·   Z / Q turn back   ·   Space drop   ·   Shift / C / E swap"
const SOLO_BUTTONS := {
	"cw": [KEY_UP, KEY_W, KEY_X],
	"ccw": [KEY_Z, KEY_Q, KEY_COMMA],
	"hard": [KEY_SPACE],
	"swap": [KEY_SHIFT, KEY_C, KEY_E],
}

const LEFT := 0
const RIGHT := 1
const SOFT := 2
const CW := 3
const CCW := 4
const HARD := 5
const SWAP := 6

const US_NAMES := {
	KEY_A: "A", KEY_D: "D", KEY_S: "S", KEY_W: "W", KEY_Q: "Q", KEY_E: "E",
	KEY_J: "J", KEY_L: "L", KEY_K: "K", KEY_I: "I", KEY_U: "U", KEY_N: "N", KEY_H: "H",
	KEY_M: "M", KEY_COMMA: ",", KEY_SLASH: "/",
	KEY_KP_4: "4", KEY_KP_6: "6", KEY_KP_5: "5", KEY_KP_8: "8", KEY_KP_7: "7", KEY_KP_0: "0", KEY_KP_9: "9",
}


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
	var _tapped := {}             # one-shot buttons pressed and not yet reported, with how often
	var _command_keys := {}      # physical keys pressed as macOS shortcuts
	var _triggers := {}           # which triggers are past their press point


static func make_keyboard(layout: int) -> Device:
	var d := Device.new()
	d.kind = KEYBOARD
	d.id = layout
	d.title = LAYOUTS[layout].title
	d.help = layout_help(LAYOUTS[layout].keys)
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


## The name of a physical key in the current keyboard layout, or its US name.
static func key_label(code: int) -> String:
	var code_key := code as Key
	if code_key == KEY_SPACE:
		return "Space"
	if code_key >= KEY_KP_0 and code_key <= KEY_KP_9:
		return US_NAMES.get(code_key, OS.get_keycode_string(code_key))
	if DisplayServer.get_name() != "headless":
		var keycode := DisplayServer.keyboard_get_label_from_physical(code_key)
		if keycode != KEY_NONE and keycode != KEY_UNKNOWN:
			if keycode > KEY_SPACE and keycode <= KEY_ASCIITILDE:
				return String.chr(keycode).to_upper()
			var label := OS.get_keycode_string(keycode)
			if label != "" and label != "None":
				return label
	return US_NAMES.get(code_key, OS.get_keycode_string(code_key))


## The key a keyboard layout uses to join or start.
static func join_label(layout: int) -> String:
	var code: int = LAYOUTS[layout].keys[HARD]
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return "Numpad %s" % key_label(code)
	return key_label(code)


## The control words for a keyboard layout, from its physical keycodes.
static func layout_help(keys: Array) -> String:
	if keys[0] == KEY_KP_4:
		return "Numpad %s / %s move   %s soft drop   %s turn   %s turn back   %s drop   %s swap" % [
			key_label(keys[LEFT]), key_label(keys[RIGHT]), key_label(keys[SOFT]),
			key_label(keys[CW]), key_label(keys[CCW]), key_label(keys[HARD]), key_label(keys[SWAP]),
		]
	if keys[0] == KEY_LEFT:
		return "Arrows move   Down soft drop   Up turn   %s turn back   %s drop   %s swap" % [
			key_label(keys[CCW]), key_label(keys[HARD]), key_label(keys[SWAP]),
		]
	return "%s / %s move   %s soft drop   %s turn   %s turn back   %s drop   %s swap" % [
		key_label(keys[LEFT]), key_label(keys[RIGHT]), key_label(keys[SOFT]),
		key_label(keys[CW]), key_label(keys[CCW]), key_label(keys[HARD]), key_label(keys[SWAP]),
	]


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


## Remembers the one-shot game buttons an input event presses, so that
## poll() reports them even if they were let go before it: a tap that falls
## between two ticks, or inside a hitch where several ticks run on one input
## snapshot, still turns, drops or swaps. Two presses before a tick are
## reported on two ticks. Fed by TapLatch.
static func note(devices: Array, event: InputEvent, solo_keyboard: Device = null) -> void:
	var key := event as InputEventKey
	if key != null:
		if key.echo:
			return
		var command := OS.get_name() == "macOS" and key.meta_pressed
		for d: Device in devices:
			if d.kind != KEYBOARD:
				continue
			# A native accelerator can leave the physical key held even when
			# Input does not report Command as held. Ignore it until key-up.
			if key.pressed and command:
				d._command_keys[key.physical_keycode] = true
				continue
			d._command_keys.erase(key.physical_keycode)
			if not key.pressed:
				continue
			var binding: int = d.keys.find(key.physical_keycode)
			match binding:
				CW: _tap(d, "cw")
				CCW: _tap(d, "ccw")
				HARD:
					_tap(d, "hard")
					_tap(d, "join")
				SWAP: _tap(d, "swap")
			if d == solo_keyboard and binding < CW:
				var action := _solo_button(key.physical_keycode)
				if action != "":
					_tap(d, action)
			if key.physical_keycode == KEY_P:
				_tap(d, "pause")
		return
	var motion := event as InputEventJoypadMotion
	if motion != null:
		if motion.axis != JOY_AXIS_TRIGGER_RIGHT and motion.axis != JOY_AXIS_TRIGGER_LEFT:
			return
		for d: Device in devices:
			if d.kind != GAMEPAD or d.id != motion.device:
				continue
			if _trigger(d, motion.axis, motion.axis_value):
				_tap(d, "hard" if motion.axis == JOY_AXIS_TRIGGER_RIGHT else "swap")
		return
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	for d: Device in devices:
		if d.kind != GAMEPAD or d.id != button.device:
			continue
		match button.button_index:
			JOY_BUTTON_A:
				_tap(d, "cw")
				_tap(d, "join")
			JOY_BUTTON_RIGHT_SHOULDER: _tap(d, "cw")
			JOY_BUTTON_B, JOY_BUTTON_LEFT_SHOULDER: _tap(d, "ccw")
			JOY_BUTTON_X, JOY_BUTTON_DPAD_UP: _tap(d, "hard")
			JOY_BUTTON_Y: _tap(d, "swap")
			JOY_BUTTON_START: _tap(d, "pause")


static func _solo_button(code: Key) -> String:
	for action: String in SOLO_BUTTONS:
		if code in SOLO_BUTTONS[action]:
			return action
	return ""


static func _key_held(d: Device, code: Key) -> bool:
	return not d._command_keys.has(code) and Input.is_physical_key_pressed(code)


static func _any_key_held(d: Device, keys: Array) -> bool:
	for code: Key in keys:
		if _key_held(d, code):
			return true
	return false


## Follows a trigger past its press point (0.6) and back below 0.4, so a
## trigger resting near the press point does not chatter. True when it has
## just been pressed.
static func _trigger(d: Device, axis: int, value: float) -> bool:
	var down: bool = d._triggers.get(axis, false)
	if value > 0.6 and not down:
		d._triggers[axis] = true
		return true
	if value < 0.4 and down:
		d._triggers[axis] = false
	return false


## At most three presses of one button wait for their ticks.
static func _tap(d: Device, action: String) -> void:
	d._tapped[action] = mini(int(d._tapped.get(action, 0)) + 1, 3)


## Takes one latched press of `action`, if there is one.
static func _take(d: Device, action: String) -> bool:
	var n: int = d._tapped.get(action, 0)
	if n <= 0:
		return false
	if n == 1:
		d._tapped.erase(action)
	else:
		d._tapped[action] = n - 1
	return true


## Forgets every press so far and takes what is held now as already held,
## for the moments when a button that worked a menu must not also reach the
## game. Nothing reads as pressed until the next poll.
static func flush(d: Device, solo_keyboard: bool = false) -> void:
	d._tapped.clear()
	poll(d, solo_keyboard)
	d.pad.rot_cw = false
	d.pad.rot_ccw = false
	d.pad.hard = false
	d.pad.swap = false
	d.join_pressed = false
	d.back_pressed = false
	d.pause_pressed = false


## Reads the device. Call once per game tick: the one-shot flags are true
## only on the tick the button went down.
static func poll(d: Device, solo_keyboard: bool = false) -> void:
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
		left = _key_held(d, d.keys[LEFT])
		right = _key_held(d, d.keys[RIGHT])
		soft = _key_held(d, d.keys[SOFT])
		cw = _key_held(d, d.keys[CW])
		ccw = _key_held(d, d.keys[CCW])
		hard = _key_held(d, d.keys[HARD])
		swap = _key_held(d, d.keys[SWAP])
		join = hard
		if solo_keyboard:
			left = left or _any_key_held(d, [KEY_LEFT, KEY_A])
			right = right or _any_key_held(d, [KEY_RIGHT, KEY_D])
			soft = soft or _any_key_held(d, [KEY_DOWN, KEY_S])
			cw = cw or _any_key_held(d, SOLO_BUTTONS.cw)
			ccw = ccw or _any_key_held(d, SOLO_BUTTONS.ccw)
			hard = hard or _any_key_held(d, SOLO_BUTTONS.hard)
			swap = swap or _any_key_held(d, SOLO_BUTTONS.swap)
		pause = _key_held(d, KEY_P)
	elif d.kind == GAMEPAD:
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
		_trigger(d, JOY_AXIS_TRIGGER_RIGHT, Input.get_joy_axis(d.id, JOY_AXIS_TRIGGER_RIGHT))
		_trigger(d, JOY_AXIS_TRIGGER_LEFT, Input.get_joy_axis(d.id, JOY_AXIS_TRIGGER_LEFT))
		hard = _button(d, JOY_BUTTON_X) or _button(d, JOY_BUTTON_DPAD_UP) or d._triggers.get(JOY_AXIS_TRIGGER_RIGHT, false)
		swap = _button(d, JOY_BUTTON_Y) or d._triggers.get(JOY_AXIS_TRIGGER_LEFT, false)
		join = _button(d, JOY_BUTTON_A)
		pause = _button(d, JOY_BUTTON_START)
	var now := {"cw": cw, "ccw": ccw, "hard": hard, "swap": swap, "pause": pause, "join": join}
	var was: Dictionary = d._prev
	d.pad.left = left
	d.pad.right = right
	d.pad.soft = soft
	# a latched press is taken first, so a press still held fires only once
	d.pad.rot_cw = _take(d, "cw") or (cw and not was.get("cw", false))
	d.pad.rot_ccw = _take(d, "ccw") or (ccw and not was.get("ccw", false))
	d.pad.hard = _take(d, "hard") or (hard and not was.get("hard", false))
	d.pad.swap = _take(d, "swap") or (swap and not was.get("swap", false))
	d.join_pressed = _take(d, "join") or (join and not was.get("join", false))
	d.back_pressed = d.pad.swap
	d.pause_pressed = _take(d, "pause") or (pause and not was.get("pause", false))
	d._prev = now
