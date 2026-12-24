// What the lamps throw on water in the air, worked out at each drop's corners and not at each of
// its pixels: the engine's own sums for a lamp (its reach, its cone, its pattern) and the very
// maps its shadows are made of (tools/shade.gd). A drop is a few pixels wide: it looks the same,
// at a hundredth of the work, for every pixel of rain used to go through ten lamps' shadows.
// Before this file: vec3 phase(vec3 got, float c) - what of it a drop sends on, c the cosine
// between the way one looks and the lamp's.
uniform sampler2DArray floods : filter_nearest, repeat_disable;
uniform sampler2D cookie : source_color, filter_linear, repeat_disable;
uniform int lamp_count = 0;
uniform vec4 lamp_at[10]; // w: how much of it burns
uniform vec3 lamp_col[10];
uniform mat3 lamp_turn[10]; // the world to the lamp's own space
uniform vec4 lamp_cone[10]; // the cosine it ends at, one over its tangent, how soft its edge, 1 with the pattern
uniform float reach = 90.0;
// what flares and goes: shots, blasts, the work lamp
uniform int spark_count = 0;
uniform vec4 spark_at[4]; // w: one over its reach
uniform vec4 spark_col[4]; // w: how fast it falls
uniform vec4 spark_cut[4]; // nothing past this plane
global uniform float g_pre;
#ifndef TT_DAY
global uniform vec4 g_day; // the light of the air by day (weather.gd)
#endif

// Is a thing at e (before the eye), r metres about, out of the picture? (The box of the rain goes all
// round the eye: four drops in five are behind it or to its sides, and need no light.)
bool unseen(vec3 e, float r, mat4 pm) {
	vec2 k = abs(vec2(pm[0][0], pm[1][1]));
	return e.z > r || abs(e.x) * k.x > -e.z + r * (1.0 + k.x) || abs(e.y) * k.y > -e.z + r * (1.0 + k.y);
}

float falls(float d, float inv, float decay) {
	float n = d * inv;
	n *= n;
	n = max(1.0 - n * n, 0.0);
	return n * n * pow(max(d, 0.0001), -decay);
}

// (of the lamps, those whose bit is in who: scripts/lit.gd reach)
vec3 lamps_of(vec3 p, vec3 rd, int who) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < lamp_count; i++) {
		if ((who & (1 << i)) == 0 || lamp_at[i].w < 0.001) continue;
		vec3 v = lamp_turn[i] * (p - lamp_at[i].xyz);
		float d = length(v);
		float c = -v.z / max(d, 1e-3);
		if (c <= lamp_cone[i].x || d > reach) continue;
		vec2 q = vec2(v.x, -v.y) / -v.z * lamp_cone[i].y * 0.5 + 0.5;
		vec2 t = floor(texelFetch(floods, ivec3(clamp(ivec2(q * vec2(textureSize(floods, 0).xy)), ivec2(0), textureSize(floods, 0).xy - 1), i), 0).rg * 255.0 + 0.5);
		if (-v.z - 1.0 > (t.r * 256.0 + t.g) / 65535.0 * reach) continue;
		float a = falls(d, 1.0 / reach, 2.0) * (1.0 - pow(max(1e-4, (1.0 - c) / (1.0 - lamp_cone[i].x)), lamp_cone[i].z)) * lamp_at[i].w;
		vec3 col = lamp_col[i];
		if (lamp_cone[i].w > 0.5) col *= textureLod(cookie, q, 0.0).rgb;
		sum += phase(col * a, dot(rd, (lamp_at[i].xyz - p) / d));
	}
	for (int i = 0; i < spark_count; i++) {
		vec3 l = spark_at[i].xyz - p;
		float d = length(l);
		if (d * spark_at[i].w >= 1.0 || dot(p, spark_cut[i].xyz) > spark_cut[i].w) continue;
		sum += phase(spark_col[i].rgb * falls(d, spark_at[i].w, spark_col[i].w), dot(rd, l / max(d, 1e-3)));
	}
	return sum;
}

vec3 lamps(vec3 p, vec3 rd) { return lamps_of(p, rd, 1023); }

// The lightning's own light (storm.gd), where nothing of the yard stands before it.
vec3 bolt(vec3 p, vec3 rd, vec4 strike, sampler2D tops, vec4 tops_at) {
	if (strike.w <= 0.0) return vec3(0.0);
	vec3 w = normalize(vec3(strike.x, max(strike.y, 0.45) * 1.3, strike.z));
	for (int i = 1; i < 9; i++) {
		vec3 q = p + w * float(i * i) * 0.35;
		if (textureLod(tops, (q.xz - tops_at.xy) / tops_at.zw, 0.0).r > q.y + 0.1) return vec3(0.0);
	}
	return phase(vec3(0.523, 0.638, 1.0) * strike.w * 0.9 * PI, dot(rd, w));
}
