// The glass of the sights. kind 0: a riflescope's eyepiece (coated from aside; at the eye its
// reticle: duplex cross, hash marks, a lit centre). 1: the holographic sight's ring and dot.
// 2: the objective. 3: a red dot.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled, depth_draw_never;
global uniform float g_pre; // (main.gd _expose: what the lighter renderer's light is written times)
uniform float studio = 0.0; // 1: on the arsenal's turntable, a world of its own (showcase.gd)
uniform int kind = 0;
uniform float aim = 0.0;
uniform float radius = 0.015;
uniform vec3 lit : source_color = vec3(1.0, 0.04, 0.02);
uniform float gain = 9.0;
uniform int reticle = 0; // what is drawn in it: 0 duplex, 1 dot, 2 circle and dot, 3 chevron, 4 cross
uniform float vm_fov = 0.0;
const float K = 0.05236; // the light of glass, in the yard's units (air.gd UNIT)
varying vec2 p2;
void vertex() {
	p2 = VERTEX.xy;
	if (vm_fov > 0.0 && !IN_SHADOW_PASS) {
		Z_CLIP_SCALE = 0.12;
		float flip = sign(PROJECTION_MATRIX[1][1]);
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = flip / tan(vm_fov * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
	}
}
float line(float d, float w) { float f = fwidth(d); return 1.0 - smoothstep(w - f, w + f, abs(d)); }
void fragment() {
	vec2 p = p2 / radius;
	float r = length(p);
	float fr = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	if (kind == 0) {
		if (r > 1.0) discard;
		vec3 glass = vec3(0.004, 0.009, 0.010) + vec3(0.03, 0.06, 0.05) * pow(fr, 3.0) + vec3(0.02, 0.012, 0.03) * smoothstep(0.5, 0.95, r);
		float posts = max(line(p.x, 0.016) * step(0.42, abs(p.y)), line(p.y, 0.016) * step(0.42, abs(p.x)));
		float wires = max(line(p.x, 0.0035), line(p.y, 0.0035));
		float hash = 0.0;
		for (int i = 1; i <= 4; i++) {
			float s = float(i) * 0.08;
			hash = max(hash, line(p.x, 0.0035) * line(abs(p.y) - s, 0.022));
			hash = max(hash, line(p.y, 0.0035) * line(abs(p.x) - s, 0.022));
		}
		float ink = max(max(posts, wires), hash);
		if (reticle == 1) ink = posts * 0.0;
		if (reticle == 3) ink = max(line(p.y + abs(p.x) * 1.2, 0.012) * step(abs(p.x), 0.11), line(p.x, 0.0035) * step(p.y, -0.14));
		if (reticle == 4) ink = max(line(p.x, 0.006), line(p.y, 0.006));
		float dt = 1.0 - smoothstep(0.010, 0.016, r);
		if (reticle == 2) dt = max(dt, line(r - 0.16, 0.007));
		if (reticle == 1) dt = 1.0 - smoothstep(0.016, 0.024, r);
		float halo = exp(-r * r / 0.0012) * 0.5;
		float rim = smoothstep(0.90, 1.0, r) * 0.9;
		// a breath of the coating's colour and the light that gathers at the glass's edge
		vec3 haze = vec3(0.012, 0.02, 0.022) * smoothstep(0.2, 1.0, r);
		float a = max(max(ink, rim), dt * 0.6);
		ALBEDO = (mix(glass * K * 0.35, lit * gain * (dt + halo) * 0.35 + haze * K, aim)) * mix(g_pre, 1.0, studio);
		ALPHA = mix(1.0, clamp(a + 0.05 * r, 0.0, 1.0), aim);
	} else if (kind == 1 || kind == 3) {
		float f = fwidth(r);
		float ring = 0.0, tick = 0.0, glow = exp(-r * r / 0.02) * 0.35;
		float dt = 1.0 - smoothstep(0.06 - f, 0.06 + f, r);
		if (kind == 1 && reticle != 1) {
			if (reticle == 3) {
				dt = max(line(p.y + abs(p.x) * 1.4 - 0.05, 0.05) * step(abs(p.x), 0.4), 0.0);
			} else if (reticle == 4) {
				ring = max(line(p.x, 0.03) * step(abs(p.y), 1.0) * step(0.2, abs(p.y)), line(p.y, 0.03) * step(abs(p.x), 1.0) * step(0.2, abs(p.x)));
			} else {
				ring = 1.0 - smoothstep(0.085 - f, 0.085 + f, abs(r - 1.0));
				vec2 q = abs(p);
				tick = max(step(q.x, 0.05) * step(1.0, q.y) * step(q.y, 1.28), step(q.y, 0.05) * step(1.0, q.x) * step(q.x, 1.28)) * 0.9;
				glow += exp(-pow(r - 1.0, 2.0) / 0.01) * 0.25;
			}
		}
		float l = max(max(ring, dt), tick);
		float a = clamp((l + glow) * aim, 0.0, 1.0);
		if (a < 0.004) discard;
		ALBEDO = (lit * gain * 0.75) * mix(g_pre, 1.0, studio);
		ALPHA = a;
	} else {
		if (r > 1.0) discard;
		ALBEDO = (vec3(0.006, 0.012, 0.016) + vec3(0.05, 0.03, 0.08) * fr * fr + vec3(0.02, 0.05, 0.03) * smoothstep(0.3, 0.9, r)) * mix(g_pre, 1.0, studio);
		ALBEDO *= K * 0.5;
		ALPHA = 1.0 - smoothstep(0.3, 0.8, aim); // (at the eye it is what is looked through)
	}
}
