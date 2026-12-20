// The AR-15: "Ar15, free to use." by BlueOxel (https://sketchfab.com/BlueOxel),
// CC BY-SA 4.0. assets/ar15.glb, used whole: the suppressor, the riflescope
// on its riser, the holographic sight ahead of it, the rails, the stock.
//
// The file is put into the rifle's own space (metres, the bore on the z axis,
// the muzzle toward -z, +x the ejection side, origin at the trigger on the
// bore's height) and its meshes are merged per moving part and per material:
//   body      everything that does not move
//   mag       the magazine (dropped and replaced in a reload)
//   bolt      the bolt carrier seen through the ejection port (cycles each shot)
//   charge    the charging handle
//   trigger   the trigger, on its pin
//   dust      the dust cover, on its hinge (opens on the first shot)
//   scope     the riflescope and its riser (hidden for the enemies' rifles)
//   suppressor
// The two loose cartridges that came with the model become the game's rounds:
// a whole cartridge (seen in the magazine's lips) and, cut at the case mouth,
// the empty case the rifle throws out of its port. The scope's own glass is
// replaced by an eyepiece that carries the reticle and an objective lens.
import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/addons/libs/meshopt_decoder.module.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const U = 0.3; // model units to metres
const O = [0, 0.37, 0.2]; // the bore's height and the trigger's z, in model units
/** model units (the file's numbers) to the rifle's space in metres */
const M = (x, y, z) => V((x - O[0]) * U, (y - O[1]) * U, (z - O[2]) * U);

const PARTS = {
  suppressor: ["Suppressor"],
  scope: ["FrontScope", "HandleScope", "ScopeMain", "Rail1", "Rail2"],
  mag: ["Magazine1", "Magazine2"],
  bolt: ["Bolt"],
  charge: ["ChargingH1", "ChargingH2"],
  trigger: ["Trigger"],
  dust: ["DustCover"],
};
const DROP = ["GlassScope", "Bullet2"]; // the scope's glass (replaced) and the spare cartridge
const ROUND = "Bullet1";

/** Points of the rifle, in its own space (metres). */
export const RIFLE = {
  muzzle: M(0, 0.37, -1.977), // the suppressor's end
  barrel: M(0, 0.37, -1.42),
  eject: M(0.05, 0.385, -0.06), // the ejection port's mouth
  ocular: M(-0.0015, 0.5905, 0.443), // the riflescope's eyepiece, on its axis
  objective: M(-0.0015, 0.5905, -0.27),
  scopeR: 0.05 * U, // the eyepiece's clear radius
  holo: M(-0.0015, 0.5675, -0.98),
  magwell: M(0, 0.23, -0.1), // the top of the magazine as it seats
  triggerPin: M(0, 0.19, 0.2),
  dustHinge: M(0.035, 0.33, 0),
  boltCatch: M(-0.06, 0.29, 0.1),
  grip: M(0, 0.0, 0.47),
  butt: M(0, 0.3, 1.38),
};

let PROTO = null;
const loader = new GLTFLoader().setMeshoptDecoder(MeshoptDecoder);
export { loader as gltfLoader };

/** Load the model once (it is needed: the game has no other rifle). */
export async function loadRifleModel(url = "./assets/ar15.glb") {
  const gltf = await loader.loadAsync(url);
  const root = gltf.scene;
  root.updateMatrixWorld(true);
  const norm = new THREE.Matrix4().makeScale(U, U, U).multiply(new THREE.Matrix4().makeTranslation(-O[0], -O[1], -O[2]));
  const groups = new Map();
  let round = null, roundMat = null;
  root.traverse((o) => {
    if (!o.isMesh) return;
    const base = o.name.replace(/_low.*/, "");
    if (DROP.some((h) => base.startsWith(h))) return;
    let g = o.geometry.clone();
    for (const k of Object.keys(g.attributes)) if (!["position", "normal", "uv"].includes(k)) g.deleteAttribute(k);
    const mtx = new THREE.Matrix4().multiplyMatrices(norm, o.matrixWorld);
    g.applyMatrix4(mtx);
    if (g.index) g = g.toNonIndexed();
    if (mtx.determinant() < 0) flip(g);
    if (!g.attributes.uv) g.setAttribute("uv", new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    if (base.startsWith(ROUND)) {
      round = g;
      roundMat = o.material;
      return;
    }
    const part = Object.keys(PARTS).find((p) => PARTS[p].some((h) => base.startsWith(h))) ?? "body";
    // the model's can is 25 mm across, a muzzle brake's size: drawn out to a
    // real 5.56 suppressor's 40 mm about the bore
    if (part === "suppressor") g.scale(1.6, 1.6, 1);
    const key = part + ":" + o.material.name;
    if (!groups.has(key)) groups.set(key, { part, mat: o.material, geos: [], glass: o.material.name === "Glass_Low" });
    groups.get(key).geos.push(g);
  });
  const parts = [...groups.values()].map((p) => {
    const geo = mergeGeometries(p.geos, false);
    geo.computeBoundingSphere();
    return { part: p.part, geo, mat: p.mat, glass: p.glass };
  });
  // the magazine's centre, so a dropped one turns about itself
  const magBox = new THREE.Box3();
  for (const p of parts) if (p.part === "mag") (p.geo.computeBoundingBox(), magBox.union(p.geo.boundingBox));
  // the top of the magazine, where the next round sits in the feed lips: the middle of its highest vertices
  const top = new THREE.Vector3();
  let nTop = 0;
  for (const p of parts) {
    if (p.part !== "mag") continue;
    const a = p.geo.attributes.position;
    for (let i = 0; i < a.count; i++)
      if (a.getY(i) > magBox.max.y - 0.006) (top.x += a.getX(i)), (top.z += a.getZ(i)), nTop++;
  }
  top.set(nTop ? top.x / nTop : 0, magBox.max.y, nTop ? top.z / nTop : 0);
  PROTO = { parts, magCenter: magBox.getCenter(new THREE.Vector3()), magTop: top, ...makeRounds(round, roundMat) };
  return true;
}
export const rifleModel = () => PROTO;

/** A mirrored node's triangles come out inside out once baked: turn them back. */
function flip(g) {
  for (const k of Object.keys(g.attributes)) {
    const a = g.attributes[k], n = a.itemSize;
    for (let i = 0; i < a.count; i += 3)
      for (let c = 0; c < n; c++) {
        const t = a.array[(i + 1) * n + c];
        a.array[(i + 1) * n + c] = a.array[(i + 2) * n + c];
        a.array[(i + 2) * n + c] = t;
      }
  }
}

/** The cartridge, stood on its base at the origin along +y, whole and cut at the case mouth. */
function makeRounds(g, mat) {
  g.computeBoundingBox();
  const bb = g.boundingBox, c = bb.getCenter(new THREE.Vector3());
  g.translate(-c.x, -bb.min.y, -c.z);
  const len = bb.max.y - bb.min.y; // 57 mm, as a 5.56 x 45 is
  // the case mouth: where the projectile's ogive begins (45 mm of the 57)
  const mouth = len * (44.7 / 57.4);
  const p = g.attributes.position, keep = [];
  for (let i = 0; i < p.count; i += 3) if (Math.max(p.getY(i), p.getY(i + 1), p.getY(i + 2)) <= mouth + 1e-5) keep.push(i);
  const casing = new THREE.BufferGeometry();
  for (const k of Object.keys(g.attributes)) {
    const a = g.attributes[k], n = a.itemSize, out = new Float32Array(keep.length * 3 * n);
    keep.forEach((i, j) => out.set(a.array.subarray(i * n, (i + 3) * n), j * 3 * n));
    casing.setAttribute(k, new THREE.BufferAttribute(out, n));
  }
  // close the mouth with a dark ring so the empty case reads as hollow
  const rim = new THREE.RingGeometry(0.0022, 0.0029, 14).rotateX(-Math.PI / 2).translate(0, mouth, 0);
  rim.deleteAttribute("uv");
  rim.setAttribute("uv", new THREE.BufferAttribute(new Float32Array(rim.attributes.position.count * 2), 2));
  const mouthGeo = rim;
  casing.computeBoundingSphere();
  g.computeBoundingSphere();
  return { round: g, casing, casingMouth: mouthGeo, roundMat: mat, roundLen: len, caseLen: mouth };
}

// ---------------------------------------------------------------- the scope's glass
const LENS_VERT = /* glsl */ `
varying vec2 vP; varying vec3 vN; varying vec3 vV;
void main() {
  vP = position.xy;
  vec4 mv = modelViewMatrix * vec4(position, 1.0);
  vN = normalize(normalMatrix * normal);
  vV = normalize(-mv.xyz);
  gl_Position = projectionMatrix * mv;
}`;
/** The eyepiece: coated glass seen from aside; through it, at the sight, the
 *  reticle (a fine duplex cross with an illuminated centre). Drawn before
 *  the rest of the rifle and writing depth, so at the sight nothing of the
 *  rifle ahead of it shows through: only the far scene, behind the picture. */
export function ocularMaterial() {
  return new THREE.ShaderMaterial({
    uniforms: { uAim: { value: 0 }, uR: { value: RIFLE.scopeR }, uLit: { value: 1 } },
    vertexShader: LENS_VERT,
    fragmentShader: /* glsl */ `
uniform float uAim; uniform float uR; uniform float uLit;
varying vec2 vP; varying vec3 vN; varying vec3 vV;
float line(float d, float w) { float f = fwidth(d); return 1.0 - smoothstep(w - f, w + f, abs(d)); }
void main() {
  vec2 p = vP / uR; // -1..1 across the glass
  float r = length(p);
  // coated glass from the side: a dark, green-violet sheen
  float fres = pow(1.0 - clamp(abs(dot(vN, vV)), 0.0, 1.0), 3.0);
  vec3 glass = vec3(0.004, 0.009, 0.010) + vec3(0.03, 0.06, 0.05) * fres + vec3(0.02, 0.012, 0.03) * smoothstep(0.5, 0.95, r);
  // the reticle: thick posts outside, fine wires toward the centre, a lit dot
  float thin = 0.0035, thick = 0.016;
  float posts = max(line(p.x, thick) * step(0.42, abs(p.y)), line(p.y, thick) * step(0.42, abs(p.x)));
  float wires = max(line(p.x, thin), line(p.y, thin)) * step(abs(p.y) + abs(p.x), 2.0);
  float hash = 0.0;
  for (int i = 1; i <= 4; i++) {
    float s = float(i) * 0.08;
    hash = max(hash, line(p.x, 0.0035) * line(abs(p.y) - s, 0.022));
    hash = max(hash, line(p.y, 0.0035) * line(abs(p.x) - s, 0.022));
  }
  float ink = max(max(posts, wires), hash);
  float dot_ = 1.0 - smoothstep(0.010, 0.016, r);
  float halo = exp(-r * r / 0.0012) * 0.5;
  // the eye box: only the last of the glass's edge darkens (a clear, wide picture)
  float rim = smoothstep(0.90, 1.0, r) * 0.85;
  float alpha = max(max(ink, rim), dot_ * 0.6);
  vec3 seen = vec3(9.0, 0.35, 0.18) * (dot_ + halo) * uLit;
  vec3 rgb = mix(glass, seen, uAim);
  float al = mix(1.0, alpha, uAim);
  if (r > 1.0) discard;
  gl_FragColor = vec4(rgb, al);
}`,
    extensions: { derivatives: true },
  });
}
/** The holographic sight's reticle: a 68 MOA ring round a 1 MOA dot, red,
 *  lit in the window (only while it is the sight in use: uOn). Drawn last,
 *  added to what is behind it. */
export function holoMaterial() {
  return new THREE.ShaderMaterial({
    uniforms: { uOn: { value: 0 }, uR: { value: HOLO_RING } },
    vertexShader: LENS_VERT,
    fragmentShader: /* glsl */ `
uniform float uOn; uniform float uR; varying vec2 vP; varying vec3 vN; varying vec3 vV;
void main() {
  float r = length(vP) / uR;
  float f = fwidth(r);
  float ring = 1.0 - smoothstep(0.085 - f, 0.085 + f, abs(r - 1.0));
  float dot_ = 1.0 - smoothstep(0.06 - f, 0.06 + f, r);
  // the four ticks of the ring's quarters
  vec2 q = abs(vP / uR);
  float tick = max(step(q.x, 0.05) * step(1.0, q.y) * step(q.y, 1.28), step(q.y, 0.05) * step(1.0, q.x) * step(q.x, 1.28));
  float lit = max(max(ring, dot_), tick * 0.9);
  float glow = exp(-pow(r - 1.0, 2.0) / 0.01) * 0.25 + exp(-r * r / 0.02) * 0.35;
  vec3 c = vec3(6.0, 0.25, 0.12) * (lit + glow) * uOn;
  if (lit + glow < 0.004 || uOn < 0.002) discard;
  gl_FragColor = vec4(c, 0.0);
}`,
    transparent: true,
    depthTest: false,
    depthWrite: false,
    // light added over what is behind, the coverage left as it is (the
    // hands' pass composites it as light over nothing, like the flash)
    blending: THREE.CustomBlending,
    blendEquation: THREE.AddEquation,
    blendSrc: THREE.OneFactor,
    blendDst: THREE.OneFactor,
    blendSrcAlpha: THREE.ZeroFactor,
    blendDstAlpha: THREE.OneFactor,
    extensions: { derivatives: true },
  });
}
// the ring's radius in the window, metres: 68 MOA seen from the cheek weld, drawn a little bolder
const HOLO_RING = 0.0062;

/** The objective: coated glass, with a little of the sky in it. */
export function objectiveMaterial() {
  return new THREE.ShaderMaterial({
    uniforms: { uR: { value: RIFLE.scopeR * 1.15 } },
    vertexShader: LENS_VERT,
    fragmentShader: /* glsl */ `
uniform float uR; varying vec2 vP; varying vec3 vN; varying vec3 vV;
void main() {
  float r = length(vP) / uR;
  float fres = pow(1.0 - clamp(abs(dot(vN, vV)), 0.0, 1.0), 2.0);
  vec3 c = vec3(0.006, 0.012, 0.016) + vec3(0.05, 0.03, 0.08) * fres + vec3(0.02, 0.05, 0.03) * smoothstep(0.3, 0.9, r);
  gl_FragColor = vec4(c, 1.0);
}`,
  });
}

/**
 * The rifle as a group, with its moving parts as children:
 * userData { mag, bolt, charge, trigger, dust, scope, suppressor, muzzle, eject, ocular, lens }.
 * opts: scope (the riflescope), suppressor, ocular (the eyepiece with its reticle).
 */
// ---- the player's camouflage (challenges.js): blotches laid over the
// rifle's own paint in its own frame, so they ride with it. One set of
// uniforms for every rifle the player carries (in the hands and on the body).
export const CAMO = {
  uCamoK: { value: 0 },
  uCamoA: { value: new THREE.Color() },
  uCamoB: { value: new THREE.Color() },
  uCamoC: { value: new THREE.Color() },
  uCamoMetal: { value: 0 },
};
/** Put a camouflage on: { cols: [a, b, c], metal } or null for the rifle as it came. */
export function setCamo(c) {
  CAMO.uCamoK.value = c?.cols ? 1 : 0;
  if (!c?.cols) return;
  CAMO.uCamoA.value.setHex(c.cols[0]);
  CAMO.uCamoB.value.setHex(c.cols[1]);
  CAMO.uCamoC.value.setHex(c.cols[2]);
  CAMO.uCamoMetal.value = c.metal || 0;
}
const camoCache = new Map();
function camoMaterial(m) {
  if (m.name === "Glass_Low" || m.transparent) return m;
  if (camoCache.has(m)) return camoCache.get(m);
  const c = m.clone();
  const before = m.onBeforeCompile;
  c.onBeforeCompile = (sh, r) => {
    before?.call(m, sh, r);
    Object.assign(sh.uniforms, CAMO);
    sh.vertexShader = sh.vertexShader
      .replace("#include <common>", "#include <common>\nvarying vec3 vCamoP;")
      .replace("#include <begin_vertex>", "#include <begin_vertex>\nvCamoP = position;");
    sh.fragmentShader = sh.fragmentShader
      .replace(
        "#include <common>",
        `#include <common>
varying vec3 vCamoP;
uniform float uCamoK; uniform vec3 uCamoA; uniform vec3 uCamoB; uniform vec3 uCamoC; uniform float uCamoMetal;
float tt_ch(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float tt_cn(vec3 p) {
  vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(tt_ch(i), tt_ch(i + vec3(1,0,0)), f.x), mix(tt_ch(i + vec3(0,1,0)), tt_ch(i + vec3(1,1,0)), f.x), f.y),
             mix(mix(tt_ch(i + vec3(0,0,1)), tt_ch(i + vec3(1,0,1)), f.x), mix(tt_ch(i + vec3(0,1,1)), tt_ch(i + vec3(1,1,1)), f.x), f.y), f.z);
}`,
      )
      .replace(
        "#include <color_fragment>",
        `#include <color_fragment>
if (uCamoK > 0.5) {
  vec3 q = vCamoP * 17.0;
  float a = tt_cn(q) * 0.65 + tt_cn(q * 2.3 + 7.0) * 0.35;
  float b = tt_cn(q * 1.7 + 19.0);
  vec3 camo = a < 0.4 ? uCamoA : (b < 0.5 ? uCamoB : uCamoC);
  // the paint over the metal: its shading and wear kept (darker parts stay dark)
  float lum = dot(diffuseColor.rgb, vec3(0.3, 0.59, 0.11));
  diffuseColor.rgb = camo * min(1.3, 0.85 + 1.4 * lum);
}`,
      )
      .replace(
        "#include <metalnessmap_fragment>",
        `#include <metalnessmap_fragment>
if (uCamoK > 0.5) metalnessFactor = mix(metalnessFactor * 0.4, 1.0, uCamoMetal);`,
      );
  };
  c.customProgramCacheKey = () => "tt-rifle-camo";
  camoCache.set(m, c);
  return c;
}

export function createRifle(mats, { scope = true, suppressor = true, ocular = scope, shadows = false, camo = false } = {}) {
  if (!PROTO) throw new Error("rifle model not loaded");
  const g = new THREE.Group();
  g.name = "ar15";
  const pivot = (name, at) => {
    // a part that turns about a point: the group sits on it, the meshes are moved back
    const outer = new THREE.Group(), inner = new THREE.Group();
    outer.name = name;
    outer.position.copy(at);
    inner.position.copy(at).negate();
    outer.add(inner);
    g.add(outer);
    return { outer, inner };
  };
  const groups = {
    body: { outer: g, inner: g },
    mag: pivot("mag", PROTO.magCenter),
    bolt: pivot("bolt", V(0, 0, 0)),
    charge: pivot("charge", V(0, 0, 0)),
    trigger: pivot("trigger", RIFLE.triggerPin),
    dust: pivot("dust", RIFLE.dustHinge),
    scope: pivot("scope", V(0, 0, 0)),
    suppressor: pivot("suppressor", V(0, 0, 0)),
  };
  for (const p of PROTO.parts) {
    if (p.part === "scope" && !scope) continue;
    if (p.part === "suppressor" && !suppressor) continue;
    const m = new THREE.Mesh(p.geo, camo ? camoMaterial(mats.adopt(p.mat)) : mats.adopt(p.mat));
    m.castShadow = shadows;
    if (p.glass) m.renderOrder = 5;
    groups[p.part].inner.add(m);
  }
  // the next round, in the magazine's lips: seen while the magazine is out
  const round = topRound(mats);
  groups.mag.inner.add(round);
  g.userData.round = round;
  for (const k of Object.keys(groups)) if (k !== "body") g.userData[k] = groups[k].outer;
  if (scope && ocular) {
    // the eyepiece (drawn first, writes depth) and the objective
    const lensMat = ocularMaterial();
    const eye = new THREE.Mesh(new THREE.CircleGeometry(RIFLE.scopeR, 40), lensMat);
    eye.position.copy(RIFLE.ocular).add(V(0, 0, -0.004));
    eye.renderOrder = -10;
    groups.scope.outer.add(eye);
    const obj = new THREE.Mesh(new THREE.CircleGeometry(RIFLE.scopeR * 1.15, 32), objectiveMaterial());
    obj.position.copy(RIFLE.objective);
    obj.rotation.y = Math.PI;
    groups.scope.outer.add(obj);
    g.userData.lens = lensMat;
    // the holographic sight's reticle, in its window
    const holoMat = holoMaterial();
    const dot = new THREE.Mesh(new THREE.PlaneGeometry(HOLO_RING * 3, HOLO_RING * 3), holoMat);
    dot.position.copy(RIFLE.holo);
    dot.renderOrder = 30;
    dot.frustumCulled = false;
    g.add(dot);
    g.userData.holo = holoMat;
  }
  const at = (name, p) => {
    const o = new THREE.Object3D();
    o.name = name;
    o.position.copy(p);
    g.add(o);
    g.userData[name] = o;
  };
  at("muzzle", suppressor ? RIFLE.muzzle : RIFLE.barrel);
  at("eject", RIFLE.eject);
  at("ocularPoint", RIFLE.ocular);
  return g;
}

/** The next round, lying in a magazine's feed lips, point forward (in the rifle's space). */
function topRound(mats) {
  const m = new THREE.Mesh(PROTO.round, mats.adopt(PROTO.roundMat));
  m.rotation.x = -Math.PI / 2; // base back, point forward (-z)
  m.position.set(PROTO.magTop.x, PROTO.magTop.y - 0.0015, PROTO.magTop.z + PROTO.roundLen * 0.5);
  m.name = "round";
  return m;
}

/** A loose magazine (its own mesh, centred), as dropped in a reload or carried in a pouch.
 *  userData.round: the round on top (hide it for an empty one). */
export function createMagazine(mats) {
  const g = new THREE.Group();
  for (const p of PROTO.parts) {
    if (p.part !== "mag") continue;
    const m = new THREE.Mesh(p.geo, mats.adopt(p.mat));
    m.position.copy(PROTO.magCenter).negate();
    g.add(m);
  }
  const r = topRound(mats);
  r.position.sub(PROTO.magCenter);
  g.add(r);
  g.userData.round = r;
  return g;
}
