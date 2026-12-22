// Smoke lit from six sides (textures/smoke_*.png, baked by tools/bake-smoke.py):
// each lamp shades a puff by where it stands round it, so the floods glow
// through it from behind and the flash of a shot lights its near face.
// One multimesh holds every puff: its place, size, turn and age come packed
// in the instance's transform (fx.gd).
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;
uniform sampler2D ta : filter_linear_mipmap, repeat_disable;
uniform sampler2D tb : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float density = 1.0;
global uniform float g_pre;
varying flat vec4 cust; // frame 0..1, alpha, heat, seed
varying flat vec2 cs;
varying flat vec3 tint;
varying float half_size;
void vertex() {
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float s = MODEL_MATRIX[0].x, r = MODEL_MATRIX[0].y;
	cs = vec2(cos(r), sin(r));
	vec2 q = VERTEX.xy;
	q = vec2(q.x * cs.x - q.y * cs.y, q.x * cs.y + q.y * cs.x) * s;
	VERTEX = c + vec3(q, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	cust = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
	half_size = s * 0.5;
}
vec4 frame(sampler2D t, vec2 uv, float f, vec2 dx, vec2 dy) {
	vec2 c = vec2(mod(f, 8.0), floor(f / 8.0));
	return textureGrad(t, (c + clamp(uv, 0.01, 0.99)) / 8.0, dx / 8.0, dy / 8.0);
}
varying vec3 lp; // right, top, back
varying vec3 ln; // left, bottom, front
void fragment() {
	float f = clamp(cust.x, 0.0, 1.0) * 62.99;
	float i = floor(f), k = fract(f);
	vec2 uv = UV;
	if (cust.w > 0.5) uv.x = 1.0 - uv.x;
	vec2 dx = dFdx(UV), dy = dFdy(UV);
	vec4 a = mix(frame(ta, uv, i, dx, dy), frame(ta, uv, i + 1.0, dx, dy), k);
	vec4 b = mix(frame(tb, uv, i, dx, dy), frame(tb, uv, i + 1.0, dx, dy), k);
	if (cust.w > 0.5) { float t = a.r; a.r = b.r; b.r = t; }
	lp = a.rgb;
	ln = b.rgb;
	// soft where it meets the ground, the walls and the lens
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 w = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene = -w.z / w.w;
	float mine = -VERTEX.z;
	float soft = clamp((scene - mine) / max(half_size * 0.55, 0.02), 0.0, 1.0) * clamp((mine - 0.12) / max(min(half_size * 0.6, 0.8), 0.05), 0.0, 1.0);
	// (the picture's heart is full: capped, or the faintest breath would be a solid lump there)
	ALPHA = clamp(1.0 - pow(1.0 - min(a.a, 0.97), density * cust.y), 0.0, 1.0) * soft;
	if (ALPHA < 0.003) discard;
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// burning: orange where it is hottest, dying to nothing
	float h = b.a * cust.z;
	EMISSION = vec3(h, h * h * 0.16 + h * 0.22, h * h * 0.018 + h * 0.03) * g_pre;
}
void light() {
	// the lamp's way in the picture's own turn
	vec3 l = LIGHT;
	l.xy = vec2(l.x * cs.x + l.y * cs.y, -l.x * cs.y + l.y * cs.x);
	if (cust.w > 0.5) l.x = l.x;
	vec3 w = l * l;
	float lit = (l.x > 0.0 ? lp.x : ln.x) * w.x + (l.y > 0.0 ? lp.y : ln.y) * w.y + (l.z > 0.0 ? ln.z : lp.z * 1.5) * w.z;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit * 0.32;
}
