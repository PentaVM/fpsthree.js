// A lamp's halo: a camera-facing quad that never gets smaller than a few
// pixels, so a flood 150 m off still shows (and shows in the wet ground's
// mirror) instead of falling between pixels.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.8, 0.6);
uniform float gain = 4.0;
uniform float size = 0.6;      // m, the halo's radius up close
uniform float min_px = 3.0;    // never under this many pixels across
void vertex() {
	vec4 c = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = max(-c.z, 0.1);
	// pixels per metre at this distance
	float ppm = PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / d;
	float r = max(size, min_px / ppm);
	c.xy += VERTEX.xy * r;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float k = max(0.0, 1.0 - dot(q, q));
	ALBEDO = color * gain * k * k;
}
