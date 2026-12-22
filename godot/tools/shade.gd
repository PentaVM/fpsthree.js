extends RefCounted
## Baking what makes the picture cheap and changes nothing in it (tools/bake_world.gd and
## tools/bake_shade.gd): plain meshes that only throw shadows, and the yard's great meshes cut up by
## where they stand, so that what is behind the eye is not drawn.

const OFF := 0.02 # metres the shadow's mesh may stray from the thing: a pixel of a lamp's shadow is 8 cm
const CELL := 34.0

static func triangles(m: Mesh, s: int, t := Transform3D.IDENTITY) -> PackedVector3Array:
	var a := m.surface_get_arrays(s)
	var v: PackedVector3Array = t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	if a[Mesh.ARRAY_INDEX] == null:
		return v
	var out := PackedVector3Array()
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	out.resize(ix.size())
	for i in ix.size():
		out[i] = v[ix[i]]
	return out

## Every spot once.
static func weld(tris: PackedVector3Array) -> Array:
	var at := {}
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in range(0, tris.size() - 2, 3):
		var q := PackedInt32Array([0, 0, 0])
		for j in 3:
			var p := tris[i + j].snapped(Vector3.ONE * 0.0005)
			var k: int = at.get(p, -1)
			if k < 0:
				k = v.size()
				at[p] = k
				v.append(p)
			q[j] = k
		if q[0] != q[1] and q[1] != q[2] and q[0] != q[2]:
			ix.append_array(q)
	return [v, ix]

## The least of m that stays within `off` of it: welded, positions alone (and the bones that move them).
static func thin(tris: PackedVector3Array, off := OFF, bones := PackedInt32Array(), weights := PackedFloat32Array()) -> Array:
	var at := {}
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var skinned := bones.size() > 0
	for i in range(0, tris.size() - 2, 3):
		var q := PackedInt32Array([0, 0, 0])
		for j in 3:
			var p := tris[i + j].snapped(Vector3.ONE * (0.001 if not skinned else 0.0002))
			var k: int = at.get(p, -1)
			if k < 0:
				k = v.size()
				at[p] = k
				v.append(p)
				if skinned:
					bo.append_array(bones.slice((i + j) * 4, (i + j) * 4 + 4))
					we.append_array(weights.slice((i + j) * 4, (i + j) * 4 + 4))
			q[j] = k
		if q[0] != q[1] and q[1] != q[2] and q[0] != q[2]:
			ix.append_array(q)
	if ix.is_empty():
		return []
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0, ix.size(), 3):
		var f := (v[ix[i + 1]] - v[ix[i]]).cross(v[ix[i + 2]] - v[ix[i]])
		for j in 3:
			n[ix[i + j]] += f
	for i in n.size():
		n[i] = n[i].normalized() if n[i].length_squared() > 0.0 else Vector3.UP
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = ix
	# (the engine's other simplifier, for its levels of detail, counts the normals too: these do not matter)
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	var best := st.generate_lod(off / box.get_longest_axis_size(), 3)
	if best.is_empty():
		best = ix
	# (only what is still used)
	var to := {}
	var v2 := PackedVector3Array()
	var ix2 := PackedInt32Array()
	var bo2 := PackedInt32Array()
	var we2 := PackedFloat32Array()
	for i in best:
		if not to.has(i):
			to[i] = v2.size()
			v2.append(v[i])
			if skinned:
				bo2.append_array(bo.slice(i * 4, i * 4 + 4))
				we2.append_array(we.slice(i * 4, i * 4 + 4))
		ix2.append(to[i])
	return [v2, ix2, bo2, we2]

static func mesh(v: PackedVector3Array, ix: PackedInt32Array, bones := PackedInt32Array(), weights := PackedFloat32Array()) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = ix
	if bones.size() > 0:
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ------------------------------------------------------------------- the yard

static func _gone(c: Node3D) -> bool: # what the game takes out of it, to put back alive
	for s in Props.SPOTS:
		if absf(c.position.x - float(s[1])) < 0.02 and absf(c.position.z - float(s[2])) < 0.02 and c.position.y > 0.1 and c.position.y < 0.6:
			return true
	for a: Vector3 in Doors.AT:
		if absf(c.position.x - (a.x - 3.05)) < 0.03 and absf(absf(c.position.z - a.z) - 1.2) < 0.03 and absf(c.position.y) < 0.01:
			return true
	return false

const NEAR_CELL := 12.0 # metres: what a lamp of ten metres has to draw of the yard
const YARD := 1 << 8 # the render layer of the yard's plain shadow meshes (the floods do not look there)
const OWN := [1 << 9, 1 << 11, 1 << 12, 1 << 13, 1 << 14, 1 << 15, 1 << 16, 1 << 17, 1 << 18, 1 << 19] # and of each flood's own map
const SUN := 1 << 2 # and of what the sun finds of it
const MAP := 2048

static func _both_sides(m: Material) -> bool:
	if m is BaseMaterial3D:
		return m.cull_mode == BaseMaterial3D.CULL_DISABLED
	return m is ShaderMaterial and m.shader.code.contains("cull_disabled")

## Everything in the yard that throws a shadow leaves it to: a map of depths for each flood, and
## plain meshes for the lights that come and go (the work lamp, shots, blasts, lightning).
static func yard(w: Node3D) -> void:
	var cells := {} # [x, z, both sides] -> [v, ix]
	var soup := [[], []] # one sided, both sided
	var n := 0
	for c in w.get_children():
		if not (c is GeometryInstance3D) or c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var spots: Array[Transform3D] = []
		var m: Mesh
		if c is MultiMeshInstance3D:
			m = c.multimesh.mesh
			for i in c.multimesh.instance_count:
				spots.append(c.transform * c.multimesh.get_instance_transform(i))
		elif c is MeshInstance3D:
			if _gone(c):
				continue
			m = c.mesh
			spots.append(c.transform)
		else:
			continue
		for s in m.get_surface_count():
			var mat: Material = c.material_override if c.material_override else m.surface_get_material(s)
			if mat is BaseMaterial3D and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				print("  throws none: ", c.name, " ", mat.transparency)
				continue
			var both := int(_both_sides(mat))
			var tr := triangles(m, s)
			var t := weld(tr)
			for x in spots:
				var v := x * tr
				if x.basis.determinant() < 0.0:
					for i in range(0, v.size(), 3):
						var k := v[i]
						v[i] = v[i + 1]
						v[i + 1] = k
				(soup[both] as Array).append(v)
				n += v.size() / 3
				_put(cells, x * (t[0] as PackedVector3Array), t[1], both, x.basis.determinant() < 0.0)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k: Vector3i in cells:
		var mi := Meld.shade(mesh(cells[k][0], cells[k][1]), k.z == 1)
		mi.name = "Shade_%d_%d_%d" % [k.x + 50, k.y + 50, k.z]
		mi.layers = YARD
		w.add_child(mi)
	print("shade: %d triangles in %d" % [n, cells.size()])
	_maps(w, soup)
	_sun(w, soup)

static func _put(cells: Dictionary, v: PackedVector3Array, ix: PackedInt32Array, both: int, turned: bool) -> void:
	var to := {} # cell -> {old index: new}
	for i in range(0, ix.size(), 3):
		var m := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0
		var k := Vector3i(floori(m.x / NEAR_CELL), floori(m.z / NEAR_CELL), both)
		if not cells.has(k):
			cells[k] = [PackedVector3Array(), PackedInt32Array()]
		if not to.has(k):
			to[k] = {}
		var t: Dictionary = to[k]
		for j in ([1, 0, 2] if turned else [0, 1, 2]):
			var o := ix[i + j]
			if not t.has(o):
				t[o] = cells[k][0].size()
				cells[k][0].append(v[o])
			cells[k][1].append(t[o])

const RASTER_V := """#version 450
layout(location = 0) in vec3 at;
layout(location = 0) out float d;
layout(push_constant) uniform P { mat4 view; vec4 k; } p; // k: 1 / tangent, near
void main() {
	vec3 v = (p.view * vec4(at, 1.0)).xyz;
	d = -v.z;
	gl_Position = vec4(v.x * p.k.x, -v.y * p.k.x, p.k.y, d);
}"""
const RASTER_F := """#version 450
layout(location = 0) in float d;
layout(location = 0) out float o;
void main() { o = d; }"""

## Of the map, only the tiles with something in them (a map starts out empty as it is).
static func _tiles(f: PackedFloat32Array, reach: float) -> ArrayMesh:
	const T := 32
	var n := MAP / T
	var v := PackedVector3Array()
	var k := 2.0 / n
	for y in n:
		var from := -1
		for x in n + 1:
			var full := false
			if x < n:
				for j in T:
					var o := (y * T + j) * MAP + x * T
					for i in T:
						if f[o + i] < reach:
							full = true
							break
					if full:
						break
			if full and from < 0:
				from = x
			elif not full and from >= 0:
				var a := Vector3(from * k - 1.0, 1.0 - y * k, 0)
				var b := Vector3(x * k - 1.0, 1.0 - (y + 1) * k, 0)
				v.append_array([a, Vector3(b.x, a.y, 0), b, a, b, Vector3(a.x, b.y, 0)])
				from = -1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static var depth: Array[PackedByteArray] = [] # what each flood sees, in metres (tools/lit.gd)

static func _maps(w: Node3D, soup: Array) -> void:
	var rd := RenderingServer.create_local_rendering_device()
	var src := RDShaderSource.new()
	src.source_vertex = RASTER_V
	src.source_fragment = RASTER_F
	var spirv := rd.shader_compile_spirv_from_source(src)
	assert(spirv.compile_error_vertex == "" and spirv.compile_error_fragment == "", spirv.compile_error_vertex + spirv.compile_error_fragment)
	var shader := rd.shader_create_from_spirv(spirv)
	var cf := RDTextureFormat.new()
	cf.width = MAP
	cf.height = MAP
	cf.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	cf.usage_bits = RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var df := RDTextureFormat.new()
	df.width = MAP
	df.height = MAP
	df.format = RenderingDevice.DATA_FORMAT_D32_SFLOAT
	df.usage_bits = RenderingDevice.TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT
	var col := rd.texture_create(cf, RDTextureView.new())
	var fb := rd.framebuffer_create([col, rd.texture_create(df, RDTextureView.new())])
	var at := RDVertexAttribute.new()
	at.format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	at.stride = 12
	var vf := rd.vertex_format_create([at])
	var arrays := []
	var pipes := []
	for side in 2:
		var all := PackedVector3Array()
		for v: PackedVector3Array in soup[side]:
			all.append_array(v)
		var bytes := all.to_byte_array()
		arrays.append(rd.vertex_array_create(all.size(), vf, [rd.vertex_buffer_create(bytes.size(), bytes)]) if all.size() > 0 else RID())
		var rs := RDPipelineRasterizationState.new()
		# (Godot's front is clockwise)
		rs.cull_mode = RenderingDevice.POLYGON_CULL_DISABLED if side else RenderingDevice.POLYGON_CULL_BACK
		rs.front_face = RenderingDevice.POLYGON_FRONT_FACE_CLOCKWISE
		var ds := RDPipelineDepthStencilState.new()
		ds.enable_depth_test = true
		ds.enable_depth_write = true
		ds.depth_compare_operator = RenderingDevice.COMPARE_OP_GREATER
		var bs := RDPipelineColorBlendState.new()
		bs.attachments.append(RDPipelineColorBlendStateAttachment.new())
		pipes.append(rd.render_pipeline_create(shader, rd.framebuffer_get_format(fb), vf, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, rs, RDPipelineMultisampleState.new(), ds, bs))
	var lamps := w.get_children().filter(func(c: Node) -> bool: return c is SpotLight3D)
	var none := 0xFFFFF & ~YARD & ~SUN
	for b: int in OWN:
		none &= ~b
	var maps: Array[Image] = []
	var quads: Array[ShaderMaterial] = []
	for i in lamps.size():
		var l: SpotLight3D = lamps[i]
		var wide := tan(deg_to_rad(l.spot_angle))
		var t := l.transform.orthonormalized().affine_inverse()
		var pc := PackedFloat32Array()
		for c in [t.basis.x, t.basis.y, t.basis.z]:
			pc.append_array([c.x, c.y, c.z, 0.0])
		pc.append_array([t.origin.x, t.origin.y, t.origin.z, 1.0, 1.0 / wide, minf(0.025, l.spot_range), 0.0, 0.0])
		var dl := rd.draw_list_begin(fb, RenderingDevice.DRAW_CLEAR_ALL, PackedColorArray([Color(l.spot_range, 0, 0, 0)]), 0.0)
		for side in 2:
			if (arrays[side] as RID).is_valid():
				rd.draw_list_bind_render_pipeline(dl, pipes[side])
				rd.draw_list_bind_vertex_array(dl, arrays[side])
				rd.draw_list_set_push_constant(dl, pc.to_byte_array(), pc.size() * 4)
				rd.draw_list_draw(dl, false, 1)
		rd.draw_list_end()
		rd.submit()
		rd.sync()
		var raw := rd.texture_get_data(col, 0)
		depth.append(raw)
		var f := raw.to_float32_array()
		var px := PackedByteArray()
		px.resize(f.size() * 2)
		var lit := 0
		for k in f.size():
			var u := clampi(roundi(f[k] / l.spot_range * 65535.0), 0, 65535)
			px[k * 2] = u >> 8
			px[k * 2 + 1] = u & 255
			lit += int(u < 65535)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/shade.gdshader")
		mat.set_shader_parameter("which", i)
		maps.append(Image.create_from_data(MAP, MAP, false, Image.FORMAT_RG8, px))
		quads.append(mat)
		mat.set_shader_parameter("reach", l.spot_range)
		mat.set_shader_parameter("wide", wide)
		mat.set_shader_parameter("lamp", l.position)
		var mi := MeshInstance3D.new()
		mi.name = "Flood%d" % i
		mi.mesh = _tiles(f, l.spot_range)
		mi.material_override = mat
		mi.transform = Transform3D(l.transform.basis, l.transform * Vector3(0, 0, -4))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		mi.layers = OWN[i]
		# (it stands for all the lamp sees: taken for the two metres it measures, the engine leaves it
		# out whenever the eye looks at none of what lies behind those, and the light goes through walls)
		var far := l.spot_range
		mi.custom_aabb = AABB(Vector3(-far, -far, -far), Vector3(far, far, far) * 2.0)
		mi.set_meta("shade", true)
		w.add_child(mi)
		l.shadow_caster_mask = none | OWN[i]
		print("flood %d: %.0f %% of its map is of the yard" % [i, 100.0 * lit / f.size()])
	rd.free()
	var all := Texture2DArray.new()
	all.create_from_images(maps)
	for q in quads:
		q.set_shader_parameter("floods", all)
	w.set_meta("floods", all) # (the rain asks them too: rain.gd)

const SUN_V := """#version 450
layout(location = 0) in vec3 at;
layout(location = 0) flat out uint id;
layout(push_constant) uniform P { mat4 view; vec4 k; uvec4 n; } p; // k: scale, and where of it
void main() {
	vec3 v = (p.view * vec4(at, 1.0)).xyz;
	id = p.n.x + uint(gl_VertexIndex) / 3u;
	gl_Position = vec4(v.x * p.k.x + p.k.z, -v.y * p.k.x + p.k.w, 0.5 + v.z / 700.0, 1.0);
}"""
const SUN_F := """#version 450
layout(early_fragment_tests) in;
layout(location = 0) flat in uint id;
layout(set = 0, binding = 0, std430) buffer B { uint seen[]; };
void main() { seen[id] = 1u; }"""

## The day's shadows: of all the yard only the triangles the sun itself finds (what stands behind
## another throws none of its own), for it is drawn again for each part of the view.
static func _sun(w: Node3D, soup: Array) -> void:
	const PX := 8192
	const HALF := 176.0 # metres the sun's picture reaches from its middle
	const PARTS := 2
	var rd := RenderingServer.create_local_rendering_device()
	var src := RDShaderSource.new()
	src.source_vertex = SUN_V
	src.source_fragment = SUN_F
	var spirv := rd.shader_compile_spirv_from_source(src)
	assert(spirv.compile_error_vertex == "" and spirv.compile_error_fragment == "", spirv.compile_error_vertex + spirv.compile_error_fragment)
	var shader := rd.shader_create_from_spirv(spirv)
	var df := RDTextureFormat.new()
	df.width = PX
	df.height = PX
	df.format = RenderingDevice.DATA_FORMAT_D32_SFLOAT
	df.usage_bits = RenderingDevice.TEXTURE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT
	var fb := rd.framebuffer_create([rd.texture_create(df, RDTextureView.new())])
	var at := RDVertexAttribute.new()
	at.format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	at.stride = 12
	var vf := rd.vertex_format_create([at])
	var all := [PackedVector3Array(), PackedVector3Array()]
	var arrays := []
	var pipes := []
	for side in 2:
		for v: PackedVector3Array in soup[side]:
			all[side].append_array(v)
		var bytes: PackedByteArray = all[side].to_byte_array()
		arrays.append(rd.vertex_array_create(all[side].size(), vf, [rd.vertex_buffer_create(bytes.size(), bytes)]))
		var rs := RDPipelineRasterizationState.new()
		rs.cull_mode = RenderingDevice.POLYGON_CULL_DISABLED if side else RenderingDevice.POLYGON_CULL_BACK
		rs.front_face = RenderingDevice.POLYGON_FRONT_FACE_CLOCKWISE
		var ds := RDPipelineDepthStencilState.new()
		ds.enable_depth_test = true
		ds.enable_depth_write = true
		ds.depth_compare_operator = RenderingDevice.COMPARE_OP_GREATER_OR_EQUAL
		pipes.append(rd.render_pipeline_create(shader, rd.framebuffer_get_format(fb), vf, RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, rs, RDPipelineMultisampleState.new(), ds, RDPipelineColorBlendState.new()))
	var n: int = (all[0].size() + all[1].size()) / 3
	var zero := PackedByteArray()
	zero.resize(n * 4)
	var spare := rd.storage_buffer_create(zero.size(), zero)
	var seen := rd.storage_buffer_create(zero.size(), zero)
	var sets := []
	for b: RID in [spare, seen]:
		var u := RDUniform.new()
		u.binding = 0
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(b)
		sets.append(rd.uniform_set_create([u], shader, 0))
	var t := Transform3D(Basis.looking_at(-Weather.TO_SUN), Vector3.ZERO).affine_inverse()
	for part in PARTS * PARTS:
		var pc := PackedFloat32Array()
		for c in [t.basis.x, t.basis.y, t.basis.z]:
			pc.append_array([c.x, c.y, c.z, 0.0])
		pc.append_array([0, 0, 0, 1.0, PARTS / HALF, 0.0, 1.0 - 2.0 * (part % PARTS), 1.0 - 2.0 * (part / PARTS)])
		var by := pc.to_byte_array()
		by.append_array(PackedInt32Array([0, 0, 0, 0]).to_byte_array())
		# (once for the depths, once more to see who made them)
		var dl := rd.draw_list_begin(fb, RenderingDevice.DRAW_CLEAR_ALL, PackedColorArray(), 0.0)
		for round in 2:
			for side in 2:
				by.encode_u32(80, 0 if side == 0 else all[0].size() / 3)
				rd.draw_list_bind_render_pipeline(dl, pipes[side])
				rd.draw_list_bind_uniform_set(dl, sets[round], 0)
				rd.draw_list_bind_vertex_array(dl, arrays[side])
				rd.draw_list_set_push_constant(dl, by, by.size())
				rd.draw_list_draw(dl, false, 1)
		rd.draw_list_end()
		rd.submit()
		rd.sync()
	var got := rd.buffer_get_data(seen).to_int32_array()
	var cells := {}
	var kept := 0
	for side in 2:
		var v := PackedVector3Array()
		var o: int = 0 if side == 0 else all[0].size() / 3
		for i in all[side].size() / 3:
			if got[o + i]:
				v.append_array(all[side].slice(i * 3, i * 3 + 3))
		kept += v.size() / 3
		if v.size() > 0:
			var q := weld(v)
			_put(cells, q[0], q[1], side, false)
	for k: Vector3i in cells:
		var mi := Meld.shade(mesh(cells[k][0], cells[k][1]), k.z == 1)
		mi.name = "Sun_%d_%d_%d" % [k.x + 50, k.y + 50, k.z]
		mi.layers = SUN
		w.add_child(mi)
	print("sun: %d triangles of %d, in %d" % [kept, n, cells.size()])
	rd.free()

## The great meshes in pieces by where they stand. A thing is never cut in two, but for the long ones
## (rails, kerbs): those keep their exact points, so that no seam opens.
static func split(w: Node3D, compress: bool) -> void:
	var before := 0
	var after := 0
	for c in w.get_children():
		if not (c is MeshInstance3D) or c.has_meta("shade") or c.layers == 2 or c.mesh.get_surface_count() != 1:
			continue
		var box: AABB = c.transform * c.mesh.get_aabb()
		var a: Array = c.mesh.surface_get_arrays(0)
		var n: int = (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
		if n < 2000 or maxf(box.size.x, box.size.z) < CELL * 1.6:
			continue
		var parts := _pieces(a, c.transform)
		before += 1
		after += parts.size()
		var fmt: int = c.mesh.surface_get_format(0)
		for p: Dictionary in parts:
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
				if a[k] != null:
					var from: Variant = a[k]
					var to: Variant = from.duplicate()
					to.resize(p.old.size())
					for i in p.old.size():
						to[i] = from[p.old[i]]
					arr[k] = to
			assert(a[Mesh.ARRAY_CUSTOM0] == null)
			arr[Mesh.ARRAY_INDEX] = p.ix
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress and not p.cut else 0)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = c.material_override
			mi.transform = c.transform
			mi.cast_shadow = c.cast_shadow
			mi.layers = c.layers
			w.add_child(mi)
		w.remove_child(c)
		c.free()
	print("split: %d great meshes in %d" % [before, after])

static func _pieces(a: Array, t: Transform3D) -> Array:
	var v: PackedVector3Array = t * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	# what hangs together: by the points they share
	var up := PackedInt32Array(range(v.size()))
	var at := {}
	for i in v.size():
		var p := v[i].snapped(Vector3.ONE * 0.002)
		if at.has(p):
			up[i] = at[p]
		else:
			at[p] = i
	var root := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for i in range(0, ix.size(), 3):
		var r: int = root.call(ix[i])
		for j in [1, 2]:
			var q: int = root.call(ix[i + j])
			if q != r:
				up[q] = r
	var box := {}
	for i in ix:
		var r: int = root.call(i)
		box[r] = box[r].expand(v[i]) if box.has(r) else AABB(v[i], Vector3.ZERO)
	var out := {}
	for i in range(0, ix.size(), 3):
		var b: AABB = box[root.call(ix[i])]
		var long := maxf(b.size.x, b.size.z) > CELL
		var m: Vector3 = (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0 if long else b.get_center()
		var k := [floori(m.x / CELL), floori(m.z / CELL), long]
		if not out.has(k):
			out[k] = {"old": PackedInt32Array(), "ix": PackedInt32Array(), "new": {}, "cut": long}
		var o: Dictionary = out[k]
		for j in 3:
			var q := ix[i + j]
			if not o.new.has(q):
				o.new[q] = o.old.size()
				o.old.append(q)
			o.ix.append(o.new[q])
	return out.values()
