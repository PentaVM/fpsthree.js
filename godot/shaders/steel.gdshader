// Weathered painted steel (structures.js steelMaterial): rust streaks and
// blotches in world space, grime, wet sheen.
shader_type spatial;
render_mode ambient_light_disabled, cull_back;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform vec3 color : source_color = vec3(1.0);
uniform float rough = 0.55;
uniform float metal = 0.2;
uniform bool has_map = false;
uniform bool map_flip = true;
uniform sampler2D map : source_color, filter_linear_mipmap_anisotropic;
global uniform float g_wet;
uniform bool melded = false; // many colours in one piece (tools/lit.gd): each point has its own
varying flat vec3 v_col;
varying flat vec2 v_mr;
varying vec3 wp;
varying vec3 nw;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nw = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_col = color;
	v_mr = vec2(metal, rough);
	if (melded) {
		v_col = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
		v_mr = UV;
	}
}
void fragment() {
	// the exported colours are linear already (three.js working space)
	mediump vec3 base = v_col;
	float a = 1.0;
	if (has_map) {
		mediump vec4 t = texture(map, map_flip ? vec2(UV.x, 1.0 - UV.y) : UV);
		base *= t.rgb;
	}
	mediump float wet = g_wet;
	vec3 an = abs(nw);
	vec2 p = an.y > 0.6 ? wp.xz : (an.x > an.z ? wp.zy : wp.xy);
	mediump float streak = smoothstep(0.55, 0.9, tt_fbm(vec2(p.x * 3.0, p.y * 0.25)));
	mediump float blotch = smoothstep(0.6, 0.85, tt_fbm(p * 1.5 + 3.0));
	mediump float rust = max(streak * 0.55, blotch * 0.7);
	mediump vec3 rustCol = mix(vec3(0.09, 0.035, 0.015), vec3(0.3, 0.12, 0.045), tt_fbm3(p * 6.0));
	base = mix(base, rustCol, rust * 0.7);
	base *= mix(0.75, 1.05, tt_fbm3(p * 0.7)) * mix(1.0, 0.8, wet);
	mediump float r = mix(v_mr.y, 0.85, rust * 0.6);
	ALBEDO = base;
	ROUGHNESS = mix(r, r * 0.55, wet);
	METALLIC = v_mr.x;
	AO = tt_open(wp, nw);
	SKYLIGHT
	SPARKS
	HAZE
}
