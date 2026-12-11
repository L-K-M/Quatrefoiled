extends RefCounted
## A match: placement points across rounds, first to the target score.

const Defs = preload("res://src/core/defs.gd")

var scores: Array[int] = [0, 0, 0, 0]
var last_ranks: Array[int] = [0, 0, 0, 0]
var target := Defs.DEFAULT_TARGET
var rounds_played := 0
var history: Array = []           # one entry per round: {ranks, scores}
# what each glazier did over the whole match, for the results and awards
var rows: Array[int] = [0, 0, 0, 0]
var sent: Array[int] = [0, 0, 0, 0]
var broken: Array[int] = [0, 0, 0, 0]
var best_chain: Array[int] = [0, 0, 0, 0]


func reset(p_target: int) -> void:
	scores = [0, 0, 0, 0]
	last_ranks = [0, 0, 0, 0]
	target = p_target
	rounds_played = 0
	history = []
	rows = [0, 0, 0, 0]
	sent = [0, 0, 0, 0]
	broken = [0, 0, 0, 0]
	best_chain = [0, 0, 0, 0]


## Adds a finished round. players, when given, are the round's glaziers,
## whose rows, cullet sent and broken, and longest chain count for the match.
func record(ranks: Array[int], players: Array = []) -> void:
	for i in scores.size():
		scores[i] += Defs.POINTS_BY_RANK[ranks[i]]
		last_ranks[i] = ranks[i]
	for p in players:
		rows[p.index] += p.lines
		sent[p.index] += p.sent
		broken[p.index] += p.deflected
		best_chain[p.index] = maxi(best_chain[p.index], p.best_combo)
	rounds_played += 1
	history.append({"ranks": ranks.duplicate(), "scores": scores.duplicate()})


## The match ends in the round a glazier first reaches the target.
func finished() -> bool:
	for s in scores:
		if s >= target:
			return true
	return false


## Seats ordered by score, then by the last round's rank, then by seat.
func standings() -> Array[int]:
	var order: Array[int] = []
	for i in scores.size():
		order.append(i)
	order.sort_custom(func(a, b):
		if scores[a] != scores[b]:
			return scores[a] > scores[b]
		if last_ranks[a] != last_ranks[b]:
			return last_ranks[a] < last_ranks[b]
		return a < b)
	return order


func champion() -> int:
	return standings()[0]


## The match's honours: [title, seat, amount] for the most cullet sent, the
## most broken in the tray, and the longest chain of shattering drops. A tie
## goes to the better placed glazier; an honour nobody earned is left out.
func awards() -> Array:
	var out: Array = []
	for award: Array in [["Most cullet sent", sent, 1], ["Best defence", broken, 1], ["Longest chain", best_chain, 2]]:
		var values: Array[int] = award[1]
		var best := -1
		for seat in standings():
			if values[seat] >= int(award[2]) and (best < 0 or values[seat] > values[best]):
				best = seat
		if best >= 0:
			out.append([award[0], best, values[best]])
	return out
