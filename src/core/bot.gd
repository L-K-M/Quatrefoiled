extends RefCounted
## A computer glazier. Plans a placement for the piece in play (or for the
## other one on the table) and presses buttons to get there.

const Defs = preload("res://src/core/defs.gd")
const Pad = preload("res://src/core/pad.gd")
const Round = preload("res://src/core/round.gd")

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

# Planning is the expensive part of a bot's tick, and every window gets a
# new piece at the same moment when a round starts, so at most one bot
# plans on any tick of a round; the others wait a tick.
static var _plan_round := 0
static var _plan_tick := -1

var player
var host
var level := NORMAL
var rng := RandomNumberGenerator.new()
var pad := Pad.new()

var _planned := false
var _planned_pieces := -1
var _plan_swap := false
# The piece (by count) whose swap was refused: no more swaps are planned for it.
var _no_swap_pieces := -1
var _plan_shape := -1
var _plan_rot := 0
var _plan_px := 0
var _wait := 0
var _gap := 0
var _dropping := false


func _init(p_player, p_host, p_level: int, p_seed: int) -> void:
	player = p_player
	host = p_host
	level = p_level
	rng.seed = p_seed


## The buttons this bot holds or presses on the coming tick.
func poll() -> Pad:
	pad.clear()
	if not player.alive or player.clear_timer > 0 or not player.well.has_piece:
		_planned = false
		return pad
	if not _planned or _planned_pieces != player.pieces:
		if _plan_round == host.get_instance_id() and _plan_tick == host.tick:
			return pad
		_plan_round = host.get_instance_id()
		_plan_tick = host.tick
		var cfg: Dictionary = SKILL[level]
		_plan()
		_planned = true
		_planned_pieces = player.pieces
		_dropping = false
		_wait = int(cfg.think) + rng.randi_range(0, int(cfg.think) / 2 + 1)
		_gap = 0
		return pad
	# During the count-in nothing reaches the window, so nothing is pressed:
	# a press now would be lost, and the plan with it.
	if host.state != Round.PLAYING:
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
	if _plan_swap:
		pad.swap = true
		_plan_swap = false
		_gap = int(SKILL[level].gap)
		return pad
	if w.shape != _plan_shape:
		# The swap was refused (no room for the other piece), so the plan is
		# for a shape that is not in play: think again, without the swap, or
		# the same window would choose the same refused swap again.
		_no_swap_pieces = player.pieces
		_planned = false
		return pad
	if w.rot != _plan_rot:
		pad.rot_cw = true
		_gap = int(SKILL[level].gap)
		return pad
	if w.px != _plan_px:
		pad.right = w.px < _plan_px
		pad.left = w.px > _plan_px
		_gap = int(SKILL[level].gap)
		return pad
	_dropping = true
	_wait = int(SKILL[level].drop)
	return pad


func _plan() -> void:
	var cfg: Dictionary = SKILL[level]
	var w = player.well
	var base: PackedInt32Array = w.cells.duplicate()
	var survey := _survey(base)
	var options: Array = []
	var slots: Array = [0]
	if rng.randf() < float(cfg.swap) and _no_swap_pieces != player.pieces:
		slots.append(1)
	for slot: int in slots:
		var g: Dictionary = player.table[slot]
		var shape: int = g.shape
		var aim := _aim(g.color) * float(cfg.aim)
		var turns := 2 if shape == Defs.I or shape == Defs.O or shape == Defs.S or shape == Defs.Z else 4
		for rot in turns:
			for px in range(-3, Defs.WELL_W + 1):
				var py := _drop_row(base, shape, rot, px)
				if py == -9999 or _locks_out(shape, rot, py):
					continue
				var score := _score(base, survey, shape, rot, px, py) + aim
				options.append([score, slot == 1, rot, px, shape])
	if options.is_empty():
		_plan_swap = false
		_plan_shape = w.shape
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
	_plan_shape = pick[4]


## A piece that sets entirely above the window shatters it, whatever rows
## it would complete.
static func _locks_out(shape: int, rot: int, py: int) -> bool:
	for c: Vector2i in Defs.SHAPES[shape][rot]:
		if py - c.y < Defs.WELL_H:
			return false
	return true


## Column heights and the holes under them, measured once per plan.
static func _survey(cells: PackedInt32Array) -> Dictionary:
	var heights := PackedInt32Array()
	heights.resize(Defs.WELL_W)
	var holes := 0
	for x in Defs.WELL_W:
		var roofed := false
		for y in range(Defs.ROWS - 1, -1, -1):
			if cells[y * Defs.WELL_W + x] != Defs.EMPTY:
				if not roofed:
					heights[x] = y + 1
					roofed = true
			elif roofed:
				holes += 1
	return {"heights": heights, "holes": holes}


## What _evaluate() would say about the window with the piece set at
## (px, py), without copying and rescanning the window for every
## placement: a piece that completes no row only changes the columns it
## touches. Rows it completes, and the rare piece that slips under a
## column's top, take the full way round.
func _score(base: PackedInt32Array, survey: Dictionary, shape: int, rot: int, px: int, py: int) -> float:
	var cells: Array = Defs.SHAPES[shape][rot]
	var before: PackedInt32Array = survey.heights
	var heights: PackedInt32Array = before.duplicate()
	var holes: int = survey.holes
	var simple := true
	for c: Vector2i in cells:
		base[(py - c.y) * Defs.WELL_W + px + c.x] = Defs.RUBY
	for c: Vector2i in cells:
		var x := px + c.x
		var y := py - c.y
		if y < before[x] or _row_full(base, y):
			simple = false
		heights[x] = maxi(heights[x], y + 1)
	var score: float
	if simple:
		# the empty panes between a column's old top and the piece's lowest
		# pane in it are new holes (a piece's panes in a column touch)
		for x in Defs.WELL_W:
			if heights[x] != before[x]:
				var low := Defs.ROWS
				for c: Vector2i in cells:
					if px + c.x == x:
						low = mini(low, py - c.y)
				holes += low - before[x]
		var total := 0
		var top := 0
		var bump := 0
		for x in Defs.WELL_W:
			total += heights[x]
			top = maxi(top, heights[x])
			if x > 0:
				bump += absi(heights[x] - heights[x - 1])
		score = LINE_VALUE[0] - 4.5 * holes - 1.4 * bump - 0.45 * total - 0.9 * top
	for c: Vector2i in cells:
		base[(py - c.y) * Defs.WELL_W + px + c.x] = Defs.EMPTY
	if not simple:
		var sim := base.duplicate()
		score = _evaluate(sim, _set_and_clear(sim, shape, rot, px, py))
	return score


static func _row_full(cells: PackedInt32Array, y: int) -> bool:
	for x in Defs.WELL_W:
		if cells[y * Defs.WELL_W + x] == Defs.EMPTY:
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


## Row at which the piece comes to rest when dropped from the top of the
## window, or -9999 if it cannot be placed in that column at all.
static func _drop_row(cells: PackedInt32Array, shape: int, rot: int, px: int) -> int:
	var py := Defs.WELL_H + 3
	if not _fits(cells, shape, rot, px, py):
		return -9999
	while py > 0 and _fits(cells, shape, rot, px, py - 1):
		py -= 1
	return py


static func _set_and_clear(cells: PackedInt32Array, shape: int, rot: int, px: int, py: int) -> int:
	for c: Vector2i in Defs.SHAPES[shape][rot]:
		cells[(py - c.y) * Defs.WELL_W + px + c.x] = Defs.RUBY
	var full: Array[int] = []
	for y in Defs.ROWS:
		var ok := true
		for x in Defs.WELL_W:
			if cells[y * Defs.WELL_W + x] == Defs.EMPTY:
				ok = false
				break
		if ok:
			full.append(y)
	if full.is_empty():
		return 0
	var out := PackedInt32Array()
	out.resize(cells.size())
	out.fill(Defs.EMPTY)
	var dst := 0
	var it := 0
	for y in Defs.ROWS:
		if it < full.size() and full[it] == y:
			it += 1
			continue
		for x in Defs.WELL_W:
			out[dst * Defs.WELL_W + x] = cells[y * Defs.WELL_W + x]
		dst += 1
	for i in cells.size():
		cells[i] = out[i]
	return full.size()


func _evaluate(cells: PackedInt32Array, lines: int) -> float:
	var heights := PackedInt32Array()
	heights.resize(Defs.WELL_W)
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
				holes += 1          # an empty pane under glass
		heights[x] = h
		total += h
		top = maxi(top, h)
	var bump := 0
	for x in range(1, Defs.WELL_W):
		bump += absi(heights[x] - heights[x - 1])
	var line_value: float = LINE_VALUE[mini(lines, 4)]
	if (top >= 13 or player.tray_rows() >= 3) and lines == 1:
		line_value = 3.0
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
