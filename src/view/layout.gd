extends RefCounted
## World layout of the hall, in metres. Shared by the stage and the windows.

const CELL := 0.2
const WELL_W := 10
const WELL_H := 20
const PITCH := 3.3                 # distance between window centres
const SILL := 0.9                  # height of the bottom of a window
const SPRING := SILL + WELL_H * CELL   # where the arch starts (4.9)
const ARCH_C := 0.4                # pointed arch: centres this far inside the span
const ARCH_R := 1.0 + ARCH_C
const ARCH_RISE := 1.3416          # sqrt(1 + 2 * ARCH_C)
const WALL_Z := 0.0                # room-side face of the wall
const WALL_DEPTH := 0.7
const GLASS_Z := -0.08             # plane of the glass inside the reveal
const BACK_Z := -0.2               # dark backing behind the glass
const HALL_HALF_W := 11.0
const HALL_TOP := 8.0
const HALL_BACK := 22.0

const CAMERA_POS := Vector3(0.0, 2.15, 16.0)
const CAMERA_H_FOV := 51.6         # horizontal field of view at 16:9
const FRAME_ASPECT := 16.0 / 9.0   # the shape the hall is composed for
const CAMERA_NEAR := 0.3
const CAMERA_FAR := 80.0

const TABLE_SCALE := 0.78          # next pieces are shown reduced in the arch
const TABLE_Y := 0.27               # above the springing line
const FOIL_Y := 0.9                 # the quatrefoil that carries the glazier's colour, above the springing line
const FOIL_R := 0.3
const GAUGE_DX := -1.2              # tray gauge, relative to the window centre
const GAUGE_W := 0.20
const PLAQUE_Y := 0.48
const PLAQUE_W := 1.5
const PLAQUE_H := 0.42
const PROJECTOR_POS := Vector3(0.0, 9.5, -10.0)  # low sun behind the wall, relative to the window centre in x


static func window_x(seat: int) -> float:
	return (seat - 1.5) * PITCH


## Points of the pointed arch over a window, from the left springing to the
## right one, relative to the window centre in x and to the springing line in y.
static func arch_points(segments: int = 14) -> PackedVector2Array:
	var out := PackedVector2Array()
	var apex_angle := acos(ARCH_C / ARCH_R)
	for i in segments + 1:
		var a := apex_angle * float(i) / segments
		out.append(Vector2(ARCH_C - ARCH_R * cos(a), ARCH_R * sin(a)))
	for i in range(segments - 1, -1, -1):
		var a := apex_angle * float(i) / segments
		out.append(Vector2(-(ARCH_C - ARCH_R * cos(a)), ARCH_R * sin(a)))
	return out
