// What a floodlight sees of the yard, once and for all: neither ever moves, so the depth of
// everything in its cone is kept in a map as fine as its shadow's (tools/shade.gd) and laid down
// with two triangles, in place of the half million behind it. What moves is drawn over it.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always;
uniform sampler2DArray floods : filter_nearest, repeat_disable; // metres / reach, in sixteen bits
uniform int which = 0;
uniform float reach = 90.0;
uniform float wide = 1.0; // the tangent of the cone's half angle
uniform vec3 lamp;
varying vec2 q;
void vertex() {
	// (in the lamp's own space, whatever way it faces; to any other eye it is nothing)
	bool own = distance(INV_VIEW_MATRIX[3].xyz, lamp) < 0.05;
	q = vec2(VERTEX.x, -VERTEX.y) * 0.5 + 0.5;
	POSITION = own ? PROJECTION_MATRIX * vec4(VERTEX.xy * wide, -1.0, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	ivec2 n = textureSize(floods, 0).xy;
	vec2 t = floor(texelFetch(floods, ivec3(clamp(ivec2(floor(q * vec2(n))), ivec2(0), n - 1), which), 0).rg * 255.0 + 0.5);
	float d = (t.r * 256.0 + t.g) / 65535.0 * reach;
	vec4 c = PROJECTION_MATRIX * vec4(0.0, 0.0, -d, 1.0);
	DEPTH = c.z / c.w;
}
