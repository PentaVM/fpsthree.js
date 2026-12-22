// uniforms {"tAtlas":{"tex":"tex4"},"uTime":8.8535,"uWet":0.955,"uLen":12.192,"uFoot":1,"uBias":0,"tMastCookie":{"tex":"tex2"},"uMastTan":2.427266361400223,"tHM":{"tex":"tex5"},"tCeil0":{"tex":"tex6"},"tCeil1":{"tex":"tex7"},"tCeil2":{"tex":"tex8"},"tFvAir":{"tex":"tex1"},"uFvLite":0}
// defines {"TT_DETAILED":0,"TT_REEFER":1}
// VS
#include <common>
varying vec4 vFvClip;
attribute float aPart; attribute vec4 aInfo;
varying vec3 vLoc; varying vec3 vNl; varying vec4 vInfo; varying float vPart;
varying vec3 vTx; varying vec3 vTy; varying vec3 vTz; varying vec3 vWp;
//----
#include <begin_vertex>
vLoc = position; vNl = normal; vInfo = aInfo; vPart = aPart;
mat3 ttIm = mat3(instanceMatrix);
vTx = normalize(normalMatrix * (ttIm * vec3(1.0, 0.0, 0.0)));
vTy = normalize(normalMatrix * (ttIm * vec3(0.0, 1.0, 0.0)));
vTz = normalize(normalMatrix * (ttIm * vec3(0.0, 0.0, 1.0)));
vWp = (modelMatrix * instanceMatrix * vec4(position, 1.0)).xyz;
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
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

uniform sampler2D tAtlas; uniform float uTime; uniform float uWet; uniform float uLen; uniform float uFoot; uniform float uBias;
varying vec3 vLoc; varying vec3 vNl; varying vec4 vInfo; varying float vPart;
varying vec3 vTx; varying vec3 vTy; varying vec3 vTz; varying vec3 vWp;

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


vec2 tt_corrG(float r, float ld, float lu) {
  float d = clamp(r - 0.07200, 0.0, ld);
  float u = clamp(r - (0.27800 - lu), 0.0, lu);
  return vec2(0.47332 * d + -0.46257 * u, (r - d - u) + 0.88089 * d + 0.88658 * u);
}
vec2 tt_corrF(float x, float ld, float lu) {
  float k = floor(x / 0.27800);
  return k * tt_corrG(0.27800, ld, lu) + tt_corrG(x - k * 0.27800, ld, lu);
}
vec2 tt_corr(float x, float w, float drift) {
  float ld = clamp(0.06700 - drift * 0.03600, 0.0, 0.20600);
  float lu = clamp(0.06900 + drift * 0.03600, 0.0, 0.20600);
  return (tt_corrF(x + 0.5 * w, ld, lu) - tt_corrF(x - 0.5 * w, ld, lu)) / w;
}
float tt_rough; vec3 tt_nofs; float tt_ao;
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
  float seed = vInfo.x;
  vec3 n = vNl;
  bool side = abs(n.z) > 0.5;
  bool endF = abs(n.x) > 0.5;
  bool top = n.y > 0.5;
  // face coordinates in metres
  float u = side ? (n.z > 0.0 ? vLoc.x : -vLoc.x) : (endF ? (n.x > 0.0 ? -vLoc.z : vLoc.z) : vLoc.x);
  float v = top ? vLoc.z : vLoc.y;
  vec2 fp = vec2(u, v) + seed * 37.0;
  vec3 paint = diffuseColor.rgb;
  // fade and repaint patches
  float fade = tt_fbm3(fp * vec2(0.18, 0.5));
  paint *= mix(0.82, 1.12, fade);
  float patchN = tt_hash12(floor(fp * vec2(0.45, 0.9)));
  paint *= patchN > 0.94 ? mix(0.93, 1.05, tt_hash12(floor(fp * vec2(0.45, 0.9)) + 3.1)) : 1.0;
  // rust: streaks hanging from the top rail, corrosion along the bottom,
  // pitting on frames and castings
  float hTop = 2.6 - v;
  float streak = smoothstep(0.55, 0.85, tt_fbm(vec2(u * 2.4, v * 0.22) + seed * 9.0));
  streak *= smoothstep(2.4, 0.2, hTop) * 0.8 + 0.2;
  float bottom = smoothstep(0.55, 0.0, v) * smoothstep(0.35, 0.7, tt_fbm(fp * vec2(3.0, 6.0)));
  float pits = smoothstep(0.66, 0.8, tt_fbm(fp * 7.0));
  float rust = max(max(streak * 0.75, bottom), pits * (vPart < 0.5 ? 0.22 : 0.6)) * mix(0.35, 1.0, vInfo.z);
  if (vPart > 0.5 && vPart < 1.5) rust = max(rust, smoothstep(0.45, 0.75, tt_fbm(fp * 4.0)) * 0.9);
  if (vPart > 3.5) rust = max(rust, 0.7);
  vec3 rustCol = mix(vec3(0.075, 0.032, 0.016), vec3(0.32, 0.12, 0.04), tt_fbm3(fp * 9.0));
  // grime: rain-washed dirt runs down from ledges, darker near the ground
  float grime = smoothstep(0.35, 0.9, tt_fbm(vec2(u * 6.0, v * 0.6) + 4.0)) * 0.35 + smoothstep(1.2, 0.0, v) * 0.25;
  vec3 col = mix(paint, rustCol, clamp(rust, 0.0, 1.0));
  col *= 1.0 - grime * 0.55;
  // dirt and wear gather at every edge: rails, corner posts, castings, so
  // each box reads as its own box in a stack
  if (side) {
    float edgeD = min(min(v, 2.896 - v), uLen * 0.5 - abs(vLoc.x));
    col *= mix(0.5, 1.0, smoothstep(0.0, 0.22, edgeD));
  }
  if (vPart > 2.5 && vPart < 3.5) col = mix(vec3(0.05, 0.05, 0.05), rustCol, 0.5 + 0.5 * pits);
  // lettering: the line's name on the sides, the ISO code by the doors
  float ink = 0.0; vec3 inkCol = vec3(0.0);
  if (side && vPart < 0.5 && vInfo.y >= 0.0) {
    vec2 luv = vec2((u + 4.3) / 8.6, (v - 0.78) / 1.22);
    if (luv.x > 0.0 && luv.x < 1.0 && luv.y > 0.0 && luv.y < 1.0) {
      vec4 a = texture2D(tAtlas, vec2(luv.x, (vInfo.y * 120.0 + (1.0 - luv.y) * 120.0) / 1280.0), uBias);
      ink = a.a; inkCol = a.rgb;
    }
  }
  if (side && vPart < 0.5) {
    float cx = n.z > 0.0 ? uLen * 0.5 - 1.9 : -uLen * 0.5 + 0.45;
    vec2 cuv = vec2((u - cx) / 1.45, (v - 2.02) / 0.42);
    if (cuv.x > 0.0 && cuv.x < 1.0 && cuv.y > 0.0 && cuv.y < 1.0) {
      float ci = vInfo.w;
      vec2 cell = vec2(mod(ci, 8.0), floor(ci / 8.0));
      vec4 a = texture2D(tAtlas, vec2((cell.x + cuv.x) * 256.0 / 2048.0, (720.0 + (cell.y + 1.0 - cuv.y) * 76.0) / 1280.0), uBias);
      ink = max(ink, a.a); inkCol = mix(inkCol, a.rgb, a.a);
    }
  }
  if (endF && n.x > 0.0 && vPart > 1.5 && vPart < 2.5) {
    vec2 cuv = vec2((u - 0.1) / 1.0, (v - 2.12) / 0.3);
    if (cuv.x > 0.0 && cuv.x < 1.0 && cuv.y > 0.0 && cuv.y < 1.0) {
      float ci = vInfo.w;
      vec2 cell = vec2(mod(ci, 8.0), floor(ci / 8.0));
      vec4 a = texture2D(tAtlas, vec2((cell.x + cuv.x) * 256.0 / 2048.0, (720.0 + (cell.y + 1.0 - cuv.y) * 76.0) / 1280.0), uBias);
      ink = a.a; inkCol = a.rgb;
    }
    vec2 duv = vec2((u - 0.1) / 0.85, (v - 1.38) / 0.42);
    if (duv.x > 0.0 && duv.x < 1.0 && duv.y > 0.0 && duv.y < 1.0) {
      float di = mod(vInfo.w, 16.0);
      vec2 cell = vec2(mod(di, 8.0), floor(di / 8.0));
      vec4 a = texture2D(tAtlas, vec2((cell.x + duv.x) * 256.0 / 2048.0, (1024.0 + (cell.y + 1.0 - duv.y) * 128.0) / 1280.0), uBias);
      ink = max(ink, a.a); inkCol = mix(inkCol, a.rgb, a.a);
    }
    // the line's name small on the left door
    vec2 luv2 = vec2((u + 1.05) / 0.95, (v - 2.05) / 0.22);
    if (vInfo.y >= 0.0 && luv2.x > 0.0 && luv2.x < 1.0 && luv2.y > 0.0 && luv2.y < 1.0) {
      vec4 a = texture2D(tAtlas, vec2(0.28 + luv2.x * 0.44, (vInfo.y * 120.0 + 18.0 + (1.0 - luv2.y) * 84.0) / 1280.0), uBias);
      ink = max(ink, a.a); inkCol = mix(inkCol, a.rgb, a.a);
    }
  }
  float wear = smoothstep(0.45, 0.75, tt_fbm(fp * 5.0 + 2.0));
  ink *= 1.0 - wear * 0.7;
  ink *= 1.0 - rust * 0.8;
  col = mix(col, inkCol * mix(0.75, 0.95, fade), ink);
  diffuseColor.rgb = col;
  // wetness: wet paint, rivulets running down the walls
  float riv = 0.0;
  if (!top) {
    float lane = floor(u * 9.0);
    float speed = 0.6 + tt_hash12(vec2(lane, seed)) * 1.4;
    float run = tt_noise(vec2(lane * 3.1, v * 1.6 + uTime * speed));
    float thin = 1.0 - smoothstep(0.0, 0.22, abs(fract(u * 9.0) - 0.5) * 2.0 - 0.6);
    riv = smoothstep(0.62, 0.8, run) * thin * uWet;
  }
  tt_rough = mix(mix(0.62, 0.2, uWet), 0.1, riv);
  tt_rough = mix(tt_rough, 0.8, rust * 0.6);
  tt_rough = mix(tt_rough, 0.5, ink * 0.3);
  diffuseColor.rgb *= mix(1.0, 0.78, uWet * (1.0 - rust * 0.5));
  // shader corrugation for the plain distant boxes
  tt_nofs = vec3(0.0);
#if TT_REEFER == 1
  // reefer: flat white skin with fine shallow ribs and panel seams, a
  // machinery grille at one end and plain doors with four bars at the other
  if (side) {
    float q = vLoc.x / 0.1;
    float aa = clamp(1.0 - fwidth(q) * uFoot * 1.6, 0.0, 1.0);
    float rib = sin(q * 6.2832);
    tt_nofs += vTx * rib * 0.1 * aa * (n.z > 0.0 ? 1.0 : -1.0);
    float seam = 1.0 - smoothstep(0.0, 0.015, abs(fract(vLoc.x / 1.52 + 0.5) - 0.5) * 1.52);
    diffuseColor.rgb *= 1.0 - seam * 0.3;
    tt_rough *= 0.8;
  }
  if (endF && n.x < 0.0) {
    float gx = abs(vLoc.z), gy = vLoc.y;
    float inside = step(gx, 1.05) * step(0.32, gy) * step(gy, 2.4);
    float slat = smoothstep(0.3, 0.5, abs(fract(gy / 0.07) - 0.5) * 2.0);
    vec3 grille = mix(vec3(0.03), vec3(0.11, 0.115, 0.12), slat);
    // the control box and its little window, lower left
    float box = step(abs(vLoc.z + 0.55), 0.32) * step(abs(gy - 1.0), 0.26);
    grille = mix(grille, vec3(0.16, 0.17, 0.17), box);
    diffuseColor.rgb = mix(diffuseColor.rgb, grille, inside);
    tt_nofs += vTy * (slat - 0.5) * 0.5 * inside * (1.0 - box);
    tt_rough = mix(tt_rough, 0.55, inside);
  }
  if (endF && n.x > 0.0) {
    float bars = 0.0;
    for (int k = 0; k < 4; k++) {
      float bx = -0.92 + float(k) * 0.61 + (k > 1 ? 0.0 : 0.0);
      bars = max(bars, 1.0 - smoothstep(0.018, 0.03, abs(vLoc.z - bx)));
    }
    float mid = 1.0 - smoothstep(0.004, 0.012, abs(vLoc.z));
    diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.18, 0.18, 0.17), max(bars * 0.85, mid));
    tt_nofs += vTz * (bars > 0.1 ? 0.25 : 0.0);
  }
#elif TT_DETAILED == 0
  if (vPart < 0.5 && (side || (endF && n.x < 0.0))) {
    // The modelled wall's corrugation, on a flat panel: same place, same
    // profile, and seen the way the real one is. Looking along a wall you
    // see the slopes that face you and little of the rest, which is most of
    // how a corrugated wall is lit at night; a bump that ignored that would
    // make a box change brightness the moment it traded its real corrugation
    // for this one. tt_corr averages what is visible across the pixel, so
    // the ribs fade into their true mean far away instead of shimmering.
    vec3 ttT = side ? vTx : vTz;
    vec3 ttN = side ? vTz * (n.z > 0.0 ? 1.0 : -1.0) : -vTx;
    vec3 ttV = normalize(vViewPosition);
    float drift = -dot(ttV, ttT) / max(dot(ttV, ttN), 0.04);
    float x0 = side ? vLoc.x + uLen * 0.5 - 0.16 : vLoc.z + 1.059;
    vec2 seen = tt_corr(x0, max(fwidth(x0) * uFoot * 1.25, 0.004), drift);
    tt_nofs += ttT * (seen.x / max(seen.y, 0.05));
  }
  if (endF && n.x > 0.0 && vPart > 1.5 && vPart < 2.5) {
    // far doors: the four locking bars and the three ribs of each leaf
    float bars = 0.0;
    for (int k = 0; k < 4; k++) {
      float bz = k == 0 ? -0.86 : (k == 1 ? -0.32 : (k == 2 ? 0.32 : 0.86));
      bars = max(bars, 1.0 - smoothstep(0.02, 0.035, abs(vLoc.z - bz)));
    }
    float ribs = 0.0;
    for (int k = 0; k < 3; k++) ribs = max(ribs, 1.0 - smoothstep(0.03, 0.045, abs(vLoc.y - (0.655 + float(k) * 0.67))));
    diffuseColor.rgb *= 1.0 - ribs * 0.18;
    diffuseColor.rgb = mix(diffuseColor.rgb, mix(vec3(0.05), rustCol, 0.5 + 0.5 * pits), bars * 0.9);
  }
#endif
  // door leaves are corrugated too, with vertical ribs
  if (vPart > 1.5 && vPart < 2.5 && endF) {
    float ph = fract(u / 0.24);
    float s2 = (ph > 0.2 && ph < 0.45) ? -1.0 : ((ph > 0.7 && ph < 0.95) ? 1.0 : 0.0);
    tt_nofs += vTz * s2 * 0.35;
  }
  // dents
  tt_nofs += (vTx * (tt_noise(fp * 1.3) - 0.5) + vTy * (tt_noise(fp * 1.3 + 9.0) - 0.5)) * 0.12;
  tt_nofs += (vTx * (tt_noise(vec2(u * 30.0, v * 1.0)) - 0.5)) * riv * 0.6;
  tt_ao = side ? mix(0.75, 1.0, smoothstep(0.0, 0.6, v)) : 1.0;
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
 normal = normalize(normal + tt_nofs);
//----
#include <emissivemap_fragment>
//----
#include <aomap_fragment>
 reflectedLight.indirectDiffuse *= tt_ao; reflectedLight.indirectSpecular *= tt_ao;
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
vec3 ttWp0 = ttWp + ttWn * 0.45;
vec4 ttA, ttB, ttC;
tt_ceilings(ttWp0.xz, ttA, ttB, ttC);
float ttSky = tt_hmSky(ttWp + ttWn * 0.3, ttWn);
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
    * tt_lit(ttCh, ttA, ttB, ttC, ttWp0.y, 0.25);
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