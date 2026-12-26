// Smoke lit from six sides (textures/smoke_*.png, baked by tools/bake-smoke.py):
// each lamp shades a puff by where it stands round it, so the floods glow
// through it from behind and the flash of a shot lights its near face.
// One multimesh holds every puff: its place, size, turn and age come packed
// in the instance's transform (fx.gd).
// What the ten floods throw on it is summed at a puff's four corners, for each of its six sides,
// and not at each of its pixels (six.gdshaderinc): a burst's smoke lies in twenty sheets right
// before the eye. The engine's own lights are left with the flashes, the sun and the lightning.
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;
#include "res://shaders/skylight.gdshaderinc"
uniform sampler2D ta : filter_linear_mipmap, repeat_disable;
uniform sampler2D tb : filter_linear_mipmap, repeat_disable;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
#endif
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform float density = 1.0;
#include "res://shaders/six.gdshaderinc"
// (few things go from its corners to its pixels, or a phone's card refuses it: tools/limits.py)
varying flat vec4 cust; // frame 0..1, alpha, heat, seed
varying vec4 s1; // the light of its six sides, and in the two numbers left over its turn and the floor's height
varying vec4 s2;
varying vec4 s3;
varying vec4 s4;
varying vec4 s5;
varying flat vec4 by; // the two walls it lies against (fx.gd _by): the way each faces, how far along that it stands
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 c = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float s = MODEL_MATRIX[0].x, r = MODEL_MATRIX[0].y;
	vec2 cs = vec2(cos(r), sin(r));
	vec2 q = VERTEX.xy;
	q = vec2(q.x * cs.x - q.y * cs.y, q.x * cs.y + q.y * cs.x) * s;
	VERTEX = c + vec3(q, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	cust = INSTANCE_CUSTOM;
	UV2 = vec2( // half its size, the level of its picture
		s * 0.5, log2(max(1.0, float(textureSize(ta, 0).x) / 8.0 * -c.z * 2.0 / max(s * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y, 1e-3))));
	mat3 mine = mat3(vec3(cs.x, -cs.y, 0.0), vec3(cs.y, cs.x, 0.0), vec3(0.0, 0.0, 1.0)); // (into the picture's own turn)
	vec3 xp, xn, yp, yn, zp, zn;
	six(at, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, mine * mat3(VIEW_MATRIX), 0.0, xp, xn, yp, yn, zp, zn);
	s1 = vec4(xp, zn.r);
	s2 = vec4(xn, zn.g);
	s3 = vec4(yp, zn.b);
	s4 = vec4(yn, r);
	s5 = vec4(zp, MODEL_MATRIX[0].z);
	by = vec4(MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].x);
}
// how much farther than x (its depth 1) the wall behind it is seen, from an eye e metres before that wall and x d metres
float past(float e, float d) { return e <= 0.0 ? 1e3 : e / max(e - d, 1e-4) - 1.0; }
mediump vec4 frame(sampler2D t, vec2 uv, float f, float lod) {
	return textureLod(t, (vec2(mod(f, 8.0), floor(f / 8.0)) + clamp(uv, 0.01, 0.99)) / 8.0, lod);
}
varying vec3 lp; // right, top, back
varying vec3 ln; // left, bottom, front
void fragment() {
	float f = clamp(cust.x, 0.0, 1.0) * 62.99;
	float i = floor(f), k = fract(f);
	vec2 uv = UV;
	if (cust.w > 0.5) uv.x = 1.0 - uv.x;
	mediump vec4 a = mix(frame(ta, uv, i, UV2.y), frame(ta, uv, i + 1.0, UV2.y), k);
	// (the picture's heart is full: capped, or the faintest breath would be a solid lump there)
	mediump float alpha = clamp(1.0 - pow(1.0 - min(a.a, 0.97), density * cust.y), 0.0, 1.0);
	if (alpha < 0.003) discard;
	// soft where it meets the ground, the walls and the lens
	float mine = -VERTEX.z;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 w = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float more = -w.z / w.w - mine;
#else
	vec3 x = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, eye = CAMERA_POSITION_WORLD;
	vec2 wa = vec2(cos(by.x), sin(by.x)), wb = vec2(cos(by.z), sin(by.z));
	float more = past(eye.y - s5.w, x.y - s5.w);
	more = min(more, past(dot(eye.xz, wa) - by.y, dot(x.xz, wa) - by.y));
	more = min(more, past(dot(eye.xz, wb) - by.w, dot(x.xz, wb) - by.w)) * mine;
#endif
	alpha *= clamp(more / max(UV2.x * 0.55, 0.02), 0.0, 1.0) * clamp((mine - 0.12) / max(min(UV2.x * 0.6, 0.8), 0.05), 0.0, 1.0);
	if (alpha < 0.003) discard;
	ALPHA = alpha;
	mediump vec4 b = mix(frame(tb, uv, i, UV2.y), frame(tb, uv, i + 1.0, UV2.y), k);
	if (cust.w > 0.5) { float t = a.r; a.r = b.r; b.r = t; }
	lp = a.rgb;
	ln = b.rgb;
	mediump vec3 tint = COLOR.rgb;
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// burning: orange where it is hottest, dying to nothing
	mediump float h = b.a * cust.z;
	vec3 e = vec3(h, h * h * 0.16 + h * 0.22, h * h * 0.018 + h * 0.03);
	// (no brighter than the picture goes, its own colour kept, and white where it is far past that:
	// cut short one channel at a time it had a green rim)
	float much = h * g_pre / (1.5 * g_full);
	e = min(e, h * vec3(1.0, 0.74, 0.5)) / max(1.0, much);
	e = mix(e, vec3(e.r), smoothstep(4.0, 40.0, much));
	e += tint * 0.32 * (s1.rgb * lp.x + s2.rgb * ln.x + s3.rgb * lp.y + s4.rgb * ln.y + s5.rgb * ln.z + vec3(s1.w, s2.w, s3.w) * lp.z * 1.5);
	EMISSION = min(e * g_pre, vec3(40.0 * g_full)); // (far over white; Forward+ gives back black for more)
	SKYLIGHT_DULL
}
void light() {
	// the lamp's way in the picture's own turn
	vec3 l = LIGHT;
	vec2 cs = vec2(cos(s4.w), sin(s4.w));
	l.xy = vec2(l.x * cs.x + l.y * cs.y, -l.x * cs.y + l.y * cs.x);
	vec3 w = l * l;
	float lit = (l.x > 0.0 ? lp.x : ln.x) * w.x + (l.y > 0.0 ? lp.y : ln.y) * w.y + (l.z > 0.0 ? ln.z : lp.z * 1.5) * w.z;
	// (no nearer than a metre: the gas a shot leaves lies right on its flash, and would burn white;
	// nor past white, with its own colour kept: red cut short and green not, it came out greenish)
	vec3 got = LIGHT_COLOR * min(ATTENUATION, 1.0) * lit * 0.32;
	float most = max(got.r, max(got.g, got.b)), much = most / (1.6 * g_full), blast = smoothstep(6.0, 40.0, much);
	DIFFUSE_LIGHT += mix(got, most * vec3(1.0, 0.86, 0.68), blast) / max(1.0, much) * (1.0 + 3.0 * blast); // (a blast does burn white)
}
