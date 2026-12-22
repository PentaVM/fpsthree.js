// Lit lenses, obstruction lights and windows (structures.js lit glass):
// additive and very bright, so the glow pass blooms them.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
global uniform vec4 g_day; // (by day the lamps are out, and their lenses no more than pale)
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
uniform vec3 color = vec3(1.0); // the web's own figure, in its light
uniform float gain = 0.05236; // ... in the yard's units (air.gd UNIT)
void fragment() {
	ALBEDO = (g_day.w > 0.5 ? g_day.rgb * 0.35 : color * gain) * g_pre;
}
