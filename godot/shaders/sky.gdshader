// Storm sky (structures.js buildSky): a cloud deck lit from below by the
// terminal and the city, darker toward the sea, lightning inside it.
shader_type sky;
#include "res://shaders/noise.gdshaderinc"
global uniform vec2 g_wind;
// (its own clock, not TIME: with TIME the light the sky gives would be worked out again every frame)
global uniform float g_time;
global uniform float g_pre;
global uniform vec4 g_strike; // the lightning: where, and how much now
// The light the yard's own surfaces get from all around (sky.js
// bakeEnvironment): the storm sky plus every mast head, blazing, and the pool
// of light on the ground under each, seen from 3 m over the yard's centre.
// Only the ambient and reflection cubemap gets these; the visible sky does not.
uniform int mast_count = 0;
uniform vec4 mast_pos[12];   // xyz, w unused
uniform vec3 mast_col[12];
uniform float env_gain = 1.0;
uniform float seen = 1.0; // the visible sky's (main.gd: what its environment gives less of, or more)
uniform float deck = 1.0; // the cloud deck's own light
void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec2 p = d.xz / max(d.y + 0.08, 0.02) * 0.6;
	vec2 drift = g_wind * g_time * 0.012;
	float c1 = tt_fbm(p * 0.9 - drift);
	float c2 = tt_fbm(p * 2.6 - drift * 2.2 + 4.0);
	float cloud = smoothstep(0.25, 0.85, c1 * 0.7 + c2 * 0.45);
	float horizon = exp(-up * 2.6);
	float inland = mix(0.3, 1.0, smoothstep(-0.7, 0.5, d.z));
	vec3 glow = vec3(0.9, 0.48, 0.22) * (0.045 + 0.07 * horizon * inland) * (0.35 + cloud * 0.9);
	vec3 base = vec3(0.004, 0.005, 0.008) * (0.4 + cloud);
	float f = max(dot(d, normalize(g_strike.xyz)), 0.0);
	vec3 fl = vec3(0.7, 0.78, 1.0) * g_strike.w * (pow(f, 6.0) * 2.5 + 0.25) * (0.3 + cloud * c2 * 1.6);
	vec3 col = (base + glow) * deck + fl;
	if (d.y < 0.0) col = mix(col, vec3(0.012, 0.009, 0.007), smoothstep(0.0, -0.05, d.y));
	if (AT_CUBEMAP_PASS) {
		vec3 o = vec3(0.0, 3.0, 0.0);
		vec3 add = vec3(0.0);
		if (d.y < 0.0) {
			col = vec3(0.006, 0.005, 0.004);
			vec3 g = o + d * ((-1.3 - o.y) / d.y);
			for (int i = 0; i < mast_count; i++) {
				if (distance(g.xz, mast_pos[i].xz) < 30.0) add += mast_col[i] * 0.05;
			}
		}
		for (int i = 0; i < mast_count; i++) {
			vec3 m = mast_pos[i].xyz - o;
			float dist = length(m);
			// the heads' discs drawn three times wider and nine times dimmer: the
			// same light, on a cubemap too coarse for a 1.4 m sphere 60 m off
			float r = 3.0 * 1.4 / dist;
			if (dot(d, m / dist) > cos(r)) add += mast_col[i] * 25.0 / 9.0;
		}
		col += add;
		col *= env_gain * seen / g_pre; // (drawn at the environment's energy of that moment, and read at the one of each)
	} else {
		col *= seen;
	}
	COLOR = col;
}
