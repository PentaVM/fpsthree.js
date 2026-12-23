// Burning powder gas, a different one each shot: a star of uneven tongues seen
// from behind, or a torn plume with its shock diamonds from the side.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
global uniform float g_full; // what comes out as white (main.gd _expose)
uniform bool plume = false;
uniform float seed = 0.0;
uniform float gain = 9.0;
uniform float fade = 1.0;
uniform float vm_fov = 0.0;
float h1(float n) { return fract(sin(n * 91.345 + seed * 3.17) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p + seed, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return vn(p) * 0.55 + vn(p * 2.1 + 3.0) * 0.28 + vn(p * 4.3 + 7.0) * 0.17; }
void vertex() {
	if (vm_fov > 0.0) {
		Z_CLIP_SCALE = 0.12;
		float flip = sign(PROJECTION_MATRIX[1][1]);
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = flip / tan(vm_fov * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
	}
}
void fragment() {
	float heat;
	if (plume) {
		float v = 1.0 - UV.y, u = UV.x - 0.5;
		float w = 0.05 + 0.30 * sin(min(1.0, v * 1.3) * 2.67) * (1.0 - v * 0.4);
		u += (fbm(vec2(u * 6.0, v * 5.0)) - 0.5) * 0.5 * v;
		float d = u / w;
		float body = exp(-d * d * 2.2) * pow(max(1.0 - v, 0.0), 0.9) * min(1.0, v * 14.0);
		body *= 0.55 + 0.9 * fbm(vec2(u * 14.0, v * 9.0 + 5.0));
		float dia = exp(-pow(v - 0.16, 2.0) / 0.0018) * exp(-u * u / 0.0035) + 0.5 * exp(-pow(v - 0.31, 2.0) / 0.0012) * exp(-u * u / 0.002);
		heat = body + dia * 0.8;
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p), a = r > 1e-4 ? atan(p.y, p.x) : 0.0;
		float petal = 0.0;
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			float ph = (fi + (h1(fi) - 0.5) * 0.8) / 7.0 * TAU;
			float len = 0.35 + 0.65 * h1(fi + 9.0) * h1(fi + 9.0);
			float wid = 0.10 + 0.12 * h1(fi + 21.0);
			float d = a - ph;
			d = atan(sin(d), cos(d)) + (fbm(p * 5.0) - 0.5) * 0.5 * r;
			float ww = wid * max(0.0, 1.0 - r / len) + 0.02;
			petal = max(petal, exp(-d * d / (ww * ww)) * pow(max(0.0, 1.0 - r / len), 1.4));
		}
		heat = exp(-r * r / 0.014) + petal * 0.85 + exp(-r * r / 0.12) * 0.3 * (0.5 + fbm(p * 4.0));
		heat *= smoothstep(1.0, 0.8, r);
	}
	heat *= mix(0.4, 1.0, fade);
	// orange skirts, yellow, a white-hot heart: steep, for the night's exposure lifts it tens of
	// times (all of it white, with a green rim where red and green were full and blue was not)
	vec3 c = vec3(heat * heat, heat * heat * 0.2 + pow(heat, 3.4) * 0.45, heat * heat * 0.012 + pow(heat, 5.2) * 0.26);
	// (Forward+'s own curve works in sixteen bits: some hundreds of times white and it gives back
	// black. Capped well over white, where nothing of it can be seen)
	ALBEDO = min((c * gain) * g_pre, vec3(16.0 * g_full));
	ALPHA = 1.0;
}
