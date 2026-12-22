extends SceneTree
## How much of the sky each spot of the yard sees, and which way: world/open.res, a metre a cell,
## for the light of the day in the lanes (shaders/day.gdshaderinc). Of every way up from a spot,
## which the stacks leave open; a: how much of the sky, rgb: twice the mean open way, about a half.
##   (needs a graphics driver) godot --path godot -s tools/bake_open.gd

const N := Vector3i(256, 16, 128)
const TEST := """#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) readonly buffer A { float h[]; }; // the yard's heights, 8 a metre
layout(set = 0, binding = 1, std430) writeonly buffer B { uint o[]; };
layout(push_constant) uniform P { int from; int w; int hh; int pad; } p;
const ivec3 N = ivec3(256, 16, 128);
float top(vec2 q) {
	ivec2 c = ivec2(floor(q * 8.0));
	if (c.x < 0 || c.y < 0 || c.x >= p.w || c.y >= p.hh) return 0.0;
	return h[c.y * p.w + c.x];
}
void main() {
	int i = p.from + int(gl_GlobalInvocationID.x);
	if (i >= N.x * N.y * N.z) return;
	vec3 at = vec3(i % N.x, (i / N.x) % N.y, i / (N.x * N.y)) + 0.5;
	// a cell inside a stack says what the nearest open spot beside it sees
	if (top(at.xz) > at.y) {
		float best = 1e9;
		vec3 to = at;
		for (int y = -14; y <= 14; y++) for (int x = -14; x <= 14; x++) {
			vec2 q = at.xz + vec2(x, y) * 0.25;
			float d = length(vec2(x, y)) * 0.25;
			if (d < best && top(q) < at.y) { best = d; to = vec3(q.x, at.y, q.y); }
		}
		float up = top(at.xz) - at.y;
		if (up + 0.05 < best) to = vec3(at.x, at.y + up + 0.05, at.z);
		at = to;
	}
	const int R = 96;
	float open = 0.0;
	vec3 way = vec3(0.0);
	for (int k = 0; k < R; k++) {
		float y = (float(k) + 0.5) / float(R); // (even over the half sphere)
		float a = float(k) * 2.39996323;
		vec3 d = vec3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y));
		bool hit = false;
		float t = 0.15;
		for (int s = 0; s < 90; s++) {
			vec3 q = at + d * t;
			if (q.y > 16.5 || t > 70.0) break;
			if (top(q.xz) > q.y) { hit = true; break; }
			t += 0.2 + t * 0.03;
		}
		if (!hit) { open += 1.0; way += d; }
	}
	open /= float(R);
	way /= float(R); // (over the half sphere: 0, 0.5, 0 under a bare sky)
	o[i] = packUnorm4x8(vec4(way + 0.5, open));
}"""

func _initialize() -> void:
	await process_frame
	var w: Node3D = load("res://world/world.scn").instantiate()
	w.adopt_baked()
	var img: Image = w.cover_map().get_image()
	img.convert(Image.FORMAT_RF)
	var rd := RenderingServer.create_local_rendering_device()
	var src := RDShaderSource.new()
	src.source_compute = TEST
	var spirv := rd.shader_compile_spirv_from_source(src)
	if spirv.compile_error_compute != "":
		push_error(spirv.compile_error_compute)
	var sh := rd.shader_create_from_spirv(spirv)
	var pipe := rd.compute_pipeline_create(sh)
	var by := img.get_data()
	var bufs := [rd.storage_buffer_create(by.size(), by), rd.storage_buffer_create(N.x * N.y * N.z * 4)]
	var us: Array[RDUniform] = []
	for i in 2:
		var u := RDUniform.new()
		u.binding = i
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.add_id(bufs[i])
		us.append(u)
	var set0 := rd.uniform_set_create(us, sh, 0)
	const PART := 1 << 16
	for from in range(0, N.x * N.y * N.z, PART):
		var cl := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(cl, pipe)
		rd.compute_list_bind_uniform_set(cl, set0, 0)
		rd.compute_list_set_push_constant(cl, PackedInt32Array([from, img.get_width(), img.get_height(), 0]).to_byte_array(), 16)
		rd.compute_list_dispatch(cl, PART / 64, 1, 1)
		rd.compute_list_end()
		rd.submit()
		rd.sync()
	var out := rd.buffer_get_data(bufs[1])
	var l: Array[Image] = []
	var size := N.x * N.y * 4
	var sum := 0.0
	for z in N.z:
		l.append(Image.create_from_data(N.x, N.y, false, Image.FORMAT_RGBA8, out.slice(z * size, (z + 1) * size)))
		for x in N.x:
			sum += out[z * size + x * 4 + 3]
	print("open: the ground sees %.3f of the sky" % (sum / (N.x * N.z * 255.0)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGBA8, N.x, N.y, N.z, false, l)
	print("save ", ResourceSaver.save(t, "res://world/open.res", ResourceSaver.FLAG_COMPRESS), " ", FileAccess.get_file_as_bytes("res://world/open.res").size())
	quit()
