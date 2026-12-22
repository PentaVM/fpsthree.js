// Containers with doors that open (M11). A twenty-foot box stands in each
// empty slot of an outer row, its doors facing the empty half of the slot so
// you come at them from the lane. Inside it is dark and close; shut the doors
// and nobody outside can see you, though a rifle round still goes through
// the skin (game.js). A soldier who walks into a shut door opens it.
import * as THREE from "three";
import { steelMaterial, lampMaterial, LAMP } from "./structures.js";
import { box, cyl } from "./kit.js";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";

const L = 6.06, W = 2.44, H = 2.59; // ISO 20 ft
const OPEN = THREE.MathUtils.degToRad(96); // as far as the next row lets them go
const PAINT = [0x2c5a86, 0x7c2c20, 0x2f6a4a, 0x8a6a22, 0x5a5d61];

/** A corrugated sheet: `len` along x, `h` up, its ribs `depth` proud along -z. */
function corrugated(len, h, depth = 0.034, pitch = 0.278) {
  const top = [];
  const n = Math.max(1, Math.round(len / pitch)), p = len / n;
  const f = p * 0.36, s = p * 0.14; // outer flat, slope (twice each a pitch)
  for (let k = 0; k < n; k++) {
    const x = -len / 2 + k * p;
    top.push([x, 0], [x + f, 0], [x + f + s, depth], [x + f + s + f, depth], [x + p, 0]);
  }
  const t = 0.004;
  const outline = [...top, ...top.slice().reverse().map(([x, y]) => [x, y - t])];
  const shape = new THREE.Shape(outline.map(([x, y]) => new THREE.Vector2(x, y)));
  const g = new THREE.ExtrudeGeometry(shape, { depth: h, bevelEnabled: false, curveSegments: 1 });
  // the extrusion up, the ribs out along -z
  return g.rotateX(-Math.PI / 2);
}

export function buildDoors({ scene, env, uniforms, stacks, near = { x: 40, z: -4.6 }, max = 3 }) {
  const slots = stacks
    .filter((s) => !s.tiers && s.outer)
    .sort((a, b) => Math.hypot(a.x - near.x, a.z - near.z) - Math.hypot(b.x - near.x, b.z - near.z))
    .slice(0, max);
  const floorMat = steelMaterial({ env, uniforms, color: 0x3a2c22, rough: 0.9, metal: 0 });
  const darkMat = steelMaterial({ env, uniforms, color: 0x1d1f21, rough: 0.6, metal: 0.4 });
  const glassMat = lampMaterial(uniforms, LAMP.sodium, 900);
  const boxes = [], colliders = [];
  // one work light, hung over the doors of whichever box is nearest: the rows
  // shade these slots from the masts, and a door you cannot see is no door
  const work = new THREE.PointLight(new THREE.Color(1, 0.6, 0.28), 0, 11, 2);
  work.castShadow = false;
  scene.add(work);
  slots.forEach((s, i) => {
    // in the slot's east half, the doors toward its west half
    const cx = s.x + 3.05, cz = s.z, ry = 0;
    const paint = steelMaterial({ env, uniforms, color: PAINT[(i * 3 + Math.round(s.x)) % PAINT.length], rough: 0.5, metal: 0.25 });
    const root = new THREE.Group();
    root.position.set(cx, 0, cz);
    root.rotation.y = ry;
    // ---- the shell: two corrugated sides, a corrugated blind end, the roof,
    // the corner posts and rails, the floor ----
    const shell = [];
    for (const sd of [-1, 1]) {
      const g = corrugated(L - 0.3, H - 0.26);
      if (sd > 0) g.rotateY(Math.PI); // the ribs outward
      shell.push(g.translate(0, 0.13, sd * (W / 2 - 0.04)));
    }
    shell.push(corrugated(W - 0.3, H - 0.26).rotateY(-Math.PI / 2).translate(L / 2 - 0.04, 0.13, 0));
    shell.push(box(L, 0.05, W, 0, H - 0.025, 0)); // roof
    for (const x of [-1, 1]) for (const z of [-1, 1]) shell.push(box(0.16, H, 0.16, x * (L / 2 - 0.08), H / 2, z * (W / 2 - 0.08)));
    for (const y of [0.07, H - 0.08]) for (const z of [-1, 1]) shell.push(box(L, 0.14, 0.1, 0, y, z * (W / 2 - 0.05)));
    shell.push(box(0.1, 0.14, W, L / 2 - 0.05, 0.07, 0), box(0.1, 0.2, W, L / 2 - 0.05, H - 0.1, 0));
    // the door end: sill and header
    shell.push(box(0.14, 0.16, W, -L / 2 + 0.07, 0.08, 0), box(0.14, 0.24, W, -L / 2 + 0.07, H - 0.12, 0));
    const shellMesh = new THREE.Mesh(mergeGeometries(shell.map((g) => (g.index ? g.toNonIndexed() : g))), paint);
    const floor = new THREE.Mesh(box(L - 0.2, 0.03, W - 0.2, 0, 0.16, 0), floorMat);
    // a caged bulkhead lamp on the header, over the doors
    const housing = new THREE.Mesh(mergeGeometries([box(0.14, 0.12, 0.3, -L / 2 - 0.1, H - 0.04, 0), box(0.05, 0.05, 0.05, -L / 2 - 0.03, H - 0.04, 0)].map((g) => g.toNonIndexed())), darkMat);
    const glass = new THREE.Mesh(box(0.1, 0.05, 0.24, -L / 2 - 0.1, H - 0.115, 0), glassMat);
    root.add(shellMesh, floor, housing, glass);
    // ---- the two leaves on their hinges, ribbed, four locking bars ----
    const leaves = [];
    for (const sd of [1, -1]) {
      const hinge = new THREE.Group();
      hinge.position.set(-L / 2 - 0.02, 0, sd * (W / 2 - 0.02));
      const lw = W / 2 - 0.04, lh = H - 0.42;
      const parts = [box(0.04, lh, lw, 0, 0.21 + lh / 2, -sd * lw / 2)];
      for (let k = 1; k <= 3; k++) parts.push(box(0.03, lh - 0.1, 0.06, -0.03, 0.21 + lh / 2, -sd * (k * lw) / 4));
      const lp = new THREE.Mesh(mergeGeometries(parts.map((g) => g.toNonIndexed())), paint);
      const bars = [];
      for (const f of [0.25, 0.75]) {
        const z = -sd * lw * f;
        bars.push(cyl(0.016, 0.016, lh + 0.1, -0.06, 0.16, z, 6));
        bars.push(box(0.05, 0.03, 0.12, -0.06, 1.05, z - sd * 0.04));
      }
      const bm = new THREE.Mesh(mergeGeometries(bars.map((g) => (g.index ? g.toNonIndexed() : g))), darkMat);
      hinge.add(lp, bm);
      root.add(hinge);
      leaves.push({ hinge, sd });
    }
    root.traverse((o) => {
      if (o.isMesh) (o.castShadow = true), (o.receiveShadow = true);
    });
    scene.add(root);
    // ---- what you bump into: the sides and the blind end (rounds go
    // through all of it), the shut doors, and the open leaves ----
    const rot = (lx, lz) => ({ x: cx + lx * Math.cos(ry) + lz * Math.sin(ry), z: cz - lx * Math.sin(ry) + lz * Math.cos(ry) });
    const solid = (lx, lz, hx, hz, extra = {}) => {
      const p = rot(lx, lz);
      const c = { cx: p.x, cz: p.z, hx, hz, ry, pen: true, h: H, ...extra };
      colliders.push(c);
      return c;
    };
    for (const sd of [-1, 1]) solid(0, sd * (W / 2 - 0.05), L / 2, 0.06);
    solid(L / 2 - 0.05, 0, 0.06, W / 2);
    const shut = solid(-L / 2 - 0.02, 0, 0.05, W / 2, { door: true });
    const openL = leaves.map((lf) => solid(-L / 2 - 0.02 - (W / 2 - 0.04) / 2, lf.sd * (W / 2 + 0.03), (W / 2 - 0.04) / 2, 0.04, { door: true }));
    const at = rot(-L / 2 - 0.9, 0), lamp = rot(-L / 2 - 0.45, 0);
    boxes.push({ root, leaves, shut, openL, k: 0, want: 0, x: at.x, z: at.z, cx, cz, ry, lastMove: -9, lamp });
  });
  const solidsOf = (c) => c.solid; // filled by game.js: each collider's live solid
  let sound = null;
  function apply(b) {
    // the leaves swing on an eased curve; shut, the doorway is closed
    const e = b.k * b.k * (3 - 2 * b.k);
    for (const lf of b.leaves) lf.hinge.rotation.y = lf.sd * e * OPEN;
    const shut = b.k < 0.35, open = b.k > 0.75;
    if (b.shut.solid) b.shut.solid.off = !shut;
    for (const c of b.openL) if (c.solid) c.solid.off = !open;
  }
  boxes.forEach(apply);
  return {
    boxes,
    colliders,
    /** Each box's roof, for the physics (physics.js). */
    roofs: boxes.map((b) => ({ cx: b.cx, cz: b.cz, ry: b.ry, hx: L / 2, hz: W / 2, y: H })),
    /** The game's solids, so the doors can switch their own (game.js). */
    bind(solids, snd) {
      sound = snd;
      for (const s of solids) if (s.ref?.door) s.ref.solid = s;
      boxes.forEach(apply);
    },
    /** The door within reach of (x, z), or null. */
    nearest(x, z, reach = 2.2) {
      let best = null, bd = reach;
      for (const b of boxes) {
        const d = Math.hypot(x - b.x, z - b.z);
        if (d < bd) (bd = d), (best = b);
      }
      // from inside, too: the doorway is within reach of the whole front half
      if (!best)
        for (const b of boxes) {
          const lx = (x - b.cx) * Math.cos(b.ry) - (z - b.cz) * Math.sin(b.ry), lz = (x - b.cx) * Math.sin(b.ry) + (z - b.cz) * Math.cos(b.ry);
          if (lx < -L / 2 + 2.4 && lx > -L / 2 && Math.abs(lz) < W / 2) best = b;
        }
      return best;
    },
    /** Is (x, z) inside one of the boxes? */
    inside(x, z) {
      for (const b of boxes) {
        const lx = (x - b.cx) * Math.cos(b.ry) - (z - b.cz) * Math.sin(b.ry), lz = (x - b.cx) * Math.sin(b.ry) + (z - b.cz) * Math.cos(b.ry);
        if (Math.abs(lx) < L / 2 && Math.abs(lz) < W / 2) return true;
      }
      return false;
    },
    toggle(b, time = 0) {
      if (!b) return;
      b.want = b.want > 0.5 ? 0 : 1;
      b.lastMove = time;
      sound?.door?.(b.want > 0.5);
    },
    /** A soldier at (x, z) who walks into a shut door opens it. */
    bump(x, z, time = 0) {
      for (const b of boxes) {
        if (b.want > 0.5 || time - b.lastMove < 4) continue;
        if (Math.hypot(x - b.x, z - b.z) < 1.4) (b.want = 1), (b.lastMove = time), sound?.door?.(true, 10);
      }
    },
    update(dt, cam = null) {
      if (cam) {
        let best = null, bd = 32;
        for (const b of boxes) {
          const d = Math.hypot(cam.x - b.x, cam.z - b.z);
          if (d < bd) (bd = d), (best = b);
        }
        work.intensity = best ? 70 * Math.min(1, (32 - bd) / 8) : 0;
        if (best) work.position.set(best.lamp.x, H - 0.35, best.lamp.z);
      }
      for (const b of boxes) {
        if (b.k === b.want) continue;
        const v = dt / 0.9;
        b.k = b.want > b.k ? Math.min(b.want, b.k + v) : Math.max(b.want, b.k - v);
        apply(b);
      }
    },
    reset() {
      for (const b of boxes) (b.k = b.want = 0), apply(b);
    },
    solidsOf,
  };
}
