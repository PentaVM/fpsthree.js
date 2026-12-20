// Usage (from the repo root; needs @gltf-transform/core, extensions,
// functions, sharp and meshoptimizer: npm i --no-save those):
//   node scripts/weapons/bake.mjs [id ...]     (all guns when none given)
// Reads the source packs (PACKS in guns.mjs; not in the repository: see
// CREDITS.md for where they come from) and writes
// template/typhoon-container-terminal/assets/weapons/<id>.glb: one gun in
// weapon space (lib.mjs), split into its moving parts, with its points
// (muzzle, ejection port, sights, magazine, hands) in the scene's extras.
import { readPack, findNode, gather, weaponFrame, transformPrims, bounds, writeGun, THREE, io } from "./lib.mjs";
import { enhance } from "./textures.mjs";
import { GUNS, PACKS } from "./guns.mjs";
import { toCreasedNormals, mergeVertices } from "three/addons/utils/BufferGeometryUtils.js";
import { mkdir } from "node:fs/promises";
import { MeshoptEncoder, MeshoptSimplifier } from "meshoptimizer";

const OUT = process.env.OUT || "template/typhoon-container-terminal/assets/weapons";
const only = process.argv.slice(2);
await mkdir(OUT, { recursive: true });

const inBox = (p, b) => p.x >= b[0][0] && p.x <= b[1][0] && p.y >= b[0][1] && p.y <= b[1][1] && p.z >= b[0][2] && p.z <= b[1][2];

for (const g of GUNS) {
  if (only.length && !only.includes(g.id)) continue;
  if (g.keep) continue; // baked another way
  const doc = await readPack(PACKS[g.pack]);
  const node = findNode(doc, g.node);
  let prims = gather(node);
  const M = weaponFrame(prims, g);
  prims = transformPrims(prims, M);
  // ---- smooth what was meant to be round, keep the edges: normals by a crease angle
  if (g.crease !== false)
    prims = prims.map((p) => {
      let geo = new THREE.BufferGeometry();
      geo.setAttribute("position", new THREE.BufferAttribute(p.pos, 3));
      geo.setAttribute("uv", new THREE.BufferAttribute(p.uv, 2));
      geo.setIndex(p.idx);
      geo = geo.toNonIndexed();
      geo = toCreasedNormals(geo, ((g.crease ?? 38) * Math.PI) / 180);
      geo = mergeVertices(geo, 1e-5);
      return { ...p, pos: geo.attributes.position.array, nrm: geo.attributes.normal.array, uv: geo.attributes.uv.array, idx: Array.from(geo.index.array) };
    });
  // ---- the moving parts: each triangle goes to the first part whose test its centre passes
  // the model's own sights first (weapons.js draws the real ones), then the moving parts
  const tests = { ...(g.oldSights ? { oldSights: { box: g.oldSights } } : {}), ...(g.parts || {}) };
  const parts = new Map([["body", []]]);
  for (const name of Object.keys(tests)) parts.set(name, []);
  const c = new THREE.Vector3(), a = new THREE.Vector3(), b = new THREE.Vector3(), d = new THREE.Vector3();
  for (const p of prims) {
    const buckets = new Map([...parts.keys()].map((k) => [k, []]));
    for (let t = 0; t < p.idx.length; t += 3) {
      a.fromArray(p.pos, p.idx[t] * 3);
      b.fromArray(p.pos, p.idx[t + 1] * 3);
      d.fromArray(p.pos, p.idx[t + 2] * 3);
      c.copy(a).add(b).add(d).multiplyScalar(1 / 3);
      let to = "body";
      for (const [name, test] of Object.entries(tests)) {
        const ok = typeof test === "function" ? test(c, a, b, d) : test.nodes ? test.nodes.some((n) => p.node.startsWith(n)) : test.box ? test.box.some((bx) => inBox(c, bx)) && !(test.not || []).some((bx) => inBox(c, bx)) : false;
        if (ok) { to = name; break; }
      }
      buckets.get(to).push(p.idx[t], p.idx[t + 1], p.idx[t + 2]);
    }
    for (const [name, idx] of buckets) if (idx.length) parts.get(name).push(compact({ ...p, idx }));
  }
  // ---- additions: procedural pieces (a magazine's hidden body, sight inserts)
  const add = g.add ? g.add({ THREE, prims, matOf: (i = 0) => prims[i].mat, uvOf: (pt) => uvNear(prims, pt) }) : [];
  for (const x of add) {
    if (!parts.has(x.part)) parts.set(x.part, []);
    parts.get(x.part).push(x.prim);
  }
  // ---- textures
  const texCache = new Map();
  const texFor = async (mat) => {
    if (!mat || g.textures === false) return null;
    if (mat.__special) return mat.__special;
    // the source's own maps and factors, untouched (ENHANCE=1 for the derived ones in textures.mjs)
    if (!process.env.ENHANCE) return null;
    if (!texCache.has(mat)) {
      const t = mat.getBaseColorTexture();
      if (!t) texCache.set(mat, null);
      else {
        const e = await enhance(t.getImage(), g.tex || {});
        if (process.env.NONORMAL) delete e.normal;
        if (process.env.NOMR) delete e.mr;
        texCache.set(mat, { ...e, metal: process.env.NOMR ? 0 : 1, rough: process.env.NOMR ? 0.7 : 1, normalScale: g.tex?.normalScale ?? 1 });
      }
    }
    return texCache.get(mat);
  };
  const out = [...parts].filter(([, ps]) => ps.length).map(([name, ps]) => ({ name, prims: ps, pivot: g.pivots?.[name] }));
  const B = bounds(prims);
  const extras = { id: g.id, points: g.points, bounds: [B.min.toArray(), B.max.toArray()].map((v) => v.map((x) => +x.toFixed(4))), pivots: g.pivots || {} };
  const file = `${OUT}/${g.id}.glb`;
  // a 4K model's maps brought down to g.maxTex (fit inside; webp), the picture itself unchanged
  const shrunk = new Map();
  const shrink = g.maxTex
    ? async (img) => {
        if (!shrunk.has(img.image)) {
          const sharp = (await import("sharp")).default;
          const im = sharp(Buffer.from(img.image));
          const md = await im.metadata();
          const out = md.width > g.maxTex || md.height > g.maxTex ? im.resize(g.maxTex, g.maxTex, { fit: "inside", kernel: "lanczos3" }) : im;
          shrunk.set(img.image, { image: new Uint8Array(await out.webp({ quality: 90, effort: 5 }).toBuffer()), mime: "image/webp" });
        }
        return shrunk.get(img.image);
      }
    : null;
  const outDoc = await writeGun(file, out, { extras, texFor, shrink });
  // ---- compress the geometry (meshopt), as the other models
  if (!process.env.RAW) {
    const { reorder, quantize, meshopt, dedup, prune } = await import("@gltf-transform/functions");
    const { EXTMeshoptCompression, KHRMeshQuantization } = await import("@gltf-transform/extensions");
    await MeshoptEncoder.ready;
    await outDoc.transform(dedup(), prune(), reorder({ encoder: MeshoptEncoder }), quantize(), meshopt({ encoder: MeshoptEncoder, level: "medium" }));
    await io.registerExtensions([EXTMeshoptCompression, KHRMeshQuantization]).registerDependencies({ "meshopt.encoder": MeshoptEncoder }).write(file, outDoc);
  }
  const tris = out.reduce((s, p) => s + p.prims.reduce((t, q) => t + q.idx.length / 3, 0), 0);
  console.log(g.id, "tris", tris, "parts", out.map((p) => `${p.name}:${p.prims.reduce((t, q) => t + q.idx.length / 3, 0)}`).join(" "), "bounds", extras.bounds);
}

/** Keep only the vertices an index list uses. */
function compact(p) {
  const map = new Map(), pos = [], nrm = [], uv = [], idx = [];
  for (const i of p.idx) {
    if (!map.has(i)) {
      map.set(i, map.size);
      pos.push(p.pos[i * 3], p.pos[i * 3 + 1], p.pos[i * 3 + 2]);
      if (p.nrm) nrm.push(p.nrm[i * 3], p.nrm[i * 3 + 1], p.nrm[i * 3 + 2]);
      uv.push(p.uv[i * 2], p.uv[i * 2 + 1]);
    }
    idx.push(map.get(i));
  }
  return { ...p, pos: Float32Array.from(pos), nrm: p.nrm ? Float32Array.from(nrm) : null, uv: Float32Array.from(uv), idx };
}

/** The texture coordinate of the vertex nearest a point (to paint an added piece like its neighbour). */
function uvNear(prims, pt) {
  let best = Infinity, uv = [0, 0], mat = null;
  for (const p of prims)
    for (let i = 0; i < p.pos.length / 3; i++) {
      const dd = (p.pos[i * 3] - pt[0]) ** 2 + (p.pos[i * 3 + 1] - pt[1]) ** 2 + (p.pos[i * 3 + 2] - pt[2]) ** 2;
      if (dd < best) (best = dd), (uv = [p.uv[i * 2], p.uv[i * 2 + 1]]), (mat = p.mat);
    }
  return { uv, mat };
}
