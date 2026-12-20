// What a shot leaves behind. Brass from the rifle's own cartridge model
// (rifle.js) that spins out of the ejection port, rings on the concrete and
// stays there; empty magazines that clatter down; sparks off steel, a lit
// puff of paint and rust, water and grit thrown up from the soaked apron,
// blood mist and drops that spatter the ground; holes left in the walls;
// tracers that travel, not beams. Everything is a pool drawn in one call
// (InstancedMesh), moved on the CPU: a few hundred matrices a frame.
//
// Two spaces: what is held (the rifle's casings, at first) is drawn in the
// hands' own pass (viewmodel.js, VM_LAYER) and joins the world once it is
// out of sight, where the world's lens takes over.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import { rifleModel, createMagazine } from "./rifle.js";
import { createGunMagazine } from "./weapons.js";
import { lensDistort } from "./engine.js";
import { withHeightShadow } from "./hmshadow.js";
import { withHeadset } from "./structures.js";
import { VM_LAYER } from "./viewmodel.js";
import { QUAY_Z } from "./structures.js";
import { twinMaterial } from "./soldiermodel.js";

const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
// scratch for the per-particle loops (nothing is allocated in a frame)
const fxN = new THREE.Vector3(), fxL = new THREE.Vector3(), fxC = new THREE.Color();
const rnd = (a, b) => a + Math.random() * (b - a);
const G = 9.81;

// ---------------------------------------------------------------- painted once
function canvasTex(n, paint, srgb = true) {
  const c = document.createElement("canvas");
  c.width = c.height = n;
  paint(c.getContext("2d"), n);
  const t = new THREE.CanvasTexture(c);
  t.flipY = false;
  t.colorSpace = srgb ? THREE.SRGBColorSpace : THREE.NoColorSpace;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  return t;
}
/** A puff: soft, lumpy, brighter at its heart. */
function smokeTexture() {
  return canvasTex(128, (g, n) => {
    const img = g.createImageData(n, n);
    const blobs = [];
    for (let i = 0; i < 14; i++) blobs.push([rnd(0.3, 0.7), rnd(0.3, 0.7), rnd(0.12, 0.26)]);
    for (let y = 0; y < n; y++)
      for (let x = 0; x < n; x++) {
        const u = (x + 0.5) / n, v = (y + 0.5) / n;
        let d = 0;
        for (const [bx, by, br] of blobs) d += Math.exp(-((u - bx) ** 2 + (v - by) ** 2) / (br * br));
        const edge = Math.max(0, 1 - Math.hypot(u - 0.5, v - 0.5) * 2);
        const a = Math.min(1, d * 0.28) * edge ** 0.7;
        const i4 = (y * n + x) * 4;
        img.data[i4] = img.data[i4 + 1] = img.data[i4 + 2] = 255;
        img.data[i4 + 3] = 255 * a;
      }
    g.putImageData(img, 0, 0);
  });
}
/** A hole in painted steel: the hole, a dent ring of bare bright metal, scorched paint round it. */
function holeTexture(kind) {
  return canvasTex(128, (g, n) => {
    const c = n / 2;
    const ring = (r0, r1, col) => {
      const gr = g.createRadialGradient(c, c, r0, c, c, r1);
      gr.addColorStop(0, col);
      gr.addColorStop(1, col.replace(/[\d.]+\)$/, "0)"));
      g.fillStyle = gr;
      g.beginPath();
      g.arc(c, c, r1, 0, Math.PI * 2);
      g.fill();
    };
    if (kind === "metal") {
      ring(n * 0.08, n * 0.48, "rgba(20,16,12,0.75)"); // soot
      // chipped paint: bright steel showing in a jagged ring
      g.fillStyle = "rgba(190,188,182,0.95)";
      g.beginPath();
      for (let i = 0; i <= 24; i++) {
        const a = (i / 24) * Math.PI * 2, r = n * (0.16 + Math.random() * 0.09);
        g.lineTo(c + Math.cos(a) * r, c + Math.sin(a) * r);
      }
      g.fill();
      ring(0, n * 0.11, "rgba(4,3,3,1)");
      ring(0, n * 0.06, "rgba(0,0,0,1)");
    } else if (kind === "ground") {
      ring(n * 0.05, n * 0.46, "rgba(150,146,138,0.55)"); // the pale crushed concrete
      for (let i = 0; i < 10; i++) {
        g.fillStyle = "rgba(30,28,26,0.7)";
        const a = Math.random() * 6.28, r = Math.random() * n * 0.3;
        g.beginPath();
        g.arc(c + Math.cos(a) * r, c + Math.sin(a) * r, n * rnd(0.015, 0.04), 0, 6.28);
        g.fill();
      }
      ring(0, n * 0.16, "rgba(8,8,8,1)");
    } else {
      // blood on wet concrete: a dark, uneven splash
      for (let i = 0; i < 18; i++) {
        const a = Math.random() * 6.28, r = Math.random() ** 1.6 * n * 0.38, s = n * rnd(0.03, 0.1) * (1 - r / (n * 0.5));
        const gr = g.createRadialGradient(c + Math.cos(a) * r, c + Math.sin(a) * r, 0, c + Math.cos(a) * r, c + Math.sin(a) * r, s);
        gr.addColorStop(0, "rgba(70,4,4,0.95)");
        gr.addColorStop(1, "rgba(70,4,4,0)");
        g.fillStyle = gr;
        g.fillRect(0, 0, n, n);
      }
      ring(0, n * 0.2, "rgba(60,3,3,0.9)");
    }
  });
}

/** Lit, see-through cards: one material for smoke, mist, droplets and grit, with an alpha per card. */
// the night's own light, scattered in a puff from every side (the floods'
// glow in the rain): what lifts smoke out of the dark the way it does there
const SCATTER = { value: new THREE.Color(0.45, 0.37, 0.29) };
function litCards({ map, uniforms, max, layer = 0, depthTest = true, shadowed = true }) {
  const mat = new THREE.MeshStandardMaterial({ map, transparent: true, depthWrite: false, depthTest, roughness: 1, metalness: 0, side: THREE.DoubleSide });
  mat.onBeforeCompile = (s) => {
    s.uniforms.uScatter = SCATTER;
    if (shadowed) {
      withHeightShadow(s, uniforms);
      withHeadset(s, uniforms);
    }
    s.vertexShader = s.vertexShader
      .replace("#include <common>", "#include <common>\nattribute float aAlpha; attribute vec3 aGlow; varying float vAlpha; varying vec3 vGlow;")
      .replace("#include <begin_vertex>", "#include <begin_vertex>\nvAlpha = aAlpha; vGlow = aGlow;");
    s.fragmentShader = s.fragmentShader
      .replace("#include <common>", "#include <common>\nvarying float vAlpha; varying vec3 vGlow; uniform vec3 uScatter;")
      .replace("#include <color_fragment>", "#include <color_fragment>\ndiffuseColor.a *= vAlpha;")
      // a puff is lit through, not only on its face: the lamps behind it glow in it too (the light it gets from the flash or a fire is aGlow)
      .replace("#include <emissivemap_fragment>", "#include <emissivemap_fragment>\ntotalEmissiveRadiance += vGlow + diffuseColor.rgb * uScatter;");
  };
  mat.customProgramCacheKey = () => "tt-cards" + (shadowed ? 1 : 0);
  const geo = new THREE.PlaneGeometry(1, 1);
  const alpha = new THREE.InstancedBufferAttribute(new Float32Array(max), 1);
  const glow = new THREE.InstancedBufferAttribute(new Float32Array(max * 3), 3);
  alpha.setUsage(THREE.DynamicDrawUsage);
  glow.setUsage(THREE.DynamicDrawUsage);
  geo.setAttribute("aAlpha", alpha);
  geo.setAttribute("aGlow", glow);
  const mesh = new THREE.InstancedMesh(geo, mat, max);
  mesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  mesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(max * 3), 3);
  mesh.instanceColor.setUsage(THREE.DynamicDrawUsage);
  mesh.frustumCulled = false;
  mesh.count = 0;
  mesh.layers.set(layer);
  mesh.renderOrder = 2;
  return { mesh, alpha, glow };
}

export function createEffects({ scene, camera, mats, sound, uniforms }) {
  // (lookdev: ?scatter= scales the night's light in the smoke)
  const sp = new URLSearchParams(location.search);
  if (sp.has("scatter")) SCATTER.value.multiplyScalar(Number(sp.get("scatter")));
  const groundAt = (x, z) => (z < QUAY_Z ? -3 : 0); // the quay's edge: beyond it, the sea
  const camPos = V(), camRight = V(), tmp = V(), tmp2 = V(), tmp3 = V();
  const panOf = (p) => {
    tmp.copy(p).sub(camPos);
    const d = tmp.length() || 1;
    return { pan: Math.max(-1, Math.min(1, tmp.dot(camRight) / d)), dist: d };
  };
  const M = new THREE.Matrix4(), Q = new THREE.Quaternion(), S = V(1, 1, 1), E = new THREE.Euler();
  const UP = V(0, 1, 0);

  // ============================================================ cards: smoke, mist, droplets, grit
  const smokeMap = smokeTexture();
  const CARDS = 220;
  const cards = litCards({ map: smokeMap, uniforms, max: CARDS });
  scene.add(cards.mesh);
  // the grenades' smoke: big, slow, long-lived cards in a pool of their own
  // (the impacts' puffs come and go too fast to share one with them)
  const CLOUDS = 260;
  const clouds = litCards({ map: smokeMap, uniforms, max: CLOUDS });
  scene.add(clouds.mesh);
  const cloudList = [];
  const dropMap = mats.dotMap;
  const DROPS = 260;
  const drops = litCards({ map: dropMap, uniforms, max: DROPS });
  scene.add(drops.mesh);
  // each: position, velocity, age, life, size0, size1, colour, alpha0, spin, rise, drag, gravity, kind
  const puffs = [], bits = [];
  function puff(p, o) {
    if (puffs.length >= CARDS) puffs.shift();
    puffs.push({
      p: p.clone(),
      v: o.v ? o.v.clone() : V(rnd(-0.2, 0.2), rnd(0.1, 0.4), rnd(-0.2, 0.2)),
      age: 0,
      life: o.life ?? rnd(0.8, 1.6),
      s0: o.s0 ?? 0.15,
      s1: o.s1 ?? 0.8,
      c: o.c ?? [0.5, 0.5, 0.5],
      a: o.a ?? 0.5,
      rot: Math.random() * 6.28,
      spin: rnd(-1, 1) * (o.spin ?? 0.6),
      drag: o.drag ?? 3,
      glow: o.glow ?? 0,
    });
  }
  function bit(p, v, o) {
    if (bits.length >= DROPS) bits.shift();
    bits.push({ p: p.clone(), v: v.clone(), age: 0, life: o.life ?? 1, size: o.size ?? 0.01, c: o.c ?? [0.6, 0.6, 0.6], a: o.a ?? 1, stretch: o.stretch ?? 3, onGround: o.onGround ?? null, gravity: o.gravity ?? 1, drag: o.drag ?? 0.4 });
  }

  // ============================================================ sparks and flashes: light, added
  const SPARKS = 200;
  const sparkGeo = new THREE.PlaneGeometry(1, 1).translate(-0.5, 0, 0); // drawn from the head back along the path
  const sparkMesh = new THREE.InstancedMesh(sparkGeo, mats.spark, SPARKS);
  sparkMesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  sparkMesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(SPARKS * 3), 3);
  sparkMesh.frustumCulled = false;
  sparkMesh.count = 0;
  sparkMesh.renderOrder = 3;
  scene.add(sparkMesh);
  const sparks = [];
  function spark(p, v, life, hot = 1, size = 0.012) {
    if (sparks.length >= SPARKS) sparks.shift();
    sparks.push({ p: p.clone(), v: v.clone(), age: 0, life, hot, size, bounced: false });
  }

  // ============================================================ tracers that travel
  const TR = 24;
  const trGeo = new THREE.BoxGeometry(1, 1, 1).translate(0, 0, -0.5);
  const trMesh = new THREE.InstancedMesh(trGeo, mats.tracer, TR);
  trMesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  trMesh.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(TR * 3), 3);
  trMesh.frustumCulled = false;
  trMesh.count = 0;
  trMesh.renderOrder = 3;
  scene.add(trMesh);
  const tracers = [];

  // ============================================================ holes and stains
  const mkDecals = (map, params, max) => {
    const m = new THREE.MeshStandardMaterial({ map, transparent: true, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -4, ...params });
    m.onBeforeCompile = (s) => {
      withHeightShadow(s, uniforms);
      withHeadset(s, uniforms);
    };
    m.customProgramCacheKey = () => "tt-decal";
    const mesh = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1), m, max);
    mesh.count = 0;
    mesh.frustumCulled = false;
    mesh.renderOrder = 1;
    scene.add(mesh);
    return { mesh, n: 0, max };
  };
  const decals = {
    metal: mkDecals(holeTexture("metal"), { roughness: 0.45, metalness: 0.6 }, 120),
    ground: mkDecals(holeTexture("ground"), { roughness: 0.9, metalness: 0 }, 80),
    blood: mkDecals(holeTexture("blood"), { roughness: 0.2, metalness: 0 }, 60),
  };
  function decal(kind, p, n, size) {
    const d = decals[kind];
    const i = d.n++ % d.max;
    Q.setFromUnitVectors(V(0, 0, 1), n);
    Q.multiply(new THREE.Quaternion().setFromAxisAngle(V(0, 0, 1), Math.random() * 6.28));
    M.compose(tmp.copy(p).addScaledVector(n, 0.003), Q, S.set(size, size, 1));
    d.mesh.setMatrixAt(i, M);
    d.mesh.count = Math.min(d.max, d.n);
    d.mesh.instanceMatrix.needsUpdate = true;
  }

  // ============================================================ brass
  const R = rifleModel();
  const keep = (g) => {
    g = g.index ? g.toNonIndexed() : g.clone();
    for (const k of Object.keys(g.attributes)) if (!["position", "normal", "uv"].includes(k)) g.deleteAttribute(k);
    if (!g.attributes.uv) g.setAttribute("uv", new THREE.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    return g;
  };
  const caseGeo = mergeGeometries([keep(R.casing), keep(R.casingMouth)], true);
  // centred on its middle, so it tumbles about its centre of mass
  caseGeo.translate(0, -R.caseLen * 0.5, 0);
  const caseMats = [mats.adopt(R.roundMat), new THREE.MeshStandardMaterial({ color: 0x050403, roughness: 0.9 })];
  const MAXCASE = 90;
  // (copies of the materials: the round's own is drawn on plain meshes too, the
  // magazines', and one material on instanced and plain meshes is looked up
  // again at every draw)
  const caseMesh = new THREE.InstancedMesh(caseGeo, caseMats.map(twinMaterial), MAXCASE);
  caseMesh.instanceMatrix.setUsage(THREE.DynamicDrawUsage);
  caseMesh.count = 0;
  caseMesh.frustumCulled = false;
  scene.add(caseMesh);
  const cases = []; // in the world
  // in the hands' pass: a few, while they fly out of the port
  const heldCases = [];
  const HELD = 6;
  const heldGroup = new THREE.Group();
  for (let i = 0; i < HELD; i++) {
    const m = new THREE.Mesh(caseGeo, caseMats);
    m.visible = false;
    m.frustumCulled = false;
    m.layers.set(VM_LAYER);
    heldGroup.add(m);
    heldCases.push({ m, v: V(), w: V(), t: -1 });
  }
  let heldI = 0;
  camera.add(heldGroup);
  const camQ = new THREE.Quaternion(), camQi = new THREE.Quaternion();

  // ============================================================ magazines on the ground
  const mags = [];
  for (let i = 0; i < 5; i++) {
    const g = createMagazine(mats);
    g.visible = false;
    scene.add(g);
    mags.push({ g, v: V(), w: V(), t: -1, rest: false, id: "ar15" });
  }
  let magI = 0;
  // the other guns' magazines: a few of each, made the first time one drops
  const gunMags = new Map();
  const magOf = (id) => {
    if (id === "ar15") return mags[magI++ % 5];
    let pool = gunMags.get(id);
    if (!pool) {
      pool = { i: 0, list: [] };
      for (let i = 0; i < 3; i++) {
        const g = createGunMagazine(id, mats);
        g.visible = false;
        scene.add(g);
        const m = { g, v: V(), w: V(), t: -1, rest: false, id };
        pool.list.push(m);
        mags.push(m);
      }
      gunMags.set(id, pool);
    }
    return pool.list[pool.i++ % pool.list.length];
  };

  // ============================================================ helpers
  /** Where in the world a point of the hands' picture is: the same spot on
   *  the screen through the world's lens, at the same depth. For the muzzle's
   *  tracer, smoke and light, so they leave the rifle where it is drawn. */
  const pc = V();
  function heldToWorld(obj, vmCam, out) {
    obj.getWorldPosition(out);
    pc.copy(out);
    camera.worldToLocal(pc);
    const depth = Math.max(0.05, -pc.z);
    tmp3.copy(pc).applyMatrix4(vmCam.projectionMatrix);
    const aspect = camera.aspect;
    const [sx, sy] = lensDistort((tmp3.x * aspect) / 2, tmp3.y / 2, aspect, uniforms.uLensK.value);
    const th = Math.tan(THREE.MathUtils.degToRad(camera.fov / 2));
    out.set(((sx * 2) / aspect) * th * aspect * depth, sy * 2 * th * depth, -depth);
    return camera.localToWorld(out);
  }
  const bloodC = () => [rnd(0.3, 0.42), 0.02, 0.015];

  // ============================================================ the API
  const api = {
    heldToWorld,
    /** A spent case out of the ejection port (eject: the port's Object3D in the hands' space). */
    casing(eject) {
      const h = heldCases[heldI++ % HELD];
      eject.updateWorldMatrix(true, false);
      // the rifle's turn in the camera's space
      const rifleQuat = eject.getWorldQuaternion(new THREE.Quaternion()).premultiply(camera.getWorldQuaternion(new THREE.Quaternion()).invert());
      // into the camera's own space
      tmp.setFromMatrixPosition(eject.matrixWorld);
      camera.worldToLocal(tmp);
      h.m.position.copy(tmp);
      h.m.quaternion.copy(rifleQuat).multiply(Q.setFromEuler(E.set(0, 0, -Math.PI / 2))); // lying in the chamber, base back
      // out to the right, up and a little back, as the AR's deflector throws it
      h.v.set(rnd(2.2, 3.2), rnd(1.0, 1.8), rnd(0.2, 0.8)).applyQuaternion(rifleQuat);
      h.w.set(rnd(-30, -18), rnd(-8, 8), rnd(-6, 6));
      h.t = 0;
      h.m.visible = true;
    },
    /** A spent case out of a port drawn in the world (the third-person rifle): straight into the world's cases. */
    worldCasing(eject) {
      eject.updateWorldMatrix(true, false);
      const q = eject.getWorldQuaternion(new THREE.Quaternion());
      if (cases.length >= MAXCASE) cases.shift();
      const v = V(rnd(2.2, 3.2), rnd(1.0, 1.8), rnd(0.2, 0.8)).applyQuaternion(q);
      const w = V(rnd(-30, -18), rnd(-8, 8), rnd(-6, 6)).applyQuaternion(q);
      cases.push({ p: V().setFromMatrixPosition(eject.matrixWorld), q: q.multiply(Q.setFromEuler(E.set(0, 0, -Math.PI / 2))), v, w, rest: false, bounces: 0 });
    },
    /** The magazine let go in a reload: its world matrix and velocity; loaded: rounds still in it. */
    dropMagazine(matrixWorld, vel, loaded = false, id = "ar15") {
      const m = magOf(id);
      matrixWorld.decompose(m.g.position, m.g.quaternion, m.g.scale);
      m.g.scale.set(1, 1, 1);
      m.v.copy(vel);
      m.w.set(rnd(-4, 4), rnd(-2, 2), rnd(-4, 4));
      m.t = 0;
      m.rest = false;
      m.g.visible = true;
      m.g.userData.round.visible = loaded;
    },
    /** A card of grenade smoke: p, { v, s0, s1, grow (s to full size), life, hold (share of life at full), c, a, drag, rise }. */
    cloud(p, o = {}) {
      if (cloudList.length >= CLOUDS) cloudList.shift();
      cloudList.push({ p: p.clone(), v: o.v ? o.v.clone() : V(), age: 0, life: o.life ?? 20, s0: o.s0 ?? 0.4, s1: o.s1 ?? 3, grow: o.grow ?? 3, hold: o.hold ?? 0.7, c: o.c ?? [0.6, 0.6, 0.6], a: o.a ?? 0.8, drag: o.drag ?? 1.2, rise: o.rise ?? 0.05, rot: Math.random() * 6.28, spin: rnd(-0.15, 0.15), glow: o.glow ?? 0 });
    },
    /** A frag going off at p: the flash, the fireball, the fragments and grit, the dust and the scorch. */
    explosion(p) {
      const g = tmp3.copy(p);
      const ground = g.y < 0.6;
      // the flash: a white-hot card that is gone in a blink
      puff(tmp.copy(g).add(V(0, 0.4, 0)), { v: V(0, 0.5, 0), s0: 1.8, s1: 3.2, c: [0.5, 0.4, 0.3], a: 1, life: 0.12, glow: 30, drag: 1 });
      for (let i = 0; i < 60; i++) {
        const v = V(rnd(-1, 1), rnd(ground ? 0.05 : -1, 1), rnd(-1, 1)).normalize().multiplyScalar(rnd(10, 38));
        spark(g, v, rnd(0.15, 0.7), rnd(2, 4), rnd(0.01, 0.02));
      }
      // the fireball: a few glowing cards, gone in a blink
      for (let i = 0; i < 7; i++) puff(tmp.copy(g).add(V(rnd(-0.4, 0.4), rnd(0.1, 0.7), rnd(-0.4, 0.4))), { v: V(rnd(-2, 2), rnd(1, 3), rnd(-2, 2)), s0: 0.5, s1: rnd(1.6, 2.4), c: [0.35, 0.25, 0.18], a: 0.9, life: rnd(0.3, 0.5), glow: 6, drag: 6 });
      // dust and smoke thrown up, dark, hanging a while
      for (let i = 0; i < 14; i++) {
        const a = Math.random() * 6.28, out = rnd(1, 4.5);
        api.cloud(tmp.copy(g).add(V(rnd(-0.3, 0.3), rnd(0.2, 1.2), rnd(-0.3, 0.3))), { v: V(Math.cos(a) * out, rnd(0.8, 2.6), Math.sin(a) * out), s0: 0.6, s1: rnd(2.2, 3.6), grow: 1.2, life: rnd(4, 7), hold: 0.25, c: [0.5, 0.47, 0.44], a: 0.85, drag: 1.4, rise: 0.25 });
      }
      // grit and water out in a crown, falling back
      for (let i = 0; i < 46; i++) {
        const a = Math.random() * 6.28, up = rnd(2, 9), out = rnd(1.5, 7);
        bit(g, V(Math.cos(a) * out, up, Math.sin(a) * out), { size: rnd(0.008, 0.02), c: Math.random() < 0.5 ? [0.22, 0.21, 0.2] : [0.5, 0.53, 0.56], a: 0.9, life: rnd(1.2, 2.2), stretch: 2 });
      }
      if (ground) decal("ground", tmp.set(g.x, 0.003, g.z), UP, rnd(0.9, 1.2));
    },
    /** A floodhead shot out at p: a blue-white arc flash, sparks and hot glass raining down. */
    lampBurst(p) {
      puff(tmp.copy(p), { v: V(0, 0, 0), s0: 1.2, s1: 2.4, c: [0.45, 0.5, 0.6], a: 1, life: 0.1, glow: 40, drag: 1 });
      for (let i = 0; i < 50; i++) spark(p, V(rnd(-1, 1), rnd(-0.8, 0.6), rnd(-1, 1)).normalize().multiplyScalar(rnd(2, 9)), rnd(0.8, 2.2), rnd(1.5, 3), rnd(0.008, 0.016));
      for (let i = 0; i < 26; i++) bit(p, V(rnd(-3, 3), rnd(-1, 2), rnd(-3, 3)), { size: rnd(0.008, 0.02), c: [0.7, 0.75, 0.8], a: 0.9, life: 3.2, stretch: 1 });
      puff(tmp.copy(p), { v: V(rnd(-0.5, 0.5), 0.3, rnd(-0.5, 0.5)), s0: 0.4, s1: 2.2, c: [0.35, 0.34, 0.33], a: 0.6, life: 3, drag: 1 });
    },
    /** A round arriving at p, on a face whose normal is n. kind: "metal" | "ground" | "body" | "head". dir: the bullet's way. */
    impact(p, n, kind, dir) {
      const refl = tmp2.copy(dir).reflect(n);
      if (kind === "metal") {
        const count = 14 + ((Math.random() * 12) | 0);
        for (let i = 0; i < count; i++) {
          const v = V(rnd(-1, 1), rnd(-1, 1), rnd(-1, 1)).multiplyScalar(0.6).add(refl).add(tmp.copy(n).multiplyScalar(0.4)).normalize().multiplyScalar(rnd(4, 15));
          spark(p, v, rnd(0.12, 0.6), rnd(1.5, 3));
        }
        // the hit's own flash
        spark(p, V(0, 0.001, 0), 0.05, 6, 0.18);
        // paint dust and rust, lit by the floods
        puff(tmp.copy(p).addScaledVector(n, 0.05), { v: V().copy(n).multiplyScalar(rnd(0.6, 1.2)), s0: 0.1, s1: rnd(0.7, 1.0), c: [0.5, 0.45, 0.4], a: 0.7, life: rnd(0.8, 1.4) });
        puff(tmp.copy(p).addScaledVector(n, 0.03), { v: V().copy(n).multiplyScalar(rnd(1.5, 2.5)), s0: 0.05, s1: 0.35, c: [0.6, 0.5, 0.4], a: 0.8, life: 0.35, glow: 1.2 });
        for (let i = 0; i < 6; i++) bit(p, V(rnd(-1, 1), rnd(0, 1.5), rnd(-1, 1)).add(n).multiplyScalar(rnd(1, 3)), { size: rnd(0.004, 0.009), c: [0.3, 0.28, 0.25], life: 1.2, stretch: 1 });
        decal("metal", p, n, rnd(0.045, 0.07));
      } else if (kind === "ground") {
        // the soaked apron: water and grit thrown up in a crown, a mist, a dark hole
        for (let i = 0; i < 16; i++) {
          const a = Math.random() * 6.28, up = rnd(2.5, 5.5), out = rnd(0.5, 1.6);
          bit(p, V(Math.cos(a) * out, up, Math.sin(a) * out).addScaledVector(refl, 1.2), { size: rnd(0.006, 0.014), c: [0.55, 0.58, 0.6], a: 0.8, life: 1.2, stretch: 4 });
        }
        for (let i = 0; i < 6; i++) bit(p, V(rnd(-1, 1), rnd(1.5, 3.5), rnd(-1, 1)), { size: rnd(0.005, 0.01), c: [0.22, 0.21, 0.2], life: 1.2, stretch: 1 });
        puff(tmp.copy(p).add(V(0, 0.05, 0)), { v: V(refl.x * 0.6, rnd(0.6, 1.0), refl.z * 0.6), s0: 0.1, s1: rnd(0.6, 0.9), c: [0.5, 0.52, 0.54], a: 0.45, life: rnd(0.6, 1.1) });
        puff(tmp.copy(p).add(V(0, 0.02, 0)), { v: V(0, 0.4, 0), s0: 0.06, s1: 0.4, c: [0.32, 0.3, 0.28], a: 0.55, life: 1.6 });
        decal("ground", p, n, rnd(0.08, 0.12));
      } else {
        // flesh: a red mist that hangs a moment, drops thrown on through and back
        const head = kind === "head";
        const k = head ? 1.6 : 1;
        puff(p, { v: tmp.copy(dir).multiplyScalar(rnd(0.6, 1.2)), s0: 0.12 * k, s1: rnd(0.6, 0.9) * k, c: bloodC(), a: 0.9, life: rnd(0.4, 0.7), drag: 5 });
        puff(p, { v: tmp.copy(dir).multiplyScalar(-0.5), s0: 0.06, s1: 0.3 * k, c: bloodC(), a: 0.6, life: 0.3, drag: 6 });
        const nDrops = head ? 26 : 16;
        for (let i = 0; i < nDrops; i++) {
          const through = Math.random() < 0.7;
          const v = V(rnd(-0.5, 0.5), rnd(-0.2, 0.6), rnd(-0.5, 0.5)).addScaledVector(dir, through ? 1 : -0.6).normalize().multiplyScalar(rnd(1.5, 5) * (through ? 1.2 : 0.6));
          bit(p, v, {
            size: rnd(0.006, 0.016),
            c: bloodC(),
            a: 0.95,
            life: 2,
            stretch: 3,
            onGround: Math.random() < 0.35 ? (q) => decal("blood", q, UP, rnd(0.12, 0.3)) : null,
          });
        }
      }
    },
    /** A round's light trail from a to b. speed in m/s; hue: player's red or the enemy's orange-green. */
    tracer(a, b, { speed = 420, len = 3.2, enemy = false, bright = 1 } = {}) {
      if (tracers.length >= TR) tracers.shift();
      const dir = V().subVectors(b, a);
      const dist = dir.length();
      if (dist < 1) return;
      dir.divideScalar(dist);
      tracers.push({ a: a.clone(), dir, dist, s: 0, speed, len, c: enemy ? [8 * bright, 3.6 * bright, 1.0 * bright] : [9 * bright, 2.2 * bright, 0.7 * bright] });
    },
    /** Smoke curling from the muzzle (world point) after shots; heavier after a long burst. */
    muzzleSmoke(p, dir, heat = 0) {
      puff(p, { v: V(dir.x * 0.6, 0.15 + Math.random() * 0.15, dir.z * 0.6), s0: 0.03, s1: 0.25 + heat * 0.25, c: [0.62, 0.62, 0.64], a: 0.18 + heat * 0.18, life: rnd(0.6, 1.0) + heat, spin: 1.5, drag: 2 });
    },
    /** An enemy's shot: the puff at his muzzle. */
    enemyMuzzle(p, dir) {
      puff(p, { v: tmp.copy(dir).multiplyScalar(1.5).add(V(0, 0.2, 0)), s0: 0.08, s1: 0.5, c: [0.55, 0.55, 0.56], a: 0.35, life: 0.8, glow: 0 });
    },
    /** The hands' casings need the hands' camera to know where "out of sight" is. */
    update(dt, vmCam) {
      if (dt <= 0) return;
      dt = Math.min(dt, 0.05);
      camera.getWorldPosition(camPos);
      camRight.set(1, 0, 0).applyQuaternion(camera.getWorldQuaternion(camQ));
      camQi.copy(camQ).invert();
      const gCam = tmp3.set(0, -G, 0).applyQuaternion(camQi); // gravity in the camera's space

      // ---- casings in the hands' space, then handed to the world
      for (const h of heldCases) {
        if (h.t < 0) continue;
        h.t += dt;
        h.v.addScaledVector(gCam, dt);
        h.m.position.addScaledVector(h.v, dt);
        h.m.rotateOnAxis(tmp.copy(h.w).normalize(), h.w.length() * dt);
        if (h.t > 0.22) {
          h.t = -1;
          h.m.visible = false;
          // into the world, where it carries on
          if (cases.length >= MAXCASE) cases.shift();
          const pW = h.m.position.clone().applyMatrix4(camera.matrixWorld);
          cases.push({ p: pW, q: camQ.clone().multiply(h.m.quaternion), v: h.v.clone().applyQuaternion(camQ), w: h.w.clone().applyQuaternion(camQ), rest: false, bounces: 0 });
        }
      }
      // ---- casings in the world
      for (const c of cases) {
        if (c.rest) continue;
        c.v.y -= G * dt;
        c.p.addScaledVector(c.v, dt);
        const wl = c.w.length();
        if (wl > 1e-3) c.q.premultiply(Q.setFromAxisAngle(tmp.copy(c.w).divideScalar(wl), wl * dt));
        const gy = groundAt(c.p.x, c.p.z) + 0.0045;
        if (c.p.y < gy) {
          if (gy < -1) {
            c.rest = true; // into the sea
            c.p.y = -50;
            continue;
          }
          c.p.y = gy;
          const hit = -c.v.y;
          if (hit > 0.5 && c.bounces < 5) {
            c.bounces++;
            c.v.y = hit * rnd(0.25, 0.45);
            c.v.x = c.v.x * 0.55 + rnd(-0.3, 0.3);
            c.v.z = c.v.z * 0.55 + rnd(-0.3, 0.3);
            c.w.set(rnd(-25, 25), rnd(-15, 15), rnd(-25, 25)).multiplyScalar(Math.min(1, hit / 3));
            const { pan, dist } = panOf(c.p);
            if (dist < 25) sound.tink(Math.min(1, hit / 3), pan, dist);
          } else {
            // rolling on its side, slowing on the wet concrete
            c.v.y = 0;
            const f = Math.exp(-dt * 5);
            c.v.x *= f;
            c.v.z *= f;
            // lie down: the long axis level
            const axis = tmp.set(0, 1, 0).applyQuaternion(c.q);
            const flat = tmp2.set(axis.x, 0, axis.z);
            if (flat.lengthSq() < 1e-6) flat.set(1, 0, 0);
            flat.normalize();
            Q.setFromUnitVectors(axis.normalize(), flat);
            c.q.premultiply(new THREE.Quaternion().slerp(Q, Math.min(1, dt * 12)));
            const sp = Math.hypot(c.v.x, c.v.z);
            c.w.copy(flat).multiplyScalar(sp / 0.0045 * 0.3);
            if (sp < 0.03) c.rest = true;
          }
        }
      }
      caseMesh.count = cases.length;
      cases.forEach((c, i) => caseMesh.setMatrixAt(i, M.compose(c.p, c.q, S.set(1, 1, 1))));
      caseMesh.instanceMatrix.needsUpdate = true;

      // ---- magazines
      for (const m of mags) {
        if (m.t < 0 || m.rest) continue;
        m.t += dt;
        m.v.y -= G * dt;
        m.g.position.addScaledVector(m.v, dt);
        const wl = m.w.length();
        if (wl > 1e-3) m.g.quaternion.premultiply(Q.setFromAxisAngle(tmp.copy(m.w).divideScalar(wl), wl * dt));
        const gy = groundAt(m.g.position.x, m.g.position.z) + 0.016;
        if (m.g.position.y < gy) {
          if (gy < -1) {
            m.g.visible = false;
            m.t = -1;
            continue;
          }
          m.g.position.y = gy;
          const hit = -m.v.y;
          if (hit > 0.8) {
            m.v.y = hit * 0.2;
            m.v.x *= 0.4;
            m.v.z *= 0.4;
            m.w.multiplyScalar(0.4).add(V(rnd(-3, 3), 0, rnd(-3, 3)));
            const { pan } = panOf(m.g.position);
            sound.clunk(Math.min(1, hit / 4), pan);
          } else {
            // fall flat on its side
            m.v.set(0, 0, 0);
            m.w.set(0, 0, 0);
            const side = tmp.set(1, 0, 0).applyQuaternion(m.g.quaternion);
            const want = side.y >= 0 ? UP : tmp2.set(0, -1, 0);
            Q.setFromUnitVectors(side.normalize(), want);
            m.g.quaternion.premultiply(new THREE.Quaternion().slerp(Q, Math.min(1, dt * 10)));
            if (Math.abs(tmp.set(1, 0, 0).applyQuaternion(m.g.quaternion).y) > 0.995) m.rest = true;
          }
        }
      }

      // ---- sparks: fast, hot, falling, bouncing once off the ground
      let n = 0;
      for (let i = sparks.length - 1; i >= 0; i--) {
        const s = sparks[i];
        s.age += dt;
        if (s.age >= s.life) {
          sparks.splice(i, 1);
          continue;
        }
        s.v.y -= G * dt;
        s.v.multiplyScalar(Math.exp(-dt * 1.2));
        s.p.addScaledVector(s.v, dt);
        if (s.p.y < 0.01 && s.v.y < 0 && !s.bounced) {
          s.bounced = true;
          s.v.y *= -0.3;
          s.v.x *= 0.5;
          s.v.z *= 0.5;
        }
      }
      for (const s of sparks) {
        const k = 1 - s.age / s.life;
        const heat = s.hot * k * k;
        const sp = s.v.length();
        // a streak as long as it travels in about a 60th of a second, facing the camera
        const L = Math.max(s.size * 2, sp / 60);
        const d = sp > 1e-4 ? tmp.copy(s.v).divideScalar(sp) : tmp.set(0, 1, 0);
        const toCam = tmp2.copy(camPos).sub(s.p).normalize();
        const side = tmp3.crossVectors(d, toCam);
        if (side.lengthSq() < 1e-8) side.set(1, 0, 0);
        side.normalize().multiplyScalar(s.size);
        const nrm = fxN.crossVectors(d, side).normalize();
        M.makeBasis(fxL.copy(d).multiplyScalar(L), side, nrm).setPosition(s.p);
        sparkMesh.setMatrixAt(n, M);
        sparkMesh.instanceColor.setXYZ(n, heat, heat * (0.45 + 0.4 * k), heat * 0.25 * k);
        n++;
      }
      sparkMesh.count = n;
      sparkMesh.instanceMatrix.needsUpdate = true;
      sparkMesh.instanceColor.needsUpdate = true;
      // (gravity in the camera's space was in tmp3: done with it)

      // ---- tracers
      n = 0;
      for (let i = tracers.length - 1; i >= 0; i--) {
        const t = tracers[i];
        t.s += t.speed * dt;
        if (t.s - t.len > t.dist) tracers.splice(i, 1);
      }
      for (const t of tracers) {
        const head = Math.min(t.s, t.dist), tail = Math.max(0, t.s - t.len);
        const L = head - tail;
        if (L <= 0.01) continue;
        tmp.copy(t.a).addScaledVector(t.dir, head);
        Q.setFromUnitVectors(V(0, 0, -1), t.dir);
        // thicker far away so it holds a pixel
        const w = Math.max(0.012, tmp.distanceTo(camPos) * 0.0011);
        M.compose(tmp, Q, S.set(w, w, L));
        trMesh.setMatrixAt(n, M);
        trMesh.instanceColor.setXYZ(n, t.c[0], t.c[1], t.c[2]);
        n++;
      }
      trMesh.count = n;
      trMesh.instanceMatrix.needsUpdate = true;
      trMesh.instanceColor.needsUpdate = true;

      // ---- puffs: drift, slow, grow, fade; drawn back to front
      const camQuat = camQ;
      for (let i = puffs.length - 1; i >= 0; i--) {
        const p = puffs[i];
        p.age += dt;
        if (p.age >= p.life) {
          puffs.splice(i, 1);
          continue;
        }
        p.v.multiplyScalar(Math.exp(-dt * p.drag));
        p.v.y += dt * 0.12; // warm, it rises a little
        p.v.x += dt * 0.35; // the gale takes it
        p.p.addScaledVector(p.v, dt);
        p.rot += p.spin * dt;
        p.d = p.p.distanceToSquared(camPos);
      }
      puffs.sort((a, b) => b.d - a.d);
      n = 0;
      for (const p of puffs) {
        const k = p.age / p.life;
        const size = p.s0 + (p.s1 - p.s0) * (1 - (1 - k) ** 2.2);
        Q.copy(camQuat).multiply(new THREE.Quaternion().setFromAxisAngle(V(0, 0, 1), p.rot));
        M.compose(p.p, Q, S.set(size, size, 1));
        cards.mesh.setMatrixAt(n, M);
        cards.mesh.setColorAt(n, new THREE.Color(p.c[0], p.c[1], p.c[2]));
        cards.alpha.array[n] = p.a * Math.min(1, k * 12) * (1 - k) ** 1.4;
        const gl = p.glow * Math.max(0, 1 - k * 4);
        cards.glow.array[n * 3] = gl * 4;
        cards.glow.array[n * 3 + 1] = gl * 2.2;
        cards.glow.array[n * 3 + 2] = gl * 0.8;
        n++;
      }
      cards.mesh.count = n;
      cards.mesh.instanceMatrix.needsUpdate = true;
      if (cards.mesh.instanceColor) cards.mesh.instanceColor.needsUpdate = true;
      cards.alpha.needsUpdate = true;
      cards.glow.needsUpdate = true;

      // ---- the grenades' smoke: slow, big, hanging
      for (let i = cloudList.length - 1; i >= 0; i--) {
        const p = cloudList[i];
        p.age += dt;
        if (p.age >= p.life) {
          cloudList.splice(i, 1);
          continue;
        }
        p.v.multiplyScalar(Math.exp(-dt * p.drag));
        p.v.y += dt * p.rise * Math.max(0, 1 - p.age / 4);
        p.v.x += dt * 0.12; // the gale takes it, slowly
        p.p.addScaledVector(p.v, dt);
        if (p.p.y < 0.4) (p.p.y = 0.4), (p.v.y = Math.max(0, p.v.y));
        p.rot += p.spin * dt;
        p.d = p.p.distanceToSquared(camPos);
      }
      cloudList.sort((a, b) => b.d - a.d);
      n = 0;
      for (const p of cloudList) {
        const k = p.age / p.life;
        const size = p.s0 + (p.s1 - p.s0) * (1 - Math.exp(-p.age / (p.grow * 0.4)));
        Q.copy(camQuat).multiply(new THREE.Quaternion().setFromAxisAngle(V(0, 0, 1), p.rot));
        M.compose(p.p, Q, S.set(size, size, 1));
        clouds.mesh.setMatrixAt(n, M);
        clouds.mesh.setColorAt(n, new THREE.Color(p.c[0], p.c[1], p.c[2]));
        // in quickly, held, out slowly; thinner where the camera is inside it (no wall of grey at the lens)
        const fade = k < p.hold ? 1 : Math.pow((1 - k) / (1 - p.hold), 1.3);
        const near = Math.min(1, Math.sqrt(p.d) / Math.max(0.5, size * 0.6));
        clouds.alpha.array[n] = p.a * Math.min(1, p.age * 3) * fade * (0.35 + 0.65 * near);
        const gl = p.glow * Math.max(0, 1 - p.age * 3);
        clouds.glow.array[n * 3] = gl * 4;
        clouds.glow.array[n * 3 + 1] = gl * 2.2;
        clouds.glow.array[n * 3 + 2] = gl * 0.8;
        n++;
      }
      clouds.mesh.count = n;
      clouds.mesh.instanceMatrix.needsUpdate = true;
      if (clouds.mesh.instanceColor) clouds.mesh.instanceColor.needsUpdate = true;
      clouds.alpha.needsUpdate = true;
      clouds.glow.needsUpdate = true;

      // ---- droplets and grit: thrown, falling, stretched along their way
      for (let i = bits.length - 1; i >= 0; i--) {
        const b = bits[i];
        b.age += dt;
        if (b.age >= b.life) {
          bits.splice(i, 1);
          continue;
        }
        b.v.y -= G * b.gravity * dt;
        b.v.multiplyScalar(Math.exp(-dt * b.drag));
        b.p.addScaledVector(b.v, dt);
        if (b.p.y < groundAt(b.p.x, b.p.z) + 0.002) {
          if (b.onGround) b.onGround(tmp.set(b.p.x, groundAt(b.p.x, b.p.z) + 0.001, b.p.z));
          bits.splice(i, 1);
        }
      }
      n = 0;
      for (const b of bits) {
        const sp = b.v.length();
        const d = sp > 1e-4 ? tmp.copy(b.v).divideScalar(sp) : tmp.set(0, 1, 0);
        const toCam = tmp2.copy(camPos).sub(b.p).normalize();
        const side = tmp3.crossVectors(d, toCam);
        if (side.lengthSq() < 1e-8) side.set(1, 0, 0);
        side.normalize().multiplyScalar(b.size);
        const nrm = fxN.crossVectors(side, d).normalize();
        const L = Math.max(b.size, Math.min(b.size * b.stretch * 4, (sp / 60) * b.stretch * 0.5));
        M.makeBasis(side, fxL.copy(d).multiplyScalar(L), nrm).setPosition(b.p);
        drops.mesh.setMatrixAt(n, M);
        drops.mesh.setColorAt(n, fxC.setRGB(b.c[0], b.c[1], b.c[2]));
        drops.alpha.array[n] = b.a * (1 - (b.age / b.life) ** 3);
        drops.glow.array[n * 3] = drops.glow.array[n * 3 + 1] = drops.glow.array[n * 3 + 2] = 0;
        n++;
      }
      drops.mesh.count = n;
      drops.mesh.instanceMatrix.needsUpdate = true;
      if (drops.mesh.instanceColor) drops.mesh.instanceColor.needsUpdate = true;
      drops.alpha.needsUpdate = true;
      drops.glow.needsUpdate = true;
    },
    /** Clear the ground (a new game). */
    clear() {
      cases.length = 0;
      caseMesh.count = 0;
      for (const m of mags) (m.g.visible = false), (m.t = -1);
      for (const d of Object.values(decals)) (d.n = 0), (d.mesh.count = 0);
      puffs.length = bits.length = sparks.length = tracers.length = cloudList.length = 0;
    },
  };
  return api;
}
