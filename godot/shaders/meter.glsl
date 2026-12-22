#[compute]
#version 450
// The camera body's light meter (post.js "metering"): the picture's log luminance, its middle
// weighing more, from the scene as it is before the exposure. 16 x 9 places, each the mean of
// 16 points round it, so no single spark or lamp sets it.
layout(local_size_x = 1, local_size_y = 1, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2D scene;
layout(set = 0, binding = 1, std430) restrict buffer Out { float v[4]; } o;
layout(push_constant, std430) uniform P { vec2 size; float unit; float pad; } p;
void main() {
	float s = 0.0, w = 0.0;
	for (int y = 0; y < 9; y++) for (int x = 0; x < 16; x++) {
		vec2 c = (vec2(x, y) + 0.5) / vec2(16.0, 9.0);
		float m = 0.0;
		for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) {
			vec2 uv = c + (vec2(i, j) - 1.5) / 4.0 / vec2(16.0, 9.0);
			vec3 col = texelFetch(scene, ivec2(uv * p.size), 0).rgb * p.unit;
			float l = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0);
			if (!(l < 1e6)) l = 0.0;
			m += l / (1.0 + l * 0.9);
		}
		float cw = 1.0 - 0.6 * length(c - 0.5);
		s += log2(max(m / 16.0, 1e-6)) * cw;
		w += cw;
	}
	o.v[0] = s / w;
	o.v[1] += 1.0;
}
