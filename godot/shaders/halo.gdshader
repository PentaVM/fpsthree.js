// The glare of a flood head as the camera sees it (lights.js buildGlare): blinding from inside
// its beam, a dull lens from outside it, so its strength is the head's own pattern of light
// toward the camera. In the wet ground's mirror the same rule gives each reflection its own.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform vec3 color = vec3(1.0, 0.8, 0.6);
uniform float cd = 1.0;        // its candela in the yard's units
uniform float gain = 1.0;      // how much of it burns
uniform float size = 3.2;      // m across
uniform float min_px = 5.0;    // never under this many pixels across, and dimmer for it
uniform bool mast = true;      // the mast heads' pattern; else a plain cone
uniform vec2 cone = vec2(0.58, 0.93);
uniform float mast_tan = 2.427;
uniform sampler2D cookie : filter_linear, repeat_disable;
varying float v_k;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float d = max(length(to), 0.5);
	vec3 v = to / d;
	float pat = 0.03;
	if (mast) {
		vec2 q = vec2(-v.x, v.z) / max(-v.y, 0.05) / mast_tan;
		pat += (v.y < 0.0 ? 1.0 : 0.0) * textureLod(cookie, q * 0.5 + 0.5, 0.0).r;
	} else {
		pat += smoothstep(cone.x, cone.y, -v.y);
	}
	vec4 c = VIEW_MATRIX * vec4(at + v * 1.2, 1.0);
	float ppm = abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(-c.z, 0.1);
	// (the wet ground's mirror is drawn at half the picture's size: scripts/mirror.gd)
	float r = max(size * 0.5, min_px * ((CAMERA_VISIBLE_LAYERS & 1024u) != 0u ? 1.0 : 1.5) / ppm);
	float shrink = size * 0.5 / r;
	v_k = cd * pat * 0.16 / (size * size) * shrink * shrink * gain;
	c.xy += VERTEX.xy * r;
	POSITION = PROJECTION_MATRIX * c;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	float g = exp(-r2 * 9.0) + 0.06 * exp(-r2 * 2.2);
	ALBEDO = min((color * (v_k * g * (1.0 - smoothstep(0.8, 1.0, r2)))) * g_pre, vec3(16.0 * g_full));
}
