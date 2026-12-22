shader_type spatial;
// Where the drops land (rain.js, made finer): thousands of tiny crowns on the ground and the
// roofs, each up for a few hundredths of a second, lit by the floods behind them: a ring that
// opens on the water, a torn sheet that stands on it, and beads thrown out of its rim.
render_mode unshaded, skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float R = 12.0;
uniform float gain = 1.0;
uniform sampler2D cover : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
global uniform vec2 g_wind;
global uniform float g_rain;
global uniform vec4 g_strike;
varying vec3 v_k;
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
vec3 phase(vec3 got, float c) { return got * (hg(c, 0.75) * 1.8 + 0.12); }
#include "res://shaders/drops.gdshaderinc"
varying flat vec2 v_s; // its own number, how far it has come
float h(float n) { return fract(sin(n) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	vec4 rnd = vec4(h(id * 12.9898), h(id * 7.233 + 17.1), h(id * 3.719 + 43.7), h(id * 9.31 + 3.3));
	float period = 0.22 + rnd.w * 0.25;
	float cyc = TIME / period + rnd.z * 7.0;
	float k = mod(floor(cyc), 4096.0);
	float ph = fract(cyc);
	vec2 o = vec2(h(k * 12.9898 + rnd.x * 78.233), h(k * 39.3468 + rnd.y * 11.135));
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 xz = mod(o * 2.0 * R - cam.xz + R, 2.0 * R) - R + cam.xz;
	float y = textureLod(cover, (xz - cover_at.xy) / cover_at.zw, 0.0).r;
	vec3 p = vec3(xz.x, y + 0.01, xz.y);
	float life = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.08, 0.26, ph));
	float big = h(k * 5.31 + rnd.y * 41.7);
	float size = 0.014 + 0.012 * rnd.w + 0.034 * big * big * big; // (most drops are small)
	v_s = vec2(fract(big * 17.3 + rnd.x) * 50.0, clamp(ph / 0.26, 0.0, 1.0));
	float hgt = size * (1.2 + ph * 5.0);
	vec3 to = cam - p;
	float d = length(to);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	float pix = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = size * 2.4;
	float grow = max(1.0, 1.5 * pix / w);
	vec3 wp = p + right * (UV.x - 0.5) * w * grow + vec3(0.0, (1.0 - UV.y) * hgt, 0.0);
	wp.xz += g_wind * 0.012 * (1.0 - UV.y) * hgt * 10.0;
	float vk = life * g_rain * smoothstep(9.5, 5.0, d) * smoothstep(0.6, 1.4, d) / grow * gain;
	v_k = vec3(0.0);
	if (vk <= 0.0 || p.z < -69.8 || unseen((VIEW_MATRIX * vec4(p, 1.0)).xyz, 0.5, PROJECTION_MATRIX)) wp = p;
	else {
		vec3 rd = normalize(wp - cam), at = wp + vec3(0.0, 0.02, 0.0);
		v_k = ((lamps(at, rd) + bolt(at, rd, g_strike, cover, cover_at)) * 1.3 + vec3(0.6, 0.7, 0.9) * g_strike.w * 0.08 + g_day.rgb * 0.7) * vk;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float t = v_s.y, seed = v_s.x, a = 0.0;
	for (int k = 0; k < 7; k++) { // beads on their own way up, out and over
		float r1 = h(seed + float(k) * 1.71), r2 = h(seed * 1.3 + float(k) * 3.17 + 5.0);
		float u = r1 * 2.0 - 1.0;
		vec2 d = q - vec2(u * (0.22 + 0.62 * t), -0.86 + (0.55 + 0.85 * r2 * (1.0 - 0.4 * u * u)) * 1.35 * t * (1.9 - t));
		d.y *= 0.65;
		a += exp(-dot(d, d) * (110.0 + 260.0 * r1)) * (0.5 + r2);
	}
	float open_w = 0.2 + 0.72 * t;
	float e = length(vec2(q.x / open_w, (q.y + 0.84) / (0.06 + 0.1 * t)));
	a += 0.4 * exp(-(e - 1.0) * (e - 1.0) * 14.0) * (1.0 - 0.6 * t);
	float rim = -0.84 + sin(PI * min(t * 1.15, 1.0)) * (0.45 + 0.4 * sin(q.x * 9.0 + seed) * sin(q.x * 23.0 + seed * 2.0));
	float side = abs(q.x) / (open_w * 0.9);
	a += (0.1 + 0.5 * smoothstep(0.55, 0.95, side)) * (1.0 - smoothstep(0.95, 1.1, side)) * step(-0.84, q.y) * (1.0 - smoothstep(rim - 0.08, rim, q.y)) * (1.0 - t);
	ALBEDO = v_k * (a * g_pre);
}
