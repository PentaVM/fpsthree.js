shader_type spatial;
render_mode unshaded, shadows_disabled;
// Something that gives light by itself: a bulb's wire (light: what it sends out, in the scene's own units).
global uniform float g_pre;
uniform vec3 light = vec3(1.0);

void fragment() {
	ALBEDO = light * g_pre;
}
