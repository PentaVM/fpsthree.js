// Bakes the web game's procedural character animation into clips for Godot:
// drives the third-person character (character.js, through the lookdev page
// _char.html and its window.__sim) through each state, samples every bone's
// local turn and offset at 30 frames a second, and writes
// godot/anims/hero.json. Loops are cut where the pose comes back round.
// Also writes the assembled rifle (scope, suppressor) as godot/assets/hero_rifle.glb
// and where it sits in the right hand.
// Run with the dev server on :5180:  node tools/bake-anims.cjs
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
const OUT = path.join(__dirname, "..", "godot", "anims");
const WALK = 2.6, RUN = 5.0, CW = 1.25;
// name: [state, seconds to record, loop]
const CLIPS = {
  idle: [{}, 3, true],
  idle_aim: [{ aim: 1 }, 3, true],
  walk_f: [{ fwd: WALK }, 3, true],
  walk_b: [{ fwd: -WALK }, 3, true],
  walk_l: [{ side: -WALK }, 3, true],
  walk_r: [{ side: WALK }, 3, true],
  run_f: [{ fwd: RUN, run: 1 }, 3, true],
  awalk_f: [{ fwd: WALK * 0.7, aim: 1 }, 3, true],
  awalk_b: [{ fwd: -WALK * 0.7, aim: 1 }, 3, true],
  awalk_l: [{ side: -WALK * 0.7, aim: 1 }, 3, true],
  awalk_r: [{ side: WALK * 0.7, aim: 1 }, 3, true],
  cidle: [{ crouch: 1 }, 3, true],
  cidle_aim: [{ crouch: 1, aim: 1 }, 3, true],
  cwalk_f: [{ crouch: 1, fwd: CW }, 3, true],
  cwalk_b: [{ crouch: 1, fwd: -CW }, 3, true],
  cwalk_l: [{ crouch: 1, side: -CW }, 3, true],
  cwalk_r: [{ crouch: 1, side: CW }, 3, true],
  reload: [{ reload: 0, reloadTo: 1 }, 2.4, false],
  creload: [{ crouch: 1, reload: 0, reloadTo: 1 }, 2.4, false],
  throw: [{ throw: 0, throwTo: 1 }, 1.1, false],
  pitch_up: [{ aim: 1, pitch: 0.75 }, 0.5, false],
  pitch_down: [{ aim: 1, pitch: -0.75 }, 0.5, false],
  hpitch_up: [{ pitch: 0.75 }, 0.5, false],
  hpitch_down: [{ pitch: -0.75 }, 0.5, false],
};
const FPS = 30;
(async () => {
  const b = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const p = await b.newPage({ viewport: { width: 320, height: 240 } });
  p.on("pageerror", (e) => console.log("PE", e.message));
  await p.goto("http://127.0.0.1:5180/template/typhoon-container-terminal/_char.html");
  await p.waitForFunction(() => window.__sim && window.__hero, null, { timeout: 240000 });
  const res = await p.evaluate(async ({ CLIPS, FPS }) => {
    const hero = window.__hero;
    let sk = null;
    hero.root.traverse((o) => { if (o.isSkinnedMesh && !sk) sk = o.skeleton; });
    const bones = sk.bones;
    const hand = bones.find((x) => /R_Hand_\d+$/.test(x.name));
    const M = hero.root.matrixWorld.constructor;
    const inv = new M(), rel = new M();
    const r4 = (v) => Math.round(v * 1e4) / 1e4;
    const sample = () => {
      hero.root.updateMatrixWorld(true);
      const q = [], pp = [];
      for (const bn of bones) { q.push(r4(bn.quaternion.x), r4(bn.quaternion.y), r4(bn.quaternion.z), r4(bn.quaternion.w)); pp.push(r4(bn.position.x), r4(bn.position.y), r4(bn.position.z)); }
      inv.copy(hand.matrixWorld).invert();
      rel.multiplyMatrices(inv, hero.rifle.matrixWorld);
      // the rifle in the hand's space, and in the character root's space
      const rootInv = hero.root.matrixWorld.clone().invert();
      const inRoot = new M().multiplyMatrices(rootInv, hero.rifle.matrixWorld);
      return { q, p: pp, gun: Array.from(rel.elements).map(r4), gunRoot: Array.from(inRoot.elements).map(r4) };
    };
    const dist = (a, c) => { let s = 0; for (let i = 0; i < a.q.length; i += 4) { const d = Math.abs(a.q[i] * c.q[i] + a.q[i + 1] * c.q[i + 1] + a.q[i + 2] * c.q[i + 2] + a.q[i + 3] * c.q[i + 3]); s += 1 - Math.min(1, d); } return s; };
    const out = {};
    for (const [name, [st, secs, loop]] of Object.entries(CLIPS)) {
      // settle into the state first (the blends take a second or two)
      const base = { ...st };
      if (base.reloadTo !== undefined) { delete base.reloadTo; base.reload = -1; }
      if (base.throwTo !== undefined) { delete base.throwTo; base.throw = -1; }
      window.__sim({ ...base, aim: st.aim || 0, crouch: st.crouch || 0 }, 2.5);
      const frames = [];
      const n = Math.round(secs * FPS);
      if (st.reloadTo !== undefined || st.throwTo !== undefined) {
        for (let i = 0; i <= n; i++) {
          const f = i / n, o = { ...st };
          if (st.reloadTo !== undefined) { o.reload = f; delete o.reloadTo; }
          if (st.throwTo !== undefined) { o.throw = f; delete o.throwTo; }
          window.__sim(o, 1 / FPS);
          frames.push(sample());
        }
      } else {
        frames.push(sample());
        for (let i = 0; i < n; i++) { window.__sim(st, 1 / FPS); frames.push(sample()); }
      }
      let cut = frames.length;
      if (loop && (st.fwd || st.side)) {
        // the step cycle: the frame after half a second that best matches the first
        let best = 1e9, bi = frames.length - 1;
        for (let k = Math.round(0.5 * FPS); k < frames.length; k++) { const d = dist(frames[0], frames[k]); if (d < best - 1e-6) { best = d; bi = k; } }
        cut = bi; // frame `cut` equals frame 0: the clip is frames 0..cut-1, length cut/FPS
      } else if (loop) cut = Math.round(1.0 * FPS); // standing: a second of breathing is plenty
      out[name] = { loop, len: (loop ? cut : frames.length - 1) / FPS, frames: frames.slice(0, loop ? cut : frames.length) };
    }
    // the skeleton, as the clips name it, and the character's frame
    const names = bones.map((x) => x.name);
    const parents = bones.map((x) => names.indexOf(x.parent?.name));
    let wrapper = sk.bones[0]; while (wrapper.parent && wrapper.parent !== hero.root) wrapper = wrapper.parent;
    return { fps: FPS, bones: names, parents, clips: out };
  }, { CLIPS, FPS });
  // the assembled rifle as a GLB (in its own frame), and its muzzle
  const rifle = await p.evaluate(async () => {
    const { GLTFExporter } = await import("/vendor/three/addons/exporters/GLTFExporter.js");
    const g = window.__hero.rifle;
    const keep = { p: g.position.clone(), q: g.quaternion.clone(), parent: g.parent };
    g.position.set(0, 0, 0); g.quaternion.identity();
    g.updateMatrixWorld(true);
    const m = g.userData.muzzle; const mp = m.getWorldPosition(new g.position.constructor());
    const ej = g.userData.eject ? g.userData.eject.getWorldPosition(new g.position.constructor()) : null;
    // the flash and any helpers out of the export
    const hidden = [];
    g.traverse((o) => { if (o !== g && (o.isPoints || o.isSprite || (o.material && (o.material.blending === 2 || o.material.transparent && o.material.depthWrite === false)))) { hidden.push([o, o.visible]); o.visible = false; } });
    const glb = await new Promise((res, rej) => new GLTFExporter().parse(g, res, rej, { binary: true, onlyVisible: true }));
    hidden.forEach(([o, v]) => (o.visible = v));
    g.position.copy(keep.p); g.quaternion.copy(keep.q);
    let bs = ""; const u8 = new Uint8Array(glb); for (let i = 0; i < u8.length; i += 0x8000) bs += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    return { glb: btoa(bs), muzzle: mp.toArray(), eject: ej?.toArray() };
  });
  fs.writeFileSync(path.join(__dirname, "..", "godot", "assets", "hero_rifle.glb"), Buffer.from(rifle.glb, "base64"));
  res.rifle = { muzzle: rifle.muzzle, eject: rifle.eject };
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, "hero.json"), JSON.stringify(res));
  for (const [k, v] of Object.entries(res.clips)) console.log(k, v.frames.length, v.len.toFixed(2), v.loop);
  console.log("bones", res.bones.length, fs.statSync(path.join(OUT, "hero.json")).size);
  await b.close();
})();
