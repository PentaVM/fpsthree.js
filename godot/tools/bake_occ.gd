extends SceneTree
## What stands in the way of the eye, for the engine to leave out what is behind it: the large faces of
## everything solid that never moves, as one mesh nobody sees. Only real faces go in, so nothing that could
## be seen is ever left out. (Not the yard: its pieces are few and large and its stacks are drawn first
## as it is; there it saved three draws in a hundred and cost the processor more.)
##   (needs a graphics driver) godot --path godot -s tools/bake_occ.gd -- [hospital,forest]

const MAPS := {"hospital": ["res://maps/hospital/map.scn", "res://maps/hospital/occ.res"], "forest": ["res://maps/forest/map.scn", "res://maps/forest/occ.res"]}
var at := PackedVector3Array()
var ids := PackedInt32Array()
var same := {}

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for m: String in (a[0].split(",") if a else MAPS.keys()):
		at.clear()
		ids.clear()
		same.clear()
		var w: Node = load(MAPS[m][0]).instantiate()
		var left := {}
		# (what throws the shadows is all that is solid, joined, in the largest faces there are: tools/unreal/thin.py)
		var from: Node = w.get_node("Shades") if w.has_node("Shades") else w
		for n: Node in from.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			var me: Mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh else null)
			if not me or (g is MeshInstance3D and g.skin) or not g.visible or g.transparency > 0.0 or (from == w and g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY):
				continue
			var base := _whole(g, w)
			var ts: Array[Transform3D] = []
			if g is MultiMeshInstance3D:
				for i in g.multimesh.instance_count:
					ts.append(base * g.multimesh.get_instance_transform(i))
			else:
				ts.append(base)
			for s in me.get_surface_count():
				var mt: Material = g.material_override
				if not mt and g is MeshInstance3D:
					mt = g.get_active_material(s)
				if not mt:
					mt = me.surface_get_material(s)
				if not _solid(mt) or (me is ArrayMesh and me.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES):
					var k: String = (mt.shader.resource_path.get_file() if mt is ShaderMaterial else str(mt))
					left[k] = int(left.get(k, 0)) + 1
					continue
				_add(me.surface_get_arrays(s), ts)
		print(m, "  corners %d, faces %d; not solid: %s" % [at.size(), ids.size() / 3, left])
		var o := ArrayOccluder3D.new()
		o.set_arrays(at, ids)
		print("save ", ResourceSaver.save(o, MAPS[m][1], ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(MAPS[m][1]).size())
		w.free()
	quit()

func _whole(n: Node3D, top: Node) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p and p != top:
		if p is Node3D:
			t = p.transform * t
		p = p.get_parent()
	return (top as Node3D).transform * t if top is Node3D else t

## Whether nothing shows through it: no holes cut in it, no glass, nothing its shader moves.
func _solid(m: Material) -> bool:
	if m is BaseMaterial3D:
		return m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	if m is ShaderMaterial and m.shader:
		if m.get_shader_parameter("cut") == true or m.has_meta("cut"):
			return false
		var c := _code(m.shader)
		if "shaders/map/" in m.shader.resource_path + m.shader.code:
			return not ("#define CUT" in c or "#define SWAY" in c or m.shader.resource_path.get_file().get_basename() in ["alpha", "glass", "night", "tube"])
		return not ("discard" in c or "ALPHA" in c or "VERTEX =" in c or "VERTEX +=" in c or "VERTEX.y" in c or "POSITION =" in c)
	return false

var _codes := {}
func _code(s: Shader) -> String:
	if not _codes.has(s):
		var c := s.code
		var r := RegEx.create_from_string("//[^\n]*")
		if not "shaders/map/" in s.resource_path + c:
			for q in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(c):
				c += FileAccess.get_file_as_string(q.get_string(1) if q.get_string(1).begins_with("res:") else s.resource_path.get_base_dir().path_join(q.get_string(1)))
		_codes[s] = r.sub(c, "", true)
	return _codes[s]

func _add(a: Array, ts: Array[Transform3D]) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
	var top := 0.0
	for t in ts:
		var c := t.basis.get_scale()
		top = maxf(top, maxf(c.x, maxf(c.y, c.z)))
	var big := PackedVector3Array() # (those that are large in the largest of its places)
	for i in range(0, ix.size() - 2, 3):
		var p := v[ix[i]]
		var q := v[ix[i + 1]]
		var r := v[ix[i + 2]]
		var far := maxf(p.distance_squared_to(q), maxf(q.distance_squared_to(r), r.distance_squared_to(p)))
		if far * top * top < 0.36 or (q - p).cross(r - p).length() * 0.5 * top * top < 0.012:
			continue
		big.append(p)
		big.append(q)
		big.append(r)
	if big.is_empty():
		return
	for t in ts:
		for i in range(0, big.size(), 3):
			for k in 3:
				ids.append(_corner(t * big[i + k]))

func _corner(p: Vector3) -> int:
	var k := Vector3i((p * 500.0).round())
	if not same.has(k):
		same[k] = at.size()
		at.append(p)
	return same[k]
