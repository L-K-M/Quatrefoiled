extends RefCounted
## One round: the windows, the shared bag of shapes, cullet routing and ranks.

const Defs = preload("res://src/core/defs.gd")
const Player = preload("res://src/core/player.gd")
const Pad = preload("res://src/core/pad.gd")

const COUNTDOWN := 0
const PLAYING := 1
const OVER := 2
const COUNTDOWN_TICKS := 180

var players: Array = []
var events: Array = []            # drained by the view after each step
var tick := 0
var play_ticks := 0
var state := COUNTDOWN
var bag: Array[int] = []
var bag_rng := RandomNumberGenerator.new()
var cullet_rng := RandomNumberGenerator.new()
var next_rank := 4
var seed_value := 0
var tide_count := 0
var _tide_next := 0
var _tide_gap := Defs.TIDE_FIRST_GAP_TICKS
var _idle := Pad.new()


func setup(p_seed: int, count: int = 4) -> void:
	seed_value = p_seed
	bag_rng.seed = p_seed
	cullet_rng.seed = p_seed ^ 0x5bd1e995
	players = []
	events = []
	bag = []
	tick = 0
	play_ticks = 0
	state = COUNTDOWN
	next_rank = count
	tide_count = 0
	_tide_next = Defs.TIDE_START_TICKS + Defs.TIDE_FIRST_GAP_TICKS
	_tide_gap = Defs.TIDE_FIRST_GAP_TICKS
	for i in count:
		var p := Player.new()
		players.append(p)
		p.begin(i, Defs.SEAT_COLORS[i], self, p_seed * 7919 + i * 104729 + 1)
	for p in players:
		p.table = [draw_piece(p), draw_piece(p)]
		p.spawn_active()


func push_event(type: String, data: Dictionary) -> void:
	data.type = type
	events.append(data)


func _refill_bag() -> void:
	var chunk: Array[int] = []
	for s in Defs.SHAPE_COUNT:
		chunk.append(s)
	for i in range(Defs.SHAPE_COUNT - 1, 0, -1):
		var j := bag_rng.randi_range(0, i)
		var t := chunk[i]
		chunk[i] = chunk[j]
		chunk[j] = t
	bag.append_array(chunk)


## Every glazier draws the same shapes in the same order; the colour depends
## on who the glass is for.
func draw_piece(p) -> Dictionary:
	while p.draw_index >= bag.size():
		_refill_bag()
	var shape: int = bag[p.draw_index]
	p.draw_index += 1
	var pal: Array[int] = p.palette()
	return {"shape": shape, "color": pal[p.rng.randi() % pal.size()]}


## Advances the round by one tick. pads[i] is a Pad for player i, or null.
func step(pads: Array) -> void:
	tick += 1
	if state == COUNTDOWN:
		if tick >= COUNTDOWN_TICKS:
			state = PLAYING
			push_event("go", {})
		return
	if state == OVER:
		return
	play_ticks += 1
	if play_ticks >= _tide_next:
		_rise_tide()
	for i in players.size():
		var p = players[i]
		if not p.alive:
			continue
		var pad: Pad = pads[i] if i < pads.size() and pads[i] != null else _idle
		p.step(pad)
		if state == OVER:
			return


## The rows p shattered turn into cullet. Waiting cullet on p is cancelled
## first; what is left flies to the rival whose colour the piece was, or to
## every rival when the piece was clear.
func resolve_volley(p, total: int, color: int, lines: int, spotless: bool) -> void:
	var cancelled: int = p.cancel_pending(total)
	var sent := total - cancelled
	if lines == 1:
		# A single's own point never flies, but it is the first to break a
		# waiting row; only what it did not break is held back.
		sent = maxi(0, sent - maxi(0, Defs.SINGLE_STAYS_HOME - cancelled))
	p.deflected += cancelled
	p.sent += sent
	var shares: Array = []            # [seat, rows] for each window that receives cullet
	if sent > 0:
		if color == Defs.CLEAR:
			var rivals: Array = []
			for q in players:
				if q != p and q.alive:
					rivals.append(q)
			var total_seats := maxi(players.size(), 1)
			rivals.sort_custom(func(a, b):
				var ha: int = a.well.max_height()
				var hb: int = b.well.max_height()
				if ha != hb:
					return ha > hb
				return (a.index + tick) % total_seats < (b.index + tick) % total_seats)
			var k := rivals.size()
			for i in k:
				var rows: int = sent / k + (1 if i < sent % k else 0)
				if rows > 0:
					shares.append([rivals[i].index, rows])
		else:
			for q in players:
				if q != p and q.alive and q.color == color:
					shares.append([q.index, sent])
	for s in shares:
		players[s[0]].add_pending(s[1], tick + Defs.CULLET_DELAY_TICKS, p.index)
	push_event("volley", {"from": p.index, "color": color, "lines": lines, "combo": p.combo,
		"total": total, "cancelled": cancelled, "sent": sent, "spotless": spotless, "shares": shares})


## Cullet that has waited long enough rises into p's window, oldest first
## and at most CULLET_INSERT_CAP rows at a time. Returns the rows that landed.
## The event names the rival who sent most of them: the one who foiled p.
func land_cullet(p) -> int:
	var n := 0
	var senders := {}            # rival seat -> rows of theirs in this landing
	while n < Defs.CULLET_INSERT_CAP and not p.tray.is_empty() and p.tray[0].ready <= tick:
		var take: int = mini(p.tray[0].rows, Defs.CULLET_INSERT_CAP - n)
		var from: int = p.tray[0].from
		p.tray[0].rows -= take
		n += take
		senders[from] = senders.get(from, 0) + take
		if p.tray[0].rows == 0:
			p.tray.pop_front()
	if n == 0:
		return 0
	# One gap for the whole landing, so the cullet can be dug out with a
	# single long piece if the gap is found in time.
	var gap := cullet_rng.randi_range(0, Defs.WELL_W - 1)
	var holes := PackedInt32Array()
	holes.resize(n)
	holes.fill(gap)
	var overflowed: bool = p.well.insert_cullet(n, holes, p.cullet_pid)
	p.cullet_pid += n * Defs.WELL_W
	# A tie goes to the batch that has waited longest, which comes first here.
	var worst := -1
	var worst_rows := 0
	for seat: int in senders:
		if senders[seat] > worst_rows:
			worst = seat
			worst_rows = senders[seat]
	push_event("cullet", {"player": p.index, "rows": n, "from": worst})
	if overflowed:
		eliminate(p)
	return n


## The tide lifts every living window by one row of cullet. The piece in
## play is lifted with its window so that it stays on top of the stack.
func _rise_tide() -> void:
	tide_count += 1
	var overflowed_players: Array = []
	for p in players:
		if not p.alive:
			continue
		var holes := PackedInt32Array([cullet_rng.randi_range(0, Defs.WELL_W - 1)])
		if p.well.insert_cullet(1, holes, p.cullet_pid):
			overflowed_players.append(p)
		p.cullet_pid += Defs.WELL_W
		if p.well.has_piece:
			p.well.py += 1
			p.lowest_py += 1
		var kept: Array[int] = []
		for r: int in p.clearing_rows:
			if r + 1 < Defs.ROWS:
				kept.append(r + 1)
		p.clearing_rows = kept
	push_event("tide", {"count": tide_count})
	for p in overflowed_players:
		if state == OVER:
			break
		eliminate(p)
	_tide_next = play_ticks + _tide_gap
	_tide_gap = maxi(Defs.TIDE_MIN_GAP_TICKS, int(_tide_gap * Defs.TIDE_GAP_DECAY))


func eliminate(p) -> void:
	if not p.alive:
		return
	p.alive = false
	p.rank = next_rank
	next_rank -= 1
	p.well.has_piece = false
	p.tray = []
	push_event("out", {"player": p.index, "rank": p.rank, "color": p.color})
	var left := 0
	for q in players:
		if q.alive:
			left += 1
			q.recolor(p.color)
	if left <= 1:
		for q in players:
			if q.alive:
				q.rank = 1
				push_event("winner", {"player": q.index})
		state = OVER
		push_event("round_over", {"ranks": ranks()})


func ranks() -> Array[int]:
	var out: Array[int] = []
	for p in players:
		out.append(p.rank)
	return out


func alive_count() -> int:
	var n := 0
	for p in players:
		if p.alive:
			n += 1
	return n
