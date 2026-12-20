// Floodlights that can be shot out (M10). Each mast head carries two banks of
// ten floods; a few rounds into a head and the whole head goes dark: its spot
// light, its glow in the rain and the air, the glare off its glass. The yard
// gets darker where it stood, and a soldier looking into the dark sees less
// far (game.js asks `lightAt`).
import * as THREE from "three";
import { MASTS, MAST_H } from "./structures.js";
import { box } from "./kit.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

const HITS = 3; // rounds to put a head out
const H = Math.PI / 2;

export function createLamps({ scene, list, lightU, lights, air, fx, sound, onOut = null }) {
  const n = Math.min(MASTS.length, list.length);
  const heads = [];
  const cover = new THREE.MeshStandardMaterial({ color: 0x15171a, roughness: 0.35, metalness: 0.2 });
  for (let i = 0; i < n; i++) {
    const m = MASTS[i];
    heads.push({
      i,
      x: m.x,
      z: m.z,
      cd: list[i].cd,
      col: lightU.uLCol.value[i]?.clone(),
      hp: HITS,
      out: false,
      flicker: 0,
      mesh: null,
    });
  }
  // the dead glass: dark panels laid just over the lit ones (structures.js draws those)
  function deadGlass(m) {
    const parts = [];
    for (const a of [0, Math.PI]) {
      const ry = -a + H;
      for (let row = 0; row < 2; row++)
        for (let col = -2; col <= 2; col++) {
          const fx = Math.cos(a) * (1.5 + row * 0.25), fz = col * 0.95, fy = MAST_H - 0.3 - row * 0.8;
          // a hair bigger every way than the lit glass, so it hides it whole
          parts.push(box(0.83, 0.57, 0.034, m.x + fx + Math.cos(a) * 0.09, fy - 0.06, m.z + fz, ry, -0.95));
        }
    }
    const g = mergeGeometries(parts);
    const mesh = new THREE.Mesh(g, cover);
    mesh.matrixAutoUpdate = false;
    return mesh;
  }
  const tmp = new THREE.Vector3(), hitP = new THREE.Vector3();
  let rebakeT = -1;
  function setPower(h, k) {
    const info = list[h.i];
    info.cd = h.cd * k;
    if (h.col) lightU.uLCol.value[h.i].copy(h.col).multiplyScalar(k);
    lights.refresh();
  }
  function kill(h) {
    h.out = true;
    h.flicker = 0.6;
    fx.lampBurst?.(tmp.set(h.x, MAST_H - 0.6, h.z));
    h.mesh = deadGlass(h);
    h.mesh.updateMatrix();
    scene.add(h.mesh);
    onOut?.(h);
  }
  return {
    heads,
    /** A round from o along unit d, no further than maxT: the head it meets
     *  (and the distance), or null. The heads are boxes 4 x 1.6 x 5 m. */
    raycast(o, d, maxT) {
      let best = null, bt = maxT;
      for (const h of heads) {
        if (h.out) continue;
        // slab test against the head's box
        let t0 = 0, t1 = bt;
        const lo = [h.x - 2.1, MAST_H - 1.6, h.z - 2.6], hi = [h.x + 2.1, MAST_H + 0.1, h.z + 2.6];
        const oo = [o.x, o.y, o.z], dd = [d.x, d.y, d.z];
        let ok = true;
        for (let k = 0; k < 3 && ok; k++) {
          if (Math.abs(dd[k]) < 1e-9) {
            if (oo[k] < lo[k] || oo[k] > hi[k]) ok = false;
            continue;
          }
          let a = (lo[k] - oo[k]) / dd[k], b = (hi[k] - oo[k]) / dd[k];
          if (a > b) [a, b] = [b, a];
          t0 = Math.max(t0, a);
          t1 = Math.min(t1, b);
          if (t0 > t1) ok = false;
        }
        if (ok && t0 < bt) (bt = t0), (best = h);
      }
      return best ? { head: best, t: bt } : null;
    },
    /** A round into head h at p: a lens goes, and on the last the head. */
    shoot(h, p, dist, pan = 0) {
      if (h.out) return false;
      h.hp--;
      fx.impact(hitP.copy(p), tmp.set(0, -1, 0), "metal", tmp.clone().set(0, 1, 0));
      if (h.hp > 0) {
        // one bank stutters: the head dims a little each lens
        h.flicker = 0.25;
        setPower(h, 0.55 + (h.hp / HITS) * 0.45);
        sound.lampOut?.(dist, pan);
        return false;
      }
      sound.lampOut?.(dist, pan);
      kill(h);
      return true;
    },
    /** How much of its floodlight the apron at (x, z) still has: 1 with every
     *  head that reaches it working, toward 0 where they are all shot out. */
    lightAt(x, z) {
      let now = 0, full = 0;
      for (const h of heads) {
        const d2 = (x - h.x) ** 2 + (z - h.z) ** 2;
        const w = (h.cd / 90000) * (900 / (d2 + 900));
        full += w;
        if (!h.out) now += w;
      }
      return full > 0 ? now / full : 1;
    },
    update(dt) {
      for (const h of heads) {
        if (h.flicker <= 0) continue;
        h.flicker -= dt;
        if (h.out) {
          // the ballast arcing: a few stutters and then nothing
          const on = h.flicker > 0 && Math.random() < 0.35;
          setPower(h, on ? 0.6 * Math.random() : 0);
          if (h.flicker <= 0) (setPower(h, 0), (rebakeT = 0.05));
        } else {
          setPower(h, (0.55 + (h.hp / HITS) * 0.45) * (h.flicker > 0 && Math.random() < 0.4 ? 0.3 : 1));
        }
      }
      if (rebakeT >= 0 && (rebakeT -= dt) < 0) air?.rebake?.();
    },
    /** All heads back on (a new game). */
    reset() {
      for (const h of heads) {
        const wasOut = h.out;
        h.out = false;
        h.hp = HITS;
        h.flicker = 0;
        if (h.mesh) scene.remove(h.mesh), h.mesh.geometry.dispose(), (h.mesh = null);
        setPower(h, 1);
        if (wasOut) rebakeT = 0.05;
      }
    },
    get dark() {
      return heads.filter((h) => h.out).length;
    },
  };
}
