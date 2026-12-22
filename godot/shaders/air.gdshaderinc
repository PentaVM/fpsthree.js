// What fills the air (air.gdshader: the engine's volume; airgrid.gdshader: the lighter renderer's).
uniform float density = 0.004;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform sampler2D cover : filter_linear, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
uniform vec3 wind = vec3(5.0, 0.0, 2.0); // m/s
uniform float curtain = 1.0;
uniform int lamp_count = 0;
uniform vec4 lamp_at[10]; // w: how much of it burns
uniform vec3 lamp_col[10]; // its candela, in the yard's units
uniform vec4 lamp_cone[10]; // the cosines its beam fades between; z: 1 for a mast head (the cookie)
uniform float mast_tan = 2.427;
uniform sampler2D cookie : filter_linear, repeat_disable;
// how high each flood's shadow stands at every spot (hmshadow.js): twelve ceilings in three maps
uniform sampler2D ceil0 : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D ceil1 : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D ceil2 : filter_linear, repeat_disable, hint_default_black;
uniform float glow = 0.004;
// smoke let into it, by grenades and blasts: where it stands and its radius; density, height
// over radius, how light it is, a number of its own
uniform int cloud_count = 0;
uniform vec4 cloud_at[8];
uniform vec4 cloud_k[8];
global uniform vec4 g_strike;
global uniform vec4 g_day; // the light of the air by day (weather.gd)
global uniform vec4 g_sun; // the way to the sun, and how much of it
global uniform float g_time;

float vn(vec3 q) { return textureLod(noise3, q / 32.0, 0.0).r; }

float hg(float c) { return (1.0 - 0.3025) / (12.566 * pow(max(1.3025 - 1.1 * c, 1e-4), 1.5)); }

// The air at p: how thick (1/m), and the light it throws to the eye (radiance per metre).
void air_at(vec3 p, vec3 eye, out float thick, out vec3 light) {
	float t = g_time;
	vec3 q = p * vec3(0.06, 0.1, 0.06) - wind * t * 0.06;
	float sheets = vn(q) * 0.65 + vn(q * 2.7 + 3.0) * 0.35;
	float d = density * (0.35 + 1.4 * smoothstep(0.35, 0.8, sheets)) * (1.0 - smoothstep(40.0, 70.0, p.y));
	vec3 rv = vec3(wind.x, -9.0, wind.z);
	vec3 dir = normalize(rv);
	vec3 qq = p - rv * t;
	float al = dot(qq, dir);
	d *= mix(1.0, 0.15 + 1.9 * smoothstep(0.35, 0.75, vn((qq - dir * al) * 0.3 + dir * al * 0.05)), curtain);
	float far = distance(p, eye);
	float mist = exp(-max(p.y, 0.0) / 0.7) * smoothstep(40.0, 18.0, far);
	if (mist > 0.003) d += density * 0.7 * mist * smoothstep(0.3, 0.75, vn(p * vec3(0.35, 0.9, 0.35) - wind * t * 0.12));
	float roof = textureLod(cover, (p.xz - cover_at.xy) / cover_at.zw, 0.0).r;
	if (roof > 0.5 && p.y > roof - 0.3) {
		float spray = exp(-max(p.y - roof, 0.0) / 0.9);
		if (spray > 0.003) d += density * 1.6 * spray * smoothstep(0.4, 0.8, vn(p * vec3(0.45, 1.1, 0.45) - wind * t * 0.16));
	}
	// smoke: billows eaten into by the air, rolling upward, thinner to its edge
	float smoke = 0.0, light_k = 0.0;
	for (int i = 0; i < cloud_count; i++) {
		vec3 o = p - cloud_at[i].xyz;
		float r = cloud_at[i].w;
		vec3 s = o / vec3(r, r * cloud_k[i].y, r);
		float l = length(s);
		if (l > 1.45) continue;
		vec3 qs = p * 0.9 + cloud_k[i].w - vec3(wind.x * 0.05, 0.35, wind.z * 0.05) * t;
		float n = vn(qs * 1.1) * 0.5 + vn(qs * 2.7 + 5.0) * 0.32 + vn(qs * 6.1 + 9.0) * 0.18;
		float body = 1.0 - smoothstep(0.45, 1.0, l + (n - 0.5) * 1.5);
		float a = cloud_k[i].x * body * (0.35 + 1.3 * n);
		smoke += a;
		light_k += a * cloud_k[i].z * (0.3 + 0.7 * smoothstep(-0.2, 1.0, s.y + (n - 0.5))); // (its foot in its own shadow)
	}
	// what the floods throw into it: their pattern, the stacks' shadows, and forward to the eye
	vec3 inS = vec3(0.6, 0.7, 0.95) * g_strike.w * 0.12;
	vec3 all = inS * 1.5 + g_day.rgb * 1.4 + vec3(1.0, 0.9, 0.74) * g_sun.w * 0.2; // (deep in smoke the light has lost its way)
	inS += g_day.rgb;
	vec3 e = vec3(0.0);
	vec2 cuv = (p.xz - vec2(-128.0, -72.0)) / vec2(256.0, 144.0);
	float over = step(0.0, cuv.x) * step(cuv.x, 1.0) * step(0.0, cuv.y) * step(cuv.y, 1.0);
	vec4 ca = textureLod(ceil0, cuv, 0.0) * over;
	vec4 cb = textureLod(ceil1, cuv, 0.0) * over;
	vec4 cc = textureLod(ceil2, cuv, 0.0) * over;
	vec3 rd = (p - eye) / max(far, 1e-3);
	if (g_sun.w > 0.0) inS += vec3(1.0, 0.9, 0.74) * g_sun.w * hg(dot(rd, g_sun.xyz));
	float side = min(min(p.x + 144.0, 144.0 - p.x) / 288.0, min(p.z + 112.0, 80.0 - p.z) / 192.0);
	float box = smoothstep(0.0, 0.04, side) * smoothstep(0.0, 0.06, 1.0 - p.y / 48.0);
	for (int i = 0; i < lamp_count; i++) {
		if (lamp_at[i].w < 0.001) continue;
		vec3 l = lamp_at[i].xyz - p;
		float d2 = max(dot(l, l), 1.0);
		vec3 tl = l * inversesqrt(d2);
		e += lamp_col[i] * (lamp_at[i].w * 0.0015 * glow / (d2 + 9.0));
		float spot = smoothstep(lamp_cone[i].x, lamp_cone[i].y, tl.y) * box;
		if (spot <= 0.0) continue;
		if (lamp_cone[i].z > 0.5) {
			vec2 k = vec2(tl.x, -tl.z) / max(tl.y, 0.05) / mast_tan;
			spot *= textureLod(cookie, k * 0.5 + 0.5, 0.0).r;
		}
		float top = (i < 4 ? ca[i] : (i < 8 ? cb[i - 4] : cc[i - 8])) * 16.0;
		if (top > 0.02) {
			float li = clamp((p.y - top) / (2.0 * min(0.6, top)) + 0.5, 0.0, 1.0);
			spot *= li * li * (3.0 - 2.0 * li);
		}
		vec3 got = lamp_col[i] * (lamp_at[i].w * spot / d2);
		inS += got * hg(dot(rd, tl));
		all += got * 0.11;
	}
	e += inS * d + (all + inS * 0.35) * light_k;
	d += smoke;
	thick = d;
	light = e;
}
