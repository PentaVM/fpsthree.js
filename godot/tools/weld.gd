@tool
extends EditorScenePostImport
## Run by the editor as it imports assets/soldier.glb: what is painted with one material and moves
## with one skeleton is one mesh. His eleven pouches were eleven draws, for every lamp's part of
## the picture and again in the wet ground; no vertex moves, none is dropped.

func _post_import(scene: Node) -> Object:
	var by := {} # material, skin -> its meshes
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if m.name.begins_with("LOD_") or m.mesh.get_surface_count() != 1 or m.skin == null:
			continue
		var k := "%d %d %s" % [m.mesh.surface_get_material(0).get_instance_id(), m.skin.get_instance_id(), m.transform]
		if not by.has(k):
			by[k] = []
		by[k].append(m)
	for k: String in by:
		var ms: Array = by[k]
		if ms.size() < 2:
			continue
		var sum := []
		sum.resize(Mesh.ARRAY_MAX)
		var n := 0
		for m: MeshInstance3D in ms:
			var a := m.mesh.surface_get_arrays(0)
			for i in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				if a[i] == null:
					continue
				if sum[i] == null:
					sum[i] = a[i]
				else:
					sum[i].append_array(a[i])
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for i in ix.size():
				ix[i] += n
			if sum[Mesh.ARRAY_INDEX] == null:
				sum[Mesh.ARRAY_INDEX] = ix
			else:
				sum[Mesh.ARRAY_INDEX].append_array(ix)
			n += a[Mesh.ARRAY_VERTEX].size()
		var first: MeshInstance3D = ms[0]
		var rest := []
		var sk := first.get_node_or_null(first.skeleton) as Skeleton3D
		for i in first.skin.get_bind_count():
			var b := first.skin.get_bind_bone(i)
			if b < 0 and sk:
				b = sk.find_bone(first.skin.get_bind_name(i))
			rest.append(sk.get_bone_global_rest(b) * first.skin.get_bind_pose(i) if sk and b >= 0 else Transform3D.IDENTITY)
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, sum, [], {}, first.mesh.surface_get_material(0), first.mesh.surface_get_material(0).resource_name)
		im.generate_lods(25.0, 0.0, rest)
		var out := im.get_mesh()
		out.resource_name = first.mesh.resource_name
		first.mesh = out
		for i in range(1, ms.size()):
			ms[i].get_parent().remove_child(ms[i])
			ms[i].free()
		print("weld: %s, %d in one, %d triangles, %d vertices" % [first.name, ms.size(), sum[Mesh.ARRAY_INDEX].size() / 3, n])
	return scene
