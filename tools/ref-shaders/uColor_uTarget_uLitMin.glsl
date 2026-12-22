// VS


attribute vec3 aC; attribute vec3 aM0; attribute vec3 aM1; attribute vec3 aN;
struct TtPart { vec2 v1; vec2 v2; float w1; float w2; };
TtPart tt_part(mat4 mv, vec4 mc, vec2 target) {
  mat3 V = mat3(mv);
  mat3 M = mat3(aM0.x, aM1.x, aM1.y, aM1.x, aM0.y, aM1.z, aM1.y, aM1.z, aM0.z);
  mat3 Mv = V * M * transpose(V);
  float iz = -1.0 / mc.z;
  vec2 f = vec2(projectionMatrix[0][0], projectionMatrix[1][1]) * 0.5 * target;
  vec3 j0 = vec3(1.0, 0.0, mc.x * iz) * (f.x * iz), j1 = vec3(0.0, 1.0, mc.y * iz) * (f.y * iz);
  float a = dot(j0, Mv * j0), b = dot(j0, Mv * j1), d = dot(j1, Mv * j1);
  float h = 0.5 * (a + d), q = sqrt(0.25 * (a - d) * (a - d) + b * b);
  TtPart p;
  p.v1 = abs(b) > 1e-6 * (a + d) ? normalize(vec2(h + q - d, b)) : (a >= d ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
  p.v2 = vec2(-p.v1.y, p.v1.x);
  p.w1 = 2.0 * sqrt(max(h + q, 0.0));
  p.w2 = 2.0 * sqrt(max(h - q, 0.0));
  return p;
}
// a flat lens lights one way (aN, zero for a part that is lit all round)
float tt_faces(vec3 centre) {
  if (dot(aN, aN) < 0.5) return 1.0;
  return smoothstep(0.0, 0.08, dot(normalize(mat3(modelMatrix) * aN), normalize(cameraPosition - centre)));
}
varying vec4 vFvClip;
uniform vec2 uTarget; uniform float uLitMin; uniform vec2 uLitSplit; uniform float uLitPatches;
varying float vDim;
void main() {
  mat4 mv = viewMatrix * modelMatrix;
  vec4 mc = mv * vec4(aC, 1.0);
  vec4 clip = projectionMatrix * (mv * vec4(position, 1.0));
  vDim = 1.0;
  if (mc.z < -0.5 && clip.w > 0.05) {
    TtPart p = tt_part(mv, mc, uTarget);
    // where small parts are patches on the picture (uLitPatches), the
    // geometry gives way to them by size
    float take = uLitPatches * (1.0 - smoothstep(uLitSplit.x, uLitSplit.y, p.w2));
    if (take >= 1.0) {
      gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
      return;
    }
    float g1 = max(1.0, uLitMin / (p.w1 + 1e-4));
    float g2 = max(1.0, uLitMin / (p.w2 + 1e-4));
    vec4 cc = projectionMatrix * mc;
    vec2 o = (clip.xy / clip.w - cc.xy / cc.w) * 0.5 * uTarget;
    o = p.v1 * dot(o, p.v1) * g1 + p.v2 * dot(o, p.v2) * g2;
    clip.xy = (cc.xy / cc.w + o / (0.5 * uTarget)) * clip.w;
    vDim = (1.0 - take) / (g1 * g2);
  }
  vDim *= tt_faces((modelMatrix * vec4(aC, 1.0)).xyz);
  gl_Position = clip;
  vFvClip = gl_Position;
}
// FS

uniform vec3 uColor; uniform float uLitGain;
varying float vDim;

#ifdef TONE_MAPPING
uniform sampler2D tFvAir;
uniform float uFvLite;
varying vec4 vFvClip;
// rgb: the light the air between the eye and this point sends to the eye;
// a: how much of what lies behind that air shows through it
vec4 fv_air() { return texture2D(tFvAir, vFvClip.xy / vFvClip.w * 0.5 + 0.5); }
#endif

void main() {
  gl_FragColor = vec4(uColor * (vDim * uLitGain), 0.0);
  
#ifdef TONE_MAPPING
  gl_FragColor.rgb *= fv_air().a;
#endif

  
#ifdef TONE_MAPPING
  gl_FragColor.rgb = FvAddTone(gl_FragColor.rgb);
#endif

  #include <colorspace_fragment>
}