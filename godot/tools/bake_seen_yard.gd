extends SceneTree
## What is seen from each place of the yard (scripts/seen.gd): the stacks of containers hide most of it from who stands
## between them, and all of it was drawn. As tools/bake_seen.gd does for the maps with walls, and asking the same
## tools/seen/seen.cpp; here what hides is the containers, each a plain box somewhat less than it is.
##   (needs a graphics driver) godot --path godot -s tools/bake_seen_yard.gd -- <seen> <a folder to work in> [rays a cell]

const HOW := [2.5, 2.0, 260.0, 0.5] # a cell's side and height, how far, a bit of air
const LESS := Vector3(0.07, 0.0, 0.05)

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var w: Node3D = load("res://world/world.scn").instantiate()
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	var on_ground: Array[Rect2] = []
	for g in w.get_children():
		if not (g is MultiMeshInstance3D and g.material_override is ShaderMaterial and g.material_override.shader.resource_path.get_file().begins_with("container_")):
			continue
		var b: AABB = g.multimesh.mesh.get_aabb()
		if b.size.x < 5.0 or b.size.y < 2.4 or b.size.z < 2.3: # (a part of one, and not its box)
			continue
		var lo := b.position + LESS + Vector3(0, 0.17, 0)
		var hi := b.end - LESS - Vector3(0, 0.05, 0)
		for i in g.multimesh.instance_count:
			var t: Transform3D = g.transform * g.multimesh.get_instance_transform(i)
			var at := v.size()
			for k in 8:
				v.append(t * Vector3(hi.x if k & 1 else lo.x, hi.y if k & 2 else lo.y, hi.z if k & 4 else lo.z))
			for f in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
				for k in [0, 1, 2, 0, 2, 3]:
					ix.append(at + f[k])
			var whole := t * b
			if Doors.AT.any(func(q: Vector3) -> bool: return whole.grow(-0.3).has_point(q + Vector3(0, 1.2, 0))): # (an open one)
				print("open: ", g.name, " ", whole)
				v.resize(at)
				ix.resize(ix.size() - 36)
				on_ground.append(Rect2())
				continue
			if whole.position.y < 0.5:
				on_ground.append(Rect2(whole.position.x, whole.position.z, whole.size.x, whole.size.z))
	print("boxes ", v.size() / 8, " on the ground ", on_ground.size())
	# (and the ground)
	var n := v.size()
	v.append_array([Vector3(-400, -0.02, -70), Vector3(400, -0.02, -70), Vector3(400, -0.02, 400), Vector3(-400, -0.02, 400)])
	ix.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	var ways := PackedVector3Array()
	for x in range(-100, 100):
		for z in range(-70, 64):
			if on_ground.any(func(r: Rect2) -> bool: return r.encloses(Rect2(x, z, 1, 1))):
				continue
			var p := Vector3(x, 0, z)
			ways.append_array([p, p + Vector3(1, 0, 0), p + Vector3(1, 0, 1), p, p + Vector3(1, 0, 1), p + Vector3(0, 0, 1)])
	var f := FileAccess.open(a[1] + "/yard.in", FileAccess.WRITE)
	_put(f, v)
	_put(f, ix)
	_put(f, ways)
	var pieces := PackedVector3Array()
	for g in Seen.pieces(w):
		var b: AABB = Seen.whole(g, w) * Seen.box(g)
		pieces.append(b.position)
		pieces.append(b.end)
	_put(f, pieces)
	_put(f, PackedFloat32Array(HOW))
	f.close()
	print("pieces ", pieces.size() / 2, " ways ", ways.size() / 6)
	if a[0] != "-":
		var said := []
		OS.execute(a[0], [a[1] + "/yard.in", a[1] + "/yard.out"] + ([a[2]] if a.size() > 2 else []), said, true)
		print(" ".join(said).strip_edges())
	if FileAccess.file_exists(a[1] + "/yard.out"):
		var c := FileAccess.open_compressed("res://world/seen.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		c.store_buffer(FileAccess.get_file_as_bytes(a[1] + "/yard.out"))
		c.close()
		print("saved ", FileAccess.get_file_as_bytes("res://world/seen.bin").size() / 1024, " KB")
	quit()

func _put(f: FileAccess, x: Variant) -> void:
	f.store_32(x.size())
	f.store_buffer(x.to_byte_array())
