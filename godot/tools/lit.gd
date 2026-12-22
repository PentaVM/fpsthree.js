extends RefCounted
## Which floods light what (tools/bake_world.gd). Neither the floods nor the yard ever move, and most
## of it stands in the shade of most of them: each piece is told once which can reach it (what their
## maps of the yard see of it), and the others are not worked out there for nothing, pixel by pixel.
## (The lighter renderer takes no more than eight lamps a piece: the ground and the containers, one
## piece each, went without two of the ten.)

const STILL := 1 << 20 # the render layer of the yard's pieces, in place of the first
const FLOOD := 21 # the first of the floods' ten bits
const STEP := 0.45 # metres between the spots tried
const TILE := 4.0
const Shade := preload("res://tools/shade.gd")

const TEST := """#version 450
layout(local_size_x = 64) in;
struct S { vec4 p; vec4 n; };
struct L { mat4 view; vec4 k; vec4 at; }; // k: tangent, reach
layout(set = 0, binding = 0, std430) readonly buffer A { S s[]; };
layout(set = 0, binding = 1, std430) writeonly buffer B { uint o[]; };
layout(set = 0, binding = 2, std430) readonly buffer C { L l[]; };
layout(set = 0, binding = 3) uniform sampler2DArray maps;
layout(push_constant) uniform P { uint n; uint lamps; float r; float pad; } p;
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= p.n) return;
	uint got = 0u;
	int size = textureSize(maps, 0).x;
	for (uint k = 0u; k < p.lamps; k++) {
		vec3 to = l[k].at.xyz - s[i].p.xyz;
		if (length(to) > l[k].k.y + p.r) continue;
		if (s[i].n.w > 0.5 && dot(normalize(to), s[i].n.xyz) < -0.15) continue; // (its back to it)
		vec3 v = (l[k].view * vec4(s[i].p.xyz, 1.0)).xyz;
		float d = -v.z;
		if (d < 0.05) continue;
		vec2 q = v.xy / (d * l[k].k.x);
		float r = p.r / (d * l[k].k.x);
		if (length(q) > 1.0 + r) continue;
		vec2 c = (vec2(q.x, -q.y) * 0.5 + 0.5) * float(size);
		int w = int(ceil(r * 0.5 * float(size))) + 3; // (and the edge the shadow is softened by)
		bool lit = false;
		for (int y = -w; y <= w && !lit; y++) for (int x = -w; x <= w; x++) {
			ivec2 t = ivec2(floor(c)) + ivec2(x, y);
			if (t.x < 0 || t.y < 0 || t.x >= size || t.y >= size) continue;
			if (texelFetch(maps, ivec3(t, int(k)), 0).r > d - 0.2) { lit = true; break; }
		}
		if (lit) got |= 1u << k;
	}
	o[i] = got;
}"""

static var _rd: RenderingDevice
static var _pipe: RID
static var _sh: RID
static var _maps: RID
static var _lamps: RID
static var _samp: RID
static var _n := 0

static func _open(w: Node3D, depth: Array) -> void:
	_rd = RenderingServer.create_local_rendering_device()
	var src := RDShaderSource.new()
	src.source_compute = TEST
	var spirv := _rd.shader_compile_spirv_from_source(src)
	assert(spirv.compile_error_compute == "", spirv.compile_error_compute)
	_sh = _rd.shader_create_from_spirv(spirv)
	_pipe = _rd.compute_pipeline_create(_sh)
	var tf := RDTextureFormat.new()
	tf.width = Shade.MAP
	tf.height = Shade.MAP
	tf.array_layers = depth.size()
	tf.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	tf.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	tf.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	_maps = _rd.texture_create(tf, RDTextureView.new(), depth)
	_samp = _rd.sampler_create(RDSamplerState.new())
	var b := PackedFloat32Array()
	for l in lamps(w):
		var t: Transform3D = l.transform.orthonormalized().affine_inverse()
		for c in [t.basis.x, t.basis.y, t.basis.z]:
			b.append_array([c.x, c.y, c.z, 0.0])
		b.append_array([t.origin.x, t.origin.y, t.origin.z, 1.0, tan(deg_to_rad(l.spot_angle)), l.spot_range, 0.0, 0.0, l.position.x, l.position.y, l.position.z, 0.0])
		_n += 1
	_lamps = _rd.storage_buffer_create(b.size() * 4, b.to_byte_array())

static func lamps(w: Node3D) -> Array:
	return w.get_children().filter(func(c: Node) -> bool: return c is SpotLight3D)

## For every spot (place, normal, w 1 if it has a back) the floods that reach it, a bit each.
static func _ask(s: PackedVector4Array) -> PackedInt32Array:
	const MOST := 1 << 21
	if s.size() > MOST:
		var all := PackedInt32Array()
		for i in range(0, s.size(), MOST):
			all.append_array(_ask(s.slice(i, i + MOST)))
		return all
	var n := s.size() / 2
	if n == 0:
		return PackedInt32Array()
	var by := s.to_byte_array()
	var a := _rd.storage_buffer_create(by.size(), by)
	var o := _rd.storage_buffer_create(n * 4)
	var us: Array[RDUniform] = []
	for i in 4:
		var u := RDUniform.new()
		u.binding = i
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE if i == 3 else RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		if i == 3:
			u.add_id(_samp)
		u.add_id([a, o, _lamps, _maps][i])
		us.append(u)
	var set0 := _rd.uniform_set_create(us, _sh, 0)
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pipe)
	_rd.compute_list_bind_uniform_set(cl, set0, 0)
	var pc := PackedByteArray()
	pc.resize(16)
	pc.encode_u32(0, n)
	pc.encode_u32(4, _n)
	pc.encode_float(8, STEP * 0.75)
	_rd.compute_list_set_push_constant(cl, pc, 16)
	_rd.compute_list_dispatch(cl, ceili(n / 64.0), 1, 1)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	var got := _rd.buffer_get_data(o).to_int32_array()
	_rd.free_rid(a)
	_rd.free_rid(o)
	return got

## Spots all over the triangles, no further apart than STEP.
static func _spots(v: PackedVector3Array, back: bool, out: PackedVector4Array) -> float:
	var area := 0.0
	var w := 1.0 if back else 0.0
	for i in range(0, v.size() - 2, 3):
		var a := v[i]
		var e := v[i + 1] - a
		var f := v[i + 2] - a
		var c := f.cross(e) # (the engine's front is clockwise)
		var twice := c.length()
		if twice < 1e-8:
			continue
		area += twice * 0.5
		var n := c / twice
		var q := Vector4(n.x, n.y, n.z, w)
		var k := ceili(sqrt(maxf(maxf(e.length_squared(), f.length_squared()), (f - e).length_squared())) / STEP)
		if k <= 1:
			var m := a + (e + f) / 3.0
			out.append(Vector4(m.x, m.y, m.z, 0))
			out.append(q)
			continue
		for y in k + 1:
			for x in k + 1 - y:
				var p := a + e * (float(x) / k) + f * (float(y) / k)
				out.append(Vector4(p.x, p.y, p.z, 0))
				out.append(q)
	return area

static func _bits(m: int) -> int:
	var n := 0
	while m:
		n += m & 1
		m >>= 1
	return n

static func layers(m: int) -> int:
	return m << FLOOD

static func yard(w: Node3D, depth: Array) -> void:
	_open(w, depth)
	var ls := lamps(w)
	var bits := layers((1 << _n) - 1)
	for i in _n:
		ls[i].light_cull_mask = 0xFFFFFFFF & ~STILL & ~2 & ~(bits & ~(1 << (FLOOD + i)))
	var asked := PackedVector4Array()
	var who := [] # [node, how many spots, area]
	var boxes: Array[Transform3D] = []
	var sum := [0.0, 0.0]
	for c in w.get_children():
		if c.has_meta("shade"):
			continue
		if c is MultiMeshInstance3D and c.multimesh.use_custom_data:
			for i in c.multimesh.instance_count:
				var t: Transform3D = c.transform * c.multimesh.get_instance_transform(i)
				if not Doors.AT.any(func(a: Vector3) -> bool: return Vector2(a.x - t.origin.x, a.z - t.origin.z).length() < 7.0 and t.origin.y < 1.0): # (one that opens is no shade)
					boxes.append(t)
			_boxes(w, c, sum)
		elif c is MeshInstance3D and c.material_override is ShaderMaterial and c.material_override.shader == w.SH_GROUND:
			_ground(w, c, sum)
		elif c is MeshInstance3D and c.layers in [1, 2] and not (c.material_override is ShaderMaterial and c.material_override.shader in [w.SH_HALO, w.SH_GLASS]):
			var from := asked.size()
			var area := 0.0
			var both := Shade._both_sides(c.material_override)
			if c.mesh.get_aabb().size.x > 400.0: # (the sea)
				var v := PackedVector3Array()
				for x in range(-200, 201, 8):
					for z in range(-170, -70, 8):
						v.append_array([Vector3(x, -2.6, z), Vector3(x + 0.1, -2.6, z), Vector3(x, -2.6, z + 0.1)])
				_spots(v, false, asked)
			else:
				for s in c.mesh.get_surface_count():
					area += _spots(Shade.triangles(c.mesh, s, c.transform), not both, asked)
			who.append([c, (asked.size() - from) / 2, area])
	_first(w, boxes)
	var got := _ask(asked)
	var at := 0
	for q: Array in who:
		var m := 0
		for i in q[1]:
			m |= got[at + i]
		at += q[1]
		q[0].layers = (STILL if q[0].layers == 1 else q[0].layers) | layers(m)
		sum[0] += q[2]
		sum[1] += q[2] * _bits(m)
	_rests(w, depth)
	print("floods: %d spots of %d pieces, %.2f a piece; all: %.2f" % [got.size(), who.size(), _mean(who), sum[1] / sum[0]])
	_steel(w)
	_rd.free()

## For what moves (scripts/floods.gd): the most each block of a flood's map sees.
static func _rests(w: Node3D, depth: Array) -> void:
	const B := 16
	var n: int = Shade.MAP / B
	var out := PackedFloat32Array()
	for raw: PackedByteArray in depth:
		var f := raw.to_float32_array()
		for y in n:
			for x in n:
				var m := 0.0
				for j in B:
					var o: int = (y * B + j) * Shade.MAP + x * B
					for i in B:
						m = maxf(m, f[o + i])
				out.append(m)
	w.set_meta("floods_far", out)

## A plain dark box a little inside each container, drawn before all else: what stands behind it is
## then known to be hidden before any of its light is worked out. No eye ever sees one.
static func _first(w: Node3D, at: Array[Transform3D]) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(11.9, 2.7, 2.14)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i] * Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0)))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color.BLACK
	m.disable_fog = true
	m.render_priority = -100
	var g := MultiMeshInstance3D.new()
	g.name = "First"
	g.multimesh = mm
	g.material_override = m
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.layers = STILL
	w.add_child(g)
	print("first: %d boxes" % at.size())

## The painted steel: twenty-five colours of one stuff, each a piece of its own in every corner of
## the yard. The colour, the gloss and the metal go with each point, and what hangs in one place and
## sees the same lamps is one piece. The picture is the same; there is a third as much to send.
static func _steel(w: Node3D) -> void:
	var groups := {}
	var area := {}
	var n := 0
	for c in w.get_children():
		if not c is MeshInstance3D or c.has_meta("shade") or not (c.layers & STILL) or c.mesh.get_surface_count() != 1 or not _stays(c):
			continue
		var mat := c.material_override as ShaderMaterial
		if mat == null or mat.shader != w.SH_STEEL or mat.get_shader_parameter("has_map"):
			continue
		assert(c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var m: Vector3 = (c.transform * c.mesh.get_aabb()).get_center()
		var k := Vector4i(0, c.layers >> FLOOD, floori(m.x / CELL), floori(m.z / CELL))
		if not groups.has(k):
			groups[k] = []
			area[k] = 0.0
		groups[k].append(c)
		var v := Shade.triangles(c.mesh, 0, c.transform)
		var sq := 0.0
		for i in range(0, v.size(), 3):
			sq += (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).length() * 0.25 # (half of it looks away)
		c.set_meta("area", sq)
		area[k] += sq
		n += 1
	var mat := ShaderMaterial.new()
	mat.shader = w.SH_STEEL
	mat.set_shader_parameter("melded", true)
	var out := _fewer(groups, area, WORTH)
	var all := {}
	for k: Vector4i in out:
		all[k] = 0.0
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var col := PackedColorArray()
		var uv := PackedVector2Array()
		var ix := PackedInt32Array()
		var tight := true
		for c: MeshInstance3D in out[k]:
			var a: Array = c.mesh.surface_get_arrays(0)
			tight = tight and bool(c.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			var m := c.material_override as ShaderMaterial
			var paint: Color = m.get_shader_parameter("color")
			var mr := Vector2(m.get_shader_parameter("metal"), m.get_shader_parameter("rough"))
			var at := v.size()
			v.append_array(c.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			var b := c.transform.basis.orthonormalized()
			for q: Vector3 in a[Mesh.ARRAY_NORMAL]:
				nn.append(b * q)
				col.append(paint)
				uv.append(mr)
			if a[Mesh.ARRAY_INDEX] == null:
				ix.append_array(PackedInt32Array(range(at, v.size())))
			else:
				for q: int in a[Mesh.ARRAY_INDEX]:
					ix.append(at + q)
			all[k] += float(c.get_meta("area"))
			w.remove_child(c)
			c.free()
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = ix
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if tight else 0)
		var mi := MeshInstance3D.new()
		mi.mesh = made
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = STILL | layers(k.y)
		w.add_child(mi)
	var lit := [0.0, 0.0, 0.0]
	for k: Vector4i in area:
		lit[0] += area[k]
		lit[1] += area[k] * _bits(k.y)
	for k: Vector4i in out:
		lit[2] += all[k] * _bits(k.y)
	print("steel: %d pieces in %d, %.2f lamps a metre (%.2f)" % [n, out.size(), lit[2] / lit[0], lit[1] / lit[0]])

## Not one that the game takes away for a thing that moves (world.gd prepare, doors.gd).
static func _stays(c: Node3D) -> bool:
	for a in Doors.AT:
		if absf(c.position.x - (a.x - 3.05)) < 0.03 and absf(absf(c.position.z - a.z) - 1.2) < 0.03 and absf(c.position.y) < 0.01:
			return false
	for s in Props.SPOTS:
		if absf(c.position.x - float(s[1])) < 0.02 and absf(c.position.z - float(s[2])) < 0.02:
			return false
	return true

static func _mean(who: Array) -> float:
	var a := 0.0
	var b := 0.0
	for q: Array in who:
		a += q[2]
		b += q[2] * _bits(q[0].layers >> FLOOD)
	return b / a

const CELL := 34.0
const WORTH := 450.0 # square metres lit by one lamp more for each piece less there is to draw

## Of the groups that hang in one place, those that differ least are one.
static func _fewer(groups: Dictionary, area: Dictionary, worth: float) -> Dictionary:
	var by := {} # [way, cell] -> [[floods, area, instances]]
	for k: Vector4i in groups:
		var b := Vector3i(k.x, k.z, k.w)
		if not by.has(b):
			by[b] = []
		by[b].append([k.y, area[k], groups[k]])
	var out := {}
	for b: Vector3i in by:
		var l: Array = by[b]
		while l.size() > 1:
			var best := INF
			var at := Vector2i.ZERO
			for i in l.size():
				for j in range(i + 1, l.size()):
					var u: int = l[i][0] | l[j][0]
					var cost: float = l[i][1] * (_bits(u) - _bits(l[i][0])) + l[j][1] * (_bits(u) - _bits(l[j][0]))
					if cost < best:
						best = cost
						at = Vector2i(i, j)
			if best > worth:
				break
			var q: Array = l[at.y]
			l[at.x] = [l[at.x][0] | q[0], l[at.x][1] + q[1], l[at.x][2] + q[2]]
			l.remove_at(at.y)
		for q: Array in l:
			out[Vector4i(b.x, q[0], b.y, b.z)] = q[2]
	return out

## The containers, a face at a time (each looks at other lamps), those that see the same together.
static func _boxes(w: Node3D, c: MultiMeshInstance3D, sum: Array) -> void:
	var m := c.multimesh
	var a := m.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var faces := {} # way -> indices
	for i in range(0, ix.size(), 3):
		var n := (nn[ix[i]] + nn[ix[i + 1]] + nn[ix[i + 2]]) / 3.0
		var k := n.abs().max_axis_index()
		var way := k * 2 + int(n[k] < 0.0)
		if not faces.has(way):
			faces[way] = PackedInt32Array()
		faces[way].append_array([ix[i], ix[i + 1], ix[i + 2]])
	var asked := PackedVector4Array()
	var rows := [] # [way, instance, spots, area]
	for way: int in faces:
		var t := PackedVector3Array()
		for i: int in faces[way]:
			t.append(v[i])
		for j in m.instance_count:
			var from := asked.size()
			var area := _spots(c.transform * m.get_instance_transform(j) * t, true, asked)
			rows.append([way, j, (asked.size() - from) / 2, area])
	var got := _ask(asked)
	var at := 0
	var groups := {} # [way, floods, cell] -> instances
	var size := {}
	var cell := CELL if v.size() > 100 else CELL * 3.0 # (the plain ones: far off, past the yard)
	var mine := [0.0, 0.0]
	for r: Array in rows:
		var f := 0
		for i in r[2]:
			f |= got[at + i]
		at += r[2]
		var o := (c.transform * m.get_instance_transform(r[1])).origin
		var k := Vector4i(r[0], f, floori(o.x / cell), floori(o.z / cell))
		if not groups.has(k):
			groups[k] = []
		groups[k].append(r[1])
		size[k] = size.get(k, 0.0) + r[3]
		mine[0] += r[3]
		mine[1] += r[3] * _bits(f)
	sum[0] += mine[0]
	sum[1] += mine[1]
	groups = _fewer(groups, size, WORTH if v.size() > 100 else WORTH * 3.0)
	var after := 0.0
	for k: Vector4i in groups:
		after += groups[k].size() * mine[0] / rows.size() * _bits(k.y)
	var parts := {}
	var fmt: int = m.mesh.surface_get_format(0)
	for way: int in faces:
		var to := {}
		var old := PackedInt32Array()
		var ix2 := PackedInt32Array()
		for i: int in faces[way]:
			if not to.has(i):
				to[i] = old.size()
				old.append(i)
			ix2.append(to[i])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		for s in Mesh.ARRAY_MAX:
			if a[s] == null or s == Mesh.ARRAY_INDEX:
				continue
			var per: int = a[s].size() / v.size()
			var x: Variant = a[s].duplicate()
			x.resize(old.size() * per)
			for i in old.size():
				for j in per:
					x[i * per + j] = a[s][old[i] * per + j]
			arr[s] = x
		arr[Mesh.ARRAY_INDEX] = ix2
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, fmt & ((7 << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES))
		parts[way] = am
	for k: Vector4i in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = m.use_colors
		mm.use_custom_data = true
		mm.mesh = parts[k.x]
		mm.instance_count = groups[k].size()
		for i in mm.instance_count:
			var j: int = groups[k][i]
			mm.set_instance_transform(i, m.get_instance_transform(j))
			if m.use_colors:
				mm.set_instance_color(i, m.get_instance_color(j))
			mm.set_instance_custom_data(i, m.get_instance_custom_data(j))
		var g := MultiMeshInstance3D.new()
		g.multimesh = mm
		g.material_override = c.material_override
		g.transform = c.transform
		g.cast_shadow = c.cast_shadow
		g.layers = STILL | layers(k.y)
		w.add_child(g)
	print("floods: %d containers in %d parts, %.2f a face (%.2f as grouped)" % [m.instance_count, groups.size(), mine[1] / mine[0], after / mine[0]])
	w.remove_child(c)
	c.free()

## The ground, in tiles: those under the same lamps are one piece.
static func _ground(w: Node3D, c: MeshInstance3D, sum: Array) -> void:
	var box: AABB = c.transform * c.mesh.get_aabb()
	var nx := roundi(box.size.x / TILE)
	var nz := roundi(box.size.z / TILE)
	var k := Vector2(box.size.x / nx, box.size.z / nz)
	var asked := PackedVector4Array()
	var per := ceili(TILE / STEP) + 1
	for z in nz:
		for x in nx:
			for j in per:
				for i in per:
					asked.append(Vector4(box.position.x + (x + float(i) / (per - 1)) * k.x, box.position.y, box.position.z + (z + float(j) / (per - 1)) * k.y, 0))
					asked.append(Vector4(0, 1, 0, 1))
	var got := _ask(asked)
	var groups := {}
	var mean := 0.0
	for t in nx * nz:
		var f := 0
		for i in per * per:
			f |= got[t * per * per + i]
		mean += _bits(f)
		if not groups.has(f):
			groups[f] = PackedInt32Array()
		groups[f].append(t)
	var by := {}
	var size := {}
	for f: int in groups:
		by[Vector4i(0, f, 0, 0)] = Array(groups[f])
		size[Vector4i(0, f, 0, 0)] = groups[f].size() * k.x * k.y
	by = _fewer(by, size, WORTH)
	groups = {}
	mean = 0.0
	for q: Vector4i in by:
		groups[q.y] = PackedInt32Array(by[q])
		mean += by[q].size() * _bits(q.y)
	sum[0] += box.size.x * box.size.z
	sum[1] += box.size.x * box.size.z * mean / (nx * nz)
	for f: int in groups:
		var v := PackedVector3Array()
		var ix := PackedInt32Array()
		var at := {}
		for t: int in groups[f]:
			var q := PackedInt32Array()
			for p in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var o: Vector2i = Vector2i(t % nx, t / nx) + p
				if not at.has(o):
					at[o] = v.size()
					v.append(Vector3(box.position.x + o.x * k.x, box.position.y, box.position.z + o.y * k.y))
				q.append(at[o])
			ix.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
		var n := PackedVector3Array()
		n.resize(v.size())
		n.fill(Vector3.UP)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var g := MeshInstance3D.new()
		g.mesh = am
		g.material_override = c.material_override
		g.cast_shadow = c.cast_shadow
		g.layers = 2 | layers(f)
		w.add_child(g)
	print("floods: the ground in %d pieces, %.2f a tile" % [groups.size(), mean / (nx * nz)])
	w.remove_child(c)
	c.free()
