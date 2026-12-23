extends SceneTree
## godot --headless --path godot -s tools/bake_crowd.gd -- <the folder of tools/crowd/people.py>
## Its bodies as meshes with their levels of detail, and their movements: res://crowd/<name>.res

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var J: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/people.json"))
	var f := FileAccess.open(dir + "/people.bin", FileAccess.READ)
	var at := func(o: float, n: int) -> PackedByteArray:
		f.seek(int(o))
		return f.get_buffer(n)
	var nb: int = J["bones"].size()
	for b: Dictionary in J["bodies"]:
		var n := int(b["nv"])
		var out := CrowdBody.new()
		out.title = b["name"]
		var v3 := func(k: String) -> PackedVector3Array: return (at.call(b[k], n * 12) as PackedByteArray).to_vector3_array()
		var A := []
		A.resize(Mesh.ARRAY_MAX)
		A[Mesh.ARRAY_VERTEX] = v3.call("p")
		A[Mesh.ARRAY_NORMAL] = v3.call("n")
		A[Mesh.ARRAY_TANGENT] = (at.call(b["t"], n * 16) as PackedByteArray).to_float32_array()
		A[Mesh.ARRAY_TEX_UV] = (at.call(b["uv"], n * 8) as PackedByteArray).to_vector2_array()
		A[Mesh.ARRAY_CUSTOM0] = at.call(b["b"], n * 4)
		A[Mesh.ARRAY_CUSTOM1] = at.call(b["w"], n * 4)
		A[Mesh.ARRAY_CUSTOM2] = at.call(b["x"], n * 4)
		var x: PackedByteArray = A[Mesh.ARRAY_CUSTOM2]
		var idx := (at.call(b["i"], int(b["ni"]) * 4) as PackedByteArray).to_int32_array()
		var im := ImporterMesh.new()
		var fmt := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT | Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
		for part in 2: # (what is whole, and the hair, which is cut out of its picture)
			var use := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				if (x[idx[t] * 4 + 2] == 3) == (part == 1):
					use.append_array([idx[t], idx[t + 2], idx[t + 1]]) # (the engine's front goes the other way about)
			if use.is_empty():
				continue
			out.hair = out.hair or part == 1
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _only(A, use), [], {}, null, ["body", "hair"][part], fmt)
		im.generate_lods(40.0, 0.0, [])
		out.mesh = im.get_mesh()
		out.mesh.resource_name = b["name"]
		var lods := []
		for s in im.get_surface_count():
			lods.append([im.get_surface_arrays(s)[Mesh.ARRAY_INDEX].size() / 3])
			for l in im.get_surface_lod_count(s):
				lods[-1].append([im.get_surface_lod_indices(s, l).size() / 3, snappedf(im.get_surface_lod_size(s, l), 0.0001)])
		# ---- the movements: each with one line more, the one that comes after its last
		var h := int(b["frames"])
		var sk: PackedByteArray = at.call(b["skin"], h * nb * 24)
		var go := (at.call(b["go"], h * 4) as PackedByteArray).to_float32_array()
		var line := nb * 24
		var data := PackedByteArray()
		for c: Dictionary in J["clips"]:
			var a := int(c["at"])
			var k := int(c["n"])
			out.clips[c["name"]] = [data.size() / line, k, c["loop"], c["step"] * b["leg"]]
			data.append_array(sk.slice(a * line, (a + k) * line))
			data.append_array(sk.slice((a if c["loop"] else a + k - 1) * line, (a + 1 if c["loop"] else a + k) * line))
			out.go.append_array(go.slice(a, a + k))
			out.go.append(c["step"] * b["leg"] + go[a] if c["loop"] else go[a + k - 1])
		out.poses = Image.create_from_data(nb * 3, data.size() / line, false, Image.FORMAT_RGBAH, data)
		for r in b["rest"]:
			out.rest.append(Vector3(r[0], r[1], r[2]))
		for c in b["cuts"]:
			out.cuts.append([Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), int(c[6]), int(c[7]), int(c[8])])
		out.eyes = Vector3(b["eyes"][0], b["eyes"][1], b["eyes"][2])
		out.leg = b["leg"]
		out.tall = b["tall"]
		var e := ResourceSaver.save(out, "res://crowd/%s.res" % b["name"], ResourceSaver.FLAG_COMPRESS)
		print(b["name"], " ", error_string(e), " ", lods, " lines ", data.size() / line)
	quit()

## The vertices that these triangles use, alone.
func _only(A: Array, use: PackedInt32Array) -> Array:
	var to := {}
	var keep := PackedInt32Array()
	var idx := PackedInt32Array()
	idx.resize(use.size())
	for i in use.size():
		if not to.has(use[i]):
			to[use[i]] = keep.size()
			keep.append(use[i])
		idx[i] = to[use[i]]
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		var s: Variant = A[k]
		var d: Variant = PackedVector2Array() if k == Mesh.ARRAY_TEX_UV else PackedVector3Array()
		for i in keep:
			d.append(s[i])
		o[k] = d
	for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2]:
		var s: Variant = A[k]
		var d: Variant = PackedFloat32Array() if k == Mesh.ARRAY_TANGENT else PackedByteArray()
		for i in keep:
			for q in 4:
				d.append(s[i * 4 + q])
		o[k] = d
	o[Mesh.ARRAY_INDEX] = idx
	return o
