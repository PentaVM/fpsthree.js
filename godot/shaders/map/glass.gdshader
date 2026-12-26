shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://shaders/map/map.gdshaderinc"
uniform vec4 color : source_color = vec4(0.6, 0.65, 0.66, 1.0);
uniform float alpha = 0.3;
uniform float rough = 0.05;
uniform sampler2D t_crack : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_black;
uniform sampler2D t_dirt : filter_linear_mipmap, repeat_enable, hint_default_black;
void fragment() {
	mediump float crack = texture(t_crack, UV).r;
	mediump float dirt = texture(t_dirt, UV).r;
	vec3 face = FACE;
	vec3 eye = CAMERA_POSITION_WORLD - v_at;
	float off = length(eye);
	eye /= off;
	float edge = pow(1.0 - abs(dot(face, eye)), 4.0);
	mediump vec3 c = mix(color.rgb * 0.25, vec3(0.55), max(crack, dirt * 0.6));
	ALPHA = clamp(mix(alpha * 0.35, 0.85, max(max(crack, dirt * 0.5), edge * 0.6)), 0.0, 1.0);
	mediump float r = mix(rough, 0.6, max(crack, dirt));
	vec3 from = vec3(0.0);
#ifdef OWN
	ALBEDO = own_light(v_at, face, eye, off, c, 0.0, r, 0.6, 1.0, LIT(face, face, from).rgb, vec3(0.0), vec3(0.0));
#else
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.6;
	IRRADIANCE = LIT(face, face, from);
	SPARKS
#endif
}
