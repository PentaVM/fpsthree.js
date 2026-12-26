shader_type spatial;
#include "res://shaders/map/map.gdshaderinc"
void fragment() {
	vec4 b = texture(t_b, UV);
	vec4 o = texture(t_o, UV);
	ALBEDO = own(b.rgb, adj) * tint.rgb;
	ALPHA = b.a;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	vec3 from = vec3(0.0);
	IRRADIANCE = LIT(mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * NORMAL, from);
	SPARKS
}
