extends Control
## A list of rows: actions the player activates, options they change with
## left and right, and plain text rows. Works with the keyboard, any gamepad
## and the mouse. Rows are drawn by hand so that the list stays quiet: no
## boxes, just type, with a small pane of glass marking the current row.

signal activated(index: int)
signal changed(index: int)

var items: Array = []
var focus := 0
var font: Font
var font_size := 30
var row_height := 48.0
var accept_enabled := true
var centered := false
var accent := Color(0.95, 0.80, 0.46)
var ink := Color(0.87, 0.83, 0.76)
var muted := Color(0.66, 0.62, 0.56)
var _mouse_row := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func clear() -> void:
	items = []
	_mouse_row = -1
	focus = 0
	centered = false
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	queue_redraw()


func add_action(label: String, action: Callable, enabled: bool = true) -> int:
	items.append({"label": label, "values": [], "value": 0, "action": action, "enabled": enabled, "kind": "action", "swatch": Color(0, 0, 0, 0), "on_click": Callable()})
	queue_redraw()
	return items.size() - 1


func add_option(label: String, values: Array, value: int) -> int:
	items.append({"label": label, "values": values, "value": value, "action": Callable(), "enabled": true, "kind": "option", "swatch": Color(0, 0, 0, 0), "on_click": Callable()})
	queue_redraw()
	return items.size() - 1


func add_text(label: String, text: String, swatch: Color = Color(0, 0, 0, 0), on_click: Callable = Callable()) -> int:
	items.append({"label": label, "values": [text], "value": 0, "action": Callable(), "enabled": true, "kind": "text", "swatch": swatch, "on_click": on_click})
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


func _clickable(index: int) -> bool:
	return _focusable(index) or items[index].on_click.is_valid()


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
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if (index >= 0 and _clickable(index)) else Control.CURSOR_ARROW
			if index >= 0 and _focusable(index):
				focus = index
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var index := _row_at(event.position)
		if index < 0:
			return
		var item: Dictionary = items[index]
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and item.kind == "option":
			focus = index
			_change(1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and item.kind == "option":
			focus = index
			_change(-1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if item.kind == "text" and item.on_click.is_valid():
				item.on_click.call()
				accept_event()
			elif _focusable(index):
				focus = index
				if item.kind == "option":
					var value: String = item.values[item.value]
					var value_w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
					var left_arrow_end := size.x - 32.0 - value_w
					var left_arrow_start := left_arrow_end - 32.0
					if event.position.x >= left_arrow_start and event.position.x <= left_arrow_end:
						_change(-1)
					else:
						_change(1)
				else:
					_activate()
				accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_row = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		queue_redraw()


func _draw() -> void:
	if font == null:
		return
	var ascent := font.get_ascent(font_size)
	var baseline := (row_height + ascent) * 0.5 - 2.0
	for i in items.size():
		var item: Dictionary = items[i]
		var y := i * row_height
		var focused := i == focus and _focusable(i)
		var hovered_click: bool = i == _mouse_row and item.kind == "text" and item.on_click.is_valid()
		var color := ink
		if focused:
			color = accent
			draw_rect(Rect2(0.0, y + 3.0, size.x, row_height - 6.0), Color(0.95, 0.80, 0.46, 0.11))
		elif hovered_click:
			color = Color(0.96, 0.90, 0.76)
			draw_rect(Rect2(0.0, y + 3.0, size.x, row_height - 6.0), Color(0.95, 0.80, 0.46, 0.07))
		if not item.enabled:
			color.a = 0.35
		var mid := y + row_height * 0.5
		if centered and item.kind == "action":
			var lw := font.get_string_size(item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var lx := (size.x - lw) * 0.5
			if focused:
				var c_left := Vector2(lx - 22.0, mid)
				draw_colored_polygon(PackedVector2Array([c_left + Vector2(0, -7), c_left + Vector2(7, 0), c_left + Vector2(0, 7), c_left + Vector2(-7, 0)]), accent)
				var c_right := Vector2(lx + lw + 22.0, mid)
				draw_colored_polygon(PackedVector2Array([c_right + Vector2(0, -7), c_right + Vector2(7, 0), c_right + Vector2(0, 7), c_right + Vector2(-7, 0)]), accent)
			draw_string(font, Vector2(lx, y + baseline), item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			continue
		var left := 44.0
		var swatch: Color = item.swatch
		if swatch.a > 0.01:
			var sc := Vector2(20.0, mid)
			var pts := PackedVector2Array([sc + Vector2(0, -9), sc + Vector2(9, 0), sc + Vector2(0, 9), sc + Vector2(-9, 0)])
			draw_colored_polygon(pts, swatch)
			var outline := pts.duplicate()
			outline.append(pts[0])
			draw_polyline(outline, Color(0.04, 0.04, 0.05, 0.95), 2.0, true)
		elif focused:
			var c := Vector2(20.0, mid)
			var pts := PackedVector2Array([c + Vector2(0, -8), c + Vector2(8, 0), c + Vector2(0, 8), c + Vector2(-8, 0)])
			draw_colored_polygon(pts, accent)
		draw_string(font, Vector2(left, y + baseline), item.label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		if item.kind == "option":
			var text: String = item.values[item.value]
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var x := size.x - 36.0 - width
			draw_string(font, Vector2(x, y + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			if focused:
				draw_colored_polygon(PackedVector2Array([Vector2(x - 22, mid), Vector2(x - 12, mid - 7), Vector2(x - 12, mid + 7)]), accent)
				draw_colored_polygon(PackedVector2Array([Vector2(size.x - 14, mid), Vector2(size.x - 24, mid - 7), Vector2(size.x - 24, mid + 7)]), accent)
		elif item.kind == "text":
			var text: String = item.values[0]
			var val_color := muted if (text == "Bot" and not hovered_click) else color
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2(size.x - 16.0 - width, y + baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, val_color)
