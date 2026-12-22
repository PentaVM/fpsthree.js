// Exports the static yard from the three.js game into godot/world/:
// world.json (meshes, materials, instances, lights, colliders) + world.bin
// (all vertex/instance arrays) + textures as PNG. Run with the dev server on
// :5180:  node tools/export-world.cjs
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
const OUT = path.join(__dirname, "..", "godot", "world");
(async () => {
  const b = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const p = await b.newPage({ viewport: { width: 640, height: 360 } });
  p.on("pageerror", (e) => console.log("PE", e.message));
  await p.goto("http://127.0.0.1:5180/?seed=1&dbg=1&quality=high");
  await p.waitForFunction(() => window.__game, null, { timeout: 300000 });
  await p.waitForTimeout(1500);
  const res = await p.evaluate(() => {
    const t = window.__tt, W = t.world, scene = t.scene;
    const chunks = []; let off = 0;
    const put = (arr) => { const a = arr instanceof Float32Array || arr instanceof Uint32Array ? arr : new Float32Array(arr); const o = off; chunks.push(a); off += a.byteLength; return [o, a.length, a instanceof Uint32Array ? "u32" : "f32"]; };
    const texs = new Map();
    const texId = (tx) => {
      if (!tx) return null;
      if (texs.has(tx.uuid)) return texs.get(tx.uuid).id;
      const img = tx.image; let url = null;
      try {
        const c = document.createElement("canvas");
        if (img && img.data) { c.width = img.width; c.height = img.height; const ctx = c.getContext("2d"); const id = ctx.createImageData(img.width, img.height); id.data.set(img.data.length === img.width * img.height * 4 ? img.data : new Uint8Array(img.width * img.height * 4)); ctx.putImageData(id, 0, 0); }
        else { c.width = img.width; c.height = img.height; c.getContext("2d").drawImage(img, 0, 0); }
        url = c.toDataURL("image/png");
      } catch (e) { url = null; }
      const id = "tex" + texs.size;
      texs.set(tx.uuid, { id, url, flipY: tx.flipY, repeat: tx.repeat?.toArray(), wrap: tx.wrapS });
      return id;
    };
    const geos = new Map();
    const geoId = (g) => {
      if (geos.has(g.uuid)) return geos.get(g.uuid).id;
      const e = { id: "g" + geos.size, attrs: {} };
      for (const [k, a] of Object.entries(g.attributes)) {
        if (a.isInstancedBufferAttribute) continue;
        const n = a.count, s = a.itemSize, out = new Float32Array(n * s);
        for (let i = 0; i < n; i++) for (let j = 0; j < s; j++) out[i * s + j] = a.getComponent ? a.getComponent(i, j) : a.array[i * s + j];
        e.attrs[k] = { size: s, data: put(out) };
      }
      // Godot's front faces wind clockwise, three.js's counter-clockwise:
      // swap two corners of every triangle (and index unindexed geometry)
      const n0 = g.attributes.position.count;
      const src = g.index ? g.index.array : null;
      const cnt = src ? src.length : n0;
      const idx = new Uint32Array(cnt);
      for (let i = 0; i + 2 < cnt; i += 3) { const a0 = src ? src[i] : i, a1 = src ? src[i + 1] : i + 1, a2 = src ? src[i + 2] : i + 2; idx[i] = a0; idx[i + 1] = a2; idx[i + 2] = a1; }
      e.index = put(idx);
      if (e.attrs.color && e.attrs.color.size === 3) {
        const c3 = g.attributes.color, c4 = new Float32Array(c3.count * 4);
        for (let i = 0; i < c3.count; i++) { c4[i * 4] = c3.getX(i); c4[i * 4 + 1] = c3.getY(i); c4[i * 4 + 2] = c3.getZ(i); c4[i * 4 + 3] = 1; }
        e.attrs.color = { size: 4, data: put(c4) };
      }
      e.groups = g.groups;
      geos.set(g.uuid, e);
      return e.id;
    };
    const skip = new Set();
    for (const o of [W.body?.root, W.hero?.root]) if (o) skip.add(o);
    const meshes = [];
    const matDesc = (m) => {
      const key = m.customProgramCacheKey ? m.customProgramCacheKey() : "";
      const d = { type: m.type, key: key.startsWith("tt-") ? key : "", color: m.color?.toArray(), rough: m.roughness, metal: m.metalness, emissive: m.emissive?.toArray(), emissiveI: m.emissiveIntensity, opacity: m.opacity, transparent: m.transparent, blending: m.blending, side: m.side, vertexColors: m.vertexColors, depthWrite: m.depthWrite, map: texId(m.map), normalMap: texId(m.normalMap), name: m.name };
      if (m.type === "ShaderMaterial") { d.uniforms = {}; for (const [k, u] of Object.entries(m.uniforms)) { const v = u.value; if (typeof v === "number") d.uniforms[k] = v; else if (v?.isVector2 || v?.isVector3 || v?.isVector4 || v?.isColor) d.uniforms[k] = v.toArray(); else if (v?.isTexture) d.uniforms[k] = { tex: texId(v) }; else if (Array.isArray(v) && v.length && typeof v[0] === "number") d.uniforms[k] = v; else if (Array.isArray(v) && v[0]?.toArray) d.uniforms[k] = v.map((x) => x.toArray()); } d.vs = m.vertexShader; d.fs = m.fragmentShader; }
      return d;
    };
    const walk = (o, owner) => {
      if (skip.has(o) || !o.visible) return;
      if (o.isCamera) return;
      if (o.name === "soldier" || o.name === "player-body" || o.name === "player-character") return;
      if (o.isMesh) {
        o.updateWorldMatrix(true, false);
        const mats = Array.isArray(o.material) ? o.material : [o.material];
        const e = { name: o.name, owner, geo: geoId(o.geometry), mats: mats.map(matDesc), matrix: o.matrixWorld.toArray(), cast: o.castShadow, recv: o.receiveShadow, order: o.renderOrder };
        if (o.isInstancedMesh) {
          e.count = o.count; e.inst = put(o.instanceMatrix.array.slice(0, o.count * 16));
          if (o.instanceColor) e.icolor = put(o.instanceColor.array.slice(0, o.count * 3));
          for (const [k, a] of Object.entries(o.geometry.attributes)) if (a.isInstancedBufferAttribute) (e.iattrs ??= {})[k] = { size: a.itemSize, data: put(a.array.slice(0, o.count * a.itemSize)) };
        }
        meshes.push(e);
      }
      for (const c of o.children) walk(c, owner);
    };
    scene.children.forEach((c, i) => walk(c, (c.name || c.type) + ":" + i));
    // atlas for container lettering
    const atlas = texId(W.atlas);
    const lights = [];
    scene.traverse((o) => { if (o.isLight && o.visible) { o.updateWorldMatrix(true, false); const tgt = o.target ? o.target.getWorldPosition(new o.position.constructor()).toArray() : null; lights.push({ type: o.type, pos: o.getWorldPosition(new o.position.constructor()).toArray(), target: tgt, color: o.color.toArray(), ground: o.groundColor?.toArray(), intensity: o.intensity, distance: o.distance, decay: o.decay, angle: o.angle, penumbra: o.penumbra, shadow: o.castShadow }); } });
    const list = W.list.map((l) => ({ pos: l.pos.toArray(), aim: l.aim.toArray(), color: l.color?.toArray ? l.color.toArray() : l.color, cd: l.cd, angle: l.angle, penumbra: l.penumbra, kind: l.kind }));
    const lamps = W.lamps ? (W.lamps.list || W.lamps).length : 0;
    const colliders = W.colliders.map((c) => ({ x0: c.x0, x1: c.x1, z0: c.z0, z1: c.z1, h: c.h ?? 9, y0: c.y0 ?? 0, pen: !!c.pen }));
    // every collision box as the player's physics sees it: centre, half
    // sizes, turn about y, height
    const solids = (W.player.solids || []).map((s) => ({ cx: s.cx, cz: s.cz, hx: s.hx, hz: s.hz, ry: s.ry || 0, h: s.ref?.h ?? 9, y0: s.ref?.y0 ?? 0, pen: !!s.pen, name: s.ref?.name || "" }));
    const stacks = W.yard.stacks.map((s) => ({ x: s.x, z: s.z, h: s.height, tiers: s.tiers, block: s.block, side: s.side, bay: s.bay, row: s.row }));
    const u = {}; for (const [k, v] of Object.entries(t.uniforms)) { const x = v.value; if (typeof x === "number") u[k] = x; else if (x?.toArray && !x.isTexture) u[k] = x.toArray(); }
    const spawn = { pos: W.player.position.toArray(), yaw: W.player.yaw };
    // every patched material kind: run its onBeforeCompile on a stand-in
    // shader to capture the GLSL it injects (with the yard's numbers written
    // in) and the textures it binds
    const MARK = ["common","begin_vertex","beginnormal_vertex","defaultnormal_vertex","worldpos_vertex","project_vertex","shadowmap_vertex","fog_vertex","color_fragment","map_fragment","roughnessmap_fragment","metalnessmap_fragment","normal_fragment_begin","normal_fragment_maps","emissivemap_fragment","aomap_fragment","lights_fragment_begin","lights_fragment_maps","lights_fragment_end","opaque_fragment","tonemapping_fragment","fog_fragment","dithering_fragment"];
    const stub = () => MARK.map((k) => "#include <" + k + ">").join("\n//----\n");
    const R = t.renderer, THREEc = t.camera.constructor;
    const dumpTex = (tx) => {
      // draw any texture (render targets included) to an 8-bit canvas
      if (texs.has(tx.uuid)) return texs.get(tx.uuid).id;
      if (tx.image && (tx.image.data || tx.image instanceof HTMLCanvasElement || tx.image instanceof HTMLImageElement || tx.image instanceof ImageBitmap)) return texId(tx);
      const w = tx.image?.width || 256, h = tx.image?.height || 256;
      const gl = R.getContext();
      const props = R.properties.get(tx);
      const glTex = props.__webglTexture;
      if (!glTex) return null;
      const fb = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, fb);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, glTex, 0);
      const px = new Uint8Array(w * h * 4);
      const st = gl.checkFramebufferStatus(gl.FRAMEBUFFER);
      if (st === gl.FRAMEBUFFER_COMPLETE) gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
      gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.deleteFramebuffer(fb);
      R.resetState();
      // GL rows are bottom-up: store top-down like an image (flipY false).
      // Raw bytes, not through a canvas: a canvas premultiplies by alpha and
      // these textures keep data in it
      const td = new Uint8Array(w * h * 4);
      for (let y = 0; y < h; y++) td.set(px.subarray((h - 1 - y) * w * 4, (h - y) * w * 4), y * w * 4);
      let bs = ""; for (let i = 0; i < td.length; i += 0x8000) bs += String.fromCharCode.apply(null, td.subarray(i, i + 0x8000));
      const nid = "tex" + texs.size;
      texs.set(tx.uuid, { id: nid, raw: btoa(bs), w, h, flipY: false, rt: true, status: st });
      return nid;
    };
    const patches = {};
    const seen = new Set();
    scene.traverse((o) => {
      if (!o.isMesh) return;
      for (const m of Array.isArray(o.material) ? o.material : [o.material]) {
        const k = m.customProgramCacheKey ? m.customProgramCacheKey() : "";
        if (!k.startsWith("tt-") || seen.has(k) || !m.onBeforeCompile) continue;
        seen.add(k);
        const s = { vertexShader: stub(), fragmentShader: stub(), uniforms: {}, defines: {} };
        try { m.onBeforeCompile(s, R); } catch (e) { patches[k] = { error: String(e) }; continue; }
        const un = {};
        for (const [n, u] of Object.entries(s.uniforms)) { const v = u.value; if (v?.isTexture) un[n] = { tex: dumpTex(v) }; else if (typeof v === "number") un[n] = v; else if (v?.toArray) un[n] = v.toArray(); }
        patches[k] = { vs: s.vertexShader, fs: s.fragmentShader, uniforms: un, defines: s.defines };
      }
    });
    // concatenate binary
    const total = new Uint8Array(off); let o2 = 0; for (const c of chunks) { total.set(new Uint8Array(c.buffer, c.byteOffset, c.byteLength), o2); o2 += c.byteLength; }
    let bin = ""; const CH = 0x8000; for (let i = 0; i < total.length; i += CH) bin += String.fromCharCode.apply(null, total.subarray(i, i + CH));
    return { json: { patches, geos: [...geos.values()], meshes, atlas, lights, list, colliders, solids, stacks, uniforms: u, spawn, lamps }, textures: [...texs.values()], bin: btoa(bin) };
  });
  fs.mkdirSync(path.join(OUT, "tex"), { recursive: true });
  fs.writeFileSync(path.join(OUT, "world.bin"), Buffer.from(res.bin, "base64"));
  const shaders = {};
  for (const m of res.json.meshes) for (const d of m.mats) if (d.vs) { const k = Object.keys(d.uniforms).slice(0, 3).join("_"); shaders[k] = { vs: d.vs, fs: d.fs }; delete d.vs; delete d.fs; d.shader = k; }
  const { execFileSync } = require("child_process");
  res.json.textures = res.textures.map((t) => { if (t.raw) { const f = path.join(OUT, "tex", t.id + ".rgba"); fs.writeFileSync(f, Buffer.from(t.raw, "base64")); execFileSync("python3", ["-I", "-c", "import sys;from PIL import Image;Image.frombytes('RGBA',(int(sys.argv[2]),int(sys.argv[3])),open(sys.argv[1],'rb').read()).save(sys.argv[4],format='PNG')", f, String(t.w), String(t.h), f.replace(/rgba$/, "img")], { stdio: "ignore" }); fs.unlinkSync(f); return { id: t.id, file: "tex/" + t.id + ".img", flipY: false, rt: true }; }
    if (t.url) fs.writeFileSync(path.join(OUT, "tex", t.id + ".img"), Buffer.from(t.url.split(",")[1], "base64")); return { id: t.id, file: t.url ? "tex/" + t.id + ".img" : null, flipY: t.flipY, repeat: t.repeat, wrap: t.wrap }; });
  for (const [k, v] of Object.entries(res.json.patches)) { fs.mkdirSync(path.join(__dirname, "ref-shaders"), { recursive: true }); fs.writeFileSync(path.join(__dirname, "ref-shaders", k + ".glsl"), "// uniforms " + JSON.stringify(v.uniforms) + "\n// defines " + JSON.stringify(v.defines) + "\n// VS\n" + v.vs + "\n// FS\n" + v.fs); delete v.vs; delete v.fs; }
  fs.writeFileSync(path.join(OUT, "world.json"), JSON.stringify(res.json));
  fs.mkdirSync(path.join(__dirname, "..", "tools", "ref-shaders"), { recursive: true });
  for (const [k, s] of Object.entries(shaders)) fs.writeFileSync(path.join(__dirname, "..", "tools", "ref-shaders", k + ".glsl"), "// VS\n" + s.vs + "\n// FS\n" + s.fs);
  console.log("meshes", res.json.meshes.length, "geos", res.json.geos.length, "tex", res.textures.length, "bin", fs.statSync(path.join(OUT, "world.bin")).size, "lights", res.json.lights.length);
  await b.close();
})();
