shader_type spatial;
#include "res://shaders/map/map.gdshaderinc"
// The ground: four of them, how much of each at every corner, the higher one on top where they meet.
uniform sampler2D t_b1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_b2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_b3 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n3 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	// (each looked up only where there is any of it)
	mediump vec4 w = COLOR;
	vec2 dx = dFdx(UV), dy = dFdy(UV);
	mediump vec4 a[4];
	a[0] = vec4(0.0);
	if (w.x >= 0.004) a[0] = textureGrad(t_b, UV, dx, dy);
	a[1] = vec4(0.0);
	if (w.y >= 0.004) a[1] = textureGrad(t_b1, UV, dx, dy);
	a[2] = vec4(0.0);
	if (w.z >= 0.004) a[2] = textureGrad(t_b2, UV, dx, dy);
	a[3] = vec4(0.0);
	if (w.w >= 0.004) a[3] = textureGrad(t_b3, UV, dx, dy);
	mediump vec4 h = vec4(a[0].a, a[1].a, a[2].a, a[3].a) * 0.6 + w * 1.4 - (1.0 - step(0.004, w)) * 9.0;
	mediump float top = max(max(h.x, h.y), max(h.z, h.w)) - 0.18;
	w = max(h - top, 0.0);
	w /= w.x + w.y + w.z + w.w;
	// (from afar, larger patches of light and dark keep it from repeating)
	mediump float far = texture(t_b1, v_at.xz * 0.021).a * 0.5 + texture(t_b, v_at.xz * 0.0047).a * 0.5;
	mediump vec3 c = a[0].rgb * w.x + a[1].rgb * w.y + a[2].rgb * w.z + a[3].rgb * w.w;
	mediump vec3 n = vec3(0.0);
	if (w.x > 0.0) n += relief_at(t_n, UV, dx, dy, 1.0) * w.x;
	if (w.y > 0.0) n += relief_at(t_n1, UV, dx, dy, 1.0) * w.y;
	if (w.z > 0.0) n += relief_at(t_n2, UV, dx, dy, 1.0) * w.z;
	if (w.w > 0.0) n += relief_at(t_n3, UV, dx, dy, 1.0) * w.w;
	n = normalize(n);
	c = clamp(c * tint.rgb * (0.75 + far * 0.5), 0.0, 1.0);
	mediump vec3 m = vec3(mix(0.6, 1.0, dot(w, vec4(a[0].a, a[1].a, a[2].a, a[3].a))), 0.92, 0.0);
	vec3 from = vec3(0.0);
	vec3 face = FACE;
	vec3 wn = TURNED(n, face);
#ifdef OWN
	SHOWN(c, m, 0.5, wn, face, vec3(0.0), vec3(0.0))
#else
	ALBEDO = c;
	AO = m.x;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = m.y;
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
	IRRADIANCE = LIT(wn, face, from);
	SPARKS
#endif
}
