// Everything held or worn as the world sees it: the men, their rifles, what lies on the ground. The first person's
// (gear.gdshader) without its lens and without the scope's cone. That one may throw a pixel away, and a card that cannot
// tell beforehand whether a thing is there puts off writing down how far it is: what stands behind gets painted too.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://shaders/gear.gdshaderinc"
