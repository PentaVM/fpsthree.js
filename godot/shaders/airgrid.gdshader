// The storm's air (air.gdshaderinc) summed
// along the rays of a coarse grid over the screen, kept at four depths, and each pixel reads
// between them at its own: soft in the open, and exact at every edge.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/air.gdshaderinc"
global uniform float g_pre;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float dither = 0.0; // (where the picture is kept in ten bits)
varying vec4 s1;
varying vec4 s2;
varying vec4 s3;
varying vec4 s4;
const vec4 FAR = vec4(8.0, 26.0, 64.0, 140.0);

void vertex() {
	vec2 ndc = VERTEX.xy * 2.0;
	POSITION = vec4(ndc, 0.5, 1.0);
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 0.5, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(v.xyz / v.w, 0.0)).xyz);
	vec3 o = CAMERA_POSITION_WORLD;
	vec3 sum = vec3(0.0);
	float T = 1.0, near = 0.0;
	vec4 got[4];
	for (int i = 0; i < 4; i++) {
		float step_l = (FAR[i] - near) / 5.0;
		for (int j = 0; j < 5; j++) {
			float d;
			vec3 e;
			air_at(o + rd * (near + (float(j) + 0.5) * step_l), o, d, e);
			float a = exp(-d * step_l);
			sum += e * T * (d > 1e-5 ? (1.0 - a) / d : step_l);
			T *= a;
		}
		got[i] = vec4(sum, T);
		near = FAR[i];
	}
	s1 = got[0];
	s2 = got[1];
	s3 = got[2];
	s4 = got[3];
}

void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float d = z <= 0.0 ? 1e4 : length(v.xyz / v.w);
	vec4 c = mix(vec4(0.0, 0.0, 0.0, 1.0), s1, clamp(d / FAR.x, 0.0, 1.0));
	c = mix(c, s2, clamp((d - FAR.x) / (FAR.y - FAR.x), 0.0, 1.0));
	c = mix(c, s3, clamp((d - FAR.y) / (FAR.z - FAR.y), 0.0, 1.0));
	c = mix(c, s4, clamp((d - FAR.z) / (FAR.w - FAR.z), 0.0, 1.0));
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	ALBEDO = max(c.rgb * g_pre + (n - 0.5) * dither, vec3(0.0));
	ALPHA = 1.0 - c.a;
}
