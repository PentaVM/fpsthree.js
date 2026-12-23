shader_type sky;
// A night over the woods: thin cloud about the moon, the last of its light along the tops of the trees.
global uniform float g_pre;
uniform vec3 low = vec3(0.03, 0.045, 0.06);
uniform vec3 top = vec3(0.008, 0.013, 0.022);
uniform vec3 moon_to = vec3(0.0, 1.0, 0.0);
uniform vec3 moon = vec3(0.8, 0.9, 1.0);
uniform float gain = 1.0;
float h3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(low, top, pow(y, 0.45));
	vec3 p = EYEDIR / max(EYEDIR.y + 0.25, 0.1) * 1.6;
	float k = n3(p) * 0.5 + n3(p * 2.1 + 7.0) * 0.27 + n3(p * 4.3 + 3.0) * 0.15 + n3(p * 9.1) * 0.08;
	float cloud = smoothstep(0.42, 0.72, k);
	float d = dot(EYEDIR, moon_to);
	c += moon * (0.05 * pow(max(d, 0.0), 24.0) * (0.5 + cloud) + 0.012 * pow(max(d, 0.0), 4.0) * cloud);
	c = mix(c, c * 1.5 + low * 0.18, cloud * 0.6);
	// a star here and there: a point in its cell, few of them bright
	vec3 q = EYEDIR * 160.0;
	vec3 s = floor(q);
	float r = h3(s * 0.017);
	vec3 at = s + 0.5 + (vec3(h3(s * 0.031 + 1.7), h3(s * 0.027 + 4.1), h3(s * 0.023 + 8.3)) - 0.5) * 0.6;
	float off = length(cross(q - at, EYEDIR)) / 160.0;
	float px = max(length(fwidth(EYEDIR)), 0.0006);
	float big = pow(h3(s * 0.013 + 2.9), 6.0);
	c += mix(vec3(0.6, 0.75, 1.0), vec3(1.0, 0.9, 0.75), h3(s * 0.011)) * step(0.985, r) * exp(-off * off / (px * px * 0.35)) * mix(0.012, 0.3, big) * (1.0 - cloud) * smoothstep(0.05, 0.4, y);
	c += moon * smoothstep(0.99985, 0.9999, d) * mix(3.0, 0.7, cloud);
	COLOR = c * gain * g_pre;
}
