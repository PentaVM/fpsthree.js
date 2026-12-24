extends SceneTree
## What is seen from each place of a map, so that the game need not work out what the walls hide while it is played
## (scripts/seen.gd). This asks tools/seen/seen.cpp, built beside it:
##   (needs a graphics driver) godot --path godot -s tools/bake_seen.gd -- <seen> <a folder to work in> [hospital,forest] [rays a cell]

const HOW := {"hospital": [1.5, 1.25, 60.0, 0.25], "forest": [2.0, 1.5, 480.0, 0.5]} # a cell's side and height, how far, a bit of air

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for m: String in (a[2].split(",") if a.size() > 2 else HOW.keys()):
		var d := "res://maps/%s/" % m
		var w: Node3D = load(d + "map.scn").instantiate()
		var f := FileAccess.open(a[1] + "/%s.in" % m, FileAccess.WRITE)
		var o: ArrayOccluder3D = load(d + "occ.res")
		_put(f, o.get_vertices())
		_put(f, o.get_indices())
		var ways := PackedVector3Array()
		for r: NavigationRegion3D in w.find_children("*", "NavigationRegion3D", true, false):
			var v := r.navigation_mesh.get_vertices()
			for i in r.navigation_mesh.get_polygon_count():
				var p := r.navigation_mesh.get_polygon(i)
				for k in range(1, p.size() - 1):
					for q in [p[0], p[k], p[k + 1]]:
						ways.append(r.transform * v[q])
		_put(f, ways)
		var pieces := PackedVector3Array()
		for g in Seen.pieces(w):
			var b: AABB = Seen.whole(g, w) * Seen.box(g)
			pieces.append(b.position)
			pieces.append(b.end)
		_put(f, pieces)
		_put(f, PackedFloat32Array(HOW[m]))
		f.close()
		var said := []
		var t := Time.get_ticks_msec()
		if a[0] != "-": # (-: it was asked already)
			OS.execute(a[0], [a[1] + "/%s.in" % m, a[1] + "/%s.out" % m] + ([a[3]] if a.size() > 3 else []), said, true)
		print(m, ": ", " ".join(said).strip_edges(), " · ", (Time.get_ticks_msec() - t) / 1000, " s")
		var c := FileAccess.open_compressed(d + "seen.bin", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		c.store_buffer(FileAccess.get_file_as_bytes(a[1] + "/%s.out" % m))
		c.close()
		print("saved ", FileAccess.get_file_as_bytes(d + "seen.bin").size() / 1024, " KB")
		w.free()
	quit()

func _put(f: FileAccess, v: Variant) -> void:
	f.store_32(v.size())
	f.store_buffer(v.to_byte_array())
