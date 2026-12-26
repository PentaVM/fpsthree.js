shader_type spatial;
#include "res://shaders/map/map.gdshaderinc"
void fragment() {
	mediump vec4 b = texture(t_b, UV);
	mediump vec4 o = texture(t_o, UV);
	mediump vec3 c = own(b.rgb, adj) * tint.rgb;
	ALPHA = b.a;
	vec3 from = vec3(0.0);
	vec3 face = FACE;
#ifdef OWN
	vec3 eye = CAMERA_POSITION_WORLD - v_at;
	float off = length(eye);
	ALBEDO = own_light(v_at, face, eye / off, off, c, o.b, o.g, 0.5, 1.0, LIT(face, face, from).rgb, vec3(0.0), vec3(0.0));
#else
	ALBEDO = c;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	IRRADIANCE = LIT(face, face, from);
	SPARKS
#endif
}
