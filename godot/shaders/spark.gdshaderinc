// The light of what flares and goes (shots, blasts: scripts/spark.gd), summed by the thing it falls on and not by the
// engine: a lamp of the engine's own, come and gone in a frame or two, had the whole place drawn again for its shadow
// and asked of every material about it for a program made for one lamp more, a stop at the first shot in each place.
// Nothing burning, it is one question.
#ifndef TT_SPARK
#define TT_SPARK
global uniform float g_sparks; // how many burn now, the nearest first
global uniform vec4 g_spark0;  // where; w: one over its reach
global uniform vec4 g_spark1;
global uniform vec4 g_spark2;
global uniform vec4 g_tint0;   // its light; w: how much of it what the eye holds gets (its own gun: a sheen, not a coat of gold);
// below nothing, it is what a wall gives back (the torch's), spread as from a wall
global uniform vec4 g_tint1;
global uniform vec4 g_tint2;
global uniform vec4 g_wall0;   // nothing past this plane (what stands between it and the eye)
global uniform vec4 g_wall1;
global uniform vec4 g_wall2;

vec3 tt_spark(vec4 at, vec4 hue, vec4 cut_at, vec3 p, vec3 n, vec3 v, vec3 own, vec3 f0, float a, float far) {
	vec3 l = at.xyz - p;
	float d = length(l), k = d * at.w;
	l /= max(d, 1e-3);
	float nl = dot(n, l);
	float front = cut_at.w - dot(p, cut_at.xyz);
	if (k >= 1.0 || nl <= 0.0 || front < 0.0) return vec3(0.0);
	k *= k;
	k = 1.0 - k * k;
	float fall = k * k * pow(max(d, 0.05), -1.6) * (hue.w < 0.0 ? min(front / max(d, 1e-3), 1.0) : mix(hue.w, 1.0, far));
	vec3 h = normalize(l + v);
	float nh = clamp(dot(n, h), 0.0, 1.0), nv = max(dot(n, v), 1e-3), x = 1.0 - clamp(dot(l, h), 0.0, 1.0), x2 = x * x;
	float q = a / (1.0 - nh * nh + nh * nh * a * a);
	float shine = min(q * q * 0.31831, 60.0) * 0.5 / mix(2.0 * nl * nv, nl + nv, a);
	shine *= mix(smoothstep(0.0, 0.4, nl), 1.0, clamp(d - 1.5, 0.0, 1.0)); // (whoever fires stands in his own way: no rim round his back)
	if (hue.w < 0.0) shine *= 0.25;
	return hue.rgb * (fall * nl) * (own + (f0 + (1.0 - f0) * (x2 * x2 * x)) * shine);
}
vec3 tt_sparks(vec3 p, vec3 n, vec3 v, float off, vec3 albedo, float metal, float rough) {
	float far = smoothstep(0.9, 1.3, off);
	vec3 own = albedo * ((1.0 - metal) * 0.31831), f0 = mix(vec3(0.04), albedo, metal);
	float a = max(rough * rough, 0.01);
	vec3 s = vec3(0.0);
	int many = int(g_sparks + 0.5);
	for (int i = 0; i < many; i++) // (gone round, not written out thrice: every thing in the place carries this)
		s += tt_spark(i == 0 ? g_spark0 : (i == 1 ? g_spark1 : g_spark2), i == 0 ? g_tint0 : (i == 1 ? g_tint1 : g_tint2), i == 0 ? g_wall0 : (i == 1 ? g_wall1 : g_wall2), p, n, v, own, f0, a, far);
	return s;
}
// (last but the air, in a fragment: what it is made of has been said)
#define SPARKS if (g_sparks > 0.5) EMISSION += tt_sparks((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(INV_VIEW_MATRIX) * NORMAL, mat3(INV_VIEW_MATRIX) * VIEW, length(VERTEX), ALBEDO, METALLIC, ROUGHNESS) * g_pre;
#endif
