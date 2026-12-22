// The camera's own finish over the picture (post.js): water on the lens, the focus about the
// riflescope, sharpening, the sensor's grain, the night's colour, the vignette, and what the
// player's body adds to it: the blood at the edges when he is hurt, the dark of fire close by.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float wet = 0.4;
uniform float vig = 0.6;
uniform float grain = 0.5;
uniform float sharpen = 0.8;
uniform float lens = 0.0;
uniform float lift = 0.25;
uniform float hurt = 0.0;
uniform float suppress = 0.0;
uniform float scope = 0.0;
uniform float scope_r = 1.0;
uniform float bloom = 1.0;
global uniform vec4 g_day;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

// Water on the glass in front of the lens, far out of focus: soft beads that bend and blur
// what is behind them, runs that streak down. xy: refraction, z: bead, w: run.
vec4 water(vec2 uv, float aspect, float t) {
	vec4 acc = vec4(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float sc = layer == 0 ? 3.2 : 6.5;
		vec2 p = uv * vec2(aspect, 1.0) * sc;
		vec2 cell = floor(p);
		for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			vec2 h = tt_hash22(c + float(layer) * 31.0);
			float rate = 0.08 + h.y * 0.12;
			float gen = floor(t * rate + h.x);
			float life = fract(t * rate + h.x);
			vec2 h2 = tt_hash22(c * 1.37 + gen * 7.1);
			float present = step(mix(0.86, 0.55, uv.y), h2.x);
			if (present < 0.5) continue;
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
	float lh = tt_hash12(vec2(lane, floor(t * 0.07 + tt_hash12(vec2(lane, 3.0)))));
	float xr = (lane + 0.5 + (lh - 0.5) * 0.6) / 9.0 + sin(uv.y * 14.0 + lh * 20.0) * 0.004;
	acc.w = (1.0 - smoothstep(0.0, 0.006, abs(uv.x - xr))) * step(0.72, lh) * smoothstep(1.0, 0.3, uv.y + lh * 0.5);
	return acc;
}

vec3 see(vec2 uv, float lod) { return textureLod(screen, uv, lod).rgb; }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	float aspect = px.y / px.x;
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(c, c);
	if (lens > 0.0) { // a chest camera's barrel, filled to its edges
		float k = lens * 0.9;
		float R = 0.25 * aspect * aspect;
		uv = 0.5 + c * (1.0 + k * r2) / (1.0 + k * R) / vec2(aspect, 1.0);
	}
	float res = clamp(log2(1.0 / px.y / 1080.0), 0.0, 2.0); // the blurs' size on this screen
	vec4 w = vec4(0.0);
	float film = 0.0;
	if (wet > 0.0) {
		vec2 up = vec2(uv.x, 1.0 - uv.y);
		w = water(up, aspect, TIME);
		w.y = -w.y;
		w *= min(1.0, wet * 1.6);
		film = min(1.0, wet * 2.0) * 0.3 * smoothstep(0.45, 0.8, tt_noise(up * vec2(3.0, 2.0) + vec2(0.0, TIME * 0.05)));
		vec2 bend = w.xy * w.z * w.z + (vec2(tt_noise(up * 5.0 + TIME * 0.3), tt_noise(up * 5.0 + 5.0 - TIME * 0.3)) - 0.5) * 0.0018 * film;
		bend.x += sin(uv.y * 80.0 + TIME) * 0.0015 * w.w;
		uv += bend;
	}
	// the glass spreads the colours a little toward the edges
	vec2 ca = (uv - 0.5) * 0.0022 * r2;
	vec3 col = vec3(see(uv + ca, 0.0).r, see(uv, 0.0).g, see(uv - ca, 0.0).b);
	if (sharpen > 0.0) {
		float e0 = luma(see(uv + vec2(px.x, 0.0), 0.0)), e1 = luma(see(uv - vec2(px.x, 0.0), 0.0));
		float e2 = luma(see(uv + vec2(0.0, px.y), 0.0)), e3 = luma(see(uv - vec2(0.0, px.y), 0.0));
		float s = clamp((luma(col) - (e0 + e1 + e2 + e3) * 0.25) * 0.8 * sharpen, -0.05, 0.05);
		col += s * (1.0 - smoothstep(0.6, 0.95, max(max(e0, e1), max(e2, e3))));
	}
	if (w.z + w.w + film > 0.001) {
		col = mix(col, see(uv, 4.5 + res) * 1.05, sqrt(w.z) * 0.9);
		col = mix(col, see(uv, 3.0 + res), clamp(w.w * 0.6 + film * 0.12, 0.0, 1.0));
		// each bead gathers a little of the floods about it, and the film streaks them down
		vec3 glare = max(see(uv, 6.0 + res) - 0.12, 0.0);
		col += glare * (w.z * w.z * 0.35 + film * 0.25);
	}
	// at the riflescope the world round the eyepiece is out of focus, and its tube's edge dark
	if (scope > 0.0) {
		float sr = length((SCREEN_UV - 0.5) * vec2(aspect, 1.0)) * 2.0;
		float outside = scope * smoothstep(scope_r * 0.92, scope_r * 1.12, sr);
		if (outside > 0.002) {
			float rad = (0.006 + 0.012 * smoothstep(scope_r * 1.05, scope_r * 2.0, sr)) * outside;
			float rot = tt_hash12(floor(FRAGCOORD.xy / 2.0)) * 6.2832;
			vec3 acc = col;
			for (int i = 0; i < 16; i++) {
				float fi = float(i) + 0.5;
				float a = fi * 2.39996 + rot;
				acc += see(uv + vec2(cos(a), sin(a)) * rad * sqrt(fi / 16.0) / vec2(aspect, 1.0), 1.5 + res);
			}
			col = mix(col, acc / 17.0 * (1.0 - 0.12 * outside), outside);
		}
		col *= 1.0 - scope * 0.5 * smoothstep(scope_r * 0.97, scope_r * 1.02, sr) * (1.0 - smoothstep(scope_r * 1.02, scope_r * 1.45, sr));
	}
	// (the engine's curve closes the shadows a little more than this camera's: post.js tt_tonemap)
	vec3 up3 = max(vec3(0.4977) - col, 0.0);
	col += 1.317 * col * up3 * up3;
	// the sensor: more grain where there is less light, some of it in colour
	vec3 lin = pow(max(col, 0.0), vec3(2.2));
	float lum = luma(lin);
	if (grain > 0.0) {
		vec2 fc = FRAGCOORD.xy;
		float fr = fract(TIME * 13.7) * 431.0;
		float n1 = tt_hash12(fc + fr) - 0.5;
		vec2 cc = floor(fc / 2.0);
		float n2 = tt_hash12(cc * 1.37 + fr * 0.49) - 0.5;
		float n3 = tt_hash12(cc * 0.71 + fr * 0.23) - 0.5;
		float sigma = 0.055 * sqrt(lum + 0.004) * grain;
		lin += vec3(n1) * sigma * 1.4 + vec3(n2, n3 * 0.6, -n2 - n3) * sigma * 0.8;
		lin = max(lin, 0.0);
	}
	// mixed sodium and white floods: the shadows drift to teal; blacks are black
	float l2 = luma(lin);
	lin = mix(lin, lin * vec3(0.9, 1.03, 1.05), (1.0 - smoothstep(0.0, 0.35, l2)) * (1.0 - 0.75 * g_day.w));
	lin = mix(vec3(l2), lin, 1.1);
	float blk = 0.002 * (1.0 - lift);
	lin = max(lin - blk, 0.0) / (1.0 - blk);
	lin = pow(lin, vec3(1.0 - 0.2 * lift));
	lin *= mix(1.0 - 0.55 * vig, 1.0, 1.0 - smoothstep(0.3, 1.3, length(c) * 1.05));
	col = pow(clamp(lin, 0.0, 1.0), vec3(1.0 / 2.2));
	float edge = length(c / vec2(aspect, 1.0)) * 2.0;
	col = mix(col, col * vec3(0.35, 0.34, 0.33), suppress * smoothstep(0.45, 1.25, edge) * 0.9);
	col = mix(col, vec3(0.47, 0.0, 0.0), hurt * smoothstep(0.55, 1.4, edge) * 0.85);
	col += (tt_hash12(FRAGCOORD.xy + 0.5) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
