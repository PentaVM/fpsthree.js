// Lit lenses, obstruction lights and windows (structures.js lit glass):
// additive and very bright, so the glow pass blooms them.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(1.0);
uniform float gain = 1.0;
void fragment() {
	ALBEDO = color * gain;
}
