// As crowd_shade.gdshader, his hair.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#define SHADE
#define HAIR
#include "res://shaders/crowd.gdshaderinc"
