extends Node3D
## Draws one glazier's window: the glass in the well, the piece in play and
## where it will land, the two pieces on the table, the tray of waiting
## cullet, the plaque, and the light the window throws into the hall.

const Defs = preload("res://src/core/defs.gd")
const Layout = preload("res://src/view/layout.gd")
const Palette = preload("res://src/view/palette.gd")
const Textures = preload("res://src/view/textures.gd")
const MeshKit = preload("res://src/view/mesh_kit.gd")

const LABEL_PIXEL := 0.0025        # metres per font pixel on the labels
const PLAQUE_LINE := 0.10          # from the plaque's middle to its second line, in metres
const MAX_TRAY := 24
const PROJ_SIZE := 80              # the projector image is square; the well fills its middle
const PROJ_CELL := 4
const FREE := 32                   # flag: pane is not part of the window grid
const ORDINALS: Array[String] = ["1ST", "2ND", "3RD", "4TH"]
# Order in which the see-through parts of a window are drawn, lowest first:
# the ghost outline, then the dark band of an announcement, then its words.
# Left to depth sorting, the ghost came out on top of FOILED.
const DRAW_GHOST := -1
const DRAW_BAND := 1
const DRAW_WORDS := 3

static var HIDDEN := Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -50, 0))
static var _quad: ArrayMesh

var seat := 0
var player
var panes: MultiMesh
var active: MultiMesh
var ghost: MultiMesh
var table: MultiMesh
var tray: MultiMesh
var projector: SpotLight3D
var name_label: Label3D            # the window's colour, in that colour
var who_label: Label3D             # who plays it: a keyboard, a gamepad, a bot
var score_label: Label3D
var tray_label: Label3D
var status_label: Label3D
var foiled_label: Label3D
var foiled_by_label: Label3D
var tray_more_label: Label3D
var _foiled_scrim: MeshInstance3D
var _scrim_material: ShaderMaterial
var flash_scale := 1.0
var _panes_node: MultiMeshInstance3D
var _glass_materials: Array[ShaderMaterial] = []
var _danger_materials: Array[ShaderMaterial] = []
var _danger := 0.0
var _time := 0.0
var _proj_image: Image
var _proj_texture: ImageTexture
var _vis_py := 0.0
var _snap := true
var _cells: Array = []
var _lift := 0.0
var _jolt_offset := 0.0
var _jolt_velocity := 0.0
var _jolt_remainder := 0.0
## The jolt is a damped spring (stiffness and damping per unit mass: a dip
## settles in about half a second), integrated in fixed steps of 1/240 s.
const JOLT_STIFFNESS := 900.0
const JOLT_DAMPING := 30.0
const JOLT_STEP := 1.0 / 240.0
## A kick's look-ahead: 0.3 s, past the first dip and the swing back up,
## after which the motion has died down to a few per cent.
const JOLT_LOOKAHEAD := 72
## Downward speed (m/s) of a kick of strength 1.
const JOLT_KICK := 1.2
## How deep (m) the strongest single kick dips from rest, worked out once.
static var _jolt_floor := -1.0
var _tray_key := -1
var shake_scale := 1.0
var _foiled_time := 0.0
var _foiled_span := 1.0
var _foiled_since := 99.0
var _plaque_y := 0.0
var _foiled_from := -1
var paused := false
var callout_label: Label3D
var _callout_time := 0.0
var _callout_span := 1.0
var _target_scrim: MeshInstance3D
var _target_material: ShaderMaterial
var _target_time := 0.0
var _target_span := 1.0
var _base_position := Vector3.ZERO


## Builds the window once. `bind` gives it the glazier to show.
func setup(p_seat: int) -> void:
	seat = p_seat
	_base_position = Vector3(Layout.window_x(seat) - 1.0, Layout.SILL, Layout.GLASS_Z)
	position = _base_position
	if _quad == null:
		_quad = MeshKit.unit_quad()
	var base := ShaderMaterial.new()
	base.shader = load("res://src/view/shaders/glass.gdshader")
	base.set_shader_parameter("glass_colors", Palette.glass_vector3())
	base.set_shader_parameter("noise_tex", Textures.noise())
	base.set_shader_parameter("cell_size", Layout.CELL)
	base.set_shader_parameter("clip_above", Layout.SPRING)
	base.set_shader_parameter("clip_below", Layout.SILL)
	_panes_node = _multimesh(Defs.WELL_W * Defs.WELL_H, base)
	panes = _panes_node.multimesh
	var active_material: ShaderMaterial = base.duplicate()
	active_material.set_shader_parameter("active_boost", 0.35)
	active_material.set_shader_parameter("use_jitter", false)
	active = _multimesh(4, active_material).multimesh
	var table_material: ShaderMaterial = base.duplicate()
	table_material.set_shader_parameter("clip_above", 1000.0)
	table_material.set_shader_parameter("clip_below", -1000.0)
	table_material.set_shader_parameter("backlight", 2.2)
	table = _multimesh(8, table_material).multimesh
	_glass_materials = [base, active_material, table_material]
	_danger_materials = [base, active_material]
	var ghost_material := ShaderMaterial.new()
	ghost_material.shader = load("res://src/view/shaders/ghost.gdshader")
	ghost_material.set_shader_parameter("glass_colors", Palette.glass_vector3())
	ghost_material.set_shader_parameter("cell_size", Layout.CELL)
	ghost_material.set_shader_parameter("clip_above", Layout.SPRING)
	ghost_material.set_shader_parameter("clip_below", Layout.SILL)
	ghost_material.render_priority = DRAW_GHOST
	ghost = _multimesh(4, ghost_material).multimesh
	var tray_material := ShaderMaterial.new()
	tray_material.shader = load("res://src/view/shaders/glow_bar.gdshader")
	tray = _multimesh(MAX_TRAY, tray_material, true).multimesh
	_build_labels()
	_build_projector()


## Shows a glazier: their window, the caption on the plaque and the score.
func bind(p_player, caption: String, score: int) -> void:
	player = p_player
	set_caption(caption)
	set_score(score)
	status_label.visible = false
	clear_foiled()
	clear_callouts()
	_tray_key = -1
	_lift = 0.0
	_jolt_offset = 0.0
	_jolt_velocity = 0.0
	_jolt_remainder = 0.0
	position = _base_position
	_snap = true
	refresh()


func _multimesh(count: int, material: Material, colors: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = colors
	mm.mesh = _quad
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _label(font: Font, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = font
	label.font_size = size
	label.pixel_size = LABEL_PIXEL
	label.modulate = color
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(label)
	return label


func _build_labels() -> void:
	var base_font: FontFile = load("res://assets/fonts/Cinzel-VF.ttf")
	var font := FontVariation.new()
	font.base_font = base_font
	font.variation_opentype = {"wght": 800}
	font.spacing_glyph = 2
	var plaque_y := Layout.PLAQUE_Y - Layout.SILL
	var plaque_z := 0.045 - Layout.GLASS_Z
	# The plaque says whose colour this window is, in that colour, because
	# glass of a colour flies to the window of that colour; under it, smaller,
	# who is playing it.
	name_label = _label(font, 100, Palette.seat_color(seat).lerp(Color(1.0, 1.0, 1.0), 0.45))
	name_label.pixel_size = 0.0014
	name_label.outline_size = 14
	name_label.outline_modulate = Color(0.03, 0.02, 0.01, 0.92)
	name_label.position = Vector3(1.0, plaque_y, plaque_z)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text = Palette.SEAT_NAMES[seat].to_upper()
	who_label = _label(font, 42, Color(0.95, 0.80, 0.46))
	who_label.position = Vector3(1.0, plaque_y - PLAQUE_LINE, plaque_z)
	who_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plaque_y = plaque_y
	score_label = _label(font, 132, Color(1.0, 0.93, 0.70))
	score_label.pixel_size = 0.0014
	score_label.outline_size = 16
	score_label.outline_modulate = Color(0.03, 0.02, 0.01, 0.92)
	score_label.position = Vector3(1.0 + 0.54, plaque_y, plaque_z)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tray_label = _label(font, 96, Color(0.95, 0.92, 0.85))
	# In front of the iron channel (which spans world z 0.0..0.05), or it hides in it.
	tray_label.position = Vector3(1.0 + Layout.GAUGE_DX, Defs.WELL_H * Layout.CELL + 0.28, 0.10 - Layout.GLASS_Z)
	tray_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tray_label.outline_size = 16
	tray_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	tray_label.visible = false
	status_label = _label(font, 100, Color(1.0, 0.88, 0.74))
	status_label.pixel_size = 0.0020
	status_label.outline_size = 16
	status_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	status_label.position = Vector3(1.0, 2.2, 0.2)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.visible = false
	foiled_label = _label(font, 150, Color(1.0, 1.0, 1.0))
	foiled_label.position = Vector3(1.0, 2.95, 0.3)
	foiled_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foiled_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	foiled_label.visible = false
	foiled_by_label = _label(font, 72, Color(1.0, 1.0, 1.0))
	foiled_by_label.position = Vector3(1.0, 2.48, 0.3)
	foiled_by_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foiled_by_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	foiled_by_label.visible = false
	for label: Label3D in [status_label, foiled_label, foiled_by_label]:
		label.render_priority = DRAW_WORDS
		label.outline_render_priority = DRAW_WORDS - 1
	tray_more_label = _label(font, 56, Color(1.0, 0.55, 0.25))
	tray_more_label.position = Vector3(1.0 + Layout.GAUGE_DX, Defs.WELL_H * Layout.CELL + 0.12, 0.075 - Layout.GLASS_Z)
	tray_more_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tray_more_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	tray_more_label.visible = false
	_foiled_scrim = MeshInstance3D.new()
	var band := QuadMesh.new()
	band.size = Vector2(1.0, 1.0)
	_foiled_scrim.mesh = band
	_scrim_material = ShaderMaterial.new()
	_scrim_material.shader = load("res://src/view/shaders/scrim.gdshader")
	_scrim_material.render_priority = DRAW_BAND
	_foiled_scrim.material_override = _scrim_material
	_foiled_scrim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foiled_scrim.position = Vector3(1.0, 2.82, 0.28)
	_foiled_scrim.visible = false
	add_child(_foiled_scrim)
	# attack callout above the arch: "+N" rows sent, or "CHAIN xN  +N"
	callout_label = _label(font, 92, Color(1.0, 1.0, 1.0))
	callout_label.position = Vector3(1.0, (Layout.SPRING - Layout.SILL) + Layout.ARCH_RISE + 0.42, 0.34)
	callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callout_label.outline_size = 14
	callout_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	callout_label.visible = false
	# coloured frame around the glass while a rival's cullet is aimed at this window
	_target_scrim = MeshInstance3D.new()
	var frame := QuadMesh.new()
	var well_h := Layout.SPRING - Layout.SILL
	frame.size = Vector2(2.06, well_h + 0.14)
	_target_scrim.mesh = frame
	_target_material = ShaderMaterial.new()
	_target_material.shader = load("res://src/view/shaders/outline.gdshader")
	_target_scrim.material_override = _target_material
	_target_scrim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target_scrim.position = Vector3(1.0, well_h * 0.5 + 0.07, 0.26)
	_target_scrim.visible = false
	add_child(_target_scrim)
	set_caption("")
	set_score(0)


func _layout_plaque() -> void:
	var has_score := score_label.text != ""
	var long_caption := name_label.text.length() > 9
	name_label.font_size = 86 if (has_score and long_caption) else 100
	name_label.position.x = 1.0 - 0.16 if has_score else 1.0


func set_caption(text: String) -> void:
	who_label.text = text
	who_label.visible = text != ""
	_layout_plaque()


func set_score(points: int) -> void:
	score_label.text = str(points) if points > 0 else ""
	_layout_plaque()


## The window has shattered: say where it placed.
func set_out(rank: int) -> void:
	status_label.text = "SHATTERED  %s" % ORDINALS[clampi(rank - 1, 0, 3)]
	status_label.visible = true


## A rival's cullet has landed: say who did it. A bigger hit is bigger news.
func show_foiled(rows: int, from_seat: int) -> void:
	var tint := Palette.seat_color(from_seat).lerp(Color(1.0, 1.0, 1.0), 0.62)
	var size := 100 if rows <= 1 else (150 if rows <= 3 else 200)
	foiled_label.text = "FOILED"
	foiled_label.font_size = size
	foiled_label.outline_size = size / 6
	foiled_label.modulate = tint
	# the name sits just under the word; the dark band covers both lines
	var by_size := 72 if size < 200 else 88
	var em := size * LABEL_PIXEL
	var main_y := foiled_label.position.y
	var by_y := main_y - (em * 0.5 + by_size * LABEL_PIXEL * 0.6)
	var top := main_y + em * 0.5
	var bottom := by_y - by_size * LABEL_PIXEL * 0.5
	foiled_by_label.text = "BY %s" % Palette.SEAT_NAMES[from_seat].to_upper()
	foiled_by_label.font_size = by_size
	foiled_by_label.outline_size = by_size / 6
	foiled_by_label.modulate = tint
	foiled_by_label.position.y = by_y
	_foiled_scrim.position.y = (top + bottom) * 0.5
	_foiled_scrim.scale = Vector3(1.9, (top - bottom) / 0.72, 1.0)
	foiled_label.visible = true
	foiled_by_label.visible = true
	_foiled_scrim.visible = true
	_foiled_span = 0.8 if rows <= 1 else (1.15 if rows <= 3 else 1.6)
	_foiled_time = _foiled_span
	_foiled_since = 0.0
	_foiled_from = from_seat


## The window went down just after a rival's cullet landed: keep that on
## screen, large, above the placing. A window that topped out on its own
## has nobody to blame and shows nothing.
func hold_foiled() -> void:
	var culprit := recent_foiled_by()
	if culprit < 0:
		return
	show_foiled(4, culprit)
	_foiled_span = 2.8
	_foiled_time = _foiled_span


func recent_foiled_by() -> int:
	return _foiled_from if _foiled_since <= 2.5 else -1


func _hide_foiled_banner() -> void:
	foiled_label.visible = false
	foiled_by_label.visible = false
	_foiled_scrim.visible = false
	_foiled_time = 0.0


func clear_foiled() -> void:
	_hide_foiled_banner()
	_foiled_since = 99.0
	_foiled_from = -1


## A rival's cullet is on its way from this window: say how many rows and, on
## a chain, the multiplier. Sits above the arch so it does not cover the glass.
func show_callout(text: String, color: Color) -> void:
	callout_label.text = text
	callout_label.modulate = color.lerp(Color(1.0, 1.0, 1.0), 0.35)
	callout_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	callout_label.visible = true
	_callout_span = 1.4
	_callout_time = _callout_span


## A rival's cullet is aimed at this window: outline the glass in the sent colour.
func show_target(color: Color) -> void:
	_target_material.set_shader_parameter("tint", Color(color.r, color.g, color.b, 1.0))
	_target_scrim.visible = true
	_target_span = 1.1
	_target_time = _target_span


func clear_callouts() -> void:
	callout_label.visible = false
	_target_scrim.visible = false
	_callout_time = 0.0
	_target_time = 0.0


## Glass marks are stronger for players who cannot rely on hue.
func set_marks(strong: bool) -> void:
	for mat in _glass_materials:
		mat.set_shader_parameter("pattern_strength", 1.0 if strong else 0.4)


func set_flash(scale: float) -> void:
	flash_scale = scale
	for mat in _glass_materials:
		mat.set_shader_parameter("flash_gain", scale)


func apply_quality(level: int) -> void:
	projector.shadow_enabled = level >= 1


func _build_projector() -> void:
	_proj_image = Image.create(PROJ_SIZE, PROJ_SIZE, false, Image.FORMAT_RGBA8)
	_proj_image.fill(Color(0, 0, 0))
	_proj_texture = ImageTexture.create_from_image(_proj_image)
	projector = SpotLight3D.new()
	projector.top_level = true
	projector.light_projector = _proj_texture
	projector.light_energy = 8.5
	projector.light_specular = 0.35
	projector.spot_range = 34.0
	projector.spot_attenuation = 0.0
	projector.spot_angle = 13.0
	projector.spot_angle_attenuation = 0.02
	projector.shadow_enabled = true
	projector.shadow_blur = 1.5
	projector.shadow_bias = 0.01
	projector.shadow_normal_bias = 0.5
	projector.light_volumetric_fog_energy = 0.0
	add_child(projector)
	var from := Vector3(Layout.window_x(seat) + Layout.PROJECTOR_POS.x, Layout.PROJECTOR_POS.y, Layout.PROJECTOR_POS.z)
	var to := Vector3(Layout.window_x(seat), Layout.SILL + Defs.WELL_H * Layout.CELL * 0.45, Layout.GLASS_Z)
	projector.look_at_from_position(from, to, Vector3.UP)


## Custom data of the pane at cell i: (glass, piece, flags, index + flash).
func _cell_data(i: int, flash: float) -> Color:
	var w = player.well
	var pid: int = w.pids[i]
	var x := i % Defs.WELL_W
	var y := i / Defs.WELL_W
	var flags := 0
	if x > 0 and w.pids[i - 1] == pid:
		flags |= 1
	if x < Defs.WELL_W - 1 and w.pids[i + 1] == pid:
		flags |= 2
	if y > 0 and w.pids[i - Defs.WELL_W] == pid:
		flags |= 4
	if y < Defs.ROWS - 1 and w.pids[i + Defs.WELL_W] == pid:
		flags |= 8
	return Color(w.cells[i], pid, flags, i + flash)


## Flags for the k-th cell of a piece from its own cells.
static func _piece_flags(cells: Array, k: int) -> int:
	var c: Vector2i = cells[k]
	var flags := FREE
	if cells.has(c + Vector2i(-1, 0)):
		flags |= 1
	if cells.has(c + Vector2i(1, 0)):
		flags |= 2
	if cells.has(c + Vector2i(0, -1)):
		flags |= 4
	if cells.has(c + Vector2i(0, 1)):
		flags |= 8
	return flags


## Rebuilds everything that depends on the grid and the table.
func refresh() -> void:
	var w = player.well
	var show: bool = player.alive
	for i in Defs.WELL_W * Defs.WELL_H:
		if not show or w.cells[i] == Defs.EMPTY:
			panes.set_instance_transform(i, HIDDEN)
			continue
		panes.set_instance_transform(i, Transform3D(Basis(), Vector3((i % Defs.WELL_W) * Layout.CELL, (i / Defs.WELL_W) * Layout.CELL, 0)))
		panes.set_instance_custom_data(i, _cell_data(i, 0.0))
	_update_table()
	_update_projector()
	_snap = true


func _update_table() -> void:
	var show: bool = player.alive
	var s := Layout.TABLE_SCALE
	for slot in 2:
		var g: Dictionary = player.table[slot]
		var cells: Array = Defs.SHAPES[g.shape][0]
		var minx := 9
		var maxx := -9
		var miny := 9
		var maxy := -9
		for c: Vector2i in cells:
			minx = mini(minx, c.x)
			maxx = maxi(maxx, c.x)
			miny = mini(miny, c.y)
			maxy = maxi(maxy, c.y)
		var up_cells: Array[Vector2i] = []
		for c: Vector2i in cells:
			up_cells.append(Vector2i(c.x - minx, maxy - c.y))
		var w_cells := float(maxx - minx + 1)
		var h_cells := float(maxy - miny + 1)
		var anchor := Vector3(1.0 + (-0.45 if slot == 0 else 0.45), Defs.WELL_H * Layout.CELL + Layout.TABLE_Y, 0.0)
		for k in 4:
			var index := slot * 4 + k
			if not show:
				table.set_instance_transform(index, HIDDEN)
				continue
			var uc: Vector2i = up_cells[k]
			var offset := Vector3((uc.x - w_cells * 0.5) * Layout.CELL * s, (uc.y - h_cells * 0.5) * Layout.CELL * s, 0.0)
			table.set_instance_transform(index, Transform3D(Basis().scaled(Vector3(s, s, 1.0)), anchor + offset))
			table.set_instance_custom_data(index, Color(g.color, 500 + slot, _piece_flags(up_cells, k), uc.y * Defs.WELL_W + uc.x))


func _update_projector() -> void:
	var w = player.well
	var x0 := (PROJ_SIZE - Defs.WELL_W * PROJ_CELL) / 2
	_proj_image.fill(Color(0, 0, 0))
	if player.alive:
		for y in Defs.WELL_H:
			for x in Defs.WELL_W:
				var code: int = w.cells[y * Defs.WELL_W + x]
				if code != Defs.EMPTY:
					var rect := Rect2i(x0 + (Defs.WELL_W - 1 - x) * PROJ_CELL, (Defs.WELL_H - 1 - y) * PROJ_CELL, PROJ_CELL, PROJ_CELL)
					_proj_image.fill_rect(rect, Palette.GLASS[code].linear_to_srgb())
	_proj_texture.update(_proj_image)


func _process(delta: float) -> void:
	if player == null or paused:
		return
	_time += delta
	_update_active(delta)
	_update_danger(delta)
	# the light the window throws onto the floor follows the falling piece;
	# the image is only 80x80, so redrawing it per frame is cheap
	if player.alive and player.well.has_piece:
		_update_projector()
	_update_flash()
	_update_tray()
	_lift = move_toward(_lift, 0.0, delta * 7.0)
	_update_foiled(delta)
	_update_callouts(delta)
	_panes_node.position = Vector3(0, -_lift * Layout.CELL, 0)
	# Use the exact same steps as _jolt_room(). Shorter steps at high refresh
	# rates would damp the spring less and let it dip past the predicted floor.
	_jolt_remainder += minf(delta, 0.25)
	var steps := floori(_jolt_remainder / JOLT_STEP)
	_jolt_remainder -= steps * JOLT_STEP
	for i in steps:
		_jolt_velocity += (-JOLT_STIFFNESS * _jolt_offset - JOLT_DAMPING * _jolt_velocity) * JOLT_STEP
		_jolt_offset += _jolt_velocity * JOLT_STEP
	# Interpolate towards the next step for display only. Scaling here lets
	# the player turn down a jolt that is already in progress.
	var next_velocity := _jolt_velocity + (-JOLT_STIFFNESS * _jolt_offset - JOLT_DAMPING * _jolt_velocity) * JOLT_STEP
	var shown := _jolt_offset + next_velocity * _jolt_remainder
	position = _base_position + Vector3(0.0, shown * shake_scale, 0.0)


func _update_foiled(delta: float) -> void:
	_foiled_since += delta
	if _foiled_time <= 0.0:
		return
	_foiled_time -= delta
	if _foiled_time <= 0.0:
		_hide_foiled_banner()
		return
	var t := 1.0 - _foiled_time / _foiled_span
	var pop := pow(maxf(1.0 - t / 0.16, 0.0), 2.0) * 0.25 * flash_scale
	var alpha := clampf((1.0 - t) / 0.3, 0.0, 1.0)
	foiled_label.scale = Vector3.ONE * (1.0 + pop)
	foiled_by_label.scale = Vector3.ONE * (1.0 + pop)
	foiled_label.modulate.a = alpha
	foiled_by_label.modulate.a = alpha
	foiled_label.outline_modulate.a = 0.92 * alpha
	foiled_by_label.outline_modulate.a = 0.92 * alpha
	_scrim_material.set_shader_parameter("strength", 0.8 * minf(alpha * 1.5, 1.0))


## The attack callout pops in, holds, then fades; the target frame fades out.
func _update_callouts(delta: float) -> void:
	if _callout_time > 0.0:
		_callout_time -= delta
		if _callout_time <= 0.0:
			callout_label.visible = false
		else:
			var t := 1.0 - _callout_time / _callout_span
			var pop := pow(maxf(1.0 - t / 0.14, 0.0), 2.0) * 0.3 * flash_scale
			var alpha := clampf((1.0 - t) / 0.25, 0.0, 1.0)
			callout_label.scale = Vector3.ONE * (1.0 + pop)
			callout_label.modulate.a = alpha
			callout_label.outline_modulate.a = 0.92 * alpha
	if _target_time > 0.0:
		_target_time -= delta
		if _target_time <= 0.0:
			_target_scrim.visible = false
		else:
			var t := 1.0 - _target_time / _target_span
			_target_material.set_shader_parameter("strength", 0.9 * clampf((1.0 - t) / 0.3, 0.0, 1.0))


func _update_active(delta: float) -> void:
	var w = player.well
	if not player.alive or not w.has_piece:
		for k in 4:
			active.set_instance_transform(k, HIDDEN)
			ghost.set_instance_transform(k, HIDDEN)
		return
	if _snap:
		_vis_py = w.py
		_snap = false
	else:
		_vis_py = move_toward(_vis_py, w.py, delta * 22.0)
	var offset: float = (_vis_py - w.py) * Layout.CELL
	w.piece_cells(_cells)
	var drop: int = w.drop_distance()
	for k in 4:
		var c: Vector2i = _cells[k]
		var flags := _piece_flags(_cells, k)
		var data := Color(w.color, w.pid, flags, float(k))
		active.set_instance_transform(k, Transform3D(Basis(), Vector3(c.x * Layout.CELL, c.y * Layout.CELL + offset, 0.012)))
		active.set_instance_custom_data(k, data)
		var g := Vector2i(c.x, c.y - drop)
		ghost.set_instance_transform(k, Transform3D(Basis(), Vector3(g.x * Layout.CELL, g.y * Layout.CELL, 0.006)))
		ghost.set_instance_custom_data(k, Color(w.color, w.pid, flags, g.y * Defs.WELL_W + g.x))


## A window whose stack or tray is close to the top glows hot red,
## pulsing; scaled by the reduce-flash setting via flash_scale.
func _update_danger(delta: float) -> void:
	var target := 0.0
	if player.alive:
		var h: int = player.well.max_height()
		var tr: int = player.tray_rows()
		target = clampf((h - 15) / 5.0, 0.0, 1.0) + clampf((tr - 8) / 16.0, 0.0, 1.0)
		target = clampf(target, 0.0, 1.0)
	_danger = move_toward(_danger, target, delta * 2.0)
	var pulse := 0.55 + 0.45 * sin(_time * 6.0)
	for mat in _danger_materials:
		mat.set_shader_parameter("danger_gain", _danger * pulse * flash_scale)


## Rows that are about to shatter glow white-hot.
func _update_flash() -> void:
	if player.clear_timer <= 0 or player.clearing_rows.is_empty():
		return
	var t := 1.0 - float(player.clear_timer) / float(Defs.CLEAR_DELAY_TICKS)
	var flash := t * t
	for y: int in player.clearing_rows:
		if y >= Defs.WELL_H:
			continue
		for x in Defs.WELL_W:
			var i := y * Defs.WELL_W + x
			panes.set_instance_custom_data(i, _cell_data(i, flash))


func _update_tray() -> void:
	var key := 0
	var now: int = player.now()
	var total := 0
	for b: Dictionary in player.tray:
		key = (key * 31 + int(b.rows)) * 11 + (int(b.from) + 1) * 2 + (1 if b.ready <= now else 0)
		total += int(b.rows)
	# the gauge shows MAX_TRAY slivers; say how many more are waiting
	if total > MAX_TRAY:
		tray_more_label.text = "+%d" % (total - MAX_TRAY)
		tray_more_label.visible = true
	else:
		tray_more_label.visible = false
	if key == _tray_key:
		return
	_tray_key = key
	var n := 0
	var most_from := -1
	var most_rows := 0
	var step := Defs.WELL_H * Layout.CELL / MAX_TRAY
	for b: Dictionary in player.tray:
		if b.rows > most_rows:
			most_rows = b.rows
			most_from = b.from
		var tint := Palette.seat_color(b.from) if b.from >= 0 else Color(0.6, 0.62, 0.66)
		var ready := 1.0 if b.ready <= now else 0.0
		for k in int(b.rows):
			if n >= MAX_TRAY:
				break
			var basis := Basis().scaled(Vector3(Layout.GAUGE_W, step * 0.8, 1.0))
			var origin := Vector3(1.0 + Layout.GAUGE_DX - Layout.GAUGE_W * 0.5, n * step + step * 0.1, 0.075 - Layout.GLASS_Z)
			tray.set_instance_transform(n, Transform3D(basis, origin))
			tray.set_instance_color(n, tint)
			tray.set_instance_custom_data(n, Color(ready, 0, 0, 0))
			n += 1
	for i in range(n, MAX_TRAY):
		tray.set_instance_transform(i, HIDDEN)
	if total > 0 and player.alive:
		tray_label.text = str(total)
		tray_label.modulate = Palette.seat_color(most_from) if most_from >= 0 else Color(0.80, 0.82, 0.86)
		var lp := tray_label.position
		lp.y = n * step + 0.18
		tray_label.position = lp
		tray_label.visible = true
	else:
		tray_label.visible = false


## Cullet has landed: the stack rises into place and the window jolts.
## The kick is tuned so the first dip is about 0.02 * strength metres. Kicks
## that come close together add up, but the window never dips deeper than the
## strongest single kick takes it from rest, however many land and whenever
## (fast-forward, --skip, a kick at the bottom of a dip): a kick is cut to the
## room that is left.
func jolt(rows: int) -> void:
	_lift = minf(float(rows), 6.0)
	var kick := JOLT_KICK * minf(0.4 + 0.12 * rows, 1.2)
	_jolt_velocity -= clampf(_jolt_room(), 0.0, kick)


## The largest downward kick (m/s) that keeps the dip that follows within the
## strongest single kick's. The spring is linear, so the motion after a kick
## of speed k is the motion without it plus k times the motion after a kick
## of 1 m/s from rest; each look-ahead step where that kick pulls the window
## down limits k.
func _jolt_room() -> float:
	if _jolt_floor < 0.0:
		_jolt_floor = -_jolt_lowest(0.0, -JOLT_KICK * 1.2)
	var x := _jolt_offset
	var v := _jolt_velocity
	var ux := 0.0
	var uv := -1.0
	var room := INF
	for i in JOLT_LOOKAHEAD:
		v += (-JOLT_STIFFNESS * x - JOLT_DAMPING * v) * JOLT_STEP
		x += v * JOLT_STEP
		uv += (-JOLT_STIFFNESS * ux - JOLT_DAMPING * uv) * JOLT_STEP
		ux += uv * JOLT_STEP
		if ux < 0.0:
			room = minf(room, (x + _jolt_floor) / -ux)
	return room


## The lowest offset (m) the spring reaches from the given state.
static func _jolt_lowest(x: float, v: float) -> float:
	var lowest := x
	for i in JOLT_LOOKAHEAD:
		v += (-JOLT_STIFFNESS * x - JOLT_DAMPING * v) * JOLT_STEP
		x += v * JOLT_STEP
		lowest = minf(lowest, x)
	return lowest


func snap_piece() -> void:
	_snap = true


## World position of the tray of this window, for shards flying in.
func tray_position(rows: int) -> Vector3:
	var step := Defs.WELL_H * Layout.CELL / MAX_TRAY
	return Vector3(Layout.window_x(seat) + Layout.GAUGE_DX, Layout.SILL + minf(rows, 20.0) * step, 0.1)


## World position of the middle of a row of this window.
func row_position(row: int) -> Vector3:
	return Vector3(Layout.window_x(seat), Layout.SILL + (row + 0.5) * Layout.CELL, Layout.GLASS_Z + 0.06)
