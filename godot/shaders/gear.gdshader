// Everything held or worn: guns, sleeves and gloves. The model's own maps, a camouflage laid
// over the paint, rain standing on it in beads and running off, and, in the first person, a
// lens of its own, a depth of its own (it never goes into a wall) and the cone of a
// riflescope cut through what stands ahead of the eyepiece.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#define HELD
#include "res://shaders/gear.gdshaderinc"
