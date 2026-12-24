// One colour, and the air before it (the yard's plainest things: world.gd).
shader_type spatial;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform vec4 albedo : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform float specular = 0.5;
void fragment() {
	ALBEDO = albedo.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	SKYLIGHT
	SPARKS
	HAZE
}
