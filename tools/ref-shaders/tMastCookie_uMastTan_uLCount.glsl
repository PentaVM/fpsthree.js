// VS


#define TT_MAXL 12
uniform int uLCount;
uniform vec3 uLPos[TT_MAXL];
uniform vec3 uLDir[TT_MAXL];
uniform vec3 uLCol[TT_MAXL];
uniform vec2 uLCone[TT_MAXL];
uniform sampler2D tMastCookie; uniform float uMastTan;
// irradiance-like term from flood i at point p, and the direction to it
vec3 tt_lightAt(int i, vec3 p, out vec3 toL) {
  vec3 d = uLPos[i] - p;
  float d2 = max(dot(d, d), 1.0);
  toL = d * inversesqrt(d2);
  float c = dot(-toL, uLDir[i]);
  float spot = smoothstep(uLCone[i].x, uLCone[i].y, c);
  // mast heads: the same pattern of pools the three.js spot draws through
  // its cookie, looked up the same way (straight-down spot, texel (u, v)
  // toward world (-x, z))
  if (uLCone[i].x < 0.5 && spot > 0.0) {
    vec3 v = -toL;
    vec2 q = vec2(-v.x, v.z) / max(-v.y, 0.05) / uMastTan;
    spot *= textureLod(tMastCookie, q * 0.5 + 0.5, 0.0).r;
  }
  return uLCol[i] * spot / d2;
}
float tt_hg(float cosT, float g) {
  float g2 = g * g;
  return (1.0 - g2) / (12.566 * pow(max(1.0 + g2 - 2.0 * g * cosT, 1e-4), 1.5));
}

varying vec4 vFvClip;
attribute float aLight;
uniform float uGain; uniform float uSize;
varying vec2 vQ; varying vec3 vC;
void main() {
  int i = int(aLight + 0.5);
  vec3 c = uLPos[i];
  // intensity toward the camera, without the distance falloff (the sprite's
  // size in the image already shrinks with distance)
  vec3 toL;
  vec3 e = tt_lightAt(i, cameraPosition, toL);
  vec3 d = c - cameraPosition;
  vC = e * max(dot(d, d), 1.0) * uGain / (uSize * uSize);
  // pulled a little toward the camera so the head's own housing never hides it
  vec3 p = c - normalize(d) * 1.2;
  vec3 view = normalize(p - cameraPosition);
  vec3 right = normalize(cross(view, vec3(0.0, 1.0, 0.0)));
  vec3 up = cross(right, view);
  p += (right * position.x + up * position.y) * uSize;
  vQ = position.xy * 2.0;
  gl_Position = projectionMatrix * viewMatrix * vec4(p, 1.0);
  vFvClip = gl_Position;
}
// FS

varying vec2 vQ; varying vec3 vC;

#ifdef TONE_MAPPING
uniform sampler2D tFvAir;
uniform float uFvLite;
varying vec4 vFvClip;
// rgb: the light the air between the eye and this point sends to the eye;
// a: how much of what lies behind that air shows through it
vec4 fv_air() { return texture2D(tFvAir, vFvClip.xy / vFvClip.w * 0.5 + 0.5); }
#endif

void main() {
  float r2 = dot(vQ, vQ);
  float g = exp(-r2 * 9.0) + 0.06 * exp(-r2 * 2.2);
  g *= 1.0 - smoothstep(0.8, 1.0, r2);
  // (alpha stays as it was: the scene's alpha counts lit glass, see post.js)
  gl_FragColor = vec4(vC * g, 0.0);
  
#ifdef TONE_MAPPING
  gl_FragColor.rgb *= fv_air().a;
#endif

  
#ifdef TONE_MAPPING
  gl_FragColor.rgb = FvAddTone(gl_FragColor.rgb);
#endif

  #include <colorspace_fragment>
}