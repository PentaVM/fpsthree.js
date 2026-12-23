shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled, alpha_to_coverage;
#define HAIR
#include "res://shaders/crowd.gdshaderinc"
