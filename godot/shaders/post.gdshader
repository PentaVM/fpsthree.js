// The camera's own finish over the picture (post.js): water on the lens, the focus about the
// riflescope, sharpening, the sensor's grain, the night's colour, the vignette, and what the
// player's body adds to it: the blood at the edges when he is hurt, the dark of fire close by.
shader_type canvas_item;
#include "res://shaders/noise.gdshaderinc"
uniform sampler2D screen : filter_linear, repeat_disable; // what the eye sees (scripts/eye.gd)
uniform sampler2D soft0 : filter_linear, repeat_disable; // and that out of focus: a quarter of its size,
uniform sampler2D soft1 : filter_linear, repeat_disable; // a sixteenth
uniform sampler2D soft2 : filter_linear, repeat_disable; // and a sixty-fourth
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
uniform bool grown = false; // the picture is drawn smaller than it is shown
global uniform vec4 g_day;

mediump float luma(vec3 c_) { mediump vec3 c = c_; return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

uniform sampler2D water : filter_linear, repeat_disable, hint_default_black; // (lens.gdshader)

mediump vec3 see(vec2 uv) { return textureLod(screen, uv, 0.0).rgb; }
// (each lod is half the size of the one before)
mediump vec3 blur(vec2 uv, float lod) {
	if (lod < 4.0) return mix(textureLod(soft0, uv, 0.0).rgb, textureLod(soft1, uv, 0.0).rgb, clamp(lod * 0.5 - 1.0, 0.0, 1.0));
	return mix(textureLod(soft1, uv, 0.0).rgb, textureLod(soft2, uv, 0.0).rgb, clamp(lod * 0.5 - 2.0, 0.0, 1.0));
}

void fragment() {
	vec2 px = 1.0 / vec2(textureSize(screen, 0));
	float aspect = px.y / px.x;
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(aspect, 1.0);
	float r2 = dot(c, c);
	if (lens > 0.0) { // a chest camera's barrel, filled to its edges
		mediump float k = lens * 0.9;
		float R = 0.25 * aspect * aspect;
		uv = 0.5 + c * (1.0 + k * r2) / (1.0 + k * R) / vec2(aspect, 1.0);
	}
	float res = clamp(log2(1.0 / px.y / 1080.0), 0.0, 2.0); // the blurs' size on this screen
	mediump vec4 w = vec4(0.0);
	mediump float film = 0.0;
	if (wet > 0.0) {
		vec2 up = vec2(uv.x, 1.0 - uv.y);
		w = textureLod(water, uv, 0.0);
		film = min(1.0, wet * 2.0) * 0.3 * smoothstep(0.45, 0.8, tt_noise(up * vec2(3.0, 2.0) + vec2(0.0, TIME * 0.05)));
		vec2 bend = w.xy + (vec2(tt_noise(up * 5.0 + TIME * 0.3), tt_noise(up * 5.0 + 5.0 - TIME * 0.3)) - 0.5) * 0.0018 * film;
		uv += bend;
	}
	// the glass spreads the colours a little toward the edges
	vec2 ca = (uv - 0.5) * 0.0022 * r2;
	mediump vec3 col;
	if (grown) { // drawn smaller than it is shown: Catmull and Rom's curve through sixteen of its points, in five readings
		vec2 at = uv / px, mid = floor(at - 0.5) + 0.5, f = at - mid;
		vec2 w0 = f * (f * (1.0 - 0.5 * f) - 0.5), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (0.5 * f - 0.5);
		vec2 wm = 1.0 - w0 - w3;
		vec2 t0 = (mid - 1.0) * px, tm = (mid + w2 / wm) * px, t3 = (mid + 2.0) * px;
		mediump vec3 c0 = see(tm), c1 = see(vec2(tm.x, t0.y)), c2 = see(vec2(t0.x, tm.y)), c3 = see(vec2(t3.x, tm.y)), c4 = see(vec2(tm.x, t3.y));
		mediump vec4 k = vec4(wm.x * w0.y, w0.x * wm.y, w3.x * wm.y, wm.x * w3.y);
		mediump float km = wm.x * wm.y;
		col = (c0 * km + c1 * k.x + c2 * k.y + c3 * k.z + c4 * k.w) / (km + k.x + k.y + k.z + k.w);
		mediump vec3 lo = min(c0, min(min(c1, c2), min(c3, c4))), hi = max(c0, max(max(c1, c2), max(c3, c4)));
		col = clamp(col, lo, hi); // (no dark ring about a lamp)
		mediump vec3 plain = see(uv);
		col += vec3(see(uv + ca).r - plain.r, 0.0, see(uv - ca).b - plain.b);
		mediump float e0 = luma(c1), e1 = luma(c2), e2 = luma(c3), e3 = luma(c4);
		mediump float s = clamp((luma(col) - (e0 + e1 + e2 + e3) * 0.25) * 0.7 * sharpen, -0.05, 0.05);
		col += s * (1.0 - smoothstep(0.6, 0.95, max(max(e0, e1), max(e2, e3))));
	} else {
		col = vec3(see(uv + ca).r, see(uv).g, see(uv - ca).b);
	}
	if (!grown && sharpen > 0.0) {
		mediump float e0 = luma(see(uv + vec2(px.x, 0.0))), e1 = luma(see(uv - vec2(px.x, 0.0)));
		mediump float e2 = luma(see(uv + vec2(0.0, px.y))), e3 = luma(see(uv - vec2(0.0, px.y)));
		mediump float s = clamp((luma(col) - (e0 + e1 + e2 + e3) * 0.25) * 0.8 * sharpen, -0.05, 0.05);
		col += s * (1.0 - smoothstep(0.6, 0.95, max(max(e0, e1), max(e2, e3))));
	}
	if (w.z + w.w + film > 0.001) {
		// (the three of them read once, and what lies between two of them mixed from that: as blur has it)
		mediump vec3 b0 = textureLod(soft0, uv, 0.0).rgb, b1 = textureLod(soft1, uv, 0.0).rgb, b2 = textureLod(soft2, uv, 0.0).rgb;
		mediump float half_way = res * 0.5;
		col = mix(col, mix(b1, b2, min(0.25 + half_way, 1.0)) * 1.05, sqrt(w.z) * 0.9);
		col = mix(col, res < 1.0 ? mix(b0, b1, 0.5 + half_way) : mix(b1, b2, half_way - 0.5), clamp(w.w * 0.6 + film * 0.12, 0.0, 1.0));
		// each bead gathers a little of the floods about it, and the film streaks them down
		col += max(b2 - 0.12, 0.0) * (w.z * w.z * 0.35 + film * 0.25);
	}
	// at the riflescope the world round the eyepiece is out of focus, and its tube's edge dark
	if (scope > 0.0) {
		float sr = length((SCREEN_UV - 0.5) * vec2(aspect, 1.0)) * 2.0;
		mediump float outside = scope * smoothstep(scope_r * 0.92, scope_r * 1.12, sr);
		if (outside > 0.002) {
			float rad = (0.006 + 0.012 * smoothstep(scope_r * 1.05, scope_r * 2.0, sr)) * outside;
			float rot = tt_hash12(floor(FRAGCOORD.xy / 2.0)) * 6.2832;
			mediump vec3 acc = col;
			for (int i = 0; i < 16; i++) {
				float fi = float(i) + 0.5;
				float a = fi * 2.39996 + rot;
				acc += blur(uv + vec2(cos(a), sin(a)) * rad * sqrt(fi / 16.0) / vec2(aspect, 1.0), 1.5 + res);
			}
			col = mix(col, acc / 17.0 * (1.0 - 0.12 * outside), outside);
		}
		col *= 1.0 - scope * 0.5 * smoothstep(scope_r * 0.97, scope_r * 1.02, sr) * (1.0 - smoothstep(scope_r * 1.02, scope_r * 1.45, sr));
	}
	// (the engine's curve closes the shadows a little more than this camera's: post.js tt_tonemap)
	mediump vec3 up3 = max(vec3(0.4977) - col, 0.0);
	col += 1.317 * col * up3 * up3;
	// the sensor: more grain where there is less light, some of it in colour
	vec3 lin = pow(max(col, 0.0), vec3(2.2));
	mediump float lum = luma(lin);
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
	mediump float l2 = luma(lin);
	lin = mix(lin, lin * vec3(0.9, 1.03, 1.05), (1.0 - smoothstep(0.0, 0.35, l2)) * (1.0 - 0.75 * g_day.w));
	lin = mix(vec3(l2), lin, 1.1);
	float blk = 0.002 * (1.0 - lift);
	lin = max(lin - blk, 0.0) / (1.0 - blk);
	// (the shadows lifted, the vignette, and the screen's own curve: one power of the light and one of the edge)
	mediump float rim = mix(1.0 - 0.55 * vig, 1.0, 1.0 - smoothstep(0.3, 1.3, sqrt(r2) * 1.05));
	col = min(pow(lin, vec3((1.0 - 0.2 * lift) / 2.2)) * pow(rim, 1.0 / 2.2), 1.0);
	float edge = length(c / vec2(aspect, 1.0)) * 2.0;
	col = mix(col, col * vec3(0.35, 0.34, 0.33), suppress * smoothstep(0.45, 1.25, edge) * 0.9);
	col = mix(col, vec3(0.47, 0.0, 0.0), hurt * smoothstep(0.55, 1.4, edge) * 0.85);
	col += (tt_hash12(FRAGCOORD.xy + 0.5) - 0.5) / 255.0;
	COLOR = vec4(col, 1.0);
}
