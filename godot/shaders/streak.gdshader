// Sparks and rounds in flight: a glowing thread from where it is back along its
// way (the instance's first axis), as wide as it should look and never under a pixel.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
global uniform float g_full; // what comes out as white (main.gd _expose)
varying vec2 q;
varying flat vec3 col;
void vertex() {
	vec3 h = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 t = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz - MODEL_MATRIX[0].xyz, 1.0)).xyz;
	h.z = min(h.z, -0.02);
	t.z = min(t.z, -0.02);
	float w = MODEL_MATRIX[1].x;
	vec3 c = mix(t, h, VERTEX.x + 0.5);
	float px = -c.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // (it comes upside down here)
	float ww = max(w, px * 1.1);
	vec3 dir = h - t;
	float len = length(dir);
	dir = len > 1e-5 ? dir / len : vec3(1.0, 0.0, 0.0);
	vec3 side = normalize(cross(dir, normalize(c)) + vec3(1e-6));
	VERTEX = c + side * VERTEX.y * ww * 2.0 + dir * (VERTEX.x * ww);
	q = UV * 2.0 - 1.0;
	col = COLOR.rgb * MODEL_MATRIX[1].y * min(1.0, w / (px * 1.1) + 0.25);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	float across = exp(-q.y * q.y * 5.0);
	float along = smoothstep(-1.0, 0.7, q.x) * smoothstep(1.0, 0.92, q.x);
	vec3 c = (col * (across * along + pow(max(0.0, across), 6.0) * along * 1.5)) * g_pre;
	// as bright as the picture goes, but with its own colour: past it, every spark of the night is
	// plain white (and Forward+'s curve, in sixteen bits, gives back black for hundreds of times that)
	ALBEDO = c / max(1.0, max(c.r, max(c.g, c.b)) / (1.4 * g_full));
}
