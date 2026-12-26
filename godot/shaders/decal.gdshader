// What a fight writes on the yard: bullet holes in painted steel (a punched
// hole, its bright torn lip, chipped paint, soot), craters in wet concrete,
// blood that the rain spreads and thins, a frag's scorch. All of it drawn from
// each one's own seed, so no two are alike and none ever shows a pixel. Its chance
// comes ready made in two small tables (fx.gd), and the floods' light, with their shadow,
// from its corners (six.gdshaderinc): in the dark blood is dark.
shader_type spatial;
render_mode depth_draw_never, cull_back, skip_vertex_transform; // (in the shade of the stacks they are in the shade)
#include "res://shaders/day.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
#include "res://shaders/six.gdshaderinc"
#include "res://shaders/map/lamps.gdshaderinc"
// (what goes from its corners to its pixels is packed: a phone's card takes few such things from one shader, and
// where they are too many the engine draws a plain white square: tools/limits.py)
varying flat vec4 cust; // kind, seed, time it was made; its own x axis (before the eye) in the three that are left over
varying flat vec4 ways; // the two floods that shine on it the most: their way, folded in two numbers each
varying flat vec4 a_col; // and their light
varying flat vec4 b_col;
varying vec4 s1; // the light of five of its sides: x, -x, y, -y, z (its back is on the wall)
varying vec4 s2;
varying vec4 s3;
varying vec4 s4; // (and how much of the day's sky reaches it)
vec2 fold(vec3 d) {
	d /= abs(d.x) + abs(d.y) + abs(d.z);
	return d.z >= 0.0 ? d.xy : (1.0 - abs(d.yx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0);
}
vec3 unfold(vec2 e) {
	vec3 d = vec3(e, 1.0 - abs(e.x) - abs(e.y));
	float t = max(-d.z, 0.0);
	return normalize(vec3(d.x - (d.x >= 0.0 ? t : -t), d.y - (d.y >= 0.0 ? t : -t), d.z));
}
void vertex() {
	mat3 own = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 xp, xn, yp, yn, zp, zn;
	six(at, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, transpose(own), 0.3, xp, xn, yp, yn, zp, zn);
	s1 = vec4(xp, zp.r);
	s2 = vec4(xn, zp.g);
	s3 = vec4(yp, zp.b);
	s4 = vec4(yn, tt_open(at, own[2]));
	vec3 a_way = vec3(0.0, 0.0, 1.0), b_way = a_way, a = vec3(0.0), b = a;
	float most = 0.0, next = 0.0;
	for (int i = 0; i < lamp_count; i++) {
		vec3 l;
		vec3 col = flood(i, at, at + own[0] * 1e-3, 0.3, l);
		float k = dot(col, vec3(0.3333)) * max(0.0, dot(normalize(l), own[2]));
		l = normalize((VIEW_MATRIX * vec4(l, 0.0)).xyz);
		if (k > most) { next = most; b_way = a_way; b = a; most = k; a_way = l; a = col; }
		else if (k > next) { next = k; b_way = l; b = col; }
	}
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	VERTEX = v.xyz * 0.9988;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 vx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	UV = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	cust = vec4(INSTANCE_CUSTOM.xyz, vx.x);
	a_col = vec4(a, vx.y);
	b_col = vec4(b, vx.z);
	ways = vec4(fold(a_way), fold(b_way));
}
uniform float now = 0.0;
uniform sampler2D chance : filter_linear, repeat_enable; // 256 x 256 numbers by chance
uniform sampler2D arms_of : filter_nearest, repeat_enable; // of a splash, eleven arms a row: where each ends, how thick
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(chance, (i + f + 0.5 + floor(fract(cust.y * vec2(17.31, 5.77)) * 256.0)) / 256.0, 0.0).r;
}
// the floods' light on it, by the way it faces, and what of it shines
float ggx(vec3 n, vec3 v, vec3 l, float rough) {
	vec3 h = normalize(v + l);
	float a = rough * rough, nl = max(dot(n, l), 0.0), nv = max(dot(n, v), 1e-3), nh = max(dot(n, h), 0.0);
	float a2 = a * a, d = nh * nh * (a2 - 1.0) + 1.0;
	return nl <= 0.0 ? 0.0 : nl * a2 / (PI * d * d) * 0.5 / mix(2.0 * nl * nv, nl + nv, a);
}
float fbm(vec2 p) { return vn(p) * 0.5 + vn(p * 2.03 + 3.1) * 0.27 + vn(p * 4.1 + 7.7) * 0.15 + vn(p * 8.3 + 1.7) * 0.08; }
float height(vec2 p) {
	// steel pushed in and the lip it raises
	float r = length(p) + (vn(p * 9.0) - 0.5) * 0.05;
	return -smoothstep(0.34, 0.08, r) * 0.9 + 0.35 * exp(-pow((r - 0.2) / 0.05, 2.0));
}
float splat(vec2 p, float grow) {
	float r = length(p);
	float arms = 0.0;
	int row = int(fract(cust.y * 7.13) * 64.0);
	for (int i = 0; i < 11; i++) {
		vec3 g = texelFetch(arms_of, ivec2(i, row), 0).xyz;
		vec2 c = g.xy;
		arms = max(arms, smoothstep(g.z, g.z * 0.45, length(p - c)));
		// the thread it was thrown along
		float t = clamp(dot(p, c) / dot(c, c), 0.0, 1.0);
		arms = max(arms, smoothstep(0.035 * (1.3 - t), 0.008, length(p - c * t)) * 0.9);
	}
	float body = smoothstep(0.36 * grow, 0.22 * grow, r + (fbm(p * 3.0) - 0.5) * 0.35);
	return clamp(max(arms, body), 0.0, 1.0);
}
void fragment() {
	float kind = cust.x;
	vec2 q = UV;
	float r = length(q);
	if (r > 1.0) discard;
	float age = max(0.0, now - cust.z);
	mediump vec3 n = vec3(0.0, 0.0, 1.0);
	if (kind < 0.5) { // painted steel
		float e = 0.02;
		vec2 g = vec2(height(q + vec2(e, 0)) - height(q - vec2(e, 0)), height(q + vec2(0, e)) - height(q - vec2(0, e))) / (2.0 * e);
		n = normalize(vec3(-g * 0.55, 1.0));
		float jag = r + (fbm(q * 7.0) - 0.5) * 0.2;
		float hole = smoothstep(0.115, 0.095, r + (vn(q * 14.0) - 0.5) * 0.03);
		float bare = smoothstep(0.42, 0.36, jag);
		float primer = smoothstep(0.52, 0.47, jag);
		float soot = exp(-r * r * 5.0) * 0.55 + 0.3 * smoothstep(0.8, 0.2, r) * fbm(vec2(atan(q.y, q.x) * 3.0, r));
		// rust weeps down from it as the night goes on
		float weep = smoothstep(0.09, 0.0, abs(q.x + (vn(vec2(q.y * 4.0, 2.0)) - 0.5) * 0.12)) * smoothstep(0.0, -0.2, q.y) * smoothstep(1.0, 0.3, -q.y) * clamp(age / 40.0, 0.0, 0.7);
		vec3 steel = mix(vec3(0.62, 0.61, 0.59), vec3(0.35, 0.33, 0.31), fbm(q * 12.0));
		ALBEDO = mix(vec3(0.05, 0.042, 0.035), mix(vec3(0.24, 0.09, 0.05), steel, bare), max(primer, 0.0));
		ALBEDO = mix(ALBEDO, vec3(0.16, 0.05, 0.02), weep * (1.0 - primer));
		ALBEDO = mix(ALBEDO, vec3(0.0), hole);
		METALLIC = bare * (1.0 - hole) * 0.95;
		ROUGHNESS = mix(0.75, 0.32, bare);
		SPECULAR = mix(0.5, 0.0, hole);
		AO = 1.0 - hole;
		ALPHA = max(max(primer, soot), weep);
	} else if (kind < 1.5) { // concrete
		float jag = r + (fbm(q * 5.0) - 0.5) * 0.35;
		float pit = smoothstep(0.42, 0.12, jag);
		float dust = smoothstep(0.95, 0.35, jag) * 0.45;
		float a = atan(q.y, q.x);
		float crack = smoothstep(0.035, 0.0, abs(fract(a / TAU * 5.0 + vn(vec2(r * 5.0, 1.0)) * 0.35) - 0.5) * r) * smoothstep(0.95, 0.4, r);
		float e = 0.03;
		float h0 = fbm(q * 6.0), hx = fbm((q + vec2(e, 0)) * 6.0), hy = fbm((q + vec2(0, e)) * 6.0);
		n = normalize(vec3(-(hx - h0) / e * 0.16 * pit + q.x * pit * 1.6, -(hy - h0) / e * 0.16 * pit + q.y * pit * 1.6, 1.0));
		ALBEDO = mix(vec3(0.3, 0.29, 0.27), vec3(0.13, 0.125, 0.12), pit * (0.6 + 0.6 * h0));
		ALBEDO = mix(ALBEDO, vec3(0.03), max(crack, smoothstep(0.16, 0.05, jag)));
		ROUGHNESS = 0.7;
		ALPHA = max(max(pit, dust * (1.0 - clamp(age / 25.0, 0.0, 0.85))), crack * 0.8);
	} else if (kind < 2.5) { // blood: wet, thinning under the rain
		float grow = 1.0 + 0.5 * clamp(age / 6.0, 0.0, 1.0);
		vec2 p = q + (vec2(fbm(q * 4.0 + age * 0.02), fbm(q * 4.0 + 9.0 - age * 0.02)) - 0.5) * 0.25 * clamp(age / 8.0, 0.0, 1.0);
		float m = splat(p, grow);
		float wash = clamp((age - 12.0) / 70.0, 0.0, 1.0);
		float halo = smoothstep(0.9, 0.2, r + (fbm(q * 3.0) - 0.5) * 0.5) * 0.35 * clamp(age / 10.0, 0.0, 1.0);
		ALBEDO = mix(vec3(0.16, 0.004, 0.003), vec3(0.075, 0.002, 0.002), m * 0.8);
		ROUGHNESS = 0.07;
		SPECULAR = 0.6;
		ALPHA = max(m * 0.94, halo) * (1.0 - wash * 0.8);
	} else if (kind < 3.5) { // a frag's scorch
		float a = atan(q.y, q.x);
		float rays = 0.55 + 0.6 * vn(vec2(a * 7.0, cust.y)) + 0.3 * vn(vec2(a * 19.0, 3.0));
		float jag = r / rays + (fbm(q * 5.0) - 0.5) * 0.3;
		float burn = smoothstep(1.0, 0.1, jag);
		float pit = smoothstep(0.24, 0.05, r + (fbm(q * 9.0) - 0.5) * 0.16);
		ALBEDO = mix(vec3(0.018, 0.016, 0.015), vec3(0.2, 0.19, 0.18), pit * fbm(q * 20.0));
		n = normalize(vec3(q * pit * 2.0, 1.0));
		ROUGHNESS = 0.55;
		ALPHA = clamp(max(burn * burn * 0.92, pit), 0.0, 1.0) * smoothstep(1.0, 0.8, r);
	} else { // a pool under a body, spreading
		float k = clamp(age / 24.0, 0.0, 1.0);
		float g = 0.15 + 0.8 * sqrt(k);
		float m = smoothstep(g, g - 0.07, r + (fbm(q * 2.2) - 0.5) * 0.5);
		float edge = smoothstep(g, g - 0.2, r + (fbm(q * 2.2) - 0.5) * 0.5);
		float wash = clamp((age - 35.0) / 60.0, 0.0, 1.0);
		ALBEDO = mix(vec3(0.14, 0.004, 0.003), vec3(0.05, 0.001, 0.001), edge);
		ROUGHNESS = 0.05;
		SPECULAR = 0.65;
		ALPHA = m * mix(0.55, 0.96, edge) * (1.0 - wash * 0.75);
	}
	if (ALPHA < 0.01) discard;
	vec3 vx = vec3(cust.w, a_col.w, b_col.w);
	NORMAL = normalize(vx * n.x + cross(NORMAL, vx) * n.y + NORMAL * n.z);
	vec3 w = n * n;
	vec3 got = (n.x > 0.0 ? s1.rgb : s2.rgb) * w.x + (n.y > 0.0 ? s3.rgb : s4.rgb) * w.y + vec3(s1.w, s2.w, s3.w) * w.z;
	vec3 f0 = mix(vec3(0.16 * SPECULAR * SPECULAR), ALBEDO, METALLIC);
	vec3 shine = a_col.rgb * ggx(NORMAL, VIEW, unfold(ways.xy), ROUGHNESS) + b_col.rgb * ggx(NORMAL, VIEW, unfold(ways.zw), ROUGHNESS);
	EMISSION = (ALBEDO * (1.0 - METALLIC) * got / PI + f0 * shine) * AO * g_pre;
	AO *= s4.w;
	SPECULAR *= 1.0 - 0.75 * g_day.w; // (what it would mirror by day is the stacks round it, not the bare sky)
	SKYLIGHT
	ROOMS
	SPARKS
}
