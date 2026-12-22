extends SceneTree
## Bakes assets/shades.res: of the player and of every gun, a plain mesh that throws his shadow in
## place of his hundred and forty thousand triangles (within a few millimetres of them: a pixel of
## a flood's shadow is eight centimetres).
##   godot --headless --path godot -s tools/bake_shade.gd

const Shade := preload("res://tools/shade.gd")

func _init() -> void:
	var out := Resource.new()
	var man: Node3D = load("res://assets/character.glb").instantiate()
	var mi: MeshInstance3D = man.find_children("*", "MeshInstance3D", true, false)[0]
	var a := mi.mesh.surface_get_arrays(0)
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		bo.append_array(a[Mesh.ARRAY_BONES].slice(i * 4, i * 4 + 4))
		we.append_array(a[Mesh.ARRAY_WEIGHTS].slice(i * 4, i * 4 + 4))
	var t: Array = Shade.thin(Shade.triangles(mi.mesh, 0), 0.006, bo, we)
	print("character ", a[Mesh.ARRAY_INDEX].size() / 3, " -> ", t[1].size() / 3)
	out.set_meta("character", Shade.mesh(t[0], t[1], t[2], t[3]))
	for f in DirAccess.get_files_at("res://assets/guns"):
		if not f.ends_with(".glb"):
			continue
		var g: Node3D = load("res://assets/guns/" + f).instantiate()
		var by := {} # the part that moves as one -> its triangles, in its own space
		var n := 0
		for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			var x := Transform3D.IDENTITY
			var k: Node = m
			while k != g and not (String(k.name) in Weapons.MOVING):
				x = (k as Node3D).transform * x
				k = k.get_parent()
			var at := "." if k == g else String(g.get_path_to(k))
			for s in m.mesh.get_surface_count():
				var mat := m.mesh.surface_get_material(s) as BaseMaterial3D
				if mat and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
					continue
				var tr := Shade.triangles(m.mesh, s, x)
				n += tr.size() / 3
				var all: PackedVector3Array = by.get(at, PackedVector3Array())
				all.append_array(tr)
				by[at] = all
		var d := {}
		var left := 0
		for k: String in by:
			t = Shade.thin(by[k], 0.003)
			if t.size() > 0:
				d[k] = Shade.mesh(t[0], t[1])
				left += t[1].size() / 3
		out.set_meta("gun_" + f.get_basename(), d)
		print(f.get_basename(), " ", n, " -> ", left, " in ", d.size())
		g.free()
	print(ResourceSaver.save(out, "res://assets/shades.res", ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes("res://assets/shades.res").size())
	quit()
