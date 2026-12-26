// Hash and value noise shared by the yard's shaders (ported from glsl.js).
mediump float tt_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
mediump vec2 tt_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
mediump float tt_hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
// The noise itself is read, not worked out: a lattice of cells, and tiles of thirty-two with
// their octaves already added up (tools/bake_noise.py).
global uniform sampler2D g_cells : filter_linear, repeat_enable;
global uniform sampler2D g_fbm : filter_linear_mipmap, repeat_enable;
global uniform sampler2D g_fbm3 : filter_linear_mipmap, repeat_enable;
mediump float tt_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	return textureLod(g_cells, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0, 0.0).r;
}
mediump float tt_noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	mediump float z = f.z;
	mediump vec2 c = textureLod(g_cells, (i.xy + vec2(37.0, 17.0) * i.z + f.xy + 0.5) / 256.0, 0.0).rg;
	return mix(c.r, c.g, z);
}
mediump float tt_fbm(vec2 p) { return texture(g_fbm, p / 32.0, -0.5).r; }
mediump float tt_fbm3(vec2 p) { return texture(g_fbm3, p / 32.0, -0.5).r; }
