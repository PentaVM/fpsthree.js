shader_type spatial;
// Where the drops land (rain.js): thousands of tiny crowns on the ground and the roofs, each
// up for a few hundredths of a second, lit by the floods behind them.
render_mode skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, ambient_light_disabled, specular_disabled;
uniform float R = 12.0;
uniform float gain = 1.0;
uniform sampler2D cover : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 cover_at = vec4(-128.0, -71.0, 256.0, 128.0);
global uniform vec2 g_wind;
global uniform float g_rain;
global uniform vec4 g_strike;
varying float v_k;
float h(float n) { return fract(sin(n) * 43758.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	vec4 rnd = vec4(h(id * 12.9898), h(id * 7.233 + 17.1), h(id * 3.719 + 43.7), h(id * 9.31 + 3.3));
	float period = 0.22 + rnd.w * 0.25;
	float cyc = TIME / period + rnd.z * 7.0;
	float k = mod(floor(cyc), 4096.0);
	float ph = fract(cyc);
	vec2 o = vec2(h(k * 12.9898 + rnd.x * 78.233), h(k * 39.3468 + rnd.y * 11.135));
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 xz = mod(o * 2.0 * R - cam.xz + R, 2.0 * R) - R + cam.xz;
	float y = textureLod(cover, (xz - cover_at.xy) / cover_at.zw, 0.0).r;
	vec3 p = vec3(xz.x, y + 0.01, xz.y);
	float life = smoothstep(0.0, 0.05, ph) * (1.0 - smoothstep(0.08, 0.26, ph));
	float size = 0.03 + rnd.w * 0.05;
	float hgt = size * (1.2 + ph * 5.0);
	vec3 to = cam - p;
	float d = length(to);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	float pix = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = size * 2.4;
	float grow = max(1.0, 1.5 * pix / w);
	vec3 wp = p + right * (UV.x - 0.5) * w * grow + vec3(0.0, (1.0 - UV.y) * hgt, 0.0);
	wp.xz += g_wind * 0.012 * (1.0 - UV.y) * hgt * 10.0;
	v_k = life * g_rain * smoothstep(9.5, 5.0, d) * smoothstep(0.6, 1.4, d) / grow * gain;
	if (v_k <= 0.0 || p.z < -69.8) { wp = p; v_k = 0.0; }
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to, 0.0)).xyz);
}
void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float a = 0.0;
	for (int k = 0; k < 5; k++) { // five beads thrown up on an arc over a faint ring
		float u = (float(k) - 2.0) * 0.5;
		vec2 d = q - vec2(u * 0.78, -0.6 + 0.62 * (1.0 - u * u));
		a += exp(-dot(d, d) * 55.0);
	}
	a += 0.25 * exp(-(q.y + 0.85) * (q.y + 0.85) * 45.0) * (1.0 - smoothstep(0.5, 0.95, abs(q.x)));
	ALBEDO = vec3(a * v_k * 1.3);
	EMISSION = vec3(0.6, 0.7, 0.9) * a * v_k * g_strike.w * 0.15;
}
float hg(float c, float g) { float g2 = g * g; return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5)); }
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (hg(dot(-VIEW, LIGHT), 0.75) * 1.8 + 0.12);
}
