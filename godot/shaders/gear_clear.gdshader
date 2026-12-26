// gear.gdshader for a sight's glass or a visor: seen through.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled, blend_mix;
#define HELD
#define CLEAR
#include "res://shaders/gear.gdshaderinc"
