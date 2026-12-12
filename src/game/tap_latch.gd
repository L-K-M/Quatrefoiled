extends Node
## Hands every input event to Devices.note() before anything else sees it,
## so the game hears a button press however briefly it was held.

const Devices = preload("res://src/game/devices.gd")

var devices: Array
var solo_keyboard: Callable


func _init(p_devices: Array, p_solo_keyboard: Callable) -> void:
	devices = p_devices
	solo_keyboard = p_solo_keyboard
	name = "TapLatch"


func _input(event: InputEvent) -> void:
	Devices.note(devices, event, solo_keyboard.call())
