// The light of a migrated map worked out by its own materials where the lighter renderer draws (a phone). The engine's
// way asks of every point all that any material might want of any lamp there may be: some nine hundred steps and
// twenty-three looks into pictures for a torch and the room's own reflection, on walls, ground and leaves alike. What
// can fall on these is known: what was baked, the torch, a blast, the work lamps of what is for sale, what flares, and
// the room given back by what shines. The same sums (Lambert, GGX, the engine's falls and its own shadows' picture),
// some three hundred and fifty steps, and none of what is not there. Who tells it: scripts/own_light.gd.
#ifndef TT_OWN
#define TT_OWN
global uniform vec4 g_lamp_at;  // the torch: where; one over its reach (0: it is out)
global uniform vec4 g_lamp_hue; // its light; how it falls with distance
global uniform vec4 g_lamp_way; // where it looks; the cosine of its edge
global uniform vec4 g_lamp_is;  // how its edge falls, its shadow off the thing (along its face, toward it), whether it throws any
global uniform mat4 g_lamp_in;  // from the world into the shadows' picture
global uniform sampler2D g_lens : source_color, filter_linear, repeat_disable; // the pattern of its glass
global uniform sampler2D g_shade : filter_nearest, repeat_disable; // the engine's own picture of the shadows
global uniform float g_lamp_held; // whether it falls on what he holds as well (not where he wears it, right over that)
global uniform vec4 g_boom_at;  // a blast: the same
global uniform vec4 g_boom_hue;
global uniform vec4 g_boom_is;  // its shadow off the thing: along its face, toward it; whether it throws any
global uniform float g_bulbs;   // the lamps over what is for sale: how many
global uniform sampler2D g_bulb : filter_nearest, repeat_disable; // and each of them, a line: where, its light, where it looks
// the rooms as what shines sees them (tools/rooms.gd): which are about a place, their boxes, and all round each
global uniform sampler3D g_room_of : filter_nearest, repeat_disable;
global uniform sampler2D g_room : filter_nearest, repeat_disable;
global uniform sampler2DArray g_room_seen : filter_linear_mipmap, repeat_disable;
global uniform vec4 g_room_lo; // where the first is told of; how many metres each place is
global uniform vec4 g_room_n;  // how many there are each way (0: no rooms); the copy for what is all rough
global uniform vec4 g_room_edge; // the rim round each picture, and what is left within it

const float O_SHADES = 4096.0; // (scripts/eye.gd one_lamp)

// how much of a light comes by: the sixteen points of the shadows' picture about p, those between which it lies by halves
mediump float o_by(vec3 p) {
	vec2 t = p.xy * O_SHADES - 0.5, i = floor(t), f = t - i;
	mediump vec4 a = step(textureGather(g_shade, i / O_SHADES, 0), vec4(p.z));
	mediump vec4 b = step(textureGather(g_shade, (i + vec2(2.0, 0.0)) / O_SHADES, 0), vec4(p.z));
	mediump vec4 c = step(textureGather(g_shade, (i + vec2(0.0, 2.0)) / O_SHADES, 0), vec4(p.z));
	mediump vec4 d = step(textureGather(g_shade, (i + vec2(2.0, 2.0)) / O_SHADES, 0), vec4(p.z));
	// (in each: below left, below right, above right, above left)
	mediump vec2 g = f;
	mediump vec2 x = vec2(1.0 - g.x, 1.0), z = vec2(1.0, g.x);
	mediump float s = (dot(a.wz, x) + dot(b.wz, z)) * (1.0 - g.y) + dot(a.xy, x) + dot(b.xy, z) + dot(c.wz, x) + dot(d.wz, z) + (dot(c.xy, x) + dot(d.xy, z)) * g.y;
	return s / 9.0;
}
// (half the figures are enough for what is only colour. Not in what a function is given, though: the engine's own
// lightening of its programs, that a phone's driver cannot do without, stops at those)
mediump float o_five(float x) {
	mediump float y = x * x;
	return y * y * x;
}
// what comes to the eye of a light that falls on it from l
mediump vec3 o_off(vec3 n, vec3 l, vec3 v, float nv, vec3 own, vec3 f0, float f90, float rough, vec3 through, float gloss) {
	vec3 h = normalize(v + l);
	mediump float nl = max(dot(n, l), 0.0), lh = clamp(dot(l, h), 0.0, 1.0);
	mediump float d = 0.31831 * nl;
#ifdef BURLEY
	mediump float to = 2.0 * lh * lh * rough - 0.5;
	d *= (1.0 + to * o_five(1.0 - nv)) * (1.0 + to * o_five(1.0 - min(nl, 1.0)));
#endif
#ifdef CLOTH
	mediump vec3 o = own * (d + (0.31831 - d) * through);
#else
	mediump vec3 o = own * d;
#endif
	float nh = clamp(dot(n, h), 0.0, 1.0), a = rough * rough, q = nh * a;
	q = a / (1.0 - nh * nh + q * q);
	mediump float s = min(q * q * 0.31831, 60000.0);
	s *= 0.5 / mix(2.0 * nl * nv, nl + nv, a);
	return o + (f0 + (f90 - f0) * o_five(1.0 - lh)) * (s * nl * gloss);
}
// how much of its light is left at d metres
float o_fall(float d, float over, float decay) {
	float k = d * over;
	k *= k;
	k = max(1.0 - k * k, 0.0);
	return k * k * pow(max(d, 0.0001), -decay);
}
// the room about it, as it gives that back
vec3 o_rooms(vec3 p, vec3 n, vec3 v, float rough) {
	vec3 g = (p - g_room_lo.xyz) / g_room_lo.w;
	if (any(lessThan(g, vec3(0.0))) || any(greaterThanEqual(g, g_room_n.xyz))) return vec3(0.0);
	vec3 who = texelFetch(g_room_of, ivec3(g), 0).rgb;
	if (who.r == 0.0) return vec3(0.0);
	vec3 r = reflect(-v, n);
	float r2 = rough * rough;
	r = mix(r, n, r2 * r2);
	vec3 way = normalize(r);
	float lod = max(sqrt(rough) * g_room_n.w - 1.0, 0.0); // (the widest copy, that no surface here is smooth enough for, is not kept)
	vec4 got = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		int w = int(who.r * 255.0 + 0.5) - 1;
		who = who.gbr;
		if (w < 0 || got.a >= 1.0) break;
		vec3 mid = texelFetch(g_room, ivec2(0, w), 0).xyz, ext = texelFetch(g_room, ivec2(1, w), 0).xyz;
		vec3 o = p - mid;
		if (any(greaterThan(abs(o), ext))) continue;
		vec3 from = clamp(ext - abs(o), 0.0, 1.0); // (it passes to the next one over its last metre)
		float k = from.x * from.y * from.z;
		k = max(k * k - got.a, 0.0);
		vec3 far = max((ext - o) / way, (-ext - o) / way);
		vec3 q = o + way * min(min(far.x, far.y), far.z) - texelFetch(g_room, ivec2(2, w), 0).xyz;
		q /= abs(q.x) + abs(q.y) + abs(q.z);
		if (q.z < 0.0) q.xy = (1.0 - abs(q.yx)) * vec2(q.x >= 0.0 ? 1.0 : -1.0, q.y >= 0.0 ? 1.0 : -1.0);
		vec2 uv = (q.xy * 0.5 + 0.5) * g_room_edge.y + g_room_edge.x;
		got += vec4(textureLod(g_room_seen, vec3(uv, float(w)), lod).rgb * k, k);
	}
	return got.rgb;
}
// (relief finer than a point of the screen is roughness there: as the engine has it)
float o_dull(vec3 n, float rough) {
	vec3 nx = dFdx(n), ny = dFdy(n);
	return sqrt(min(1.0, rough * rough + min(0.5 * (dot(nx, nx) + dot(ny, ny)), 0.18)));
}
// The lamps that move or flare: the torch (the first), a blast (the second), those over what is for sale. One sum for all,
// gone round once for each that burns: written out for each apart, it asked for so much room at once that the card
// worked at a third of the points it can have in hand.
vec3 o_lamps(vec3 p, vec3 n, vec3 v, float nv, vec3 own, vec3 f0, float f90, float rough, vec3 through, bool torch) {
	vec3 o = vec3(0.0);
	int first = g_lamp_at.w > 0.0 && torch ? 0 : (g_boom_at.w > 0.0 ? 1 : 2), last = g_bulbs > 0.0 ? 2 + int(g_bulbs) : (g_boom_at.w > 0.0 ? 2 : 1);
	for (int i = first; i < last; i++) {
		vec4 at = g_lamp_at, hue = g_lamp_hue, way = g_lamp_way;
		float sharp = g_lamp_is.x;
		if (i == 1) {
			at = g_boom_at;
			hue = g_boom_hue;
			way = vec4(0.0, 0.0, 0.0, -1.0);
		} else if (i > 1) {
			at = texelFetch(g_bulb, ivec2(0, i - 2), 0);
			hue = texelFetch(g_bulb, ivec2(1, i - 2), 0);
			way = texelFetch(g_bulb, ivec2(2, i - 2), 0);
			sharp = 1.0 / 0.7;
		}
		vec3 l = at.xyz - p;
		float d = length(l);
		l /= d;
		float c = -dot(l, way.xyz), nl = dot(n, l);
#ifdef CLOTH
		if (at.w <= 0.0 || d * at.w >= 1.0 || c <= way.w) continue;
#else
		if (at.w <= 0.0 || d * at.w >= 1.0 || c <= way.w || nl <= 0.0) continue;
#endif
		vec3 k = hue.rgb * o_fall(d, at.w, hue.w);
		if (i != 1) k *= 1.0 - pow(max((1.0 - c) / (1.0 - way.w), 0.0001), sharp);
		vec3 q = vec3(0.0);
		bool casts = false;
		if (i == 0) {
			vec4 to = g_lamp_in * vec4(p + n * (d * g_lamp_is.y * (1.0 - abs(nl))), 1.0);
			to.xyz /= to.w;
			k *= textureLod(g_lens, to.xy * 2.0, 0.0).rgb;
			q = vec3(to.xy, to.z + g_lamp_is.z / to.w);
			casts = g_lamp_is.w > 0.0;
		} else if (i == 1 && g_boom_is.z > 0.0) { // (all round it in two halves, side by side in the second quarter of the picture: scripts/own_light.gd BOOM)
			q = normalize(-l + n * (g_boom_is.x * (1.0 - abs(nl))));
			vec2 u = q.xy / (1.0 + abs(q.z)) * 0.5 + 0.5;
			q = vec3(clamp(u * 510.0 + 1.0, 2.0, 510.0) / O_SHADES + vec2(q.z >= 0.0 ? 0.625 : 0.5, 0.0), 1.0 - (d - g_boom_is.y) * g_boom_at.w);
			casts = true;
		}
		if (casts) k *= o_by(q);
		o += k * o_off(n, l, v, nv, own, f0, f90, rough, through, i > 1 ? 1.2 : 1.0);
	}
	return o;
}
// All of it: p where, n the way it faces with its relief (both in the world), v to the eye; ao how much of what was baked
// gets into its folds; lit what was baked; more what it sends out itself; through how much of a light behind it comes by
vec3 own_light(vec3 p, vec3 n, vec3 v, float off, vec3 albedo, float metal, float rough, float gloss, float ao, vec3 lit, vec3 more, vec3 through) {
	rough = o_dull(n, rough);
	vec3 own = albedo * (1.0 - metal);
	vec3 f0 = mix(vec3(0.16 * gloss * gloss), albedo, metal);
	float nv = max(dot(n, v), 0.0001);
	vec3 o = more + lit * ao * own;
	if (g_room_n.x > 0.0) {
		vec4 r = rough * vec4(-1.0, -0.0275, -0.572, 0.022) + vec4(1.0, 0.0425, 1.04, -0.04);
		float a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
		o += o_rooms(p, n, v, rough) * (f0 * (r.z - 1.04 * a) + (r.w + 1.04 * a) * clamp(50.0 * f0.g, metal, 1.0));
	}
	float f90 = clamp(dot(f0, vec3(16.5)), metal, 1.0);
	o += o_lamps(p, n, v, nv, own, f0, f90, rough, through, true);
	if (g_sparks > 0.5) o += tt_sparks(p, n, v, off, albedo, metal, rough) * g_pre;
	return o;
}
#endif
