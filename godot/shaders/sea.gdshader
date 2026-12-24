// The open water past the quay (structures.js buildSea).
shader_type spatial;
render_mode ambient_light_disabled;
#include "res://shaders/noise.gdshaderinc"
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
global uniform vec2 g_wind;
varying vec3 ws;
void vertex() { ws = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = ws.xz;
	vec2 w = normalize(g_wind);
	vec2 q = vec2(dot(p, w), dot(p, vec2(-w.y, w.x)));
	float t = TIME;
	float h1 = sin(q.x * 0.09 - t * 0.9 + tt_noise(q * 0.02) * 4.0);
	vec2 g = vec2(cos(q.x * 0.09 - t * 0.9) * 0.09, 0.0);
	vec2 c = vec2(tt_noise(p * 0.35 - w * t * 2.0), tt_noise(p * 0.35 + 7.0 - w * t * 2.0)) - 0.5;
	vec2 c2 = vec2(tt_noise(p * 1.7 - w * t * 4.0), tt_noise(p * 1.7 + 3.0 - w * t * 4.0)) - 0.5;
	vec2 grad = g * 2.0 + c * 0.9 + c2 * 0.5;
	vec3 sn = vec3(-grad.x * w.x + grad.y * w.y, 0.0, -grad.x * w.y - grad.y * w.x);
	float streaks = smoothstep(0.6, 0.85, tt_fbm(vec2(q.x * 0.04, q.y * 0.6) - vec2(t * 0.3, 0.0)));
	float caps = smoothstep(0.75, 0.95, h1 * 0.5 + 0.5 + (tt_noise(p * 0.2 - w * t) - 0.5) * 0.8);
	float foam = clamp(streaks * 0.6 + caps * 0.8, 0.0, 1.0);
	ALBEDO = mix(vec3(0.0030, 0.0048, 0.0052), vec3(0.55, 0.58, 0.56), foam);
	ROUGHNESS = mix(0.07, 0.8, foam);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(sn, 0.0)).xyz);
	SKYLIGHT
	SPARKS
	HAZE
}
