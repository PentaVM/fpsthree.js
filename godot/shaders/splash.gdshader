shader_type spatial;
// Where the drops land: tiny crowns on the ground and the roofs, each up for a few hundredths of a
// second, lit by the floods behind them. One instance is a cell of the ground with what lands on it
// (scripts/rain.gd, as the rain's); a crown is read, not worked out (tools/bake_rain.gd). Each has
// gone when the next one comes, elsewhere in its cell.
render_mode unshaded, skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 cell = vec3(2.0, 0.0, 2.0);
uniform float gain = 1.0;
uniform sampler2D crowns : filter_linear_mipmap, repeat_disable;
uniform sampler2D cover : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
global uniform vec2 g_wind;
global uniform float g_rain;
global uniform vec4 g_strike;
varying vec3 v_k;
varying vec2 v_uv;
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
vec3 phase(vec3 got, float c) { return got * (hg(c, 0.75) * 1.8 + 0.12); }
#include "res://shaders/drops.gdshaderinc"
float h(float n) { return fract(sin(n) * 43758.5453); }
void vertex() {
	float own = INSTANCE_CUSTOM.y;
	vec3 rnd = VERTEX;
	float cyc = TIME / (0.057 + 0.065 * UV2.x) + rnd.z * 7.0 + own * 31.0; // (its life)
	float k = mod(floor(cyc), 4096.0);
	float ph = fract(cyc) * 0.26;
	vec2 o = vec2(h(k * 12.9898 + rnd.x * 78.233 + own * 5.0), h(k * 39.3468 + rnd.y * 11.135 + own * 9.0));
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 xz = MODEL_MATRIX[3].xz + o * cell.xz;
	float y = textureLod(cover, (xz - cover_at.xy) / cover_at.zw, 0.0).r;
	vec3 p = vec3(xz.x, y + 0.01, xz.y);
	float life = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.08, 0.26, ph));
	float big = h(k * 5.31 + rnd.y * 41.7);
	float size = 0.014 + 0.012 * UV2.x + 0.034 * big * big * big; // (most drops are small)
	// which of the eight, now this way round and now that, and how far it has come
	float which = fract(big * 17.3 + rnd.x) * 8.0;
	vec2 q = (vec2(fract(which) < 0.5 ? UV.x : 1.0 - UV.x, UV.y) * 124.0 + 2.0) / 128.0;
	v_uv = (vec2(min(floor(ph / 0.26 * 8.0), 7.0), min(floor(which), 7.0)) + q) / 8.0;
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
		v_k = ((lamps_of(at, rd, int(INSTANCE_CUSTOM.x)) + bolt(at, rd, g_strike, cover, cover_at)) * 1.3 + vec3(0.6, 0.7, 0.9) * g_strike.w * 0.08 + g_day.rgb * 0.7) * vk;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}
void fragment() {
	ALBEDO = v_k * (texture(crowns, v_uv).r * 2.0 * g_pre);
}
