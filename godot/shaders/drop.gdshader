// Water, blood and grit thrown up: beads drawn out along their way, lit by the lamps
// (water bright against the light like the rain, grit and blood by their colour).
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
#include "res://shaders/skylight.gdshaderinc"
// Each is told once, when it is thrown: from where, how fast, when; the rest is fly.gdshaderinc.
uniform float now = 0.0;
#include "res://shaders/fly.gdshaderinc"
varying vec2 q;
varying flat vec4 col;
varying flat float water;
void vertex() {
	vec3 p = MODEL_MATRIX[3].xyz, v = MODEL_MATRIX[0].xyz;
	float s = MODEL_MATRIX[1].x, life = MODEL_MATRIX[1].z, age = now - INSTANCE_CUSTOM.x, t = age, low = INSTANCE_CUSTOM.z;
	water = MODEL_MATRIX[1].y;
	bool gone = age < 0.0 || age >= life;
	for (int i = 0; i < 3 && !gone; i++) {
		float g = ground_at(p.z, low), h = lands(p.y - g, v.y, 0.6);
		if (t < h) break;
		if (ground_at(fly(p, v, 0.6, h).z, low) < g) break; // (over the quay's edge)
		p = fly(p, v, 0.6, h);
		v = flown(v, 0.6, h);
		if (water > 0.0 || v.y > -1.2) gone = true;
		p.y = g + 0.003;
		v *= vec3(0.5, -0.3, 0.5);
		t -= h;
	}
	p = fly(p, v, 0.6, t);
	v = flown(v, 0.6, t);
	vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec3 st = (VIEW_MATRIX * vec4(v * 0.012, 0.0)).xyz;
	float len = length(st);
	vec3 dir = len > 1e-5 ? st / len : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(dir, normalize(c)) + vec3(1e-6));
	float px = -c.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // (it comes upside down here)
	float w = max(s, px);
	VERTEX = c + side * VERTEX.y * w + dir * VERTEX.x * max(len, w);
	NORMAL = normalize(-c);
	TANGENT = side;
	BINORMAL = dir;
	q = UV * 2.0 - 1.0;
	col = COLOR;
	col.a *= min(1.0, s / px) * min(1.0, (life - age) * 5.0);
	if (gone) {
		VERTEX = vec3(0.0, 0.0, 1.0); // nothing to draw
		col.a = 0.0;
	}
}
void fragment() {
	float r2 = dot(q, q);
	if (r2 > 1.0) discard;
	float z = sqrt(1.0 - r2);
	NORMAL = normalize(TANGENT * q.y + BINORMAL * q.x + NORMAL * z);
	ALBEDO = col.rgb;
	ROUGHNESS = mix(0.5, 0.08, water);
	SPECULAR = mix(0.4, 0.7, water);
	SKYLIGHT
	BACKLIGHT = col.rgb * (0.4 + water);
	ALPHA = col.a * smoothstep(1.0, 0.6, r2);
}
