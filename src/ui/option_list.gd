extends Control
## A list of rows: actions the player activates, options they change with
## left and right, and plain text rows. Works with the keyboard, any gamepad
## and the mouse. Rows are drawn by hand so that the list stays quiet: no
## boxes, just type, with a small pane of glass marking the current row.

signal activated(index: int)
signal changed(index: int)

var items: Array = []              # {label, values, value, action, enabled, kind}
var focus := 0
var font: Font
var font_size := 30
var row_height := 48.0
var accept_enabled := true
var accent := Color(0.95, 0.80, 0.46)
var ink := Color(0.86, 0.82, 0.74)
var _mouse_row := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func clear() -> void:
	items = []
	_mouse_row = -1
	focus = 0
	queue_redraw()


func add_action(label: String, action: Callable, enabled: bool = true) -> int:
	items.append({"label": label, "values": [], "value": 0, "action": action, "enabled": enabled, "kind": "action"})
	queue_redraw()
	return items.size() - 1


func add_option(label: String, values: Array, value: int) -> int:
	items.append({"label": label, "values": values, "value": value, "action": Callable(), "enabled": true, "kind": "option"})
	queue_redraw()
	return items.size() - 1


## A text row with a smaller line of detail after its label.
func add_detail_text(label: String, text: String, detail: String) -> int:
	var index := add_text(label, text)
	items[index]["detail"] = detail
	queue_redraw()
	return index


func add_text(label: String, text: String) -> int:
	items.append({"label": label, "values": [text], "value": 0, "action": Callable(), "enabled": true, "kind": "text"})
	queue_redraw()
	return items.size() - 1


func set_text(index: int, text: String) -> void:
	items[index].values = [text]
	queue_redraw()


func set_label(index: int, label: String) -> void:
	items[index].label = label
	queue_redraw()


func set_option(index: int, value: int) -> void:
	items[index].value = clampi(value, 0, items[index].values.size() - 1)
	queue_redraw()


func option_value(index: int) -> int:
	return items[index].value


func _focusable(index: int) -> bool:
	return items[index].kind != "text" and items[index].enabled


func _move(step: int) -> void:
	if items.is_empty():
		return
	var index := focus
	for n in items.size():
		index = posmod(index + step, items.size())
		if _focusable(index):
			focus = index
			queue_redraw()
			return


func _change(step: int) -> void:
	if items.is_empty() or items[focus].kind != "option":
		return
	var item: Dictionary = items[focus]
	var count: int = item.values.size()
	if count < 2:
		return
	item.value = posmod(int(item.value) + step, count)
	queue_redraw()
	changed.emit(focus)


func _activate() -> void:
	if items.is_empty() or not _focusable(focus):
		return
	var item: Dictionary = items[focus]
	if item.kind == "option":
		_change(1)
	elif item.action.is_valid():
		activated.emit(focus)
		item.action.call()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or items.is_empty():
		return
	if event.is_action_pressed("ui_down"):
		_move(1)
	elif event.is_action_pressed("ui_up"):
		_move(-1)
	elif event.is_action_pressed("ui_left"):
		_change(-1)
	elif event.is_action_pressed("ui_right"):
		_change(1)
	elif event.is_action_pressed("ui_accept") and accept_enabled:
		_activate()
	else:
		return
	get_viewport().set_input_as_handled()


func _row_at(position: Vector2) -> int:
	var index := int(floor(position.y / row_height))
	return index if index >= 0 and index < items.size() else -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var index := _row_at(event.position)
		if index != _mouse_row:
			_mouse_row = index
			if index >= 0 and _focusable(index):
				focus = index
				queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index := _row_at(event.position)
		if index >= 0 and _focusable(index):
			focus = index
			var item: Dictionary = items[index]
			if item.kind == "option":
				var value: String = item.values[item.value]
				var value_x := size.x - 32.0 - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				_change(-1 if event.position.x < value_x else 1)
			else:
				_activate()
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_row = -1


func _draw() -> void:
	if font == null:
		return
	var ascent := font.get_ascent(font_size)
	var baseline := (row_height + ascent) * 0.5 - 2.0
	for i in items.size():
		var item: Dictionary = items[i]
		var y := i * row_height
		var focused := i == focus and _focusable(i)
		var color := ink
		if focused:
			color = accent
		if not item.enabled:
			color.a = 0.35
		var left := 48.0
		if focused:
			# a small leaded pane marks the current row
			var c := Vector2(22.0, y + row_height * 0.5)
			var pts := PackedVector2Array([c + Vector2(0, -9), c + Vector2(9, 0), c + Vector2(0, 9), c + Vector2(-9, 0)])
			draw_colored_polygon(pts, accent)
		draw_string(font, Vector2(left, y + baseline), item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		if item.kind == "option":
			var text: String = item.values[item.value]
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var x := size.x - 32.0 - width
			draw_string(font, Vector2(x, y + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			if focused:
				var mid := y + row_height * 0.5
				draw_colored_polygon(PackedVector2Array([Vector2(x - 22, mid), Vector2(x - 12, mid - 7), Vector2(x - 12, mid + 7)]), accent)
				draw_colored_polygon(PackedVector2Array([Vector2(size.x - 10, mid), Vector2(size.x - 20, mid - 7), Vector2(size.x - 20, mid + 7)]), accent)
		elif item.kind == "text":
			var text: String = item.values[0]
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2(size.x - width, y + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			var detail: String = item.get("detail", "")
			if detail != "":
				var small := int(font_size * 0.72)
				var after := left + font.get_string_size(item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 26.0
				draw_string(font, Vector2(after, y + baseline), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(color, 0.85))
