extends Control
## A list of rows: actions the player activates, options they change with
## left and right, and plain text rows. Works with the keyboard, any gamepad
## and the mouse. Rows are drawn by hand so that the list stays quiet: no
## boxes, just type, with a small pane of glass marking the current row.

signal activated(index: int)
signal changed(index: int)
signal moved(index: int)

const CONFIRM_SECONDS := 3.0

var items: Array = []              # {label, values, value, action, enabled, kind, confirm_label}
var focus := 0
var font: Font
var font_size := 30
var row_height := 48.0
var accept_enabled := true
var accent := Color(0.95, 0.80, 0.46)
var ink := Color(0.86, 0.82, 0.74)
var _mouse_row := -1
var _confirm_row := -1
var _confirm_left := 0.0
var _confirm_from := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func clear() -> void:
	items = []
	_mouse_row = -1
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	focus = 0
	_disarm()
	queue_redraw()


func add_action(label: String, action: Callable, enabled: bool = true) -> int:
	items.append({"label": label, "values": [], "value": 0, "action": action, "enabled": enabled, "kind": "action", "confirm_label": ""})
	queue_redraw()
	return items.size() - 1


## An action that asks first: a press swaps in confirm_label and arms the
## row for CONFIRM_SECONDS, and only a second press in that time acts.
func add_confirm_action(label: String, confirm_label: String, action: Callable) -> int:
	items.append({"label": label, "values": [], "value": 0, "action": action, "enabled": true, "kind": "action", "confirm_label": confirm_label})
	queue_redraw()
	return items.size() - 1


func add_option(label: String, values: Array, value: int) -> int:
	items.append({"label": label, "values": values, "value": value, "action": Callable(), "enabled": true, "kind": "option", "confirm_label": ""})
	queue_redraw()
	return items.size() - 1


## A text row with a smaller line of detail after its label.
func add_detail_text(label: String, text: String, detail: String) -> int:
	var index := add_text(label, text)
	items[index]["detail"] = detail
	queue_redraw()
	return index


func add_text(label: String, text: String, swatch: Color = Color(0, 0, 0, 0), on_click: Callable = Callable()) -> int:
	items.append({"label": label, "values": [text], "value": 0, "action": Callable(), "enabled": true, "kind": "text", "confirm_label": "", "swatch": swatch, "on_click": on_click})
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


func _process(delta: float) -> void:
	if _confirm_row < 0:
		return
	if focus != _confirm_row:
		_cancel_confirm()
		return
	_confirm_left -= delta
	if _confirm_left <= 0.0:
		_cancel_confirm()


## Forgets an armed confirm row, leaving its label as it is.
func _disarm() -> void:
	_confirm_row = -1
	_confirm_left = 0.0
	_confirm_from = ""


## Puts an armed confirm row back to its first label.
func _cancel_confirm() -> void:
	if _confirm_row >= 0 and _confirm_row < items.size():
		items[_confirm_row].label = _confirm_from
		queue_redraw()
	_disarm()


## Moves the focus, putting an armed confirm row back if focus leaves it.
func _set_focus(index: int) -> void:
	if index == focus:
		return
	if _confirm_row >= 0 and index != _confirm_row:
		_cancel_confirm()
	focus = index
	queue_redraw()
	moved.emit(focus)


func _focusable(index: int) -> bool:
	return items[index].kind != "text" and items[index].enabled


func _clickable(index: int) -> bool:
	return _focusable(index) or items[index].get("on_click", Callable()).is_valid()


func _move(step: int) -> void:
	if items.is_empty():
		return
	var index := focus
	for n in items.size():
		index = posmod(index + step, items.size())
		if _focusable(index):
			_set_focus(index)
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
	elif item.confirm_label != "":
		if _confirm_row == focus:
			_cancel_confirm()
			if item.action.is_valid():
				activated.emit(focus)
				item.action.call()
		else:
			_cancel_confirm()
			_confirm_row = focus
			_confirm_from = item.label
			_confirm_left = CONFIRM_SECONDS
			set_label(focus, item.confirm_label)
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
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if index >= 0 and _clickable(index) else Control.CURSOR_ARROW
			if index >= 0 and _focusable(index):
				_set_focus(index)
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var index := _row_at(event.position)
		if index < 0 or not _clickable(index):
			return
		var item: Dictionary = items[index]
		if item.kind == "option" and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_set_focus(index)
			_change(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if item.kind == "text":
				item.on_click.call()
			else:
				_set_focus(index)
				if item.kind == "option":
					var value: String = item.values[item.value]
					var value_x := size.x - 32.0 - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
					_change(-1 if event.position.x < value_x else 1)
				else:
					_activate()
		else:
			return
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
		var color := ink
		if focused:
			color = accent
		if i == _mouse_row and item.kind == "text" and _clickable(i):
			color = accent
			draw_rect(Rect2(0, y + 3, size.x, row_height - 6), Color(accent, 0.10))
		if not item.enabled:
			color.a = 0.35
		var left := 48.0
		var swatch: Color = item.get("swatch", Color.TRANSPARENT)
		if focused or swatch.a > 0.0:
			# a small leaded pane marks the current row or the seat colour
			var c := Vector2(22.0, y + row_height * 0.5)
			var pts := PackedVector2Array([c + Vector2(0, -9), c + Vector2(9, 0), c + Vector2(0, 9), c + Vector2(-9, 0)])
			draw_colored_polygon(pts, accent if focused else swatch)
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
