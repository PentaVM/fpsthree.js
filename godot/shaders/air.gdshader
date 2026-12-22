// The air of the storm (post.js, the fog pass): rain sheets blown through the lights, the
// curtains of the rain itself streaming down its slant, the spray along the ground and what the
// gusts tear off the stacks' roofs; and round every lamp head the rain that glows whichever
// way the lamp aims.
shader_type fog;
#include "res://shaders/air.gdshaderinc"
uniform vec3 eye;

vec3 rnd(vec3 v) {
	v = fract(v * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yxz + 33.33);
	return fract((v.xxy + v.yxx) * v.zyx);
}
void fog() {
	vec3 p = WORLD_POSITION;
	float t = g_time, d;
	vec3 e;
	air_at(p, eye, d, e);
	// (The engine keeps these in coarse whole steps, leaves out what is thinner than one of them
	// and weighs the light by the density. A grain finer than a step carries what falls between
	// two, and the volume's own blur in space and time puts it back; thin air is drawn as less
	// often, not as thinner.)
	vec3 n = rnd(vec3(p * 7.31 + t * 31.7));
	float D = d + n.x / 1024.0;
	float often = 1.0;
	if (d < 0.0011) {
		often = clamp(d / 0.0011, 0.08, 1.0);
		D = n.y < often ? 0.0011 : 0.0;
	}
	DENSITY = D;
	ALBEDO = vec3(1.0);
	EMISSION = D > 0.0 ? (e / often + n.zxy / vec3(511.0, 511.0, 255.0)) / D : vec3(0.0);
}
