// A migrated map's still things: their own maps under the light baked for them (tools/unreal/maps.py).
// Written as the engine's own ambient light, so what lies on them (blood, holes) and the corners' shade hold.
uniform sampler2D t_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_o : filter_linear_mipmap_anisotropic, repeat_enable; // occlusion, roughness, metal, height
uniform vec4 adj = vec4(1.0); // brightness, saturation
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 orm = vec4(1.0); // how much of each; w the relief
uniform sampler2DArray l_rgb : filter_linear, repeat_disable;
uniform sampler2DArray l_lean : filter_linear, repeat_disable;
uniform float l_gain = 1.0;
uniform vec3 l_least = vec3(0.0); // what the eye makes out where nothing was lit
global uniform float g_pre;
#include "res://shaders/map/rooms.gdshaderinc"
uniform vec3 l_moon = vec3(0.0); // what the moon sends, and where it is: its shadows are in the lean's fourth
uniform vec3 l_moon_to = vec3(0.0, 1.0, 0.0);
varying vec2 v_uv3;
varying flat float v_layer;
varying vec3 v_at; // in the world
#ifdef HERD
varying vec3 v_own; // the light of its place, and its lean
varying flat vec3 v_lean;
#endif

void vertex() {
#ifdef HERD
	// one of many: each brings the light that is where it stands, at its foot and higher up
	v_uv3 = UV;
	v_layer = -1.0;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 up = m * VERTEX;
	v_own = INSTANCE_CUSTOM.rgb * mix(1.0, COLOR.r, clamp((up.y - 0.3) / max(COLOR.a - 0.3, 0.1), 0.0, 1.0));
	v_lean = vec3(INSTANCE_CUSTOM.a, COLOR.gb);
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
#else
	v_uv3 = CUSTOM0.xy;
	v_layer = CUSTOM0.z;
#endif
	v_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 own(vec3 c, vec4 a) {
	return max(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, a.y), 0.0) * a.x;
}
vec3 relief(sampler2D t, vec2 uv, float k) {
	vec2 n = (texture(t, uv).rg * 2.0 - 1.0) * k;
	return vec3(n, sqrt(max(1.0 - dot(n, n), 0.0)));
}
// which of two surfaces is on top: `paint` how much of it was laid, `h` how high the under one stands there
float over(float paint, float h, float sharp) {
	return clamp(mix(-sharp, sharp + 1.0, clamp(h - 1.0 + paint * 2.0, 0.0, 1.0)), 0.0, 1.0);
}
// the baked light at a point, for a normal in the world
vec3 baked(vec2 uv2, vec3 n) {
#ifdef HERD
	float d = dot(v_lean, n);
#ifdef CLOTH
	d = max(1.0 + d, 0.0) * 0.62 + max(1.0 - d, 0.0) * 0.38; // (a leaf: some of it comes through)
#else
	d = max(1.0 + d, 0.0);
#endif
	return v_own * d * (l_gain * rooms(v_at) * g_pre) + l_least * g_pre;
#else
	if (v_layer < -0.5) return l_least * g_pre;
	vec3 at = vec3(uv2, floor(v_layer + 0.5));
	vec4 l = texture(l_lean, at);
	vec3 c = texture(l_rgb, at).rgb * max(dot((l.xyz - 0.5) * 1.2, n) + 0.282, 0.0);
	float seen = clamp(l.a * 20.0 - 9.5, 0.0, 1.0);
	c += l_moon * (seen * seen * max(dot(n, l_moon_to), 0.0));
	return c * (l_gain * rooms(v_at) * g_pre) + l_least * g_pre;
#endif
}
// for the engine: what was baked, or (on doors: they move) nothing, and it takes that of the air
#ifdef HERD
#define LIT(n) vec4(baked(UV2, n), 1.0)
#else
#define LIT(n) (v_layer < -1.5 ? vec4(0.0) : vec4(baked(UV2, n), 1.0))
#endif
// leaves so small that they thin out by distance are kept as thick as they are
float thick(sampler2D t, vec2 uv, float a) {
	vec2 s = vec2(textureSize(t, 0));
	vec2 d = max(abs(dFdx(uv * s)), abs(dFdy(uv * s)));
	return a * (1.0 + clamp(log2(max(max(d.x, d.y), 1.0)), 0.0, 6.0) * 0.25);
}
