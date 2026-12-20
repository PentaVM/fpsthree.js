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
