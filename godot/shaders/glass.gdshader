// Lit lenses, obstruction lights and windows (structures.js lit glass):
// additive and very bright, so the glow pass blooms them.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color = vec3(1.0); // the web's own figure, in its light
uniform float gain = 0.05236; // ... in the yard's units (air.gd UNIT)
void fragment() {
	ALBEDO = color * gain;
}
