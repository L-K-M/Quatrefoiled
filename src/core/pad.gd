extends RefCounted
## One tick of button state. Left, right and soft drop are held states; the
## other buttons are events that are true only on the tick they fire.

var left := false
var right := false
var soft := false
var rot_cw := false
var rot_ccw := false
var hard := false
var swap := false


func clear() -> void:
	left = false
	right = false
	soft = false
	rot_cw = false
	rot_ccw = false
	hard = false
	swap = false
