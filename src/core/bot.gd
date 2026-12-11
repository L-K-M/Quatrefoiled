extends RefCounted
## A computer glazier. Plans a placement for the piece in play (or for the
## other one on the table) and presses buttons to get there.

const Defs = preload("res://src/core/defs.gd")
const Pad = preload("res://src/core/pad.gd")

const EASY := 0
const NORMAL := 1
const HARD := 2

# think: ticks before acting; gap: ticks between presses; drop: ticks before
# the hard drop; slip: chance of a careless placement; swap: chance of
# considering the other table piece; aim: how much a tall rival attracts it.
const SKILL: Array = [
	{"think": 28, "gap": 9, "drop": 10, "slip": 0.30, "swap": 0.0, "aim": 0.0},
	{"think": 12, "gap": 5, "drop": 4, "slip": 0.08, "swap": 0.6, "aim": 0.5},
	{"think": 3, "gap": 3, "drop": 0, "slip": 0.0, "swap": 1.0, "aim": 1.0},
]
const LINE_VALUE: Array[float] = [0.0, 1.0, 3.5, 7.0, 12.0]

var player
var host
var level := NORMAL
var rng := RandomNumberGenerator.new()
var pad := Pad.new()

var _planned := false
var _planned_pieces := -1
var _plan_swap := false
var _plan_rot := 0
var _plan_px := 0
var _wait := 0
var _gap := 0
var _dropping := false
var _last_rot := -1
var _last_px := -999
var _act_pending := false
var _stuck := 0
var _heights := PackedInt32Array()
var _clear_buf := PackedInt32Array()


func _init(p_player, p_host, p_level: int, p_seed: int) -> void:
	player = p_player
	host = p_host
	level = p_level
	rng.seed = p_seed
	_heights.resize(Defs.WELL_W)
	_clear_buf.resize(Defs.WELL_W * Defs.ROWS)


func poll() -> Pad:
	pad.clear()
	if not player.alive or player.clear_timer > 0 or not player.well.has_piece:
		_planned = false
		_act_pending = false
		_stuck = 0
		return pad
	if not _planned or _planned_pieces != player.pieces:
		var cfg: Dictionary = SKILL[level]
		_plan()
		_planned = true
		_planned_pieces = player.pieces
		_dropping = false
		_act_pending = false
		_stuck = 0
		_wait = int(cfg.think) + rng.randi_range(0, int(cfg.think) / 2 + 1)
		_gap = 0
		return pad
	if _dropping:
		_wait -= 1
		if _wait <= 0:
			pad.hard = true
			_dropping = false
			_planned = false
		return pad
	if _wait > 0:
		_wait -= 1
		return pad
	if _gap > 0:
		_gap -= 1
		return pad
	var w = player.well
	if _act_pending:
		if w.rot == _last_rot and w.px == _last_px:
			_stuck += 1
			if _stuck >= 2:
				_dropping = true
				_wait = 0
				_act_pending = false
				return pad
		else:
			_stuck = 0
		_act_pending = false
	if _plan_swap:
		pad.swap = true
		_plan_swap = false
		_gap = int(SKILL[level].gap)
		return pad
	if w.rot != _plan_rot:
		if posmod(_plan_rot - w.rot, 4) == 3:
			pad.rot_ccw = true
		else:
			pad.rot_cw = true
		_last_rot = w.rot
		_last_px = w.px
		_act_pending = true
		_gap = int(SKILL[level].gap)
		return pad
	if w.px != _plan_px:
		pad.right = w.px < _plan_px
		pad.left = w.px > _plan_px
		_last_rot = w.rot
		_last_px = w.px
		_act_pending = true
		_gap = int(SKILL[level].gap)
		return pad
	_dropping = true
	_wait = int(SKILL[level].drop)
	return pad


func _plan() -> void:
	var cfg: Dictionary = SKILL[level]
	var w = player.well
	var base: PackedInt32Array = w.cells
	var options: Array = []
	var slots: Array = [0]
	if rng.randf() < float(cfg.swap):
		slots.append(1)
	var aim_weight: float = float(cfg.aim)
	for slot: int in slots:
		var g: Dictionary = player.table[slot]
		var shape: int = g.shape
		var turns := 1 if shape == Defs.O else (2 if shape == Defs.I or shape == Defs.S or shape == Defs.Z else 4)
		var aim_val := _aim(g.color) if aim_weight > 0.0 else 0.0
		for rot in turns:
			var cells: Array = Defs.SHAPES[shape][rot]
			var min_cx := 9
			var max_cx := -9
			for c: Vector2i in cells:
				min_cx = mini(min_cx, c.x)
				max_cx = maxi(max_cx, c.x)
			for px in range(-min_cx, Defs.WELL_W - max_cx):
				var py := _drop_row(base, shape, rot, px)
				if py == -9999:
					continue
				var sim := base.duplicate()
				var lines := _set_and_clear(sim, shape, rot, px, py)
				var score := _evaluate(sim, lines)
				if aim_weight > 0.0:
					if lines > 0:
						var spotless := _is_empty(sim)
						var total_atk: int = Defs.ATTACK_BY_LINES[mini(lines, 4)] + mini(player.combo, Defs.COMBO_BONUS_CAP)
						if spotless:
							total_atk += Defs.ALL_CLEAR_BONUS
						var cancelled: int = mini(player.tray_rows(), total_atk)
						var max_send: int = maxi(0, total_atk - (Defs.SINGLE_STAYS_HOME if lines == 1 else 0))
						var sendable: int = mini(total_atk - cancelled, max_send)
						if sendable > 0:
							score += aim_val * aim_weight * minf(float(sendable), 4.0) * 0.6
					elif slots.size() > 1:
						score -= aim_val * aim_weight * 0.25
				options.append([score, slot == 1, rot, px])
	if options.is_empty():
		_plan_swap = false
		_plan_rot = w.rot
		_plan_px = w.px
		return
	options.sort_custom(func(a, b): return a[0] > b[0])
	var pick: Array = options[0]
	if rng.randf() < float(cfg.slip):
		pick = options[rng.randi_range(0, mini(options.size() - 1, options.size() / 3))]
	_plan_swap = pick[1]
	_plan_rot = pick[2]
	_plan_px = pick[3]


static func _is_empty(cells: PackedInt32Array) -> bool:
	for v in cells:
		if v != Defs.EMPTY:
			return false
	return true


static func _fits(cells: PackedInt32Array, shape: int, rot: int, px: int, py: int) -> bool:
	for c: Vector2i in Defs.SHAPES[shape][rot]:
		var x := px + c.x
		var y := py - c.y
		if x < 0 or x >= Defs.WELL_W or y < 0:
			return false
		if y < Defs.ROWS and cells[y * Defs.WELL_W + x] != Defs.EMPTY:
			return false
	return true


static func _drop_row(cells: PackedInt32Array, shape: int, rot: int, px: int) -> int:
	var py := Defs.WELL_H + 3
	if not _fits(cells, shape, rot, px, py):
		return -9999
	while py > 0 and _fits(cells, shape, rot, px, py - 1):
		py -= 1
	return py


func _set_and_clear(cells: PackedInt32Array, shape: int, rot: int, px: int, py: int) -> int:
	for c: Vector2i in Defs.SHAPES[shape][rot]:
		cells[(py - c.y) * Defs.WELL_W + px + c.x] = Defs.RUBY
	var full: Array[int] = []
	for y in Defs.ROWS:
		var ok := true
		var base := y * Defs.WELL_W
		for x in Defs.WELL_W:
			if cells[base + x] == Defs.EMPTY:
				ok = false
				break
		if ok:
			full.append(y)
	if full.is_empty():
		return 0
	_clear_buf.fill(Defs.EMPTY)
	var dst := 0
	var it := 0
	for y in Defs.ROWS:
		if it < full.size() and full[it] == y:
			it += 1
			continue
		var from := y * Defs.WELL_W
		var to := dst * Defs.WELL_W
		for x in Defs.WELL_W:
			_clear_buf[to + x] = cells[from + x]
		dst += 1
	for i in cells.size():
		cells[i] = _clear_buf[i]
	return full.size()


func _evaluate(cells: PackedInt32Array, lines: int) -> float:
	var holes := 0
	var total := 0
	var top := 0
	for x in Defs.WELL_W:
		var h := 0
		var roofed := false
		for y in range(Defs.ROWS - 1, -1, -1):
			if cells[y * Defs.WELL_W + x] != Defs.EMPTY:
				if not roofed:
					h = y + 1
					roofed = true
			elif roofed:
				holes += 1
		_heights[x] = h
		total += h
		top = maxi(top, h)
	var bump := 0
	for x in range(1, Defs.WELL_W):
		bump += absi(_heights[x] - _heights[x - 1])
	var line_value: float = LINE_VALUE[mini(lines, 4)]
	if (top >= 13 or player.tray_rows() >= 3) and lines == 1:
		line_value = 3.0
	if lines > 0 and player.combo > 0:
		line_value += 1.5 * mini(player.combo, Defs.COMBO_BONUS_CAP)
	if lines > 0 and top == 0:
		line_value += 8.0
	return line_value - 4.5 * holes - 1.4 * bump - 0.45 * total - 0.9 * top


## Clear glass goes everywhere, so it has no favourite; a colour is worth
## more the taller its window stands.
func _aim(color: int) -> float:
	if color == Defs.CLEAR:
		return 0.3
	for q in host.players:
		if q != player and q.alive and q.color == color:
			return 0.9 * q.well.max_height() / float(Defs.WELL_H)
	return 0.0
