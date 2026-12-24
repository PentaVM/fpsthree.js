// A picture with holes in it, and the air before it.
shader_type spatial;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D map : source_color, filter_linear_mipmap, repeat_enable;
uniform float cut = 0.5;
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform float specular = 0.5;
void fragment() {
	vec4 t = texture(map, UV) * albedo;
	ALBEDO = t.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	SKYLIGHT
	SPARKS
	HAZE
}
