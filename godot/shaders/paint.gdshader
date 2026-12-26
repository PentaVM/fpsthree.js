// Painted steel, rubber, plastic and wood on things that move (doors, drums,
// cones, crates): wear, grime and grain anchored to the thing itself, wet from the rain.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/map/lamps.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform vec3 color : source_color = vec3(0.5);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform float wear = 0.5;     // chipped to the steel, rust round it
uniform float grime = 0.5;
uniform float wood = 0.0;
uniform bool vcolor = false;
uniform float scale = 1.0;
uniform bool melded = false; // many pieces in one (meld.gd): each one's own space is in CUSTOM0 and 1
global uniform float g_wet;
varying vec3 lp;
varying vec3 ln;
varying float up;
varying vec3 vc;
varying float v_open;
void vertex() {
	lp = melded ? CUSTOM0.xyz : VERTEX;
	ln = melded ? CUSTOM1.xyz : NORMAL;
	vc = COLOR.rgb;
	up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
	v_open = tt_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(MODEL_MATRIX) * NORMAL));
}
// (a block of the noise and of how it leans, read: tools/bake_noise.py)
global uniform sampler3D g_block : filter_linear, repeat_enable;
global uniform sampler3D g_lean : filter_linear, repeat_enable;
mediump float pn(vec3 p) { return textureLod(g_block, p / 16.0, 0.0).g; }
mediump float pf(vec3 p) { return textureLod(g_block, p / 16.0, 0.0).r * 0.76 + textureLod(g_block, p * 0.25625 + 0.37, 0.0).r * 0.24; }
void fragment() {
	vec3 p = lp * scale;
	mediump float high = up, wooden = wood, old = wear;
	mediump vec3 base = vcolor ? pow(vc, vec3(2.2)) : color;
	mediump float big = pf(p * 2.3);
	mediump float fine = pf(p * 17.0);
	mediump float worn = wear > 0.0 ? pf(p * 6.0 + 3.0) * 0.7 : 0.0; // (nothing else asks for it)
	mediump float chips = smoothstep(0.62, 0.70, worn + fine * 0.35) * old;
	mediump float rust = smoothstep(0.50, 0.66, worn + fine * 0.3) * old;
	mediump vec3 c = base * (0.72 + 0.5 * big);
	// grain, knots and gaps darkened by the wet
	mediump float g = 0.5;
	if (wood > 0.0) g = pn(vec3(p.x * 4.0, p.y * 55.0, p.z * 55.0)) * 0.6 + pn(vec3(p.x * 9.0, p.y * 140.0, p.z * 140.0)) * 0.4;
	c = mix(c, base * (0.45 + 0.75 * g) * (0.8 + 0.4 * big), wooden);
	c = mix(c, vec3(0.17, 0.062, 0.025) * (0.6 + fine), rust * (1.0 - wooden));
	c = mix(c, vec3(0.33, 0.32, 0.30), chips * 0.6 * (1.0 - wooden));
	// dirt gathers low and in the big stains
	c *= 1.0 - grime * 0.55 * smoothstep(0.42, 0.72, big + 0.12 * (1.0 - high));
	mediump float bead = 0.0, film = 0.0;
	if (g_wet > 0.0) {
		bead = smoothstep(0.62, 0.74, pn(lp * 260.0)) * g_wet;
		film = g_wet * smoothstep(-0.6, 0.6, high + (pf(p * 5.0) - 0.5));
	}
	ALBEDO = c * mix(1.0, 0.72, film * (0.4 + 0.6 * wooden));
	METALLIC = max(metal * (1.0 - rust), chips * 0.8 * (1.0 - wooden));
	mediump float r = mix(rough, 0.85, rust * (1.0 - wooden));
	ROUGHNESS = mix(clamp(r + (fine - 0.5) * 0.25, 0.05, 1.0), 0.14, film * 0.65 + bead * 0.3);
	mediump vec3 gn = textureLod(g_lean, p * 5.625, 0.0).rgb * 2.0 - 1.0;
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(gn * (0.10 + 0.25 * rust + 0.2 * wooden), 0.0)).xyz);
	AO = v_open;
	AO_LIGHT_AFFECT = 0.0;
	SKYLIGHT
	ROOMS
	LAMPS
	SPARKS
	HAZE
}
