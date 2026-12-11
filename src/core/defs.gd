extends RefCounted
## Quatrefoiled rule data: well size, glass codes, pieces, kicks and timings.
## Constants and pure helpers only, no state.

const WELL_W := 10
const WELL_H := 20            # visible rows
const BUFFER := 4             # hidden rows above the window
const ROWS := WELL_H + BUFFER
const TPS := 60

# Glass codes stored in the well.
const EMPTY := 0
const RUBY := 1
const SAPPHIRE := 2
const EMERALD := 3
const AMBER := 4
const CLEAR := 5
const CULLET := 6

const SEAT_COLORS: Array[int] = [RUBY, SAPPHIRE, EMERALD, AMBER]
const GLASS_NAMES: Array[String] = ["None", "Ruby", "Sapphire", "Emerald", "Amber", "Clear", "Cullet"]

const I := 0
const O := 1
const T := 2
const S := 3
const Z := 4
const J := 5
const L := 6
const SHAPE_NAMES: Array[String] = ["I", "O", "T", "S", "Z", "J", "L"]
const SHAPE_COUNT := 7

# Cells of each piece in its four rotation states, in box coordinates
# (x to the right, y down). I and O use a 4x4 box, the rest 3x3.
const SHAPES: Array = [
	[   # I
		[Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)],
		[Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)],
		[Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)],
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3)],
	],
	[   # O
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)],
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)],
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)],
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2)],
	],
	[   # T
		[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)],
		[Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)],
		[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)],
	],
	[   # S
		[Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)],
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2)],
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(0, 2), Vector2i(1, 2)],
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)],
	],
	[   # Z
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)],
		[Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2)],
		[Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 2)],
		[Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)],
	],
	[   # J
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
		[Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(1, 2)],
		[Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2)],
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 2), Vector2i(1, 2)],
	],
	[   # L
		[Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)],
		[Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 2)],
		[Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(0, 2)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2)],
	],
]

# Rotation kicks, indexed by [kind][from * 4 + to]. Offsets are in well
# coordinates: x to the right, y up. The tables are the SRS (Tetris Guideline)
# wall-kick data as published on tetris.wiki, where positive y is up and
# rotation 1 is clockwise seen on screen; the O piece turns in place.
const KICK_KIND: Array[int] = [1, 2, 0, 0, 0, 0, 0]
const KICKS: Array = [
	[   # J, L, S, T, Z
		[],                                                                              # 0 -> 0
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],      # 0 -> 1
		[],                                                                              # 0 -> 2
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],          # 0 -> 3
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],          # 1 -> 0
		[],                                                                              # 1 -> 1
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],          # 1 -> 2
		[],                                                                              # 1 -> 3
		[],                                                                              # 2 -> 0
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],      # 2 -> 1
		[],                                                                              # 2 -> 2
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],          # 2 -> 3
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],     # 3 -> 0
		[],                                                                              # 3 -> 1
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],     # 3 -> 2
		[],                                                                              # 3 -> 3
	],
	[   # I
		[],
		[Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
		[],
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
		[Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
		[],
		[Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
		[],
		[],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
		[],
		[Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
		[],
		[Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
		[],
	],
	[   # O: turns in place
		[], [Vector2i(0, 0)], [], [Vector2i(0, 0)],
		[Vector2i(0, 0)], [], [Vector2i(0, 0)], [],
		[], [Vector2i(0, 0)], [], [Vector2i(0, 0)],
		[Vector2i(0, 0)], [], [Vector2i(0, 0)], [],
	],
]

# Shatter: the power of 1..4 rows cleared, before offsetting. A single row's
# own point never flies: it can only shatter one waiting cullet row.
const ATTACK_BY_LINES: Array[int] = [0, 1, 2, 3, 6]
const SINGLE_STAYS_HOME := 1
const COMBO_BONUS_CAP := 5       # +1 per consecutive clearing drop, up to this
const ALL_CLEAR_BONUS := 3

# Cullet: waits in the tray this long before it may land, and at most this
# many rows land on one lock.
const CULLET_DELAY_TICKS := 72
const CULLET_INSERT_CAP := 8

# Piece handling.
const DAS_TICKS := 9
const ARR_TICKS := 2
const LOCK_DELAY_TICKS := 30
const LOCK_RESET_MAX := 15
const CLEAR_DELAY_TICKS := 18
const SOFT_DROP_TICKS := 3

# Pace: gravity speeds up over ROUND_PACE_TICKS. After TIDE_START_TICKS
# the tide comes in: one row of cullet rises in every window, first after
# TIDE_FIRST_GAP_TICKS and then at a gap that shrinks by TIDE_GAP_DECAY each
# time, down to TIDE_MIN_GAP_TICKS. Tide rows rise straight away and cannot
# be shattered in the tray.
const FALL_START_TICKS := 48
const FALL_END_TICKS := 9
const ROUND_PACE_TICKS := 150 * TPS
const TIDE_START_TICKS := 60 * TPS
const TIDE_FIRST_GAP_TICKS := 360
const TIDE_GAP_DECAY := 0.85
const TIDE_MIN_GAP_TICKS := 45

# Match: placement points by rank (index 0 is unused), and the default target.
const POINTS_BY_RANK: Array[int] = [0, 4, 3, 2, 1]
const DEFAULT_TARGET := 10


## Ticks a piece takes to fall one row at the given point in the round.
static func fall_ticks(elapsed_ticks: int) -> int:
	var t := clampf(float(elapsed_ticks) / float(ROUND_PACE_TICKS), 0.0, 1.0)
	return int(round(lerpf(float(FALL_START_TICKS), float(FALL_END_TICKS), t)))


## True for glass that a player sets (anything but cullet).
static func is_glass(code: int) -> bool:
	return code >= RUBY and code <= CLEAR
