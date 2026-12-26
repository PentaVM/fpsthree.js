extends SceneTree
## A forest's trees and bushes from afar. The engine's lighter orders end at a thousand triangles a tree, that forty metres
## away stands in sixty points, and there are hundreds in sight: more corners than points. Here each leaf (a card of five or
## six triangles) becomes two triangles with the same picture, and the further they are the fewer there are, spread evenly
## over the crown, and the larger, so that they cover as much; the wood (tools/lods/lods.cpp) loses its twigs once they are
## a seventh of a point thick. The engine's orders for leaves, that made bare trees and lumps of bushes, are not used where
## there are these: near by each leaf is as it was made, then flat once its bend is no more than two points, the straighter half first.
##   (needs a graphics driver) godot --path godot -s tools/far_trees.gd -- <lods> <a folder to work in> <scene>
const SHARE := 0.6 # (as in tools/true_lods.gd; and these are drawn with a lod_bias of 0.6)
const LEVELS := [[1, 0.0], [2, 0.13], [4, 0.23], [8, 0.36], [16, 0.55], [32, 0.8]] # one leaf in so many, from where a point is so much of a leaf's size

func _initialize() -> void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var a := OS.get_cmdline_user_args()
	var w := (load(a[2]) as PackedScene).instantiate()
	var meshes: Array[ArrayMesh] = []
	for g in w.get_node("Still").get_children():
		if g is MultiMeshInstance3D and g.multimesh and not meshes.has(g.multimesh.mesh):
			meshes.append(g.multimesh.mesh)
	# the wood
	var wood := []
	for m in meshes:
		for s in m.get_surface_count():
			if not _leaf(m, s) and m.surface_get_array_index_len(s) >= 900:
				wood.append([m, s])
	var f := FileAccess.open(a[1] + "/lods.in", FileAccess.WRITE)
	f.store_32(wood.size())
	for j in wood:
		var x: Array = j[0].surface_get_arrays(j[1])
		f.store_32(x[0].size())
		f.store_buffer(x[0].to_byte_array())
		f.store_buffer(x[1].to_byte_array())
		var c := PackedByteArray()
		c.resize(x[0].size() * 16)
		f.store_buffer(c)
		f.store_32(x[Mesh.ARRAY_INDEX].size())
		f.store_buffer(x[Mesh.ARRAY_INDEX].to_byte_array())
		f.store_32(2)
	f.close()
	OS.execute(a[0], [a[1] + "/lods.in", a[1] + "/lods.out"])
	var r := FileAccess.open(a[1] + "/lods.out", FileAccess.READ)
	var far := {}
	for j in wood:
		r.get_buffer(r.get_32() * 4) # (the whole one stays in its own order)
		var few := {}
		for k in r.get_32():
			var e := r.get_float()
			few[e / SHARE] = r.get_buffer(r.get_32() * 4).to_int32_array()
		far[str(j)] = [few, r.get_buffer(r.get_32() * 4).to_int32_array()]
	var was := 0
	var now := 0
	for m in meshes:
		var all := []
		for s in m.get_surface_count():
			var x := m.surface_get_arrays(s)
			var lods := _had(m, s)
			var least: int = lods.values().reduce(func(b: int, l: PackedInt32Array) -> int: return mini(b, l.size()), x[Mesh.ARRAY_INDEX].size())
			var longest: float = lods.keys().reduce(func(b: float, e: float) -> float: return maxf(b, e), 0.0)
			was += least
			var add := {}
			if _leaf(m, s):
				add = _crown(x)
				if add.is_empty(): # (few leaves: the engine's, from twice as far)
					for e: float in lods.keys():
						add[e * 2.0] = lods[e]
				lods = {}
				least = x[Mesh.ARRAY_INDEX].size()
				longest = 0.0
			elif far.has(str([m, s])):
				add = far[str([m, s])][0]
				_more(x, far[str([m, s])][1])
			var ks := add.keys()
			ks.sort()
			for i in ks.size():
				var e: float = ks[i]
				if add[e].size() < least * 0.72 and not (_leaf(m, s) and i + 1 < ks.size() and ks[i + 1] < e * 1.3 and add[ks[i + 1]].size() < add[e].size() * 0.72): # (nor two so close to one another)
					least = add[e].size()
					longest = maxf(e, longest * 1.05)
					lods[longest] = add[e]
			now += least
			_only(x, lods, m.surface_get_array_len(s))
			all.append([x, lods, m.surface_get_format(s) & ~Mesh.ARRAY_FORMAT_INDEX, m.surface_get_material(s), m.surface_get_name(s)])
			print("%6d %s  %s" % [x[Mesh.ARRAY_INDEX].size() / 3, "leaf" if _leaf(m, s) else "wood", " ".join(lods.keys().map(func(e: float) -> String: return "%.2f:%d" % [e, lods[e].size() / 3]))])
		var box := m.get_aabb()
		m.clear_surfaces()
		for x in all:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, x[0], [], x[1], x[2])
			m.surface_set_material(m.get_surface_count() - 1, x[3])
			m.surface_set_name(m.get_surface_count() - 1, x[4])
		load("res://tools/true_lods.gd").dark(m)
		assert(m.get_aabb().is_equal_approx(box))
	print("%d meshes; the least of each together: %d triangles, now %d" % [meshes.size(), was / 3, now / 3])
	var out := PackedScene.new()
	out.pack(w)
	var to: String = a[2].get_basename() + "_true." + a[2].get_extension()
	print("saved ", ResourceSaver.save(out, to, ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes(to).size(), " from ", FileAccess.get_file_as_bytes(a[2]).size())
	w.free()
	quit()

static func _leaf(m: ArrayMesh, s: int) -> bool:
	return (m.surface_get_material(s) as ShaderMaterial).shader.code.contains("#define CUT")

## The engine's own, as add_surface_from_arrays takes them.
static func _had(m: ArrayMesh, s: int) -> Dictionary:
	var o := {}
	var wide := 4 if m.surface_get_array_len(s) > 65536 else 2
	for x: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), s).get("lods", []):
		var ix := PackedInt32Array()
		var b: PackedByteArray = x["index_data"]
		for i in b.size() / wide:
			ix.append(b.decode_u32(i * 4) if wide == 4 else b.decode_u16(i * 2))
		o[float(x["edge_length"])] = ix
	return o

## Without the new corners that no order has.
static func _only(x: Array, lods: Dictionary, first: int) -> void:
	var had: int = x[0].size()
	var to := PackedInt32Array()
	to.resize(had)
	for i in first:
		to[i] = 1
	for l: PackedInt32Array in [x[Mesh.ARRAY_INDEX]] + lods.values():
		for i in l:
			to[i] = 1
	var stay := PackedInt32Array()
	for i in had:
		if to[i]:
			to[i] = stay.size()
			stay.append(i)
	if stay.size() == had:
		return
	for k in Mesh.ARRAY_INDEX:
		if x[k] == null:
			continue
		var size: int = x[k].size() / had
		var o: Variant = x[k].slice(0, 0)
		for i in stay:
			for c in size:
				o.append(x[k][i * size + c])
		x[k] = o
	for i in x[Mesh.ARRAY_INDEX].size():
		x[Mesh.ARRAY_INDEX][i] = to[x[Mesh.ARRAY_INDEX][i]]
	for e: float in lods:
		var l: PackedInt32Array = lods[e]
		for i in l.size():
			l[i] = to[l[i]]
		lods[e] = l

## Corners more: each with the place of one and the looks of another.
static func _more(x: Array, more: PackedInt32Array) -> void:
	var had: int = x[0].size()
	for k in Mesh.ARRAY_INDEX:
		if x[k] == null:
			continue
		var size: int = x[k].size() / had
		for q in range(0 if k == Mesh.ARRAY_VERTEX else 1, more.size(), 2):
			for i in size:
				x[k].append(x[k][more[q] * size + i])

static func _crown(x: Array) -> Dictionary:
	var v: PackedVector3Array = x[0]
	var uv: PackedVector2Array = x[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = x[Mesh.ARRAY_INDEX]
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	# the leaves: what hangs together
	var up := PackedInt32Array(range(v.size()))
	for t in range(0, ix.size(), 3):
		var i := _root(up, ix[t])
		up[_root(up, ix[t + 1])] = i
		up[_root(up, ix[t + 2])] = i
	var leaves := {}
	for t in range(0, ix.size(), 3):
		var i := _root(up, ix[t])
		if not leaves.has(i):
			leaves[i] = [{}, 0.0, []]
		for k in 3:
			leaves[i][0][ix[t + k]] = true
			leaves[i][2].append(ix[t + k])
		leaves[i][1] += (v[ix[t + 1]] - v[ix[t]]).cross(v[ix[t + 2]] - v[ix[t]]).length() * 0.5
	# each as a flat one with the same picture
	var cards := []
	var sizes := []
	var bends := []
	for l in leaves.values():
		var q: Array = l[0].keys()
		var mp := Vector3.ZERO
		var mu := Vector2.ZERO
		var lo := uv[q[0]]
		var hi := lo
		for i: int in q:
			mp += v[i] / q.size()
			mu += uv[i] / q.size()
			lo = lo.min(uv[i])
			hi = hi.max(uv[i])
		var uu := 0.0
		var uw := 0.0
		var ww := 0.0
		var pu := Vector3.ZERO
		var pw := Vector3.ZERO
		for i: int in q:
			var d := uv[i] - mu
			uu += d.x * d.x
			uw += d.x * d.y
			ww += d.y * d.y
			pu += (v[i] - mp) * d.x
			pw += (v[i] - mp) * d.y
		var det := uu * ww - uw * uw
		if l[1] < 1e-7 or det < 1e-4 * uu * ww or det <= 0.0:
			continue
		var gu := (pu * ww - pw * uw) / det
		var gw := (pw * uu - pu * uw) / det
		var size := (gu * (hi.x - lo.x)).length() + (gw * (hi.y - lo.y)).length()
		var bend := 0.0
		for i: int in q:
			bend += v[i].distance_squared_to(mp + gu * (uv[i].x - mu.x) + gw * (uv[i].y - mu.y)) / q.size()
		bends.append(sqrt(bend))
		var tris: Array = l[2] if bend > 0.0 else []
		cards.append([mp + gu * ((lo.x + hi.x) * 0.5 - mu.x) + gw * ((lo.y + hi.y) * 0.5 - mu.y), gu * (hi.x - lo.x) * 0.5, gw * (hi.y - lo.y) * 0.5, lo, hi, l[1], q, sqrt(bend), tris])
		sizes.append(size * 0.5)
	if cards.size() < 24:
		return {}
	sizes.sort()
	bends.sort()
	var half: float = bends[bends.size() / 2]
	var bent: float = bends[bends.size() * 3 / 4] / SHARE / 2.0
	var typical: float = sizes[sizes.size() / 2]
	var all: float = cards.reduce(func(s: float, c: Array) -> float: return s + c[5], 0.0)
	# (in the order of a curve through all of the crown: one in four of them is one in four of each part of it)
	for c in cards:
		var p := Vector3i((c[0] - box.position) / box.size.clamp(Vector3.ONE * 1e-4, Vector3.INF) * 255.0)
		var z := 0
		for b in 8:
			z |= (p.x >> b & 1) << (b * 3) | (p.y >> b & 1) << (b * 3 + 1) | (p.z >> b & 1) << (b * 3 + 2)
		c.append(z)
	cards.sort_custom(func(p: Array, q: Array) -> bool: return p[9] < q[9])
	var o := {}
	for l in LEVELS:
		var some := []
		for i in range(l[0] / 2, cards.size(), l[0]):
			var best: Array = cards[i]
			for k in range(i - l[0] / 2, mini(i + l[0] / 2, cards.size())): # (the largest of its neighbours)
				if cards[k][5] > best[5]:
					best = cards[k]
			some.append(best)
		if some.size() < 12:
			break
		var kept: float = some.reduce(func(s: float, c: Array) -> float: return s + c[5], 0.0)
		var grow := clampf(pow(all / kept, 0.44), 1.0, 2.2)
		var t := PackedInt32Array()
		for c in some:
			var first: int = x[0].size()
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var at := Vector2(c[3].x if k.x < 0 else c[4].x, c[3].y if k.y < 0 else c[4].y)
				var like: int = c[6][0]
				for i: int in c[6]:
					if uv[i].distance_squared_to(at) < uv[like].distance_squared_to(at):
						like = i
				x[0].append((c[0] + (c[1] * k.x + c[2] * k.y) * grow).clamp(box.position, box.end))
				x[Mesh.ARRAY_NORMAL].append(x[Mesh.ARRAY_NORMAL][like])
				for i in 4:
					x[Mesh.ARRAY_TANGENT].append(x[Mesh.ARRAY_TANGENT][like * 4 + i])
				x[Mesh.ARRAY_TEX_UV].append(at)
			# (facing as the leaf did)
			var n: Vector3 = (c[1] as Vector3).cross(c[2])
			var was := Vector3.ZERO
			var has := {}
			for i: int in c[6]:
				has[i] = true
			was = _faces(v, c, ix, has)
			t.append_array([0, 1, 2, 0, 2, 3].map(func(i: int) -> int: return first + i) if n.dot(was) >= 0.0 else [0, 2, 1, 0, 3, 2].map(func(i: int) -> int: return first + i))
		if l[0] == 1: # (the straighter half first)
			var mix := PackedInt32Array()
			for i in some.size():
				mix.append_array(t.slice(i * 6, i * 6 + 6) if some[i][7] <= half or some[i][8].size() <= 6 else PackedInt32Array(some[i][8]))
			o[half / SHARE / 2.0] = mix
		o[maxf(typical * l[1], bent * (1.0 + 0.001 * l[0]))] = t
	return o

static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i

static var _of := {}
static func _faces(v: PackedVector3Array, c: Array, ix: PackedInt32Array, has: Dictionary) -> Vector3:
	# (c[1] × c[2] of a card whose triangles go round as its first one's do)
	if _of.get("ix") != ix:
		_of = {"ix": ix, "at": {}}
		for t in range(0, ix.size(), 3):
			for k in 3:
				if not _of["at"].has(ix[t + k]):
					_of["at"][ix[t + k]] = []
				_of["at"][ix[t + k]].append(t)
	var n := Vector3.ZERO
	for i: int in has:
		for t: int in _of["at"].get(i, []):
			n += (v[ix[t + 1]] - v[ix[t]]).cross(v[ix[t + 2]] - v[ix[t]])
	return n
