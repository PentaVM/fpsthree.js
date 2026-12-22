// Water, blood and grit thrown up: beads drawn out along their way, lit by the lamps
// (water bright against the light like the rain, grit and blood by their colour).
shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
varying vec2 q;
varying flat vec4 col;
varying flat float water;
void vertex() {
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	vec3 st = (VIEW_MATRIX * vec4(MODEL_MATRIX[0].xyz, 0.0)).xyz;
	float s = MODEL_MATRIX[1].x;
	float len = length(st);
	vec3 dir = len > 1e-5 ? st / len : vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(dir, normalize(c)) + vec3(1e-6));
	float px = -c.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = max(s, px);
	VERTEX = c + side * VERTEX.y * w + dir * VERTEX.x * max(len, w);
	NORMAL = normalize(-c);
	TANGENT = side;
	BINORMAL = dir;
	q = UV * 2.0 - 1.0;
	col = COLOR;
	col.a *= min(1.0, s / px);
	water = MODEL_MATRIX[1].y;
}
void fragment() {
	float r2 = dot(q, q);
	if (r2 > 1.0) discard;
	float z = sqrt(1.0 - r2);
	NORMAL = normalize(TANGENT * q.y + BINORMAL * q.x + NORMAL * z);
	ALBEDO = col.rgb;
	ROUGHNESS = mix(0.5, 0.08, water);
	SPECULAR = mix(0.4, 0.7, water);
	BACKLIGHT = col.rgb * (0.4 + water);
	ALPHA = col.a * smoothstep(1.0, 0.6, r2);
}
