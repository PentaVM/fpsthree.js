// VS
varying vec3 vDir; varying vec4 vFvClip; void main(){ vDir = (modelMatrix * vec4(position, 0.0)).xyz; vec4 p = projectionMatrix * modelViewMatrix * vec4(position, 1.0); gl_Position = p.xyww; vFvClip = gl_Position; }
// FS

uniform float uTime; uniform vec2 uWind; uniform float uFlash; uniform vec3 uFlashDir; uniform float uStatic;
varying vec3 vDir;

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


#ifdef TONE_MAPPING
uniform sampler2D tFvAir;
uniform float uFvLite;
varying vec4 vFvClip;
// rgb: the light the air between the eye and this point sends to the eye;
// a: how much of what lies behind that air shows through it
vec4 fv_air() { return texture2D(tFvAir, vFvClip.xy / vFvClip.w * 0.5 + 0.5); }
#endif

void main() {
  vec3 d = normalize(vDir);
  float up = max(d.y, 0.0);
  // project onto a cloud deck 600 m up
  vec2 p = d.xz / max(d.y + 0.08, 0.02) * 0.6;
  vec2 drift = uWind * uTime * 0.012 * (1.0 - uStatic);
  float c1 = tt_fbm(p * 0.9 - drift);
  float c2 = tt_fbm(p * 2.6 - drift * 2.2 + 4.0);
  float cloud = smoothstep(0.25, 0.85, c1 * 0.7 + c2 * 0.45);
  // light pollution from the terminal and the city behind it, strongest near
  // the horizon; denser cloud catches more of it
  float horizon = exp(-up * 2.6);
  float inland = mix(0.3, 1.0, smoothstep(-0.7, 0.5, d.z)); // the sea is to -z
  vec3 glow = vec3(0.9, 0.48, 0.22) * (0.045 + 0.07 * horizon * inland) * (0.35 + cloud * 0.9);
  vec3 base = vec3(0.004, 0.005, 0.008) * (0.4 + cloud);
  // lightning lights the cloud from inside: soft blob around the strike
  float f = max(dot(d, normalize(uFlashDir)), 0.0);
  vec3 flash = vec3(0.7, 0.78, 1.0) * uFlash * (pow(f, 6.0) * 2.5 + 0.25) * (0.3 + cloud * c2 * 1.6);
  vec3 col = base + glow + flash;
  // below the horizon: the sea haze
  if (d.y < 0.0) col = mix(col, vec3(0.012, 0.009, 0.007), smoothstep(0.0, -0.05, d.y));
  gl_FragColor = vec4(col, 1.0);
  
#ifdef TONE_MAPPING
  { vec4 fvA = fv_air(); gl_FragColor.rgb = gl_FragColor.rgb * fvA.a + fvA.rgb; }
#endif

  #include <tonemapping_fragment>
  #include <colorspace_fragment>
}