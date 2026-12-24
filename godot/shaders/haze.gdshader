// The storm's air (air.gdshaderinc) summed along the rays of a coarse grid over the picture and kept at four
// depths, side by side; every material reads its own between them (haze.gdshaderinc).
shader_type canvas_item;
render_mode blend_disabled, unshaded;
#include "res://shaders/air.gdshaderinc"
#define HAZE_W 72.0 // (as haze.gdshaderinc has them; that one reads what this one draws, and is not for it)
#define HAZE_H 40.0
uniform vec3 eye;
uniform mat3 rays; // the picture's right and up, as far as its edges, and its middle
const vec4 FAR = vec4(8.0, 26.0, 64.0, 140.0);
void fragment() {
	vec2 at = floor(vec2(UV.x * HAZE_W * 4.0, UV.y * HAZE_H));
	int last = int(at.x / HAZE_W);
	vec2 ndc = vec2(mod(at.x, HAZE_W) / (HAZE_W - 1.0), 1.0 - at.y / (HAZE_H - 1.0)) * 2.0 - 1.0;
	vec3 rd = normalize(rays * vec3(ndc, 1.0));
	vec3 sum = vec3(0.0);
	float T = 1.0, near = 0.0;
	for (int i = 0; i <= last; i++) {
		float step_l = (FAR[i] - near) / 5.0;
		for (int j = 0; j < 5; j++) {
			float d;
			vec3 e;
			air_at(eye + rd * (near + (float(j) + 0.5) * step_l), eye, d, e);
			float a = exp(-d * step_l);
			sum += e * T * (d > 1e-5 ? (1.0 - a) / d : step_l);
			T *= a;
		}
		near = FAR[i];
	}
	COLOR = vec4(sum, T);
}
