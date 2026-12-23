shader_type spatial;
render_mode unshaded;
// a lamp's own glass; some of them fail
global uniform float g_pre;
global uniform float g_full;
#include "res://shaders/map/rooms.gdshaderinc"
varying vec3 v_at;
uniform vec4 color : source_color = vec4(1.0);
uniform float glow = 1.0;
uniform float flicker = 0.0;
varying flat float v_k;
void vertex() {
	v_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 at = floor(MODEL_MATRIX[3].xz + VERTEX.xz * 0.25);
	float t = TIME * 9.0 + dot(at, vec2(3.1, 7.7));
	v_k = mix(1.0, step(0.32, fract(sin(floor(t) * 12.9898) * 43758.5453)) * 0.75 + 0.25, flicker);
}
void fragment() {
	ALBEDO = min(color.rgb * (glow * v_k * rooms(v_at) * g_pre), vec3(16.0 * g_full));
}
