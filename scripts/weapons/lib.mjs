// Shared by bake.mjs and its probes: read a pack, pull one gun out of it and
// put it in the weapon space the game uses: metres, the bore on the z axis,
// the muzzle toward -z, +y up, +x the ejection side, the origin at the
// trigger on the bore's height.
import { NodeIO } from "@gltf-transform/core";
import { ALL_EXTENSIONS } from "@gltf-transform/extensions";
import * as THREE from "three";
export { THREE };

const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const docs = new Map();
export async function readPack(file) {
  if (!docs.has(file)) docs.set(file, await io.read(file));
  return docs.get(file);
}
export { io };

/** The node's world matrix (gltf-transform nodes). */
export function worldMatrix(node) {
  const m = new THREE.Matrix4().fromArray(node.getWorldMatrix());
  return m;
}

/** Every mesh primitive under a node: positions, normals, uvs, indices in world space, with its material. */
export function gather(root) {
  const out = [];
  const walk = (n) => {
    const mesh = n.getMesh();
    if (mesh) {
      const W = worldMatrix(n);
      const N = new THREE.Matrix3().getNormalMatrix(W);
      const flip = W.determinant() < 0;
      for (const p of mesh.listPrimitives()) {
        const P = p.getAttribute("POSITION").getArray();
        const Nm = p.getAttribute("NORMAL")?.getArray();
        const UV = p.getAttribute("TEXCOORD_0")?.getArray();
        const count = P.length / 3;
        let idx = p.getIndices() ? Array.from(p.getIndices().getArray()) : [...Array(count).keys()];
        if (flip) for (let i = 0; i < idx.length; i += 3) [idx[i + 1], idx[i + 2]] = [idx[i + 2], idx[i + 1]];
        const pos = new Float32Array(count * 3), nrm = new Float32Array(count * 3);
        const v = new THREE.Vector3();
        for (let i = 0; i < count; i++) {
          v.fromArray(P, i * 3).applyMatrix4(W).toArray(pos, i * 3);
          if (Nm) v.fromArray(Nm, i * 3).applyMatrix3(N).normalize().toArray(nrm, i * 3);
        }
        const skin = !!n.getSkin();
        out.push({ node: n.getName(), mat: p.getMaterial(), pos, nrm: Nm ? nrm : null, uv: UV ? Float32Array.from(UV) : new Float32Array(count * 2), idx, skin, prim: p });
      }
    }
    for (const c of n.listChildren()) walk(c);
  };
  walk(root);
  return out;
}

export function findNode(doc, name) {
  return doc.getRoot().listNodes().find((n) => n.getName() === name);
}

/** Principal axes of the points (Jacobi), longest first. */
export function pca(prims) {
  const C = [[0, 0, 0], [0, 0, 0], [0, 0, 0]], m = [0, 0, 0];
  let n = 0;
  for (const p of prims) for (let i = 0; i < p.pos.length; i += 3) (m[0] += p.pos[i]), (m[1] += p.pos[i + 1]), (m[2] += p.pos[i + 2]), n++;
  m.forEach((_, k) => (m[k] /= n));
  for (const p of prims)
    for (let i = 0; i < p.pos.length; i += 3) {
      const d = [p.pos[i] - m[0], p.pos[i + 1] - m[1], p.pos[i + 2] - m[2]];
      for (let a = 0; a < 3; a++) for (let b = 0; b < 3; b++) C[a][b] += d[a] * d[b];
    }
  const a = C.map((r) => r.slice()), v = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
  for (let it = 0; it < 60; it++) {
    let p = 0, q = 1;
    for (const [i, j] of [[0, 1], [0, 2], [1, 2]]) if (Math.abs(a[i][j]) > Math.abs(a[p][q])) (p = i), (q = j);
    if (Math.abs(a[p][q]) < 1e-14) break;
    const th = 0.5 * Math.atan2(2 * a[p][q], a[q][q] - a[p][p]), c = Math.cos(th), s = Math.sin(th);
    for (let k = 0; k < 3; k++) { const x = a[k][p], y = a[k][q]; a[k][p] = c * x - s * y; a[k][q] = s * x + c * y; }
    for (let k = 0; k < 3; k++) { const x = a[p][k], y = a[q][k]; a[p][k] = c * x - s * y; a[q][k] = s * x + c * y; }
    for (let k = 0; k < 3; k++) { const x = v[k][p], y = v[k][q]; v[k][p] = c * x - s * y; v[k][q] = s * x + c * y; }
  }
  const ev = [0, 1, 2].map((i) => ({ val: a[i][i], vec: new THREE.Vector3(v[0][i], v[1][i], v[2][i]) })).sort((x, y) => y.val - x.val);
  return { mean: new THREE.Vector3(...m), axes: ev.map((e) => e.vec) };
}

/**
 * The matrix from the pack's world space into weapon space.
 * cfg.flip = [muzzleIsPlusE1?, upIsPlusUp?] sign choices, cfg.roll (radians about the bore)
 * fine-tunes; cfg.scale (to metres); origin: cfg.origin in the frame before the shift (metres,
 * x/y/z of the trigger on the bore) — when absent, the bore's centre at the muzzle gives x, y
 * and z = 0 at the bounding box middle.
 */
export function weaponFrame(prims, cfg) {
  const { mean, axes } = pca(prims);
  let e1 = axes[0].clone(), e3 = axes[2].clone();
  let up = new THREE.Vector3().crossVectors(e3, e1).normalize();
  if (cfg.flip?.[0]) e1.negate();
  if (cfg.flip?.[1]) up.negate();
  const z = e1.clone().negate(); // muzzle toward -z
  const y = up.clone().sub(z.clone().multiplyScalar(up.dot(z))).normalize();
  const x = new THREE.Vector3().crossVectors(y, z);
  const R = new THREE.Matrix4().makeBasis(x, y, z).transpose(); // world -> weapon (rotation)
  if (cfg.rot) R.premultiply(new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(...cfg.rot)));
  const S = cfg.scale ?? 1;
  const M = new THREE.Matrix4().makeScale(S, S, S).multiply(R).multiply(new THREE.Matrix4().makeTranslation(-mean.x, -mean.y, -mean.z));
  if (cfg.origin) M.premultiply(new THREE.Matrix4().makeTranslation(-cfg.origin[0], -cfg.origin[1], -cfg.origin[2]));
  return M;
}

/** Apply a matrix to gathered primitives (new copies). */
export function transformPrims(prims, M) {
  const N = new THREE.Matrix3().getNormalMatrix(M);
  const flip = M.determinant() < 0;
  const v = new THREE.Vector3();
  return prims.map((p) => {
    const pos = new Float32Array(p.pos.length), nrm = p.nrm ? new Float32Array(p.nrm.length) : null;
    for (let i = 0; i < p.pos.length; i += 3) {
      v.fromArray(p.pos, i).applyMatrix4(M).toArray(pos, i);
      if (nrm) v.fromArray(p.nrm, i).applyMatrix3(N).normalize().toArray(nrm, i);
    }
    const idx = p.idx.slice();
    if (flip) for (let i = 0; i < idx.length; i += 3) [idx[i + 1], idx[i + 2]] = [idx[i + 2], idx[i + 1]];
    return { ...p, pos, nrm, idx };
  });
}

export function bounds(prims) {
  const b = new THREE.Box3();
  const v = new THREE.Vector3();
  for (const p of prims) for (let i = 0; i < p.pos.length; i += 3) b.expandByPoint(v.fromArray(p.pos, i));
  return b;
}

/**
 * Write parts to a new .glb. parts: [{ name, prims: [{pos, nrm, uv, idx, mat}] }],
 * texFor(mat) -> { base?: {image, mime}, mr?, normal?, metal, rough, color } (defaults: the source's).
 */
export async function writeGun(file, parts, { extras = {}, texFor = null, shrink = null } = {}) {
  const { Document } = await import("@gltf-transform/core");
  const doc = new Document();
  const buf = doc.createBuffer();
  const scene = doc.createScene("scene");
  const root = doc.createNode("gun");
  scene.addChild(root);
  const mats = new Map();
  const texCache = new Map();
  const tex = (img) => {
    if (!img) return null;
    if (!texCache.has(img.image)) texCache.set(img.image, doc.createTexture().setImage(img.image).setMimeType(img.mime));
    return texCache.get(img.image);
  };
  const matFor = async (src) => {
    if (mats.has(src)) return mats.get(src);
    if (src?.__special) {
      const sp = src.__special, m = doc.createMaterial(sp.name);
      m.setBaseColorFactor(sp.color).setMetallicFactor(sp.metal ?? 0).setRoughnessFactor(sp.rough ?? 0.5);
      if (sp.emissive) m.setEmissiveFactor(sp.emissive);
      mats.set(src, m);
      return m;
    }
    const t0 = texFor ? await texFor(src) : null;
    // shrink: the source's maps at a size a phone can hold (the same picture, fewer texels)
    const sh = async (tt) => (tt && shrink ? { ...tt, ...(await shrink(tt)) } : tt);
    const own = (tt) => (tt ? { image: tt.getImage(), mime: tt.getMimeType() } : null);
    const t = { ...(t0 || {}) };
    t.base = await sh(t0?.base ?? own(src?.getBaseColorTexture?.()));
    t.mr = await sh(t0?.mr ?? own(src?.getMetallicRoughnessTexture?.()));
    t.normal = await sh(t0?.normal ?? own(src?.getNormalTexture?.()));
    const m = doc.createMaterial(src?.getName() || "mat");
    if (t.base) m.setBaseColorTexture(tex(t.base));
    if (t.mr) m.setMetallicRoughnessTexture(tex(t.mr));
    if (t.normal) m.setNormalTexture(tex(t.normal));
    if (src?.getNormalTexture?.() && !t0?.normal) m.setNormalScale(src.getNormalScale());
    if (t?.normalScale) m.setNormalScale(t.normalScale);
    m.setMetallicFactor(t?.metal ?? src?.getMetallicFactor() ?? 0);
    m.setRoughnessFactor(t?.rough ?? src?.getRoughnessFactor() ?? 0.7);
    m.setBaseColorFactor(t?.color ?? src?.getBaseColorFactor() ?? [1, 1, 1, 1]);
    if (src?.getEmissiveTexture()) m.setEmissiveTexture(tex({ image: src.getEmissiveTexture().getImage(), mime: src.getEmissiveTexture().getMimeType() })).setEmissiveFactor(src.getEmissiveFactor());
    if (src?.getAlphaMode() && src.getAlphaMode() !== "OPAQUE") m.setAlphaMode(src.getAlphaMode()).setAlphaCutoff(src.getAlphaCutoff());
    if (src?.getDoubleSided()) m.setDoubleSided(true);
    mats.set(src, m);
    return m;
  };
  for (const part of parts) {
    const node = doc.createNode(part.name);
    if (part.pivot) node.setTranslation(part.pivot);
    root.addChild(node);
    const mesh = doc.createMesh(part.name);
    // one primitive per material
    const byMat = new Map();
    for (const p of part.prims) {
      if (!byMat.has(p.mat)) byMat.set(p.mat, []);
      byMat.get(p.mat).push(p);
    }
    for (const [mat, ps] of byMat) {
      let n = 0, ni = 0;
      for (const p of ps) (n += p.pos.length / 3), (ni += p.idx.length);
      const pos = new Float32Array(n * 3), nrm = new Float32Array(n * 3), uv = new Float32Array(n * 2), idx = new Uint32Array(ni);
      let o = 0, oi = 0;
      const pv = part.pivot || [0, 0, 0];
      for (const p of ps) {
        const c = p.pos.length / 3;
        for (let i = 0; i < c; i++) {
          pos[(o + i) * 3] = p.pos[i * 3] - pv[0];
          pos[(o + i) * 3 + 1] = p.pos[i * 3 + 1] - pv[1];
          pos[(o + i) * 3 + 2] = p.pos[i * 3 + 2] - pv[2];
        }
        if (p.nrm) nrm.set(p.nrm, o * 3);
        uv.set(p.uv.subarray(0, c * 2), o * 2);
        for (let i = 0; i < p.idx.length; i++) idx[oi + i] = p.idx[i] + o;
        o += c;
        oi += p.idx.length;
      }
      const prim = doc.createPrimitive()
        .setAttribute("POSITION", doc.createAccessor().setType("VEC3").setArray(pos).setBuffer(buf))
        .setAttribute("NORMAL", doc.createAccessor().setType("VEC3").setArray(nrm).setBuffer(buf))
        .setAttribute("TEXCOORD_0", doc.createAccessor().setType("VEC2").setArray(uv).setBuffer(buf))
        .setIndices(doc.createAccessor().setType("SCALAR").setArray(n > 65535 ? idx : Uint16Array.from(idx)).setBuffer(buf))
        .setMaterial(await matFor(mat));
      mesh.addPrimitive(prim);
    }
    node.setMesh(mesh);
  }
  root.setExtras(extras);
  await io.write(file, doc);
  return doc;
}
