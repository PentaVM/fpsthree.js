// A fence's woven wire: diamonds of two millimetres and a half, worked out; far off, what they cover of a pixel.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage, diffuse_burley;
global uniform float g_wet;
uniform float mesh = 0.055;
uniform float thick = 0.0032;
void fragment() {
	vec2 p = UV / mesh; // (metres)
	vec2 q = vec2(p.x + p.y, p.x - p.y);
	vec2 d = abs(fract(q) - 0.5);
	float w = thick / mesh * 1.4142;
	vec2 px = fwidth(q) * 0.75 + 1e-4;
	vec2 on = smoothstep(0.5 - w * 0.5 - px, 0.5 - w * 0.5 + px, d) * min(vec2(1.0), w / px * 0.9 + 0.25);
	float a = max(on.x, on.y);
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.18;
	ALPHA_ANTIALIASING_EDGE = 0.25;
	ALPHA_TEXTURE_COORDINATE = UV * 400.0;
	ALBEDO = vec3(0.30, 0.31, 0.32);
	METALLIC = 0.7;
	ROUGHNESS = mix(0.5, 0.3, g_wet);
}
