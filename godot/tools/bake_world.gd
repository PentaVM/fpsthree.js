extends SceneTree
## Bakes the yard (scripts/world.gd from world/world.json + world.bin) into
## world/world.scn: meshes with Godot's compressed vertex attributes, the
## textures lossless WebP, the whole file zstd. The game loads it natively,
## much faster and much smaller than rebuilding from the raw arrays.
##   godot --headless --path godot -s tools/bake_world.gd

func _initialize() -> void:
	var w: Node3D = load("res://scripts/world.gd").new()
	w.name = "World"
	w.portable = true
	w.compress_meshes = not OS.get_cmdline_user_args().has("--raw")
	root.add_child(w)
	w.build()
	var shade := preload("res://tools/shade.gd")
	shade.yard(w)
	shade.split(w, w.compress_meshes)
	preload("res://tools/lit.gd").yard(w, shade.depth)
	print("lods: ", Lods.under(w), " pieces")
	w.set_meta("spawn", w.spawn)
	w.set_meta("solids", w.solids)
	w.set_meta("loose", w.loose)
	w.set_meta("lamp_list", w.lamp_list)
	w.set_meta("ground_mat", w.ground_mat)
	print("loose ", w.loose.size())
	for l in w.loose:
		print("  ", l[0], " ", l[1].origin)
	_own(w, w)
	var ps := PackedScene.new()
	var err := ps.pack(w)
	print("pack ", err)
	err = ResourceSaver.save(ps, "res://world/world.scn", ResourceSaver.FLAG_COMPRESS)
	print("save ", err, " ", FileAccess.get_file_as_bytes("res://world/world.scn").size())
	quit()
	OS.kill(OS.get_process_id())

func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)
