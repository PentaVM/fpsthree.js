// A migrated map's still things: their own maps under the light baked for them (tools/unreal/maps.py).
// Written as the engine's own ambient light, so what lies on them (blood, holes) and the corners' shade hold.
uniform sampler2D t_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_o : filter_linear_mipmap, repeat_enable; // occlusion, roughness, metal, height
uniform vec4 adj = vec4(1.0); // brightness, saturation
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 orm = vec4(1.0); // how much of each; w the relief
uniform sampler2DArray l_rgb : filter_linear, repeat_disable;
uniform sampler2DArray l_lean : filter_linear, repeat_disable;
uniform float l_gain = 1.0;
uniform vec3 l_least = vec3(0.0); // what the eye makes out where nothing was lit
global uniform float g_pre;
#include "res://shaders/spark.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_MOBILE && !defined(ENGINE_LIT)
// (where the lighter renderer draws they light themselves: own.gdshaderinc)
#define OWN
#ifdef FIRST
render_mode unshaded, fog_disabled;
#else
#ifdef CUT
// Leaves, wire, cloth: drawn twice. First only how near they are, with their one picture (FIRST: scripts/site.gd), and
// then their light, of the nearest alone. With all of it in one go, each of the four or five that stood one behind
// another in a wood was lit in full and the next painted over it.
#ifdef ONCE
// (far away: in one go after all, scripts/herds.gd. There each is a few points, and drawing it twice cost more than lighting it.
// So drawn it throws no shadow: by night only what the torch does not reach is)
render_mode unshaded, depth_draw_always;
#else
render_mode unshaded, depth_draw_never;
#endif
#else
render_mode unshaded;
#endif
#include "res://shaders/map/own.gdshaderinc"
#endif
#endif
#include "res://shaders/map/rooms.gdshaderinc"
uniform vec3 l_moon = vec3(0.0); // what the moon sends, and where it is: its shadows are in the lean's fourth
uniform vec3 l_moon_to = vec3(0.0, 1.0, 0.0);
// who stands about in the sun (site.gd), four to each: x, the height of their feet, z, how tall
global uniform mat4 g_men;
global uniform mat4 g_men_too;
float men(vec3 p, mat4 m) { // how much of the sun four of them leave at p: each a post, narrower at the legs and the head
	vec4 dx = m[0] - p.x, dz = m[2] - p.z;
	vec3 l = l_moon_to;
	vec4 t = max((dx * l.x + dz * l.z) / (l.x * l.x + l.z * l.z), 0.0);
	vec4 ex = dx - t * l.x, ez = dz - t * l.z, y = (p.y + t * l.y - m[1]) / m[3];
	vec4 r = 0.17 + 0.1 * smoothstep(0.38, 0.62, y) - 0.14 * smoothstep(0.8, 0.9, y);
	vec4 w = (1.0 - smoothstep(r * r * 0.5, r * r * 1.7, ex * ex + ez * ez)) * smoothstep(-0.02, 0.03, y) * (1.0 - smoothstep(0.97, 1.03, y));
	return 1.0 - max(max(w.x, w.y), max(w.z, w.w));
}
varying vec2 v_uv3;
varying flat float v_layer;
varying float v_fine; // 0: one texel is the light of the whole piece, all round
varying float v_room; // how much of its light the place is shown at
varying vec3 v_at; // in the world
#ifdef OWN
varying vec3 v_n; // (which way it faces there, and how its pictures lie on it)
varying vec3 v_t;
varying vec3 v_s;
#endif
#ifdef HERD
varying vec3 v_own; // the light of its place, and its lean
varying flat vec3 v_lean;
#endif

void vertex() {
#ifdef HERD
	// one of many: each brings the light that is where it stands, at its foot and higher up
	mat3 m = mat3(MODEL_MATRIX);
	vec3 up = m * VERTEX;
#ifndef FIRST
	v_uv3 = UV;
	v_layer = -1.0;
	v_own = INSTANCE_CUSTOM.rgb * mix(1.0, COLOR.r, clamp((up.y - 0.3) / max(COLOR.a - 0.3, 0.1), 0.0, 1.0));
	v_lean = vec3(INSTANCE_CUSTOM.a, COLOR.gb);
#endif
#ifdef SWAY
	vec3 at = MODEL_MATRIX[3].xyz;
	float w = TIME * 1.1 + dot(at.xz, vec2(0.37, 0.53));
	float h = clamp(up.y * 0.22, 0.0, 1.0);
	vec2 by = vec2(sin(w) + 0.5 * sin(w * 2.3 + 1.0), 0.7 * sin(w * 1.3 + 2.0)) * (0.035 * h * h * min(up.y, 6.0) * 0.4 + 0.012 * h);
	float f = TIME * 4.7 + dot(up + at, vec3(2.1, 1.7, 2.6));
	by += vec2(sin(f), cos(f * 0.83)) * (0.006 * clamp(up.y * 2.0, 0.0, 1.0));
	VERTEX += (vec3(by.x, 0.0, by.y) * m) / dot(m[0], m[0]);
#endif
	COLOR = vec4(1.0);
#elif !defined(FIRST)
	v_uv3 = CUSTOM0.xy;
	v_layer = CUSTOM0.z;
	v_fine = CUSTOM0.w;
#endif
#ifndef FIRST
	v_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_room = rooms(v_at);
#ifdef OWN
	v_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
#ifndef FLAT
	v_t = normalize(MODEL_NORMAL_MATRIX * TANGENT);
	v_s = normalize(MODEL_NORMAL_MATRIX * BINORMAL);
#endif
#endif
#endif
}

mediump vec3 own(vec3 c, vec4 a) {
	mediump vec3 b = c;
	mediump vec2 k = a.xy;
	return max(mix(vec3(dot(b, vec3(0.2126, 0.7152, 0.0722))), b, k.y), 0.0) * k.x;
}
mediump vec3 relief(sampler2D t, vec2 uv, float k) {
	mediump float by = k;
	mediump vec2 n = (texture(t, uv).rg * 2.0 - 1.0) * by;
	return vec3(n, sqrt(max(1.0 - dot(n, n), 0.0)));
}
// the same where the screen's own steps cannot be told (within a branch): dx, dy of the uv
mediump vec3 relief_at(sampler2D t, vec2 uv, vec2 dx, vec2 dy, float k) {
	mediump float by = k;
	mediump vec2 n = (textureGrad(t, uv, dx, dy).rg * 2.0 - 1.0) * by;
	return vec3(n, sqrt(max(1.0 - dot(n, n), 0.0)));
}
// which of two surfaces is on top: `paint` how much of it was laid, `h` how high the under one stands there
mediump float over(float paint, float h, float sharp) {
	return clamp(mix(-sharp, sharp + 1.0, clamp(h - 1.0 + paint * 2.0, 0.0, 1.0)), 0.0, 1.0);
}
// the baked light (and that of the lamps: tools/unreal/lamps.py) at a point, for a normal in the world and that of the face it is the relief of
// (from: where most of it comes from, as long as all of it comes from there: for shine below)
vec3 baked(vec2 uv2, vec3 n, vec3 face, out vec3 from) {
	from = vec3(0.0);
#ifdef HERD
	float d = dot(v_lean, n);
#ifdef CLOTH
	d = max(1.0 + d, 0.0) * 0.62 + max(1.0 - d, 0.0) * 0.38; // (a leaf: some of it comes through)
#else
	d = max(1.0 + d, 0.0);
#endif
	return v_own * d * (l_gain * g_pre) + l_least * g_pre;
#else
	if (v_layer < -0.5) return l_least * g_pre;
	vec3 at = vec3(uv2, floor(v_layer + 0.5));
	mediump vec4 l = texture(l_lean, at);
	from = (l.xyz - 0.50196) * 6.0;
	vec3 c = texture(l_rgb, at).rgb * max(dot(from, n - face * v_fine) + 1.0, 0.0);
	if (l_moon.z > 0.0) {
		mediump float seen = clamp(l.a * 20.0 - 9.5, 0.0, 1.0);
		seen *= seen * max(dot(n, l_moon_to), 0.0) * v_room;
		if (l_moon.x > 1.0 && seen > 0.0) seen *= men(v_at, g_men) * men(v_at, g_men_too); // (by day)
		c += l_moon * seen;
	}
	return c * (l_gain * g_pre) + l_least * g_pre;
#endif
}
// what a lamp gives back off what is smooth, by the light baked there and where it comes from
vec3 shine(vec3 lit, vec3 from, vec3 n, vec3 face, vec3 eye, float rough, vec3 f0) {
	float len = length(from);
	float some = smoothstep(0.45, 0.95, dot(from, face)) * step(0.5, len);
	if (some <= 0.0 || rough > 0.75) return vec3(0.0);
	vec3 l = from / len;
	vec3 h = normalize(l + eye);
	float a = max(rough * rough, 0.06), nl = max(dot(n, l), 0.0), nv = max(dot(n, eye), 0.05), nh = max(dot(n, h), 0.0);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float x = 1.0 - max(dot(l, h), 0.0);
	float x2 = x * x;
	// (its strength by what the face gets of it, of which `lit` is that of the relief)
	float g = a * a / (d * d) * 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 0.02) * some * (1.0 - smoothstep(0.6, 0.75, rough));
	return lit * (f0 + (1.0 - f0) * (x2 * x2 * x)) * min(g, 12.0);
}
// for the engine: what was baked; doors, that move, have with them what falls on each side of them
#ifdef HERD
#define LIT(n, face, from) vec4(baked(UV2, n, face, from), 1.0)
#else
#define LIT(n, face, from) (v_layer < -1.5 ? vec4(vec3(v_uv3, v_fine) * (l_gain * g_pre) + l_least * g_pre, 1.0) : vec4(baked(UV2, n, face, from), 1.0))
#endif
// leaves so small that they thin out by distance are kept as thick as they are
uniform float t_fine = 1.0; // (how many times larger their picture is than the one there now: scripts/near.gd)
float thick(sampler2D t, vec2 uv, float a) {
	vec2 s = vec2(textureSize(t, 0)) * t_fine;
	vec2 d = max(abs(dFdx(uv * s)), abs(dFdy(uv * s)));
	return a * (1.0 + clamp(log2(max(max(d.x, d.y), 1.0)), 0.0, 6.0) * 0.25);
}
// which way it faces, in the world (what is seen from behind, turned to him), and with the relief n on it
#ifdef OWN
#define FACE (normalize(v_n) * (FRONT_FACING ? 1.0 : -1.0))
#ifdef FLAT
#define TURNED(n, face) (face)
#else
#define TURNED(n, face) normalize(v_t * n.x + v_s * n.y + face * n.z)
#endif
#else
#define FACE (mat3(INV_VIEW_MATRIX) * normalize(NORMAL))
#define TURNED(n, face) (mat3(INV_VIEW_MATRIX) * normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z))
#endif
// The end of each: c its colour, m its folds, roughness and metal, gloss, wn and face as above, e what it sends out,
// through how much of a light behind it comes by. (`from` is the caller's own.)
#ifdef OWN
#define SHOWN(c, m, gloss, wn, face, e, through) { vec3 to_eye = CAMERA_POSITION_WORLD - v_at; float off = length(to_eye); to_eye /= off; vec3 lit = LIT(wn, face, from).rgb; ALBEDO = own_light(v_at, wn, to_eye, off, c, m.z, m.y, gloss, m.x, lit, shine(lit, from, wn, face, to_eye, m.y, mix(vec3(0.04), c, m.z)) + e, through); }
#define SPARKS_TOO
#else
#define SHOWN(c, m, gloss, wn, face, e, through) ALBEDO = c; AO = m.x; AO_LIGHT_AFFECT = 0.0; ROUGHNESS = m.y; METALLIC = m.z; IRRADIANCE = LIT(wn, face, from); EMISSION = shine(IRRADIANCE.rgb, from, wn, face, mat3(INV_VIEW_MATRIX) * VIEW, m.y, mix(vec3(0.04), c, m.z)) + e; NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
#define SPARKS_TOO SPARKS
#endif
