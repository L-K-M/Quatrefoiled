extends RefCounted
## A match: placement points across rounds, first to the target score.

const Defs = preload("res://src/core/defs.gd")

var scores: Array[int] = [0, 0, 0, 0]
var last_ranks: Array[int] = [0, 0, 0, 0]
var target := Defs.DEFAULT_TARGET
var rounds_played := 0
var history: Array = []           # one entry per round: {ranks, scores}


func reset(p_target: int) -> void:
	scores = [0, 0, 0, 0]
	last_ranks = [0, 0, 0, 0]
	target = p_target
	rounds_played = 0
	history = []


func record(ranks: Array[int]) -> void:
	for i in scores.size():
		scores[i] += Defs.POINTS_BY_RANK[ranks[i]]
		last_ranks[i] = ranks[i]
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
