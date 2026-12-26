extends SceneTree
## The yard's great meshes cut once more, so that what stands about the eye is little: a mesh that the eye is within has
## no distance, and the engine draws all the triangles it has, the far ones too, a dozen for each point of the picture they
## fill. A phone's card spent on those, before any point was painted, more than on the points themselves, and that
## does not go down with the size of the picture. What hangs together stays together; each piece has levels of detail of its own.
##   godot --headless --path godot -s tools/finer.gd -- res://world/world.scn [metres] [least triangles]
const Shade := preload("res://tools/shade.gd")

func _initialize() -> void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true) # (else its pictures are not written again)
	var a := OS.get_cmdline_user_args()
	var at := a[0]
	var cell := float(a[1]) if a.size() > 1 else 10.0
	var least := int(a[2]) if a.size() > 2 else 700
	var w: Node3D = (load(at) as PackedScene).instantiate()
	var n0 := 0
	var n1 := 0
	for c in w.get_children():
		var mi := c as MeshInstance3D
		if mi == null or not mi.mesh is ArrayMesh or mi.has_meta("shade") or mi.layers == 2 or mi.mesh.get_surface_count() != 1 or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var s := mi.mesh.surface_get_arrays(0)
		var n: int = (s[Mesh.ARRAY_INDEX].size() if s[Mesh.ARRAY_INDEX] != null else s[Mesh.ARRAY_VERTEX].size()) / 3
		var box := mi.transform * mi.mesh.get_aabb()
		if n < least or box.size[box.size.max_axis_index()] < cell * 1.3:
			continue
		var parts := pieces(s, mi.transform, cell, least)
		if parts.size() < 2:
			continue
		n0 += 1
		n1 += parts.size()
		var fmt: int = (mi.mesh as ArrayMesh).surface_get_format(0)
		for p: Dictionary in parts:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			for k in Mesh.ARRAY_MAX:
				if s[k] == null or k == Mesh.ARRAY_INDEX:
					continue
				var one: int = s[k].size() / s[Mesh.ARRAY_VERTEX].size()
				var to: Variant = s[k].duplicate()
				to.resize(p.old.size() * one)
				for i in p.old.size():
					for j in one:
						to[i * one + j] = s[k][p.old[i] * one + j]
				arr[k] = to
			arr[Mesh.ARRAY_INDEX] = p.ix
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			if mi.mesh.surface_get_material(0):
				m.surface_set_material(0, mi.mesh.surface_get_material(0))
			var o := mi.duplicate() as MeshInstance3D
			o.mesh = Lods.of(m)
			w.add_child(o)
			o.owner = w
		w.remove_child(mi)
		mi.free()
	print("finer: %d meshes in %d" % [n0, n1])
	var ps := PackedScene.new()
	ps.pack(w)
	var to := at.replace(".scn", "_finer.scn")
	print("saved ", ResourceSaver.save(ps, to, ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(to).size(), " bytes")
	quit()

## What hangs together, by where its middle is; the few that a cell has go with the nearest that has enough.
static func pieces(a: Array, t: Transform3D, cell: float, least: int) -> Array:
	var v: PackedVector3Array = t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var up := PackedInt32Array(range(v.size()))
	var at := {}
	for i in v.size():
		var p := v[i].snapped(Vector3.ONE * 0.002)
		if at.has(p):
			up[i] = at[p]
		else:
			at[p] = i
	for i in range(0, ix.size(), 3):
		var r := _root(up, ix[i])
		for j in [1, 2]:
			var q := _root(up, ix[i + j])
			if q != r:
				up[q] = r
	var box := {}
	var many := {}
	for i in ix:
		var r := _root(up, i)
		box[r] = box[r].expand(v[i]) if box.has(r) else AABB(v[i], Vector3.ZERO)
		many[r] = many.get(r, 0) + 1
	var where := {} # what hangs together -> its cell
	var in_cell := {}
	for r: int in box:
		var b: AABB = box[r]
		var big := b.size[b.size.max_axis_index()]
		var k := Vector4i(floori(b.get_center().x / cell), floori(b.get_center().y / cell), floori(b.get_center().z / cell), 0)
		if big > cell * 1.6: # (long things by themselves, with those near them: they do not make the small ones' boxes long)
			var c2 := cell * 3.0
			k = Vector4i(floori(b.get_center().x / c2), floori(b.get_center().y / c2), floori(b.get_center().z / c2), 1)
		where[r] = k
		in_cell[k] = in_cell.get(k, 0) + many[r] / 3
	var goes := {}
	for k: Vector4i in in_cell:
		goes[k] = k
		if in_cell[k] < least / 2:
			var best := INF
			for q: Vector4i in in_cell:
				if q != k and q.w == k.w and in_cell[q] >= least / 2 and Vector4(q - k).length() < best:
					best = Vector4(q - k).length()
					goes[k] = q
			if best > 1.8:
				goes[k] = k
	var out := {}
	for i in range(0, ix.size(), 3):
		var k: Vector4i = goes[where[_root(up, ix[i])]]
		if not out.has(k):
			out[k] = {"old": PackedInt32Array(), "ix": PackedInt32Array(), "new": {}}
		var o: Dictionary = out[k]
		for j in 3:
			var q := ix[i + j]
			if not o.new.has(q):
				o.new[q] = o.old.size()
				o.old.append(q)
			o.ix.append(o.new[q])
	return out.values()

static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i
