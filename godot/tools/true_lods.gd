extends SceneTree
## Lighter orders for a scene's meshes in the place of the engine's (tools/lods/lods.cpp): its own stop at half where a thing
## is many small ones side by side, and things of thousands of triangles were drawn whole at fifty metres, where they fill a
## few hundred points. No point of these is further from the whole than each says, and each is taken from where that is
## less than six tenths of a point wide. (What has a picture on it keeps the engine's, that look after
## the picture's place.) The whole one stays as it is, to the last triangle; only the corners that are the same are made one,
## and put in the order that has the card work out the fewest twice.
##   (needs a graphics driver) godot --path godot -s tools/true_lods.gd -- <lods> <a folder to work in> <scene> [<scene>...]
const SHARE := 0.6

func _initialize() -> void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var a := OS.get_cmdline_user_args()
	for at in a.slice(2):
		var w := (load(at) as PackedScene).instantiate()
		var meshes: Array[ArrayMesh] = []
		var pictured := {}
		var left := {} # (leaves, wire and glass, that are what their picture cuts out; and what stands in herds)
		for g in w.find_children("*", "GeometryInstance3D", true, false):
			var m: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
			var on: Material = g.material_override
			for s in (m.get_surface_count() if m is ArrayMesh else 0):
				var x: Material = g.get_active_material(s) if g is MeshInstance3D else (on if on else m.surface_get_material(s))
				if (x is ShaderMaterial and (x.get_shader_parameter("has_map") or not x.shader.resource_path.get_file() in ["steel.gdshader", "glass.gdshader", "sky_shadow.gdshader"])) or (x is StandardMaterial3D and x.albedo_texture):
					pictured[m] = true
				if g is MultiMeshInstance3D or (x is ShaderMaterial and (x.shader.code.contains("#define CUT") or x.shader.resource_path.get_file() in ["alpha.gdshader", "glass.gdshader", "cut.gdshader", "glow.gdshader"])):
					left[m] = true
			if m is ArrayMesh and m.get_blend_shape_count() == 0 and not meshes.has(m):
				meshes.append(m)
		var jobs := []
		var welded := 0
		for m in meshes:
			var ok := not left.has(m)
			for s in m.get_surface_count():
				ok = ok and m.surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES and m.surface_get_format(s) & Mesh.ARRAY_FORMAT_NORMAL
			if not ok:
				continue
			if range(m.get_surface_count()).all(func(s: int) -> bool: return not m.surface_get_format(s) & Mesh.ARRAY_FORMAT_CUSTOM0) and range(m.get_surface_count()).any(func(s: int) -> bool: return not m.surface_get_format(s) & Mesh.ARRAY_FORMAT_INDEX or m.surface_get_array_len(s) > m.surface_get_array_index_len(s) * 0.7):
				welded += int(_weld(m))
			for s in m.get_surface_count():
				jobs.append([m, s])
		var f := FileAccess.open(a[1] + "/lods.in", FileAccess.WRITE)
		f.store_32(jobs.size())
		for j in jobs:
			var arr: Array = j[0].surface_get_arrays(j[1])
			f.store_32(arr[Mesh.ARRAY_VERTEX].size())
			f.store_buffer(arr[Mesh.ARRAY_VERTEX].to_byte_array())
			f.store_buffer(arr[Mesh.ARRAY_NORMAL].to_byte_array())
			var n: int = arr[Mesh.ARRAY_VERTEX].size()
			var c := PackedFloat32Array()
			if arr[Mesh.ARRAY_COLOR] != null:
				c = (arr[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array().to_float32_array()
			c.resize(n * 4)
			var own: Variant = arr[Mesh.ARRAY_CUSTOM0] # (the maps': shaders/map/map.gdshaderinc has the light of a corner itself there, where there is no picture of it)
			if own is PackedByteArray and own.size() == n * 8 and own.decode_half(4) < -1.5:
				var most := 1e-6
				for i in n:
					most = maxf(most, maxf(own.decode_half(i * 8), maxf(own.decode_half(i * 8 + 2), own.decode_half(i * 8 + 6))))
				for i in n:
					c[i * 4 + 3] = c[i * 4]
					for k in 3:
						c[i * 4 + k] = sqrt(maxf(0.0, own.decode_half(i * 8 + [0, 2, 6][k])) / most)
			f.store_buffer(c.to_byte_array())
			f.store_32(arr[Mesh.ARRAY_INDEX].size())
			f.store_buffer(arr[Mesh.ARRAY_INDEX].to_byte_array())
			var how := 0
			if pictured.has(j[0]) and arr[Mesh.ARRAY_TEX_UV] == null:
				how = 1
			elif pictured.has(j[0]) or arr[Mesh.ARRAY_TEX_UV2] != null:
				how = 3
			f.store_32(how)
			if how == 3:
				var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2] if arr[Mesh.ARRAY_TEX_UV2] != null else PackedVector2Array()
				uv.resize(n)
				uv2.resize(n)
				var q := PackedFloat32Array()
				q.resize(n * 4)
				for i in n:
					q[i * 4] = uv[i].x
					q[i * 4 + 1] = uv[i].y
					q[i * 4 + 2] = uv2[i].x
					q[i * 4 + 3] = uv2[i].y
				f.store_buffer(q.to_byte_array())
		f.close()
		OS.execute(a[0], [a[1] + "/lods.in", a[1] + "/lods.out"])
		var r := FileAccess.open(a[1] + "/lods.out", FileAccess.READ)
		var many := [0, 0, 0]
		var new := {} # mesh → its surfaces: [arrays, lighter orders, format, material, name]
		for j in jobs:
			var m: ArrayMesh = j[0]
			var arr: Array = m.surface_get_arrays(j[1])
			arr[Mesh.ARRAY_INDEX] = r.get_buffer(r.get_32() * 4).to_int32_array()
			many[0] += arr[Mesh.ARRAY_INDEX].size()
			var few := {}
			for k in r.get_32():
				var far := r.get_float()
				few[far / SHARE] = r.get_buffer(r.get_32() * 4).to_int32_array()
				many[1] += 1
			var more := r.get_buffer(r.get_32() * 4).to_int32_array()
			many[2] += more.size() / 2
			var had: int = arr[Mesh.ARRAY_VERTEX].size()
			for k in Mesh.ARRAY_INDEX:
				if arr[k] != null and not more.is_empty():
					var size: int = arr[k].size() / had
					for q in range(0 if k == Mesh.ARRAY_VERTEX else 1, more.size(), 2):
						for i in size:
							arr[k].append(arr[k][more[q] * size + i])
			# (the engine's: in the place of these where there are none, at half a point too; and beside them for what has a
			# picture, where each distance takes the lighter of the two)
			if few.is_empty() or pictured.has(m):
				var by := 2.0 if few.is_empty() and not pictured.has(m) else 1.0
				for x: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), j[1]).get("lods", []):
					var ix := PackedInt32Array()
					var b: PackedByteArray = x["index_data"]
					var wide := 4 if m.surface_get_array_len(j[1]) > 65536 else 2
					for i in b.size() / wide:
						ix.append(b.decode_u32(i * 4) if wide == 4 else b.decode_u16(i * 2))
					few[x["edge_length"] * by] = ix
				var ends := few.keys()
				ends.sort()
				var least: int = arr[Mesh.ARRAY_INDEX].size()
				for e: float in ends:
					if few[e].size() > least * 0.9:
						few.erase(e)
					else:
						least = few[e].size()
			if not new.has(m):
				new[m] = []
			new[m].append([arr, few, m.surface_get_format(j[1]) & ~Mesh.ARRAY_FORMAT_INDEX, m.surface_get_material(j[1]), m.surface_get_name(j[1])])
		for m: ArrayMesh in new:
			m.clear_surfaces()
			for x in new[m]:
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, x[0], [], x[1], x[2])
				m.surface_set_material(m.get_surface_count() - 1, x[3])
				m.surface_set_name(m.get_surface_count() - 1, x[4])
			dark(m)
		print("%s: %d surfaces, %d of their meshes welded, %d triangles, %d lighter orders, %d more corners for them" % [at, jobs.size(), welded, many[0] / 3, many[1], many[2]])
		var out := PackedScene.new()
		out.pack(w)
		var to := at.get_basename() + "_true." + at.get_extension()
		print("saved ", ResourceSaver.save(out, to, ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(to).size(), " from ", FileAccess.get_file_as_bytes(at).size())
		w.free()
	quit()

## The corners that are the same in everything made one.
static func _weld(m: ArrayMesh) -> bool:
	var o := []
	var was := 0
	var now := 0
	for s in m.get_surface_count():
		var t := SurfaceTool.new()
		t.create_from(m, s)
		t.deindex()
		t.index()
		was += m.surface_get_array_len(s)
		o.append([t.commit_to_arrays(), m.surface_get_format(s), m.surface_get_material(s), m.surface_get_name(s)])
		now += o[-1][0][Mesh.ARRAY_VERTEX].size()
	if now > was * 0.95 and range(o.size()).all(func(s: int) -> bool: return bool(o[s][1] & Mesh.ARRAY_FORMAT_INDEX)):
		return false
	m.clear_surfaces()
	for s in o.size():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o[s][0], [], {}, o[s][1] & ~Mesh.ARRAY_FORMAT_INDEX)
		m.surface_set_material(s, o[s][2])
		m.surface_set_name(s, o[s][3])
	return true

## What throws a mesh's shadow, if it has something of its own for that (tools/bake_map.gd with_dark): its places alone,
## made anew. The engine chooses the order by the mesh and takes that one of this: with fewer here it reads past the end.
static func dark(m: ArrayMesh) -> void:
	if m.shadow_mesh == null:
		return
	var o := ArrayMesh.new()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var at := {}
		var to := PackedInt32Array()
		var v := PackedVector3Array()
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			if not at.has(p):
				at[p] = v.size()
				v.append(p)
			to.append(at[p])
		var lods := {}
		for x: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), s).get("lods", []):
			var b: PackedByteArray = x["index_data"]
			var wide := 4 if m.surface_get_array_len(s) > 65536 else 2
			var ix := PackedInt32Array()
			for i in b.size() / wide:
				ix.append(to[b.decode_u32(i * 4) if wide == 4 else b.decode_u16(i * 2)])
			lods[float(x["edge_length"])] = ix
		var n := []
		n.resize(Mesh.ARRAY_MAX)
		n[Mesh.ARRAY_VERTEX] = v
		var all: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in all.size():
			all[i] = to[all[i]]
		n[Mesh.ARRAY_INDEX] = all
		o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, n, [], lods, m.shadow_mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		assert(RenderingServer.mesh_get_surface(o.get_rid(), s).get("lods", []).size() == lods.size())
	m.shadow_mesh = o
