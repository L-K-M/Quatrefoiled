extends RefCounted
## One window: a grid of glass plus the piece falling into it.
## Row 0 is the bottom row; rows WELL_H..ROWS-1 are the hidden buffer above.

const Defs = preload("res://src/core/defs.gd")

var cells := PackedInt32Array()
var pids := PackedInt32Array()

var has_piece := false
var shape := 0
var rot := 0
var px := 0
var py := 0
var color := 0
var pid := 0
var locked_out := false


func _init() -> void:
	cells.resize(Defs.WELL_W * Defs.ROWS)
	pids.resize(Defs.WELL_W * Defs.ROWS)
	clear()


func clear() -> void:
	cells.fill(Defs.EMPTY)
	pids.fill(0)
	has_piece = false
	locked_out = false


func cell_at(x: int, y: int) -> int:
	return cells[y * Defs.WELL_W + x]


## Well coordinates of the piece in play.
func piece_cells(out: Array) -> void:
	piece_cells_at(shape, rot, px, py, out)


func piece_cells_at(p_shape: int, p_rot: int, p_px: int, p_py: int, out: Array) -> void:
	out.clear()
	for c: Vector2i in Defs.SHAPES[p_shape][p_rot]:
		out.append(Vector2i(p_px + c.x, p_py - c.y))


## True if the piece would overlap glass or leave the well sideways or below.
func collides_at(p_shape: int, p_rot: int, p_px: int, p_py: int) -> bool:
	for c: Vector2i in Defs.SHAPES[p_shape][p_rot]:
		var x := p_px + c.x
		var y := p_py - c.y
		if x < 0 or x >= Defs.WELL_W or y < 0:
			return true
		if y < Defs.ROWS and cells[y * Defs.WELL_W + x] != Defs.EMPTY:
			return true
	return false


func grounded() -> bool:
	return collides_at(shape, rot, px, py - 1)


func try_move(dx: int, dy: int) -> bool:
	if not has_piece or collides_at(shape, rot, px + dx, py + dy):
		return false
	px += dx
	py += dy
	return true


func try_rotate(dir: int) -> bool:
	if not has_piece:
		return false
	var to := posmod(rot + dir, 4)
	for k: Vector2i in Defs.KICKS[Defs.KICK_KIND[shape]][rot * 4 + to]:
		if not collides_at(shape, to, px + k.x, py + k.y):
			rot = to
			px += k.x
			py += k.y
			return true
	return false


func drop_distance() -> int:
	var d := 0
	while not collides_at(shape, rot, px, py - d - 1):
		d += 1
	return d


## Puts a piece at the top of the window. Returns false if the window is
## full where it would appear.
func spawn(p_shape: int, p_color: int, p_pid: int) -> bool:
	shape = p_shape
	color = p_color
	pid = p_pid
	rot = 0
	px = 3
	var low := 0
	for c: Vector2i in Defs.SHAPES[p_shape][0]:
		low = maxi(low, c.y)
	py = Defs.WELL_H - 1 + low
	if p_shape == Defs.O:
		py -= 1
	has_piece = false
	for lift in 3:
		if not collides_at(shape, rot, px, py + lift):
			py += lift
			has_piece = true
			return true
	return false


## Sets the piece in play into the grid. Returns the full rows, bottom first.
func lock_piece() -> Array[int]:
	has_piece = false
	locked_out = false
	var visible := false
	for c: Vector2i in Defs.SHAPES[shape][rot]:
		var x := px + c.x
		var y := py - c.y
		if y < Defs.WELL_H:
			visible = true
		if y >= Defs.ROWS:
			locked_out = true
			continue
		cells[y * Defs.WELL_W + x] = color
		pids[y * Defs.WELL_W + x] = pid
	if not visible:
		locked_out = true
	var rows: Array[int] = []
	for y in Defs.ROWS:
		var full := true
		var base := y * Defs.WELL_W
		for x in Defs.WELL_W:
			if cells[base + x] == Defs.EMPTY:
				full = false
				break
		if full:
			rows.append(y)
	return rows


static func _drop_rows(src: PackedInt32Array, rows: Array[int], fill: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(src.size())
	out.fill(fill)
	var dst := 0
	var it := 0
	for y in Defs.ROWS:
		if it < rows.size() and rows[it] == y:
			it += 1
			continue
		var from := y * Defs.WELL_W
		var to := dst * Defs.WELL_W
		for x in Defs.WELL_W:
			out[to + x] = src[from + x]
		dst += 1
	return out


## Removes the given rows (ascending); everything above falls by one per row.
func remove_rows(rows: Array[int]) -> void:
	cells = _drop_rows(cells, rows, Defs.EMPTY)
	pids = _drop_rows(pids, rows, 0)


## Pushes the window up by n rows of cullet, each with one gap at holes[i].
## Every cullet pane gets its own id so that it is drawn as a separate shard.
func insert_cullet(n: int, holes: PackedInt32Array, first_pid: int) -> bool:
	n = mini(n, Defs.ROWS)
	var overflowed := false
	for y in range(Defs.ROWS - n, Defs.ROWS):
		var base := y * Defs.WELL_W
		for x in Defs.WELL_W:
			if cells[base + x] != Defs.EMPTY:
				overflowed = true
				break
		if overflowed:
			break
	for y in range(Defs.ROWS - 1, n - 1, -1):
		var to := y * Defs.WELL_W
		var from := (y - n) * Defs.WELL_W
		for x in Defs.WELL_W:
			cells[to + x] = cells[from + x]
			pids[to + x] = pids[from + x]
	for i in n:
		var base := i * Defs.WELL_W
		var hole := holes[i]
		for x in Defs.WELL_W:
			cells[base + x] = Defs.EMPTY if x == hole else Defs.CULLET
			pids[base + x] = first_pid + i * Defs.WELL_W + x
	return overflowed


## Number of rows the stack reaches above the bottom.
func max_height() -> int:
	for y in range(Defs.ROWS - 1, -1, -1):
		var base := y * Defs.WELL_W
		for x in Defs.WELL_W:
			if cells[base + x] != Defs.EMPTY:
				return y + 1
	return 0


func is_empty() -> bool:
	for v in cells:
		if v != Defs.EMPTY:
			return false
	return true
