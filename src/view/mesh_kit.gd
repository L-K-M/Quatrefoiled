extends RefCounted
## Small builder for procedural meshes: quads, boxes, cylinders and extruded
## polygons, collected into one surface.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var idx := PackedInt32Array()


## Adds a quad whose corners are given in any consistent order around its
## edge; the winding is chosen so that the face points along `outward`.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	var base := verts.size()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	verts.append(d)
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		n = (c - a).cross(d - a)
	n = n.normalized()
	if n.dot(outward) < 0.0:
		n = -n
		# the given order is clockwise seen from outside: keep it
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 3)
	else:
		# counter-clockwise seen from outside: reverse it
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 1)
		idx.append(base)
		idx.append(base + 3)
		idx.append(base + 2)
	for i in 4:
		norms.append(n)
	uvs.append(Vector2(0, 0))
	uvs.append(Vector2(1, 0))
	uvs.append(Vector2(1, 1))
	uvs.append(Vector2(0, 1))


func tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var base := verts.size()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	var n := (b - a).cross(c - a).normalized()
	if n.dot(outward) < 0.0:
		n = -n
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)
	else:
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 1)
	for i in 3:
		norms.append(n)
	uvs.append(Vector2(0, 0))
	uvs.append(Vector2(1, 0))
	uvs.append(Vector2(0.5, 1))


## Axis-aligned box from its minimum corner and its size.
func box(corner: Vector3, size: Vector3) -> void:
	var p0 := corner
	var p1 := corner + size
	quad(Vector3(p0.x, p0.y, p1.z), Vector3(p1.x, p0.y, p1.z), Vector3(p1.x, p1.y, p1.z), Vector3(p0.x, p1.y, p1.z), Vector3(0, 0, 1))
	quad(Vector3(p1.x, p0.y, p0.z), Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p1.y, p0.z), Vector3(p1.x, p1.y, p0.z), Vector3(0, 0, -1))
	quad(Vector3(p1.x, p0.y, p1.z), Vector3(p1.x, p0.y, p0.z), Vector3(p1.x, p1.y, p0.z), Vector3(p1.x, p1.y, p1.z), Vector3(1, 0, 0))
	quad(Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p0.y, p1.z), Vector3(p0.x, p1.y, p1.z), Vector3(p0.x, p1.y, p0.z), Vector3(-1, 0, 0))
	quad(Vector3(p0.x, p1.y, p1.z), Vector3(p1.x, p1.y, p1.z), Vector3(p1.x, p1.y, p0.z), Vector3(p0.x, p1.y, p0.z), Vector3(0, 1, 0))
	quad(Vector3(p0.x, p0.y, p0.z), Vector3(p1.x, p0.y, p0.z), Vector3(p1.x, p0.y, p1.z), Vector3(p0.x, p0.y, p1.z), Vector3(0, -1, 0))


## Upright cylinder standing on `base`.
func cylinder(base: Vector3, radius: float, height: float, sides: int = 16, cap_top: bool = true) -> void:
	var top := base + Vector3(0, height, 0)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var mid := (d0 + d1).normalized()
		var b0 := base + d0 * radius
		var b1 := base + d1 * radius
		var t0 := top + d0 * radius
		var t1 := top + d1 * radius
		var start := verts.size()
		verts.append(b0)
		verts.append(b1)
		verts.append(t1)
		verts.append(t0)
		for k in 4:
			norms.append(mid)
		uvs.append(Vector2(float(i) / sides, 0))
		uvs.append(Vector2(float(i + 1) / sides, 0))
		uvs.append(Vector2(float(i + 1) / sides, 1))
		uvs.append(Vector2(float(i) / sides, 1))
		idx.append(start)
		idx.append(start + 2)
		idx.append(start + 1)
		idx.append(start)
		idx.append(start + 3)
		idx.append(start + 2)
		if cap_top:
			tri(top, t0, t1, Vector3(0, 1, 0))


## Flat disc in the XY plane facing +Z, with UVs that span its bounding square.
func disc(centre: Vector3, radius: float, sides: int = 32) -> void:
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var p0 := Vector3(cos(a0), sin(a0), 0.0) * radius
		var p1 := Vector3(cos(a1), sin(a1), 0.0) * radius
		var base := verts.size()
		verts.append(centre)
		verts.append(centre + p0)
		verts.append(centre + p1)
		for v: Vector3 in [centre, centre + p0, centre + p1]:
			norms.append(Vector3(0, 0, 1))
			uvs.append(Vector2(v.x / (2.0 * radius) + 0.5, v.y / (2.0 * radius) + 0.5))
		# counter-clockwise seen from +Z, so reverse for a front face
		idx.append(base)
		idx.append(base + 2)
		idx.append(base + 1)


## Flat quatrefoil in the XY plane facing +Z: a semicircle drawn outwards
## on each side of a square, the way a window's tracery is cut. UVs span its
## bounding square, as for a disc.
func quatrefoil(centre: Vector3, radius: float, segments: int = 14) -> void:
	var lobe := radius * 0.5
	for k in 4:
		var dir := Vector3(cos(PI * 0.5 * k), sin(PI * 0.5 * k), 0.0)
		var c := centre + dir * lobe
		for i in segments:
			var a0 := PI * 0.5 * k - PI * 0.5 + PI * float(i) / segments
			var a1 := PI * 0.5 * k - PI * 0.5 + PI * float(i + 1) / segments
			var p0 := c + Vector3(cos(a0), sin(a0), 0.0) * lobe
			var p1 := c + Vector3(cos(a1), sin(a1), 0.0) * lobe
			var base := verts.size()
			verts.append(centre)
			verts.append(p0)
			verts.append(p1)
			for v: Vector3 in [centre, p0, p1]:
				norms.append(Vector3(0, 0, 1))
				uvs.append(Vector2((v.x - centre.x) / (2.0 * radius) + 0.5, (v.y - centre.y) / (2.0 * radius) + 0.5))
			idx.append(base)
			idx.append(base + 2)
			idx.append(base + 1)


## Extrudes a simple polygon (in the XY plane, either orientation) from z0
## to z1, with both faces and the side walls.
func extrude(points: PackedVector2Array, z0: float, z1: float) -> void:
	var n := points.size()
	var tris := Geometry2D.triangulate_polygon(points)
	for t in range(0, tris.size(), 3):
		var a := Vector3(points[tris[t]].x, points[tris[t]].y, z1)
		var b := Vector3(points[tris[t + 1]].x, points[tris[t + 1]].y, z1)
		var c := Vector3(points[tris[t + 2]].x, points[tris[t + 2]].y, z1)
		tri(a, b, c, Vector3(0, 0, 1))
		tri(Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(c.x, c.y, z0), Vector3(0, 0, -1))
	# the signed area tells which way the polygon runs
	var area := 0.0
	for i in n:
		var a := points[i]
		var b := points[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	var ccw := area > 0.0
	for i in n:
		var p0 := points[i]
		var p1 := points[(i + 1) % n]
		var edge := p1 - p0
		var outward2 := Vector2(edge.y, -edge.x) if ccw else Vector2(-edge.y, edge.x)
		var outward := Vector3(outward2.x, outward2.y, 0).normalized()
		quad(Vector3(p0.x, p0.y, z1), Vector3(p1.x, p1.y, z1), Vector3(p1.x, p1.y, z0), Vector3(p0.x, p0.y, z0), outward)


func is_empty() -> bool:
	return verts.is_empty()


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A single quad in the XY plane from (0,0) to (1,1), facing +Z.
static func unit_quad() -> ArrayMesh:
	var kit: RefCounted = new()
	kit.quad(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return kit.commit()
