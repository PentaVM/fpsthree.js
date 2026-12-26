class_name Meld
## Small pieces that move as one, drawn as one: the boards of a crate, the bars of a door. Every
## triangle stays and so does each piece's own paint (it is laid in the piece's own space, kept in
## CUSTOM0 and CUSTOM1), but a cone is three draws instead of six, a crate three instead of forty,
## and what throws its shadow is one plain shape. For each lamp, and again in the wet ground.

const SHADES := preload("res://assets/shades.res") # tools/bake_shade.gd
static var _made := {} # [the mesh, its materials, its shade], by what it is of
static var _shade_mat := [null, null]

## What a thing that only throws a shadow is made of (thin: sheets, seen from both sides).
static func shade_material(thin := false) -> StandardMaterial3D:
	var m: StandardMaterial3D = _shade_mat[int(thin)]
	if m == null:
		m = StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if thin else BaseMaterial3D.CULL_BACK
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade_mat[int(thin)] = m
	return m

static func shade(m: Mesh, thin := false) -> MeshInstance3D:
	var s := MeshInstance3D.new()
	s.mesh = m
	s.material_override = shade_material(thin)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	s.set_meta("shade", true)
	return s

## The meshes right under root made one. key: what it is, where several are the same.
static func body(root: Node3D, key := "") -> void:
	var parts: Array[MeshInstance3D] = []
	for c in root.get_children():
		if c is MeshInstance3D and c.material_override is ShaderMaterial and not c.has_meta("shade"):
			parts.append(c)
	if parts.is_empty():
		return
	var made: Array = _made.get(key, []) if key else []
	if made.is_empty():
		made = _build(parts)
		made[0] = Lods.of(made[0])
		if key:
			_made[key] = made
	for p in parts:
		root.remove_child(p)
		p.free()
	var mi := MeshInstance3D.new()
	mi.mesh = made[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	root.add_child(shade(made[1]))

## A thing whose pieces never move, one mesh for each material it has (key: what it is, for the next one).
static func fuse(root: Node3D, key: String) -> void:
	var by := {}
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.has_meta("shade") or m.skin:
			continue
		var x := Transform3D.IDENTITY
		var k: Node = m
		while k != root:
			x = (k as Node3D).transform * x
			k = k.get_parent()
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s)
			if not by.has(mat):
				by[mat] = []
			by[mat].append([m.mesh, s, x])
		m.get_parent().remove_child(m)
		m.queue_free()
	if not _made.has(key):
		var out := ArrayMesh.new()
		for mat: Material in by:
			var st := SurfaceTool.new()
			for q: Array in by[mat]:
				st.append_from(q[0], q[1], q[2])
			st.set_material(mat)
			st.commit(out)
		_made[key] = Lods.of(out)
	var mi := MeshInstance3D.new()
	mi.mesh = _made[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func _build(parts: Array[MeshInstance3D]) -> Array:
	var by := {} # material -> its pieces
	for p in parts:
		var k := _same(by.keys(), p.material_override)
		if not by.has(k):
			by[k] = []
		by[k].append(p)
	var out := ArrayMesh.new()
	var dark := PackedVector3Array()
	var fmt := (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	for mat: ShaderMaterial in by:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var own := PackedFloat32Array()
		var own_n := PackedFloat32Array()
		var ix := PackedInt32Array()
		for p: MeshInstance3D in by[mat]:
			var t := p.transform
			for s in p.mesh.get_surface_count():
				var a := p.mesh.surface_get_arrays(s)
				var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var at := v.size()
				v.append_array(t * pv)
				for i in pv.size():
					n.append((t.basis * pn[i]).normalized())
					own.append_array([pv[i].x, pv[i].y, pv[i].z])
					own_n.append_array([pn[i].x, pn[i].y, pn[i].z])
				if a[Mesh.ARRAY_TEX_UV] != null:
					uv.append_array(a[Mesh.ARRAY_TEX_UV])
				uv.resize(v.size())
				if a[Mesh.ARRAY_INDEX] != null:
					for i: int in a[Mesh.ARRAY_INDEX]:
						ix.append(at + i)
				else:
					for i in pv.size():
						ix.append(at + i)
			var thin: Mesh = p.mesh.get_meta("thin", p.mesh)
			for s in thin.get_surface_count():
				var a := thin.surface_get_arrays(s)
				var pv: PackedVector3Array = t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				if a[Mesh.ARRAY_INDEX] != null:
					for i: int in a[Mesh.ARRAY_INDEX]:
						dark.append(pv[i])
				else:
					dark.append_array(pv)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_CUSTOM0] = own
		arr[Mesh.ARRAY_CUSTOM1] = own_n
		arr[Mesh.ARRAY_INDEX] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt)
		var m := mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("melded", true)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return [out, plain(dark)]

## A mesh of nothing but where it is, every spot once.
static func plain(tris: PackedVector3Array) -> ArrayMesh:
	var at := {}
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in range(0, tris.size() - 2, 3):
		var q := [0, 0, 0]
		for j in 3:
			var p := tris[i + j].snapped(Vector3.ONE * 0.0005)
			if not at.has(p):
				at[p] = v.size()
				v.append(p)
			q[j] = at[p]
		if q[0] != q[1] and q[1] != q[2] and q[0] != q[2]:
			ix.append_array(PackedInt32Array(q))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	if ix.size() > 0: # (what is only there to hide has none)
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## (paint made twice with the same numbers is one paint)
static func _same(have: Array, m: ShaderMaterial) -> ShaderMaterial:
	for h: ShaderMaterial in have:
		if h == m:
			return h
		if h.shader != m.shader:
			continue
		var eq := true
		for u in m.shader.get_shader_uniform_list():
			if h.get_shader_parameter(u.name) != m.get_shader_parameter(u.name):
				eq = false
				break
		if eq:
			return h
	return m
