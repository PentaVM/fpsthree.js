// uniforms {"uTime":8.8535,"uWind":[0.48299323594930205,1.3353342405657174],"tFvAir":{"tex":"tex1"},"uFvLite":0}
// defines {}
// VS
#include <common>
varying vec4 vFvClip;
varying vec3 vWs;
//----
#include <begin_vertex>
//----
#include <beginnormal_vertex>
//----
#include <defaultnormal_vertex>
//----
#include <worldpos_vertex>
vWs = (modelMatrix * vec4(transformed, 1.0)).xyz;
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

uniform float uTime; uniform vec2 uWind; varying vec3 vWs;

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

vec3 tt_sn; float tt_foam;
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
  vec2 p = vWs.xz;
  vec2 w = normalize(uWind);
  vec2 q = vec2(dot(p, w), dot(p, vec2(-w.y, w.x)));
  float t = uTime;
  // swell rolling in with the wind plus chop
  float h1 = sin(q.x * 0.09 - t * 0.9 + tt_noise(q * 0.02) * 4.0);
  vec2 g = vec2(cos(q.x * 0.09 - t * 0.9) * 0.09, 0.0);
  vec2 c = vec2(tt_noise(p * 0.35 - w * t * 2.0), tt_noise(p * 0.35 + 7.0 - w * t * 2.0)) - 0.5;
  vec2 c2 = vec2(tt_noise(p * 1.7 - w * t * 4.0), tt_noise(p * 1.7 + 3.0 - w * t * 4.0)) - 0.5;
  vec2 grad = g * 2.0 + c * 0.9 + c2 * 0.5;
  tt_sn = vec3(-grad.x * w.x + grad.y * w.y, 0.0, -grad.x * w.y - grad.y * w.x);
  // foam streaks aligned with the wind, and whitecaps on the crests
  float streaks = smoothstep(0.6, 0.85, tt_fbm(vec2(q.x * 0.04, q.y * 0.6) - vec2(t * 0.3, 0.0)));
  float caps = smoothstep(0.75, 0.95, h1 * 0.5 + 0.5 + (tt_noise(p * 0.2 - w * t) - 0.5) * 0.8);
  tt_foam = clamp(streaks * 0.6 + caps * 0.8, 0.0, 1.0);
  diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.55, 0.58, 0.56), tt_foam);
}
//----
#include <map_fragment>
//----
float roughnessFactor = mix(0.07, 0.8, tt_foam);
//----
#include <metalnessmap_fragment>
//----
#include <normal_fragment_begin>
//----
#include <normal_fragment_maps>
 normal = normalize(normal + (viewMatrix * vec4(tt_sn, 0.0)).xyz);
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

#ifdef TONE_MAPPING
  { vec4 fvA = fv_air(); gl_FragColor.rgb = gl_FragColor.rgb * fvA.a + fvA.rgb; }
#endif

#include <tonemapping_fragment>
//----
#include <fog_fragment>
//----
#include <dithering_fragment>