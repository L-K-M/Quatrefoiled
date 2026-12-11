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
const MAX_TRAY := 24
const PROJ_SIZE := 80              # the projector image is square; the well fills its middle
const PROJ_CELL := 4
const FREE := 32                   # flag: pane is not part of the window grid
const ORDINALS: Array[String] = ["1ST", "2ND", "3RD", "4TH"]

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
var name_label: Label3D
var score_label: Label3D
var status_label: Label3D
var foiled_label: Label3D
var foiled_by_label: Label3D
var _foiled_scrim: MeshInstance3D
var _scrim_material: ShaderMaterial
var flash_scale := 1.0
var _panes_node: MultiMeshInstance3D
var _glass_materials: Array[ShaderMaterial] = []
var _proj_image: Image
var _proj_texture: ImageTexture
var _vis_py := 0.0
var _snap := true
var _cells: Array = []
var _lift := 0.0
var _shake := 0.0
var _tray_key := -1
var shake_scale := 1.0
var _foiled_time := 0.0
var _foiled_span := 1.0
var _foiled_since := 99.0
var _foiled_from := -1
var callout_label: Label3D
var _callout_time := 0.0
var _callout_span := 1.0
var _target_scrim: MeshInstance3D
var _target_material: ShaderMaterial
var _target_time := 0.0
var _target_span := 1.0
var _base_position := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


## Builds the window once. `bind` gives it the glazier to show.
func setup(p_seat: int) -> void:
	seat = p_seat
	_base_position = Vector3(Layout.window_x(seat) - 1.0, Layout.SILL, Layout.GLASS_Z)
	position = _base_position
	_rng.seed = seat * 977 + 13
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
	active = _multimesh(4, active_material).multimesh
	var table_material: ShaderMaterial = base.duplicate()
	table_material.set_shader_parameter("clip_above", 1000.0)
	table_material.set_shader_parameter("clip_below", -1000.0)
	table_material.set_shader_parameter("backlight", 1.5)
	table = _multimesh(8, table_material).multimesh
	_glass_materials = [base, active_material, table_material]
	var ghost_material := ShaderMaterial.new()
	ghost_material.shader = load("res://src/view/shaders/ghost.gdshader")
	ghost_material.set_shader_parameter("glass_colors", Palette.glass_vector3())
	ghost_material.set_shader_parameter("cell_size", Layout.CELL)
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
	_shake = 0.0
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
	var font: Font = load("res://assets/fonts/Cinzel-VF.ttf")
	var plaque_y := Layout.PLAQUE_Y - Layout.SILL
	var plaque_z := 0.04 - Layout.GLASS_Z
	name_label = _label(font, 56, Color(0.95, 0.80, 0.46))
	name_label.position = Vector3(1.0 - 0.22, plaque_y, plaque_z)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label = _label(font, 76, Color(1.0, 0.90, 0.62))
	score_label.position = Vector3(1.0 + 0.5, plaque_y, plaque_z)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label = _label(font, 80, Color(1.0, 0.86, 0.72))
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
	_foiled_scrim = MeshInstance3D.new()
	var band := QuadMesh.new()
	band.size = Vector2(1.0, 1.0)
	_foiled_scrim.mesh = band
	_scrim_material = ShaderMaterial.new()
	_scrim_material.shader = load("res://src/view/shaders/scrim.gdshader")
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
	set_caption(Palette.SEAT_NAMES[seat].to_upper())
	set_score(0)


func set_caption(text: String) -> void:
	name_label.text = text


func set_score(points: int) -> void:
	score_label.text = str(points) if points > 0 else ""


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
	if _foiled_from < 0 or _foiled_since > 2.5:
		return
	show_foiled(4, _foiled_from)
	_foiled_span = 2.8
	_foiled_time = _foiled_span


func clear_foiled() -> void:
	foiled_label.visible = false
	foiled_by_label.visible = false
	_foiled_scrim.visible = false
	_foiled_time = 0.0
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
	projector.light_projector = _proj_texture
	projector.light_energy = 14.0
	projector.light_specular = 0.4
	projector.spot_range = 34.0
	projector.spot_attenuation = 0.0
	projector.spot_angle = 10.0
	projector.spot_angle_attenuation = 0.02
	projector.shadow_enabled = true
	projector.shadow_blur = 1.5
	projector.light_volumetric_fog_energy = 0.0   # the built-in fog ignores the projector, so it would glow white
	add_child(projector)
	var from := Vector3(Layout.window_x(seat) + Layout.PROJECTOR_POS.x, Layout.PROJECTOR_POS.y, Layout.PROJECTOR_POS.z)
	var to := Vector3(Layout.window_x(seat), Layout.SILL + Defs.WELL_H * Layout.CELL * 0.5, Layout.GLASS_Z)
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
		var centre := Vector2((minx + maxx + 1) * 0.5, (miny + maxy + 1) * 0.5)
		var anchor := Vector3(1.0 + (-0.4 if slot == 0 else 0.4), Defs.WELL_H * Layout.CELL + Layout.TABLE_Y, 0.0)
		for k in 4:
			var index := slot * 4 + k
			if not show:
				table.set_instance_transform(index, HIDDEN)
				continue
			var c: Vector2i = cells[k]
			var offset := Vector3((c.x + 0.5 - centre.x) * Layout.CELL * s, -(c.y + 0.5 - centre.y) * Layout.CELL * s, 0.0)
			table.set_instance_transform(index, Transform3D(Basis().scaled(Vector3(s, s, 1.0)), anchor + offset))
			table.set_instance_custom_data(index, Color(g.color, 500 + slot, _piece_flags(cells, k), c.y * Defs.WELL_W + c.x))


func _update_projector() -> void:
	var w = player.well
	var x0 := (PROJ_SIZE - Defs.WELL_W * PROJ_CELL) / 2
	_proj_image.fill(Color(0, 0, 0))
	if player.alive:
		for y in Defs.WELL_H:
			for x in Defs.WELL_W:
				var code: int = w.cells[y * Defs.WELL_W + x]
				if code != Defs.EMPTY:
					# the projector looks at the window from behind, so its image runs right to left
					var rect := Rect2i(x0 + (Defs.WELL_W - 1 - x) * PROJ_CELL, (Defs.WELL_H - 1 - y) * PROJ_CELL, PROJ_CELL, PROJ_CELL)
					_proj_image.fill_rect(rect, Palette.GLASS[code])
		if w.has_piece:
			w.piece_cells(_cells)
			for c: Vector2i in _cells:
				if c.y < Defs.WELL_H:
					var rect := Rect2i(x0 + (Defs.WELL_W - 1 - c.x) * PROJ_CELL, (Defs.WELL_H - 1 - c.y) * PROJ_CELL, PROJ_CELL, PROJ_CELL)
					_proj_image.fill_rect(rect, Palette.GLASS[w.color])
	_proj_texture.update(_proj_image)


func _process(delta: float) -> void:
	if player == null:
		return
	_update_active(delta)
	_update_flash()
	_update_tray()
	_lift = move_toward(_lift, 0.0, delta * 7.0)
	_shake = move_toward(_shake, 0.0, delta * 3.0)
	_update_foiled(delta)
	_update_callouts(delta)
	_panes_node.position = Vector3(0, -_lift * Layout.CELL, 0)
	var jolt := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), 0.0) * _shake * shake_scale * 0.02
	position = _base_position + jolt


## The FOILED announcement settles from a slightly larger size, holds, then fades.
func _update_foiled(delta: float) -> void:
	_foiled_since += delta
	if _foiled_time <= 0.0:
		return
	_foiled_time -= delta
	if _foiled_time <= 0.0:
		clear_foiled()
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
		var data := Color(w.color, w.pid, flags, c.y * Defs.WELL_W + c.x)
		active.set_instance_transform(k, Transform3D(Basis(), Vector3(c.x * Layout.CELL, c.y * Layout.CELL + offset, 0.012)))
		active.set_instance_custom_data(k, data)
		var g := Vector2i(c.x, c.y - drop)
		ghost.set_instance_transform(k, Transform3D(Basis(), Vector3(g.x * Layout.CELL, g.y * Layout.CELL, 0.006)))
		ghost.set_instance_custom_data(k, Color(w.color, w.pid, flags, g.y * Defs.WELL_W + g.x))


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
	for b: Dictionary in player.tray:
		key = (key * 31 + int(b.rows)) * 11 + (int(b.from) + 1) * 2 + (1 if b.ready <= now else 0)
	if key == _tray_key:
		return
	_tray_key = key
	var n := 0
	var step := Defs.WELL_H * Layout.CELL / MAX_TRAY
	for b: Dictionary in player.tray:
		var tint := Palette.seat_color(b.from) if b.from >= 0 else Color(0.6, 0.62, 0.66)
		var ready := 1.0 if b.ready <= now else 0.0
		for k in int(b.rows):
			if n >= MAX_TRAY:
				break
			var basis := Basis().scaled(Vector3(Layout.GAUGE_W, step * 0.62, 1.0))
			var origin := Vector3(1.0 + Layout.GAUGE_DX - Layout.GAUGE_W * 0.5, n * step + step * 0.19, 0.075 - Layout.GLASS_Z)
			tray.set_instance_transform(n, Transform3D(basis, origin))
			tray.set_instance_color(n, tint)
			tray.set_instance_custom_data(n, Color(ready, 0, 0, 0))
			n += 1
	for i in range(n, MAX_TRAY):
		tray.set_instance_transform(i, HIDDEN)


## Cullet has landed: the stack rises into place and the window jolts.
func jolt(rows: int) -> void:
	_lift = minf(float(rows), 6.0)
	_shake = minf(0.4 + 0.12 * rows, 1.2)


func snap_piece() -> void:
	_snap = true


## World position of the tray of this window, for shards flying in.
func tray_position(rows: int) -> Vector3:
	var step := Defs.WELL_H * Layout.CELL / MAX_TRAY
	return Vector3(Layout.window_x(seat) + Layout.GAUGE_DX, Layout.SILL + minf(rows, 20.0) * step, 0.1)


## World position of the middle of a row of this window.
func row_position(row: int) -> Vector3:
	return Vector3(Layout.window_x(seat), Layout.SILL + (row + 0.5) * Layout.CELL, Layout.GLASS_Z + 0.06)
