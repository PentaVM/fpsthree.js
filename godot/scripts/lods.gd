class_name Lods
## Levels of detail by the engine's own measure: every mesh keeps all its triangles, and a lighter
## order of the same vertices for when what they add is less than half a pixel wide (project.godot
## has that threshold). From where a triangle can be seen, it is there.

static var _made := {}

static func of(m: Mesh) -> Mesh:
	if not m is ArrayMesh or m.get_surface_count() == 0:
		return m
	if _made.has(m):
		return _made[m]
	var n := 0
	for i in m.get_surface_count():
		if m.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return m
		n += m.surface_get_array_index_len(i) / 3
	var out := m
	if n >= 60:
		var im := ImporterMesh.from_mesh(m)
		im.generate_lods(25.0, 0.0, [])
		out = im.get_mesh()
		out.resource_name = m.resource_name
	_made[m] = out
	return out

static var _light := {}

## The same with one of its lighter orders in the place of the whole one, and the lighter ones after it. (A thing the eye's
## own plane goes through, as one's own body does, is at no distance from it for the engine, that always draws all of it.)
static func from(m: Mesh, level: int) -> Mesh:
	if not m is ArrayMesh:
		return m
	if _light.has(m):
		return _light[m]
	var o := ArrayMesh.new()
	for s in m.get_surface_count():
		var d := RenderingServer.mesh_get_surface(m.get_rid(), s)
		var lods: Array = d.get("lods", [])
		var a := m.surface_get_arrays(s)
		var few := {}
		var big: bool = a[Mesh.ARRAY_VERTEX].size() > 65536
		for i in range(level - 1, lods.size()):
			var raw: PackedByteArray = lods[i]["index_data"]
			var ix := PackedInt32Array()
			if big:
				ix = raw.to_int32_array()
			else:
				ix.resize(raw.size() / 2)
				for k in ix.size():
					ix[k] = raw.decode_u16(k * 2)
			if i == level - 1:
				a[Mesh.ARRAY_INDEX] = ix
			else:
				few[float(lods[i]["edge_length"])] = ix
		o.add_surface_from_arrays(m.surface_get_primitive_type(s), a, [], few, m.surface_get_format(s) & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS))
		o.surface_set_material(s, m.surface_get_material(s))
	o.resource_name = m.resource_name
	_light[m] = o
	return o

static func under(n: Node) -> int:
	var c := 0
	for g in n.find_children("*", "MeshInstance3D", true, false):
		if g.mesh and g.skin == null and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			var over := []
			for i in g.get_surface_override_material_count():
				over.append(g.get_surface_override_material(i))
			g.mesh = of(g.mesh)
			for i in over.size():
				if over[i]:
					g.set_surface_override_material(i, over[i])
			c += 1
	return c
