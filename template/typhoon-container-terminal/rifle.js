// An AR-15 carbine, modelled in code: flat-top upper with a full-length
// Picatinny rail, free-float M-LOK handguard, 14.5 in pinned flash hider,
// STANAG magazine, A2-style grip, collapsible stock and a red-dot sight.
// Metres; the bore is the z axis (the muzzle is toward -z, the butt at +z)
// and y is up, so the group points the way a camera does.
import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { box, rbox, rod, tube, lathe, extrude, at } from "./kit.js";
import { merge } from "./actors.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
/** A hollow tube along z (a lathe on its side): outer and inner radius, from z0 to z1. */
const zTube = (ro, ri, z0, z1, x = 0, y = 0, seg = 24) => {
  const g = lathe([[ri, z0], [ro, z0], [ro, z1], [ri, z1], [ri, z0]], seg);
  return g.rotateX(Math.PI / 2).translate(x, y, 0); // lathe's y axis becomes z
};
const zDisc = (r, z, x = 0, y = 0, seg = 24) => new THREE.CircleGeometry(r, seg).translate(x, y, z);

// ---------------------------------------------------------------- the real model
// "Ar15, free to use." by BlueOxel (https://sketchfab.com/BlueOxel), CC BY-SA 4.0.
// assets/ar15.glb is loaded once, put into the rifle's space (metres, bore on
// the z axis, muzzle toward -z, origin at the trigger), and its 49 meshes are
// merged per material so a soldier carrying one costs about eight draws. The
// parts that would be in the way are left out: the suppressor, two loose
// cartridges, and the rear scope (the player looks through the holographic
// sight at the front rail). The magazine is kept apart for the reload.
const MODEL = {
  url: "./assets/ar15.glb",
  scale: 0.30, // model units to metres (a 14.5 in carbine is 0.85 m long)
  origin: [0, 0.37, 0.20], // the bore's height and the trigger's z, in model units
  hide: ["Suppressor", "Bullet", "FrontScope", "GlassScope", "HandleScope", "ScopeMain", "Rail1", "Rail2"],
  mag: ["Magazine1", "Magazine2"],
  sight: "Glass", // the holographic sight's window
};
let PROTO = null;

/** Load the model once. Resolves to true when it is used, false (and the code-built rifle stays) when it cannot be loaded. */
export async function loadRifleModel(url = MODEL.url) {
  try {
    const gltf = await new GLTFLoader().loadAsync(url);
    const root = gltf.scene;
    root.updateMatrixWorld(true);
    const S = MODEL.scale, O = MODEL.origin;
    const norm = new THREE.Matrix4().makeScale(S, S, S).multiply(new THREE.Matrix4().makeTranslation(-O[0], -O[1], -O[2]));
    const groups = new Map();
    let sight = null;
    root.traverse((o) => {
      if (!o.isMesh) return;
      const base = o.name.replace(/_low.*/, "");
      if (MODEL.hide.some((h) => base.startsWith(h))) return;
      let g = o.geometry.clone();
      for (const k of Object.keys(g.attributes)) if (!["position", "normal", "uv"].includes(k)) g.deleteAttribute(k);
      g.applyMatrix4(new THREE.Matrix4().multiplyMatrices(norm, o.matrixWorld));
      if (g.index) g = g.toNonIndexed();
      // a mirrored node turns its triangles inside out once baked: turn them back
      if (new THREE.Matrix4().multiplyMatrices(norm, o.matrixWorld).determinant() < 0) {
        for (const k of Object.keys(g.attributes)) {
          const a = g.attributes[k], n = a.itemSize;
          for (let i = 0; i < a.count; i += 3) for (let c = 0; c < n; c++) {
            const t = a.array[(i + 1) * n + c];
            a.array[(i + 1) * n + c] = a.array[(i + 2) * n + c];
            a.array[(i + 2) * n + c] = t;
          }
        }
      }
      if (!g.attributes.uv) g.setAttribute("uv", new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
      const isMag = MODEL.mag.some((h) => base.startsWith(h));
      const key = (isMag ? "mag:" : "") + o.material.name;
      if (!groups.has(key)) groups.set(key, { mat: o.material, geos: [], mag: isMag, glass: o.material.name === "Glass_Low" });
      groups.get(key).geos.push(g);
      if (base === MODEL.sight) {
        g.computeBoundingBox();
        sight = g.boundingBox.getCenter(new THREE.Vector3());
      }
    });
    const parts = [...groups.values()].map((p) => ({ geo: mergeGeometries(p.geos, false), mat: p.mat, mag: p.mag, glass: p.glass }));
    for (const p of parts) p.geo.computeBoundingSphere();
    PROTO = { parts, sight: sight || V(0, 0.06, -0.354), muzzle: V(0, 0, (-1.42 - O[2]) * S) };
    return true;
  } catch (err) {
    console.warn("rifle model not loaded, using the code-built rifle:", err);
    PROTO = null;
    return false;
  }
}
export const rifleModel = () => PROTO;

/** Where the hands and the muzzle go, in the rifle's own space. */
export const RIFLE = {
  muzzle: V(0, 0, -0.568),
  eject: V(0.028, 0.02, -0.04),
  sight: V(0, 0.082, -0.075), // the optic's axis, above the bore
  // the grip points the hands are posed on (hands.js reads these)
  gripRight: V(0.003, -0.095, 0.066),
  foreLeft: V(0, -0.002, -0.285),
  length: 0.83,
};

export function rifleGeometries() {
  const anod = [], steel = [], poly = [], dark = [], glass = [], rubber = [], mag = [];

  // ---- upper receiver, with the rail along the top (and on over the handguard)
  anod.push(rbox(0.052, 0.062, 0.262, 0.006, 0, 0.013, -0.074, 0, 0, 0, 2));
  anod.push(box(0.0215, 0.005, 0.455, 0, 0.0475, -0.1825)); // the rail's spine, z +0.045 .. -0.41
  const teeth = [];
  for (let z = 0.04; z > -0.41; z -= 0.0107) teeth.push(box(0.0215, 0.0035, 0.0052, 0, 0.0515, z));
  anod.push(...teeth);
  // dust cover on the right, brass deflector behind it
  anod.push(rbox(0.004, 0.026, 0.074, 0.0015, 0.0265, 0.021, -0.043, 0, 0, 0, 2));
  anod.push(rbox(0.012, 0.016, 0.026, 0.004, 0.0290, 0.016, 0.0, 0, 0, 0, 2));
  dark.push(box(0.0008, 0.014, 0.05, 0.0287, 0.022, -0.043)); // the port's opening line
  // forward assist, charging handle and its latch
  anod.push(rod(V(0.0255, 0.012, 0.030), V(0.0385, 0.012, 0.038), 0.0075, 10));
  anod.push(rbox(0.028, 0.011, 0.022, 0.003, 0, 0.0525, 0.057, 0, 0, 0, 2));
  anod.push(rbox(0.012, 0.014, 0.05, 0.003, 0, 0.0475, 0.075, 0, 0, 0, 2));
  anod.push(rbox(0.009, 0.014, 0.026, 0.003, -0.019, 0.050, 0.049, 0, 0, 0, 2));
  // barrel nut and the front of the receiver
  anod.push(rod(V(0, 0, -0.205), V(0, 0, -0.245), 0.0225, 18));

  // ---- lower receiver, magwell, trigger guard and controls
  anod.push(rbox(0.050, 0.046, 0.152, 0.006, 0, -0.040, -0.017, 0, 0, 0, 2));
  anod.push(rbox(0.046, 0.062, 0.060, 0.005, 0, -0.058, -0.060, 0, 0, 0, 2)); // flared magwell
  anod.push(rbox(0.050, 0.020, 0.040, 0.004, 0, -0.016, 0.036, 0, 0, 0, 2)); // the tang over the grip
  steel.push(tube([[0, -0.056, 0.005], [0, -0.080, 0.001], [0, -0.090, -0.018], [0, -0.086, -0.042], [0, -0.060, -0.050]], 0.0032, 6, 20));
  steel.push(rbox(0.004, 0.027, 0.009, 0.0015, 0, -0.072, -0.016, 0, -0.18, 0, 1)); // trigger, curved a little forward
  anod.push(rod(V(-0.0255, -0.030, 0.026), V(-0.0335, -0.030, 0.026), 0.0072, 12)); // selector (left)
  anod.push(rbox(0.004, 0.006, 0.028, 0.0015, -0.0345, -0.027, 0.036, 0, 0, 0.4, 1));
  anod.push(rod(V(0.0255, -0.043, -0.044), V(0.0335, -0.043, -0.044), 0.0058, 12)); // magazine release
  anod.push(rbox(0.004, 0.012, 0.016, 0.002, 0.026, -0.030, -0.024, 0, 0, 0, 1)); // bolt catch
  anod.push(rbox(0.007, 0.010, 0.011, 0.002, 0, -0.088, 0.011, 0, 0, 0, 1)); // trigger guard's hinge block

  // ---- grip: polymer, raked back, with a flared base and finger grooves
  const grip = rbox(0.034, 0.106, 0.043, 0.012, 0, -0.096, 0.060, 0, -0.43, 0, 3);
  poly.push(grip);
  poly.push(rbox(0.038, 0.014, 0.050, 0.006, 0, -0.147, 0.0795, 0, -0.43, 0, 2)); // base
  steel.push(rod(V(0, -0.045, 0.040), V(0, -0.128, 0.0705), 0.0035, 6)); // the grip screw
  steel.push(rod(V(0, -0.110, 0.025), V(0, -0.095, 0.020), 0.0028, 6));

  // ---- buffer tube and stock: telescoping, with a cheek rest and a rubber pad
  anod.push(rod(V(0, -0.0035, 0.045), V(0, -0.0035, 0.215), 0.0158, 20));
  anod.push(rod(V(0, -0.0035, 0.045), V(0, -0.0035, 0.060), 0.0195, 20)); // the castle nut
  poly.push(rbox(0.044, 0.076, 0.142, 0.012, 0, -0.027, 0.188, 0, 0, 0, 3));
  poly.push(rbox(0.034, 0.012, 0.100, 0.005, 0, 0.0175, 0.186, 0, 0, 0, 1)); // cheek riser
  anod.push(rbox(0.016, 0.014, 0.036, 0.004, 0, -0.058, 0.142, 0, 0, 0, 1)); // adjustment lever
  rubber.push(rbox(0.041, 0.092, 0.016, 0.006, 0, -0.030, 0.2585, 0, 0, 0, 3));
  steel.push(rbox(0.006, 0.026, 0.006, 0.002, 0, -0.072, 0.135, 0, 0, 0, 1)); // QD sling socket
  dark.push(box(0.0012, 0.0025, 0.1, 0.0222, -0.0045, 0.188)); // the stock's slide seam
  dark.push(box(0.0012, 0.0025, 0.1, -0.0222, -0.0045, 0.188));
  for (let i = 0; i < 5; i++) {
    dark.push(box(0.0012, 0.040, 0.0022, 0.0222, -0.030, 0.140 + i * 0.019));
    dark.push(box(0.0012, 0.040, 0.0022, -0.0222, -0.030, 0.140 + i * 0.019));
  }

  // ---- handguard: free-float, octagonal, M-LOK slots on three faces
  anod.push(rod(V(0, 0, -0.160), V(0, 0, -0.412), 0.0245, 8));
  anod.push(rod(V(0, 0, -0.158), V(0, 0, -0.166), 0.0272, 8)); // the cap at the receiver
  anod.push(rod(V(0, 0, -0.405), V(0, 0, -0.412), 0.0272, 8));
  for (let z = -0.19; z > -0.395; z -= 0.032) {
    dark.push(box(0.0012, 0.0085, 0.020, 0.0244, 0, z));
    dark.push(box(0.0012, 0.0085, 0.020, -0.0244, 0, z));
    dark.push(box(0.0085, 0.0012, 0.020, 0, -0.0244, z));
    dark.push(box(0.0012, 0.0085, 0.020, 0.0173, -0.0173, z, 0, 0, 0.785)); // the lower diagonals
    dark.push(box(0.0012, 0.0085, 0.020, -0.0173, -0.0173, z, 0, 0, -0.785));
  }

  // ---- barrel, gas block, front sight post and the flash hider
  steel.push(rod(V(0, 0, -0.40), V(0, 0, -0.52), 0.0108, 14));
  steel.push(rod(V(0, 0, -0.405), V(0, 0, -0.447), 0.0165, 14)); // gas block / sight base
  anod.push(rbox(0.0125, 0.037, 0.016, 0.003, 0, 0.0375, -0.430, 0, 0, 0, 1)); // the sight tower
  steel.push(rod(V(0, 0.050, -0.430), V(0, 0.066, -0.430), 0.0022, 6)); // post
  anod.push(rod(V(0, 0, -0.505), V(0, 0, -0.568), 0.0122, 14)); // flash hider
  anod.push(rod(V(0, 0, -0.505), V(0, 0, -0.511), 0.0138, 14));
  anod.push(rod(V(0, 0, -0.562), V(0, 0, -0.568), 0.0138, 14));
  for (let k = 0; k < 6; k++) {
    const a = (k / 6) * Math.PI * 2;
    dark.push(box(0.0035, 0.0035, 0.040, Math.cos(a) * 0.0123, Math.sin(a) * 0.0123, -0.536, 0, 0, 0));
  }
  dark.push(zDisc(0.0058, -0.5682, 0, 0, 12)); // the bore

  // ---- STANAG magazine: built below as its own part, so a reload can move it

  // ---- the red dot: base, body, hood, windows
  anod.push(rbox(0.034, 0.014, 0.064, 0.003, 0, 0.0595, -0.073, 0, 0, 0, 1)); // mount
  anod.push(rbox(0.012, 0.012, 0.012, 0.002, 0.014, 0.0605, -0.045, 0, 0, 0, 1)); // QD lever
  anod.push(zTube(0.0170, 0.0150, -0.0245, -0.1295, 0, 0.082, 28));
  anod.push(zTube(0.0188, 0.0150, -0.1180, -0.1295, 0, 0.082, 28)); // front hood ring
  anod.push(zTube(0.0182, 0.0150, -0.0245, -0.0345, 0, 0.082, 28)); // rear ring
  anod.push(rbox(0.014, 0.012, 0.016, 0.003, 0, 0.0975, -0.108, 0, 0, 0, 1)); // the turret
  steel.push(rod(V(0.0, 0.1065, -0.108), V(0.0, 0.1115, -0.108), 0.0048, 10)); // brightness knob
  anod.push(rod(V(0.0172, 0.082, -0.075), V(0.0232, 0.082, -0.075), 0.0042, 10)); // windage cap
  glass.push(zDisc(0.0150, -0.1286, 0, 0.082, 28));
  glass.push(zDisc(0.0150, -0.0252, 0, 0.082, 28));

  // ---- STANAG magazine, curved, with a floorplate and ribs
  const magOutline = [[0.036, -0.045], [0.038, -0.120], [0.047, -0.172], [0.063, -0.199], [0.090, -0.199], [0.087, -0.172], [0.080, -0.120], [0.079, -0.045]];
  mag.push(at(extrude(magOutline, 0.0235), 0, 0, 0, Math.PI / 2)); // the outline's x becomes -z
  for (let i = 0; i < 5; i++) {
    const t = i / 4;
    mag.push(box(0.0255, 0.0030, 0.050 - t * 0.006, 0, -0.058 - t * 0.108, -0.0585 - t * 0.008));
  }
  mag.push(rbox(0.026, 0.008, 0.032, 0.002, 0, -0.2005, -0.0715, 0, 0, 0, 1)); // floorplate

  const geos = {
    anod: merge(anod),
    steel: merge(steel),
    poly: merge(poly),
    dark: merge(dark),
    rubber: merge(rubber),
    mag: merge(mag),
    glass: merge(glass),
  };
  return geos;
}

/** The rifle as a group of meshes, plus the points other code needs. */
export function createRifle(mats, { optic = true } = {}) {
  if (PROTO) return createModelRifle(mats, { optic });
  const geos = rifleGeometries();
  const g = new THREE.Group();
  g.name = "ar15";
  const add = (key, mat, cast = false) => {
    const m = new THREE.Mesh(geos[key], mat);
    m.frustumCulled = false; // it rides on the camera; never culled
    m.castShadow = m.receiveShadow = false;
    g.add(m);
    return m;
  };
  add("anod", mats.anod);
  add("steel", mats.steel);
  add("poly", mats.poly);
  add("dark", mats.dark);
  add("rubber", mats.shell);
  const magGroup = new THREE.Group();
  const magMesh = new THREE.Mesh(geos.mag, mats.poly);
  magMesh.frustumCulled = false;
  magGroup.add(magMesh);
  g.add(magGroup);
  g.userData.mag = magGroup;
  if (optic) {
    const gl = add("glass", mats.opticGlass);
    gl.renderOrder = 5;
    // the dot: on the optic's axis, at the front window, so it sits on the aim line
    const dot = new THREE.Mesh(new THREE.CircleGeometry(0.0011, 10), mats.dot);
    dot.position.set(0, 0.082, -0.1005);
    dot.renderOrder = 6;
    dot.frustumCulled = false;
    const halo = new THREE.Mesh(new THREE.CircleGeometry(0.0042, 14), mats.dotHalo);
    halo.position.set(0, 0.082, -0.1007);
    halo.renderOrder = 6;
    halo.frustumCulled = false;
    g.add(dot, halo);
    g.userData.dot = dot;
    g.userData.halo = halo;
  }
  const muzzle = new THREE.Object3D();
  muzzle.position.copy(RIFLE.muzzle);
  g.add(muzzle);
  g.userData.muzzle = muzzle;
  return g;
}


/** The loaded model as a group, with the same hooks as the code-built rifle. */
function createModelRifle(mats, { optic }) {
  const g = new THREE.Group();
  g.name = "ar15";
  const magGroup = new THREE.Group();
  g.add(magGroup);
  for (const p of PROTO.parts) {
    const m = new THREE.Mesh(p.geo, mats.adopt(p.mat));
    m.frustumCulled = false;
    if (p.glass) m.renderOrder = 5;
    (p.mag ? magGroup : g).add(m);
  }
  g.userData.mag = magGroup;
  g.userData.sight = PROTO.sight.clone();
  if (optic) {
    // the reticle: a dot on the sight's axis just behind its window
    const dot = new THREE.Mesh(new THREE.CircleGeometry(0.0011, 10), mats.dot);
    dot.position.set(0, PROTO.sight.y, PROTO.sight.z + 0.004);
    dot.renderOrder = 6;
    dot.frustumCulled = false;
    const halo = new THREE.Mesh(new THREE.CircleGeometry(0.0045, 14), mats.dotHalo);
    halo.position.set(0, PROTO.sight.y, PROTO.sight.z + 0.0035);
    halo.renderOrder = 6;
    halo.frustumCulled = false;
    g.add(dot, halo);
    g.userData.dot = dot;
    g.userData.halo = halo;
  }
  const muzzle = new THREE.Object3D();
  muzzle.position.copy(PROTO.muzzle);
  g.add(muzzle);
  g.userData.muzzle = muzzle;
  return g;
}
