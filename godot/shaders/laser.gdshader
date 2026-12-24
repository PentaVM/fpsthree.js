// A red laser: its spot, and the thread of it that the air shows (thicker with rain, broken by the
// drops). A quad each: the spot's faces the eye; the thread goes from `from` to `to`.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform bool thread = false;
uniform vec3 from = vec3(0.0);
uniform vec3 to = vec3(0.0, 0.0, -1.0);
uniform float air = 0.3; // how much of it the air shows
uniform float t = 0.0;
varying vec2 q;
varying float off; // how far from the eye, in pixels a metre
varying float along;
void vertex() {
	q = UV * 2.0 - 1.0;
	float px = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // a pixel, at one metre
	if (thread) {
		vec3 a = (VIEW_MATRIX * vec4(from, 1.0)).xyz, b = (VIEW_MATRIX * vec4(to, 1.0)).xyz;
		if (a.z > -0.05) a = mix(a, b, clamp((a.z + 0.05) / max(a.z - b.z, 1e-3), 0.0, 1.0));
		vec3 c = mix(a, b, UV.x);
		vec3 dir = normalize(b - a);
		vec3 side = normalize(cross(dir, normalize(c)) + vec3(1e-6));
		float w = max(0.0022, -c.z * px * 1.2);
		off = -c.z * px * 1.2;
		along = UV.x * length(to - from);
		VERTEX = c + side * q.y * w;
	} else {
		vec3 c = (VIEW_MATRIX * vec4(to, 1.0)).xyz;
		c *= 1.0 - min(0.06 / max(length(c), 0.1), 0.5); // (off the wall it is on)
		float r = max(0.007 + 0.0006 * -c.z, -c.z * px * max(2.6, VIEWPORT_SIZE.y * 0.0045)); // (its glare in the eye: as wide on any screen)
		off = 0.0;
		VERTEX = c + vec3(q * r * 3.0, 0.0);
	}
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
float hash(float n) { return fract(sin(n) * 43758.5453); }
void fragment() {
	float full = g_full;
	if (thread) {
		float drops = pow(hash(floor(along * 26.0) + floor(t * 40.0) * 7.0), 14.0); // (where one crosses it)
		float haze = 0.7 + 0.3 * sin(along * 1.7 - t * 1.3) * sin(along * 0.6 + t * 0.7);
		ALBEDO = vec3(1.0, 0.06, 0.03) * exp(-q.y * q.y * 3.0) * 0.0022 / max(0.0022, off) * full * air * (0.3 * haze + 1.6 * drops);
	} else {
		float r2 = dot(q, q);
		ALBEDO = (vec3(1.0, 0.05, 0.03) * (exp(-r2 * 18.0) * 2.0 + exp(-r2 * 4.0) * 0.24) + vec3(0.9, 0.7, 0.6) * exp(-r2 * 60.0)) * full * (0.9 + 0.1 * hash(floor(t * 60.0)));
	}
}
