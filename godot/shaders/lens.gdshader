// Water on the glass in front of the lens, far out of focus: soft beads that bend and blur what is
// behind them, runs that streak down. It has no edge finer than a few pixels: it is drawn small, by
// itself, and the picture's finish reads it (post.gdshader), where it was worked out at every pixel.
// rg: how far aside one sees through it, b: bead, a: run.
shader_type canvas_item;
render_mode blend_disabled, unshaded;
#include "res://shaders/noise.gdshaderinc"
uniform float wet = 0.4;
uniform float aspect = 1.7778;
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec4 acc = vec4(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float sc = layer == 0 ? 3.2 : 6.5;
		vec2 p = uv * vec2(aspect, 1.0) * sc;
		vec2 cell = floor(p);
		for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			vec2 h = tt_hash22(c + float(layer) * 31.0);
			float at = TIME * (0.08 + h.y * 0.12) + h.x;
			vec2 h2 = tt_hash22(c * 1.37 + floor(at) * 7.1);
			if (h2.x < mix(0.86, 0.55, uv.y)) continue;
			float life = fract(at);
			float r = (0.06 + h2.y * h2.y * h2.y * h2.y * 0.16) * (layer == 0 ? 1.0 : 0.6) * smoothstep(0.0, 0.2, life);
			vec2 center = c + 0.15 + h2 * 0.7;
			float runs = step(0.6, h2.y);
			center.y -= runs * life * life * 3.0;
			vec2 d = p - center;
			d.y *= mix(1.0, 0.6, runs * smoothstep(0.2, 0.6, life));
			float rr = length(d) / max(r, 1e-3);
			float m = (1.0 - smoothstep(0.05, 1.0, rr)) * (1.0 - smoothstep(0.8, 1.0, life));
			if (m > acc.z) acc.xyz = vec3(-d / sc / vec2(aspect, 1.0) * 1.4, m);
		}
	}
	float lane = floor(uv.x * 9.0);
	float lh = tt_hash12(vec2(lane, floor(TIME * 0.07 + tt_hash12(vec2(lane, 3.0)))));
	float xr = (lane + 0.5 + (lh - 0.5) * 0.6) / 9.0 + sin(uv.y * 14.0 + lh * 20.0) * 0.004;
	acc.w = (1.0 - smoothstep(0.0, 0.006, abs(uv.x - xr))) * step(0.72, lh) * smoothstep(1.0, 0.3, uv.y + lh * 0.5);
	acc.y = -acc.y;
	acc *= min(1.0, wet * 1.6);
	COLOR = vec4(acc.xy * acc.z * acc.z + vec2(sin(UV.y * 80.0 + TIME) * 0.0015 * acc.w, 0.0), acc.zw);
}
