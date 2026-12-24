extends SceneTree
## A migrated map (tools/unreal/maps.py) as a scene the game opens as it is: meshes with the
## engine's compressed vertices and its levels of detail, the light baked for them, solids for those
## who walk and for what flies, the ways through it.
##   godot --path godot -s tools/bake_map.gd -- <folder of map.json> <id>      (not --headless: see air)

var J: Dictionary
var B: PackedByteArray
var K := 80.0 # their light in the units of the game's own lamps and flashes: as bright by its own camera as those by the yard's

func f32(at: int, n: int) -> PackedFloat32Array:
	return B.slice(at, at + n * 4).to_float32_array()

func v3(at: int, n: int) -> PackedVector3Array:
	return B.slice(at, at + n * 12).to_vector3_array()

func v2(at: int, n: int) -> PackedVector2Array:
	return B.slice(at, at + n * 8).to_vector2_array()

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	J = JSON.parse_string(FileAccess.get_file_as_string(a[0] + "/lit.json")) # (maps.py, and the lamps' light laid into it by lamps.py)
	B = FileAccess.get_file_as_bytes(a[0] + "/lit.bin")
	var id: String = a[1]
	var dir := "res://maps/%s/" % id
	var t0 := Time.get_ticks_msec()
	var w := Site.new()
	w.name = "World"
	root.add_child(w)
	var say := func(x: Variant) -> void: print("%6d ms  %s" % [Time.get_ticks_msec() - t0, x])
	# ---- the baked light
	var l: Dictionary = J["light"]
	var maps := {}
	for k: Array in [["rgb", Image.FORMAT_RGBE9995], ["lean", Image.FORMAT_RGBA8]]:
		maps[k[0]] = []
		for at in l.get(k[0], []):
			# (files of their own: the repository takes none of a hundred megabytes)
			var im := Image.create_from_data(l["w"], l["h"], false, k[1], B.slice(at, at + int(l["w"] * l["h"]) * 4))
			var f := "%slight_%s_%d.res" % [dir, k[0], maps[k[0]].size()]
			ResourceSaver.save(im, f, ResourceSaver.FLAG_COMPRESS)
			im.take_over_path(f)
			maps[k[0]].append(im)
	w.set_meta("light", maps) # (put together by the game: nothing can be drawn with here)
	say.call("light")
	# ---- what is seen
	var mats := {}
	for m in J["mats"]:
		mats[m] = material(J["mats"][m])
	var mats_of := func(n: String, how: String) -> Material:
		var k := n + "|" + how
		if not mats.has(k):
			mats[k] = material(J["mats"][n], how)
		return mats[k]
	var leaves := {}
	var still := Node3D.new()
	still.name = "Still"
	w.add_child(still)
	var tri := 0
	for c in J["chunks"]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh(c)
		mi.name = "%s_%d_%d_%d_%d" % [c["mat"], c["cell"][0], c["cell"][1], c["cell"][2], still.get_child_count()]
		if c.get("opens", false):
			mi.set_meta("opens", true)
		mi.set_surface_override_material(0, mats[c["mat"]])
		var kind: String = J["mats"][c["mat"]]["kind"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if c.get("cast", c["shadow"] and not kind in ["glass", "glow", "alpha"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.lod_bias = 0.6 # (told in metres, how far they stray: within a pixel)
		still.add_child(mi)
		tri += c["ni"] / 3
	say.call("%d pieces, %d triangles" % [still.get_child_count(), tri])
	# ---- what throws the shadows, joined and a few millimetres from what is seen (site.gd _shades: the near ones)
	var shades := Node3D.new()
	shades.name = "Shades"
	w.add_child(shades)
	var black := []
	for two in 2:
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if two else BaseMaterial3D.CULL_BACK
		black.append(m)
	for c in J.get("shades", []):
		var mi := MeshInstance3D.new()
		mi.mesh = places(ImporterMesh.new(), c["dark"], black[1 if c["two"] else 0])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.lod_bias = 0.6
		shades.add_child(mi)
	# ---- what is solid
	var walk := body("Walls", Phys.HULL)
	w.add_child(walk)
	var geo := NavigationMeshSourceGeometryData3D.new()
	geo.add_faces(v3(J["ways"][0], J["ways"][1]), Transform3D.IDENTITY)
	for h in J["hulls"]:
		var s := ConvexPolygonShape3D.new()
		s.points = v3(h[0], h[1])
		var cs := CollisionShape3D.new()
		cs.shape = s
		if walk.get_child_count() >= 250: # (the engine takes no more than so many to a body)
			walk = body("Walls%d" % w.get_child_count(), Phys.HULL)
			w.add_child(walk)
		walk.add_child(cs)
	if J["hulls"].size() > 250:
		walk = body("Ground", Phys.HULL)
		w.add_child(walk)
	var fine := body("Static", Phys.WORLD)
	w.add_child(fine)
	for f in J["fine"]:
		var s := ConcavePolygonShape3D.new()
		s.set_faces(v3(f["at"], f["n"]))
		s.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = s
		cs.set_meta("of", f["of"])
		fine.add_child(cs)
		if f["only"]: # (nothing simpler was made for these: they are walked on as they are)
			var c2 := CollisionShape3D.new()
			c2.shape = s
			walk.add_child(c2)
	say.call("%d hulls" % J["hulls"].size())
	# ---- the ways through it
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.05
	nm.agent_radius = 0.3
	nm.agent_height = 1.7
	nm.agent_max_climb = 0.35
	nm.agent_max_slope = 48.0
	nm.region_min_size = 12.0
	nm.edge_max_length = 6.0
	nm.edge_max_error = 1.0
	NavigationServer3D.bake_from_source_geometry_data(nm, geo)
	# (stairs are walked up as slopes: laid over them for who walks, and then nothing else that
	# is higher than a boot goes over is a way)
	var up := ramps(nm)
	if not up.is_empty():
		var s := ConcavePolygonShape3D.new()
		s.set_faces(up)
		s.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.name = "Stairs"
		cs.shape = s
		walk.add_child(cs)
		# (no more than a boot goes over is best, as long as it leads as far: on steep stairs it does not)
		geo.add_faces(up, Transform3D.IDENTITY)
		var easy := nm.duplicate() as NavigationMesh
		easy.agent_max_climb = 0.2
		NavigationServer3D.bake_from_source_geometry_data(easy, geo)
		only_from(easy, vec(J["start"][0]))
		only_from(nm, vec(J["start"][0]))
		say.call("ways: %.0f m2, by low steps only %.0f m2" % [area(nm), area(easy)])
		if area(easy) > area(nm) * 0.985:
			nm = easy
	say.call("stairs: %d faces" % (up.size() / 3))
	say.call("ways, all: %d pieces" % nm.get_polygon_count())
	only_from(nm, vec(J["start"][0]))
	if OS.get_cmdline_user_args().has("--ways"):
		quit()
		OS.kill(OS.get_process_id())
	var reg := NavigationRegion3D.new()
	reg.name = "Ways"
	reg.navigation_mesh = nm
	w.add_child(reg)
	say.call("ways: %d corners, %d pieces" % [nm.vertices.size(), nm.get_polygon_count()])
	# ---- the many, and what turns on hinges
	if J.has("herds"):
		var pl := []
		for d in J["meshes"]:
			pl.append(many(d, mats_of))
		for d in J["herds"]:
			still.add_child(herd(d, pl[d["mesh"]]))
		w.set_meta("leaves", thickets(J["herds"], pl))
		say.call("%d herds" % J["herds"].size())
		var dr := Node3D.new()
		dr.name = "Doors"
		w.add_child(dr)
		for d in J["doors"]:
			var q := Node3D.new()
			q.name = d["name"]
			var x: Array = d["x"]
			q.transform = Transform3D(Vector3(x[0][0], x[1][0], x[2][0]), Vector3(x[0][1], x[1][1], x[2][1]), Vector3(x[0][2], x[1][2], x[2][2]), Vector3(x[0][3], x[1][3], x[2][3]))
			q.set_meta("lo", vec(d["lo"]))
			q.set_meta("hi", vec(d["hi"]))
			dr.add_child(q)
			var mi := MeshInstance3D.new()
			mi.name = "Leaf"
			mi.mesh = many(d, mats_of, "", leaves)
			q.add_child(mi)
		say.call("%d doors" % J["doors"].size())
	# ---- the light in the air, for what moves
	var g := LightmapGI.new()
	g.name = "Air"
	g.light_data = air(J["air"])
	w.add_child(g)
	say.call("air")
	w.set_meta("start", J.get("start", []))
	w.set_meta("foes", J.get("foes", []))
	w.set_meta("mirrors", J.get("mirrors", []))
	w.set_meta("id", id)
	if J.has("moon"):
		w.set_meta("moon", vec(J["moon"]["to"]))
		var sky := FileAccess.get_file_as_bytes(a[0] + "/night.bin") # (night.py)
		w.set_meta("clouds", ImageTexture.create_from_image(Image.create_from_data(1024, 1024, false, Image.FORMAT_RH, sky)))
	var A: Dictionary = J["air"]
	var ax: Array = A["ax"].map(func(q: Array) -> PackedFloat32Array: return PackedFloat32Array(q))
	var corner := func(e: int) -> Vector3: return Vector3(ax[0][e], ax[1][e], ax[2][e])
	w.set_meta("lit", true) # (its lamps' light is in what is baked: tools/unreal/lamps.py)
	w.set_meta("box", AABB(corner.call(0), corner.call(-1) - corner.call(0)))
	var N: int = ax[0].size() * ax[1].size() * ax[2].size()
	var amb := PackedVector3Array()
	var raw := f32(A["sh"], N * 27)
	for i in N:
		amb.append(Vector3(raw[i * 27], raw[i * 27 + 1], raw[i * 27 + 2]) * (0.282095 * K))
	w.set_meta("air", {"ax": ax, "l": amb})
	_own(w, w)
	for f in DirAccess.get_files_at(dir): # (none of an earlier bake's)
		if f.begins_with("piece_") or f.begins_with("solid_"):
			DirAccess.remove_absolute(dir + f)
	# (the biggest pieces of a big map in files of their own too)
	if tri > 3000000:
		var i := 0
		for mi in still.get_children():
			if mi is MeshInstance3D and mi.mesh.surface_get_array_index_len(0) > 30000:
				var f := "%spiece_%d.res" % [dir, i]
				ResourceSaver.save(mi.mesh, f, ResourceSaver.FLAG_COMPRESS)
				mi.mesh.take_over_path(f)
				i += 1
	var ps := PackedScene.new()
	print("pack ", ps.pack(w))
	print("save ", ResourceSaver.save(ps, dir + "map.scn", ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(dir + "map.scn").size() / 1e6, " MB")
	quit()
	OS.kill(OS.get_process_id())

## The slopes among the ways that go from one height to another.
func ramps(nm: NavigationMesh) -> PackedVector3Array:
	var v := nm.vertices
	var up := range(v.size())
	var top := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	var tri := []
	for i in nm.get_polygon_count():
		var p := nm.get_polygon(i)
		for t in range(1, p.size() - 1):
			var n := (v[p[t]] - v[p[0]]).cross(v[p[t + 1]] - v[p[0]]).normalized()
			if absf(n.y) < 0.97:
				tri.append([p[0], p[t], p[t + 1]])
				up[top.call(p[t])] = top.call(p[0])
				up[top.call(p[t + 1])] = top.call(p[0])
	var lo := {}
	var hi := {}
	for q: Array in tri:
		for k: int in q:
			var g: int = top.call(k)
			lo[g] = minf(lo.get(g, INF), v[k].y)
			hi[g] = maxf(hi.get(g, -INF), v[k].y)
	var out := PackedVector3Array()
	for q: Array in tri:
		var g: int = top.call(q[0])
		if hi[g] - lo[g] > 0.6:
			for k: int in q:
				out.append(v[k])
	return out

func area(nm: NavigationMesh) -> float:
	var a := 0.0
	for i in nm.get_polygon_count():
		var p := nm.get_polygon(i)
		for t in range(1, p.size() - 1):
			a += (nm.vertices[p[t]] - nm.vertices[p[0]]).cross(nm.vertices[p[t + 1]] - nm.vertices[p[0]]).length() * 0.5
	return a

## Of the ways, those that lead to where one starts: no roofs, no yard behind the walls.
func only_from(nm: NavigationMesh, at: Vector3) -> void:
	var n := nm.get_polygon_count()
	var up := range(n)
	var top := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	var edge := {}
	var v := nm.vertices
	var best := -1
	var bd := INF
	for i in n:
		var p := nm.get_polygon(i)
		var c := Vector3.ZERO
		for k in p.size():
			var a := p[k]
			var b := p[(k + 1) % p.size()]
			var e := Vector2i(mini(a, b), maxi(a, b))
			if edge.has(e):
				up[top.call(i)] = top.call(edge[e])
			else:
				edge[e] = i
			c += v[a] / p.size()
		for t in range(1, p.size() - 1):
			c = Geometry3D.get_closest_point_to_segment(at, v[p[0]], v[p[t]])
			var d := c.distance_to(at)
			if d < bd:
				bd = d
				best = i
	if OS.get_cmdline_user_args().has("--ways"): # (what is left out, and where)
		var part := {}
		for i in n:
			var g: int = top.call(i)
			for k in nm.get_polygon(i):
				if OS.get_cmdline_user_args().has("--plan"):
					print("AT %d %.2f %.2f %.2f %d" % [g, v[k].x, v[k].y, v[k].z, i])
				part[g] = (part[g] as AABB).expand(v[k]) if part.has(g) else AABB(v[k], Vector3.ZERO)
		for g: int in part:
			var b: AABB = part[g]
			if b.size.x * b.size.z > 3.0 or b.size.y > 0.5 or g == top.call(best):
				print("PART ", "*" if g == top.call(best) else " ", b.position.snapped(Vector3.ONE * 0.1), " ", b.end.snapped(Vector3.ONE * 0.1))
	var keep := []
	for i in n:
		if top.call(i) == top.call(best):
			keep.append(nm.get_polygon(i))
	nm.clear_polygons()
	for p in keep:
		nm.add_polygon(p)

func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func body(called: String, layer: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = called
	b.collision_layer = layer
	b.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.1
	b.physics_material_override = pm
	return b

func arrays(c: Dictionary) -> Array:
	var n: int = c["nv"]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v3(c["v"], n)
	var no := v3(c["n"], n)
	var ta := f32(c["t"], n * 4)
	preload("res://tools/square.gd").all(no, ta)
	arr[Mesh.ARRAY_NORMAL] = no
	arr[Mesh.ARRAY_TANGENT] = ta
	arr[Mesh.ARRAY_TEX_UV] = v2(c["uv"], n)
	var l := f32(c["uv2"], n * 3)
	var u3 := v2(c["uv3"], n)
	var uv2 := PackedVector2Array()
	uv2.resize(n)
	var cu := PackedByteArray()
	cu.resize(n * 8)
	var cb := B.slice(c["c"], c["c"] + n * 4)
	var col := PackedColorArray()
	col.resize(n)
	var painted := false
	for i in n:
		uv2[i] = Vector2(l[i * 3], l[i * 3 + 1])
		cu.encode_half(i * 8, u3[i].x)
		cu.encode_half(i * 8 + 2, u3[i].y)
		cu.encode_half(i * 8 + 4, floorf(l[i * 3 + 2]))
		cu.encode_half(i * 8 + 6, 0.0 if l[i * 3 + 2] - floorf(l[i * 3 + 2]) > 0.1 else 1.0) # (one texel for all of a piece)
		col[i] = Color8(cb[i * 4], cb[i * 4 + 1], cb[i * 4 + 2], cb[i * 4 + 3])
		painted = painted or cb.decode_u32(i * 4) != 0xFFFFFFFF
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	if painted:
		arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_CUSTOM0] = cu
	arr[Mesh.ARRAY_INDEX] = B.slice(c["i"], c["i"] + int(c["ni"]) * 4).to_int32_array()
	return arr

func mesh(c: Dictionary) -> Mesh:
	var arr := arrays(c)
	var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], far(c), null, "", flags)
	return with_dark(im, [c])

## Its triangles for farther off (tools/unreal/thin.py), by how far each strays from it.
func far(c: Dictionary) -> Dictionary:
	var o := {}
	for l: Array in c.get("far", []):
		o[float(l[0])] = B.slice(l[1], l[1] + int(l[2]) * 4).to_int32_array()
	return o

## What throws its shadow (and is drawn before the picture, for its depth): its places alone.
func with_dark(im: ImporterMesh, secs: Array) -> ArrayMesh:
	var m := im.get_mesh()
	if secs.any(func(c: Dictionary) -> bool: return not c.has("dark")):
		return m
	var s := ImporterMesh.new()
	for c: Dictionary in secs:
		places(s, c["dark"])
	m.shadow_mesh = s.get_mesh()
	return m

func places(s: ImporterMesh, d: Dictionary, m: Material = null) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v3(d["v"], d["nv"])
	arr[Mesh.ARRAY_INDEX] = B.slice(d["i"], d["i"] + int(d["ni"]) * 4).to_int32_array()
	s.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], far(d), m, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return s.get_mesh() if m else null

## One thing of several materials, to be there many times (how: what its shaders are told).
func many(d: Dictionary, of: Callable, how := "HERD", done := {}) -> Mesh:
	var key := str(d["secs"].map(func(s: Dictionary) -> Array: return [s["mat"], s["nv"], s["ni"]])) + how + (String(d["name"]) if how != "HERD" else "")
	if done.has(key):
		return done[key]
	var im := ImporterMesh.new()
	for c: Dictionary in d["secs"]:
		var arr := arrays(c)
		if how != "HERD": # (it moves: it has with it what falls on either side of it, shut: lamps.py leaves)
			var cu: PackedByteArray = arr[Mesh.ARRAY_CUSTOM0]
			var no: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var thin := int(d["thin"])
			var wide := 2 - thin
			var mid := (float(d["lo"][thin]) + float(d["hi"][thin])) * 0.5
			for i in cu.size() / 8:
				var n := no[i]
				var s: Array = d["side"][1 if (n[thin] if absf(n[thin]) > 0.2 else at[i][thin] - mid) > 0.0 else 0]
				# (its hands turn with its face: lamps.py)
				var hand: float = n[wide] * (1.0 if s == d["side"][1] else -1.0)
				var l := vec(s[0]) * n[thin] * n[thin] + vec(s[1 if n.y > 0.0 else 2]) * n.y * n.y + vec(s[3 if hand > 0.0 else 4]) * hand * hand
				cu.encode_half(i * 8, l.x)
				cu.encode_half(i * 8 + 2, l.y)
				cu.encode_half(i * 8 + 4, -2.0)
				cu.encode_half(i * 8 + 6, l.z)
			arr[Mesh.ARRAY_CUSTOM0] = cu
		if how == "HERD":
			arr[Mesh.ARRAY_CUSTOM0] = null
			arr[Mesh.ARRAY_TEX_UV2] = null
			arr[Mesh.ARRAY_COLOR] = null
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], far(c), of.call(c["mat"], how), c["mat"], Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (0 if how == "HERD" else (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)))
	done[key] = with_dark(im, d["secs"])
	return done[key]

## Where there are leaves within a man's reach, by half metres: nothing solid is there, but a torch
## that shines on them is as near to something as to a wall (beam.gd).
func thickets(herds: Array, pl: Array) -> PackedVector3Array:
	var of := {}
	var all := {}
	for d in herds:
		var m: Mesh = pl[d["mesh"]]
		if m.get_aabb().size.y < 0.5:
			continue
		if not of.has(m):
			var some := {}
			for i in m.get_surface_count():
				if (m.surface_get_material(i) as ShaderMaterial).shader.code.contains("#define CUT"):
					for v: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
						some[(v / 0.25).round()] = true
			of[m] = some.keys()
		var x := f32(d["x"], d["n"] * 12)
		for i in int(d["n"]):
			var k := i * 12
			var foot := x[k + 7]
			for v: Vector3 in of[m]:
				v *= 0.25
				var y := x[k + 4] * v.x + x[k + 5] * v.y + x[k + 6] * v.z
				if y > 0.4 and y < 3.5:
					all[(Vector3(x[k] * v.x + x[k + 1] * v.y + x[k + 2] * v.z + x[k + 3], y + foot, x[k + 8] * v.x + x[k + 9] * v.y + x[k + 10] * v.z + x[k + 11]) / 0.5).floor()] = true
	print("leaves: ", all.size())
	return PackedVector3Array(all.keys())

func herd(d: Dictionary, m: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = d["n"]
	var x := f32(d["x"], d["n"] * 12)
	var a := f32(d["a"], d["n"] * 4)
	var b := f32(d["b"], d["n"] * 4)
	var buf := PackedFloat32Array()
	for i in int(d["n"]):
		buf.append_array(x.slice(i * 12, i * 12 + 12))
		buf.append_array(b.slice(i * 4, i * 4 + 4))
		buf.append_array(a.slice(i * 4, i * 4 + 4))
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.name = "Herd"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d["shadow"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.lod_bias = 0.6
	return mi

func pic(p: Variant) -> Texture2D:
	return load(p) if p else null

## A shader told what it is to do, one of each.
var told := {}
func shader(inc: String, words: Array, mode: Array) -> Shader:
	var c := "shader_type spatial;\n"
	if not mode.is_empty():
		c += "render_mode %s;\n" % ", ".join(mode)
	for q: String in words:
		c += "#define %s\n" % q
	c += '#include "res://shaders/map/%s.gdshaderinc"\n' % inc
	if not told.has(c):
		told[c] = Shader.new()
		told[c].code = c
	return told[c]

func material(d: Dictionary, how := "") -> Material:
	var m := ShaderMaterial.new()
	var kind: String = d["kind"]
	var S := "res://shaders/map/%s.gdshader"
	var put := func(k: String, v: Variant) -> void:
		if v != null:
			m.set_shader_parameter(k, v)
	var col := func(a: Array) -> Color: return Color(a[0], a[1], a[2]).linear_to_srgb()
	var v4 := func(a: Array) -> Vector4: return Vector4(a[0], a[1], a[2], a[3])
	match kind:
		"layers":
			m.shader = load(S % ("cut" if d.get("cut") else ("wall" if d.has("bB") else ("floor" if d.has("wet") else ("dirty" if d.has("dirt") else ("glow" if d.get("e") else "plain"))))))
		"alpha", "glass", "land":
			m.shader = load(S % kind)
		"blend":
			m.shader = shader("blend", [how] if how else [], [])
		"flat":
			m.shader = shader("solid", ["FLAT"] + ([how] if how else []), [])
			put.call("tint", col.call(d["color"]))
			put.call("flat_rough", float(d["rough"]))
			put.call("flat_metal", float(d["metal"]))
		"glow":
			m.shader = load(S % "tube")
			put.call("color", col.call(d["color"]))
			put.call("glow", float(d["glow"]) * K)
			put.call("flicker", 1.0 if d["flicker"] else 0.0)
			return m
		_:
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.3, 0.3, 0.3)
			return s
	if kind == "layers" and (how or d.has("cloth") or d.has("pair") or d.has("moss") or d.get("two")):
		var words := [how] if how else []
		for k: Array in [["CUT", "cut"], ["CLOTH", "cloth"], ["PAIR", "pair"], ["MOSS", "moss"], ["GLOW", "e"]]:
			if d.get(k[1]):
				words.append(k[0])
		if how == "HERD" and d.get("cloth"):
			words.append("SWAY")
		m.shader = shader("solid", words, ["cull_disabled"] if d.get("two") or d.get("cut") else [])
	if d.get("moss") is Dictionary:
		var q: Dictionary = d["moss"]
		put.call("t_moss", pic(q["b"]))
		put.call("t_moss_n", pic(q["n"]))
		put.call("moss", Vector4(q["tile"], q["from"], q["to"], 1.0 if q.get("by_uv") else 0.0))
		put.call("moss_painted", 1.0 if q.get("painted") else 0.0)
	for k: String in ["grunge", "tri1", "high", "tri2", "paint", "soil", "soilh"]:
		if d.has(k):
			put.call(k, v4.call(d[k]))
	if J.has("moon"):
		put.call("l_moon", vec(J["moon"]["color"]) / PI)
		put.call("l_moon_to", vec(J["moon"]["to"]))
	for k: Array in [["t_b1", "b1"], ["t_b2", "b2"], ["t_b3", "b3"], ["t_n1", "n1"], ["t_n2", "n2"], ["t_n3", "n3"], ["t_b", "b0"], ["t_n", "n0"], ["t_b", "b"], ["t_n", "n"], ["t_o", "o"], ["t_e", "e"], ["t_mask", "mask"], ["t_b1", "bB"], ["t_n1", "nB"], ["t_o1", "oB"], ["t_b2", "bC"], ["t_n2", "nC"], ["t_o2", "oC"], ["t_crack", "crack"], ["t_dirt", "dirt"]]:
		if d.get(k[1]) is String:
			put.call(k[0], pic(d[k[1]]))
	for k: Array in [["adj", "adj"], ["orm", "orm"], ["orm1", "ormB"], ["orm2", "ormC"], ["blend1", "blendB"], ["blend2", "blendC"]]:
		if d.has(k[1]):
			put.call(k[0], v4.call(d[k[1]]))
	# (what brought no map of its own for it is no metal: as such it would be black)
	if kind in ["layers", "blend"] and not d.get("o") is String:
		var w: Vector4 = v4.call(d.get("orm", [1.0, 1.0, 1.0, 1.0]))
		put.call("orm", Vector4(w.x, w.y * 0.8, 0.0, w.w))
	for k: Array in [["tint", "tint"], ["tint2", "tint2"], ["glow_tint", "glow_tint"], ["glow_two", "glow_two"], ["tint_worn", "tintB"], ["dirt_c", "dirt_c"], ["color", "color"]]:
		if d.has(k[1]) and kind != "flat":
			put.call(k[0], col.call(d[k[1]]))
	if d.has("glow_two"):
		put.call("lit_sheet", true)
	if d.get("dirt") is Dictionary:
		var q: Dictionary = d["dirt"]
		put.call("dirt_c", col.call(q["color"]))
		put.call("dirt_e", col.call(q["border"]))
		put.call("dirt_k", Vector4(q["tile"], q["soft"], q["opacity"], q["rough"]))
	if d.has("wet"):
		put.call("wet_c", v4.call(d["wet"]["color"]))
		put.call("wet_k", Vector2(d["wet"]["rough"], d["wet"]["opacity"]))
	for k in ["glow", "alpha", "rough"]:
		if d.has(k):
			put.call(k, float(d[k]))
	put.call("l_gain", K)
	return m

## The light in the air on a grid, as the engine's captures want it: corners, five tetrahedra a
## cell, and the planes that find which one a point is in.
func air(d: Dictionary) -> LightmapGIData:
	var ax: Array = d["ax"]
	var n := Vector3i(ax[0].size(), ax[1].size(), ax[2].size())
	var pts := PackedVector3Array()
	var at := func(i: int, j: int, k: int) -> int: return (i * n.y + j) * n.z + k
	for i in n.x:
		for j in n.y:
			for k in n.z:
				pts.append(Vector3(ax[0][i], ax[1][j], ax[2][k]))
	var lo := pts[0]
	var hi := pts[pts.size() - 1]
	var raw := f32(d["sh"], pts.size() * 27)
	var sh := PackedColorArray()
	# (where it comes from is told once for the three colours, and the finer of it softened: each by itself, a
	# lamp near by went under nothing in one of them, and what faced away from it was magenta or green)
	var soft := [0.0, 0.9, 0.9, 0.9, 0.55, 0.55, 0.55, 0.55, 0.55]
	for i in pts.size():
		var o := i * 27
		var c := Color(maxf(raw[o], 0.0), maxf(raw[o + 1], 0.0), maxf(raw[o + 2], 0.0)) * K
		var l := c.get_luminance() / K
		sh.append(c)
		for q in range(1, 9):
			var u := o + q * 3
			sh.append(c * ((raw[u] * 0.2126 + raw[u + 1] * 0.7152 + raw[u + 2] * 0.0722) * float(soft[q]) / maxf(l, 1e-9)))
	var tet := PackedInt32Array()
	var bsp := PackedInt32Array()
	var plane := func(p: Plane, over: int, under: int) -> int:
		var f := PackedFloat32Array([p.normal.x, p.normal.y, p.normal.z, p.d]).to_byte_array().to_int32_array()
		bsp.append_array(f)
		bsp.append_array([over, under])
		return bsp.size() / 6 - 1
	# (a node must come before those under it is found: made from the leaves up, then turned round)
	var cell := func(i: int, j: int, k: int) -> int:
		var odd := (i + j + k) & 1 # (neighbours mirror each other, so that their faces meet)
		var c := func(x: int, y: int, z: int) -> int: return at.call(i + (x ^ odd), j + y, k + z)
		var a: int = c.call(0, 0, 0)
		var q := [[c.call(1, 1, 0), c.call(1, 0, 1), c.call(0, 1, 1), a], [c.call(1, 0, 0), a, c.call(1, 1, 0), c.call(1, 0, 1)], [c.call(0, 1, 0), a, c.call(1, 1, 0), c.call(0, 1, 1)], [c.call(0, 0, 1), a, c.call(1, 0, 1), c.call(0, 1, 1)], [c.call(1, 1, 1), c.call(1, 1, 0), c.call(1, 0, 1), c.call(0, 1, 1)]]
		var first := tet.size() / 4
		for t: Array in q:
			tet.append_array(t)
		var under := -(first + 1) # the middle one
		for t in range(1, 5):
			var p := Plane(pts[q[t][1]], pts[q[t][2]], pts[q[t][3]])
			if not p.is_point_over(pts[q[t][0]]):
				p = Plane(-p.normal, -p.d)
			under = plane.call(p, -(first + t + 1), under)
		return under
	var split: Callable
	var S := [null]
	split = func(a: Vector3i, b: Vector3i) -> int: # cells a..b (b not in it)
		var s := b - a
		if s == Vector3i.ONE:
			return cell.call(a.x, a.y, a.z)
		var w := s.max_axis_index()
		var m := a[w] + s[w] / 2
		var b1 := b
		b1[w] = m
		var a2 := a
		a2[w] = m
		var under: int = S[0].call(a, b1)
		var over: int = S[0].call(a2, b)
		var nr := Vector3.ZERO
		nr[w] = 1.0
		return plane.call(Plane(nr, d["ax"][w][m]), over, under)
	S[0] = split
	split.call(Vector3i.ZERO, n - Vector3i.ONE)
	# the root is to be the first
	var N := bsp.size() / 6
	var out := PackedInt32Array()
	out.resize(bsp.size())
	for i in N:
		var o := (N - 1 - i) * 6
		for q in 4:
			out[o + q] = bsp[i * 6 + q]
		for q in [4, 5]:
			var x := bsp[i * 6 + q]
			out[o + q] = N - 1 - x if x >= 0 else x
	var g := LightmapGIData.new()
	g.set("probe_data", {"bounds": AABB(lo, hi - lo), "points": pts, "tetrahedra": tet, "bsp": out, "sh": sh, "interior": true, "baked_exposure": 1.0})
	if (g.get("probe_data")["sh"] as PackedColorArray).is_empty(): # (it is the renderer that keeps them: with --headless nothing that moves would have any light)
		push_error("no probes were kept: bake with a renderer")
		OS.kill(OS.get_process_id())
	print("air: ", pts.size(), " corners ", tet.size() / 4, " tetrahedra ", N, " planes")
	return g

func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)
