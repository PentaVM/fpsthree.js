// What the soldiers, the rifle and the shots are made of. The models' own
// materials (the AR-15's, the soldier's) go through the same shader patches as
// the yard's: every flood's cookie and the stacks' baked shadows
// (hmshadow.js), the headset's share (structures.js). So a soldier standing in
// a lane is lit by the lamps that light the lane, and stands in the shadow of
// the box beside it. The fire is drawn here too: textures painted once on a
// canvas, far brighter than white, so the picture's bloom takes them.
import * as THREE from "three";
import { withHeightShadow } from "./hmshadow.js";
import { withHeadset } from "./structures.js";

// Light that adds to what is behind it and leaves the picture's coverage
// alone: the hands' picture (main.js) keeps where something solid is in its
// alpha, and a flash over the sky must not turn the sky solid.
function glowing(params) {
  const m = new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, side: THREE.DoubleSide, ...params });
  m.blending = THREE.CustomBlending;
  m.blendEquation = THREE.AddEquation;
  m.blendSrc = THREE.SrcAlphaFactor;
  m.blendDst = THREE.OneFactor;
  m.blendSrcAlpha = THREE.ZeroFactor;
  m.blendDstAlpha = THREE.OneFactor;
  return m;
}

const canvas = (n) => {
  const c = document.createElement("canvas");
  c.width = c.height = n;
  return c;
};
const texture = (c) => {
  const t = new THREE.CanvasTexture(c);
  t.flipY = false; // (as every canvas on this page: rows from the top, v = 0 at row 0)
  t.colorSpace = THREE.NoColorSpace;
  t.generateMipmaps = true;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  return t;
};
// a small deterministic noise for the flame's tongues
const rnd = (() => {
  let s = 1234567;
  return () => ((s = (s * 16807) % 2147483647) / 2147483647);
})();

/** The flash seen from behind the muzzle: a white-hot core, a few uneven
 *  petals of burning gas and a soft orange glow round them. */
function starTexture() {
  const N = 256, c = canvas(N), g = c.getContext("2d");
  const img = g.createImageData(N, N);
  const petals = 5 + Math.floor(rnd() * 2);
  const ph = [], len = [], wid = [];
  for (let i = 0; i < petals; i++) {
    ph.push((i / petals) * Math.PI * 2 + (rnd() - 0.5) * 0.5);
    len.push(0.55 + rnd() * 0.45);
    wid.push(0.12 + rnd() * 0.1);
  }
  for (let y = 0; y < N; y++)
    for (let x = 0; x < N; x++) {
      const u = (x + 0.5) / N * 2 - 1, v = (y + 0.5) / N * 2 - 1;
      const r = Math.hypot(u, v), a = Math.atan2(v, u);
      let petal = 0;
      for (let i = 0; i < petals; i++) {
        let d = a - ph[i];
        d = Math.atan2(Math.sin(d), Math.cos(d));
        const w = wid[i] * (1 - Math.min(1, r / len[i])) + 0.02;
        petal = Math.max(petal, Math.exp(-(d * d) / (w * w)) * Math.max(0, 1 - r / len[i]) ** 1.4);
      }
      const core = Math.exp(-(r * r) / 0.012);
      const glow = Math.exp(-(r * r) / 0.12) * 0.35;
      const i4 = (y * N + x) * 4;
      // white core, yellow petals, orange edge: stored as colour, scaled up by the material
      const k = Math.min(1, core + petal * 0.85 + glow);
      img.data[i4] = 255 * Math.min(1, k * 1.0);
      img.data[i4 + 1] = 255 * Math.min(1, core + petal * 0.62 + glow * 0.55);
      img.data[i4 + 2] = 255 * Math.min(1, core * 0.9 + petal * 0.25 + glow * 0.15);
      img.data[i4 + 3] = 255 * k;
    }
  g.putImageData(img, 0, 0);
  return texture(c);
}

/** The flash seen from the side: a plume from the muzzle (v = 0) to its tip
 *  (v = 1), hottest at the base, torn into tongues. */
function plumeTexture() {
  const W = 128, H = 256, c = document.createElement("canvas");
  c.width = W;
  c.height = H;
  const g = c.getContext("2d"), img = g.createImageData(W, H);
  const waves = [0, 1, 2, 3].map(() => [rnd() * 6.28, 3 + rnd() * 6, 0.05 + rnd() * 0.05]);
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const v = (y + 0.5) / H, u = (x + 0.5) / W - 0.5;
      // a shock diamond a fifth of the way out, then a widening, fading plume
      const width = 0.06 + 0.3 * Math.sin(Math.min(1, v * 1.3) * Math.PI * 0.85) * (1 - v * 0.4);
      let off = 0;
      for (const [p, f, a] of waves) off += Math.sin(v * f * 6.28 + p) * a * v;
      const d = (u - off) / width;
      const body = Math.exp(-d * d * 2.2) * (1 - v) ** 0.9 * Math.min(1, v * 14);
      const diamond = Math.exp(-((v - 0.18) ** 2) / 0.002) * Math.exp(-u * u / 0.004) * 0.7;
      const k = Math.min(1, body + diamond);
      const i4 = (y * W + x) * 4;
      img.data[i4] = 255 * k;
      img.data[i4 + 1] = 255 * Math.min(1, k * (0.5 + 0.5 * (1 - v)));
      img.data[i4 + 2] = 255 * Math.min(1, k * 0.35 * (1 - v));
      img.data[i4 + 3] = 255 * k;
    }
  g.putImageData(img, 0, 0);
  return texture(c);
}

/** A round, soft dot for sparks and embers. */
function dotTexture() {
  const N = 64, c = canvas(N), g = c.getContext("2d");
  const gr = g.createRadialGradient(N / 2, N / 2, 0, N / 2, N / 2, N / 2);
  gr.addColorStop(0, "rgba(255,255,255,1)");
  gr.addColorStop(0.25, "rgba(255,255,255,0.8)");
  gr.addColorStop(1, "rgba(255,255,255,0)");
  g.fillStyle = gr;
  g.fillRect(0, 0, N, N);
  return texture(c);
}

/** All the materials, painted once. */
export function createActorMaterials({ renderer, env, uniforms, plain = false }) {
  const mats = {};
  const star = starTexture(), plume = plumeTexture(), dot = dotTexture();
  // muzzle flash and tracers: emissive, drawn over the picture's own bloom
  mats.flashStar = glowing({ map: star, color: new THREE.Color(14, 8, 3.4) });
  mats.flashSide = glowing({ map: plume, color: new THREE.Color(10, 5.4, 2) });
  mats.flash = glowing({ map: star, color: new THREE.Color(9, 5.2, 2.2) });
  mats.tracer = glowing({ color: new THREE.Color(8, 5, 1.6) });
  mats.spark = glowing({ map: dot, color: new THREE.Color(8, 4.2, 1.4) });
  mats.dotMap = dot;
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
  return mats;
}
