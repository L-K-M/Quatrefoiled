extends SceneTree
## Headless rule tests.
## Run: godot --headless --path . -s tests/run_tests.gd

const Defs = preload("res://src/core/defs.gd")
const Well = preload("res://src/core/well.gd")
const Pad = preload("res://src/core/pad.gd")
const Round = preload("res://src/core/round.gd")
const Match = preload("res://src/core/match.gd")
const Bot = preload("res://src/core/bot.gd")
const Devices = preload("res://src/game/devices.gd")

var _checks := 0
var _failures := 0


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("  FAIL: ", what)


func _initialize() -> void:
	test_shapes()
	test_kick_tables_srs()
	test_auto_render_scale()
	test_spawn_and_kicks()
	test_rows_and_cullet()
	test_fair_draws_and_opening_palettes()
	test_volley_routing()
	test_offset_and_landing()
	test_elimination()
	test_tide_during_clear()
	test_input_timing()
	test_tap_latch()
	test_determinism()
	test_bot_round()
	test_bot_planning()
	test_match()
	print("run_tests: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func playing_round(p_seed: int = 1) -> Round:
	var r := Round.new()
	r.setup(p_seed)
	r.state = Round.PLAYING
	return r


func force_piece(p, shape: int, rot: int, px: int, py: int, color: int) -> void:
	var w = p.well
	w.has_piece = true
	w.shape = shape
	w.rot = rot
	w.px = px
	w.py = py
	w.color = color
	w.pid = 900000


## A vertical I in column 0 that completes the given number of bottom rows.
## A stray pane higher up keeps the window from being left spotless.
func fill_rows(p, rows: int, color: int) -> void:
	for y in rows:
		for x in range(1, Defs.WELL_W):
			p.well.cells[y * Defs.WELL_W + x] = Defs.AMBER
	p.well.cells[10 * Defs.WELL_W + 5] = Defs.AMBER
	force_piece(p, Defs.I, 3, -1, 3, color)   # rows 3..0 of column 0


func settle(r: Round) -> void:
	for i in Defs.CLEAR_DELAY_TICKS:
		r.step([])


func last_event(r: Round, type: String) -> Dictionary:
	for i in range(r.events.size() - 1, -1, -1):
		if r.events[i].type == type:
			return r.events[i]
	return {}


func trays_except(r: Round, skip: Array) -> int:
	var n := 0
	for p in r.players:
		if not skip.has(p.index):
			n += p.tray_rows()
	return n


func test_auto_render_scale() -> void:
	var Settings = load("res://src/game/settings.gd")
	check(Settings.auto_fraction(1.0) == 1.0 and Settings.auto_fraction(1.25) == 1.0, "Auto draws a 1x screen at full size")
	check(Settings.auto_fraction(2.0) == 0.6 and Settings.auto_fraction(3.0) == 0.6, "Auto draws a Retina screen at 60%")
	check(is_equal_approx(Settings.auto_fraction(1.5), 2.0 / 3.0) and Settings.auto_fraction(1.75) * 1.75 >= 1.0, "Auto never goes below the point resolution")


func test_shapes() -> void:
	for s in Defs.SHAPE_COUNT:
		for rot in 4:
			var cells: Array = Defs.SHAPES[s][rot]
			var seen := {}
			for c: Vector2i in cells:
				seen[c] = true
			check(cells.size() == 4 and seen.size() == 4, "%s rot %d has four distinct cells" % [Defs.SHAPE_NAMES[s], rot])
			var reach := 1
			var frontier: Array = [cells[0]]
			var visited := {cells[0]: true}
			while not frontier.is_empty():
				var c: Vector2i = frontier.pop_back()
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n: Vector2i = c + d
					if seen.has(n) and not visited.has(n):
						visited[n] = true
						reach += 1
						frontier.append(n)
			check(reach == 4, "%s rot %d is connected" % [Defs.SHAPE_NAMES[s], rot])


## The kick tables must match SRS as published on tetris.wiki (positive y
## up, rotation 1 clockwise on screen); the game applies them with py up.
func test_kick_tables_srs() -> void:
	check(Defs.KICKS[0][0 * 4 + 1] == [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)], "JLSTZ 0->1 matches SRS")
	check(Defs.KICKS[0][0 * 4 + 3] == [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)], "JLSTZ 0->3 matches SRS")
	check(Defs.KICKS[0][3 * 4 + 0] == [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)], "JLSTZ 3->0 matches SRS")
	check(Defs.KICKS[1][0 * 4 + 1] == [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)], "I 0->1 matches SRS")
	check(Defs.KICKS[1][1 * 4 + 0] == [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)], "I 1->0 matches SRS")
	var o_ok := true
	for row: Array in Defs.KICKS[2]:
		for k: Vector2i in row:
			o_ok = o_ok and k == Vector2i(0, 0)
	check(o_ok, "the O piece never kicks")


func test_spawn_and_kicks() -> void:
	var w := Well.new()
	var out: Array = []
	for s in Defs.SHAPE_COUNT:
		check(w.spawn(s, Defs.RUBY, 1), "%s spawns in an empty window" % Defs.SHAPE_NAMES[s])
		w.piece_cells(out)
		var lowest := 999
		var inside := true
		for c: Vector2i in out:
			inside = inside and c.x >= 0 and c.x < Defs.WELL_W and c.y >= 0 and c.y < Defs.ROWS
			lowest = mini(lowest, c.y)
		check(inside, "%s spawns inside the window" % Defs.SHAPE_NAMES[s])
		check(lowest == Defs.WELL_H - 1 or (s == Defs.O and lowest == Defs.WELL_H - 2), "%s appears at the top of the window" % Defs.SHAPE_NAMES[s])
	# Against either wall every turn must succeed and stay inside.
	for s in Defs.SHAPE_COUNT:
		for side: int in [-1, 1]:
			w.spawn(s, Defs.RUBY, 1)
			for i in 12:
				w.try_move(side, 0)
			for turn in 4:
				var turned := w.try_rotate(1)
				w.piece_cells(out)
				var inside := true
				for c: Vector2i in out:
					inside = inside and c.x >= 0 and c.x < Defs.WELL_W and c.y >= 0
				check(turned and inside, "%s turns at the %s wall (turn %d)" % [Defs.SHAPE_NAMES[s], "left" if side < 0 else "right", turn])
	# On the floor a turn must not push the piece below row 0.
	for s in Defs.SHAPE_COUNT:
		w.spawn(s, Defs.RUBY, 1)
		w.try_move(0, -w.drop_distance())
		for turn in 4:
			w.try_rotate(1)
			w.piece_cells(out)
			var inside := true
			for c: Vector2i in out:
				inside = inside and c.y >= 0 and c.x >= 0 and c.x < Defs.WELL_W
			check(inside, "%s turns on the floor (turn %d)" % [Defs.SHAPE_NAMES[s], turn])
	# A full window has no room for a new piece.
	for i in w.cells.size():
		w.cells[i] = Defs.CULLET
	check(not w.spawn(Defs.T, Defs.RUBY, 2), "a full window refuses a spawn")


func test_rows_and_cullet() -> void:
	var w := Well.new()
	for y in 2:
		for x in Defs.WELL_W:
			if x != 3:
				w.cells[y * Defs.WELL_W + x] = Defs.RUBY
	w.cells[2 * Defs.WELL_W + 0] = Defs.SAPPHIRE
	w.spawn(Defs.I, Defs.AMBER, 7)
	w.rot = 1
	w.px = 1
	w.py = 4
	var rows := w.lock_piece()
	check(rows.size() == 1 and rows[0] == 1, "only the completed row is reported")
	check(w.cell_at(3, 1) == Defs.AMBER and w.cell_at(0, 2) == Defs.SAPPHIRE, "the piece is set into the grid")
	w.remove_rows(rows)
	check(w.cell_at(3, 0) == Defs.EMPTY and w.cell_at(0, 0) == Defs.RUBY, "the row below stays put")
	check(w.cell_at(0, 1) == Defs.SAPPHIRE, "the row above falls by one")
	check(w.cell_at(3, 0) == Defs.EMPTY, "the gap in the bottom row is still open")

	var c := Well.new()
	for x in Defs.WELL_W:
		c.cells[x] = Defs.RUBY
		c.pids[x] = 5
	var holes := PackedInt32Array([0, 9])
	c.insert_cullet(2, holes, 1000)
	var ok := true
	for x in Defs.WELL_W:
		ok = ok and c.cell_at(x, 2) == Defs.RUBY and c.pids[2 * Defs.WELL_W + x] == 5
	check(ok, "cullet lifts the old rows without changing them")
	check(c.cell_at(0, 0) == Defs.EMPTY and c.cell_at(9, 1) == Defs.EMPTY, "each cullet row has its gap")
	ok = true
	for y in 2:
		for x in Defs.WELL_W:
			var expect := Defs.EMPTY if x == holes[y] else Defs.CULLET
			ok = ok and c.cell_at(x, y) == expect
	check(ok, "the new rows are cullet apart from the gaps")
	var ids := {}
	for i in 2 * Defs.WELL_W:
		ids[c.pids[i]] = true
	check(ids.size() == 2 * Defs.WELL_W, "every cullet pane has its own id")
	check(c.max_height() == 3, "height counts the lifted row")


func test_fair_draws_and_opening_palettes() -> void:
	var r := playing_round(17)
	var seqs: Array = []
	for p in r.players:
		seqs.append([p.table[0].shape, p.table[1].shape])
	for i in range(1, r.players.size()):
		check(seqs[i] == seqs[0], "seat %d starts with the same opening shapes as seat 0" % i)

	for i in 19:
		seqs[0].append(r.draw_piece(r.players[0]).shape)
	for i in 5:
		seqs[1].append(r.draw_piece(r.players[1]).shape)
	for i in 19:
		seqs[2].append(r.draw_piece(r.players[2]).shape)
	for i in 14:
		seqs[1].append(r.draw_piece(r.players[1]).shape)
	for i in 19:
		seqs[3].append(r.draw_piece(r.players[3]).shape)

	for i in range(1, r.players.size()):
		check(seqs[i] == seqs[0], "seat %d draws the same 21-shape sequence regardless of timing" % i)

	var bags_valid := true
	for b in 3:
		var seen := {}
		for k in Defs.SHAPE_COUNT:
			seen[seqs[0][b * Defs.SHAPE_COUNT + k]] = true
		bags_valid = bags_valid and seen.size() == Defs.SHAPE_COUNT
	check(bags_valid, "every seven-piece bag contains all seven tetrominoes once")

	var all_valid := true
	var p0_colors := {}
	for s in range(1, 61):
		var rr := playing_round(s)
		for p in rr.players:
			var pal: Array[int] = p.palette()
			for g: Dictionary in p.table:
				all_valid = all_valid and pal.has(g.color) and g.color != p.color
			if p.index == 0:
				for g: Dictionary in p.table:
					p0_colors[g.color] = true
	check(all_valid, "all opening table pieces use valid rival or clear colours")
	check(p0_colors.has(Defs.SAPPHIRE) and p0_colors.has(Defs.EMERALD) and p0_colors.has(Defs.AMBER) and p0_colors.has(Defs.CLEAR),
		"seat 0 opening pieces draw from all three rivals and clear")


func test_volley_routing() -> void:
	# A single row with nothing waiting sends nothing.
	var r := playing_round()
	var p0 = r.players[0]
	fill_rows(p0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(trays_except(r, []) == 0, "a single row with nothing waiting sends nothing")
	var volley := last_event(r, "volley")
	check(volley.get("total", -1) == 1 and volley.get("sent", -1) == 0 and volley.get("lines", -1) == 1, "the single's own point stays home")

	# A single row shatters one waiting row and sends nothing.
	r = playing_round()
	p0 = r.players[0]
	p0.add_pending(1, r.tick, 2)
	fill_rows(p0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.tray_rows() == 0 and p0.deflected == 1, "a single row shatters one waiting row")
	check(trays_except(r, [0]) == 0, "and sends nothing")

	# A single in a chain breaks a waiting row with its own point and still
	# sends what the chain adds.
	r = playing_round()
	p0 = r.players[0]
	p0.add_pending(1, r.tick, 2)
	p0.combo = 1
	fill_rows(p0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.tray_rows() == 0 and p0.deflected == 1, "a chained single shatters one waiting row")
	check(r.players[1].tray_rows() == 1 and trays_except(r, [1]) == 0, "and still sends the chain's row")
	# Only the unused part of a single's defensive point stays home.
	for waiting in [0, 1, 2]:
		r = playing_round()
		p0 = r.players[0]
		p0.combo = 1
		if waiting > 0:
			p0.add_pending(waiting, r.tick, 2)
		fill_rows(p0, 1, Defs.SAPPHIRE)
		p0._lock()
		settle(r)
		volley = last_event(r, "volley")
		var expected := 1 if waiting <= 1 else 0
		check(volley.get("cancelled") == waiting and p0.deflected == waiting
			and volley.get("sent") == expected and r.players[1].tray_rows() == expected,
			"a chained single facing %d rows sends %d" % [waiting, expected])
	r = playing_round()
	p0 = r.players[0]
	fill_rows(p0, 2, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	p0.add_pending(1, r.tick, 2)
	fill_rows(p0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.tray_rows() == 0 and p0.deflected == 1, "a chained single uses its home point to break one waiting row")
	check(r.players[1].tray_rows() == 3, "a chained single still sends its chain bonus after breaking one waiting row")

	r = playing_round()
	p0 = r.players[0]
	p0.add_pending(1, r.tick, 2)
	for x in range(4, Defs.WELL_W):
		p0.well.cells[x] = Defs.AMBER
	force_piece(p0, Defs.I, 0, 0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.tray_rows() == 0 and p0.deflected == 1 and r.players[1].tray_rows() == 3,
		"a spotless single breaks one waiting row with its home point and still sends the full spotless bonus")

	# A double sends one row to the rival whose colour it is.
	r = playing_round()
	p0 = r.players[0]
	fill_rows(p0, 2, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(r.players[1].tray_rows() == 2 and trays_except(r, [1]) == 0, "sapphire glass flies to the sapphire window")
	volley = last_event(r, "volley")
	check(volley.get("sent", -1) == 2 and volley.get("lines", -1) == 2, "a double sends two rows of cullet")

	# One's own colour has no target.
	r = playing_round()
	p0 = r.players[0]
	fill_rows(p0, 2, Defs.RUBY)
	p0._lock()
	settle(r)
	check(trays_except(r, []) == 0, "one's own colour has no target")

	# Clear glass goes to the tallest rivals, as evenly as it can. Rival
	# stacks are 5, 4 and 3 rows high; each case starts from a fresh round so
	# that chains do not carry over.
	for rows: int in [2, 3, 4]:
		r = playing_round()
		p0 = r.players[0]
		r.players[2].well.cells[4 * Defs.WELL_W + 0] = Defs.CULLET
		r.players[3].well.cells[3 * Defs.WELL_W + 0] = Defs.CULLET
		r.players[1].well.cells[2 * Defs.WELL_W + 0] = Defs.CULLET
		fill_rows(p0, rows, Defs.CLEAR)
		p0._lock()
		settle(r)
		var want: Array = [[0, 1, 1], [1, 1, 1], [2, 2, 2]][rows - 2]   # seats 1, 2, 3
		check(r.players[1].tray_rows() == want[0] and r.players[2].tray_rows() == want[1] and r.players[3].tray_rows() == want[2],
			"%d row(s) of clear glass split over the tallest rivals" % (rows - 1))

	# A quad of one colour sends four rows to that colour's window.
	r = playing_round()
	p0 = r.players[0]
	fill_rows(p0, 4, Defs.EMERALD)
	p0._lock()
	settle(r)
	check(r.players[2].tray_rows() == 6 and trays_except(r, [2]) == 0, "four rows send six rows of cullet")

	# Clearing the last glass in the window adds the spotless bonus.
	for waiting in [0, 1, 2, 4]:
		r = playing_round()
		p0 = r.players[0]
		if waiting > 0:
			p0.add_pending(waiting, r.tick, 2)
		for x in range(4, Defs.WELL_W):
			p0.well.cells[x] = Defs.AMBER
		force_piece(p0, Defs.I, 0, 0, 1, Defs.SAPPHIRE)
		p0._lock()
		settle(r)
		volley = last_event(r, "volley")
		var expected := 4 - maxi(1, waiting)
		check(p0.well.is_empty() and volley.get("spotless") and volley.get("cancelled") == waiting
			and volley.get("sent") == expected and r.players[1].tray_rows() == expected,
			"a spotless single facing %d rows sends %d" % [waiting, expected])

	# A spotless single breaks a waiting row with its own point and still
	# sends the whole bonus.
	r = playing_round()
	p0 = r.players[0]
	p0.add_pending(1, r.tick, 2)
	for x in range(4, Defs.WELL_W):
		p0.well.cells[x] = Defs.AMBER
	force_piece(p0, Defs.I, 0, 0, 1, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.deflected == 1 and r.players[1].tray_rows() == 3, "a spotless single breaks a waiting row and sends the bonus")

	# The tide lifts every window and cannot be parried.
	r = playing_round()
	p0 = r.players[0]
	r.play_ticks = Defs.TIDE_START_TICKS + Defs.TIDE_FIRST_GAP_TICKS - 1
	var py_before: int = p0.well.py
	r.step([])
	check(p0.well.max_height() == 1 and r.tide_count == 1, "the tide lifts every window by one row")
	check(p0.well.py == py_before + 1, "the piece in play is lifted with its window")
	check(p0.tray_rows() == 0, "tide rows do not wait in the tray")

	# Consecutive clearing drops send more.
	r = playing_round()
	p0 = r.players[0]
	fill_rows(p0, 2, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	fill_rows(p0, 2, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.combo == 2 and r.players[1].tray_rows() == 5, "a second clearing drop in a row sends one more")
	# (two doubles: two rows, then two rows plus the chain bonus)
	force_piece(p0, Defs.O, 0, 0, 20, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	check(p0.combo == 0 and r.players[1].tray_rows() == 5, "a drop that clears nothing ends the chain")

	# Every glazier draws the same shapes, and never their own colour.
	r = playing_round(11)
	var shapes: Array = []
	var clean := true
	for i in 400:
		var g: Dictionary = r.draw_piece(r.players[0])
		shapes.append(g.shape)
		clean = clean and g.color != Defs.RUBY
	check(clean, "player 0 never draws ruby")
	var twin := playing_round(11)
	var same := true
	for i in 400:
		same = same and twin.draw_piece(twin.players[2]).shape == shapes[i]
	check(same, "all glaziers draw the same shapes in the same order")


func test_offset_and_landing() -> void:
	var r := playing_round()
	var p0 = r.players[0]
	var p1 = r.players[1]
	p0.add_pending(3, r.tick, 1)
	fill_rows(p0, 4, Defs.SAPPHIRE)
	p0._lock()
	settle(r)
	var volley := last_event(r, "volley")
	check(volley.get("cancelled", -1) == 3 and volley.get("sent", -1) == 3, "a quad cancels three waiting rows and sends the other three")
	check(p0.tray_rows() == 0 and p1.tray_rows() == 3 and p0.deflected == 3 and p0.sent == 3, "the sender's tray empties, the target keeps what was not cancelled")

	# The rows are not ready yet: locking now must not land them.
	force_piece(p1, Defs.O, 0, 0, 2, Defs.AMBER)
	p1._lock()
	check(p1.tray_rows() == 3 and p1.well.max_height() == 2, "cullet that has not waited long enough stays in the tray")
	r.step([])
	while r.tick < 18 + Defs.CULLET_DELAY_TICKS:
		r.step([])
	force_piece(p1, Defs.O, 0, 0, 20, Defs.AMBER)
	p1._lock()
	check(p1.tray_rows() == 0, "cullet lands once it has waited")
	var landed := last_event(r, "cullet")
	check(landed.get("from", -1) == 0 and landed.get("rows", -1) == 3, "the landing names the rival who sent the cullet")
	var gaps := 0
	var rows_ok := true
	for x in Defs.WELL_W:
		var v: int = p1.well.cell_at(x, 0)
		rows_ok = rows_ok and (v == Defs.CULLET or v == Defs.EMPTY)
		if v == Defs.EMPTY:
			gaps += 1
	check(rows_ok and gaps == 1, "the cullet row has one gap")

	# No more than the cap lands on a single lock.
	r = playing_round()
	p1 = r.players[1]
	p1.add_pending(12, r.tick, 0)
	force_piece(p1, Defs.O, 0, 0, 2, Defs.AMBER)
	p1._lock()
	check(p1.tray_rows() == 4 and p1.well.max_height() == 10, "at most eight rows land at once")
	var capped := last_event(r, "cullet")
	check(capped.get("from", -1) == 0 and capped.get("rows", -1) == Defs.CULLET_INSERT_CAP, "a capped landing still names its sender")

	# Two rivals' cullet landing together is blamed on the one who sent more.
	r = playing_round()
	p1 = r.players[1]
	p1.add_pending(2, r.tick, 0)
	p1.add_pending(3, r.tick, 2)
	force_piece(p1, Defs.O, 0, 0, 2, Defs.AMBER)
	p1._lock()
	var mixed := last_event(r, "cullet")
	check(mixed.get("from", -1) == 2 and mixed.get("rows", -1) == 5, "a landing from two rivals names the one who sent more")

	# An even split goes to whoever sent first.
	r = playing_round()
	p1 = r.players[1]
	p1.add_pending(2, r.tick, 3)
	p1.add_pending(2, r.tick, 1)
	force_piece(p1, Defs.O, 0, 0, 2, Defs.AMBER)
	p1._lock()
	check(last_event(r, "cullet").get("from", -1) == 3, "an even split blames the rival who sent first")

	# The tide belongs to nobody: it never names a sender.
	r = playing_round()
	r.play_ticks = Defs.TIDE_START_TICKS + Defs.TIDE_FIRST_GAP_TICKS - 1
	r.step([])
	check(r.players[0].tray_rows() == 0 and last_event(r, "tide").get("count", 0) == 1 and last_event(r, "cullet").is_empty(), "the tide lifts windows without naming a sender")


func test_elimination() -> void:
	var r := playing_round()
	var p3 = r.players[3]
	for i in p3.well.cells.size():
		p3.well.cells[i] = Defs.CULLET
	check(not p3.spawn_active(), "a full window cannot take a new piece")
	check(not p3.alive and p3.rank == 4, "the glazier is out, placed fourth")
	var saw_out := false
	for e: Dictionary in r.events:
		if e.type == "out" and e.player == 3:
			saw_out = true
	check(saw_out, "the round announces the shattered window")
	var clean := true
	for i in 300:
		for q in r.players:
			if q.alive:
				var g: Dictionary = r.draw_piece(q)
				clean = clean and g.color != Defs.AMBER and g.color != q.color
	check(clean, "no amber glass is dealt any more, and never one's own colour")
	for q in r.players:
		if q.alive:
			for g: Dictionary in q.table:
				clean = clean and g.color != Defs.AMBER
	check(clean, "amber glass already on the tables is re-cut")

	# Re-cut glass takes a living rival's colour, never clear.
	var recut_clear := false
	for s in 8:
		r = playing_round(s + 1)
		for q in r.players:
			for g: Dictionary in q.table:
				g.color = Defs.AMBER
		p3 = r.players[3]
		for i in p3.well.cells.size():
			p3.well.cells[i] = Defs.CULLET
		p3.spawn_active()
		for q in r.players:
			if q.alive:
				for g: Dictionary in q.table:
					recut_clear = recut_clear or g.color == Defs.CLEAR
	check(not recut_clear, "re-cut glass is never clear")

	# A piece that sets entirely above the window ends the game for its owner.
	r = playing_round()
	p3 = r.players[3]
	for y in range(Defs.WELL_H - 1, Defs.ROWS):
		for x in Defs.WELL_W:
			p3.well.cells[y * Defs.WELL_W + x] = Defs.CULLET
	force_piece(p3, Defs.O, 0, 0, Defs.WELL_H + 3, Defs.AMBER)
	p3._lock()
	check(not p3.alive, "setting a piece above the window shatters it")

	# Eliminating the others in turn leaves one winner with ranks 1..4.
	r = playing_round()
	for seat in [3, 2, 1]:
		var p = r.players[seat]
		for i in p.well.cells.size():
			p.well.cells[i] = Defs.CULLET
		p.spawn_active()
	var ranks: Array[int] = r.ranks()
	var sorted := ranks.duplicate()
	sorted.sort()
	check(r.state == Round.OVER, "the round ends when one window is left")
	check(sorted == [1, 2, 3, 4], "ranks are 1 to 4")
	check(ranks[0] == 1 and ranks[3] == 4, "the survivor wins, the first out is fourth")


func test_tide_during_clear() -> void:
	var r := playing_round()
	var p = r.players[0]
	fill_rows(p, 2, Defs.SAPPHIRE)
	p._lock()
	r.play_ticks = Defs.TIDE_START_TICKS + Defs.TIDE_FIRST_GAP_TICKS - 1
	settle(r)
	var cullet := 0
	for x in Defs.WELL_W:
		if p.well.cell_at(x, 0) == Defs.CULLET:
			cullet += 1
	check(cullet == Defs.WELL_W - 1, "a tide row arriving during a shatter stays in the window")
	check(p.lines == 2 and p.sent == 2, "both lifted rows still count for the volley")
	r.play_ticks = Defs.TIDE_START_TICKS + 2 * Defs.TIDE_FIRST_GAP_TICKS - 2
	r.step([])
	check(r.tide_count == 1, "the second tide waits a full six seconds")
	r.step([])
	check(r.tide_count == 2, "the second tide arrives at 1:12")


func test_input_timing() -> void:
	var r := playing_round()
	var p = r.players[0]
	var pad := Pad.new()
	var px_at := {}
	pad.right = true
	for t in 16:
		r.step([pad])
		px_at[t] = p.well.px
	check(px_at[0] == 4 and px_at[8] == 4, "a tap moves one column and waits for the DAS")
	check(px_at[9] == 5 and px_at[10] == 5 and px_at[11] == 6 and px_at[13] == 7, "holding repeats after the DAS at the ARR rate")
	pad.clear()

	# Soft drop has its normal response time even when gravity has just reset.
	r = playing_round()
	p = r.players[0]
	var spawn_y: int = p.well.py
	pad.soft = true
	for i in Defs.SOFT_DROP_TICKS:
		r.step([pad])
	check(p.well.py == spawn_y - 1, "soft drop takes effect within its first interval")

	# Lock delay on the floor.
	r = playing_round()
	p = r.players[0]
	pad = Pad.new()
	pad.soft = true
	var guard := 0
	while not p.well.grounded() and guard < 200:
		r.step([pad])
		guard += 1
	check(p.well.grounded() and p.well.has_piece, "soft drop reaches the floor")
	pad.clear()
	var ticks := 0
	while p.pieces == 0 and ticks < 100:
		r.step([pad])
		ticks += 1
	check(ticks == Defs.LOCK_DELAY_TICKS, "a grounded piece sets after the lock delay (%d)" % ticks)

	# Wiggling on the floor buys at most LOCK_RESET_MAX resets.
	r = playing_round()
	p = r.players[0]
	pad = Pad.new()
	pad.soft = true
	guard = 0
	while not p.well.grounded() and guard < 200:
		r.step([pad])
		guard += 1
	pad.clear()
	ticks = 0
	while p.pieces == 0 and ticks < 200:
		pad.left = ticks % 2 == 0
		pad.right = ticks % 2 == 1
		r.step([pad])
		ticks += 1
	check(ticks == Defs.LOCK_RESET_MAX + Defs.LOCK_DELAY_TICKS - 1, "wiggling on the floor is capped (%d)" % ticks)

	# Hard drop sets at once; a swap brings the other piece.
	r = playing_round()
	p = r.players[0]
	var other: Dictionary = p.table[1]
	pad = Pad.new()
	pad.swap = true
	r.step([pad])
	pad.clear()
	check(p.well.shape == other.shape and p.well.color == other.color, "swap brings the other table piece into play")
	check(p.table[1].shape != other.shape or p.table[1].color != other.color, "the piece put back is not the one just taken")
	pad.hard = true
	r.step([pad])
	pad.clear()
	check(p.pieces == 1, "hard drop sets the piece")
	check(p.well.max_height() <= 2, "the piece rests on the floor")

	r = playing_round()
	p = r.players[0]
	var swapped_to: Dictionary = p.table[1]
	pad = Pad.new()
	pad.swap = true
	pad.hard = true
	r.step([pad])
	pad.clear()
	check(p.pieces == 0 and p.well.shape == swapped_to.shape, "pressing swap and hard drop together does not instantly lock the swapped piece")

	r = playing_round()
	p = r.players[0]
	p.well.cells[0 * Defs.WELL_W + 4] = Defs.AMBER
	force_piece(p, Defs.O, 0, 3, 3, Defs.SAPPHIRE)
	p.lock_timer = 2
	p.lock_resets = 0
	pad = Pad.new()
	pad.right = true
	r.step([pad])
	pad.clear()
	check(not p.well.grounded() and p.lock_timer == Defs.LOCK_DELAY_TICKS and p.lock_resets == 1,
		"sliding off a ledge resets the lock delay")

	r = playing_round()
	p = r.players[0]
	fill_rows(p, 1, Defs.SAPPHIRE)
	p._lock()
	pad = Pad.new()
	pad.right = true
	for i in Defs.CLEAR_DELAY_TICKS:
		r.step([pad])
	var spawned_px: int = p.well.px
	r.step([pad])
	pad.clear()
	check(p.well.px == spawned_px + 1, "holding a direction during line clear charges DAS for the next piece")

	r = playing_round()
	p = r.players[1]
	p.well.cells[(Defs.ROWS - 1) * Defs.WELL_W + 0] = Defs.AMBER
	p.add_pending(2, r.tick, 0)
	force_piece(p, Defs.O, 0, 0, 2, Defs.AMBER)
	p._lock()
	check(not p.alive and last_event(r, "cullet").get("from", -1) == 0,
		"cullet pushing glass past the buffer eliminates the window and still credits the sender")


func run_bots(p_seed: int, levels: Array) -> Round:
	var r := Round.new()
	r.setup(p_seed)
	var bots: Array = []
	for i in r.players.size():
		bots.append(Bot.new(r.players[i], r, levels[i], p_seed * 31 + i))
	var guard := 0
	while r.state != Round.OVER and guard < 60 * 60 * 10:
		var pads: Array = []
		for b in bots:
			pads.append(b.poll())
		r.step(pads)
		r.events.clear()
		guard += 1
	return r


func key_event(code: Key, pressed := true, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	return event


func test_tap_latch() -> void:
	var a := Devices.make_keyboard(0)
	var b := Devices.make_keyboard(1)
	var pad := Devices.make_gamepad(7)
	var devices: Array = [a, b, pad]
	for d in devices:
		Devices.poll(d)
	# Nothing is held in a headless run, so only the latch can report these.
	Devices.note(devices, key_event(KEY_SPACE))
	Devices.poll(a)
	Devices.poll(b)
	check(a.pad.hard and a.join_pressed and not b.pad.hard, "a tap let go before the tick still drops, on its own keyboard only")
	Devices.poll(a)
	check(not a.pad.hard and not a.join_pressed, "a latched tap counts once")
	Devices.note(devices, key_event(KEY_W))
	Devices.note(devices, key_event(KEY_Q))
	Devices.note(devices, key_event(KEY_E))
	Devices.poll(a)
	check(a.pad.rot_cw and a.pad.rot_ccw and a.pad.swap and a.back_pressed, "taps on turn, turn back and swap are all kept")
	Devices.note(devices, key_event(KEY_SPACE, true, true))
	Devices.note(devices, key_event(KEY_E, false))
	Devices.note(devices, key_event(KEY_A))
	Devices.poll(a)
	check(not a.pad.hard and not a.pad.swap and not a.pad.left, "key repeat, releases and moves are not latched")
	Devices.note(devices, key_event(KEY_P))
	Devices.poll(a)
	Devices.poll(b)
	check(a.pause_pressed and b.pause_pressed, "P pauses from any keyboard")
	var x := InputEventJoypadButton.new()
	x.button_index = JOY_BUTTON_X
	x.device = 8
	x.pressed = true
	Devices.note(devices, x)
	Devices.poll(pad)
	check(not pad.pad.hard, "another gamepad's tap is not this pad's")
	x.device = 7
	Devices.note(devices, x)
	var a_button := InputEventJoypadButton.new()
	a_button.button_index = JOY_BUTTON_A
	a_button.device = 7
	a_button.pressed = true
	Devices.note(devices, a_button)
	Devices.poll(pad)
	check(pad.pad.hard and pad.pad.rot_cw and pad.join_pressed, "gamepad taps are latched for their own pad")
	# Two taps before a tick turn twice, on two ticks; flush forgets them all.
	Devices.note(devices, key_event(KEY_W))
	Devices.note(devices, key_event(KEY_W))
	Devices.poll(a)
	var first: bool = a.pad.rot_cw
	Devices.poll(a)
	var second: bool = a.pad.rot_cw
	Devices.poll(a)
	check(first and second and not a.pad.rot_cw, "two taps before a tick are two turns, one per tick")
	for i in 5:
		Devices.note(devices, key_event(KEY_SPACE))
	Devices.poll(a)
	Devices.flush(a)
	check(not a.pad.hard and not a.join_pressed and a._tapped.is_empty(), "flush forgets every latched press, and what the last poll reported")
	Devices.poll(a)
	check(not a.pad.hard, "nothing comes back after a flush")
	# Trigger presses are latched too, once per press past the press point.
	var rt := InputEventJoypadMotion.new()
	rt.device = 7
	rt.axis = JOY_AXIS_TRIGGER_RIGHT
	for v in [0.9, 0.0]:
		rt.axis_value = v
		Devices.note(devices, rt)
	Devices.poll(pad)
	check(pad.pad.hard, "a right-trigger tap let go before the tick still drops")
	for v in [0.9, 0.55, 0.9]:
		rt.axis_value = v
		Devices.note(devices, rt)
	Devices.poll(pad)
	var once: bool = pad.pad.hard
	Devices.poll(pad)
	check(once and not pad.pad.hard, "a trigger wavering near its press point presses once")
	# poll() follows the trigger with the same hysteresis (headless, the axis
	# reads 0, so the trigger is let go)
	pad._triggers[JOY_AXIS_TRIGGER_RIGHT] = true
	Devices.poll(pad)
	check(pad._triggers.get(JOY_AXIS_TRIGGER_RIGHT) == false and not pad.pad.hard, "polling a trigger at rest lets it go")
	var lt := InputEventJoypadMotion.new()
	lt.device = 8
	lt.axis = JOY_AXIS_TRIGGER_LEFT
	lt.axis_value = 1.0
	Devices.note(devices, lt)
	Devices.poll(pad)
	check(not pad.pad.swap, "another gamepad's trigger is not this pad's")
	lt.device = 7
	lt.axis_value = 0.0
	Devices.note(devices, lt)
	lt.axis_value = 1.0
	Devices.note(devices, lt)
	Devices.poll(pad)
	check(pad.pad.swap and pad.back_pressed, "a left-trigger tap swaps")


func test_determinism() -> void:
	var a := run_bots(7, [Bot.HARD, Bot.HARD, Bot.HARD, Bot.HARD])
	var b := run_bots(7, [Bot.HARD, Bot.HARD, Bot.HARD, Bot.HARD])
	check(a.state == Round.OVER and b.state == Round.OVER, "a bot round finishes")
	check(a.tick == b.tick and a.ranks() == b.ranks(), "the same seed gives the same round")
	check(a.players[0].well.cells == b.players[0].well.cells, "the same seed gives the same window")
	var c := run_bots(8, [Bot.HARD, Bot.HARD, Bot.HARD, Bot.HARD])
	check(c.tick != a.tick or c.ranks() != a.ranks(), "another seed gives another round")


func test_bot_round() -> void:
	for levels: Array in [[Bot.EASY, Bot.EASY, Bot.EASY, Bot.EASY], [Bot.NORMAL, Bot.NORMAL, Bot.NORMAL, Bot.NORMAL], [Bot.HARD, Bot.HARD, Bot.HARD, Bot.HARD], [Bot.EASY, Bot.NORMAL, Bot.HARD, Bot.NORMAL]]:
		var r := Round.new()
		r.setup(21)
		var bots: Array = []
		for i in r.players.size():
			bots.append(Bot.new(r.players[i], r, levels[i], 100 + i))
		var ok := true
		var guard := 0
		while r.state != Round.OVER and guard < 60 * 60 * 10:
			var pads: Array = []
			for b in bots:
				pads.append(b.poll())
			r.step(pads)
			r.events.clear()
			guard += 1
			if guard % 30 == 0:
				for p in r.players:
					ok = ok and p.tray_rows() >= 0
					for v: int in p.well.cells:
						ok = ok and v >= Defs.EMPTY and v <= Defs.CULLET
		var sorted: Array[int] = r.ranks().duplicate()
		sorted.sort()
		check(r.state == Round.OVER, "bots finish a round at levels %s" % [levels])
		check(ok, "state stays valid during play at levels %s" % [levels])
		check(sorted == [1, 2, 3, 4], "bot round ranks are 1 to 4 at levels %s" % [levels])
		for p in r.players:
			check(p.pieces >= 5, "every bot places pieces (levels %s, seat %d placed %d)" % [levels, p.index, p.pieces])


func test_bot_planning() -> void:
	# The quick score of a placement is exactly the full one, on random windows
	# with holes, for every shape, turn and column.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var compared := 0
	var differ := 0
	var restored := true
	for n in 120:
		var r := playing_round(n + 1)
		var p = r.players[0]
		var cells: PackedInt32Array = p.well.cells
		for x in Defs.WELL_W:
			var h := rng.randi_range(0, 17)
			for y in h:
				if y == h - 1 or rng.randf() > 0.15:
					cells[y * Defs.WELL_W + x] = rng.randi_range(Defs.RUBY, Defs.CULLET)
		for y in Defs.ROWS:
			var full := true
			for x in Defs.WELL_W:
				full = full and cells[y * Defs.WELL_W + x] != Defs.EMPTY
			if full:
				cells[y * Defs.WELL_W + rng.randi_range(0, Defs.WELL_W - 1)] = Defs.EMPTY
		p.well.cells = cells
		var bot := Bot.new(p, r, Bot.HARD, n)
		var base: PackedInt32Array = cells.duplicate()
		var survey := Bot._survey(base)
		for shape in Defs.SHAPES.size():
			for rot in 4:
				for px in range(-3, Defs.WELL_W + 1):
					var py := Bot._drop_row(base, shape, rot, px)
					if py == -9999:
						continue
					var quick: float = bot._score(base, survey, shape, rot, px, py)
					var sim := base.duplicate()
					var full: float = bot._evaluate(sim, Bot._set_and_clear(sim, shape, rot, px, py))
					compared += 1
					if quick != full:
						differ += 1
					restored = restored and base == cells
	check(compared > 20000 and differ == 0, "the bot's quick score matches the full one (%d placements, %d differ)" % [compared, differ])
	check(restored, "scoring leaves the window as it was")

	# A placement entirely above the window is never chosen: it would shatter it.
	# (the O's panes sit one and two rows under its origin)
	check(Bot._locks_out(Defs.O, 0, Defs.WELL_H + 2) and not Bot._locks_out(Defs.O, 0, Defs.WELL_H + 1), "a piece set above the window locks out")

	# During the count-in bots press nothing, and no two plan on the same tick.
	var r := Round.new()
	r.setup(5)
	var bots: Array = []
	for i in r.players.size():
		bots.append(Bot.new(r.players[i], r, Bot.HARD, 40 + i))
	var pressed := false
	var crowded := false
	while r.state == Round.COUNTDOWN:
		var planning := 0
		var pads: Array = []
		for b in bots:
			var before: bool = b._planned
			var pad: Pad = b.poll()
			pads.append(pad)
			if b._planned and not before:
				planning += 1
			pressed = pressed or pad.left or pad.right or pad.soft or pad.rot_cw or pad.rot_ccw or pad.hard or pad.swap
		crowded = crowded or planning > 1
		r.step(pads)
		r.events.clear()
	check(not pressed, "bots press nothing during the count-in")
	check(not crowded, "no two bots plan on the same tick")
	check(bots.all(func(b): return b._planned), "every bot has a plan by GO")

	# A plan for a shape that is not in play (a refused swap) is dropped.
	var b0 = bots[0]
	b0._plan_swap = false
	b0._wait = 0
	b0._gap = 0
	b0._dropping = false
	b0._plan_shape = (r.players[0].well.shape + 1) % Defs.SHAPES.size()
	b0.poll()
	check(not b0._planned, "a plan for another shape is thrown away")

	# ... and the next plan for that piece does not try the refused swap again.
	# (A hard bot always weighs a swap, and on these rounds would often choose it.)
	var swapped_again := 0
	var replanned := 0
	for n in 24:
		var rr := Round.new()
		rr.setup(300 + n)
		var hb := Bot.new(rr.players[0], rr, Bot.HARD, 70 + n)
		var idle: Array = []
		for i in rr.players.size():
			idle.append(Pad.new())
		while rr.state == Round.COUNTDOWN:
			hb.poll()
			rr.step(idle)
			rr.events.clear()
		hb._plan_swap = false
		hb._wait = 0
		hb._gap = 0
		hb._dropping = false
		hb._plan_shape = (rr.players[0].well.shape + 1) % Defs.SHAPES.size()
		hb.poll()
		rr.step(idle)
		rr.events.clear()
		hb.poll()
		if hb._planned:
			replanned += 1
			if hb._plan_swap:
				swapped_again += 1
	check(replanned == 24 and swapped_again == 0, "after a refused swap the bot plans without it (%d replanned, %d swap again)" % [replanned, swapped_again])


func test_match() -> void:
	var m := Match.new()
	m.reset(10)
	m.record([1, 2, 3, 4])
	check(m.scores == [4, 3, 2, 1] and not m.finished(), "placement points are 4-3-2-1")
	m.record([2, 1, 4, 3])
	check(m.scores == [7, 7, 3, 3], "points accumulate")
	check(m.standings()[0] == 1, "the better last placement leads on a tie")
	m.record([1, 3, 2, 4])
	check(m.finished() and m.champion() == 0, "first to the target wins the match")

	# Each glazier's rows, cullet sent and broken and longest chain add up over
	# the match, and the honours go to the best, a tie to the better placed.
	var r := playing_round()
	var m2 := Match.new()
	m2.reset(10)
	for p in r.players:
		p.lines = 10 + p.index
		p.sent = [5, 9, 9, 0][p.index]
		p.deflected = 0
		p.best_combo = [1, 3, 1, 1][p.index]
	m2.record([4, 1, 2, 3], r.players)
	m2.record([4, 1, 2, 3], r.players)
	check(m2.rows == [20, 22, 24, 26] and m2.sent == [10, 18, 18, 0] and m2.best_chain == [1, 3, 1, 1], "match totals add up each round's figures")
	var honours := m2.awards()
	check(honours.size() == 2 and honours[0] == ["Most cullet sent", 1, 18] and honours[1] == ["Longest chain", 1, 3],
		"honours go to the best, ties to the better placed, and an honour nobody earned is left out")
	var again := playing_round(3)
	var reused = again.players[0]
	reused.best_combo = 4
	reused.begin(0, Defs.SEAT_COLORS[0], again, 9)
	check(reused.best_combo == 0, "a new round starts with no chain")
