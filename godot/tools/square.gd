extends SceneTree
## The engine keeps a point's normal and tangent in its small form as one turn about one axis, and where that turn is
## of half a circle (as in a third of all walls, floors and ceilings that stand square to the world) the axis comes
## out at random unless the two are square to each other to a hundred thousandth: a wall lit as if it faced away.
## all() makes them so, before a mesh is made. Run as a script, it mends the maps made before that was known,
## out of what they were made of, and touches nothing else of them:
##   godot --path godot -s tools/square.gd -- <folder of lit.json> <id>   (then tools/trim.py)
## Not --headless: the light in the air is kept by the renderer, and a map saved without one has lost it.

static func all(n: PackedVector3Array, t: PackedFloat32Array) -> void:
	for i in n.size():
		var a := n[i].normalized()
		var b := Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
		b -= a * a.dot(b)
		if a.length_squared() < 0.5:
			a = Vector3.UP
		b = b.normalized() if b.length_squared() > 1e-8 else a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized()
		b = (b - a * a.dot(b)).normalized()
		n[i] = a
		t[i * 4] = b.x
		t[i * 4 + 1] = b.y
		t[i * 4 + 2] = b.z

var J: Dictionary
var B: PackedByteArray

func _all_of(x: Variant, by: Dictionary) -> void:
	if x is Dictionary:
		if x.has("nv") and x.has("n") and x.has("t") and x.has("v"):
			by.get_or_add(int(x["nv"]), []).append(x)
		for k in x:
			_all_of(x[k], by)
	elif x is Array and (x.is_empty() or not x[0] is float):
		for k in x:
			_all_of(k, by)

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		push_error("not --headless: the map would lose the light in its air")
		quit(1)
		return
	J = JSON.parse_string(FileAccess.get_file_as_string(a[0] + "/lit.json"))
	B = FileAccess.get_file_as_bytes(a[0] + "/lit.bin")
	var by := {}
	_all_of(J, by)
	var files := ["map.scn"]
	for f in DirAccess.get_files_at("res://maps/" + a[1]):
		if f.begins_with("piece_") and f.ends_with(".res"):
			files.push_front(f) # (the heaviest are files of their own)
	var were := {}
	for f: String in files:
		var p := "res://maps/%s/%s" % [a[1], f]
		var r: Resource = load(p)
		var ms := {}
		if r is ArrayMesh:
			ms[r] = true
		elif r is PackedScene:
			var st := (r as PackedScene).get_state()
			for i in st.get_node_count():
				for k in st.get_node_property_count(i):
					var v: Variant = st.get_node_property_value(i, k)
					if v is MultiMesh:
						v = v.mesh
					if v is ArrayMesh and not were.has(v):
						ms[v] = true
		var said := [0, 0, 0, 0] # surfaces, points, points that were wrong, surfaces with no source found
		for m: ArrayMesh in ms:
			were[m] = true
			var su: Array = m.get("_surfaces")
			var any := false
			for s in su.size():
				var fm := m.surface_get_format(s)
				if not fm & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES or not fm & Mesh.ARRAY_FORMAT_TANGENT:
					continue
				var was := m.surface_get_arrays(s)
				var v: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
				var nv := v.size()
				var big := maxf(m.get_aabb().get_longest_axis_size(), 1.0) * 2e-4
				var c: Variant = null
				var at := 0
				for x: Dictionary in by.get(nv, []):
					var ok := true
					for i in range(0, nv, maxi(nv / 24, 1)):
						at = int(x["v"]) + i * 12
						if Vector3(B.decode_float(at), B.decode_float(at + 4), B.decode_float(at + 8)).distance_to(v[i]) > big:
							ok = false
							break
					if ok:
						c = x
						break
				said[0] += 1
				if c == null:
					said[3] += 1
					if said[3] < 6: print("   no source: ", nv, " ", m.surface_get_name(s))
					continue
				var n := B.slice(c["n"], int(c["n"]) + nv * 12).to_vector3_array()
				var t := B.slice(c["t"], int(c["t"]) + nv * 16).to_float32_array()
				all(n, t)
				var o := []
				o.resize(Mesh.ARRAY_MAX)
				o[Mesh.ARRAY_VERTEX] = v
				o[Mesh.ARRAY_NORMAL] = n
				o[Mesh.ARRAY_TANGENT] = t
				o[Mesh.ARRAY_TEX_UV] = was[Mesh.ARRAY_TEX_UV]
				var e := ArrayMesh.new()
				e.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
				var now: PackedByteArray = e.get("_surfaces")[0]["vertex_data"]
				var d: Dictionary = su[s]
				var b: PackedByteArray = d["vertex_data"]
				assert(b.size() == now.size() and b.size() == nv * 12, "another form")
				var wn: PackedVector3Array = was[Mesh.ARRAY_NORMAL]
				var hurt := 0
				for i in nv:
					hurt += int(wn[i].dot(n[i]) < 0.98)
					b.encode_u16(i * 8 + 6, now.decode_u16(i * 8 + 6)) # (the turn; beside the place)
					b.encode_u32(nv * 8 + i * 4, now.decode_u32(nv * 8 + i * 4)) # (its axis)
				d["vertex_data"] = b
				said[1] += nv
				said[2] += hurt
				any = true
			if any:
				m.set("_surfaces", su)
		print(f, ": ", said[0], " surfaces, ", said[1], " points, ", said[2], " of them faced wrong (", snappedf(100.0 * said[2] / maxi(said[1], 1), 0.01), "%), without a source ", said[3])
		if a.size() < 3: # (a third word: only to look)
			print("  saved ", ResourceSaver.save(r, p, ResourceSaver.FLAG_COMPRESS))
	quit()
