// uniforms {"tMirror":{"tex":"tex9"},"tLabels":{"tex":"tex10"},"tFields":{"tex":"tex11"},"tGrain":{"tex":"tex12"},"uTexMatrix":[-0.4993198265228926,-0.5211761879676021,-0.9995895057545937,-0.9995495221743637,0.01662498892589232,-0.698267059140306,0.029996700070498507,0.02999550020249569,0.40189745358063106,0.0034214657232251476,0.0010113211279097352,0.001011280675064619,21.845128831661373,19.87124703705169,39.970825221376245,40.02922638836739],"uTime":8.8535,"uWet":0.955,"uRain":0.9622743020188641,"uWind":[0.48299323594930205,1.3353342405657174],"uMirrorRes":[1,1],"uFoot":1,"uBias":0,"tMastCookie":{"tex":"tex2"},"uMastTan":2.427266361400223,"tGnd0":{"tex":"tex13"},"tGnd1":{"tex":"tex14"},"tGnd2":{"tex":"tex15"},"tFvAir":{"tex":"tex1"},"uFvLite":0}
// defines {}
// VS
#include <common>
varying vec4 vFvClip;
varying vec3 vWp; varying vec4 vMirror; uniform mat4 uTexMatrix;
//----
#include <begin_vertex>
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
vWp = (modelMatrix * vec4(transformed, 1.0)).xyz; vMirror = uTexMatrix * vec4(vWp, 1.0);
//----
#include <project_vertex>
vFvClip = gl_Position;
//----
#include <shadowmap_vertex>
//----
#include <fog_vertex>
//----
#include <color_fragment>
//----
#include <map_fragment>
//----
#include <roughnessmap_fragment>
//----
#include <metalnessmap_fragment>
//----
#include <normal_fragment_begin>
//----
#include <normal_fragment_maps>
//----
#include <emissivemap_fragment>
//----
#include <aomap_fragment>
//----
#include <lights_fragment_begin>
//----
#include <lights_fragment_maps>
//----
#include <lights_fragment_end>
//----
#include <opaque_fragment>
//----
#include <tonemapping_fragment>
//----
#include <fog_fragment>
//----
#include <dithering_fragment>
// FS
#include <common>

#ifdef TONE_MAPPING
uniform sampler2D tFvAir;
uniform float uFvLite;
varying vec4 vFvClip;
// rgb: the light the air between the eye and this point sends to the eye;
// a: how much of what lies behind that air shows through it
vec4 fv_air() { return texture2D(tFvAir, vFvClip.xy / vFvClip.w * 0.5 + 0.5); }
#endif

uniform sampler2D tMirror; uniform float uTime; uniform float uWet; uniform float uRain; uniform vec2 uWind; uniform vec2 uMirrorRes;
uniform sampler2D tFields; uniform sampler2D tGrain; uniform float uFoot; uniform float uBias;
varying vec3 vWp; varying vec4 vMirror;
// the repeating tile (bakeGrain): fractal noise 64 cells across in r and a,
// plain noise 256 cells across in g and b
#define TT_F(q) texture2D(tGrain, (q) / 64.0, uBias)
#define TT_N(q) texture2D(tGrain, (q) / 256.0, uBias)

float tt_hash12(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
vec2 tt_hash22(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}
float tt_hash13(vec3 p3) {
  p3 = fract(p3 * 0.1031);
  p3 += dot(p3, p3.zyx + 31.32);
  return fract((p3.x + p3.y) * p3.z);
}
float tt_noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(tt_hash12(i), tt_hash12(i + vec2(1, 0)), u.x),
             mix(tt_hash12(i + vec2(0, 1)), tt_hash12(i + vec2(1, 1)), u.x), u.y);
}
float tt_noise3(vec3 p) {
  vec3 i = floor(p), f = fract(p);
  vec3 u = f * f * (3.0 - 2.0 * f);
  float a = mix(mix(tt_hash13(i), tt_hash13(i + vec3(1,0,0)), u.x),
                mix(tt_hash13(i + vec3(0,1,0)), tt_hash13(i + vec3(1,1,0)), u.x), u.y);
  float b = mix(mix(tt_hash13(i + vec3(0,0,1)), tt_hash13(i + vec3(1,0,1)), u.x),
                mix(tt_hash13(i + vec3(0,1,1)), tt_hash13(i + vec3(1,1,1)), u.x), u.y);
  return mix(a, b, u.z);
}
float tt_fbm(vec2 p) {
  float s = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) { s += a * tt_noise(p); p = p * 2.03 + 17.1; a *= 0.5; }
  return s;
}
float tt_fbm3(vec2 p) {
  float s = 0.0, a = 0.5;
  for (int i = 0; i < 3; i++) { s += a * tt_noise(p); p = p * 2.07 + 11.3; a *= 0.5; }
  return s;
}


vec2 tt_ripples(vec2 p, float t) {
  vec2 acc = vec2(0.0);
  for (int layer = 0; layer < 2; layer++) {
    float sc = layer == 0 ? 1.0 : 1.7;
    vec2 q = p * sc + float(layer) * 7.3;
    vec2 cell = floor(q);
    for (int j = -1; j <= 1; j++)
    for (int i = -1; i <= 1; i++) {
      vec2 c = cell + vec2(float(i), float(j));
      vec2 h = tt_hash22(c);
      float phase = fract(t * 1.3 + h.x * 7.0);
      vec2 d = q - (c + h);
      float r = length(d);
      float ring = phase * 1.1;
      float w = exp(-pow((r - ring) * 9.0, 2.0)) * (1.0 - phase) * (1.0 - phase);
      acc += (r > 1e-4 ? d / r : vec2(0.0)) * w * sin((r - ring) * 40.0);
    }
  }
  return acc * 0.5;
}


// painted markings: lane edges, centre dashes, bay slots and the aisle box
float tt_line(float d, float w) { return 1.0 - smoothstep(w * 0.5 - 0.012, w * 0.5 + 0.012, abs(d)); }
vec4 tt_markings(vec2 p) {
  float yel = 0.0, wht = 0.0;
  
  if (p.y > -11.86 && p.y < -0.50 && abs(p.x) > 6.00) {
    yel = max(yel, tt_line(p.y - -11.51, 0.15));
    yel = max(yel, tt_line(p.y - -0.85, 0.15));
  }
  if (p.y > 15.64 && p.y < 27.00 && abs(p.x) > 6.00) {
    yel = max(yel, tt_line(p.y - 15.99, 0.15));
    yel = max(yel, tt_line(p.y - 26.65, 0.15));
  }
  
  if (p.y > -28.00 - 0.2 && p.y < -11.86 + 0.2) {
    float r = (p.y - -28.00) / 2.6900;
    wht = max(wht, tt_line((fract(r) - 0.0) * 2.6900, 0.1) * step(6.00, abs(p.x)));
    float bx = (abs(p.x) - 6.20) / 12.8;
    wht = max(wht, tt_line(fract(bx) * 12.8 - 0.0, 0.1) * step(0.0, bx) * step(bx, 6.0));
  }
  if (p.y > -0.50 - 0.2 && p.y < 15.64 + 0.2) {
    float r = (p.y - -0.50) / 2.6900;
    wht = max(wht, tt_line((fract(r) - 0.0) * 2.6900, 0.1) * step(6.00, abs(p.x)));
    float bx = (abs(p.x) - 6.20) / 12.8;
    wht = max(wht, tt_line(fract(bx) * 12.8 - 0.0, 0.1) * step(0.0, bx) * step(bx, 6.0));
  }
  if (p.y > 27.00 - 0.2 && p.y < 43.10 + 0.2) {
    float r = (p.y - 27.00) / 2.6833;
    wht = max(wht, tt_line((fract(r) - 0.0) * 2.6833, 0.1) * step(6.00, abs(p.x)));
    float bx = (abs(p.x) - 6.20) / 12.8;
    wht = max(wht, tt_line(fract(bx) * 12.8 - 0.0, 0.1) * step(0.0, bx) * step(bx, 6.0));
  }
  // aisle hatch box at the lane crossings
  
  if (abs(p.x) < 6.00 && p.y > -11.86 && p.y < -0.50) {
    vec2 c = p - vec2(0.0, -6.18);
    float box = max(tt_line(abs(c.x) - 4.6, 0.2), tt_line(abs(c.y) - 4.2, 0.2)) * step(abs(c.x), 4.7) * step(abs(c.y), 4.3);
    float hatch = tt_line(fract((c.x + c.y) / 1.6) * 1.6 - 0.8, 0.22) * step(abs(c.x), 4.5) * step(abs(c.y), 4.1);
    yel = max(yel, max(box, hatch * 0.9));
  }
  if (abs(p.x) < 6.00 && p.y > 15.64 && p.y < 27.00) {
    vec2 c = p - vec2(0.0, 21.32);
    float box = max(tt_line(abs(c.x) - 4.6, 0.2), tt_line(abs(c.y) - 4.2, 0.2)) * step(abs(c.x), 4.7) * step(abs(c.y), 4.3);
    float hatch = tt_line(fract((c.x + c.y) / 1.6) * 1.6 - 0.8, 0.22) * step(abs(c.x), 4.5) * step(abs(c.y), 4.1);
    yel = max(yel, max(box, hatch * 0.9));
  }
  // quay: yellow edge band and the crane rails' safety lines
  yel = max(yel, step(p.y, -69.0) * step(-70.0, p.y));
  yel = max(yel, tt_line(p.y + 67.0 + 0.9, 0.15) + tt_line(p.y + 67.0 - 0.9, 0.15));
  // truck lanes under the crane, parallel to the quay: dashed white lines
  // 3.8 m apart, solid at the outer edges
  if (p.y > -64.2 && p.y < -39.9) {
    float lane = (p.y + 63.9) / 3.8;
    float k = floor(lane + 0.5);
    float dash = step(fract(p.x / 7.0), 0.55);
    float solid = step(k, 0.5) + step(5.5, k);
    wht = max(wht, tt_line((lane - k) * 3.8, 0.14) * max(dash, solid) * step(k, 6.5));
  }
  yel = max(yel, tt_line(p.y + 36.5 + 0.9, 0.15) + tt_line(p.y + 36.5 - 0.9, 0.15));
  return vec4(yel, wht, 0.0, 0.0);
}


uniform sampler2D tLabels;
float tt_labels(vec2 p) {
  float ink = 0.0;
  float side = p.x < 0.0 ? -1.0 : 1.0;
  float i = floor((abs(p.x) - 6.20) / 12.8);
  if (i < 0.0 || i > 5.0) return 0.0;
  float cx = side * (6.20 + i * 12.8 + 6.096);
  float bay = side < 0.0 ? 6.0 - i : 7.0 + i;
  {
    float zc = -11.86 + 1.0 * 1.5;
    float v = (p.y - zc) * -1.0 / 1.1 + 0.5;
    float u = (p.x - cx) * -1.0 / 2.6 + 0.5;
    if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
      float cell = 0.0 * 12.0 + bay - 1.0;
      vec2 a = vec2(mod(cell, 18.0), floor(cell / 18.0));
      ink = max(ink, texture2D(tLabels, vec2((a.x + u) / 18.0, (a.y + 1.0 - v) * 0.5), uBias).a);
    }
  }
  {
    float zc = -0.50 + -1.0 * 1.5;
    float v = (p.y - zc) * 1.0 / 1.1 + 0.5;
    float u = (p.x - cx) * 1.0 / 2.6 + 0.5;
    if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
      float cell = 1.0 * 12.0 + bay - 1.0;
      vec2 a = vec2(mod(cell, 18.0), floor(cell / 18.0));
      ink = max(ink, texture2D(tLabels, vec2((a.x + u) / 18.0, (a.y + 1.0 - v) * 0.5), uBias).a);
    }
  }
  {
    float zc = 15.64 + 1.0 * 1.5;
    float v = (p.y - zc) * -1.0 / 1.1 + 0.5;
    float u = (p.x - cx) * -1.0 / 2.6 + 0.5;
    if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
      float cell = 1.0 * 12.0 + bay - 1.0;
      vec2 a = vec2(mod(cell, 18.0), floor(cell / 18.0));
      ink = max(ink, texture2D(tLabels, vec2((a.x + u) / 18.0, (a.y + 1.0 - v) * 0.5), uBias).a);
    }
  }
  {
    float zc = 27.00 + -1.0 * 1.5;
    float v = (p.y - zc) * 1.0 / 1.1 + 0.5;
    float u = (p.x - cx) * 1.0 / 2.6 + 0.5;
    if (u > 0.0 && u < 1.0 && v > 0.0 && v < 1.0) {
      float cell = 2.0 * 12.0 + bay - 1.0;
      vec2 a = vec2(mod(cell, 18.0), floor(cell / 18.0));
      ink = max(ink, texture2D(tLabels, vec2((a.x + u) / 18.0, (a.y + 1.0 - v) * 0.5), uBias).a);
    }
  }
  return ink;
}

float tt_rough; vec3 tt_nofs; float tt_puddle; vec2 tt_hit;
//----
#include <begin_vertex>
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
//----
#include <project_vertex>
//----
#include <shadowmap_vertex>
//----
#include <fog_vertex>
//----
#include <color_fragment>
{
  vec2 p = vWp.xz;
  // concrete slabs 6 x 6 m with sawn joints, some replaced with asphalt
  vec2 slab = floor(p / 6.0);
  vec2 sf = fract(p / 6.0) * 6.0;
  float joint = (1.0 - smoothstep(0.0, 0.035, min(min(sf.x, 6.0 - sf.x), min(sf.y, 6.0 - sf.y)))) * clamp(1.5 - max(fwidth(p.x), fwidth(p.y)) * uFoot * 30.0, 0.0, 1.0);
  float slabTone = tt_hash12(slab);
  // where things are, baked over the whole yard (bakeGroundFields)
  vec4 fld = texture2D(tFields, (p - vec2(-210.0, -70.0)) / vec2(420.0, 150.0));
  float asphalt = smoothstep(0.545, 0.56, (fld.a - 0.5) / 20.0 + 0.5525);
  float grain = TT_F(p * 1.7).r;
  float fine = TT_N(p * 7.0).g;
  vec3 concrete = vec3(0.28, 0.272, 0.256) * mix(0.75, 1.1, slabTone) * mix(0.8, 1.15, grain);
  vec3 asph = vec3(0.085, 0.085, 0.09) * mix(0.75, 1.25, grain) * mix(0.9, 1.1, fine);
  vec3 col = mix(concrete, asph, asphalt);
  col *= 1.0 - joint * 0.55 * (1.0 - asphalt);
  // the stacking areas are paved with heavy-duty concrete
  // blocks (200 x 100 mm, laid in running bond), as most yards are: each
  // block a slightly different grey, sand in the joints, the pattern fading
  // into an even tone with distance
  float pav = 0.0;
  pav = max(pav, step(-28.80, p.y) * step(p.y, -11.06));
  pav = max(pav, step(-1.30, p.y) * step(p.y, 16.44));
  pav = max(pav, step(26.20, p.y) * step(p.y, 43.90));
  pav *= step(abs(p.x), 92.0) * step(6.40, abs(p.x));
  vec2 pq = p / vec2(0.2, 0.1);
  pq.x += mod(floor(pq.y), 2.0) * 0.5;
  vec2 pc = floor(pq), pf = fract(pq);
  float pj = min(min(pf.x, 1.0 - pf.x) * 0.2, min(pf.y, 1.0 - pf.y) * 0.1);
  // a joint is 8% of a row: fade the pattern before it gets thinner than a
  // pixel, or the rows alias into stripes at the far ground line
  vec2 pfw = fwidth(pq) * uFoot;
  float pfade = clamp((0.12 - max(pfw.x, pfw.y)) / 0.07, 0.0, 1.0);
  float pjoint = (1.0 - smoothstep(0.003, 0.008, pj)) * pfade;
  float ptone = mix(1.0, mix(0.72, 1.18, tt_hash12(pc)), pfade);
  vec3 paver = vec3(0.25, 0.245, 0.232) * ptone * mix(0.8, 1.12, grain);
  paver *= 1.0 - pjoint * 0.45;
  col = mix(col, paver, pav);
  // oil stains, tyre-blackened tracks along the lanes, patch repairs
  float oil = smoothstep(0.62, 0.78, fld.b);
  col *= 1.0 - oil * 0.5;
  float track = 0.0;
  track = max(track, 1.0 - smoothstep(0.4, 1.6, abs(abs(p.y - -6.18) - 2.2)));
  track = max(track, 1.0 - smoothstep(0.4, 1.6, abs(abs(p.y - 21.32) - 2.2)));
  col *= 1.0 - track * 0.3 * (0.6 + 0.4 * grain);
  // paint, worn by tyres
  vec4 mk = tt_markings(p);
  mk.y = max(mk.y, tt_labels(p));
  float wear = smoothstep(0.45, 0.8, TT_F(p * 0.9 + 1.0).a) * 0.6 + smoothstep(0.6, 0.9, TT_F(p * 4.0 + 7.0).a) * 0.2 + track * 0.4;
  float yel = mk.x * (1.0 - wear * 0.8), wht = mk.y * (1.0 - wear * 0.8);
  col = mix(col, vec3(0.62, 0.44, 0.06), yel * 0.9);
  col = mix(col, vec3(0.64, 0.64, 0.6), wht * 0.85);
  // crane rails along the quay: a steel head polished by the wheels, set in
  // a groove that holds water
  float groove = 0.0, head = 0.0;
  groove = max(groove, 1.0 - smoothstep(0.17, 0.2, abs(p.y - (-67.00))));
  head = max(head, 1.0 - smoothstep(0.035, 0.045, abs(p.y - (-67.00))));
  groove = max(groove, 1.0 - smoothstep(0.17, 0.2, abs(p.y - (-36.50))));
  head = max(head, 1.0 - smoothstep(0.035, 0.045, abs(p.y - (-36.50))));
  col = mix(col, vec3(0.02), groove * 0.85);
  col = mix(col, vec3(0.3, 0.29, 0.27), head);
  // cast-iron drain grates along the lane edges and across the apron
  float grate = 0.0; float gslot = 0.0;
  { vec2 g = vec2(mod(p.x + 6.4, 25.6) - 12.8, p.y - -10.96); float in1 = step(abs(g.x), 0.5) * step(abs(g.y), 0.22); grate = max(grate, in1); gslot = max(gslot, in1 * step(0.45, fract(g.x / 0.05))); }
  { vec2 g = vec2(mod(p.x + 6.4, 25.6) - 12.8, p.y - 16.54); float in1 = step(abs(g.x), 0.5) * step(abs(g.y), 0.22); grate = max(grate, in1); gslot = max(gslot, in1 * step(0.45, fract(g.x / 0.05))); }
  { vec2 g = vec2(mod(p.x + 3.0, 18.0) - 9.0, p.y + 52.0); float in1 = step(abs(g.x), 0.5) * step(abs(g.y), 0.3); grate = max(grate, in1); gslot = max(gslot, in1 * step(0.45, fract(g.x / 0.05))); }
  col = mix(col, mix(vec3(0.05, 0.047, 0.043), vec3(0.003), gslot), grate);
  // standing water: low spots, along joints and in the tyre ruts
  // big shallow basins between the drains plus smaller dips, each with an
  // edge you can see
  float low = (fld.r - 0.5) / 3.5 + 0.47 + track * 0.12 + joint * 0.05 - grain * 0.05;
  tt_puddle = smoothstep(0.515, 0.545, low) * uWet;
  tt_puddle = max(tt_puddle * (1.0 - grate), groove * uWet * (1.0 - head));
  float damp = uWet;
  // soaked: water fills the pores and darkens concrete far more than asphalt
  col *= mix(1.0, mix(0.36, 0.7, asphalt * (1.0 - pav)), damp);
  // in a downpour a film of water runs over everything: glossy, but its
  // thickness varies, so the gloss comes in patches
  float film = smoothstep(0.15, 0.55, fld.g);
  // under standing water the ground loses most of its diffuse light
  col *= mix(1.0, 0.45, tt_puddle);
  diffuseColor.rgb = col;
  float r = mix(0.86, 0.6, asphalt) - fine * 0.08;
  r = mix(r, mix(0.36, 0.09, film), damp);
  // water stands in the sanded joints, so they are as glossy as the faces
  // and only darker; the blocks rock and settle a little, each tilted its
  // own way, which breaks the reflections into a loose mosaic
  r = mix(r, r * 0.8, pjoint * pav);
  r = mix(r, 0.035, tt_puddle);
  r = mix(r, 0.5, (yel + wht) * 0.5 * (1.0 - tt_puddle));
  tt_rough = mix(mix(r, 0.2, head), 0.45, grate * (1.0 - gslot));
  // micro-relief everywhere, rain rings in the water, wind ripples
#ifdef TONE_MAPPING
  // (a headset's lightest levels leave the rain rings out: glsl.js uFvLite)
  vec2 rip = uFvLite > 0.5 ? vec2(0.0) : (tt_ripples(p * 5.5, uTime) + tt_ripples(p * 8.0 + 3.0, uTime * 1.13)) * 0.6 * uRain;
#else
  vec2 rip = (tt_ripples(p * 5.5, uTime) + tt_ripples(p * 8.0 + 3.0, uTime * 1.13)) * 0.6 * uRain;
#endif
  vec2 wind = vec2(TT_N(p * vec2(2.0, 6.0) - uWind * uTime * 1.2).g, TT_N(p * vec2(6.0, 2.0) - uWind.yx * uTime * 1.2 + 4.0).b) - 0.5;
  vec2 bump = TT_N(p * 9.0).gb - 0.5;
  // sheet flow: the film runs toward the drains in wandering threads, and
  // the drops still ring it
  vec2 flowP = vec2(p.x * 1.3 + TT_N(p * 0.7).g * 2.0, p.y * 3.5 - uTime * 1.4);
  vec2 flow = TT_N(flowP).gb - 0.5;
  vec2 n2 = mix(bump * 0.12 + (rip * 0.3 + flow * 0.18) * film * damp, rip * 1.2 + wind * 0.06, tt_puddle);
  // impacts: a 3 cm patch throws up a crown of droplets for a frame now and
  // then, which glints wherever a flood catches it; faded out where the
  // patches get smaller than a pixel
  vec2 cellF = floor(p / 0.022);
  float frm = floor(uTime * 30.0);
  float hit = step(0.955, tt_hash13(vec3(cellF, frm)));
  vec2 tilt = (tt_hash22(cellF + frm * 0.37) - 0.5) * 1.5;
  float near = clamp(1.6 - fwidth(p.x / 0.022) * 1.2, 0.0, 1.0);
  // only the reflections show them: a crown breaks the mirror for a frame
  tt_hit = tilt * hit * near * damp * uRain;
  // ripples and rings smaller than a few pixels only alias into glitter
  // where the ground meets the distance: fade them and let the gloss widen
  float gfw = max(fwidth(p.x), fwidth(p.y));
  float nfade = clamp((0.14 - gfw) / 0.08, 0.0, 1.0);
  n2 *= mix(0.2, 1.0, nfade);
  tt_rough = min(1.0, tt_rough + (1.0 - nfade) * 0.08);
  n2 += (tt_hash22(pc) - 0.5) * 0.07 * pav * pfade;
  tt_nofs = vec3(n2.x, 0.0, n2.y);
}
//----
#include <map_fragment>
//----
float roughnessFactor = tt_rough;
//----
#include <metalnessmap_fragment>
//----
#include <normal_fragment_begin>
//----
#include <normal_fragment_maps>
 normal = normalize(normal + (viewMatrix * vec4(tt_nofs, 0.0)).xyz);
//----
#include <emissivemap_fragment>
//----
#include <aomap_fragment>
//----

vec3 geometryPosition = - vViewPosition;
vec3 geometryNormal = normal;
vec3 geometryViewDir = ( isOrthographic ) ? vec3( 0, 0, 1 ) : normalize( vViewPosition );
vec3 geometryClearcoatNormal = vec3( 0.0 );
#ifdef USE_CLEARCOAT
	geometryClearcoatNormal = clearcoatNormal;
#endif
#ifdef USE_IRIDESCENCE
	float dotNVi = saturate( dot( normal, geometryViewDir ) );
	if ( material.iridescenceThickness == 0.0 ) {
		material.iridescence = 0.0;
	} else {
		material.iridescence = saturate( material.iridescence );
	}
	if ( material.iridescence > 0.0 ) {
		vec3 iridescenceFresnelDielectric = evalIridescence( 1.0, material.iridescenceIOR, dotNVi, material.iridescenceThickness, material.specularColor );
		vec3 iridescenceFresnelMetallic = evalIridescence( 1.0, material.iridescenceIOR, dotNVi, material.iridescenceThickness, material.diffuseColor );
		material.iridescenceFresnel = mix( iridescenceFresnelDielectric, iridescenceFresnelMetallic, material.metalness );
		material.iridescenceF0Dielectric = Schlick_to_F0( iridescenceFresnelDielectric, 1.0, dotNVi );
		material.iridescenceF0Metallic = Schlick_to_F0( iridescenceFresnelMetallic, 1.0, dotNVi );
	}
#endif
#ifdef STANDARD
	float dotNVms = saturate( dot( geometryNormal, geometryViewDir ) );
	material.dfg = texture2D( dfgLUT, vec2( material.roughness, dotNVms ) ).rg;
	#if ( NUM_SUN_LIGHTS > 0 || NUM_DIR_LIGHTS > 0 || NUM_POINT_LIGHTS > 0 || NUM_SPOT_LIGHTS > 0 )
		float EssMs = material.dfg.x + material.dfg.y;
		material.multiScatteringCompensation = 1.0 + material.specularColorBlended * ( 1.0 / EssMs - 1.0 );
	#endif
#endif
IncidentLight directLight;
vec3 ttWp = ((vec4(geometryPosition, 1.0) - viewMatrix[3]) * viewMatrix).xyz;
vec3 ttWn = normalize((vec4(geometryNormal, 0.0) * viewMatrix).xyz);
vec2 ttUv = (ttWp.xz - vec2(-128.00, -72.00)) / vec2(256.00, 144.00);
float ttIn = step(0.0, ttUv.x) * step(ttUv.x, 1.0) * step(0.0, ttUv.y) * step(ttUv.y, 1.0);
// what the maps hold is the share of each lamp head that is hidden
vec4 ttA = 1.0 - texture2D(tGnd0, ttUv) * ttIn;
vec4 ttB = 1.0 - texture2D(tGnd1, ttUv) * ttIn;
vec4 ttC = 1.0 - texture2D(tGnd2, ttUv) * ttIn;
float ttSky = ttC.b;
#if ( NUM_POINT_LIGHTS > 0 ) && defined( RE_Direct )
	PointLight pointLight;
	#if defined( USE_SHADOWMAP ) && NUM_POINT_LIGHT_SHADOWS > 0
	PointLightShadow pointLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_POINT_LIGHTS; i ++ ) {
		pointLight = pointLights[ i ];
		getPointLightInfo( pointLight, geometryPosition, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_POINT_LIGHT_SHADOWS ) && ( defined( SHADOWMAP_TYPE_PCF ) || defined( SHADOWMAP_TYPE_BASIC ) )
		pointLightShadow = pointLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getPointShadow( pointShadowMap[ i ], pointLightShadow.shadowMapSize, pointLightShadow.shadowIntensity, pointLightShadow.shadowBias, pointLightShadow.shadowRadius, vPointShadowCoord[ i ], pointLightShadow.shadowCameraNear, pointLightShadow.shadowCameraFar ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_SPOT_LIGHTS > 0 ) && defined( RE_Direct )
	SpotLight spotLight;
	vec4 spotColor;
	vec3 spotLightCoord;
	bool inSpotLightMap;
	#if defined( USE_SHADOWMAP ) && NUM_SPOT_LIGHT_SHADOWS > 0
	SpotLightShadow spotLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_SPOT_LIGHTS; i ++ ) {
		spotLight = spotLights[ i ];
		getSpotLightInfo( spotLight, geometryPosition, directLight );
if (directLight.visible && dot(geometryNormal, directLight.direction) > 0.0) {
  vec3 ttL = ((vec4(spotLight.position, 1.0) - viewMatrix[3]) * viewMatrix).xyz;
  int ttCh = uTtChan[ i ];
  directLight.color *= tt_cookie(ttWp - ttL, spotLight.coneCos, -(vec4(spotLight.direction, 0.0) * viewMatrix).xyz)
    * (ttCh < 4 ? ttA[ttCh] : (ttCh < 8 ? ttB[ttCh - 4] : ttC[ttCh - 8]));
}
		#if ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS_WITH_MAPS )
		#define SPOT_LIGHT_MAP_INDEX UNROLLED_LOOP_INDEX
		#elif ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS )
		#define SPOT_LIGHT_MAP_INDEX NUM_SPOT_LIGHT_MAPS
		#else
		#define SPOT_LIGHT_MAP_INDEX ( UNROLLED_LOOP_INDEX - NUM_SPOT_LIGHT_SHADOWS + NUM_SPOT_LIGHT_SHADOWS_WITH_MAPS )
		#endif
		#if ( SPOT_LIGHT_MAP_INDEX < NUM_SPOT_LIGHT_MAPS )
			spotLightCoord = vSpotLightCoord[ i ].xyz / vSpotLightCoord[ i ].w;
			inSpotLightMap = all( lessThan( abs( spotLightCoord * 2. - 1. ), vec3( 1.0 ) ) );
			spotColor = texture2D( spotLightMap[ SPOT_LIGHT_MAP_INDEX ], spotLightCoord.xy );
			directLight.color = inSpotLightMap ? directLight.color * spotColor.rgb : directLight.color;
		#endif
		#undef SPOT_LIGHT_MAP_INDEX
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_SPOT_LIGHT_SHADOWS )
		spotLightShadow = spotLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getShadow( spotShadowMap[ i ], spotLightShadow.shadowMapSize, spotLightShadow.shadowIntensity, spotLightShadow.shadowBias, spotLightShadow.shadowRadius, vSpotLightCoord[ i ] ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_SUN_LIGHTS > 0 ) && defined( RE_Direct )
	SunLight sunLight;
	#if defined( USE_SHADOWMAP ) && NUM_SUN_LIGHT_SHADOWS > 0
	SunLightShadow sunLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_SUN_LIGHTS; i ++ ) {
		sunLight = sunLights[ i ];
		getSunLightInfo( sunLight, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_SUN_LIGHT_SHADOWS )
		sunLightShadow = sunLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getSunShadow( sunShadowMap[ i ], sunLightShadow, UNROLLED_LOOP_INDEX ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_DIR_LIGHTS > 0 ) && defined( RE_Direct )
	DirectionalLight directionalLight;
	#if defined( USE_SHADOWMAP ) && NUM_DIR_LIGHT_SHADOWS > 0
	DirectionalLightShadow directionalLightShadow;
	#endif
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_DIR_LIGHTS; i ++ ) {
		directionalLight = directionalLights[ i ];
		getDirectionalLightInfo( directionalLight, directLight );
		#if defined( USE_SHADOWMAP ) && ( UNROLLED_LOOP_INDEX < NUM_DIR_LIGHT_SHADOWS )
		directionalLightShadow = directionalLightShadows[ i ];
		directLight.color *= ( directLight.visible && receiveShadow ) ? getShadow( directionalShadowMap[ i ], directionalLightShadow.shadowMapSize, directionalLightShadow.shadowIntensity, directionalLightShadow.shadowBias, directionalLightShadow.shadowRadius, vDirectionalShadowCoord[ i ] ) : 1.0;
		#endif
		if ( directLight.color.r + directLight.color.g + directLight.color.b > 0.0 && dot( geometryNormal, directLight.direction ) > 0.0 ) RE_Direct( directLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if ( NUM_RECT_AREA_LIGHTS > 0 ) && defined( RE_Direct_RectArea )
	RectAreaLight rectAreaLight;
	#pragma unroll_loop_start
	for ( int i = 0; i < NUM_RECT_AREA_LIGHTS; i ++ ) {
		rectAreaLight = rectAreaLights[ i ];
		RE_Direct_RectArea( rectAreaLight, geometryPosition, geometryNormal, geometryViewDir, geometryClearcoatNormal, material, reflectedLight );
	}
	#pragma unroll_loop_end
#endif
#if defined( RE_IndirectDiffuse )
	vec3 iblIrradiance = vec3( 0.0 );
	vec3 irradiance = getAmbientLightIrradiance( ambientLightColor );
	#if defined( USE_LIGHT_PROBES )
		irradiance += getLightProbeIrradiance( lightProbe, geometryNormal );
	#endif
	#if ( NUM_HEMI_LIGHTS > 0 )
		#pragma unroll_loop_start
		for ( int i = 0; i < NUM_HEMI_LIGHTS; i ++ ) {
			irradiance += getHemisphereLightIrradiance( hemisphereLights[ i ], geometryNormal );
		}
		#pragma unroll_loop_end
	#endif
	#ifdef USE_LIGHT_PROBES_GRID
		vec3 probeWorldPos = ( ( vec4( geometryPosition, 1.0 ) - viewMatrix[ 3 ] ) * viewMatrix ).xyz;
		vec3 probeWorldNormal = transformNormalByInverseViewMatrix( geometryNormal, viewMatrix );
		irradiance += getLightProbeGridIrradiance( probeWorldPos, probeWorldNormal );
	#endif
#endif
#if defined( RE_IndirectSpecular )
	vec3 radiance = vec3( 0.0 );
	vec3 clearcoatRadiance = vec3( 0.0 );
#endif
#if defined( RE_IndirectDiffuse )
  irradiance *= ttSky * ttSky * ttSky;
#endif
//----
#include <lights_fragment_maps>
#if defined( RE_IndirectSpecular )
  radiance *= mix(0.15, 1.0, ttSky);
#endif
#if defined( RE_IndirectDiffuse )
  iblIrradiance *= ttSky * ttSky * 0.22;
#endif
{
  // the mirror: offset by the surface normal, blurred and stretched
  // vertically as roughness rises, like lights on wet tarmac
  vec2 uv = vMirror.xy / vMirror.w;
  uv += tt_nofs.xz * vec2(0.05, 0.16) + tt_hit * vec2(0.01, 0.025);
  // rain hammering a puddle never leaves a clean mirror: over a 1/30 s
  // exposure the rings average into the same vertical smear as wet concrete
  float rr = max(tt_rough, tt_puddle * uRain * 0.2);
  float lod = clamp(log2(1.0 + rr * 10.0), 0.0, 5.0);
  vec3 refl = vec3(0.0);
  // wet tarmac smears each light into a long vertical streak, broken up by
  // the surface texture
  float stretch = 0.05 + rr * 0.5;
  float brk = 0.6 + 0.8 * TT_N(vWp.xz * vec2(3.0, 0.8)).g;
#ifdef TONE_MAPPING
  // (four looks at a headset's lightest levels: glsl.js uFvLite)
  int fvTaps = uFvLite > 0.5 ? 4 : 10;
  for (int i = 0; i < 10; i++) {
    if (i >= fvTaps) break;
    float o = (float(i) / float(fvTaps - 1) - 0.35) * stretch * brk;
    refl += textureLod(tMirror, uv + vec2(0.0, o), lod).rgb;
  }
  refl /= float(fvTaps);
#else
  for (int i = 0; i < 10; i++) {
    float o = (float(i) / 9.0 - 0.35) * stretch * brk;
    refl += textureLod(tMirror, uv + vec2(0.0, o), lod).rgb;
  }
  refl /= 10.0;
#endif
  // wind ripples cut each streak into short bright dashes that crawl
  refl *= 0.35 + 1.3 * smoothstep(0.3, 0.75, TT_N(vWp.xz * vec2(1.6, 7.0) + vec2(0.0, uTime * 1.7)).b);
  refl = max(refl, vec3(0.0));
  float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
  radiance = mix(radiance, refl, inside * mix(0.35, 1.0, uWet));
}
//----
#include <lights_fragment_end>
//----
#include <opaque_fragment>
//----

#ifdef TONE_MAPPING
  { vec4 fvA = fv_air(); gl_FragColor.rgb = gl_FragColor.rgb * fvA.a + fvA.rgb; }
#endif

#include <tonemapping_fragment>
//----
#include <fog_fragment>
//----
#include <dithering_fragment>