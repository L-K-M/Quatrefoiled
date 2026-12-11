extends Node3D
## The hall: a stone wall with four lancet windows, a polished floor, candles,
## the environment and the camera.

const Layout = preload("res://src/view/layout.gd")
const MeshKit = preload("res://src/view/mesh_kit.gd")
const Palette = preload("res://src/view/palette.gd")
const Settings = preload("res://src/game/settings.gd")
const Textures = preload("res://src/view/textures.gd")

var camera: Camera3D
var _focus: CameraAttributesPractical
var _focus_pull := 0.0             # 0: the hall is sharp, 1: a menu has pulled the focus off it
var _focus_target := 0.0
var _focus_allowed := true
var environment: Environment
var candles_enabled := true
var _quad: ArrayMesh
var _candle_lights: Array[OmniLight3D] = []
var _candle_flames: Array[MeshInstance3D] = []
var _candle_energy: Array[float] = []
var _foil_materials: Array[ShaderMaterial] = []
var _foil_states: Array = []
var _candle_flame_base: Array[Transform3D] = []
var _flare := 0.0
var flare_scale := 1.0
var _time := 0.0
var _render_choice := 0


func _ready() -> void:
	_quad = MeshKit.unit_quad()
	_build_environment()
	_build_camera()
	_build_focus()
	_build_room()
	_build_floor()
	_build_dressing()
	_build_candles()
	get_window().dpi_changed.connect(_on_dpi_changed)


## The hall can be drawn at a lower resolution and scaled up to the window,
## with MetalFX on a Mac and AMD FSR elsewhere; the menus stay sharp.
## choice indexes Settings.RENDER_SCALES; Auto is worked out again when the
## window moves to a screen with a different scale.
func apply_render_scale(choice: int) -> void:
	_render_choice = choice
	var fraction := Settings.render_fraction(choice)
	var viewport := get_viewport()
	viewport.scaling_3d_scale = fraction
	if fraction >= 1.0:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	elif RenderingServer.get_current_rendering_driver_name() == "metal":
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	else:
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR


func _on_dpi_changed() -> void:
	if _render_choice == 0:
		apply_render_scale(0)


## 0 low, 1 medium, 2 high, 3 ultra. Low keeps the glass, the candles and
## the bloom and drops everything that traces or scatters light.
func apply_quality(level: int) -> void:
	environment.sdfgi_enabled = level >= 2
	environment.sdfgi_cascades = 4 if level < 3 else 6
	environment.ssil_enabled = level >= 2
	environment.volumetric_fog_enabled = level >= 2
	environment.ssr_enabled = level >= 1
	environment.ssr_max_steps = 48 if level == 1 else (96 if level == 2 else 128)
	environment.ssao_enabled = level >= 1
	for light in _candle_lights:
		light.shadow_enabled = level >= 3
	_focus_allowed = level >= 1
	var viewport := get_viewport()
	viewport.msaa_3d = Viewport.MSAA_4X if level >= 3 else (Viewport.MSAA_2X if level == 2 else Viewport.MSAA_DISABLED)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _process(delta: float) -> void:
	_time += delta
	_flare = move_toward(_flare, 0.0, delta * 1.4)
	var boost := _flare * flare_scale
	for i in _candle_lights.size():
		var flicker := 0.86 + 0.09 * sin(_time * 7.3 + i * 2.1) + 0.05 * sin(_time * 17.1 + i * 5.3)
		_candle_lights[i].light_energy = _candle_energy[i] * (flicker + boost * 1.5) * (1.0 if candles_enabled else 0.0)
		var s := 1.0 + boost * 0.9
		_candle_flames[i].transform = Transform3D(_candle_flame_base[i].basis.scaled(Vector3(s, s * (1.0 + boost * 0.7), 1.0)), _candle_flame_base[i].origin)
	for flame in _candle_flames:
		flame.visible = candles_enabled
	for i in _foil_materials.size():
		var st: Dictionary = _foil_states[i]
		var mat := _foil_materials[i]
		var c := Palette.seat_color(i)
		if not st.alive:
			mat.set_shader_parameter("tint_override", Color(c.r * 0.25 + 0.04, c.g * 0.25 + 0.04, c.b * 0.25 + 0.05, 1.0))
			mat.set_shader_parameter("backlight", 0.14)
		elif st.winner:
			var pulse := 2.1 + 0.45 * sin(_time * 4.5)
			mat.set_shader_parameter("tint_override", Color(lerpf(c.r, 1.0, 0.2), lerpf(c.g, 0.92, 0.2), lerpf(c.b, 0.65, 0.15), 1.0))
			mat.set_shader_parameter("backlight", pulse)
		elif float(st.danger) > 0.0:
			var pulse := 1.35 + (0.65 * (0.5 + 0.5 * sin(_time * 9.0 + float(i)))) * float(st.danger)
			mat.set_shader_parameter("tint_override", Color(c.r, c.g, c.b, 1.0))
			mat.set_shader_parameter("backlight", pulse)
		else:
			mat.set_shader_parameter("tint_override", Color(c.r, c.g, c.b, 1.0))
			mat.set_shader_parameter("backlight", 1.4)
	if _focus_pull != _focus_target:
		_focus_pull = move_toward(_focus_pull, _focus_target, delta / 0.35)
		_focus.dof_blur_far_enabled = _focus_pull > 0.0
		_focus.dof_blur_amount = 0.12 * smoothstep(0.0, 1.0, _focus_pull)


## A large volley, a landing or a shattered window makes the candles flare.
func flare(strength: float) -> void:
	_flare = minf(_flare + strength, 2.5)


func set_foil_state(seat: int, alive: bool, danger: float = 0.0, winner: bool = false) -> void:
	if seat < 0 or seat >= _foil_states.size():
		return
	_foil_states[seat] = {"alive": alive, "danger": clampf(danger, 0.0, 1.0), "winner": winner}


static func shader_material(path: String, params: Dictionary = {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	return mat


func _mesh_node(kit: MeshKit, material: Material, shadows: bool = true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = kit.commit()
	node.material_override = material
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.004, 0.005, 0.008)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.10, 0.12, 0.17)
	environment.ambient_light_energy = 0.35
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG

	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0

	environment.glow_enabled = true
	environment.glow_intensity = 0.35
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.03
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_hdr_threshold = 1.2
	environment.glow_hdr_scale = 2.0

	environment.ssr_enabled = false
	environment.ssr_max_steps = 96
	environment.ssr_fade_in = 0.15
	environment.ssr_fade_out = 2.0
	environment.ssr_depth_tolerance = 0.2

	environment.ssao_enabled = false
	environment.ssao_radius = 1.0
	environment.ssao_intensity = 2.0
	environment.ssao_power = 1.5

	environment.ssil_enabled = false
	environment.ssil_radius = 4.0
	environment.ssil_intensity = 1.0

	environment.sdfgi_enabled = false
	environment.sdfgi_cascades = 4
	environment.sdfgi_min_cell_size = 0.2
	environment.sdfgi_use_occlusion = true
	environment.sdfgi_bounce_feedback = 0.5
	environment.sdfgi_energy = 1.0
	environment.sdfgi_read_sky_light = false
	environment.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT

	environment.volumetric_fog_enabled = false
	environment.volumetric_fog_density = 0.004
	environment.volumetric_fog_albedo = Color(0.92, 0.94, 1.0)
	environment.volumetric_fog_anisotropy = 0.55
	environment.volumetric_fog_length = 48.0
	environment.volumetric_fog_detail_spread = 2.0
	environment.volumetric_fog_gi_inject = 1.0
	environment.volumetric_fog_ambient_inject = 0.08
	environment.volumetric_fog_sky_affect = 0.0

	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.near = Layout.CAMERA_NEAR
	camera.far = Layout.CAMERA_FAR
	camera.position = Layout.CAMERA_POS
	add_child(camera)
	camera.make_current()
	get_viewport().size_changed.connect(fit_camera)
	fit_camera()


func fit_camera(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if camera == null:
		return
	var vp_size := viewport_size if viewport_size.x > 0.0 and viewport_size.y > 0.0 else get_viewport().get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return
	var aspect := vp_size.x / vp_size.y
	var base_aspect := 16.0 / 9.0
	if aspect > base_aspect:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(Layout.CAMERA_H_FOV) * 0.5) / base_aspect))
	else:
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.fov = Layout.CAMERA_H_FOV


## Behind a menu the camera's focus comes forward off the wall: the hall
## softens into light and colour, and the menu's type no longer sits on the
## detail of the windows. Everything on the wall is beyond the far focus;
## the floor in front of the camera stays sharp.
func _build_focus() -> void:
	_focus = CameraAttributesPractical.new()
	_focus.dof_blur_far_distance = 7.0
	_focus.dof_blur_far_transition = 6.0
	_focus.dof_blur_amount = 0.0
	camera.attributes = _focus


func set_menu_focus(on: bool) -> void:
	_focus_target = 1.0 if on and _focus_allowed else 0.0


func _build_room() -> void:
	var kit := MeshKit.new()
	var z0 := Layout.WALL_Z - Layout.WALL_DEPTH
	var hw := Layout.HALL_HALF_W
	var depth := Layout.HALL_BACK - z0 + 0.5
	# the wall below the sills
	kit.box(Vector3(-hw, -0.3, z0), Vector3(hw * 2.0, Layout.SILL + 0.3, Layout.WALL_DEPTH))
	# piers between the windows
	var edges: Array[float] = [-hw]
	for i in 4:
		edges.append(Layout.window_x(i) - 1.0)
		edges.append(Layout.window_x(i) + 1.0)
	edges.append(hw)
	for i in 5:
		var x0 := edges[i * 2]
		var x1 := edges[i * 2 + 1]
		kit.box(Vector3(x0, Layout.SILL, z0), Vector3(x1 - x0, Layout.SPRING - Layout.SILL, Layout.WALL_DEPTH))
	# the wall above, with the pointed arch of each window cut out
	var arch := Layout.arch_points()
	for i in 4:
		var cx := Layout.window_x(i)
		var half := Layout.PITCH * 0.5
		var poly := PackedVector2Array()
		poly.append(Vector2(cx - half, Layout.SPRING))
		for p in arch:
			poly.append(Vector2(cx + p.x, Layout.SPRING + p.y))
		poly.append(Vector2(cx + half, Layout.SPRING))
		poly.append(Vector2(cx + half, Layout.HALL_TOP))
		poly.append(Vector2(cx - half, Layout.HALL_TOP))
		kit.extrude(poly, z0, Layout.WALL_Z)
	var outer_left := Layout.window_x(0) - Layout.PITCH * 0.5
	var outer_right := Layout.window_x(3) + Layout.PITCH * 0.5
	kit.box(Vector3(-hw, Layout.SPRING, z0), Vector3(outer_left + hw, Layout.HALL_TOP - Layout.SPRING, Layout.WALL_DEPTH))
	kit.box(Vector3(outer_right, Layout.SPRING, z0), Vector3(hw - outer_right, Layout.HALL_TOP - Layout.SPRING, Layout.WALL_DEPTH))
	# ceiling, side walls, back wall
	kit.box(Vector3(-hw, Layout.HALL_TOP, z0), Vector3(hw * 2.0, 0.4, depth))
	kit.box(Vector3(-hw - 0.5, -0.3, z0), Vector3(0.5, Layout.HALL_TOP + 0.7, depth))
	kit.box(Vector3(hw, -0.3, z0), Vector3(0.5, Layout.HALL_TOP + 0.7, depth))
	kit.box(Vector3(-hw, -0.3, Layout.HALL_BACK), Vector3(hw * 2.0, Layout.HALL_TOP + 0.7, 0.5))
	var stone := shader_material("res://src/view/shaders/stone.gdshader", {
		"noise_tex": Textures.noise(),
		"normal_tex": Textures.normal_map(),
	})
	_mesh_node(kit, stone)


func _build_floor() -> void:
	var kit := MeshKit.new()
	var hw := Layout.HALL_HALF_W
	kit.quad(Vector3(-hw, 0, -1.0), Vector3(hw, 0, -1.0), Vector3(hw, 0, Layout.HALL_BACK), Vector3(-hw, 0, Layout.HALL_BACK), Vector3(0, 1, 0))
	var mat := shader_material("res://src/view/shaders/floor.gdshader", {
		"noise_tex": Textures.noise(),
		"normal_tex": Textures.normal_map(),
	})
	_mesh_node(kit, mat, false)


func _build_dressing() -> void:
	var iron := MeshKit.new()
	var brass := MeshKit.new()
	var plaque_face := MeshKit.new()
	var t := 0.07
	var d := 0.16
	var z := Layout.GLASS_Z - 0.06
	var well_h := Layout.SPRING - Layout.SILL
	for i in 4:
		var cx := Layout.window_x(i)
		iron.box(Vector3(cx - 1.0, Layout.SILL, z), Vector3(t, well_h, d))
		iron.box(Vector3(cx + 1.0 - t, Layout.SILL, z), Vector3(t, well_h, d))
		iron.box(Vector3(cx - 1.0, Layout.SILL, z), Vector3(2.0, t, d))
		iron.box(Vector3(cx - 1.0, Layout.SPRING - t, z), Vector3(2.0, t, d))
		iron.box(Vector3(cx + Layout.GAUGE_DX - Layout.GAUGE_W * 0.5 - 0.025, Layout.SILL, 0.0),
			Vector3(Layout.GAUGE_W + 0.05, well_h, 0.05))
		brass.box(Vector3(cx - (Layout.PLAQUE_W + 0.06) * 0.5, Layout.PLAQUE_Y - (Layout.PLAQUE_H + 0.05) * 0.5, 0.0),
			Vector3(Layout.PLAQUE_W + 0.06, Layout.PLAQUE_H + 0.05, 0.024))
		plaque_face.box(Vector3(cx - (Layout.PLAQUE_W - 0.03) * 0.5, Layout.PLAQUE_Y - (Layout.PLAQUE_H - 0.04) * 0.5, 0.0),
			Vector3(Layout.PLAQUE_W - 0.03, Layout.PLAQUE_H - 0.04, 0.032))
	var iron_mat := shader_material("res://src/view/shaders/metal.gdshader", {
		"noise_tex": Textures.noise(),
		"base_color": Color(0.055, 0.055, 0.06),
		"metallic": 0.9,
		"roughness": 0.52,
	})
	var brass_mat := shader_material("res://src/view/shaders/metal.gdshader", {
		"noise_tex": Textures.noise(),
		"base_color": Color(0.42, 0.30, 0.12),
		"metallic": 0.72,
		"roughness": 0.36,
		"wear": 0.18,
	})
	var plaque_face_mat := shader_material("res://src/view/shaders/metal.gdshader", {
		"noise_tex": Textures.noise(),
		"base_color": Color(0.11, 0.085, 0.055),
		"metallic": 0.5,
		"roughness": 0.58,
		"wear": 0.12,
	})
	_mesh_node(iron, iron_mat, false)
	_mesh_node(brass, brass_mat, false)
	_mesh_node(plaque_face, plaque_face_mat, false)

	# dark backing with the guide grid, and the quatrefoil in the arch that
	# carries the glazier's colour
	var back_kit := MeshKit.new()
	var bw := 1.1
	var bh := well_h + Layout.ARCH_RISE + 0.1
	back_kit.quad(Vector3(0, 0, 0), Vector3(bw * 2.0, 0, 0), Vector3(bw * 2.0, bh, 0), Vector3(0, bh, 0), Vector3(0, 0, 1))
	var back_mesh := back_kit.commit()
	var back_mat := shader_material("res://src/view/shaders/backdrop.gdshader", {
		"cell_size": Layout.CELL,
		"well_height": well_h + 0.1,
	})
	var foil_kit := MeshKit.new()
	foil_kit.quatrefoil(Vector3.ZERO, Layout.FOIL_R)
	var foil := foil_kit.commit()
	for i in 4:
		var cx := Layout.window_x(i)
		var back := MeshInstance3D.new()
		back.mesh = back_mesh
		back.material_override = back_mat
		back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		back.position = Vector3(cx - bw, Layout.SILL - 0.1, Layout.BACK_Z)
		add_child(back)
		var mark := MeshInstance3D.new()
		mark.mesh = foil
		var c := Palette.seat_color(i)
		var foil_mat := shader_material("res://src/view/shaders/glass.gdshader", {
			"glass_colors": Palette.glass_vector3(),
			"noise_tex": Textures.noise(),
			"cell_size": Layout.FOIL_R * 2.0,
			"tint_override": Color(c.r, c.g, c.b, 1.0),
			"foil_shape": true,
			"use_jitter": false,
			"came_width": 0.09,
			"backlight": 1.4,
		})
		mark.material_override = foil_mat
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.position = Vector3(cx, Layout.SPRING + Layout.FOIL_Y, Layout.GLASS_Z)
		add_child(mark)
		_foil_materials.append(foil_mat)
		_foil_states.append({"alive": true, "danger": 0.0, "winner": false})


func _build_candles() -> void:
	var iron := MeshKit.new()
	var wax := MeshKit.new()
	var flame_mat := shader_material("res://src/view/shaders/flame.gdshader")
	var wax_mat := StandardMaterial3D.new()
	wax_mat.albedo_color = Color(0.86, 0.80, 0.66)
	wax_mat.roughness = 0.6
	wax_mat.subsurf_scatter_enabled = true
	wax_mat.subsurf_scatter_strength = 0.6
	for i in 5:
		var x := Layout.window_x(0) - Layout.PITCH * 0.5 + i * Layout.PITCH
		var z := 1.5
		iron.cylinder(Vector3(x, 0, z), 0.17, 0.035, 20)
		iron.cylinder(Vector3(x, 0.035, z), 0.028, 1.2, 10, false)
		iron.cylinder(Vector3(x, 1.235, z), 0.1, 0.025, 16)
		wax.cylinder(Vector3(x, 1.26, z), 0.036, 0.24, 12)
		var flame := MeshInstance3D.new()
		flame.mesh = _quad
		var mat: ShaderMaterial = flame_mat.duplicate()
		mat.set_shader_parameter("phase", float(i) * 1.7)
		flame.material_override = mat
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.transform = Transform3D(Basis().scaled(Vector3(0.1, 0.24, 1.0)), Vector3(x, 1.5, z))
		flame.visible = candles_enabled
		add_child(flame)
		_candle_flames.append(flame)
		_candle_flame_base.append(flame.transform)
		var light := OmniLight3D.new()
		light.position = Vector3(x, 1.64, z)
		light.light_color = Color(1.0, 0.68, 0.4)
		light.light_energy = 0.95
		light.omni_range = 7.5
		light.omni_attenuation = 1.3
		light.shadow_enabled = false
		light.shadow_blur = 2.5
		light.light_size = 0.05
		light.light_volumetric_fog_energy = 0.6
		add_child(light)
		_candle_lights.append(light)
		_candle_energy.append(light.light_energy)
	var iron_mat := shader_material("res://src/view/shaders/metal.gdshader", {
		"noise_tex": Textures.noise(),
		"base_color": Color(0.05, 0.05, 0.055),
		"metallic": 0.9,
		"roughness": 0.55,
	})
	_mesh_node(iron, iron_mat)
	_mesh_node(wax, wax_mat)
