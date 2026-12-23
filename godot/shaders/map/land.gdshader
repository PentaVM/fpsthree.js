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
	vec4 a[4];
	a[0] = texture(t_b, UV);
	a[1] = texture(t_b1, UV);
	a[2] = texture(t_b2, UV);
	a[3] = texture(t_b3, UV);
	vec4 w = COLOR;
	vec4 h = vec4(a[0].a, a[1].a, a[2].a, a[3].a) * 0.6 + w * 1.4 - (1.0 - step(0.004, w)) * 9.0;
	float top = max(max(h.x, h.y), max(h.z, h.w)) - 0.18;
	w = max(h - top, 0.0);
	w /= w.x + w.y + w.z + w.w;
	// (from afar, larger patches of light and dark keep it from repeating)
	float far = texture(t_b1, v_at.xz * 0.021).a * 0.5 + texture(t_b, v_at.xz * 0.0047).a * 0.5;
	vec3 c = a[0].rgb * w.x + a[1].rgb * w.y + a[2].rgb * w.z + a[3].rgb * w.w;
	vec3 n = normalize(relief(t_n, UV, 1.0) * w.x + relief(t_n1, UV, 1.0) * w.y + relief(t_n2, UV, 1.0) * w.z + relief(t_n3, UV, 1.0) * w.w);
	ALBEDO = clamp(c * tint.rgb * (0.75 + far * 0.5), 0.0, 1.0);
	AO = mix(0.6, 1.0, dot(w, vec4(a[0].a, a[1].a, a[2].a, a[3].a)));
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 0.92;
	vec3 nv = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * n.z);
	NORMAL = nv;
	IRRADIANCE = LIT(mat3(INV_VIEW_MATRIX) * nv);
}
