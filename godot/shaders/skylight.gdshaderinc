// The yard's sky as a thing in it sees it: what lights it from all round and what shines on it (tools/bake_skylight.py).
// The engine's own way of asking the same was a fifth of what a phone's card did at each pixel. Where there is no
// such sky (a map of its own light, the arsenal's turntable), g_skylight.w is nothing and the engine's way stands.
#ifndef TT_SKYLIGHT
#define TT_SKYLIGHT
global uniform sampler2D g_sky : filter_linear_mipmap, repeat_disable; // an octahedron unfolded; each smaller copy as a rougher thing sees it
global uniform vec4 g_skylight; // a bolt's light on the clouds, added to it; w: how much of all of it
vec2 tt_fold(vec3 d) {
	vec3 a = abs(d);
	vec2 p = d.xz / (a.x + a.y + a.z);
	if (d.y < 0.0) p = (1.0 - abs(p.yx)) * vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
	return p * 0.4375 + 0.5;
}
mediump vec3 tt_round(vec3 n) { mediump vec3 s = textureLod(g_sky, tt_fold(n), 4.0).rgb, b = g_skylight.rgb; return s + b; }
// (all: the light from all round, what of it gets in already taken off; shine: what stands where it would be mirrored)
mediump vec3 tt_lit(vec3 all_, vec3 shine_, float nv_, vec3 albedo_, float metal_, float rough_, float spec_) {
	mediump vec3 all = all_, shine = shine_, albedo = albedo_;
	mediump float nv = nv_, metal = metal_, rough = rough_, spec = spec_;
	mediump vec4 e = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
	mediump float a = min(e.x * e.x, exp2(-9.28 * nv)) * e.x + e.y;
	mediump vec3 f0 = mix(vec3(0.16 * spec * spec), albedo, metal);
	return all * albedo * (1.0 - metal) + shine * (f0 * (e.z - 1.04 * a) + (e.w + 1.04 * a) * clamp(50.0 * f0.g, metal, 1.0));
}
mediump vec3 tt_skylight(vec3 n, vec3 v, vec3 albedo, float metal, float rough, float spec, float ao) {
	vec3 r = mix(reflect(-v, n), n, rough * rough);
	mediump float over = clamp(1.0 + dot(r, n), 0.0, 1.0); // (on a thin rail's edge n is longer than one: unbounded, that was a white spark)
	mediump float bolt = 1.0 + g_skylight.b, in_it = ao;
	mediump vec3 shine = textureLod(g_sky, tt_fold(r), sqrt(rough) * 4.0).rgb;
	shine *= over * over * bolt;
	return tt_lit(tt_round(n) * in_it, shine, clamp(dot(n, v), 0.0, 1.0), albedo, metal, rough, spec);
}
// (before SPARKS, when what a thing is made of has been said)
#define SKYLIGHT if (g_skylight.w > 0.0) EMISSION += tt_skylight(mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, ALBEDO, METALLIC, ROUGHNESS, SPECULAR, AO) * g_skylight.w;
#define SKYLIGHT_DULL if (g_skylight.w > 0.0) EMISSION += tt_round(mat3(INV_VIEW_MATRIX) * NORMAL) * ALBEDO * ((1.0 - METALLIC) * AO * g_skylight.w);
#endif
