// node scripts/weapons/probe.mjs <pack.glb> <node> <out.glb> '<cfg json>'
// writes the gun in weapon space as it stands, to look at it against a ruler (_guns.html?ruler)
import { readPack, findNode, gather, weaponFrame, transformPrims, bounds, writeGun } from "./lib.mjs";
const [pack, name, out, cfgS = "{}"] = process.argv.slice(2);
const cfg = JSON.parse(cfgS);
const doc = await readPack(pack);
const node = findNode(doc, name);
if (!node) throw new Error("no node " + name);
let prims = gather(node);
const M = weaponFrame(prims, cfg);
prims = transformPrims(prims, M);
const b = bounds(prims);
console.log("bounds", b.min.toArray().map((v) => +v.toFixed(4)), b.max.toArray().map((v) => +v.toFixed(4)));
await writeGun(out, [{ name: "body", prims }]);
// the muzzle's end: the middle of what is within 4 mm of the front
{
  let zmin = Infinity;
  for (const p of prims) for (let i = 2; i < p.pos.length; i += 3) zmin = Math.min(zmin, p.pos[i]);
  const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
  for (const p of prims) for (let i = 0; i < p.pos.length; i += 3) if (p.pos[i + 2] < zmin + 0.004) for (let k = 0; k < 2; k++) (lo[k] = Math.min(lo[k], p.pos[i + k])), (hi[k] = Math.max(hi[k], p.pos[i + k]));
  console.log("muzzle tip z", zmin.toFixed(4), "centre x,y", ((lo[0] + hi[0]) / 2).toFixed(4), ((lo[1] + hi[1]) / 2).toFixed(4), "size", (hi[0] - lo[0]).toFixed(4), (hi[1] - lo[1]).toFixed(4));
}
// SECT="z1,z2,..." (or "x:" / "y:" first): the extent of the cut of the mesh by each plane
// (BOX="x0,y0,z0,x1,y1,z1" keeps only what is inside that box)
if (process.env.SECT) {
  let s = process.env.SECT, ax = 2;
  if (/^[xyz]:/.test(s)) (ax = "xyz".indexOf(s[0])), (s = s.slice(2));
  const bx = process.env.BOX?.split(",").map(Number);
  const inb = (q) => !bx || (q[0] >= bx[0] && q[1] >= bx[1] && q[2] >= bx[2] && q[0] <= bx[3] && q[1] <= bx[4] && q[2] <= bx[5]);
  const o = [0, 1, 2].filter((k) => k !== ax);
  for (const z of s.split(",").map(Number)) {
    const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
    const add = (q) => { if (!inb(q)) return; for (let k = 0; k < 2; k++) (lo[k] = Math.min(lo[k], q[o[k]])), (hi[k] = Math.max(hi[k], q[o[k]])); };
    for (const p of prims)
      for (let t = 0; t < p.idx.length; t += 3) {
        const V = [0, 1, 2].map((j) => [p.pos[p.idx[t + j] * 3], p.pos[p.idx[t + j] * 3 + 1], p.pos[p.idx[t + j] * 3 + 2]]);
        for (let j = 0; j < 3; j++) {
          const a = V[j], b = V[(j + 1) % 3], da = a[ax] - z, db = b[ax] - z;
          if (da === 0) add(a);
          if (da * db < 0) { const f = da / (da - db); add([0, 1, 2].map((k) => a[k] + (b[k] - a[k]) * f)); }
        }
      }
    console.log("xyz"[ax] + "=" + z, "xyz"[o[0]], lo[0].toFixed(4), hi[0].toFixed(4), "xyz"[o[1]], lo[1].toFixed(4), hi[1].toFixed(4), "mid", ((lo[0] + hi[0]) / 2).toFixed(4), ((lo[1] + hi[1]) / 2).toFixed(4));
  }
}
