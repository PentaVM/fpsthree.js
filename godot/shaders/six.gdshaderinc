// The floods' light on a small thing, from each of six sides (x, -x, y, -y, z, -z in its own space:
// world_to), with their shadows: reckoned at its corners, so its pixels only weigh six colours. What
// hangs or lies in the yard by the hundred, one over another, costs next to nothing that way.
// The thing itself goes in the layer no flood lights (Floods.PLAIN) and is fed by Lit.
#ifndef OWN_PHASE
vec3 phase(vec3 got, float c) { return got; }
#endif
#include "res://shaders/drops.gdshaderinc"
#define SIX(at, corner, world_to, pull) { vec3 c0, c1, c2, c3, c4, c5; six(at, corner, world_to, pull, c0, c1, c2, c3, c4, c5); s_xp = c0; s_xn = c1; s_yp = c2; s_yn = c3; s_zp = c4; s_zn = c5; }

// the colour a flood throws at a corner, of a thing whose heart is at `at` (0: none); l: the way to it
vec3 flood(int i, vec3 at, vec3 corner, float pull, out vec3 l) {
	l = lamp_at[i].xyz - corner;
	if (lamp_at[i].w < 0.001) return vec3(0.0);
	vec3 v = lamp_turn[i] * -l;
	float d = length(v), cone = -v.z / max(d, 1e-3);
	if (cone <= lamp_cone[i].x || d > reach) return vec3(0.0);
	// how much of it the flood sees, from its heart out to here
	vec2 size = vec2(textureSize(floods, 0).xy);
	float seen = 0.0;
	for (int j = 1; j < 5; j++) {
		vec3 p = mix(at, corner, float(j) * 0.25);
		p.y = max(p.y, 0.05);
		vec3 w = lamp_turn[i] * (p + normalize(l) * pull - lamp_at[i].xyz);
		vec2 g = vec2(w.x, -w.y) / max(-w.z, 1e-3) * lamp_cone[i].y * 0.5 + 0.5;
		vec2 t = floor(texelFetch(floods, ivec3(clamp(ivec2(g * size), ivec2(0), ivec2(size) - 1), i), 0).rg * 255.0 + 0.5);
		seen += -w.z - 1.0 > (t.r * 256.0 + t.g) / 65535.0 * reach ? 0.0 : 0.25;
	}
	if (seen <= 0.0) return vec3(0.0);
	vec3 col = lamp_col[i];
	if (lamp_cone[i].w > 0.5) col *= textureLod(cookie, vec2(v.x, -v.y) / -v.z * lamp_cone[i].y * 0.5 + 0.5, 3.0).rgb;
	return col * falls(d, 1.0 / reach, 2.0) * (1.0 - pow(max(1e-4, (1.0 - cone) / (1.0 - lamp_cone[i].x)), lamp_cone[i].z)) * lamp_at[i].w * seen;
}

void six(vec3 at, vec3 corner, mat3 world_to, float pull, out vec3 xp, out vec3 xn, out vec3 yp, out vec3 yn, out vec3 zp, out vec3 zn) {
	xp = xn = yp = yn = zp = zn = vec3(0.0);
	for (int i = 0; i < lamp_count; i++) {
		vec3 l;
		vec3 col = flood(i, at, corner, pull, l);
		if (max(col.r, max(col.g, col.b)) <= 0.0) continue;
		l = normalize(world_to * l);
		vec3 w = l * l;
		if (l.x > 0.0) xp += col * w.x; else xn += col * w.x;
		if (l.y > 0.0) yp += col * w.y; else yn += col * w.y;
		if (l.z > 0.0) zp += col * w.z; else zn += col * w.z;
	}
}
