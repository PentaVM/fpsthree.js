// gear.gdshader for what is seen from both its sides (a strap, a hem). Its own file, so that it is made with the
// others when the game is built and not on the player's device.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#define HELD
#include "res://shaders/gear.gdshaderinc"
