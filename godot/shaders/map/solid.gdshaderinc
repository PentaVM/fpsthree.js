#include "res://shaders/map/map.gdshaderinc"
#ifdef FIRST
void fragment() {
	if (thick(t_b, UV, texture(t_b, UV).a) < 0.5) discard; // (its thin edge does not hide what is behind it: it is laid over that)
	ALBEDO = vec3(0.0);
}
#else
#ifdef FLAT
uniform float flat_rough = 0.8;
uniform float flat_metal = 0.0;
#endif
#ifdef PAIR
uniform vec4 tint2 : source_color = vec4(1.0);
#endif
#ifdef MOSS
uniform sampler2D t_moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // its height beside it
uniform sampler2D t_moss_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss; // tiling, how much it looks up where it begins, where it is all of it; w 1 by the piece's own uv
uniform float moss_painted = 0.0;
#endif
#ifdef GLOW
uniform sampler2D t_e : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 glow_tint : source_color = vec4(1.0);
uniform vec4 glow_two : source_color = vec4(0.0); // (what glows is its own colour behind a lit sheet: t_e says how much of glow_tint, r, and of this, g; else t_e is the light itself)
uniform bool lit_sheet = false;
uniform float glow = 1.0;
#endif
#ifdef WALL
uniform sampler2D t_mask : filter_linear_mipmap, repeat_enable;
uniform vec4 tint2 : source_color = vec4(1.0);
uniform sampler2D t_b1 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n1 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_o1 : filter_linear_mipmap, repeat_enable;
uniform sampler2D t_b2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_n2 : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_o2 : filter_linear_mipmap, repeat_enable;
uniform vec4 blend1;
uniform vec4 blend2;
uniform vec4 orm1 = vec4(1.0);
uniform vec4 orm2 = vec4(1.0);
#endif
#ifdef DIRT
uniform vec4 dirt_c : source_color;
uniform vec4 dirt_e : source_color;
uniform vec4 dirt_k; // tiling, softness, opacity, roughness
#endif
#ifdef WET
uniform vec4 wet_c;
uniform vec2 wet_k; // roughness, opacity
#endif

void fragment() {
#ifdef FLAT
	mediump vec4 b = vec4(1.0);
	mediump vec4 o = vec4(1.0, flat_rough, flat_metal, 0.5);
#else
	mediump vec4 b = texture(t_b, UV);
	mediump vec4 o = texture(t_o, UV);
#endif
#ifdef CUT
#ifdef OWN
	float all = thick(t_b, UV, b.a);
	if (all < 0.3333) discard;
	ALPHA = min((all - 0.3333) * 4.0 + 0.3333, 1.0); // (whole from where the first drawing hides what is behind)
#else
	ALPHA = thick(t_b, UV, b.a);
	ALPHA_SCISSOR_THRESHOLD = 0.3333;
#endif
#endif
	mediump vec3 c = own(b.rgb, adj);
	vec3 face = FACE;
#ifdef FLAT
	mediump vec3 n = vec3(0.0, 0.0, 1.0);
#else
	mediump vec3 n = relief(t_n, UV, orm.w);
#endif
	mediump vec3 m = vec3(pow(o.r, orm.x), o.g * orm.y, o.b * orm.z);
	mediump float h = o.a;
#ifdef WALL
	c *= mix(tint2.rgb, tint.rgb, texture(t_mask, v_uv3).r);
	// the paint come off to the plaster, and that to the bare concrete (each looked up only where it shows)
	vec2 dx = dFdx(UV), dy = dFdy(UV);
	mediump float w1 = over((1.0 - COLOR.r) * blend1.z, 1.0 - h, blend1.y * 0.12);
	if (w1 > 0.0) {
		mediump vec4 o1 = textureGrad(t_o1, UV, dx, dy);
		c = mix(c, textureGrad(t_b1, UV, dx, dy).rgb, w1);
		n = mix(n, relief_at(t_n1, UV, dx, dy, orm1.w), w1);
		m = mix(m, vec3(pow(o1.r, orm1.x), o1.g * orm1.y, o1.b * orm1.z), w1);
		h = mix(h, o1.a, w1);
	}
	mediump float w2 = over((1.0 - COLOR.g) * blend2.z, 1.0 - h, blend2.y * 0.12);
	if (w2 > 0.0) {
		mediump vec4 o2 = textureGrad(t_o2, UV, dx, dy);
		c = mix(c, textureGrad(t_b2, UV, dx, dy).rgb, w2);
		n = mix(n, relief_at(t_n2, UV, dx, dy, orm2.w), w2);
		m = mix(m, vec3(pow(o2.r, orm2.x), o2.g * orm2.y, o2.b * orm2.z), w2);
		h = mix(h, o2.a, w2);
	}
#elif defined(PAIR)
	c *= mix(tint.rgb, tint2.rgb, h);
#else
	c *= tint.rgb;
#endif
#ifdef MOSS
	{
		vec2 u = (moss.w > 0.5 ? UV : v_at.xz) * moss.x;
		float lie = TURNED(n, face).y;
		mediump float k = moss_painted > 0.5 ? 1.0 - COLOR.r : smoothstep(moss.y, moss.z, lie);
		vec2 ux = dFdx(u), uy = dFdy(u);
		if (k > 0.1) { // (below that its height never brings it out)
			mediump vec4 g = textureGrad(t_moss, u, ux, uy);
			k = clamp((k * 1.5 + g.a * 0.5 - 0.5 - (1.0 - k) * 0.3) * 2.0, 0.0, 1.0);
			c = mix(c, g.rgb, k);
			n = normalize(mix(n, relief_at(t_moss_n, u, ux, uy, 1.0), k));
			m = mix(m, vec3(1.0, 0.92, 0.0), k);
		}
	}
#endif
#ifdef DIRT
	mediump float laid = 1.0 - COLOR.b;
	vec2 lx = dFdx(UV) * (dirt_k.x * 1.7), ly = dFdy(UV) * (dirt_k.x * 1.7);
	if (laid > 0.004) {
		mediump float g = textureGrad(t_o, UV * dirt_k.x * 1.7 + 0.37, lx, ly).a;
		mediump float d = smoothstep(0.0, dirt_k.y, laid * 1.6 - (1.0 - laid) * g);
		c = mix(c, c * mix(dirt_e.rgb, dirt_c.rgb, smoothstep(0.35, 1.0, d)), d * dirt_k.z);
		m.y = mix(m.y, min(1.0, m.y * dirt_k.w), d * dirt_k.z);
	}
#endif
#ifdef WET
	mediump float w = smoothstep(0.0, 0.15, (1.0 - COLOR.a) * 1.4 - h * 0.4);
	c *= mix(vec3(1.0), wet_c.rgb, w * wet_k.y);
	m.y = mix(m.y, 0.04 + wet_k.x, w * 0.92);
	n = mix(n, vec3(0.0, 0.0, 1.0), w * 0.9);
#endif
	vec3 from = vec3(0.0);
	vec3 wn = TURNED(n, face);
	c = clamp(c, 0.0, 1.0);
	m.y = clamp(m.y, 0.04, 1.0);
#ifdef CLOTH
	m.z = 0.0; // (never metal; and with one that is worked out, light through the leaf and all its own colour were lost)
#else
	m.z = clamp(m.z, 0.0, 1.0);
#endif
#ifdef GLOW
	// (held to what the lighter renderer's short numbers can carry: beyond it they turn to nothing, black)
	vec3 e = texture(t_e, UV).rgb;
	e = lit_sheet ? c * (e.r * glow_tint.rgb + e.g * glow_two.rgb) : e * glow_tint.rgb;
	e = min(e * (min(glow * l_gain, 400.0) * v_room * g_pre), vec3(120.0));
#else
	const vec3 e = vec3(0.0);
#endif
	SHOWN(c, m, 0.5, wn, face, e, c * 0.55)
#ifdef CLOTH
#ifndef OWN
	BACKLIGHT = ALBEDO * 0.55;
#endif
#endif
	SPARKS_TOO
}
#endif
