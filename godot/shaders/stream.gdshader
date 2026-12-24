shader_type spatial;
// Water off the stacks (rain.js): ropes of it from the corners of the top boxes, bent by the
// wind as they fall, fraying into spray.
render_mode unshaded, skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float gain = 1.0;
global uniform vec2 g_wind;
global uniform float g_rain;
global uniform vec4 g_strike;
uniform sampler2D cover : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
varying vec3 v_a;
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
vec3 phase(vec3 got, float c) { return got * (hg(c, 0.8) * 2.0 + 0.04); }
#include "res://shaders/drops.gdshaderinc"
varying vec3 v_q; // across, along, metres fallen
float h1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	// (INSTANCE_CUSTOM: x, height, z, chance)
	float hgt = INSTANCE_CUSTOM.y;
	float s = UV.y;
	float tf = sqrt(2.0 * hgt * s / 9.81);
	float gust = 0.75 + 0.25 * sin(TIME * 1.3 + INSTANCE_CUSTOM.w * 20.0);
	vec3 p = vec3(INSTANCE_CUSTOM.x, hgt * (1.0 - s), INSTANCE_CUSTOM.z) + vec3(g_wind.x, 0.0, g_wind.y) * 1.6 * tf * 0.55 * gust;
	vec3 to = CAMERA_POSITION_WORLD - p;
	float d = length(to);
	p += normalize(cross(vec3(0.0, 1.0, 0.0), to)) * (UV.x - 0.5) * (0.05 + s * 0.12);
	float va = smoothstep(60.0, 25.0, d) * smoothstep(0.0, 0.05, s) * (1.0 - 0.5 * s) * g_rain * gain;
	v_q = vec3(UV.x * 2.0 - 1.0, s, s * hgt);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v_a = vec3(0.0);
	if (va > 0.0 && !unseen((VIEW_MATRIX * vec4(p, 1.0)).xyz, 1.5, PROJECTION_MATRIX)) {
		vec3 rd = -normalize(to);
		v_a = (lamps(p, rd) + bolt(p, rd, g_strike, cover, cover_at) + vec3(0.6, 0.7, 0.9) * g_strike.w * 0.08 + g_day.rgb * 1.6) * va;
	}
}
void fragment() {
	float k = floor(v_q.z * 3.0 - TIME * 14.0);
	float blob = 0.35 + 0.65 * h1(vec2(mod(k, 911.0), 3.1));
	float fine = 0.5 + 0.5 * h1(vec2(mod(floor(v_q.z * 14.0 - TIME * 40.0), 733.0), floor(v_q.x * 4.0)));
	float a = (1.0 - smoothstep(0.2, 1.0, abs(v_q.x))) * blob * mix(1.0, fine, v_q.y);
	ALBEDO = v_a * (a * g_pre);
}
