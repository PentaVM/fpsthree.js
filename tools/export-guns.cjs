// Exports the web game's arsenal for Godot (dev server on :5180):
//   godot/assets/guns/<id>.glb     each gun assembled (body, mag, slide/bolt, sights, scope), in weapon space
//   godot/assets/fp_arms.glb       the first-person arms: sleeves, anatomical hands, cuffs, at rest
//   godot/assets/round.glb, casing.glb
//   godot/data/weapons.json        the defs, points and, per gun, the grips the web's solver
//                                  finds on its metal (viewmodel.js solveGrips): hand frames and finger poses
// Run:  node tools/export-guns.cjs [id ...]
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
const G = path.join(__dirname, "..", "godot");
const BASE = "http://127.0.0.1:5180/template/typhoon-container-terminal/";
const b64 = `async (g) => {
  const { GLTFExporter } = await import("/vendor/three/addons/exporters/GLTFExporter.js");
  g.traverse((o) => { o.userData = {}; if (o.geometry) o.geometry.userData = {}; if (o.material) o.material.userData = {}; });
  const glb = await new Promise((res, rej) => new GLTFExporter().parse(g, res, rej, { binary: true, onlyVisible: true }));
  let bs = ""; const u8 = new Uint8Array(glb); for (let i = 0; i < u8.length; i += 0x8000) bs += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
  return btoa(bs);
}`;
(async () => {
  const only = process.argv.slice(2);
  fs.mkdirSync(path.join(G, "assets", "guns"), { recursive: true });
  fs.mkdirSync(path.join(G, "data"), { recursive: true });
  const b = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const ctx = await b.newContext({ viewport: { width: 200, height: 150 } });
  // the viewmodel's kits, for the grips it solved
  await ctx.route("**/viewmodel.js*", async (r) => {
    const res = await r.fetch();
    let t = await res.text();
    t = t.replace("useKit(weapon);\n  return api;", "useKit(weapon);\n  api.__kits = kits;\n  return api;");
    if (!t.includes("api.__kits")) throw new Error("viewmodel.js changed");
    await r.fulfill({ response: res, body: t });
  });
  const open = async (url, ready) => {
    const p = await ctx.newPage();
    p.on("pageerror", (e) => console.log("PE", e.message));
    await p.goto(BASE + url);
    await p.waitForFunction(ready, null, { timeout: 240000 });
    return p;
  };
  const p = await open("_vm.html?w=ar15", () => window.__done);
  const ids = await p.evaluate(async () => {
    const W = await import("/template/typhoon-container-terminal/weapons.js");
    await W.loadWeapons();
    return W.WEAPONS.map((w) => w.id);
  });
  const file = path.join(G, "data", "weapons.json");
  const out = fs.existsSync(file) && only.length ? JSON.parse(fs.readFileSync(file)) : { weapons: {}, order: ids };
  // ---- the arms, at rest
  if (!only.length || only.includes("arms")) {
    const arms = await p.evaluate(async (src) => {
      const save = eval(src);
      const { createFirstPersonArms } = await import("/template/typhoon-container-terminal/soldiermodel.js");
      const mats = { adopt: (m) => m };
      const a = createFirstPersonArms(mats);
      a.group.updateMatrixWorld(true);
      for (const s of ["L", "R"]) {
        const h = a.hands[s];
        h.mesh.skeleton.bones.forEach((x) => (x.name = "h" + s + "_" + x.name));
        const wrist = h.mesh.skeleton.bones.find((x) => x.name.endsWith("_wrist"));
        // the wrist straight on the arm's hand bone (no nodes between: one skeleton)
        h.pivot.parent.attach(wrist);
        h.mesh.name = "hand" + s;
        a.group.attach(h.mesh);
        h.pivot.removeFromParent();
        h.cuff.children[0].material = h.cuff.children[0].material.clone();
        h.cuff.children[0].material.name = "fpCuff";
      }
      // hidden pieces of the soldier out
      const drop = [];
      a.group.traverse((o) => o.isMesh && !o.visible && drop.push(o));
      drop.forEach((o) => o.removeFromParent());
      const parts = [];
      a.group.traverse((o) => o.isMesh && parts.push([o.name, o.material.name, o.geometry.attributes.position.count, o.isSkinnedMesh]));
      return { glb: await save(a.group), parts, open: a.shapes.R.open };
    }, b64);
    fs.writeFileSync(path.join(G, "assets", "fp_arms.glb"), Buffer.from(arms.glb, "base64"));
    console.log("arms", arms.parts);
  }
  if (!only.length || only.includes("rounds")) {
    const r = await p.evaluate(async (src) => {
      const save = eval(src);
      const T = window.__THREE;
      const { rifleModel, RIFLE } = await import("/template/typhoon-container-terminal/rifle.js");
      const P = rifleModel();
      const round = new T.Mesh(P.round, P.roundMat), casing = new T.Group();
      casing.add(new T.Mesh(P.casing, P.roundMat));
      casing.add(new T.Mesh(P.casingMouth, new T.MeshStandardMaterial({ color: 0x0c0a08, roughness: 0.9, side: 2 })));
      const g = new T.Group(); g.add(round);
      return { round: await save(g), casing: await save(casing), RIFLE: Object.fromEntries(Object.entries(RIFLE).map(([k, v]) => [k, v.isVector3 ? v.toArray() : v])), roundLen: P.roundLen, caseLen: P.caseLen };
    }, b64);
    fs.writeFileSync(path.join(G, "assets", "round.glb"), Buffer.from(r.round, "base64"));
    fs.writeFileSync(path.join(G, "assets", "casing.glb"), Buffer.from(r.casing, "base64"));
    out.RIFLE = r.RIFLE; out.roundLen = r.roundLen; out.caseLen = r.caseLen;
  }
  await p.close();
  for (const id of ids) {
    if (only.length && !only.includes(id)) continue;
    const q = await open("_vm.html?w=" + id, () => window.__done);
    const r = await q.evaluate(async ({ id, src }) => {
      const save = eval(src);
      const T = window.__THREE;
      const W = await import("/template/typhoon-container-terminal/weapons.js");
      const Rf = await import("/template/typhoon-container-terminal/rifle.js");
      const K = window.__vm.__kits.get(id);
      const v = (x) => (x && x.isVector3 ? x.toArray() : x);
      const m = (x) => (x ? Array.from(x.elements) : null);
      const ps = (x) => ({ fingers: x.fingers, thumb: x.thumb, splay: x.splay || null, roll: x.roll });
      const pr = id === "ar15" ? null : W.weaponProto(id);
      const kit = {
        def: W.WEAPON[id], scale: K.scale, kind: K.kind,
        P: Object.fromEntries(Object.entries(K.P).map(([k, x]) => [k, v(x)])),
        P0: pr ? Object.fromEntries(Object.entries(pr.P).map(([k, x]) => [k, v(x)])) : null,
        magCenter: v(K.magCenter), magCenter0: pr ? v(pr.magCenter) : v(K.magCenter), magAxis: v(K.magAxis), travel: K.travel,
        slap: m(K.slap), handle: v(K.handle) || null, portHand: m(K.portHand),
        grip: { R: m(K.grip.R), L: m(K.grip.L), mag: m(K.grip.mag) },
        poses: Object.fromEntries(Object.entries(K.poses).map(([k, x]) => [k, ps(x)])),
        aim: K.aim ? { pos: v(K.aim.pos), pitch: K.aim.pitch } : null,
        ironMag: K.ironMag ?? null, fovAim: K.fovAim ?? null, scopeEye: K.scopeEye ?? null, recoil: K.recoil, drawT: K.drawT,
      };
      let g;
      if (id === "ar15") g = Rf.createRifle({ adopt: (x) => x }, { scope: true, suppressor: true, ocular: false });
      else {
        g = W.createGun(id, null, { sights: true });
        const drop = [];
        g.traverse((o) => o.isMesh && o.material.isShaderMaterial && drop.push(o));
        drop.forEach((o) => o.removeFromParent());
        // (the sprites of the flash and the like are not here: only the gun)
      }
      let tris = 0;
      g.traverse((o) => o.isMesh && (tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3));
      const mats = new Set(); g.traverse((o) => o.isMesh && mats.add(o.material.name + "|" + (o.material.map ? o.material.map.image.width : 0) + "|" + o.material.metalness + "|" + o.material.roughness + "|" + !!o.material.normalMap));
      const gi = K.grip.info;
      return { glb: await save(g), kit, tris, mats: [...mats], gaps: gi.gaps.map((x) => +x.toFixed(4)) };
    }, { id, src: b64 });
    fs.writeFileSync(path.join(G, "assets", "guns", id + ".glb"), Buffer.from(r.glb, "base64"));
    out.weapons[id] = r.kit;
    console.log(id, Math.round(r.tris), r.mats.join("  "), "gaps", r.gaps.join(","));
    await q.close();
  }
  fs.writeFileSync(file, JSON.stringify(out));
  await b.close();
})();
