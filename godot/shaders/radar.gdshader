shader_type canvas_item;
// The radar's disc (minimap.js): the yard's walls about the player, turned with the view,
// two range rings, the cone he looks along and the rim.
uniform sampler2D walls : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 area = vec4(-190.0, -68.8, 380.0, 139.0); // x0, z0, width, depth
uniform vec2 at = vec2(0.0);
uniform float turn = 0.0;
uniform float look = 0.0;
uniform float px = 150.0;
uniform float range = 42.0;

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float aa = 2.0 / px;
	vec2 m = q * range;
	float c = cos(turn), s = sin(turn);
	vec2 w = at + vec2(m.x * c + m.y * s, -m.x * s + m.y * c);
	vec4 wall = texture(walls, (w - area.xy) / area.zw);
	vec4 col = vec4(0.055, 0.07, 0.078, 0.62);
	col = vec4(mix(col.rgb, wall.rgb, wall.a), col.a + (1.0 - col.a) * wall.a);
	for (int i = 1; i <= 2; i++) {
		float ring = 1.0 - smoothstep(0.0, aa * 1.2, abs(r - float(i) / 3.0));
		col.rgb = mix(col.rgb, vec3(0.86, 0.9, 0.86), ring * 0.13);
	}
	// the cone of the view
	float a = abs(atan(sin(atan(q.x, -q.y) - look), cos(atan(q.x, -q.y) - look)));
	float cone = smoothstep(0.6 + aa * 2.0, 0.6, a) * max(0.0, 1.0 - r / 0.85) * 0.3;
	col.rgb = mix(col.rgb, vec3(0.92, 0.94, 0.88), cone);
	float rim = smoothstep(1.0 - aa * 2.6, 1.0 - aa * 1.6, r);
	col = mix(col, vec4(0.92, 0.94, 0.88, 0.5), rim);
	col.a *= 1.0 - smoothstep(1.0 - aa, 1.0, r);
	COLOR = col;
}
