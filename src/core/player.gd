extends RefCounted
## One glazier: a window, the cutting table with its two pieces, the tray of
## cullet waiting to land, and the timers that drive the falling piece.

const Defs = preload("res://src/core/defs.gd")
const Well = preload("res://src/core/well.gd")
const Pad = preload("res://src/core/pad.gd")

var index := 0
var color := 0                 # this glazier's own glass colour
var host: WeakRef               # the Round that owns this player (weak: the round owns the players)
var well := Well.new()
var rng := RandomNumberGenerator.new()

var alive := true
var rank := 0
var table: Array = []          # [{shape, color}, {shape, color}]; [0] is the piece in play
var draw_index := 0
var tray: Array = []           # oldest first: {rows, ready, from}
var combo := 0
var best_combo := 0             # the longest run of shattering drops this round
var lines := 0
var pieces := 0
var sent := 0
var deflected := 0
var swaps := 0
var ticks_alive := 0

var fall_timer := 0
var lock_timer := 0
var lock_resets := 0
var lowest_py := 0
var clear_timer := 0
var clearing_rows: Array[int] = []
var clear_color := 0
var last_dir := 0
var das_dir := 0
var das_timer := 0
var arr_timer := 0
var next_pid := 1
var cullet_pid := 1000000


func begin(p_index: int, p_color: int, p_host: RefCounted, p_seed: int) -> void:
	index = p_index
	color = p_color
	host = weakref(p_host)
	rng.seed = p_seed
	well.clear()
	alive = true
	rank = 0
	table = []
	draw_index = 0
	tray = []
	combo = 0
	best_combo = 0
	lines = 0
	pieces = 0
	sent = 0
	deflected = 0
	swaps = 0
	ticks_alive = 0
	clear_timer = 0
	clearing_rows = []
	last_dir = 0
	das_dir = 0
	das_timer = 0
	arr_timer = 0
	next_pid = 1
	cullet_pid = 1000000


## The glass this glazier can receive: every living rival's colour and clear.
func _h():
	return host.get_ref()


## The round's current tick.
func now() -> int:
	return _h().tick


func palette() -> Array[int]:
	var out: Array[int] = []
	for q in _h().players:
		if q != self and q.alive:
			out.append(q.color)
	out.append(Defs.CLEAR)
	return out


func tray_rows() -> int:
	var n := 0
	for b: Dictionary in tray:
		n += b.rows
	return n


func add_pending(rows: int, ready: int, from: int) -> void:
	tray.append({"rows": rows, "ready": ready, "from": from})


## Cancels up to n rows of waiting cullet, oldest first. Returns the count.
func cancel_pending(n: int) -> int:
	var done := 0
	while done < n and not tray.is_empty():
		var take: int = mini(tray[0].rows, n - done)
		tray[0].rows -= take
		done += take
		if tray[0].rows == 0:
			tray.pop_front()
	return done


## A window has shattered: its colour leaves the game, and glass of that
## colour still on tables or in play is re-cut in a living rival's colour.
func recolor(dead_color: int) -> void:
	var pal := palette()
	if pal.size() > 1:
		pal.erase(Defs.CLEAR)   # a living rival's colour, never clear glass
	for g: Dictionary in table:
		if g.color == dead_color:
			g.color = pal[rng.randi() % pal.size()]
	if well.has_piece and well.color == dead_color:
		well.color = table[0].color
	if clear_timer > 0 and clear_color == dead_color:
		clear_color = table[0].color


## Starts the piece on the table. Returns false (and is eliminated) if the
## window is full where the piece would appear.
func spawn_active() -> bool:
	var g: Dictionary = table[0]
	if not well.spawn(g.shape, g.color, next_pid):
		_h().eliminate(self)
		return false
	next_pid += 1
	fall_timer = Defs.fall_ticks(_h().play_ticks)
	lock_timer = Defs.LOCK_DELAY_TICKS
	lock_resets = 0
	lowest_py = well.py
	_h().push_event("spawn", {"player": index})
	return true


func step(pad: Pad) -> void:
	if not alive:
		return
	ticks_alive += 1
	if clear_timer > 0:
		_charge_das(pad)
		clear_timer -= 1
		if clear_timer == 0:
			_finish_clear()
		return
	if not well.has_piece:
		return
	_move_horizontal(pad)
	if pad.rot_cw:
		var was_grounded := well.grounded()
		if well.try_rotate(1):
			_touch(was_grounded)
	if pad.rot_ccw:
		var was_grounded := well.grounded()
		if well.try_rotate(-1):
			_touch(was_grounded)
	if pad.swap:
		if _swap():
			return
	if pad.hard:
		well.try_move(0, -well.drop_distance())
		_lock()
		return
	if well.grounded():
		lock_timer -= 1
		if lock_timer <= 0:
			_lock()
		return
	var interval: int = Defs.fall_ticks(_h().play_ticks)
	if pad.soft:
		interval = mini(interval, Defs.SOFT_DROP_TICKS)
		fall_timer = mini(fall_timer, interval)
	fall_timer -= 1
	if fall_timer <= 0:
		fall_timer = interval
		if well.try_move(0, -1) and well.py < lowest_py:
			lowest_py = well.py
			lock_timer = Defs.LOCK_DELAY_TICKS
			lock_resets = 0


func _input_dir(pad: Pad) -> int:
	if pad.left and pad.right:
		return last_dir
	if pad.left:
		last_dir = -1
		return -1
	if pad.right:
		last_dir = 1
		return 1
	return 0


func _charge_das(pad: Pad) -> void:
	var dir := _input_dir(pad)
	if dir == 0:
		das_dir = 0
		return
	if dir != das_dir:
		das_dir = dir
		das_timer = Defs.DAS_TICKS
		return
	if das_timer > 0:
		das_timer -= 1
		if das_timer == 0:
			arr_timer = 0


func _move_horizontal(pad: Pad) -> void:
	var dir := _input_dir(pad)
	if dir == 0:
		das_dir = 0
		return
	if dir != das_dir:
		das_dir = dir
		das_timer = Defs.DAS_TICKS
		var was_grounded := well.grounded()
		if well.try_move(dir, 0):
			_touch(was_grounded)
		return
	if das_timer > 0:
		das_timer -= 1
		if das_timer > 0:
			return
	else:
		arr_timer -= 1
		if arr_timer > 0:
			return
	arr_timer = Defs.ARR_TICKS
	var was_grounded := well.grounded()
	if well.try_move(dir, 0):
		_touch(was_grounded)


func _touch(was_grounded: bool = false) -> void:
	if (was_grounded or well.grounded()) and lock_resets < Defs.LOCK_RESET_MAX:
		lock_timer = Defs.LOCK_DELAY_TICKS
		lock_resets += 1


func _swap() -> bool:
	var keep := {"shape": well.shape, "rot": well.rot, "px": well.px, "py": well.py, "color": well.color, "pid": well.pid}
	var current: Dictionary = table[0]
	table[0] = table[1]
	table[1] = current
	var g: Dictionary = table[0]
	if not well.spawn(g.shape, g.color, next_pid):
		table[1] = table[0]
		table[0] = current
		well.shape = keep.shape
		well.rot = keep.rot
		well.px = keep.px
		well.py = keep.py
		well.color = keep.color
		well.pid = keep.pid
		well.has_piece = true
		return false
	next_pid += 1
	fall_timer = Defs.fall_ticks(_h().play_ticks)
	lock_timer = Defs.LOCK_DELAY_TICKS
	lock_resets = 0
	lowest_py = well.py
	swaps += 1
	_h().push_event("swap", {"player": index})
	return true


func _lock() -> void:
	var rows := well.lock_piece()
	pieces += 1
	if well.locked_out:
		combo = 0
		_h().eliminate(self)
		return
	if rows.is_empty():
		combo = 0
		_after_lock()
		return
	combo += 1
	best_combo = maxi(best_combo, combo)
	lines += rows.size()
	clearing_rows = rows
	clear_color = well.color
	clear_timer = Defs.CLEAR_DELAY_TICKS
	_h().push_event("clear", {"player": index, "rows": rows.duplicate(), "color": clear_color})


func _finish_clear() -> void:
	var n := clearing_rows.size()
	well.remove_rows(clearing_rows)
	clearing_rows = []
	var total: int = Defs.ATTACK_BY_LINES[mini(n, 4)] + mini(combo - 1, Defs.COMBO_BONUS_CAP)
	var spotless: bool = well.is_empty()
	if spotless:
		total += Defs.ALL_CLEAR_BONUS
	_h().resolve_volley(self, total, clear_color, n, spotless)
	_after_lock()


func _after_lock() -> void:
	_h().land_cullet(self)
	if not alive:
		return
	table[0] = table[1]
	table[1] = _h().draw_piece(self)
	spawn_active()
