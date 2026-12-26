extends SceneTree
## From how far off each picture of a migrated map is still seen as fine as it is made: scripts/near.gd goes by it.
## The complete project, headless:   godot --headless --path . -s tools/near.gd -- forest hospital
## Leaves maps/<id>/near.res, of whose names tools/near.py makes the small ones.
##   names  the pictures; side: how many texels the short side of each has; cut: how many times smaller its small
##          one is (0: it is never to be small)
##   sets   for each set of pictures looked up alike on the same things: how many pictures, which, how many rows
##   rows   seven to each thing they are on: its middle, its half sizes, and how many texels that short side is to
##          have a metre from it, where a point of the screen is one radian wide (less by as much as both are more)
##   who    for each row, which of the map's pieces it is, as scripts/seen.gd counts them (-1: none of those)

const SMALL := 128
const SIDE := 1.6 # (what is at the picture's corner is nearer to its plane than to the eye)
# what each is looked up by: "uv", or by the world with the lookups' scales; "" never small
const BY_WORLD := ["tri1", "tri2", "paint", "soil"]

func _init() -> void:
	for id in OS.get_cmdline_user_args():
		_map(id)
	quit()

func _map(id: String) -> void:
	var w: Node3D = (load("res://maps/%s/map.scn" % id) as PackedScene).instantiate()
	var names := PackedStringArray()
	var side := PackedInt32Array()
	var cut := PackedInt32Array()
	var known := {} # path -> its number
	var sets := {} # the pictures' numbers and their texels -> their rows
	var never := {}
	var fine := {} # [mesh, surface] -> how much uv there is to a metre of it, at the least
	var t0 := Time.get_ticks_msec()
	var herds: Array[AABB] = []
	var all := Seen.pieces(w)
	var piece := {}
	for i in all.size():
		piece[all[i]] = i
	var ones := {} # as the rows of each set: which piece
	for g: GeometryInstance3D in w.find_children("*", "GeometryInstance3D", true, false):
		var mi := g as MeshInstance3D
		var mm := g as MultiMeshInstance3D
		var me: Mesh = mi.mesh if mi else (mm.multimesh.mesh if mm else null)
		if me == null or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var x := Seen.whole(g, w)
		var big := x.basis.get_scale().abs()
		var grown := maxf(big.x, maxf(big.y, big.z))
		var box := AABB()
		if mm:
			var most := 0.0
			for t in _herd(mm.multimesh):
				var s := t.basis.get_scale().abs()
				most = maxf(most, maxf(s.x, maxf(s.y, s.z)))
				box = t * me.get_aabb() if box.size == Vector3.ZERO else box.merge(t * me.get_aabb())
			grown *= most
			herds.append(box)
		else:
			box = mi.get_aabb()
		box = x * box
		if box.size == Vector3.ZERO:
			push_error("nowhere: " + g.name)
		for i in me.get_surface_count():
			var m := (mi.get_active_material(i) if mi else me.surface_get_material(i))
			if m == null:
				continue
			var key := [me, i]
			if not fine.has(key):
				fine[key] = _uv(me, i)
			var uv: float = fine[key] / maxf(grown, 0.0001)
			var by := {} # uv to a metre -> the pictures looked up at it
			for q: Array in _pictures(m):
				var path: String = q[1].resource_path
				if not path.begins_with("res://maps/"):
					continue
				if not known.has(path):
					known[path] = names.size()
					names.append(path)
					var s := Vector2i(q[1].get_width(), q[1].get_height())
					var k := maxi(s.x, s.y) / SMALL
					side.append(mini(s.x, s.y))
					cut.append(k if k > 1 and mini(s.x, s.y) % k == 0 and mini(s.x, s.y) / k >= 4 else 0)
				var n: int = known[path]
				var at := _scale(m, q[0], uv)
				if at <= 0.0:
					never[n] = true
				elif cut[n] > 0:
					by.get_or_add(snappedf(at, 0.0001), []).append(n)
			for at: float in by:
				var who: Array = by[at]
				who.sort()
				var row: PackedFloat32Array = sets.get_or_add(who, PackedFloat32Array())
				var c := box.get_center()
				var h := box.size * 0.5
				row.append_array([c.x, c.y, c.z, h.x, h.y, h.z, SIDE / at])
				sets[who] = row
				var one: PackedInt32Array = ones.get_or_add(who, PackedInt32Array())
				one.append(piece.get(g, -1))
				ones[who] = one
	for n: int in never:
		cut[n] = 0
	var o := Resource.new()
	var list := PackedInt32Array()
	var rows := PackedFloat32Array()
	var which := PackedInt32Array()
	for who: Array in sets:
		var live := who.filter(func(n: int) -> bool: return cut[n] > 0)
		if live.is_empty():
			continue
		list.append(live.size())
		for n: int in live:
			list.append(n)
		list.append(sets[who].size() / 7)
		rows.append_array(sets[who])
		which.append_array(ones[who])
	o.set_meta("names", names)
	o.set_meta("side", side)
	o.set_meta("cut", cut)
	o.set_meta("sets", list)
	o.set_meta("rows", rows)
	o.set_meta("who", which)
	var e := ResourceSaver.save(o, "res://maps/%s/near.res" % id, ResourceSaver.FLAG_COMPRESS)
	var j := FileAccess.open("res://maps/%s/near.json" % id, FileAccess.WRITE)
	j.store_string(JSON.stringify({"names": names, "side": side, "cut": cut, "sets": list, "rows": rows}))
	print("NEAR %s: %d pictures, %d of them never small, %d sets, %d rows, %s, %d ms" % [id, names.size(), cut.count(0), sets.size(), rows.size() / 7, error_string(e), Time.get_ticks_msec() - t0])
	if not herds.is_empty(): # (all in the same place: not to be believed)
		var all_of := herds[0]
		for h in herds:
			all_of = all_of.merge(h)
		print("     %d herds, over %s" % [herds.size(), all_of.size])
	w.free()

## Where each of a herd is, from the numbers themselves (without a screen the engine says that all are in the middle of the map).
static func _herd(m: MultiMesh) -> Array[Transform3D]:
	var o: Array[Transform3D] = []
	var b := m.buffer
	var n := 12 + 4 * int(m.use_colors) + 4 * int(m.use_custom_data)
	if m.transform_format != MultiMesh.TRANSFORM_3D or b.size() != m.instance_count * n:
		push_error("a herd without its numbers")
		return o
	for i in range(0, b.size(), n):
		o.append(Transform3D(Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]), Vector3(b[i + 2], b[i + 6], b[i + 10]), Vector3(b[i + 3], b[i + 7], b[i + 11])))
	return o

## The pictures a material has: [by what name, which].
static func _pictures(m: Material) -> Array:
	var o := []
	if m is ShaderMaterial and m.shader:
		for u: Dictionary in m.shader.get_shader_uniform_list():
			var t: Variant = m.get_shader_parameter(u["name"])
			if t is Texture2D:
				o.append([u["name"], t])
	elif m is BaseMaterial3D:
		for u in Near.PLAIN:
			var t := m.get(u) as Texture2D
			if t:
				o.append([u, t])
	return o

## How much of a picture there is to a metre of the thing, by what this material's shader does with it (0: not told).
func _scale(m: Material, n: String, uv: float) -> float:
	if m is BaseMaterial3D:
		return uv * minf(absf(m.uv1_scale.x), absf(m.uv1_scale.y)) if not m.uv1_triplanar else 0.0
	var code: String = m.shader.code
	var land: bool = m.shader.resource_path.ends_with("land.gdshader")
	if land:
		return 0.0 if n in ["t_b", "t_b1"] else uv # (these two are laid over all of it as well, very large)
	if n.begins_with("t_moss"):
		var k: Vector4 = m.get_shader_parameter("moss")
		return uv * k.x if k.w > 0.5 else k.x
	if n == "t_mask":
		if not code.contains("blend.gdshaderinc"):
			return 0.0
		var o := uv
		for q: String in BY_WORLD:
			var k: Variant = m.get_shader_parameter(q)
			if k is Vector4 and k.z > 0.0:
				o = minf(o, 0.5 * k.z)
		return o
	if n == "t_o" and m.get_shader_parameter("dirt_k") is Vector4:
		return uv * minf(1.0, (m.get_shader_parameter("dirt_k") as Vector4).x * 1.7)
	if n in ["t_b", "t_n", "t_o", "t_e", "t_b1", "t_n1", "t_o1", "t_b2", "t_n2", "t_o2", "t_b3", "t_n3", "t_crack", "t_dirt"]:
		return uv
	return 0.0

## The uv to a metre of a mesh's own space, along the way it has least: all but a twentieth of it has more.
static func _uv(me: Mesh, s: int) -> float:
	var a := me.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var t: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
	if t.is_empty():
		return 0.0
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range(v.size()))
	var n := ix.size() / 3
	var step := maxi(1, n / 1500)
	var got := []
	var all := 0.0
	for f in range(0, n, step):
		var p := v[ix[f * 3]]
		var e1 := v[ix[f * 3 + 1]] - p
		var e2 := v[ix[f * 3 + 2]] - p
		var l := e1.length()
		var area := e1.cross(e2).length()
		if l < 1e-6 or area < 1e-9:
			continue
		var q := t[ix[f * 3]]
		var d1 := t[ix[f * 3 + 1]] - q
		var d2 := t[ix[f * 3 + 2]] - q
		var jx := d1 / l
		var jy := (d2 - jx * (e1.dot(e2) / l)) / (area / l)
		var e := jx.length_squared() + jy.length_squared()
		var det := jx.cross(jy)
		got.append([sqrt(maxf(0.0, (e - sqrt(maxf(0.0, e * e - 4.0 * det * det))) * 0.5)), area])
		all += area
	got.sort_custom(func(a1: Array, b1: Array) -> bool: return a1[0] < b1[0])
	var sum := 0.0
	for g: Array in got:
		sum += g[1]
		if sum >= all * 0.05:
			return maxf(g[0], 0.0)
	return 0.0
