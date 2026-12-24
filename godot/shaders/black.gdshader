// The dark inside a stack of containers, drawn before all else for what it hides, and the air before it.
shader_type spatial;
render_mode unshaded, shadows_disabled;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
void fragment() {
	ALBEDO = vec3(0.0);
	HAZE
}
