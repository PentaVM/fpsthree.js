// What the people and the rifle are made of. Geometry is merged per material
// with texture coordinates laid out in metres (so a 4096 px sheet is 0.8 m
// across wherever it lands), and the materials go through the same shader
// patches as the yard's own: every flood's cookie and the stacks' baked
// shadows (hmshadow.js), the headset's share (structures.js), the same wet
// look. So a soldier standing in a lane is lit by the lamps that light the
// lane, and stands in the shadow of the box beside it.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { withHeightShadow } from "./hmshadow.js";
import { withHeadset } from "./structures.js";
import { paintSheets } from "./textures.js";

/** Metres of surface a texture sheet covers. */
export const TILE = 0.8;

/** Merge geometries into one, un-indexed, with texture coordinates projected
 *  along each triangle's dominant axis in metres (camouflage hides the seams). */
export function merge(list, tile = TILE) {
  const parts = list.filter(Boolean).map((g) => {
    const n = g.index ? g.toNonIndexed() : g.clone();
    for (const k of Object.keys(n.attributes)) if (k !== "position" && k !== "normal") n.deleteAttribute(k);
    if (!n.attributes.normal) n.computeVertexNormals();
    return n;
  });
  const g = mergeGeometries(parts, false);
  const p = g.attributes.position;
  const uv = new Float32Array(p.count * 2);
  const a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3(), nrm = new THREE.Vector3();
  for (let i = 0; i < p.count; i += 3) {
    a.fromBufferAttribute(p, i);
    b.fromBufferAttribute(p, i + 1);
    c.fromBufferAttribute(p, i + 2);
    nrm.crossVectors(b.clone().sub(a), c.clone().sub(a));
    const ax = Math.abs(nrm.x), ay = Math.abs(nrm.y), az = Math.abs(nrm.z);
    for (let j = 0; j < 3; j++) {
      const v = j === 0 ? a : j === 1 ? b : c;
      let u, w;
      if (ax >= ay && ax >= az) (u = v.z), (w = v.y);
      else if (ay >= az) (u = v.x), (w = v.z);
      else (u = v.x), (w = v.y);
      uv[(i + j) * 2] = u / tile;
      uv[(i + j) * 2 + 1] = w / tile;
    }
  }
  g.setAttribute("uv", new THREE.BufferAttribute(uv, 2));
  g.computeBoundingSphere();
  g.computeBoundingBox();
  return g;
}

/** All the materials, painted once. */
export function createActorMaterials({ renderer, env, uniforms, rand, plain = false }) {
  const sheets = paintSheets({ renderer, rand });
  const mk = (sheet, params, normalScale = 0.7) => {
    const m = new THREE.MeshStandardMaterial({
      envMap: env,
      envMapIntensity: 0.55,
      ...params,
    });
    if (sheet) {
      m.map = sheet.map;
      m.normalMap = sheet.normal;
      m.normalScale.set(normalScale, normalScale);
    }
    if (!plain) {
      m.onBeforeCompile = (s) => {
        withHeightShadow(s, uniforms);
        withHeadset(s, uniforms);
      };
      m.customProgramCacheKey = () => "tt-actor";
    }
    return m;
  };
  const mats = {
    // camouflage uniform and plate carrier, soaked by the rain
    cloth: mk(sheets.cloth, { color: 0xffffff, roughness: 0.78, metalness: 0 }, 0.9),
    // padded synthetic-leather glove
    glove: mk(sheets.glove, { color: 0xffffff, roughness: 0.55, metalness: 0 }, 1.0),
    // the plate carrier: the same cloth, darker and flatter
    vest: mk(sheets.cloth, { color: 0x8d8a78, roughness: 0.85, metalness: 0 }, 0.9),
    // hard-shell knuckle guards, TPR panels, boots: black rubber/plastic
    shell: mk(sheets.metal, { color: 0x1c1d1e, roughness: 0.5, metalness: 0.05 }, 0.6),
    boot: mk(sheets.glove, { color: 0x7d6c55, roughness: 0.4, metalness: 0 }, 0.8),
    // the rifle: hard-anodised receiver, phosphated steel, glass-filled polymer
    anod: mk(sheets.metal, { color: 0xffffff, roughness: 0.38, metalness: 0.85 }, 0.55),
    steel: mk(sheets.metal, { color: 0xbdbdbd, roughness: 0.46, metalness: 0.9 }, 0.5),
    poly: mk(sheets.metal, { color: 0x6f6f6f, roughness: 0.62, metalness: 0.05 }, 1.1),
    dark: new THREE.MeshStandardMaterial({ color: 0x050505, roughness: 0.85, metalness: 0 }),
    // helmet shell and goggle lens
    helmet: mk(sheets.cloth, { color: 0xb9b49a, roughness: 0.7, metalness: 0 }, 0.9),
    lens: new THREE.MeshStandardMaterial({ color: 0x0a1218, roughness: 0.08, metalness: 0.3, envMap: env, envMapIntensity: 1.6 }),
    face: mk(sheets.cloth, { color: 0x4a4638, roughness: 0.95, metalness: 0 }, 1.0), // balaclava
  };
  for (const key of plain ? [] : ["dark", "lens"]) {
    mats[key].onBeforeCompile = (s) => {
      withHeightShadow(s, uniforms);
      withHeadset(s, uniforms);
    };
    mats[key].customProgramCacheKey = () => "tt-actor";
  }
  // the optic's sight picture: a dot far brighter than white, so it blooms
  mats.dot = new THREE.MeshBasicMaterial({ color: new THREE.Color(14, 0.5, 0.35), toneMapped: false, depthWrite: false });
  mats.dotHalo = new THREE.MeshBasicMaterial({ color: new THREE.Color(2.2, 0.08, 0.05), transparent: true, opacity: 0.5, depthWrite: false, blending: THREE.AdditiveBlending });
  mats.opticGlass = new THREE.MeshStandardMaterial({ color: 0x20323a, roughness: 0.04, metalness: 0.5, transparent: true, opacity: 0.16, depthWrite: false, envMap: env, envMapIntensity: 2.2, side: THREE.DoubleSide });
  // muzzle flash and tracers: emissive, drawn over the picture's own bloom
  mats.flash = new THREE.MeshBasicMaterial({ color: new THREE.Color(9, 5.2, 2.2), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide });
  mats.tracer = new THREE.MeshBasicMaterial({ color: new THREE.Color(8, 5, 1.6), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending });
  mats.spark = new THREE.MeshBasicMaterial({ color: new THREE.Color(8, 4.2, 1.4), transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide });
  // a material that came with a model file (the AR-15's): the same lighting and shadows as the rest
  mats.adopt = (m) => {
    if (m.userData.adopted) return m;
    m.userData.adopted = true;
    m.envMap = env;
    m.envMapIntensity = 0.9;
    m.side = THREE.FrontSide;
    if (m.name === "Glass_Low") {
      m.transparent = true;
      m.depthWrite = false;
      m.side = THREE.DoubleSide;
      m.opacity = Math.min(m.opacity, 0.5);
    }
    if (m.emissiveMap) m.emissiveIntensity = 0.6;
    for (const t of [m.map, m.normalMap, m.metalnessMap, m.emissiveMap]) if (t) t.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    if (!plain) {
      m.onBeforeCompile = (s) => {
        withHeightShadow(s, uniforms);
        withHeadset(s, uniforms);
      };
      m.customProgramCacheKey = () => "tt-actor-glb";
    }
    m.needsUpdate = true;
    return m;
  };
  mats.sheets = sheets;
  return mats;
}
