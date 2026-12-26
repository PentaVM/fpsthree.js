// The yard's floor, as ground.js of the web had it: concrete, pavers, asphalt, paint, drains, standing water, rain
// rings, sheet flow, and the wet mirror of the yard. (First made from it by tools/port-ground.py; since then what
// repeats along the yard, its lanes, bays and signs, is folded over and reckoned once.)
shader_type spatial;
render_mode ambient_light_disabled, cull_back;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
uniform sampler2D fields : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D labels : filter_linear_mipmap, repeat_disable;
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform sampler2D mirror_tex : source_color, filter_linear, repeat_disable, hint_default_black;
uniform mat4 mirror_vp;
uniform float mirror_on = 1.0;
global uniform float g_wet;
global uniform float g_rain;
global uniform vec2 g_wind;
varying vec3 vWp;
#define TT_F(q) texture(grain_tex, (q) / 64.0)
#define TT_N(q) texture(grain_tex, (q) / 256.0)
// (the same within a branch: dx, dy of q)
#define TT_FD(q, dx, dy) textureGrad(grain_tex, (q) / 64.0, (dx) / 64.0, (dy) / 64.0)
#define TT_ND(q, dx, dy) textureGrad(grain_tex, (q) / 256.0, (dx) / 256.0, (dy) / 256.0)
vec2 flipv(vec2 u) { return vec2(u.x, 1.0 - u.y); }
global uniform sampler3D g_rings : filter_linear, repeat_enable; // ten cells of them, all they do in a round of time (tools/bake_rain.gd)
mediump vec2 tt_ring(vec2 p) { return g_wet > 0.0 ? textureLod(g_rings, vec3(p / 10.0, TIME * 1.3), 0.0).rg * 2.0 - 1.0 : vec2(0.0); }
mediump vec2 tt_ripples(vec2 p) { return (tt_ring(p) + tt_ring(p * 1.7 + 7.3)) * 0.5; }

// The yard repeats every 27.5 m of its length: a block of bays, 16.14 m, and the lane beside it. (Twice, and a
// block with none.) From the quay to the first of them there are the crane's rails and the trucks' lanes.
//   y  how far into its own block; k  which; quay  before them all
mediump float tt_line(float d, float w) { return 1.0 - smoothstep(w * 0.5 - 0.012, w * 0.5 + 0.012, abs(d)); }
// painted markings: lane edges, centre dashes, bay slots, the aisle box, the quay's edge. Yellow and white.
mediump vec2 tt_markings(vec2 p, float y, float k, bool quay) {
	float ax = abs(p.x);
	if (quay) {
		// the edge's yellow band and the crane rails' safety lines
		float yel = max(step(p.y, -69.0) * step(-70.0, p.y), tt_line(abs(abs(p.y + 51.75) - 15.25) - 0.9, 0.15));
		// truck lanes under the crane, parallel to the quay: dashed white lines 3.8 m apart, solid at the outer edges
		float lane = (p.y + 63.9) / 3.8, n = floor(lane + 0.5);
		float dash = max(step(fract(p.x / 7.0), 0.55), step(n, 0.5) + step(5.5, n));
		return vec2(yel, tt_line((lane - n) * 3.8, 0.14) * dash * step(n, 6.5) * step(-64.2, p.y));
	}
	if (y < 16.34) {
		float row = k > 1.5 ? 2.6833 : 2.69, bx = (ax - 6.2) / 12.8;
		return vec2(0.0, max(tt_line(fract(y / row) * row, 0.1) * step(6.0, ax), tt_line(fract(bx) * 12.8, 0.1) * step(0.0, bx) * step(bx, 6.0)));
	}
	if (k > 1.5) return vec2(0.0);
	if (ax > 6.0) return vec2(tt_line(abs(y - 21.82) - 5.33, 0.15), 0.0);
	// the hatched box where the lanes cross
	vec2 c = vec2(p.x, y - 21.82), a = abs(c);
	float box = max(tt_line(a.x - 4.6, 0.2), tt_line(a.y - 4.2, 0.2)) * step(a.x, 4.7) * step(a.y, 4.3);
	float hatch = tt_line(fract((c.x + c.y) / 1.6) * 1.6 - 0.8, 0.22) * step(a.x, 4.5) * step(a.y, 4.1);
	return vec2(max(box, hatch * 0.9), 0.0);
}
// each bay's name, at both sides of the lane, to be read from it
mediump float tt_labels(vec2 p, float y, float k, vec2 dx, vec2 dy) {
	float side = sign(p.x + 1e-5), i = floor((abs(p.x) - 6.2) / 12.8);
	bool far = y > 21.82;
	float d = far ? 1.0 : -1.0;
	vec2 q = vec2(p.x - side * (12.296 + i * 12.8), y - (far ? 26.0 : 17.64)) * d / vec2(2.6, 1.1) + 0.5;
	if (i < 0.0 || i > 5.0 || k > 1.5 || q.x <= 0.0 || q.x >= 1.0 || q.y <= 0.0 || q.y >= 1.0) return 0.0;
	float cell = (far ? k + 1.0 : k) * 12.0 + (side < 0.0 ? 5.0 - i : 6.0 + i), row = floor(cell / 18.0);
	vec2 per = vec2(d / 46.8, -d / 2.2);
	return textureGrad(labels, vec2((cell - row * 18.0 + q.x) / 18.0, (row + 1.0 - q.y) * 0.5), dx * per, dy * per).a;
}

void vertex() {
	vWp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	mediump vec3 dc = vec3(1.0);
	mediump float tt_rough; mediump vec3 tt_nofs; mediump float tt_puddle; mediump vec2 tt_hit; vec3 tt_refl = vec3(0.0);
{
  vec2 p = vWp.xz, px = dFdx(p), py = dFdy(p);
  vec2 wide = max(abs(px), abs(py));
  bool quay = p.y < -28.2;
  float k = clamp(floor((p.y + 28.2) / 27.5), 0.0, 2.0), y = p.y + 28.0 - 27.5 * k;
  // concrete slabs 6 x 6 m with sawn joints, some replaced with asphalt
  vec2 slab = floor(p / 6.0);
  vec2 sf = fract(p / 6.0) * 6.0;
  mediump float joint = (1.0 - smoothstep(0.0, 0.035, min(min(sf.x, 6.0 - sf.x), min(sf.y, 6.0 - sf.y)))) * clamp(1.5 - max(wide.x, wide.y) * 30.0, 0.0, 1.0);
  mediump float slabTone = tt_hash12(slab);
  // where things are, baked over the whole yard (bakeGroundFields)
  mediump vec4 fld = texture(fields, flipv((p - vec2(-210.0, -70.0)) / vec2(420.0, 150.0)));
  mediump float asphalt = smoothstep(-0.15, 0.15, fld.a - 0.5);
  mediump float grain = TT_F(p * 1.7).r;
  mediump float fine = TT_N(p * 7.0).g;
  mediump vec3 concrete = vec3(0.28, 0.272, 0.256) * mix(0.75, 1.1, slabTone) * mix(0.8, 1.15, grain);
  mediump vec3 asph = vec3(0.085, 0.085, 0.09) * mix(0.75, 1.25, grain) * mix(0.9, 1.1, fine);
  mediump vec3 col = mix(concrete, asph, asphalt);
  col *= 1.0 - joint * 0.55 * (1.0 - asphalt);
  // the stacking areas are paved with heavy-duty concrete
  // blocks (200 x 100 mm, laid in running bond), as most yards are: each
  // block a slightly different grey, sand in the joints, the pattern fading
  // into an even tone with distance
  mediump float pav = step(fract((p.y + 28.8) / 27.5), 0.64509) * step(-28.8, p.y) * step(p.y, 43.9) * step(abs(p.x), 92.0) * step(6.40, abs(p.x));
  // a joint is 8% of a row: fade the pattern before it gets thinner than a
  // pixel, or the rows alias into stripes at the far ground line
  vec2 pfw = wide / vec2(0.2, 0.1);
  mediump float pfade = clamp((0.12 - max(pfw.x, pfw.y)) / 0.07, 0.0, 1.0);
  mediump vec2 own = vec2(0.5);
  mediump float pjoint = 0.0, ptone = 1.0;
  if (pav * pfade > 0.0) { // (no block is told from the next farther off, nor are there any on the lanes)
    vec2 pq = p / vec2(0.2, 0.1);
    pq.x += mod(floor(pq.y), 2.0) * 0.5;
    vec2 pf = fract(pq);
    float pj = min(min(pf.x, 1.0 - pf.x) * 0.2, min(pf.y, 1.0 - pf.y) * 0.1);
    own = tt_hash22(floor(pq));
    pjoint = (1.0 - smoothstep(0.003, 0.008, pj)) * pfade;
    ptone = mix(1.0, mix(0.72, 1.18, own.x), pfade);
  }
  mediump vec3 paver = vec3(0.25, 0.245, 0.232) * ptone * mix(0.8, 1.12, grain);
  paver *= 1.0 - pjoint * 0.45;
  col = mix(col, paver, pav);
  // oil stains, tyre-blackened tracks along the lanes, patch repairs
  mediump float oil = smoothstep(0.62, 0.78, fld.b);
  col *= 1.0 - oil * 0.5;
  mediump float track = k < 1.5 ? 1.0 - smoothstep(0.4, 1.6, abs(abs(y - 21.82) - 2.2)) : 0.0;
  col *= 1.0 - track * 0.3 * (0.6 + 0.4 * grain);
  // paint, worn by tyres
  mediump vec2 mk = tt_markings(p, y, k, quay);
  if (y > 17.0) mk.y = tt_labels(p, y, k, px, py); // (none of them on another mark)
  mediump float yel = 0.0, wht = 0.0;
  if (mk.x + mk.y > 0.0) { // (little of the yard has any)
    mediump float wear = smoothstep(0.45, 0.8, TT_FD(p * 0.9 + 1.0, px * 0.9, py * 0.9).a) * 0.6 + smoothstep(0.6, 0.9, TT_FD(p * 4.0 + 7.0, px * 4.0, py * 4.0).a) * 0.2 + track * 0.4;
    yel = mk.x * (1.0 - wear * 0.8);
    wht = mk.y * (1.0 - wear * 0.8);
  }
  col = mix(col, vec3(0.62, 0.44, 0.06), yel * 0.9);
  col = mix(col, vec3(0.64, 0.64, 0.6), wht * 0.85);
  // crane rails along the quay: a steel head polished by the wheels, set in
  // a groove that holds water
  float rail = abs(abs(p.y + 51.75) - 15.25);
  mediump float groove = 1.0 - smoothstep(0.17, 0.2, rail), head = 1.0 - smoothstep(0.035, 0.045, rail);
  col = mix(col, vec3(0.02), groove * 0.85);
  col = mix(col, vec3(0.3, 0.29, 0.27), head);
  // cast-iron drain grates along the lane edges and across the apron
  vec2 g = quay ? vec2(mod(p.x + 3.0, 18.0) - 9.0, p.y + 52.0) : vec2(mod(p.x + 6.4, 25.6) - 12.8, y - 17.04);
  mediump float grate = step(abs(g.x), 0.5) * step(abs(g.y), quay ? 0.3 : 0.22) * step(k, 1.5), gslot = grate * step(0.45, fract(g.x / 0.05));
  col = mix(col, mix(vec3(0.05, 0.047, 0.043), vec3(0.003), gslot), grate);
  // standing water: low spots, along joints and in the tyre ruts
  // big shallow basins between the drains plus smaller dips, each with an
  // edge you can see
  float low = (fld.r - 0.5) / 3.5 + 0.47 + track * 0.12 + joint * 0.05 - grain * 0.05;
  tt_puddle = smoothstep(0.515, 0.545, low) * g_wet;
  tt_puddle = max(tt_puddle * (1.0 - grate), groove * g_wet * (1.0 - head));
  mediump float damp = g_wet;
  // soaked: water fills the pores and darkens concrete far more than asphalt
  col *= mix(1.0, mix(0.36, 0.7, asphalt * (1.0 - pav)), damp);
  // in a downpour a film of water runs over everything: glossy, but its
  // thickness varies, so the gloss comes in patches
  mediump float film = smoothstep(0.15, 0.55, fld.g);
  // under standing water the ground loses most of its diffuse light
  col *= mix(1.0, 0.45, tt_puddle);
  dc = col;
  mediump float r = mix(0.86, 0.6, asphalt) - fine * 0.08;
  r = mix(r, mix(0.36, 0.09, film), damp);
  // water stands in the sanded joints, so they are as glossy as the faces
  // and only darker; the blocks rock and settle a little, each tilted its
  // own way, which breaks the reflections into a loose mosaic
  r = mix(r, r * 0.8, pjoint * pav);
  r = mix(r, 0.035, tt_puddle);
  r = mix(r, 0.5, (yel + wht) * 0.5 * (1.0 - tt_puddle));
  tt_rough = mix(mix(r, 0.2, head), 0.45, grate * (1.0 - gslot));
  // micro-relief everywhere, rain rings in the water, wind ripples
  // (each asked for only where there is water to show it: a dry yard has none of the three)
  mediump vec2 bump = TT_N(p * 9.0).gb - 0.5;
  mediump vec2 rip = vec2(0.0), wind = vec2(0.0), flow = vec2(0.0);
  if (g_rain > 0.0 && film * damp + tt_puddle > 0.0) rip = (tt_ripples(p * 5.5) + tt_ripples(p.yx * 8.0 + 3.0).yx) * 0.6 * g_rain;
  if (tt_puddle > 0.0) {
    const vec2 u1 = vec2(2.0, 6.0), u2 = vec2(6.0, 2.0);
    wind = vec2(TT_ND(p * u1 - g_wind * TIME * 1.2, px * u1, py * u1).g, TT_ND(p * u2 - g_wind.yx * TIME * 1.2 + 4.0, px * u2, py * u2).b) - 0.5;
  }
  // sheet flow: the film runs toward the drains in wandering threads, and
  // the drops still ring it
  if (g_wet > 0.0) {
    vec2 flowP = vec2(p.x * 1.3 + TT_N(p * 0.7).g * 2.0, p.y * 3.5 - TIME * 1.4);
    flow = TT_N(flowP).gb - 0.5;
  }
  mediump vec2 n2 = mix(bump * 0.12 + (rip * 0.3 + flow * 0.18) * film * damp, rip * 1.2 + wind * 0.06, tt_puddle);
  // impacts: a 3 cm patch throws up a crown of droplets for a frame now and
  // then, which glints wherever a flood catches it; faded out where the
  // patches get smaller than a pixel
  tt_hit = vec2(0.0);
  float gfw = max(wide.x, wide.y);
  if (g_rain > 0.0 && gfw < 0.03) {
  vec2 cellF = floor(p / 0.022);
  float frm = floor(TIME * 30.0);
  mediump float hit = step(0.955, tt_hash13(vec3(cellF, frm)));
  mediump vec2 tilt = (tt_hash22(cellF + frm * 0.37) - 0.5) * 1.5;
  mediump float near = clamp(1.6 - wide.x / 0.022 * 1.2, 0.0, 1.0);
  // only the reflections show them: a crown breaks the mirror for a frame
  tt_hit = tilt * hit * near * damp * g_rain;
  }
  // ripples and rings smaller than a few pixels only alias into glitter
  // where the ground meets the distance: fade them and let the gloss widen
  mediump float nfade = clamp((0.14 - gfw) / 0.08, 0.0, 1.0);
  n2 *= mix(0.2, 1.0, nfade);
  tt_rough = min(1.0, tt_rough + (1.0 - nfade) * 0.08);
  n2 += (own - 0.5) * 0.07 * pav * pfade;
  // looked down on from close by, the stones of the surface stand through the film and the
  // drops keep it in slopes: a flood overhead glares off it as broken sparks, not one ball
  mediump float tt_down = smoothstep(0.2, 0.7, normalize(CAMERA_POSITION_WORLD - vWp).y) * damp;
  if (g_wet > 0.0) {
    mediump vec2 grit = TT_N(p * 23.0).gb + TT_N(p.yx * 57.0 + 0.37).gb - 1.0;
    n2 += (bump * 0.25 + grit * 0.3) * tt_down * nfade * (1.0 - 0.65 * tt_puddle);
  }
  tt_rough = max(tt_rough, 0.3 * g_rain * tt_down);
  tt_nofs = vec3(n2.x, 0.0, n2.y);
}
	ALBEDO = dc;
	ROUGHNESS = tt_rough;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tt_nofs, 0.0)).xyz);
	if (mirror_on > 0.5) {
  // the mirror: offset by the surface normal, blurred and stretched
  // vertically as roughness rises, like lights on wet tarmac
  vec4 mc = mirror_vp * vec4(vWp, 1.0);
  vec2 uv = mc.xy / mc.w * 0.5 + 0.5; uv.y = 1.0 - uv.y;
  // (looked down on, the same ripple throws the reflection much further aside)
  mediump float steep = smoothstep(0.3, 0.8, normalize(CAMERA_POSITION_WORLD - vWp).y);
  uv += (tt_nofs.xz * vec2(0.05, 0.16) + tt_hit * vec2(0.01, 0.025)) * mix(vec2(1.0), vec2(3.0, 1.5), steep);
  // rain hammering a puddle never leaves a clean mirror: over a 1/30 s
  // exposure the rings average into the same vertical smear as wet concrete
  mediump float rr = max(tt_rough, tt_puddle * g_rain * 0.2);
  vec3 refl = vec3(0.0);
  // wet tarmac smears each light into a long vertical streak, broken up by
  // the surface texture
  float stretch = 0.05 + rr * 0.5;
  mediump float brk = 0.6 + 0.8 * TT_N(vWp.xz * vec2(3.0, 0.8)).g;
  // from above, a lamp's own glare on the water comes from its light (the sparks it strikes
  // on the wet stones): its picture here is held down, or it would be there twice, as a ball
  float most = exp(mix(6.0, -1.2, steep)) * g_pre;
  vec2 one = vec2(0.0, -stretch * brk / 9.0), to = uv - one * 3.15;
  if (steep > 0.02) {
    for (int i = 0; i < 10; i++) {
      vec3 c = textureLod(mirror_tex, to, 0.0).rgb;
      refl += c * min(1.0, most / max(max(c.r, c.g), max(c.b, 1e-5)));
      to += one;
    }
  } else {
    for (int i = 0; i < 10; i++) {
      refl += textureLod(mirror_tex, to, 0.0).rgb;
      to += one;
    }
  }
  refl *= 0.1;
  // wind ripples cut each streak into short bright dashes that crawl
  // (lamps; a whole sky over it is only stirred)
  refl *= mix(0.35 + 1.3 * smoothstep(0.3, 0.75, TT_N(vWp.xz * vec2(1.6, 7.0) + vec2(0.0, TIME * 1.7)).b), 1.0, 0.8 * g_day.w);
  refl = max(refl, vec3(0.0));
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  tt_refl = refl * inside * mix(0.35, 1.0, g_wet) * (mc.w > 0.0 ? 1.0 : 0.0);
}
	// the mirror stands in for the sky's reflection: weighted as a wet
	// surface's (Schlick, water's F0) and its gloss
	mediump float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	mediump float fr = 0.02 + 0.98 * pow(1.0 - nv, 5.0);
	mediump float gloss = 1.0 - smoothstep(0.1, 0.9, tt_rough);
	// (the web's floor under it, for the lights far off; from above, water gives back what it does: little)
	EMISSION = tt_refl * mix(fr, 1.0, 0.25 * (1.0 - g_day.w) * (1.0 - smoothstep(0.35, 0.8, nv))) * mix(0.25, 1.0, gloss);
	RADIANCE = vec4(0.0, 0.0, 0.0, 1.0); // (not the sky's as well)
	AO = tt_open(vWp, vec3(0.0, 1.0, 0.0));
	SPECULAR = 0.35;
	if (mirror_on < 0.5 && g_wet > 0.5) { SKYLIGHT } // (no mirror: the sky shines on the water in its place)
	else { SKYLIGHT_DULL }
	SPARKS
	HAZE
}
