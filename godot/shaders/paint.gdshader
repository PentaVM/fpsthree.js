// Painted steel, rubber, plastic and wood on things that move (doors, drums,
// cones, crates): wear, grime and grain anchored to the thing itself, wet from the rain.
shader_type spatial;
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
void vertex() {
	lp = melded ? CUSTOM0.xyz : VERTEX;
	ln = melded ? CUSTOM1.xyz : NORMAL;
	vc = COLOR.rgb;
	up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
}
float ph(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float pn(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(ph(i), ph(i + vec3(1, 0, 0)), f.x), mix(ph(i + vec3(0, 1, 0)), ph(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(ph(i + vec3(0, 0, 1)), ph(i + vec3(1, 0, 1)), f.x), mix(ph(i + vec3(0, 1, 1)), ph(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float pf(vec3 p) { return pn(p) * 0.5 + pn(p * 2.03) * 0.26 + pn(p * 4.1) * 0.15 + pn(p * 8.2) * 0.09; }
void fragment() {
	vec3 p = lp * scale;
	vec3 base = vcolor ? pow(vc, vec3(2.2)) : color;
	float big = pf(p * 2.3);
	float fine = pf(p * 17.0);
	float chips = smoothstep(0.62, 0.70, pf(p * 6.0 + 3.0) * 0.7 + fine * 0.35) * wear;
	float rust = smoothstep(0.50, 0.66, pf(p * 6.0 + 3.0) * 0.7 + fine * 0.3) * wear;
	vec3 c = base * (0.72 + 0.5 * big);
	// grain, knots and gaps darkened by the wet
	float g = pn(vec3(p.x * 4.0, p.y * 55.0, p.z * 55.0)) * 0.6 + pn(vec3(p.x * 9.0, p.y * 140.0, p.z * 140.0)) * 0.4;
	c = mix(c, base * (0.45 + 0.75 * g) * (0.8 + 0.4 * big), wood);
	c = mix(c, vec3(0.17, 0.062, 0.025) * (0.6 + fine), rust * (1.0 - wood));
	c = mix(c, vec3(0.33, 0.32, 0.30), chips * 0.6 * (1.0 - wood));
	// dirt gathers low and in the big stains
	c *= 1.0 - grime * 0.55 * smoothstep(0.42, 0.72, big + 0.12 * (1.0 - up));
	float bead = smoothstep(0.62, 0.74, pn(lp * 260.0)) * g_wet;
	float film = g_wet * smoothstep(-0.6, 0.6, up + (pf(p * 5.0) - 0.5));
	ALBEDO = c * mix(1.0, 0.72, film * (0.4 + 0.6 * wood));
	METALLIC = max(metal * (1.0 - rust), chips * 0.8 * (1.0 - wood));
	float r = mix(rough, 0.85, rust * (1.0 - wood));
	ROUGHNESS = mix(clamp(r + (fine - 0.5) * 0.25, 0.05, 1.0), 0.14, film * 0.65 + bead * 0.3);
	float e = 0.004;
	vec3 gn = vec3(pn((p + vec3(e, 0, 0)) * 90.0) - pn((p - vec3(e, 0, 0)) * 90.0), pn((p + vec3(0, e, 0)) * 90.0) - pn((p - vec3(0, e, 0)) * 90.0), pn((p + vec3(0, 0, e)) * 90.0) - pn((p - vec3(0, 0, e)) * 90.0));
	NORMAL = normalize(NORMAL - (VIEW_MATRIX * MODEL_MATRIX * vec4(gn * (0.10 + 0.25 * rust + 0.2 * wood), 0.0)).xyz);
	AO = 1.0;
}
