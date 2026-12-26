// The shadow alone of one of the dead, where the lamps' shadows are a picture that his own shader reads (map/own.gdshaderinc):
// what is drawn into that picture must not hold it.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#define SHADE
#include "res://shaders/crowd.gdshaderinc"
