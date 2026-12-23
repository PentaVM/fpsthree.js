// Sparks: the glowing thread of streak.gdshader, for each from how it was struck (fx.gd tells it
// once; fly.gdshaderinc). It bounces, and loses something every time.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform float now = 0.0;
#include "res://shaders/fly.gdshaderinc"
varying vec2 q;
varying flat vec3 col;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz, v = MODEL_MATRIX[0].xyz;
	float w = MODEL_MATRIX[1].x, hot = MODEL_MATRIX[1].y, life = MODEL_MATRIX[1].z, age = now - INSTANCE_CUSTOM.x, left = age, low = INSTANCE_CUSTOM.z + 0.004;
	for (int i = 0; i < 4 && left > 0.0; i++) {
		float hit = lands(p.y - low, v.y, 1.6);
		if (left < hit || (p.z <= -70.0 && low == 0.004)) break;
		p = fly(p, v, 1.6, hit);
		v = flown(v, 1.6, hit) * vec3(0.6, -0.25 - 0.25 * fract(INSTANCE_CUSTOM.y * (float(i) * 7.3 + 1.0)), 0.6);
		p.y = low;
		life -= 0.08;
		left -= hit;
	}
	p = fly(p, v, 1.6, left);
	v = flown(v, 1.6, left);
	float u = 1.0 - age / max(life, 1e-3);
	vec3 h = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec3 t = (VIEW_MATRIX * vec4(p - v * min(0.02, age + 0.004), 1.0)).xyz;
	h.z = min(h.z, -0.02);
	t.z = min(t.z, -0.02);
	vec3 c = mix(t, h, VERTEX.x + 0.5);
	float px = -c.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // (it comes upside down here)
	float ww = max(w, px * 1.1);
	vec3 dir = h - t;
	float len = length(dir);
	dir = len > 1e-5 ? dir / len : vec3(1.0, 0.0, 0.0);
	vec3 side = normalize(cross(dir, normalize(c)) + vec3(1e-6));
	VERTEX = c + side * VERTEX.y * ww * 2.0 + dir * (VERTEX.x * ww);
	q = UV * 2.0 - 1.0;
	// white-hot, then yellow, orange, a dull red
	col = vec3(1.0, 0.25 + 0.5 * u, 0.05 + 0.4 * u * u) * hot * 5.0 * u * min(1.0, w / (px * 1.1) + 0.25);
	POSITION = u > 0.0 && age >= 0.0 ? PROJECTION_MATRIX * vec4(VERTEX, 1.0) : vec4(0.0, 0.0, 2.0, 1.0);
}
void fragment() {
	float across = exp(-q.y * q.y * 5.0);
	float along = smoothstep(-1.0, 0.7, q.x) * smoothstep(1.0, 0.92, q.x);
	vec3 c = (col * (across * along + pow(max(0.0, across), 6.0) * along * 1.5)) * g_pre;
	// as bright as the picture goes, but with its own colour: past it, every spark of the night is
	// plain white (and Forward+'s curve, in sixteen bits, gives back black for hundreds of times that)
	ALBEDO = c / max(1.0, max(c.r, max(c.g, c.b)) / (1.4 * g_full));
}
