// The dead (scripts/crowd.gd). One mesh each, bound to 29 bones whose every movement is a line of `poses`; what each of
// them is doing now is a line of `live`: which lines and how much of each, what he has lost, where he was hit, or, once
// he has fallen, the bones themselves. So a crowd costs the processor a line of numbers a head, and nothing is lost of it.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
global uniform float g_wet;
global uniform float g_pre;
#ifndef SHADE // (what only throws a shadow must not hold the picture of them)
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#define BURLEY
#include "res://shaders/map/lamps.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
#endif
uniform sampler2D poses : filter_linear, repeat_disable;
uniform sampler2D live : filter_nearest, repeat_disable;
uniform sampler2DArray skins : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray reliefs : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 cuts[12]; // where each limb comes off, and the bone there
uniform vec3 waist;
uniform vec3 neck;
uniform float meat_layer = 19.0;
instance uniform int row = 0;
const int OWN = 12; // where a line's own bones begin
varying vec3 v_rest;
varying float v_gore;
varying flat vec3 v_kind; // layer, stuff, seed
varying float v_open;
varying float v_up;
varying flat vec4 v_w0;
varying flat vec4 v_w1;
varying flat vec4 v_w2;
varying flat vec4 v_w3;

void bone(int b, vec4 a, float on, out vec4 x, out vec4 y, out vec4 z) {
	if (a.w > 0.5) { // (fallen: his own)
		x = texelFetch(live, ivec2(OWN + b * 3, row), 0);
		y = texelFetch(live, ivec2(OWN + b * 3 + 1, row), 0);
		z = texelFetch(live, ivec2(OWN + b * 3 + 2, row), 0);
		return;
	}
	vec2 px = 1.0 / vec2(textureSize(poses, 0));
	float u = (float(b) * 3.0 + 0.5) * px.x, v = (a.x + 0.5) * px.y;
	x = textureLod(poses, vec2(u, v), 0.0);
	y = textureLod(poses, vec2(u + px.x, v), 0.0);
	z = textureLod(poses, vec2(u + 2.0 * px.x, v), 0.0);
	if (on > 0.001) {
		v = (a.y + 0.5) * px.y;
		x = mix(x, textureLod(poses, vec2(u, v), 0.0), on);
		y = mix(y, textureLod(poses, vec2(u + px.x, v), 0.0), on);
		z = mix(z, textureLod(poses, vec2(u + 2.0 * px.x, v), 0.0), on);
	}
}
mat3 turned(vec3 w) {
	float a = length(w);
	if (a < 1e-4) return mat3(1.0);
	vec3 k = w / a;
	float s = sin(a), c = cos(a);
	return mat3(vec3(c + k.x * k.x * (1.0 - c), k.y * k.x * (1.0 - c) + k.z * s, k.z * k.x * (1.0 - c) - k.y * s),
		vec3(k.x * k.y * (1.0 - c) - k.z * s, c + k.y * k.y * (1.0 - c), k.z * k.y * (1.0 - c) + k.x * s),
		vec3(k.x * k.z * (1.0 - c) + k.y * s, k.y * k.z * (1.0 - c) - k.x * s, c + k.z * k.z * (1.0 - c)));
}
int over(int c) { return c == 10 ? 1 : (c == 3 || c == 5 || c == 7 || c == 9 ? c - 1 : 0); } // (the hand goes with the forearm, a helmet with the head)

void vertex() {
	vec4 now = texelFetch(live, ivec2(0, row), 0);
	vec4 has = texelFetch(live, ivec2(1, row), 0);
	v_rest = VERTEX;
	v_kind = vec3(floor(CUSTOM2.x * 255.0 + 0.5), floor(CUSTOM2.z * 255.0 + 0.5), has.x);
	v_w0 = vec4(0.0);
	v_w1 = vec4(0.0);
	v_w2 = vec4(0.0);
	v_w3 = vec4(0.0);
	if (!IN_SHADOW_PASS) { // (a shadow has no wounds)
		v_w0 = texelFetch(live, ivec2(4, row), 0);
		v_w1 = texelFetch(live, ivec2(5, row), 0);
		v_w2 = texelFetch(live, ivec2(6, row), 0);
		v_w3 = texelFetch(live, ivec2(7, row), 0);
	}
	// ---- what is off is drawn in to the middle of the cut
	int cut = int(CUSTOM2.y * 255.0 + 0.5), lost = int(has.y + 0.5), only = int(has.w + 0.5);
	int up = over(cut), to = 0;
	if (only > 0) {
		if (cut != only && up != only) to = only;
		else if (cut != only && (lost >> cut & 1) == 1) to = cut;
	} else if (cut > 0) {
		if (up > 0 && (lost >> up & 1) == 1) to = up;
		else if ((lost >> cut & 1) == 1) to = cut;
	}
	vec3 at = VERTEX;
	ivec4 b = ivec4(CUSTOM0 * 255.0 + 0.5);
	vec4 w = CUSTOM1;
	v_gore = 0.0;
	if (to > 0) {
		at = cuts[to].xyz;
		b = ivec4(int(cuts[to].w + 0.5));
		w = vec4(1.0, 0.0, 0.0, 0.0);
		v_gore = 1.0;
	}
	vec4 x = vec4(0.0), y = vec4(0.0), z = vec4(0.0);
	float head = 0.0;
	for (int i = 0; i < 4; i++) {
		if (w[i] < 0.002) continue;
		vec4 p, q, r;
		bone(b[i], now, now.z, p, q, r);
		x += p * w[i];
		y += q * w[i];
		z += r * w[i];
		head += w[i] * (b[i] == 5 || b[i] == 6 ? 1.0 : (b[i] == 4 ? 0.45 : 0.0));
	}
	float sum = w.x + w.y + w.z + w.w;
	vec4 h = vec4(at, 1.0) / sum;
	vec3 o = vec3(dot(x, h), dot(y, h), dot(z, h));
	vec3 n = vec3(dot(x.xyz, NORMAL), dot(y.xyz, NORMAL), dot(z.xyz, NORMAL));
	vec3 t = vec3(dot(x.xyz, TANGENT), dot(y.xyz, TANGENT), dot(z.xyz, TANGENT));
	if (now.w < 0.5) { // ---- a blow bends him at the waist; and his face follows what he is after
		vec3 bend = texelFetch(live, ivec2(2, row), 0).xyz * CUSTOM2.w;
		vec3 look = texelFetch(live, ivec2(3, row), 0).xyz * head;
		vec4 p, q, r;
		if (head > 0.0 && dot(look, look) > 1e-6) {
			bone(4, now, now.z, p, q, r);
			vec4 c = vec4(neck, 1.0);
			vec3 m = vec3(dot(p, c), dot(q, c), dot(r, c));
			mat3 u = turned(look);
			o = u * (o - m) + m;
			n = u * n;
			t = u * t;
		}
		if (dot(bend, bend) > 1e-6) {
			bone(1, now, now.z, p, q, r);
			vec4 c = vec4(waist, 1.0);
			vec3 m = vec3(dot(p, c), dot(q, c), dot(r, c));
			mat3 u = turned(bend);
			o = u * (o - m) + m;
			n = u * n;
			t = u * t;
		}
	}
	VERTEX = o;
	float side = dot(cross(NORMAL, TANGENT), BINORMAL) < 0.0 ? -1.0 : 1.0;
#ifndef SHADE
	NORMAL = normalize(n);
	TANGENT = normalize(t);
	BINORMAL = cross(NORMAL, TANGENT) * side;
	vec3 wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_up = wn.y;
	v_open = IN_SHADOW_PASS ? 1.0 : tt_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, wn);
#endif
}
#ifdef SHADE
void fragment() {
#ifdef HAIR
	ALPHA = texture(skins, vec3(UV, v_kind.x)).a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
#endif
}
#else

// a wound of his: how far inside it a point lies (1 its lip), and what ran out of it
void hurt(vec4 w, float n, float run, inout float hole, inout float lip, inout float blood) {
	if (w.w <= 0.0) return;
	vec3 d = v_rest - w.xyz;
	float r = length(d) / w.w + (n - 0.5) * 0.9;
	hole = max(hole, 1.0 - smoothstep(0.86, 1.0, r));
	lip = max(lip, 1.0 - smoothstep(1.0, 1.9, r));
	d.y = d.y < 0.0 ? d.y * 0.16 : d.y * 1.2; // (down him)
	blood = max(blood, 1.0 - smoothstep(0.9, 1.5, length(d) / (w.w * 1.25) + (run - 0.5) * 1.3));
}

void fragment() {
	mediump vec4 a = texture(skins, vec3(UV, v_kind.x));
	mediump vec3 nm = texture(reliefs, vec3(UV, v_kind.x)).rgb;
	float kind = v_kind.y, seed = v_kind.z;
	mediump vec3 col = a.rgb;
	mediump float rough = a.a, ao = nm.b;
#ifdef HAIR
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * 2048.0;
	rough = 0.62;
	if (!FRONT_FACING) NORMAL = -NORMAL;
#endif
	// ---- no two of them the same: their clothes of other dyes, their skin of another day
	mediump float grey = dot(col, vec3(0.3, 0.59, 0.11));
	mediump float s1 = fract(seed * 7.31), s2 = fract(seed * 17.77), s3 = fract(seed * 31.13);
	if (kind > 0.5 && kind < 1.5) {
		mediump float red = 1.0 - smoothstep(0.5, 0.75, rough); // (not the blood)
		mediump vec3 dye = mix(vec3(1.0), 0.55 + 0.9 * vec3(s1, s2, s3), 0.55);
		mediump vec3 other = mix(col, vec3(grey), 0.75 * step(0.35, s2) * s1) * dye * mix(0.62, 1.12, s3);
		col = mix(other, col, red);
	} else if (kind < 0.5) {
		col *= mix(vec3(1.0), mix(vec3(0.86, 0.94, 0.82), vec3(0.92, 0.84, 0.86), s1), 0.8) * mix(0.82, 1.06, s2);
	} else if (kind > 2.5 && kind < 3.5) {
		col *= mix(vec3(0.45, 0.42, 0.40), vec3(1.15, 1.05, 0.95), s3);
	}
	// ---- where he was hit
	float hole = 0.0, lip = 0.0, blood = 0.0;
	if (v_w0.w > 0.0) {
		float n = tt_noise3(v_rest * 70.0) * 0.65 + tt_noise3(v_rest * 190.0) * 0.35;
		float run = tt_noise3(v_rest * vec3(85.0, 14.0, 85.0) + 3.0);
		hurt(v_w0, n, run, hole, lip, blood);
		hurt(v_w1, n, run, hole, lip, blood);
		hurt(v_w2, n, run, hole, lip, blood);
		hurt(v_w3, n, run, hole, lip, blood);
	}
	mediump float open = smoothstep(0.03, 0.06, v_gore);
	if (hole + open > 0.0) {
		vec3 q = v_rest * 9.0;
		vec2 uv = 0.5 + fract(vec2(q.x + q.z, q.y + q.z * 0.6)) * 0.5;
		float far = clamp(log2(length(fwidth(v_rest)) * 6500.0), 0.0, 8.0);
		mediump vec3 m = textureLod(skins, vec3(uv, meat_layer), far).rgb;
		mediump vec3 mn = textureLod(reliefs, vec3(uv, meat_layer), far).rgb;
		m *= mix(1.0, 0.35, hole * (1.0 - open)); // (dark, in there)
		if (open > 0.0) { // a bone in the middle of it
			float shaft = smoothstep(0.70, 0.76, v_gore);
			m = mix(m, vec3(0.62, 0.55, 0.42), shaft * (1.0 - smoothstep(0.90, 0.94, v_gore)));
			m = mix(m, vec3(0.16, 0.02, 0.02), smoothstep(0.90, 0.94, v_gore));
			NORMAL = normalize(mix(NORMAL, normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), open * 0.8));
			if (dot(NORMAL, VIEW) < 0.0) NORMAL = -NORMAL;
		}
		mediump float k = max(hole, open);
		col = mix(col, m, k);
		nm = mix(nm, mn, k);
		ao = mix(ao, 1.0, k);
		rough = mix(rough, 0.24, k);
	}
	blood = max(blood, lip * 0.9) * (1.0 - max(hole, open));
	col = mix(col, vec3(0.046, 0.0022, 0.0018) * (0.7 + 1.1 * grey), blood * 0.94);
	rough = mix(rough, 0.24, blood);
	// ---- the rain on him
	mediump float film = g_wet * mix(0.45, 1.0, clamp(v_up * 0.5 + 0.5, 0.0, 1.0));
	col *= mix(1.0, 0.62, film * smoothstep(0.35, 0.9, rough));
	rough = mix(rough, max(0.12, rough * 0.62), film);
	if (kind > 3.5 && kind < 4.5) rough = 0.10;
	ALBEDO = col;
	mediump vec2 lean = nm.rg * 2.0 - 1.0; // (as the engine leans it by the picture, here already: the sky's light asks for it)
	NORMAL = normalize(TANGENT * lean.x + BINORMAL * lean.y + NORMAL * sqrt(max(0.0, 1.0 - dot(lean, lean))));
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = 0.45;
	AO = v_open * ao;
	AO_LIGHT_AFFECT = 0.25 * (1.0 - g_day.w);
	SKYLIGHT
	ROOMS
	LAMPS
	SPARKS
	HAZE
}
#endif
