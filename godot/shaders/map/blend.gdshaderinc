#include "res://shaders/map/map.gdshaderinc"
// Clean paint and the same thing worn, over the grime of its place: which is where is told by one picture
// (its height, its grime, and two stains laid by the world and not by the piece).
uniform sampler2D t_b1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_o1 : filter_linear_mipmap, repeat_enable;
uniform sampler2D t_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 tint2 : source_color = vec4(1.0);
uniform vec4 tint_worn : source_color = vec4(1.0);
uniform vec4 dirt_c : source_color;
uniform vec4 grunge; // where, how sharp, tiling (0: none), 1 or -1 turned round
uniform vec4 tri1;
uniform vec4 high;
uniform vec4 tri2;
uniform vec4 paint; // where, how sharp, tiling (0: none), how wide
uniform vec4 soil; // where, how sharp, tiling (0: none), kept to what is low
uniform vec4 soilh;

float cut_at(float v, vec4 k) {
	v = clamp((v - 0.5) * k.y + k.x, 0.0, 1.0);
	return k.w < 0.0 ? 1.0 - v : v;
}
vec2 by_world(vec3 n) {
	vec3 a = abs(n);
	vec3 p = v_at * 0.5;
	return a.y > max(a.x, a.z) ? p.xz : (a.x > a.z ? vec2(p.z, -p.y) : vec2(p.x, -p.y));
}
void fragment() {
	vec4 o = texture(t_o, UV);
	vec4 q = texture(t_mask, UV);
	vec2 w = by_world(mat3(INV_VIEW_MATRIX) * NORMAL);
	float g = grunge.z > 0.0 ? cut_at(q.g, grunge) : 0.0;
	if (tri1.z > 0.0) {
		float s = cut_at(texture(t_mask, w * tri1.z).b, tri1);
		g = grunge.z > 0.0 ? g * s * 1.3 : s;
	}
	if (high.z > 0.0) g *= cut_at(q.r, high);
	if (tri2.z > 0.0) g *= cut_at(texture(t_mask, w * tri2.z).a, tri2);
	if (paint.z > 0.0) {
		float laid = 1.0 - COLOR.a;
		g = max(g, clamp((laid * 2.0 - 1.0 + cut_at(texture(t_mask, w * paint.z).a, vec4(paint.xy, 0.0, 1.0)) + paint.w * laid), 0.0, 1.0) * step(0.004, laid));
	}
	g = clamp(g, 0.0, 1.0);
	vec2 dx = dFdx(UV), dy = dFdy(UV);
	vec3 c = vec3(0.0), n = vec3(0.0), m = vec3(0.0);
	if (g < 1.0) {
		c = textureGrad(t_b, UV, dx, dy).rgb * mix(tint.rgb, tint2.rgb, o.a) * (1.0 - g);
		n = relief_at(t_n, UV, dx, dy, 1.0) * (1.0 - g);
		m = o.rgb * (1.0 - g);
	}
	if (g > 0.0) {
		c += textureGrad(t_b1, UV, dx, dy).rgb * tint_worn.rgb * g;
		n += relief_at(t_n1, UV, dx, dy, 1.0) * g;
		m += textureGrad(t_o1, UV, dx, dy).rgb * g;
	}
	n = normalize(n);
	if (soil.z > 0.0) {
		float s = clamp((texture(t_mask, w * soil.z).b - 0.5) * soil.y + soil.x, 0.0, 1.0);
		if (soil.w > 0.0) s *= 1.0 - cut_at(q.r, vec4(soilh.xy, 0.0, 1.0));
		c = mix(c, c * 0.35 + dirt_c.rgb * 0.65, s * 0.75);
		m.y = mix(m.y, max(m.y, 0.85), s);
	}
	ALBEDO = clamp(c, 0.0, 1.0);
	AO = pow(m.x, orm.x);
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = clamp(m.y * orm.y, 0.06, 1.0);
	METALLIC = m.z;
	vec3 nv = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z);
	vec3 face = mat3(INV_VIEW_MATRIX) * normalize(NORMAL);
	NORMAL = nv;
	vec3 from = vec3(0.0);
	vec3 wn = mat3(INV_VIEW_MATRIX) * nv;
	IRRADIANCE = LIT(wn, face, from);
	vec3 off = shine(IRRADIANCE.rgb, from, wn, face, mat3(INV_VIEW_MATRIX) * VIEW, ROUGHNESS, mix(vec3(0.04), ALBEDO, METALLIC));
	EMISSION = off;
}
