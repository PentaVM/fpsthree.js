// The rings the drops leave on standing water, worked out once a frame on a tile that repeats
// (rain.gd), in place of at every pixel of the ground: ground.gdshader reads it at four sizes.
shader_type canvas_item;
render_mode blend_disabled, unshaded;
#include "res://shaders/noise.gdshaderinc"
const float CELLS = 10.0;
void fragment() {
	vec2 q = UV * CELLS;
	vec2 cell = floor(q);
	vec2 acc = vec2(0.0);
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 c = cell + vec2(float(i), float(j));
		vec2 h = tt_hash22(mod(c, CELLS) + 41.0);
		float phase = fract(TIME * 1.3 + h.x * 7.0);
		vec2 d = q - (c + h);
		float r = length(d);
		float at = r - phase * 1.1;
		float w = exp(-81.0 * at * at) * (1.0 - phase) * (1.0 - phase);
		acc += (r > 1e-4 ? d / r : vec2(0.0)) * w * sin(at * 40.0);
	}
	COLOR = vec4(acc, 0.0, 1.0);
}
