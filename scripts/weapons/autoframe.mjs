// node scripts/weapons/autoframe.mjs <pack.glb> <node> <length m> [flipUp 0|1] [d1 d2] [out.glb]
// Finds the frame for a gun: the scale for its real overall length, the bore
// straight along z (from two cuts of the barrel behind the muzzle), and the
// bore's height; prints the cfg to start from (origin z still at the box middle).
import { readPack, findNode, gather, weaponFrame, transformPrims, bounds, writeGun } from "./lib.mjs";
const [pack, name, lenS, flipS = "1", d1S, d2S, out, rS] = process.argv.slice(2);
const R0 = rS ? +rS : 0.03;
const doc = await readPack(pack);
const src = gather(findNode(doc, name));
const cfg = { flip: [0, +flipS], rot: [0, 0, 0], scale: 1 };
const frame = () => transformPrims(src, weaponFrame(src, cfg));
// scale for the length
{
  const b = bounds(frame());
  cfg.scale = +lenS / (b.max.z - b.min.z);
}
// the barrel's centre where a plane z cuts it, near the line (cx, cy)
function cut(prims, z, cx, cy, r) {
  const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
  for (const p of prims)
    for (let t = 0; t < p.idx.length; t += 3) {
      const V = [0, 1, 2].map((j) => [p.pos[p.idx[t + j] * 3], p.pos[p.idx[t + j] * 3 + 1], p.pos[p.idx[t + j] * 3 + 2]]);
      for (let j = 0; j < 3; j++) {
        const a = V[j], b = V[(j + 1) % 3], da = a[2] - z, db = b[2] - z;
        if (da * db < 0 || da === 0) {
          const f = da === 0 ? 0 : da / (da - db), q = [0, 1].map((k) => a[k] + (b[k] - a[k]) * f);
          if (Math.hypot(q[0] - cx, q[1] - cy) > r) continue;
          for (let k = 0; k < 2; k++) (lo[k] = Math.min(lo[k], q[k])), (hi[k] = Math.max(hi[k], q[k]));
        }
      }
    }
  return { c: [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2], s: [hi[0] - lo[0], hi[1] - lo[1]] };
}
const L = +lenS, d1 = d1S ? +d1S : Math.max(0.006, L * 0.01), d2 = d2S ? +d2S : L * 0.08;
let res;
// the barrel: cuts every centimetre over the front of the gun, tracked from the muzzle;
// the thinnest ones (within 20 % of the thinnest) are bare barrel: a line through their centres
for (let it = 0; it < 8; it++) {
  const pr = frame();
  let zmin = Infinity;
  for (const p of pr) for (let i = 2; i < p.pos.length; i += 3) zmin = Math.min(zmin, p.pos[i]);
  let c = process.env.C0 ? process.env.C0.split(",").map(Number) : cut(pr, zmin + 0.002, 0, 0, 1).c;
  const cuts = [];
  for (let d = 0.008; d < L * (+process.env.SPAN || 0.4); d += 0.01) {
    const k = cut(pr, zmin + d, c[0], c[1], R0);
    if (!isFinite(k.s[0])) continue;
    cuts.push({ z: zmin + d, ...k });
    if (Math.max(...k.s) < R0 * 1.2) c = k.c;
  }
  const thin = Math.min(...cuts.map((k) => Math.max(...k.s)));
  const use = cuts.filter((k) => Math.max(...k.s) < thin * 1.2 && Math.abs(k.s[0] - k.s[1]) < thin * 0.25);
  // least squares y(z), x(z)
  const n = use.length, mz = use.reduce((s, k) => s + k.z, 0) / n;
  const my = use.reduce((s, k) => s + k.c[1], 0) / n, mx = use.reduce((s, k) => s + k.c[0], 0) / n;
  let szz = 0, szy = 0, szx = 0;
  for (const k of use) (szz += (k.z - mz) ** 2), (szy += (k.z - mz) * (k.c[1] - my)), (szx += (k.z - mz) * (k.c[0] - mx));
  const py = szz ? szy / szz : 0, px = szz ? szx / szz : 0;
  const z0 = zmin + 0.01;
  res = { zmin, a: { c: [mx + px * (z0 - mz), my + py * (z0 - mz)], s: [thin, thin] }, py, px, n, span: [use[0]?.z, use.at(-1)?.z] };
  if (Math.abs(py) < 2e-4 && Math.abs(px) < 2e-4) break;
  cfg.rot[0] += Math.atan(py);
  cfg.rot[1] -= Math.atan(px);
}
const pr = frame();
const B = bounds(pr);
console.log(JSON.stringify({ scale: +cfg.scale.toFixed(6), flip: cfg.flip, rot: cfg.rot.map((v) => +v.toFixed(4)), bore: res.a.c.map((v) => +v.toFixed(4)), barrelD: res.a.s.map((v) => +v.toFixed(4)), zmin: +res.zmin.toFixed(4), bounds: [B.min.toArray(), B.max.toArray()].map((v) => v.map((x) => +x.toFixed(3))), left: [+res.py.toFixed(5), +res.px.toFixed(5)], n: res.n, span: res.span.map((v) => +(v ?? 0).toFixed(3)) }));
if (out) {
  cfg.origin = [res.a.c[0], res.a.c[1], 0];
  await writeGun(out, [{ name: "body", prims: transformPrims(src, weaponFrame(src, cfg)) }]);
}
