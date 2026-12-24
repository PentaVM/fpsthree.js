shader_type spatial;
// The yard's still pieces in the wet ground's mirror (tools/bake_mirror.gd, scripts/mirror.gd): their
// paint and its long streaks, and all the floods in one sum, with the very maps their shadows are made
// of. No more is left of them once the wet ground has smeared them. What else shines (a shot, a torch,
// the lightning, the sky) the engine lights them by.
render_mode ambient_light_disabled, cull_back;
#include "res://shaders/skylight.gdshaderinc"
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
vec3 phase(vec3 got, float c) { return got * max(c, 0.0) * 0.3183; }
#include "res://shaders/drops.gdshaderinc"
uniform bool boxes = false;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
global uniform float g_wet;
varying vec3 v_p;
varying vec3 v_n;
varying vec3 v_col;
varying vec2 v_mr;
varying vec2 v_at;
varying flat vec4 v_own;
void vertex() {
	v_p = VERTEX;
	v_n = NORMAL;
	v_col = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	v_mr = UV;
	v_at = UV2;
	v_own = CUSTOM0;
}
void fragment() {
	vec3 col = v_col;
	float r = v_mr.y;
	if (boxes) { // (container_body.gdshaderinc, what of it is seen from afar)
		vec2 fp = v_at + v_own.x * 37.0;
		float v = v_at.y;
		float fade = tt_fbm3(fp * vec2(0.18, 0.5));
		col *= mix(0.82, 1.12, fade);
		float streak = smoothstep(0.55, 0.85, tt_fbm(vec2(v_at.x * 2.4, v * 0.22) + v_own.x * 9.0)) * (smoothstep(2.4, 0.2, 2.6 - v) * 0.8 + 0.2);
		float rust = max(streak * 0.75, smoothstep(0.55, 0.0, v) * 0.4) * mix(0.35, 1.0, v_own.z);
		col = mix(col, vec3(0.2, 0.076, 0.028), rust);
		col *= 1.0 - (0.07 + smoothstep(1.2, 0.0, v) * 0.25) * 0.55;
		col *= mix(0.5, 1.0, smoothstep(0.0, 0.22, min(min(v, 2.896 - v), abs(v_own.w) - abs(v_at.x)))) ;
		vec2 luv = vec2((v_at.x + 4.3) / 8.6, (v - 0.78) / 1.22);
		if (v_own.y >= 0.0 && luv.x > 0.0 && luv.x < 1.0 && luv.y > 0.0 && luv.y < 1.0) {
			vec4 a = textureLod(atlas, vec2(luv.x, (v_own.y * 120.0 + (1.0 - luv.y) * 120.0) / 1280.0), 1.0);
			col = mix(col, a.rgb * 0.85, a.a * 0.75);
		}
		col *= mix(1.0, 0.78, g_wet);
		r = mix(r, 0.2, g_wet);
	} else {
		col *= 0.9 * mix(1.0, 0.8, g_wet);
		r = mix(r, r * 0.55, g_wet);
	}
	vec3 n = normalize(v_n);
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = v_mr.x;
	EMISSION = col * (1.0 - 0.9 * v_mr.x) * lamps(v_p, n) * g_pre;
	AO = tt_open(v_p, n);
	// (the sky over the mirror is one of its own, the same all round, and by day five times the yard's: that is the shine
	// of the wet ground under the clouds)
	vec3 all = mix(vec3(0.0036, 0.003, 0.0018), vec3(0.221, 0.244, 0.263), g_day.w) + g_skylight.rgb * 0.5;
	EMISSION += tt_lit(all * AO, all, clamp(dot(NORMAL, VIEW), 0.0, 1.0), ALBEDO, METALLIC, ROUGHNESS, SPECULAR) * g_skylight.w;
}
