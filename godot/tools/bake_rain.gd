extends SceneTree
## The storm's water, drawn once and then only read: world/crowns.res, what a drop throws up where it
## lands (eight of them, a row each, in eight moments of their short life), and world/rings.res, the
## rings on standing water, ten cells of them a tile, that go round in time (scripts/rain.gd).
##   (needs a graphics driver) godot --path godot -s tools/bake_rain.gd

const RINGS := Vector3i(256, 256, 32)
const CROWN := 128
const HEAD := """#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) writeonly buffer B { vec4 o[]; };
layout(push_constant) uniform P { int from; int w; int h; int d; } p;
float h1(float n) { return fract(sin(n) * 43758.5453); }
vec2 hash22(vec2 q) {
	vec3 p3 = fract(vec3(q.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
"""
const RING := """void main() {
	int i = p.from + int(gl_GlobalInvocationID.x);
	if (i >= p.w * p.h * p.d) return;
	vec2 q = (vec2(i % p.w, (i / p.w) % p.h) + 0.5) / vec2(p.w, p.h) * 10.0;
	float t = (float(i / (p.w * p.h)) + 0.5) / float(p.d);
	vec2 cell = floor(q), acc = vec2(0.0);
	for (int j = -1; j <= 1; j++) for (int k = -1; k <= 1; k++) {
		vec2 c = cell + vec2(k, j);
		vec2 h = hash22(mod(c, 10.0) + 41.0);
		float phase = fract(t + h.x * 7.0);
		vec2 d = q - (c + h);
		float r = length(d);
		float at = r - phase * 1.1;
		float w = exp(-81.0 * at * at) * (1.0 - phase) * (1.0 - phase);
		acc += (r > 1e-4 ? d / r : vec2(0.0)) * w * sin(at * 40.0);
	}
	o[gl_GlobalInvocationID.x] = vec4(acc * 0.5 + 0.5, 0.0, 1.0);
}"""
# (a ring that opens on the water, a torn sheet that stands on it, and beads thrown out of its rim)
const SPLASH := """void main() {
	int i = p.from + int(gl_GlobalInvocationID.x);
	if (i >= p.w * p.h) return;
	ivec2 at = ivec2(i % p.w, i / p.w);
	int n = p.d;
	float t = (float(at.x / n) + 0.5) / 8.0, seed = float(at.y / n) * 6.13 + 1.7, a = 0.0;
	for (int s = 0; s < 4; s++) {
		vec2 q = (vec2(at % n) + vec2(0.25 + 0.5 * (s & 1), 0.25 + 0.5 * (s >> 1))) / float(n) * 2.0 - 1.0;
		q.y = -q.y;
		for (int k = 0; k < 7; k++) {
			float r1 = h1(seed + float(k) * 1.71), r2 = h1(seed * 1.3 + float(k) * 3.17 + 5.0);
			float u = r1 * 2.0 - 1.0;
			vec2 d = q - vec2(u * (0.22 + 0.62 * t), -0.86 + (0.55 + 0.85 * r2 * (1.0 - 0.4 * u * u)) * 1.35 * t * (1.9 - t));
			d.y *= 0.65;
			a += exp(-dot(d, d) * (110.0 + 260.0 * r1)) * (0.5 + r2);
		}
		float open_w = 0.2 + 0.72 * t;
		float e = length(vec2(q.x / open_w, (q.y + 0.84) / (0.06 + 0.1 * t)));
		a += 0.4 * exp(-(e - 1.0) * (e - 1.0) * 14.0) * (1.0 - 0.6 * t);
		float rim = -0.84 + sin(3.14159265 * min(t * 1.15, 1.0)) * (0.45 + 0.4 * sin(q.x * 9.0 + seed) * sin(q.x * 23.0 + seed * 2.0));
		float side = abs(q.x) / (open_w * 0.9);
		a += (0.1 + 0.5 * smoothstep(0.55, 0.95, side)) * (1.0 - smoothstep(0.95, 1.1, side)) * step(-0.84, q.y) * (1.0 - smoothstep(rim - 0.08, rim, q.y)) * (1.0 - t);
	}
	o[gl_GlobalInvocationID.x] = vec4(a * 0.125); // (half of it: a bead burns brighter than one)
}"""

func _draw(src: String, w: int, h: int, d: int, n: int) -> PackedFloat32Array:
	var rd := RenderingServer.create_local_rendering_device()
	var s := RDShaderSource.new()
	s.source_compute = HEAD + src
	var spirv := rd.shader_compile_spirv_from_source(s)
	assert(spirv.compile_error_compute == "", spirv.compile_error_compute)
	var sh := rd.shader_create_from_spirv(spirv)
	var pipe := rd.compute_pipeline_create(sh)
	var out := PackedFloat32Array()
	const PART := 1 << 18
	var buf := rd.storage_buffer_create(PART * 16)
	var u := RDUniform.new()
	u.binding = 0
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.add_id(buf)
	var us := rd.uniform_set_create([u], sh, 0)
	for from in range(0, n, PART):
		var cl := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(cl, pipe)
		rd.compute_list_bind_uniform_set(cl, us, 0)
		rd.compute_list_set_push_constant(cl, PackedInt32Array([from, w, h, d]).to_byte_array(), 16)
		rd.compute_list_dispatch(cl, PART / 64, 1, 1)
		rd.compute_list_end()
		rd.submit()
		rd.sync()
		out.append_array(rd.buffer_get_data(buf, 0, mini(PART, n - from) * 16).to_float32_array())
	rd.free()
	return out

func _initialize() -> void:
	var n := RINGS.x * RINGS.y
	var f := _draw(RING, RINGS.x, RINGS.y, RINGS.z, n * RINGS.z)
	var slices: Array[Image] = []
	var least := 1.0
	var most := 0.0
	for z in RINGS.z:
		var b := PackedByteArray()
		b.resize(n * 2)
		for i in n:
			for c in 2:
				var x := f[(z * n + i) * 4 + c]
				least = minf(least, x)
				most = maxf(most, x)
				b[i * 2 + c] = clampi(roundi(x * 255.0), 0, 255)
		slices.append(Image.create_from_data(RINGS.x, RINGS.y, false, Image.FORMAT_RG8, b))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RG8, RINGS.x, RINGS.y, RINGS.z, false, slices)
	print("rings %.3f to %.3f, save %d" % [least, most, ResourceSaver.save(t, "res://world/rings.res", ResourceSaver.FLAG_COMPRESS)])
	var w := CROWN * 8
	f = _draw(SPLASH, w, w, CROWN, w * w)
	var b := PackedByteArray()
	b.resize(w * w)
	most = 0.0
	for i in w * w:
		most = maxf(most, f[i * 4])
		b[i] = clampi(roundi(f[i * 4] * 255.0), 0, 255)
	var im := Image.create_from_data(w, w, false, Image.FORMAT_R8, b)
	im.save_png("user://crowns.png")
	im.generate_mipmaps()
	print("crowns to %.3f, save %d" % [most, ResourceSaver.save(ImageTexture.create_from_image(im), "res://world/crowns.res", ResourceSaver.FLAG_COMPRESS)])
	quit()
