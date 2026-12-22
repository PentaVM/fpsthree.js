shader_type spatial;
// The rain (rain.js): wind-driven streaks in a box about the camera, fixed in
// the world; lit only by the lights they pass through (their cones and
// shadows), so rain shows where a flood is behind it and not in the dark.
render_mode skip_vertex_transform, blend_add, depth_draw_never, cull_disabled, ambient_light_disabled, shadows_disabled, specular_disabled;

uniform vec3 box = vec3(12.0, 9.0, 12.0);
uniform float speed = 9.0;
uniform float streak = 0.55;
uniform float width = 0.008;
uniform float gain = 0.12;
global uniform vec2 g_wind;
global uniform float g_rain;

varying float v_k;

float h(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(h(id), h(id + 17.1), h(id + 43.7));
	float sz = h(id + 3.3);
	float sp = speed * (0.75 + 0.5 * sz);
	vec3 vel = vec3(g_wind.x * 1.6, -sp, g_wind.y * 1.6);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = seed * box + vel * TIME;
	p = mod(p - cam + box * 0.5, box) + cam - box * 0.5;
	vec3 dir = normalize(vel);
	vec3 tocam = normalize(cam - p);
	vec3 side = normalize(cross(dir, tocam));
	float d = length(p - cam);
	// wider far off, so a drop stays about a pixel across
	float w = max(width, d * 0.0011);
	vec3 wp = p - dir * streak * (sp / speed) * UV.y + side * w * (UV.x - 0.5) * 2.0;
	float edge = smoothstep(box.x * 0.5, box.x * 0.32, length((p - cam).xz)) * smoothstep(0.35, 1.0, d);
	// a wide streak spreads its light thinner; heavier rain, more of them lit
	v_k = gain * edge * (width / w) * (0.5 + sz) * step(h(id + 91.0), g_rain);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(tocam, 0.0)).xyz);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
	ALBEDO = vec3(v_k * across * along);
}

void light() {
	// backlit drops glow: the light through them, whichever way they face
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION;
}
