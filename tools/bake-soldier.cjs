// Bakes the web game's enemy soldier (soldiermodel.js createModelSoldier, its
// procedural gait, aim, wounded-on-the-ground and fall) into clips for Godot:
// godot/anims/soldier.json, every bone's local turn and offset and the fall's
// tilt at 30 frames a second. Also writes his rifle (no riflescope, no
// suppressor) as godot/assets/soldier_rifle.glb.
// Run with the dev server on :5180:  node tools/bake-soldier.cjs
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
const FPS = 30;
// name: [update state, wounds, seconds, loop]
const CLIPS = {
  idle: [{ speed: 0 }, {}, 2, true],
  idle_aim: [{ speed: 0, aim: 1 }, {}, 2, true],
  walk: [{ speed: 1.7 }, {}, 3, true],
  walk_aim: [{ speed: 1.7, aim: 1 }, {}, 3, true],
  run: [{ speed: 3.4 }, {}, 3, true],
  pitch_up: [{ speed: 0, aim: 1, pitch: 0.6 }, {}, 0.5, false],
  pitch_down: [{ speed: 0, aim: 1, pitch: -0.6 }, {}, 0.5, false],
  down: [{ speed: 0, aim: 1 }, { down: true }, 2, true],
  crawl: [{ speed: 0.3, aim: 1 }, { down: true }, 3, true],
  limp: [{ speed: 1.1 }, { legL: 1, low: 0.4 }, 3, true],
  die_back: ["die", [0, 0, 1], 2.0, false],
  die_front: ["die", [0, 0, -1], 2.0, false],
};
(async () => {
  const b = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const p = await b.newPage({ viewport: { width: 320, height: 240 } });
  p.on("pageerror", (e) => console.log("PE", e.message));
  p.on("console", (m) => m.type() === "error" && console.log("CE", m.text()));
  await p.goto("http://127.0.0.1:5180/template/typhoon-container-terminal/_char.html");
  await p.waitForFunction(() => window.__sim && window.__hero, null, { timeout: 240000 });
  const res = await p.evaluate(async ({ CLIPS, FPS }) => {
    const base = "/template/typhoon-container-terminal/";
    const THREE = await import("/vendor/three/three.module.js");
    const SM = await import(base + "soldiermodel.js");
    const { loadRifleModel } = await import(base + "rifle.js");
    const { createActorMaterials } = await import(base + "actors.js");
    await Promise.all([SM.loadSoldierModel(base + "assets/soldier.glb"), loadRifleModel()]);
    const renderer = new THREE.WebGLRenderer();
    const mats = createActorMaterials({ renderer, env: null, uniforms: {}, plain: true });
    const r4 = (v) => Math.round(v * 1e4) / 1e4;
    const mk = () => {
      const s = SM.createModelSoldier(mats, 0);
      s.root.updateMatrixWorld(true);
      return s;
    };
    let s = mk();
    let sk = null;
    s.root.traverse((o) => { if (o.isSkinnedMesh && !sk) sk = o.skeleton; });
    const tilt = s.root.children[0];
    const out = {};
    const sample = (s, sk) => {
      s.root.updateMatrixWorld(true);
      const tl = s.root.children[0];
      const q = [], pp = [];
      for (const bn of sk.bones) { q.push(r4(bn.quaternion.x), r4(bn.quaternion.y), r4(bn.quaternion.z), r4(bn.quaternion.w)); pp.push(r4(bn.position.x), r4(bn.position.y), r4(bn.position.z)); }
      const hand = sk.bones.find((x) => /R_Hand|RightHand|hand_r/i.test(x.name));
      const rel = new THREE.Matrix4().multiplyMatrices(hand.matrixWorld.clone().invert(), s.rifle.matrixWorld);
      const inRoot = new THREE.Matrix4().multiplyMatrices(s.root.matrixWorld.clone().invert(), s.rifle.matrixWorld);
      return { q, p: pp, tq: tl.quaternion.toArray().map(r4), tp: tl.position.toArray().map(r4), gun: Array.from(rel.elements).map(r4), gunRoot: Array.from(inRoot.elements).map(r4) };
    };
    const dist = (a, c) => { let t = 0; for (let i = 0; i < a.q.length; i += 4) t += 1 - Math.min(1, Math.abs(a.q[i] * c.q[i] + a.q[i + 1] * c.q[i + 1] + a.q[i + 2] * c.q[i + 2] + a.q[i + 3] * c.q[i + 3])); return t; };
    const rnd = Math.random;
    for (const [name, [st, w, secs, loop]] of Object.entries(CLIPS)) {
      s = mk();
      sk = null;
      s.root.traverse((o) => { if (o.isSkinnedMesh && !sk) sk = o.skeleton; });
      const frames = [];
      const n = Math.round(secs * FPS);
      if (st === "die") {
        for (let i = 0; i < 60; i++) s.update(1 / FPS, { speed: 0, aim: 1 });
        Math.random = () => 0.5;
        s.die(new THREE.Vector3(...w), false);
        Math.random = rnd;
        frames.push(sample(s, sk));
        for (let i = 0; i < n; i++) { s.update(1 / FPS, { speed: 0 }); frames.push(sample(s, sk)); }
      } else {
        s.wounds({ legL: 0, legR: 0, armL: 0, armR: 0, low: 0, down: false, ...w });
        for (let i = 0; i < 75; i++) s.update(1 / FPS, st);
        frames.push(sample(s, sk));
        for (let i = 0; i < n; i++) { s.update(1 / FPS, st); frames.push(sample(s, sk)); }
      }
      let cut = frames.length;
      if (loop && st.speed > 0) {
        let best = 1e9, bi = frames.length - 1;
        for (let k = Math.round(0.4 * FPS); k < frames.length; k++) { const d = dist(frames[0], frames[k]); if (d < best - 1e-6) { best = d; bi = k; } }
        cut = bi;
      } else if (loop) cut = Math.round(1.5 * FPS);
      out[name] = { loop, len: (loop ? cut : frames.length - 1) / FPS, frames: frames.slice(0, loop ? cut : frames.length) };
    }
    // the far model's meshes (shown far off), and the bones
    const far = [];
    s.root.traverse((o) => { if ((o.isMesh || o.isSkinnedMesh) && o.visible === false) far.push(o.name); });
    // his rifle as a GLB in its own frame
    const { GLTFExporter } = await import("/vendor/three/addons/exporters/GLTFExporter.js");
    const g = s.rifle;
    const keep = { p: g.position.clone(), q: g.quaternion.clone(), sc: g.scale.clone() };
    g.position.set(0, 0, 0); g.quaternion.identity();
    g.updateMatrixWorld(true);
    const mp = g.userData.muzzle.getWorldPosition(new THREE.Vector3());
    g.traverse((o) => { if (o !== g && (o.isPoints || o.isSprite || (o.material && o.material.transparent && o.material.depthWrite === false))) o.visible = false; });
    const glb = await new Promise((res, rej) => new GLTFExporter().parse(g, res, rej, { binary: true, onlyVisible: true }));
    g.position.copy(keep.p); g.quaternion.copy(keep.q);
    let bs = ""; const u8 = new Uint8Array(glb); for (let i = 0; i < u8.length; i += 0x8000) bs += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    return { fps: FPS, bones: sk.bones.map((x) => x.name), clips: out, far, rifle: { muzzle: mp.toArray().map(r4) }, glb: bs };
  }, { CLIPS, FPS });
  const glb = Buffer.from(res.glb, "binary");
  delete res.glb;
  fs.writeFileSync(path.join(__dirname, "..", "godot", "assets", "soldier_rifle.glb"), glb);
  fs.writeFileSync(path.join(__dirname, "..", "godot", "anims", "soldier.json"), JSON.stringify(res));
  for (const [k, v] of Object.entries(res.clips)) {
    const o = v.frames.map((f) => f.gun.slice(12, 15));
    const varr = Math.max(...o.map((x) => Math.hypot(x[0] - o[0][0], x[1] - o[0][1], x[2] - o[0][2])));
    console.log(k, v.frames.length, v.len.toFixed(2), v.loop, "gun-in-hand var", varr.toFixed(3));
  }
  console.log("bones", res.bones.length, "far", res.far.length, res.far.slice(0, 6), "muzzle", res.rifle.muzzle);
  await b.close();
})();
