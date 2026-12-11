extends SceneTree
## Times bot planning and whole ticks over six four-bot rounds per level.
## godot --headless --path . -s tests/bench_bot.gd
const Round = preload("res://src/core/round.gd")
const Bot = preload("res://src/core/bot.gd")

func _initialize() -> void:
	for level in [0, 1, 2]:
		var plan_times: Array[int] = []
		var step_times: Array[int] = []
		for n in 6:
			var r := Round.new()
			r.setup(100 + n)
			var bots: Array = []
			for i in 4:
				bots.append(Bot.new(r.players[i], r, level, 7 + n * 4 + i))
			var guard := 0
			while r.state != Round.OVER and guard < 60 * 60 * 6:
				var t0 := Time.get_ticks_usec()
				var pads: Array = []
				for b in bots:
					var tb := Time.get_ticks_usec()
					var planned_before: int = b._planned_pieces
					var was_planned: bool = b._planned
					pads.append(b.poll())
					if (not was_planned or planned_before != b.player.pieces) and b._planned:
						plan_times.append(Time.get_ticks_usec() - tb)
				r.step(pads)
				r.events.clear()
				step_times.append(Time.get_ticks_usec() - t0)
				guard += 1
		plan_times.sort()
		step_times.sort()
		var pt := plan_times.size()
		var st := step_times.size()
		print("level %d: plans %d  median %.2f ms  p99 %.2f ms  max %.2f ms | ticks %d  step median %.3f ms  p99 %.2f ms  p99.9 %.2f ms  max %.2f ms" % [level, pt, plan_times[pt/2]/1000.0, plan_times[int(pt*0.99)]/1000.0, plan_times[pt-1]/1000.0, st, step_times[st/2]/1000.0, step_times[int(st*0.99)]/1000.0, step_times[int(st*0.999)]/1000.0, step_times[st-1]/1000.0])
	quit()
