class_name Knife
extends RefCounted
## A fighting knife, made here: a drop point of dark steel ground bright at its edge, a guard, a
## ribbed handle and its butt cap. Its handle goes along +x, its edge looks to +y, its middle at 0.

static var _m: Mesh

static func model() -> Node3D:
	var n := Node3D.new()
	var mi := MeshInstance3D.new()
	if _m == null:
		_m = _make()
	mi.mesh = _m
	n.add_child(mi)
	return n

static func _steel(c: Color, rough: float, metal := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func _make() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	# the blade: [x along it, its back's height, where the grind begins, its edge's height]
	var B := [[0.062, -0.013, 0.002, 0.0135], [0.075, -0.013, 0.002, 0.015], [0.12, -0.0135, 0.001, 0.0155], [0.165, -0.0125, 0.0, 0.0145], [0.195, -0.0085, -0.0005, 0.0115], [0.215, -0.004, -0.001, 0.0065], [0.228, 0.0, 0.0, 0.0005]]
	var flat := SurfaceTool.new()
	flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var T := 0.0024
	for i in B.size() - 1:
		var a: Array = B[i]
		var b: Array = B[i + 1]
		var ka := T * (1.0 - 0.9 * i / float(B.size() - 1))
		var kb := T * (1.0 - 0.9 * (i + 1) / float(B.size() - 1))
		for s: float in [-1.0, 1.0]:
			_quad(flat, Vector3(a[0], a[1], s * ka), Vector3(b[0], b[1], s * kb), Vector3(b[0], b[2], s * kb), Vector3(a[0], a[2], s * ka), s < 0.0)
			_quad(edge, Vector3(a[0], a[2], s * ka), Vector3(b[0], b[2], s * kb), Vector3(b[0], b[3], 0), Vector3(a[0], a[3], 0), s < 0.0)
		_quad(flat, Vector3(a[0], a[1], -ka), Vector3(b[0], b[1], -kb), Vector3(b[0], b[1], kb), Vector3(a[0], a[1], ka), false)
	flat.generate_normals()
	edge.generate_normals()
	flat.commit(mesh)
	mesh.surface_set_material(0, _steel(Color(0.11, 0.115, 0.12), 0.42))
	edge.commit(mesh)
	mesh.surface_set_material(1, _steel(Color(0.62, 0.63, 0.65), 0.24))
	# the handle: eight sided, waisted, with its ribs
	var h := SurfaceTool.new()
	h.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in 25:
		var u := i / 24.0
		var x := lerpf(-0.062, 0.052, u)
		var r := 0.0112 + 0.0016 * cos(u * TAU) + (0.0009 if i % 2 else 0.0) + (0.003 if i == 0 else 0.0)
		var ring := PackedVector3Array()
		for k in 12:
			var t := k / 12.0 * TAU
			ring.append(Vector3(x, sin(t) * r * 1.28, cos(t) * r * 0.82))
		rings.append(ring)
	for i in 24:
		for k in 12:
			var k2 := (k + 1) % 12
			_quad(h, rings[i][k], rings[i + 1][k], rings[i + 1][k2], rings[i][k2], true)
	for k in range(1, 11):
		for p: Vector3 in [rings[0][0], rings[0][k + 1], rings[0][k]]:
			h.add_vertex(p)
	h.generate_normals()
	h.commit(mesh)
	mesh.surface_set_material(2, _steel(Color(0.035, 0.036, 0.034), 0.72, 0.0))
	var g := BoxMesh.new()
	g.size = Vector3(0.009, 0.05, 0.02)
	var gs := SurfaceTool.new()
	gs.append_from(g, 0, Transform3D(Basis.IDENTITY, Vector3(0.0565, 0.002, 0)))
	g.size = Vector3(0.012, 0.03, 0.02)
	gs.append_from(g, 0, Transform3D(Basis.IDENTITY, Vector3(-0.066, 0, 0)))
	gs.commit(mesh)
	mesh.surface_set_material(3, _steel(Color(0.09, 0.092, 0.095), 0.5))
	return mesh

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip: bool) -> void:
	for p: Vector3 in ([a, b, c, a, c, d] if not flip else [a, c, b, a, d, c]):
		st.add_vertex(p)
