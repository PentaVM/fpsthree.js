// Hash and value noise shared by the yard's shaders (ported from glsl.js).
float tt_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 tt_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}
float tt_hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}
float tt_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(tt_hash12(i), tt_hash12(i + vec2(1.0, 0.0)), u.x),
			mix(tt_hash12(i + vec2(0.0, 1.0)), tt_hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float tt_fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * tt_noise(p); p = p * 2.03 + 17.1; a *= 0.5; }
	return s;
}
float tt_fbm3(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 3; i++) { s += a * tt_noise(p); p = p * 2.07 + 11.3; a *= 0.5; }
	return s;
}
