extends SceneTree
## The yard as the wet ground's mirror draws it: world/mirror.scn. What the mirror shows is smeared
## over a tenth of the picture and more and stirred by the rain, so there the four hundred still
## pieces are a dozen: every container a box of four sides with its paint, the rest in the fewest
## triangles that hold it to four centimetres, and all lit by one shader (mirror_yard.gdshader).
##   (needs a graphics driver) godot --path godot -s tools/bake_mirror.gd

const STILL := 1 << 20
const CELL := 70.0
const HOLD := [0.04, 0.12, 0.35, 1.0] # metres: true to the first; and from afar to the others
const SMALL := [0.3, 0.5, 1.0, 2.0] # and what is less than this across and half as wide is left out
const THIN := [0.05, 0.08, 0.15, 0.3] # and what is no thicker
const TALL := 2.896
const HALF := 1.219

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var a := PackedVector2Array() # metal, rough
	var b := PackedVector2Array() # where on a container's side
	var own := PackedFloat32Array() # its number, its line, its rust, half its length
	var ix := PackedInt32Array()
	var far := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]

var parts := {}

func _part(at: Vector3, box: bool) -> Part:
	var k := Vector3i(floori(at.x / CELL), floori(at.z / CELL), int(box))
	if not parts.has(k):
		parts[k] = Part.new()
	return parts[k]

func _initialize() -> void:
	var w: Node3D = (load("res://world/world.scn") as PackedScene).instantiate()
	var boxes := {}
	var kept := 0
	var all := 0
	for g: Node in w.get_children():
		if not g is GeometryInstance3D or not (g.layers & STILL) or g.name == "First":
			continue
		var m: Material = g.material_override
		if g is MultiMeshInstance3D and g.multimesh.use_custom_data:
			for i in g.multimesh.instance_count:
				var t: Transform3D = g.transform * g.multimesh.get_instance_transform(i)
				var id := Vector3i((t.origin * 20.0).round())
				if not boxes.has(id):
					boxes[id] = [t, g.multimesh.get_instance_color(i), g.multimesh.get_instance_custom_data(i), float(m.get_shader_parameter("len")) * 0.5, "reefer" in m.shader.resource_path]
			continue
		if g is MultiMeshInstance3D:
			for i in g.multimesh.instance_count:
				_rest(g.multimesh.mesh, g.transform * g.multimesh.get_instance_transform(i), m)
			continue
		var r := _rest(g.mesh, g.transform, m)
		all += r.x
		kept += r.y
	print("the rest: %d triangles of %d" % [kept, all])
	_boxes(boxes)
	var out := Node3D.new()
	out.name = "MirrorYard"
	var mats := []
	for box in 2:
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/mirror_yard.gdshader")
		m.set_shader_parameter("boxes", box == 1)
		mats.append(m)
	var tris := 0
	for k: Vector3i in parts:
		var p: Part = parts[k]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p.v
		arr[Mesh.ARRAY_NORMAL] = p.n
		arr[Mesh.ARRAY_COLOR] = p.c
		arr[Mesh.ARRAY_TEX_UV] = p.a
		arr[Mesh.ARRAY_INDEX] = p.ix
		var f := 0
		if k.z:
			arr[Mesh.ARRAY_TEX_UV2] = p.b
			arr[Mesh.ARRAY_CUSTOM0] = p.own
			f = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var me := ArrayMesh.new()
		var lods := {}
		if not k.z:
			for i in 3:
				if p.far[i].size() < p.ix.size() * 0.8 and not p.far[i].is_empty():
					lods[float(HOLD[i + 1])] = p.far[i]
		print("  ", k, " ", p.ix.size() / 3, " ", lods.values().map(func(x: PackedInt32Array) -> int: return x.size() / 3))
		me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods, f)
		tris += p.ix.size() / 3
		var mi := MeshInstance3D.new()
		mi.name = "M%d" % out.get_child_count()
		mi.mesh = me
		mi.material_override = mats[k.z]
		mi.layers = Floods.PROXY
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mi)
		mi.owner = out
	var ps := PackedScene.new()
	ps.pack(out)
	print("mirror: %d pieces, %d triangles, save %d" % [parts.size(), tris, ResourceSaver.save(ps, "res://world/mirror.scn", ResourceSaver.FLAG_COMPRESS)])
	quit()

func _boxes(all: Dictionary) -> void:
	var near := {} # cells -> the boxes in them
	for id: Vector3i in all:
		var o: Vector3 = all[id][0].origin
		var k := Vector2i(floori(o.x / 14.0), floori(o.z / 14.0))
		if not near.has(k):
			near[k] = []
		near[k].append([all[id][0].affine_inverse(), all[id][3]])
	var sides := 0
	for id: Vector3i in all:
		var t: Transform3D = all[id][0]
		var h: float = all[id][3]
		var custom: Color = all[id][2]
		var open := Doors.AT.any(func(a: Vector3) -> bool: return Vector2(a.x - t.origin.x, a.z - t.origin.z).length() < 1.0 and t.origin.y < 1.0)
		# (each side: its way, the way along it, half that, half the other)
		for s in [[Vector3(0, 0, 1), Vector3(1, 0, 0), h, HALF], [Vector3(0, 0, -1), Vector3(-1, 0, 0), h, HALF], [Vector3(1, 0, 0), Vector3(0, 0, -1), HALF, h], [Vector3(-1, 0, 0), Vector3(0, 0, 1), HALF, h], [Vector3(0, -1, 0), Vector3(1, 0, 0), h, 0.0]]:
			var n: Vector3 = s[0]
			var u: Vector3 = s[1]
			if open and absf(n.x) > 0.5 or n.y < 0.0 and t.origin.y < 0.5:
				continue
			var seen := false
			for a: float in [-0.8, 0.0, 0.8]:
				for b: float in [0.2, 0.8]:
					var q: Vector3 = t * (u * a * s[2] + (Vector3(0, -0.1, (b * 2.0 - 1.0) * HALF) if n.y < 0.0 else n * (s[3] + 0.1) + Vector3(0, b * TALL, 0)))
					var hid := false
					var c := Vector2i(floori(q.x / 14.0), floori(q.z / 14.0))
					for i in range(-1, 2):
						for j in range(-1, 2):
							for o: Array in near.get(c + Vector2i(i, j), []):
								var l: Vector3 = o[0] * q
								if absf(l.x) < o[1] and absf(l.z) < HALF and l.y > 0.0 and l.y < TALL:
									hid = true
									break
					seen = seen or not hid
			if not seen:
				continue
			sides += 1
			var p := _part(t.origin, true)
			var at := p.v.size()
			for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
				p.v.append(t * (u * c.x * s[2] + (Vector3(0, 0, (c.y * 2.0 - 1.0) * -HALF) if n.y < 0.0 else n * s[3] + Vector3(0, c.y * TALL, 0))))
				p.n.append(t.basis.orthonormalized() * n)
				p.c.append((all[id][1] as Color).linear_to_srgb())
				p.a.append(Vector2(0.0, 0.5 if all[id][4] else 0.62))
				p.b.append(Vector2(c.x * s[2], c.y * TALL))
				p.own.append_array([custom.r, custom.g if absf(n.z) > 0.5 else -1.0, custom.b, h if absf(n.z) > 0.5 else -h])
			p.ix.append_array([at, at + 2, at + 1, at, at + 3, at + 2])
	print("containers: %d, %d sides" % [all.size(), sides])

## Its triangles in four forms, each true to HOLD, part by part (a crane is thousands that only touch).
func _forms(v: PackedVector3Array, ix: PackedInt32Array) -> Array:
	var at := {}
	var up := PackedInt32Array()
	var id := PackedInt32Array()
	up.resize(v.size())
	id.resize(v.size())
	for i in v.size():
		up[i] = i
		var k := Vector3i((v[i] * 500.0).round())
		if not at.has(k):
			at[k] = i
		id[i] = at[k]
	for i in range(0, ix.size(), 3):
		var r := id[ix[i]]
		while up[r] != r:
			r = up[r]
		for j in [1, 2]:
			var q := id[ix[i + j]]
			while up[q] != q:
				up[q] = up[up[q]]
				q = up[q]
			up[q] = r
	var each := {}
	for i in range(0, ix.size(), 3):
		var r := id[ix[i]]
		while up[r] != r:
			r = up[r]
		if not each.has(r):
			each[r] = PackedInt32Array()
		each[r].append_array([ix[i], ix[i + 1], ix[i + 2]])
	var out := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for r: int in each:
		var mine: PackedInt32Array = each[r]
		var box := AABB(v[mine[0]], Vector3.ZERO)
		for i in mine:
			box = box.expand(v[i])
		var d := [box.size.x, box.size.y, box.size.z]
		d.sort()
		var st: SurfaceTool = null
		if mine.size() > 36:
			var to := {}
			var back := PackedInt32Array()
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in mine:
				if not to.has(id[i]):
					to[id[i]] = back.size()
					back.append(i)
					st.add_vertex(v[i])
			for i in mine:
				st.add_index(to[id[i]])
			st.set_meta("back", back)
		for f in 4:
			if d[1] < THIN[f] or (d[2] < SMALL[f] and d[1] < SMALL[f] * 0.6):
				continue
			if st:
				var back: PackedInt32Array = st.get_meta("back")
				var got := st.generate_lod(HOLD[f] / maxf(d[2], 0.01), 36)
				if got.is_empty(): # (nothing would be left of it)
					out[f].append_array(mine)
				for i in got:
					out[f].append(back[i])
			else:
				out[f].append_array(mine)
	return out

## All the other pieces.
func _rest(me: Mesh, t: Transform3D, m: Material) -> Vector2i:
	var got := Vector2i.ZERO
	var basis := t.basis.orthonormalized()
	for s in me.get_surface_count():
		var arr := me.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		got.x += ix.size() / 3
		var forms := _forms(v, ix)
		got.y += forms[0].size() / 3
		var paint := Color.WHITE
		var mr := Vector2(0, 0.6)
		var vc = null
		var pairs = null
		if m is StandardMaterial3D:
			paint = m.albedo_color
			mr = Vector2(m.metallic, m.roughness)
			if m.vertex_color_use_as_albedo:
				vc = arr[Mesh.ARRAY_COLOR]
		elif m is ShaderMaterial:
			if m.get_shader_parameter("melded"):
				vc = arr[Mesh.ARRAY_COLOR]
				pairs = arr[Mesh.ARRAY_TEX_UV]
			else:
				paint = m.get_shader_parameter("color")
				mr = Vector2(m.get_shader_parameter("metal"), m.get_shader_parameter("rough"))
				if m.get_shader_parameter("has_map"):
					var im: Image = (m.get_shader_parameter("map") as Texture2D).get_image()
					if im.is_compressed():
						im.decompress()
					im.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
					paint = (paint.srgb_to_linear() * im.get_pixel(0, 0).srgb_to_linear()).linear_to_srgb()
		var srgb: bool = not (m is StandardMaterial3D and vc != null and not m.vertex_color_is_srgb)
		var to := {}
		for f in 4:
			ix = forms[f]
			for i in ix.size():
				var k := ix[i]
				var p := _part(t * v[ix[i - i % 3]], false)
				var key := [p, k]
				if not to.has(key):
					to[key] = p.v.size()
					p.v.append(t * v[k])
					p.n.append(basis * nn[k])
					var c: Color = vc[k] if vc != null else paint
					p.c.append(c if srgb else c.linear_to_srgb())
					p.a.append(pairs[k] if pairs != null else mr)
				if f:
					p.far[f - 1].append(to[key])
				else:
					p.ix.append(to[key])
	return got
