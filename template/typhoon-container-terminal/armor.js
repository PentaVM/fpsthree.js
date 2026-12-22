// A soldier's helmet and plates: what they stop, what gets through, and the
// helmet knocked off his head.
//
// The helmet (a ballistic helmet, NIJ IIIA) covers the top, back and sides of
// the head, not the face or the jaw. The plate carrier holds a plate in front
// and one behind (NIJ III: rated against rifle rounds), over the chest; the
// shoulders, the sides, the belly and the neck are bare.
//
//   round                 helmet                 plate (intact)          plate (broken)
//   pistol 9 mm, .45      stops                  stops                   through, 60 %
//   shot (12 gauge)       stops                  stops                   stops
//   .50 AE (Desert Eagle) through 1 in 3, 70 %   stops                   through, 70 %
//   rifle 5.56            through, 85 %          stops, cracks (1 of 2)  through, 80 %
//   rifle 7.62            through, 90 %          stops, cracks (1.5)     through, 85 %
//   .50 BMG               through                through, breaks it      through
//
// A round a plate or the helmet stops still hits: a blunt blow (a tenth to a
// third of its damage) that knocks him back. Each plate cracks a little with
// every round it stops and gives way after about two rifle rounds.
import * as THREE from "three";
import { GROUP, groups } from "./physics.js";

// by calibre (weapons.js): the class of round
const CLASS = { 9: "pistol", ".45": "pistol", 12: "shot", 50: "magnum", "5.56": "rifle", "7.62": "heavy", ".50": "anti" };
// helmet: chance through, damage kept; blunt: of the damage when stopped
const HELMET = { pistol: [0, 0], shot: [0, 0], magnum: [0.35, 0.7], rifle: [1, 0.85], heavy: [1, 0.9], anti: [1, 1] };
// plate: wear a stopped round does (it gives way at PLATE_LIFE), damage kept through a broken plate
const PLATE = { pistol: [0.1, 0.6], shot: [0.04, 0], magnum: [0.3, 0.7], rifle: [1, 0.8], heavy: [1.5, 0.85], anti: [9, 1] };
const BLUNT = { pistol: 0.1, shot: 0.1, magnum: 0.18, rifle: 0.25, heavy: 0.3, anti: 0.4 };
const PLATE_LIFE = 2;
// how likely a round on the helmet knocks it off: stopped, through
const KNOCK = { pistol: [0.12, 0], shot: [0.05, 0], magnum: [0.3, 0.4], rifle: [0, 0.35], heavy: [0, 0.45], anti: [0, 0.9] };

export const roundClass = (caliber) => CLASS[caliber] ?? "rifle";

/**
 * The armour of one soldier. inner: his model (the helmet's meshes by
 * material), head: his head bone, root: his root (it faces -z), physics: the
 * physics world (physics.js) or a function returning it.
 */
export function createArmor({ inner, head, root, physics }) {
  const helmetMeshes = [];
  inner.traverse((o) => o.isMesh && o.material?.name === "Mark_Helmet1" && helmetMeshes.push(o));
  const S = { helmet: true, plates: [0, 0], flying: null };
  const fwd = new THREE.Vector3(), n = new THREE.Vector3();

  /** The helmet, off: a mesh of its own (the skin's shape as posed now), and a body thrown by the round. */
  function knockOff(dir) {
    S.helmet = false;
    for (const m of helmetMeshes) m.visible = false;
    const P = typeof physics === "function" ? physics() : physics;
    const scene = root.parent;
    if (!P || !scene) return;
    const g = new THREE.Group();
    head.updateWorldMatrix(true, false);
    const headInv = head.matrixWorld.clone().invert();
    const box = new THREE.Box3();
    for (const m of helmetMeshes) {
      if (m.name.startsWith("LOD_") || !m.isSkinnedMesh) continue;
      // the skin's transform for the head bone, carried into the head's own frame
      const sk = m.skeleton, i = sk.bones.indexOf(head);
      if (i < 0) continue;
      m.updateWorldMatrix(true, false);
      const M = new THREE.Matrix4().multiplyMatrices(head.matrixWorld, sk.boneInverses[i]);
      M.premultiply(m.bindMatrixInverse).multiply(m.bindMatrix).premultiply(m.matrixWorld).premultiply(headInv);
      const geo = plain(m.geometry).applyMatrix4(M);
      geo.computeBoundingBox();
      box.union(geo.boundingBox);
      const mesh = new THREE.Mesh(geo, m.material);
      mesh.castShadow = true;
      g.add(mesh);
    }
    if (!g.children.length) return;
    // where the head is now, as big as he is drawn
    const p = new THREE.Vector3(), q = new THREE.Quaternion(), s = new THREE.Vector3();
    head.matrixWorld.decompose(p, q, s);
    g.scale.copy(s);
    g.position.copy(p);
    g.quaternion.copy(q);
    scene.add(g);
    const c = box.getCenter(new THREE.Vector3()).multiply(s);
    const r = Math.max(0.09, box.getSize(new THREE.Vector3()).multiply(s).length() * 0.3);
    const { RAPIER, world } = P;
    const b = world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic().setTranslation(p.x, p.y, p.z).setRotation(q)
        .setLinvel(dir.x * 3.5 + (Math.random() - 0.5), 1.6 + Math.random() * 1.2, dir.z * 3.5 + (Math.random() - 0.5))
        .setAngvel({ x: (Math.random() - 0.5) * 14, y: (Math.random() - 0.5) * 10, z: (Math.random() - 0.5) * 14 })
        .setLinearDamping(0.1).setAngularDamping(0.5).setCcdEnabled(true),
    );
    // (a dome: a ball a little flattened, as a box would tumble wrong)
    world.createCollider(
      RAPIER.ColliderDesc.ball(r).setTranslation(c.x, c.y, c.z).setMass(1.4).setFriction(0.6).setRestitution(0.35)
        .setCollisionGroups(groups(GROUP.GUN, GROUP.STATIC | GROUP.PROP | GROUP.BODY | GROUP.PLAYER | GROUP.NADE)),
      b,
    );
    P.track(b, (pos, quat) => {
      g.position.copy(pos);
      g.quaternion.copy(quat);
    });
    S.flying = { g, b, P };
  }

  return {
    get helmet() {
      return S.helmet;
    },
    get plates() {
      return S.plates;
    },
    /**
     * A round on him: does armour take it? part: the hit zone's capsule
     * (hitzones.js); normal: out from the zone's axis where it hit; dir the
     * round's way (world, unit); caliber (weapons.js). Returns null where he
     * is bare, or { kind: "helmet" | "plate", stopped, keep (of the damage) }.
     */
    take(part, normal, dir, caliber) {
      const cls = roundClass(caliber);
      root.updateWorldMatrix(true, false);
      fwd.set(0, 0, -1).transformDirection(root.matrixWorld);
      if (part === "head") {
        if (!S.helmet) return null;
        // the face and the jaw are open: in front and low
        n.copy(normal);
        if ((n.dot(fwd) > 0.45 && n.y < 0.3) || n.y < -0.3) return null;
        const [through, keep] = HELMET[cls];
        const stopped = Math.random() >= through;
        const [kStop, kThrough] = KNOCK[cls];
        if (Math.random() < (stopped ? kStop : kThrough)) knockOff(dir);
        return stopped ? { kind: "helmet", stopped: true, keep: BLUNT[cls] } : { kind: "helmet", stopped: false, keep };
      }
      if (part === "chest") {
        // the plates: front and back, not the sides
        const f = normal.x * fwd.x + normal.z * fwd.z;
        if (Math.abs(f) < 0.5) return null;
        const i = f > 0 ? 0 : 1;
        const [wear, keep] = PLATE[cls];
        if (S.plates[i] >= PLATE_LIFE) return keep > 0 ? { kind: "plate", stopped: false, keep, broken: true } : { kind: "plate", stopped: true, keep: BLUNT[cls], broken: true };
        S.plates[i] += wear;
        if (cls === "anti") return { kind: "plate", stopped: false, keep: 1 };
        return { kind: "plate", stopped: true, keep: BLUNT[cls], cracked: S.plates[i] >= PLATE_LIFE };
      }
      return null;
    },
    /** A new life: helmet back on (its meshes shown again by the caller), fresh plates; the one on the ground gone. */
    reset() {
      S.helmet = true;
      S.plates[0] = S.plates[1] = 0;
      if (S.flying) {
        const { g, b, P } = S.flying;
        P.remove(b);
        g.removeFromParent();
        for (const m of g.children) m.geometry.dispose();
        S.flying = null;
      }
    },
    meshes: helmetMeshes,
  };
}

/** A geometry with plain float attributes (the model's are quantized): position, normal, uv, index. */
function plain(src) {
  const g = new THREE.BufferGeometry();
  for (const name of ["position", "normal", "uv"]) {
    const a = src.getAttribute(name);
    if (!a) continue;
    const out = new Float32Array(a.count * a.itemSize);
    const get = [a.getX, a.getY, a.getZ, a.getW].slice(0, a.itemSize).map((f) => f.bind(a));
    for (let i = 0; i < a.count; i++) for (let k = 0; k < a.itemSize; k++) out[i * a.itemSize + k] = get[k](i);
    g.setAttribute(name, new THREE.BufferAttribute(out, a.itemSize));
  }
  if (src.index) g.setIndex(src.index.clone());
  return g;
}
