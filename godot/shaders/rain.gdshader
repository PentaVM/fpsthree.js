shader_type spatial;
// The rain: wind-driven streaks, fixed in the world. A drop is a tiny lens: nearly all it sends the
// eye is the light of a lamp behind it, so the rain burns round each flood, shows in its beam, and is
// not seen in the dark or in a shadow. What stands under a roof stays dry (cover: how high the yard
// is at each spot).
// One instance is a cell of the air with its drops in it, and only the cells in the picture are there
// (scripts/rain.gd). MODEL_MATRIX: its corner; INSTANCE_CUSTOM: the lamps that reach it, a bit each,
// and its column's own number; VERTEX: where in the cell a drop starts; UV2.x: how big.
render_mode unshaded, skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 cell = vec3(1.5);
uniform float far = 4.5;
uniform float shutter = 0.0333;
uniform float gain = 1.0;
uniform float least = 1.5; // the thinnest a streak is drawn, in pixels
uniform sampler2D cover : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
global uniform vec2 g_wind;
global uniform float g_rain;
global uniform vec4 g_strike; // the lightning's way, and its light now

varying vec3 v_k;

float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
vec3 phase(vec3 got, float c) {
	// (a flash an arm away would burn a drop to a bar of light)
	got *= min(1.0, 9.0 / max(max(got.r, got.g), max(got.b, 1e-4)));
	return got * (min(hg(c, 0.95), 30.0) * 2.0 + hg(c, 0.75) * 0.3 + hg(c, 0.3) * 0.05);
}
#include "res://shaders/drops.gdshaderinc"
global uniform sampler2D g_cells : filter_linear, repeat_enable;
float n3(vec3 p) { // (shaders/noise.gdshaderinc)
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 c = textureLod(g_cells, (i.xy + vec2(37.0, 17.0) * i.z + f.xy + 0.5) / 256.0, 0.0).rg;
	return mix(c.r, c.g, f.z);
}
float h(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz, cam = CAMERA_POSITION_WORLD;
	float own = INSTANCE_CUSTOM.y;
	vec3 rnd = fract(VERTEX + vec3(own * 7.13, 0.0, own * 3.71)); // (each column its own)
	float big = UV2.x;
	float size = 0.35 + big * 0.65;
	vec3 wind = vec3(g_wind.x, 0.0, g_wind.y) * 1.6;
	vec3 vel = vec3(0.0, -(6.0 + 3.5 * size), 0.0) + wind * (0.85 + big * 0.3);
	// the gusts swirl: neighbouring streaks are not parallel
	float sw = h(dot(floor(at.xz / 3.0), vec2(1.0, 57.31)) + UV2.y * 3.0);
	vec3 gust = vec3(sin(TIME * 0.7 + sw * 6.28), 0.0, cos(TIME * 0.5 + sw * 4.0)) * 1.3;
	vel.xz += (fract(VERTEX.yz * vec2(57.3, 91.1)) - 0.5) * 0.8;
	vel.y += (sw - 0.5) * 2.0;
	vec3 p = at + mod(rnd * cell + vel * TIME, cell);
	vec3 fall = vel + gust;
	vec3 tail = p - fall * shutter;
	vec3 dir = normalize(fall);
	vec3 tocam = cam - p;
	float d = length(tocam);
	tocam /= max(d, 1e-3);
	vec3 side = normalize(cross(dir, tocam));
	// never thinner than that, and fainter for it: far rain is a haze, not a flicker
	float pix = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float real_w = 0.0035 * size;
	float w = max(real_w, pix * least) + max(0.0, 1.2 - d) * 0.012 * d;
	vec3 wp = mix(tail, p, UV.y) + side * w * (UV.x - 0.5);
	float k = max(clamp(real_w / w, 0.0, 1.0), smoothstep(1.2, 0.45, d) * 0.1);
	k *= smoothstep(0.25, 0.5, d) * (1.0 - smoothstep(far * 0.8, far, d));
	k *= step(0.0, p.y) * step(h(VERTEX.x * 91.0 + big), g_rain);
	// the squalls drive it in sheets, and a drop glints, or hardly
	k *= 0.06 + 2.6 * smoothstep(0.45, 0.8, n3(p * 0.16 - wind * TIME * 0.1));
	k *= size * size * 1.6 * (0.25 + 1.5 * fract(big * 91.7 + VERTEX.x * 13.3));
	// the light of a streak is spread along it
	float len = length(cross(p - tail, tocam)) / max(d, 0.1) * PROJECTION_MATRIX[1][1] * 540.0;
	k *= clamp(4.0 / max(len, 1.0), 0.04, 1.0) * 2.0;
	if (p.y < textureLod(cover, (p.xz - cover_at.xy) / cover_at.zw, 0.0).r - 0.05 || unseen((VIEW_MATRIX * vec4(p, 1.0)).xyz, 0.7, PROJECTION_MATRIX)) k = 0.0;
	v_k = vec3(0.0);
	if (k <= 0.0) wp = p; // nothing to draw
	else {
		vec3 rd = normalize(wp - cam);
		v_k = (lamps_of(wp, rd, int(INSTANCE_CUSTOM.x)) + bolt(p, rd, g_strike, cover, cover_at) + vec3(0.6, 0.7, 0.9) * g_strike.w * 0.14 + g_day.rgb * 0.5 * smoothstep(0.4, 3.0, d)) * k * gain;
	}
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}

void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float edge = max(0.0, 1.0 - u * u) * smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
	ALBEDO = v_k * (edge * g_pre);
}
