// What gear.gdshader (held in the first person: HELD) and worn.gdshader (in the world), and the same two with both
// sides drawn (gear_both, worn_both), are made of.
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
global uniform float g_wet;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#define BURLEY
#include "res://shaders/map/lamps.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform float studio = 0.0;   // on the arsenal's turntable: a light of its own
global uniform float g_camo;
global uniform vec4 g_camo_a : source_color;
global uniform vec4 g_camo_b : source_color;
global uniform vec4 g_camo_c : source_color;
global uniform float g_camo_metal;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_ao = false;
uniform bool has_normal = false;
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform vec3 emission = vec3(0.0);
instance uniform float fill = 0.0; // the operator's bounce card (character.js withFill): the player's own body reads
uniform bool camo = false;
uniform bool cloth = false;   // the wet sits on its texture, not in its (moving) space
uniform bool knit = false;    // a plain glove: a weave and a grip of its own
#ifdef HELD
uniform float vm_fov = 0.0;   // the first person's own lens (degrees), 0 for the world's
uniform vec4 cut = vec4(0.0); // eyepiece in view space, and its radius (0: no cut)
#endif
varying vec3 lp;
varying float upw;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
#define vn(p) tt_noise3(p)
varying float v_open;
void vertex() {
	lp = VERTEX * length(MODEL_MATRIX[0].xyz);
	upw = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
	v_open = studio > 0.5 ? 1.0 : tt_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(MODEL_MATRIX) * NORMAL));
#ifdef HELD
	if (vm_fov > 0.0 && !IN_SHADOW_PASS) {
		Z_CLIP_SCALE = 0.12;
		float flip = sign(PROJECTION_MATRIX[1][1]);
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = flip / tan(vm_fov * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
	}
#endif
}
vec3 beads(vec3 p, float cell, float t, out float m) {
	vec3 q = p / cell;
	vec3 i = floor(q), f = fract(q) - 0.5;
	float r = h(i);
	if (r < 0.6) { m = 0.0; return vec3(0.0); } // (no bead in this cell: six in ten have none)
	vec3 o = (vec3(h(i + 3.1), h(i + 7.7), h(i + 11.3)) - 0.5) * 0.5;
	float life = fract(t * (0.12 + r * 0.2) + r * 17.0);
	float rad = 0.36 * (0.35 + 0.65 * h(i + 1.3)) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.75, 1.0, life));
	vec3 d = f - o;
	float l = length(d);
	m = rad > 0.02 ? 1.0 - smoothstep(rad * 0.55, rad, l) : 0.0;
	return d / max(rad, 0.02) * m;
}
void fragment() {
#ifdef HELD
	if (cut.w > 0.0) {
		vec2 a = VERTEX.xy / -VERTEX.z - cut.xy / -cut.z;
		if (VERTEX.z < cut.z - 0.0005 && dot(a, a) < cut.w * cut.w / (cut.z * cut.z)) discard;
	}
#endif
	mediump vec4 t = texture(albedo_tex, UV) * albedo;
	mediump vec3 orm = texture(orm_tex, UV).rgb;
	mediump float rough = orm.g * roughness, metal = orm.b * metallic;
	mediump vec3 col = t.rgb;
	mediump vec3 nm = vec3(0.5, 0.5, 1.0);
	if (has_normal) nm = texture(normal_tex, UV).rgb;
	if (knit) {
		// (threads crossing, a coarser grain over them, dark in the seams)
		vec2 w = UV * vec2(260.0, 260.0);
		float over = step(0.5, fract((floor(w.x) + floor(w.y)) * 0.5));
		vec2 c = fract(w) - 0.5;
		mediump float thread = mix(1.0 - 4.0 * c.x * c.x, 1.0 - 4.0 * c.y * c.y, over);
		mediump float here = vn(vec3(UV * 38.0, 1.0));
		mediump float grain = here * 0.6 + vn(vec3(UV * 120.0, 5.0)) * 0.4;
		mediump float fade = 1.0 - smoothstep(0.25, 1.2, fwidth(w.x));
		col *= mix(1.0, 0.62 + 0.5 * thread, fade) * (0.72 + 0.5 * grain);
		nm.xy += mix(vec2(c.x, 0.0), vec2(0.0, c.y), over) * -0.55 * fade;
		nm.xy += (vec2(vn(vec3(UV * 38.0 + vec2(0.03, 0.0), 1.0)), vn(vec3(UV * 38.0 + vec2(0.0, 0.03), 1.0))) - here) * 1.6;
		rough = clamp(rough * (0.8 + 0.3 * grain), 0.0, 1.0);
	}
	if (camo && g_camo > 0.5) {
		vec3 q = lp * 17.0;
		float a = vn(q) * 0.65 + vn(q * 2.3 + 7.0) * 0.35;
		mediump vec3 paint = g_camo_a.rgb;
		if (a >= 0.4) paint = vn(q * 1.7 + 19.0) < 0.5 ? g_camo_b.rgb : g_camo_c.rgb;
		col = paint * min(1.3, 0.85 + 1.4 * dot(col, vec3(0.3, 0.59, 0.11)));
		metal = mix(metal * 0.4, 1.0, g_camo_metal);
		rough = mix(rough, 0.42, g_camo_metal * 0.6);
	}
	// ---- wet: a film that darkens and smooths, and beads that run
	mediump float wet = g_wet;
	float d = length(VERTEX);
	mediump float near = 1.0 - smoothstep(3.0, 9.0, d);
	mediump float up = clamp(upw * 0.5 + 0.5, 0.0, 1.0);
	mediump float film = wet * mix(0.45, 1.0, up);
	mediump float porous = (1.0 - metal) * smoothstep(0.35, 0.9, rough);
	col *= mix(1.0, 0.62, film * porous);
	rough = mix(rough, cloth ? rough * 0.72 : max(0.12, rough * 0.55), film);
	vec3 n = NORMAL;
	if (near > 0.0 && g_wet > 0.0) {
		float m1, m2;
		vec3 p = cloth ? vec3(UV * 6.0, 0.004) : lp;
		vec3 b1 = beads(p, 0.0085, TIME, m1);
		vec3 b2 = beads(p * vec3(1.0, 0.45, 1.0) + vec3(0.0, cloth ? 0.0 : TIME * 0.02, 0.0), 0.014, TIME * 0.7, m2);
		mediump float m = max(m1, m2) * near * g_wet * mix(0.35, 1.0, up) * (cloth ? 0.55 : 1.0);
		mediump vec3 bump = (b1 + b2 * 0.7) * near;
		if (cloth) nm.xy += bump.xy * vec2(0.12, -0.12);
		else n = normalize(n + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz / max(length(MODEL_MATRIX[0].xyz), 1e-4) * 0.5 * g_wet);
		rough = mix(rough, 0.05, m);
		metal = mix(metal, metal * 0.7, m);
	}
	NORMAL = n;
	// (as the engine leans it by the picture, here already: the sky's light asks for it)
	nm.xy = nm.xy * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * nm.x + BINORMAL * nm.y + n * sqrt(max(0.0, 1.0 - dot(nm.xy, nm.xy))));
	ALBEDO = col;
#ifdef CLEAR
	ALPHA = t.a;
#endif
	METALLIC = metal;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	SPECULAR = mix(0.5, 0.2, g_day.w * (1.0 - wet)); // (a dry, dull finish under the sun)
	AO = v_open;
	AO_LIGHT_AFFECT = 0.0;
	if (has_ao) { AO = orm.r * v_open; AO_LIGHT_AFFECT = 0.3 * (1.0 - g_day.w); }
	EMISSION = (emission + col * fill * (0.35 + 0.65 * clamp(dot(NORMAL, VIEW), 0.0, 1.0))) * mix(g_pre, 1.0, studio);
	if (studio < 0.5) { SKYLIGHT }
	ROOMS
	LAMPS
	SPARKS
	if (studio < 0.5) { HAZE } else { FOG = vec4(0.0); }
}
