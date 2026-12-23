shader_type spatial;
// The lightning's channel: a white core in a violet glare, gone with the stroke.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform float k = 0.0;
void fragment() {
	float d = abs(UV.x);
	ALBEDO = min(((vec3(1.0, 0.96, 1.0) * smoothstep(0.22, 0.05, d) * 24.0 + vec3(0.5, 0.55, 1.0) * exp(-d * d * 14.0) * 2.0 * max(1.0 - d, 0.0)) * k * max(UV.y, 0.0)) * g_pre, vec3(16.0 * g_full));
}
