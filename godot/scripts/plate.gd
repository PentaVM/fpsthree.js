class_name Plate
extends RefCounted
## A ceramic plate for the vest, made here: 25 by 30 cm, its upper corners cut, bent to the chest, in a
## cloth cover with its label. It stands on y, its outer face to +z, its middle at 0.

const W := 0.125
const H := 0.15
const T := 0.011
static var _m: Mesh

static func model() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	if _m == null:
		_m = _make()
	mi.mesh = _m
	n.add_child(mi)
	return n

static func _paint(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

# (half its width at a height)
static func _half(y: float) -> float:
	return W if y < H * 0.35 else lerpf(W, W * 0.6, (y - H * 0.35) / (H * 0.65))

static func _bend(x: float, y: float) -> float:
	return -1.15 * x * x - 0.25 * y * y

static func _make() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 10
	var ny := 12
	var at := func(i: int, j: int, s: float) -> Vector3:
		var y := lerpf(-H, H, j / float(ny))
		var x := lerpf(-1.0, 1.0, i / float(nx)) * _half(y)
		var rim := maxf(absf(i / float(nx) * 2.0 - 1.0), absf(j / float(ny) * 2.0 - 1.0))
		return Vector3(x, y, _bend(x, y) + s * T * (1.0 if rim < 0.99 else 0.55))
	for s: float in [1.0, -1.0]:
		for i in nx:
			for j in ny:
				Knife._quad(st, at.call(i, j, s), at.call(i + 1, j, s), at.call(i + 1, j + 1, s), at.call(i, j + 1, s), s > 0.0)
	for i in nx:
		Knife._quad(st, at.call(i, 0, -1.0), at.call(i + 1, 0, -1.0), at.call(i + 1, 0, 1.0), at.call(i, 0, 1.0), true)
		Knife._quad(st, at.call(i, ny, -1.0), at.call(i + 1, ny, -1.0), at.call(i + 1, ny, 1.0), at.call(i, ny, 1.0), false)
	for j in ny:
		Knife._quad(st, at.call(0, j, -1.0), at.call(0, j + 1, -1.0), at.call(0, j + 1, 1.0), at.call(0, j, 1.0), false)
		Knife._quad(st, at.call(nx, j, -1.0), at.call(nx, j + 1, -1.0), at.call(nx, j + 1, 1.0), at.call(nx, j, 1.0), true)
	st.index()
	st.generate_normals()
	st.commit(mesh)
	mesh.surface_set_material(0, _paint(Color(0.16, 0.155, 0.115), 0.92))
	# its label, and the tape round its foot
	for q: Array in [[Rect2(-0.05, 0.0, 0.1, 0.05), Color(0.62, 0.61, 0.56)], [Rect2(-0.044, 0.034, 0.05, 0.007), Color(0.08, 0.08, 0.08)], [Rect2(-0.044, 0.02, 0.08, 0.004), Color(0.15, 0.15, 0.15)], [Rect2(-0.044, 0.011, 0.066, 0.004), Color(0.15, 0.15, 0.15)], [Rect2(-0.122, -0.128, 0.244, 0.016), Color(0.045, 0.045, 0.04)]]:
		var r: Rect2 = q[0]
		var up := 0.0006 if q[1].r > 0.5 or r.size.x > 0.2 else 0.0011
		for face: float in [1.0, -1.0]: # (its maker's words on both)
			var l := SurfaceTool.new()
			l.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 8:
				var x0 := r.position.x + r.size.x * i / 8.0
				var x1 := r.position.x + r.size.x * (i + 1) / 8.0
				var p := func(x: float, y: float) -> Vector3: return Vector3(x * face, y, _bend(x, y) + (T + up) * face)
				Knife._quad(l, p.call(x0, r.position.y), p.call(x1, r.position.y), p.call(x1, r.end.y), p.call(x0, r.end.y), true)
			l.generate_normals()
			l.commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, _paint(q[1], 0.8))
	return mesh
