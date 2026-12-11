extends SceneTree
## Bot-versus-bot balance run.
## Run: godot --headless --path . -s tests/sim.gd -- [rounds]

const Defs = preload("res://src/core/defs.gd")
const Round = preload("res://src/core/round.gd")
const Bot = preload("res://src/core/bot.gd")

const LEVEL_NAMES: Array[String] = ["easy", "normal", "hard"]


func _initialize() -> void:
	var rounds := 40
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_int():
		rounds = int(args[0])
	var lineups: Array = [
		[Bot.NORMAL, Bot.NORMAL, Bot.NORMAL, Bot.NORMAL],
		[Bot.HARD, Bot.HARD, Bot.HARD, Bot.HARD],
		[Bot.EASY, Bot.EASY, Bot.EASY, Bot.EASY],
		[Bot.EASY, Bot.NORMAL, Bot.NORMAL, Bot.HARD],
	]
	for levels: Array in lineups:
		run_lineup(levels, rounds)
	quit()


func run_lineup(levels: Array, rounds: int) -> void:
	var names: Array[String] = []
	for l: int in levels:
		names.append(LEVEL_NAMES[l])
	print("== %s x%d" % ["/".join(names), rounds])
	var wins: Array[int] = [0, 0, 0, 0]
	var points: Array[int] = [0, 0, 0, 0]
	var durations: Array[float] = []
	var sudden := 0
	var tide_rows := 0
	var sent := 0.0
	var deflected := 0.0
	var pieces := 0.0
	var sent_by_color := {}
	for n in rounds:
		var r := Round.new()
		r.setup(1000 + n * 17)
		var bots: Array = []
		for i in r.players.size():
			bots.append(Bot.new(r.players[i], r, levels[i], 5000 + n * 13 + i))
		var guard := 0
		while r.state != Round.OVER and guard < 60 * 60 * 10:
			var pads: Array = []
			for b in bots:
				pads.append(b.poll())
			r.step(pads)
			for e: Dictionary in r.events:
				if e.type == "volley":
					sent_by_color[e.color] = int(sent_by_color.get(e.color, 0)) + e.sent
			r.events.clear()
			guard += 1
		var ranks := r.ranks()
		for i in ranks.size():
			points[i] += Defs.POINTS_BY_RANK[ranks[i]]
			if ranks[i] == 1:
				wins[i] += 1
		durations.append(r.play_ticks / 60.0)
		if r.tide_count > 0:
			sudden += 1
		tide_rows += r.tide_count
		for p in r.players:
			sent += p.sent
			deflected += p.deflected
			pieces += p.pieces
	durations.sort()
	var total := 0.0
	for d in durations:
		total += d
	print("  round length: mean %.0fs, median %.0fs, min %.0fs, max %.0fs" % [total / rounds, durations[durations.size() / 2], durations[0], durations[-1]])
	print("  tide reached: %d of %d rounds, %.0f tide rows per round" % [sudden, rounds, float(tide_rows) / rounds])
	print("  wins by seat: %s   points by seat: %s" % [wins, points])
	print("  per glazier per round: %.0f pieces, %.0f rows sent, %.0f rows deflected" % [pieces / rounds / 4.0, sent / rounds / 4.0, deflected / rounds / 4.0])
	var colors: Array[String] = []
	for c: int in [Defs.RUBY, Defs.SAPPHIRE, Defs.EMERALD, Defs.AMBER, Defs.CLEAR]:
		colors.append("%s %d" % [Defs.GLASS_NAMES[c], int(sent_by_color.get(c, 0))])
	print("  rows sent by glass colour: %s" % ", ".join(colors))
