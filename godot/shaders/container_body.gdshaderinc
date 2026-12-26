// The container paint, rust, lettering, rivulets and shader corrugation, as boxes.js of the web had them.
// (First made from it by tools/port-container.py; since then what does not change from one frame to the next is
// read, not worked out: tools/bake_wear.py.) Include after defining TT_DETAILED and TT_REEFER.
render_mode ambient_light_disabled, cull_back;
#include "res://shaders/noise.gdshaderinc"
#include "res://shaders/day.gdshaderinc"
global uniform float g_pre;
#include "res://shaders/haze.gdshaderinc"
#include "res://shaders/spark.gdshaderinc"
#include "res://shaders/skylight.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float len = 12.192;
global uniform float g_wet;
// a wall's years, on a sheet of 16 x 4 m that each box has moved its own way
global uniform sampler2D g_wear_a : filter_linear_mipmap, repeat_enable; // faded, pits, up from the ground, the frames' rust
global uniform sampler2D g_wear_b : filter_linear_mipmap, repeat_enable; // streaks, grime, the rust's colour, worn letters
global uniform sampler3D g_ribs : filter_linear, repeat_enable; // how a pixel of a corrugated wall leans: where, how wide, seen from where
varying vec3 vLoc;
varying vec3 vNl;
varying vec4 vInfo;
varying float vPart;
varying vec3 vTx;
varying vec3 vTy;
varying vec3 vTz;
varying vec3 vPaint;

void vertex() {
	vLoc = VERTEX; vNl = NORMAL; vInfo = INSTANCE_CUSTOM; vPart = CUSTOM0.x; vPaint = COLOR.rgb;
	vTx = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vTy = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vTz = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
}
void fragment() {
	mediump vec3 dc = vPaint;
	mediump float tt_rough; mediump vec3 tt_nofs; mediump float tt_ao;
{
  float seed = vInfo.x;
  mediump vec3 n = vNl;
  bool side = abs(n.z) > 0.5;
  bool endF = abs(n.x) > 0.5;
  bool top = n.y > 0.5;
  // face coordinates in metres
  float u = side ? (n.z > 0.0 ? vLoc.x : -vLoc.x) : (endF ? (n.x > 0.0 ? -vLoc.z : vLoc.z) : vLoc.x);
  float v = top ? vLoc.z : vLoc.y;
  mediump float vh = v, part = vPart, wet = g_wet, old = vInfo.z;
  vec2 fp = vec2(u, v) + seed * 37.0;
  mediump vec3 paint = dc;
  // fade and repaint patches
  vec2 wp = vec2(u, v) / vec2(16.0, 4.0) + fract(seed * vec2(7.31, 3.77));
  mediump vec4 wa = texture(g_wear_a, wp, -0.5), wb = texture(g_wear_b, wp, -0.5);
  mediump float fade = wa.r;
  paint *= mix(0.82, 1.12, fade);
  mediump float patchN = tt_hash12(floor(fp * vec2(0.45, 0.9)));
  paint *= patchN > 0.94 ? mix(0.93, 1.05, (patchN - 0.94) / 0.06) : 1.0;
  // rust: streaks hanging from the top rail, corrosion along the bottom,
  // pitting on frames and castings
  mediump float hTop = 2.6 - vh;
  mediump float streak = wb.r * (smoothstep(2.4, 0.2, hTop) * 0.8 + 0.2);
  mediump float bottom = smoothstep(0.55, 0.0, vh) * wa.b;
#if TT_DETAILED == 1 || TT_REEFER == 1
  mediump float pits = smoothstep(0.66, 0.8, tt_fbm(fp * 7.0)); // (these are seen from close by)
#else
  mediump float pits = wa.g;
#endif
  mediump float rust = max(max(streak * 0.75, bottom), pits * (part < 0.5 ? 0.22 : 0.6)) * mix(0.35, 1.0, old);
  if (part > 0.5 && part < 1.5) rust = max(rust, wa.a * 0.9);
  if (part > 3.5) rust = max(rust, 0.7);
  mediump vec3 rustCol = mix(vec3(0.075, 0.032, 0.016), vec3(0.32, 0.12, 0.04), wb.b);
  // grime: rain-washed dirt runs down from ledges, darker near the ground
  mediump float grime = wb.g * 0.35 + smoothstep(1.2, 0.0, vh) * 0.25;
  mediump vec3 col = mix(paint, rustCol, clamp(rust, 0.0, 1.0));
  col *= 1.0 - grime * 0.55;
  // dirt and wear gather at every edge: rails, corner posts, castings, so
  // each box reads as its own box in a stack
  if (side) {
    mediump float edgeD = min(min(vh, 2.896 - vh), len * 0.5 - abs(vLoc.x));
    col *= mix(0.5, 1.0, smoothstep(0.0, 0.22, edgeD));
  }
  if (part > 2.5 && part < 3.5) col = mix(vec3(0.05, 0.05, 0.05), rustCol, 0.5 + 0.5 * pits);
  // lettering: the line's name on the sides, the ISO code by the doors, and on them its data and the name again,
  // small. No two of them meet, so there is one place to read at most.
  mediump float ink = 0.0; mediump vec3 inkCol = vec3(0.0);
  vec4 at = vec4(0.0); // where the piece begins on the wall, and its size
  vec4 on = vec4(0.0); // where on the sheet, and its size there
  if (side && part < 0.5) {
    if (v < 2.01) {
      at = vec4(-4.3, 0.78, 8.6, 1.22);
      on = vec4(0.0, vInfo.y * 120.0, 2048.0, vInfo.y >= 0.0 ? 120.0 : 0.0);
    } else {
      at = vec4(n.z > 0.0 ? len * 0.5 - 1.9 : -len * 0.5 + 0.45, 2.02, 1.45, 0.42);
      on = vec4(mod(vInfo.w, 8.0) * 256.0, 720.0 + floor(vInfo.w / 8.0) * 76.0, 256.0, 76.0);
    }
  } else if (endF && n.x > 0.0 && part > 1.5 && part < 2.5) {
    if (u < 0.0) {
      at = vec4(-1.05, 2.05, 0.95, 0.22);
      on = vec4(573.44, vInfo.y * 120.0 + 18.0, 901.12, vInfo.y >= 0.0 ? 84.0 : 0.0);
    } else if (v > 2.0) {
      at = vec4(0.1, 2.12, 1.0, 0.3);
      on = vec4(mod(vInfo.w, 8.0) * 256.0, 720.0 + floor(vInfo.w / 8.0) * 76.0, 256.0, 76.0);
    } else {
      at = vec4(0.1, 1.38, 0.85, 0.42);
      on = vec4(mod(vInfo.w, 8.0) * 256.0, 1024.0 + floor(mod(vInfo.w, 16.0) / 8.0) * 128.0, 256.0, 128.0);
    }
  }
  if (on.w > 0.0) {
    vec2 q = (vec2(u, v) - at.xy) / at.zw;
    if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
      vec2 per = on.zw / (at.zw * vec2(2048.0, 1280.0));
      mediump vec4 a = textureGrad(atlas, (on.xy + vec2(q.x, 1.0 - q.y) * on.zw) / vec2(2048.0, 1280.0), dFdx(vec2(u, -v)) * per, dFdy(vec2(u, -v)) * per);
      ink = a.a; inkCol = a.rgb;
    }
  }
  ink *= 1.0 - wb.a * 0.7;
  ink *= 1.0 - rust * 0.8;
  col = mix(col, inkCol * mix(0.75, 0.95, fade), ink);
  dc = col;
  // wetness: wet paint, rivulets running down the walls
  mediump float riv = 0.0;
  mediump float bead = 0.0;
  if (!top && g_wet > 0.0) {
    float lane = floor(u * 9.0), across = u * 9.0 - lane - 0.5;
    float down = v * 1.6 + TIME * (0.6 + 1.4 * fract(lane * 0.618 + seed * 5.3)), cell = floor(down), f = down - cell;
    mediump float run = textureLod(g_cells, (vec2(lane * 7.0, cell + f * f * (3.0 - 2.0 * f)) + 0.5) / 256.0, 0.0).r;
    riv = smoothstep(0.62, 0.8, run) * (1.0 - smoothstep(0.0, 0.22, abs(across) * 2.0 - 0.6)) * wet;
    bead = across;
  }
  tt_rough = mix(mix(0.62, 0.2, wet), 0.1, riv);
  tt_rough = mix(tt_rough, 0.8, rust * 0.6);
  tt_rough = mix(tt_rough, 0.5, ink * 0.3);
  dc *= mix(1.0, 0.78, wet * (1.0 - rust * 0.5));
  // shader corrugation for the plain distant boxes
  tt_nofs = vec3(0.0);
#if TT_REEFER == 1
  // reefer: flat white skin with fine shallow ribs and panel seams, a
  // machinery grille at one end and plain doors with four bars at the other
  if (side) {
    float q = vLoc.x / 0.1;
    mediump float aa = clamp(1.0 - fwidth(q) * 1.0 * 1.6, 0.0, 1.0);
    mediump float rib = sin(q * 6.2832);
    tt_nofs += vTx * rib * 0.1 * aa * (n.z > 0.0 ? 1.0 : -1.0);
    mediump float seam = 1.0 - smoothstep(0.0, 0.015, abs(fract(vLoc.x / 1.52 + 0.5) - 0.5) * 1.52);
    dc *= 1.0 - seam * 0.3;
    tt_rough *= 0.8;
  }
  if (endF && n.x < 0.0) {
    float gx = abs(vLoc.z), gy = vLoc.y;
    mediump float inside = step(gx, 1.05) * step(0.32, gy) * step(gy, 2.4);
    mediump float slat = smoothstep(0.3, 0.5, abs(fract(gy / 0.07) - 0.5) * 2.0);
    mediump vec3 grille = mix(vec3(0.03), vec3(0.11, 0.115, 0.12), slat);
    // the control box and its little window, lower left
    mediump float box = step(abs(vLoc.z + 0.55), 0.32) * step(abs(gy - 1.0), 0.26);
    grille = mix(grille, vec3(0.16, 0.17, 0.17), box);
    dc = mix(dc, grille, inside);
    tt_nofs += vTy * (slat - 0.5) * 0.5 * inside * (1.0 - box);
    tt_rough = mix(tt_rough, 0.55, inside);
  }
  if (endF && n.x > 0.0) {
    mediump float bars = 0.0;
    for (int k = 0; k < 4; k++) {
      float bx = -0.92 + float(k) * 0.61 + (k > 1 ? 0.0 : 0.0);
      bars = max(bars, 1.0 - smoothstep(0.018, 0.03, abs(vLoc.z - bx)));
    }
    mediump float mid = 1.0 - smoothstep(0.004, 0.012, abs(vLoc.z));
    dc = mix(dc, vec3(0.18, 0.18, 0.17), max(bars * 0.85, mid));
    tt_nofs += vTz * (bars > 0.1 ? 0.25 : 0.0);
  }
#elif TT_DETAILED == 0
  if (part < 0.5 && (side || (endF && n.x < 0.0))) {
    // The modelled wall's corrugation, on a flat panel: same place, same
    // profile, and seen the way the real one is. Looking along a wall you
    // see the slopes that face you and little of the rest, which is most of
    // how a corrugated wall is lit at night; a bump that ignored that would
    // make a box change brightness the moment it traded its real corrugation
    // for this one. g_ribs averages what is visible across the pixel, so
    // the ribs fade into their true mean far away instead of shimmering.
    mediump vec3 ttT = side ? vTx : vTz;
    mediump vec3 ttN = side ? vTz * (n.z > 0.0 ? 1.0 : -1.0) : -vTx;
    mediump vec3 ttV = VIEW;
    float drift = -dot(ttV, ttT) / max(dot(ttV, ttN), 0.04);
    float x0 = side ? vLoc.x + len * 0.5 - 0.16 : vLoc.z + 1.059;
    tt_nofs += ttT * textureLod(g_ribs, vec3(x0 / 0.278, (0.5 + clamp(2.0 * log2(fwidth(x0) * 1.25 / 0.004), 0.0, 16.0)) / 17.0,
        (0.5 + clamp((drift + 3.9) / 7.8, 0.0, 1.0) * 23.0) / 24.0), 0.0).r * 2.0 - ttT;
  }
  if (endF && n.x > 0.0 && part > 1.5 && part < 2.5) {
    // far doors: the four locking bars and the three ribs of each leaf
    float bz = abs(vLoc.z), ry = vLoc.y - 0.655;
    mediump float bars = 1.0 - smoothstep(0.02, 0.035, min(abs(bz - 0.86), abs(bz - 0.32)));
    mediump float ribs = 1.0 - smoothstep(0.03, 0.045, abs(ry - clamp(floor(ry / 0.67 + 0.5), 0.0, 2.0) * 0.67));
    dc *= 1.0 - ribs * 0.18;
    dc = mix(dc, mix(vec3(0.05), rustCol, 0.5 + 0.5 * pits), bars * 0.9);
  }
#endif
  // door leaves are corrugated too, with vertical ribs
  if (part > 1.5 && part < 2.5 && endF) {
    float ph = fract(u / 0.24);
    mediump float s2 = (ph > 0.2 && ph < 0.45) ? -1.0 : ((ph > 0.7 && ph < 0.95) ? 1.0 : 0.0);
    tt_nofs += vTz * s2 * 0.35;
  }
  // dents
  vec2 dp = fp * 1.3, di = floor(dp), df = dp - di;
  mediump vec2 dent = textureLod(g_cells, (di + df * df * (3.0 - 2.0 * df) + 0.5) / 256.0, 0.0).rg - 0.5;
  tt_nofs += vTx * (dent.x * 0.12 + bead * riv * 0.6) + vTy * (dent.y * 0.12);
  tt_ao = side ? mix(0.75, 1.0, smoothstep(0.0, 0.6, vh)) : 1.0;
}
	ALBEDO = dc;
	ROUGHNESS = tt_rough;
	METALLIC = 0.0;
	NORMAL = normalize(NORMAL + tt_nofs);
	AO = tt_ao * tt_open((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(INV_VIEW_MATRIX) * NORMAL);
	AO_LIGHT_AFFECT = 0.0;
	SKYLIGHT
	SPARKS
	HAZE
}
