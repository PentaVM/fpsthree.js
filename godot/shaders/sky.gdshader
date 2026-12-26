// Storm sky (structures.js buildSky): a cloud deck lit from below by the
// terminal and the city, darker toward the sea, lightning inside it.
shader_type sky;
#include "res://shaders/noise.gdshaderinc"
global uniform vec2 g_wind;
// (its own clock, not TIME: with TIME the light the sky gives would be worked out again every frame)
global uniform float g_time;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
uniform float airy = 0.0; // the air of the yard before it (not in the wet ground's mirror)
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
uniform float gaps = 0.0; // how much of the deck is open, on a dry night
uniform int kind = 0; // by day: 1 the storm's deck, 2 a clear sky (weather.gd; not a global: the engine must see it change)
global uniform vec4 g_day;
global uniform vec4 g_sun; // the way to the sun, and how much of it gets through

// A blue sky with a sea wind's clouds in it, or the storm's deck with the day over it.
// As it is, 1 about the light of a clear sky's middle.
vec3 daylight(vec3 d, bool all) {
	float up = max(d.y, 0.0);
	vec2 drift = g_wind * g_time * 0.004;
	if (kind == 1) {
		vec2 p = d.xz / (up + 0.13) * 0.5;
		mediump float c1 = tt_fbm(p * 0.8 - drift * 2.5);
		mediump float c2 = tt_fbm(p * 2.3 - drift * 5.0 + 4.0);
		mediump float c = c1 * 0.65 + c2 * 0.45;
		mediump vec3 col = mix(vec3(0.40, 0.45, 0.50), vec3(1.0, 1.04, 1.06), smoothstep(0.32, 0.8, c));
		// (brighter overhead than at its edges, but for a pale line under the deck out at sea)
		col *= 0.5 + 0.62 * up;
		col = mix(col, vec3(0.60, 0.65, 0.68), exp(-up * 9.0) * 0.8);
		float f = max(dot(d, normalize(g_strike.xyz)), 0.0);
		return col + vec3(0.7, 0.78, 1.0) * g_strike.w * (pow(f, 6.0) * 2.5 + 0.25) * (0.3 + c * c2 * 1.6) * 6.0;
	}
	vec3 s = g_sun.xyz;
	float mu = max(dot(d, s), 0.0);
	float h = exp(-up * 5.0);
	mediump vec3 col = mix(vec3(0.17, 0.36, 0.78), vec3(0.92, 1.05, 1.16), h * 0.85 + 0.06);
	col += vec3(1.0, 0.86, 0.62) * (pow(mu, 6.0) * 0.28 + pow(mu, 90.0) * 0.7 + (all ? 0.0 : pow(mu, 1400.0) * 5.0));
	vec2 p = d.xz / (up + 0.1) * 0.42;
	mediump float veil = tt_fbm(p * vec2(0.9, 2.6) + 7.0 - drift) * smoothstep(0.02, 0.25, up);
	col = mix(col, vec3(1.25, 1.27, 1.3), smoothstep(0.5, 0.95, veil) * 0.45);
	mediump float big = tt_fbm(p * 0.75 - drift);
	mediump float fine = tt_fbm(p * 3.1 - drift * 1.6 + 2.0);
	mediump float dens = big * 0.78 + fine * 0.3;
	mediump float body = smoothstep(0.55, 0.70, dens);
	if (body > 0.0) {
		vec2 to = normalize(s.xz - d.xz * 0.2) * 0.07;
		mediump float past = tt_fbm(p * 0.75 - drift + to) * 0.78 + tt_fbm(p * 3.1 - drift * 1.6 + 2.0 + to * 3.0) * 0.3;
		mediump float lit = clamp(0.62 + (dens - past) * 4.5 - (dens - 0.62) * 1.1, 0.0, 1.0);
		mediump vec3 c = mix(vec3(0.62, 0.70, 0.84), vec3(1.95, 1.86, 1.7), lit) * (1.0 + pow(mu, 5.0) * 0.5);
		col = mix(col, mix(c, vec3(0.95, 1.05, 1.14), h * 0.75), body * smoothstep(0.0, 0.09, up));
	}
	if (!all) col += vec3(1.0, 0.93, 0.8) * smoothstep(0.99986, 0.99994, mu) * 60.0;
	return col;
}
const float SKY = 0.1; // the light of it, in the yard's units (weather.gd)
void sky() {
	vec3 d = EYEDIR;
	if (kind > 0) {
		vec3 day = daylight(d, AT_CUBEMAP_PASS) * SKY;
		// (below: the ground, and what of the day it gives back)
		vec3 low = AT_CUBEMAP_PASS ? vec3(0.26, 0.25, 0.23) * (kind == 2 ? 1.5 : 0.75) * SKY : g_day.rgb;
		if (d.y < 0.0) day = mix(day, low, smoothstep(0.0, AT_CUBEMAP_PASS ? -0.15 : -0.02, d.y));
		COLOR = day * seen / (AT_CUBEMAP_PASS ? g_pre : 1.0);
	} else {
	float up = max(d.y, 0.0);
	vec2 p = d.xz / max(d.y + 0.08, 0.02) * 0.6;
	vec2 drift = g_wind * g_time * 0.012;
	mediump float c1 = tt_fbm(p * 0.9 - drift);
	mediump float c2 = tt_fbm(p * 2.6 - drift * 2.2 + 4.0);
	mediump float cloud = smoothstep(0.25, 0.85, c1 * 0.7 + c2 * 0.45);
	float horizon = exp(-up * 2.6);
	float inland = mix(0.3, 1.0, smoothstep(-0.7, 0.5, d.z));
	vec3 glow = vec3(0.9, 0.48, 0.22) * (0.045 + 0.07 * horizon * inland) * (0.35 + cloud * 0.9);
	vec3 base = vec3(0.004, 0.005, 0.008) * (0.4 + cloud);
	float f = max(dot(d, normalize(g_strike.xyz)), 0.0);
	vec3 fl = vec3(0.7, 0.78, 1.0) * g_strike.w * (pow(f, 6.0) * 2.5 + 0.25) * (0.3 + cloud * c2 * 1.6);
	vec3 col = (base + glow) * deck + fl;
	if (gaps > 0.0) { // the storm gone by: the deck in pieces, and the stars between them
		float hole = gaps * (1.0 - smoothstep(0.44, 0.7, c1 * 0.7 + c2 * 0.45)) * smoothstep(0.02, 0.3, up);
		vec3 night = vec3(0.012, 0.018, 0.034) * (0.6 + 0.8 * exp(-up * 3.0)) * deck;
		if (!AT_CUBEMAP_PASS) {
			vec3 a = abs(d);
			vec2 q = (a.y > max(a.x, a.z) ? d.xz / d.y : (a.x > a.z ? d.yz / d.x : d.xy / d.z)) * 90.0;
			vec2 c = floor(q);
			vec2 h = tt_hash22(c + 11.0);
			float r = length(fract(q) - 0.2 - 0.6 * h);
			float m = tt_hash12(c + 3.7);
			night += mix(vec3(1.0, 0.8, 0.62), vec3(0.7, 0.82, 1.0), h.x) * smoothstep(0.8, 1.0, m) * pow(m, 12.0) * smoothstep(0.1, 0.0, r) * 1.6 * deck;
		}
		col = mix(col, night, hole);
	}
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
	if (!AT_CUBEMAP_PASS && airy > 0.5 && g_air_on > 0.5) { // (the sky is drawn at the light's weight already)
		vec4 c = tt_air_at(SCREEN_UV, 1e4);
		COLOR = COLOR * c.a + c.rgb;
	}
}
