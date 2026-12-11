extends Node
## Hands every input event to Devices.note() before anything else sees it,
## so the game hears a button press however briefly it was held.

const Devices = preload("res://src/game/devices.gd")

var devices: Array


func _init(p_devices: Array) -> void:
	devices = p_devices
	name = "TapLatch"


func _input(event: InputEvent) -> void:
	Devices.note(devices, event)
