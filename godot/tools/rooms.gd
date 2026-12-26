extends SceneTree
## The rooms of a migrated map as what shines sees them, drawn once and kept in maps/<id>/rooms_<night|day>.res, for the
## materials that light themselves on a phone (shaders/map/own.gdshaderinc). The engine drew them at each start, twenty-three
## rooms six ways and seven times over to blur them, and then asked every point of every wall about them all.
##   godot --path . --rendering-method mobile -s tools/rooms.gd -- --set=map:forest,hour:noche --shot=x --noenemies --mirrors

const CELL := 0.5

func _initialize() -> void:
	node_added.connect(func(n: Node) -> void: # (none is drawn, and the engine makes no picture of them, till it can be told which it is)
		if n is ReflectionProbe:
			n.visible = false)
	change_scene_to_file.call_deferred("res://main.tscn")
	_go()

func _go() -> void:
	for i in 6:
		await process_frame
	var main := current_scene
	var site: Site = main.site
	main.game.beam.on = false
	main.game.beam.visible = false
	var eye: SubViewport = main.eye
	eye.size = Vector2i(64, 32)
	main.env.glow_enabled = false
	var rd := RenderingServer.get_rendering_device()
	var had: Array[RID] = []
	var f := RDTextureFormat.new()
	f.width = 4
	f.height = 4
	f.format = RenderingDevice.DATA_FORMAT_R8_UNORM
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	for p in site.mirrors:
		p.visible = false
	for i in 4:
		await process_frame
	for i in 64:
		had.append(rd.texture_create(f, RDTextureView.new()))
	for r in had:
		rd.free_rid(r)
	print("ROOMS drawing at ", Time.get_ticks_msec())
	await site.reflect(eye, null, func() -> void: await process_frame)
	print("ROOMS drawn at ", Time.get_ticks_msec())
	var atlas := RID()
	for q in had:
		for k in range(1, 200000):
			var r := rid_from_int64(((q.get_id() >> 32) + k) << 32 | (q.get_id() & 0xFFFFFFFF))
			if rd.texture_is_valid(r):
				var g := rd.texture_get_format(r)
				if g.array_layers > 1 or g.width > 256:
					print("ROOMS one of %d x %d, layers %d, copies %d, format %d" % [g.width, g.height, g.array_layers, g.mipmaps, g.format])
				if g.array_layers >= site.mirrors.size() and g.mipmaps > 4 and g.format == RenderingDevice.DATA_FORMAT_A2B10G10R10_UNORM_PACK32:
					atlas = r
				break
		if atlas.is_valid():
			break
	if not atlas.is_valid():
		print("ROOMS not found")
		quit(1)
		return
	var of := rd.texture_get_format(atlas)
	print("ROOMS %d x %d, copies %d, format %d" % [of.width, of.height, of.mipmaps, of.format])
	assert(of.format == RenderingDevice.DATA_FORMAT_A2B10G10R10_UNORM_PACK32)
	# (the widest copy is for what is smoother than anything here)
	var pics: Array[Image] = []
	var pad := 1 << (of.mipmaps - 1)
	for w in site.mirrors.size():
		var out := PackedByteArray()
		var side := of.width >> 1
		for m in range(1, of.mipmaps):
			out.append_array(_read(rd, atlas, w, m, side))
			side >>= 1
		# (a picture has all its copies: those after the last are never asked for)
		while side >= 1:
			for i in side * side:
				out.append_array(out.slice(-4))
			side >>= 1
		pics.append(Image.create_from_data(of.width >> 1, of.height >> 1, true, Image.FORMAT_RGBE9995, out))
	var seen := Texture2DArray.new()
	seen.create_from_images(pics)
	# where each is, and which are about each half metre, always in the same order
	var n := site.mirrors.size()
	var im := Image.create(3, n, false, Image.FORMAT_RGBAF)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for w in n:
		var p := site.mirrors[w]
		var c := p.global_position
		var e := p.size * 0.5
		lo = lo.min(c - e)
		hi = hi.max(c + e)
		im.set_pixel(0, w, Color(c.x, c.y, c.z))
		im.set_pixel(1, w, Color(e.x, e.y, e.z))
		im.set_pixel(2, w, Color(p.origin_offset.x, p.origin_offset.y, p.origin_offset.z))
	var many := Vector3i(((hi - lo) / CELL).ceil())
	var slices: Array[Image] = []
	var most := 0
	for z in many.z:
		var s := Image.create(many.x, many.y, false, Image.FORMAT_RGB8)
		for y in many.y:
			for x in many.x:
				var b := AABB(lo + Vector3(x, y, z) * CELL, Vector3.ONE * CELL)
				var who := PackedInt32Array()
				for w in n:
					var p := site.mirrors[w]
					if AABB(p.global_position - p.size * 0.5, p.size).intersects(b):
						who.append(w + 1)
				most = maxi(most, who.size())
				if who.size() > 3: # (the three it is deepest in)
					var how := {}
					for w in who:
						var p := site.mirrors[w - 1]
						var q := (p.size * 0.5 - (b.get_center() - p.global_position).abs()).clampf(0.0, 1.0)
						how[w] = q.x * q.y * q.z
					var by := Array(who)
					by.sort_custom(func(i: int, j: int) -> bool: return how[i] > how[j])
					by.resize(3)
					by.sort()
					who = PackedInt32Array(by)
				who.resize(3)
				s.set_pixel(x, y, Color8(who[0], who[1], who[2]))
		slices.append(s)
	var about := ImageTexture3D.new()
	about.create(Image.FORMAT_RGB8, many.x, many.y, many.z, false, slices)
	var d := Resource.new()
	d.set_meta("seen", seen)
	d.set_meta("of", about)
	d.set_meta("rooms", ImageTexture.create_from_image(im))
	d.set_meta("lo", Vector4(lo.x, lo.y, lo.z, CELL))
	d.set_meta("n", Vector4(many.x, many.y, many.z, of.mipmaps - 1))
	var edge := float(pad) / of.width
	d.set_meta("edge", Vector4(edge, 1.0 - 2.0 * edge, 0, 0))
	print("ROOMS ", OwnLight.rooms_of(site), " rooms ", n, " places ", many, " most about one ", most, " saved ", ResourceSaver.save(d, OwnLight.rooms_of(site), ResourceSaver.FLAG_COMPRESS))
	quit()
	OS.kill(OS.get_process_id())

## The engine lets no one copy that picture: it is read point by point. Ten bits a colour, of up to two (the engine
## halves what it writes there) -> nine and an exponent.
const READ := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2DArray from;
layout(set = 0, binding = 1, std430) restrict writeonly buffer Out { uint to[]; };
layout(push_constant, std430) uniform P { int w, m, side, no; } p;
void main() {
	ivec2 q = ivec2(gl_GlobalInvocationID.xy);
	if (q.x >= p.side || q.y >= p.side) return;
	vec3 c = texelFetch(from, ivec3(q, p.w), p.m).rgb * 2.0;
	float most = max(c.r, max(c.g, c.b));
	uint o = 0u;
	if (most > 0.0) {
		int e = max(0, int(floor(log2(most))) + 16);
		float k = exp2(float(e - 24));
		if (floor(most / k + 0.5) > 511.0) { e++; k *= 2.0; }
		uvec3 u = uvec3(floor(c / k + 0.5));
		o = u.r | u.g << 9 | u.b << 18 | uint(e) << 27;
	}
	to[q.y * p.side + q.x] = o;
}
"""
var _sh := RID()
var _pipe := RID()
var _near := RID()

func _read(rd: RenderingDevice, atlas: RID, w: int, m: int, side: int) -> PackedByteArray:
	if not _sh.is_valid():
		var src := RDShaderSource.new()
		src.source_compute = READ
		var sp := rd.shader_compile_spirv_from_source(src)
		if sp.compile_error_compute != "":
			print("ROOMS ", sp.compile_error_compute)
		_sh = rd.shader_create_from_spirv(sp)
		_pipe = rd.compute_pipeline_create(_sh)
		_near = rd.sampler_create(RDSamplerState.new())
	var buf := rd.storage_buffer_create(side * side * 4)
	var a := RDUniform.new()
	a.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	a.binding = 0
	a.add_id(_near)
	a.add_id(atlas)
	var b := RDUniform.new()
	b.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	b.binding = 1
	b.add_id(buf)
	var set0 := rd.uniform_set_create([a, b], _sh, 0)
	var l := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(l, _pipe)
	rd.compute_list_bind_uniform_set(l, set0, 0)
	rd.compute_list_set_push_constant(l, PackedInt32Array([w, m, side, 0]).to_byte_array(), 16)
	rd.compute_list_dispatch(l, ceili(side / 8.0), ceili(side / 8.0), 1)
	rd.compute_list_end()
	var out := rd.buffer_get_data(buf)
	rd.free_rid(set0)
	rd.free_rid(buf)
	return out
