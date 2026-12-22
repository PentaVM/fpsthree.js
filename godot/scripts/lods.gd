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
