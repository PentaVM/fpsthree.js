// The rain on a gun or a soldier: a thin film of beads and running drops drawn
// over the material, seen only by the light it throws back.
shader_type spatial;
render_mode blend_add, depth_draw_never, specular_schlick_ggx, diffuse_burley;
global uniform float g_wet;
uniform bool skinned = false; // a skinned mesh's beads sit on its texture, not in its (moving) space
uniform float uv_m = 1.6;      // metres across the texture
varying vec3 lp;
varying vec3 ln;
varying float upw;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void vertex() {
	lp = VERTEX * length(MODEL_MATRIX[0].xyz); // metres, on the thing itself
	ln = NORMAL;
	upw = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}
vec3 beads(vec3 p, float cell, float t, out float m) {
	vec3 q = p / cell;
	vec3 i = floor(q), f = fract(q) - 0.5;
	float r = h(i);
	vec3 o = (vec3(h(i + 3.1), h(i + 7.7), h(i + 11.3)) - 0.5) * 0.5;
	float life = fract(t * (0.12 + r * 0.2) + r * 17.0);
	float rad = 0.36 * (0.35 + 0.65 * h(i + 1.3)) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.75, 1.0, life)) * step(0.45, r);
	vec3 d = f - o;
	float l = length(d);
	m = smoothstep(rad, rad * 0.55, l);
	return d / max(rad, 1e-3) * m;
}
void fragment() {
	float d = length(VERTEX);
	float near = 1.0 - smoothstep(3.0, 9.0, d);
	if (near <= 0.0) discard;
	float m1, m2;
	vec3 p = skinned ? vec3(UV * uv_m, 0.004) : lp;
	vec3 b1 = beads(p, 0.011, TIME, m1);
	vec3 b2 = beads(p * vec3(1.0, 0.45, 1.0) + vec3(0.0, skinned ? 0.0 : TIME * 0.02, 0.0), 0.017, TIME * 0.7, m2);
	float m = max(m1, m2);
	vec3 bump = (b1 + b2 * 0.7);
	vec3 n = skinned ? normalize(NORMAL + (TANGENT * bump.x + BINORMAL * bump.y) * 0.55) : normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz / max(length(MODEL_MATRIX[0].xyz), 1e-4) * 0.55);
	NORMAL = n;
	ALBEDO = vec3(0.0);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ROUGHNESS = mix(0.32, 0.06, m);
	ALPHA = g_wet * near * (0.10 + 0.9 * m) * mix(0.55, 1.0, clamp(upw * 0.5 + 0.5, 0.0, 1.0));
}
