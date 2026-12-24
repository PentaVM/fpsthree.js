// Lamps in a house at night are thirty times what the moon gives the wood about it: the eye takes in both at
// once, a camera does not. Within its walls (boxes) the light is as many stops less, and some of that near them.
// (What is baked has it already: tools/unreal/lamps.py rooms. This is for the moon and what glows.)
uniform float l_dim = 0.0;
uniform vec4 l_box[3]; // middle x z, half its width and depth
uniform vec3 l_top; // and how high each goes

float rooms(vec3 p) {
	if (l_dim == 0.0) return 1.0;
	float d = 1e5;
	for (int i = 0; i < 3; i++) {
		vec2 q = abs(p.xz - l_box[i].xy) - l_box[i].zw;
		d = min(d, max(max(q.x, q.y), p.y - l_top[i]));
	}
	return exp2(-l_dim * mix(1.0, 0.4 * (1.0 - smoothstep(0.0, 4.0, d)), smoothstep(-0.03, 0.03, d)));
}
