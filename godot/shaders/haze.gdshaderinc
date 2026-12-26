// The air before a thing, written by the thing itself (its FOG). It is summed once, small, for the whole picture
// (haze.gdshader, scripts/air.gd): what lies up to 8, 26, 64 and 140 metres off, four pictures side by side, and
// each pixel reads between the two about its own distance. A sheet over the whole picture did this before, and had
// to read how far each pixel was: a phone's card draws a frame in small tiles, its four samples a pixel never
// leaving the chip, and to read a depth it had to write them all out to memory and fetch them back.
#ifndef TT_HAZE
#define TT_HAZE
global uniform sampler2D g_air : filter_linear, repeat_disable;
global uniform float g_air_on; // (0: a place with none of the sea's air)
global uniform vec4 g_mist;    // the plain haze there, or in the wet ground's mirror: its light, and how thick (1/m)
#define HAZE_W 72.0
#define HAZE_H 40.0
// (mediump, here and in all the materials: a colour, a weight or a lean needs no more than half the figures, and a phone's
// card works those out two at a time. Where a thing is, how far, what is read by it and what is drawn by chance keep all
// of theirs; and so does what a function is given: map/own.gdshaderinc)
// the light that comes from the air as far as d metres that way (rgb), and what of the thing comes through (a)
mediump vec4 tt_air_at(vec2 suv, float d) {
	vec2 p = (0.5 + clamp(suv, 0.0, 1.0) * vec2(HAZE_W - 1.0, HAZE_H - 1.0)) / vec2(HAZE_W * 4.0, HAZE_H);
	float k = d < 8.0 ? d / 8.0 : (d < 26.0 ? 1.0 + (d - 8.0) / 18.0 : (d < 64.0 ? 2.0 + (d - 26.0) / 38.0 : min(3.0 + (d - 64.0) / 76.0, 4.0)));
	float i = min(floor(k), 3.0);
	mediump float w = k - i;
	mediump vec4 a = i < 0.5 ? vec4(0.0, 0.0, 0.0, 1.0) : textureLod(g_air, p + vec2((i - 1.0) * 0.25, 0.0), 0.0);
	return mix(a, textureLod(g_air, p + vec2(i * 0.25, 0.0), 0.0), w);
}
float tt_grain(vec2 f) { return fract(52.9829189 * fract(dot(f, vec2(0.06711056, 0.00583715)))) - 0.5; }
// for a material's FOG: v, the point before the eye; pre, what light is weighed by (g_pre)
mediump vec4 tt_haze(vec2 suv, vec2 frag, vec3 v, uint layers, float pre) {
	if (g_air_on < 0.5 || (layers & 1024u) != 0u) return vec4(g_mist.rgb, 1.0 - exp(-length(v) * g_mist.w));
	mediump vec4 c = tt_air_at(suv, length(v));
	mediump float by = pre;
	mediump float grain = tt_grain(frag) * 0.002;
	mediump float a = max(1.0 - c.a, 1e-4);
	return vec4(max(c.rgb * by + grain, vec3(0.0)) / a, a);
}
#define HAZE FOG = tt_haze(SCREEN_UV, FRAGCOORD.xy, VERTEX, CAMERA_VISIBLE_LAYERS, g_pre);
#endif
