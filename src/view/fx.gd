extends Node3D
## Shards of glass in flight: rows that shatter, volleys on their way to a
## rival's tray, cullet that is turned aside, and a whole window going down.
## Every shard is one instance; its flight is computed in the shader from
## the time, so nothing is simulated per frame here.

const MAX_SHARDS := 1200

var _mesh: MultiMesh
var _material: ShaderMaterial
var _next := 0
var _time := 0.0
var paused := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 31337
	var kit: RefCounted = preload("res://src/view/mesh_kit.gd").new()
	kit.tri(Vector3(-0.5, -0.3, 0.0), Vector3(0.5, -0.2, 0.0), Vector3(0.0, 0.5, 0.0), Vector3(0, 0, 1))
	_material = ShaderMaterial.new()
	_material.shader = load("res://src/view/shaders/shard.gdshader")
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_custom_data = true
	_mesh.use_colors = true
	_mesh.mesh = kit.commit()
	_mesh.instance_count = MAX_SHARDS
	_mesh.custom_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 40, 60))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _mesh
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	for i in MAX_SHARDS:
		_mesh.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -100, 0)))
		_mesh.set_instance_color(i, Color(0, 0, 0))
		_mesh.set_instance_custom_data(i, Color(0, 0, 0, 0))


func _process(delta: float) -> void:
	if paused:
		return
	_time += delta
	_material.set_shader_parameter("time", _time)


## One shard from start to end along an arc through control.
func spawn(start: Vector3, end: Vector3, control: Vector3, color: Color, size: float, duration: float, delay: float = 0.0, shrink: float = 1.0, glow: float = 0.0) -> void:
	var basis := Basis(end - start, control - start, Vector3(_time + delay, duration, size))
	_mesh.set_instance_transform(_next, Transform3D(basis, start))
	_mesh.set_instance_color(_next, color)
	_mesh.set_instance_custom_data(_next, Color(_rng.randf(), _rng.randf(), shrink, glow))
	_next = (_next + 1) % MAX_SHARDS


## A row of glass bursting apart.
func burst(centre: Vector3, width: float, color: Color, count: int, reach: float = 0.9) -> void:
	for i in count:
		var start := centre + Vector3(_rng.randf_range(-width * 0.5, width * 0.5), _rng.randf_range(-0.08, 0.08), 0.05)
		var end := start + Vector3(_rng.randf_range(-reach, reach), _rng.randf_range(-reach * 0.4, reach), _rng.randf_range(0.2, reach))
		var control := start + Vector3(0.0, _rng.randf_range(0.1, reach), _rng.randf_range(0.1, 0.5))
		spawn(start, end, control, color, _rng.randf_range(0.05, 0.11), _rng.randf_range(0.3, 0.55), _rng.randf_range(0.0, 0.08), 1.0, 0.6)


## Shards flying from a row that has just shattered to a rival's tray.
func volley(from: Vector3, width: float, to: Vector3, color: Color, rows: int) -> void:
	var count := mini(rows * 5, 40)
	for i in count:
		var start := from + Vector3(_rng.randf_range(-width * 0.5, width * 0.5), _rng.randf_range(-0.08, 0.08), 0.08)
		var end := to + Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.06, 0.06), 0.03)
		var control := start.lerp(end, 0.5) + Vector3(0.0, _rng.randf_range(0.6, 1.4), _rng.randf_range(0.8, 1.8))
		spawn(start, end, control, color, _rng.randf_range(0.06, 0.12), _rng.randf_range(0.55, 0.85), _rng.randf_range(0.0, 0.3), 0.0, 1.0)


## Cullet turned aside: shards scatter from the tray.
func deflect(at: Vector3, color: Color, rows: int) -> void:
	for i in mini(rows * 4, 30):
		var start := at + Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf_range(-0.2, 0.2), 0.05)
		var end := start + Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.3, 0.9), _rng.randf_range(0.3, 1.2))
		spawn(start, end, start + Vector3(0.0, 0.3, 0.4), color, _rng.randf_range(0.05, 0.1), _rng.randf_range(0.35, 0.6), _rng.randf_range(0.0, 0.1), 1.0, 0.8)


## A whole window going down.
func shatter_window(origin: Vector3, cell: float, columns: int, rows: int, colors: Array) -> void:
	for i in 170:
		var c := Vector3i(_rng.randi_range(0, columns - 1), _rng.randi_range(0, rows - 1), 0)
		var start := origin + Vector3((c.x + 0.5) * cell, (c.y + 0.5) * cell, 0.05)
		var end := start + Vector3(_rng.randf_range(-2.2, 2.2), _rng.randf_range(-2.5, 1.5), _rng.randf_range(0.5, 4.5))
		var control := start + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.4, 1.6), _rng.randf_range(0.3, 1.2))
		var color: Color = colors[c.y * columns + c.x]
		spawn(start, end, control, color, _rng.randf_range(0.07, 0.2), _rng.randf_range(0.8, 1.6), _rng.randf_range(0.0, 0.25), 1.0, 0.9)
