shader_type spatial;
#include "res://shaders/map/map.gdshaderinc"
void fragment() {
	vec4 b = texture(t_b, UV);
	vec4 o = texture(t_o, UV);
	ALBEDO = own(b.rgb, adj) * tint.rgb;
	ALPHA = b.a;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	IRRADIANCE = LIT(mat3(INV_VIEW_MATRIX) * NORMAL);
}
