// The picture out of focus, a quarter as wide and as high as the one it is made of (scripts/eye.gd).
shader_type canvas_item;
render_mode blend_disabled, unshaded;
uniform sampler2D from : filter_linear, repeat_disable;
void fragment() {
	// (sixteen of its pixels under each of these and as many again round them, in eight looks between four)
	vec2 p = 1.0 / vec2(textureSize(from, 0));
	vec3 c = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 s = vec2(i < 2 ? -1.0 : 1.0, (i & 1) == 0 ? -1.0 : 1.0);
		c += textureLod(from, UV + s * p, 0.0).rgb * 0.16;
		c += textureLod(from, UV + vec2(i < 2 ? s.y * 2.8 : 0.0, i < 2 ? 0.0 : s.y * 2.8) * p, 0.0).rgb * 0.09;
	}
	COLOR = vec4(c, 1.0);
}
