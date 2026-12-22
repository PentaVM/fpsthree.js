// Where a soldier can be hit: capsules on his bones, posed as he is drawn.
// A round finds the first one along its way, so only what shows can be hit:
// a shoulder out past a container's corner, a leg under a stack, the head
// over a crate. The zones (and what each takes of a round, against the gun's
// torso, head and limb damage):
//   head    the skull and helmet           x1    of the head damage
//   neck                                   x0.8  of the head damage
//   chest   chest, shoulders, the vest     x1.08 of the torso damage
//   belly                                  x0.95
//   pelvis                                 x0.9
//   arm     upper arm                      x0.9  of the limb damage
//   forearm forearm and hand               x0.75
//   thigh                                  x1.05
//   shin                                   x0.85
//   foot                                   x0.6
// Each end of a capsule rides one bone: placed on him at rest, then carried
// by that bone's own turn wherever the pose takes it.
import * as THREE from "three";

export const ZONES = {
  head: { of: 1, k: 1 },
  neck: { of: 1, k: 0.8 },
  chest: { of: 0, k: 1.08 },
  belly: { of: 0, k: 0.95 },
  pelvis: { of: 0, k: 0.9 },
  arm: { of: 2, k: 0.9 },
  forearm: { of: 2, k: 0.75 },
  thigh: { of: 2, k: 1.05 },
  shin: { of: 2, k: 0.85 },
  foot: { of: 2, k: 0.6 },
};

/** The damage a round of a gun with dmg [torso, head, limb] does in a zone. */
export const zoneDamage = (dmg, zone) => dmg[ZONES[zone].of] * ZONES[zone].k;

/**
 * Distance along a ray (o, unit d) to a capsule from a to b of radius r, or -1.
 * (After Inigo Quilez's capsule intersection.)
 */
export function rayCapsule(o, d, a, b, r) {
  const bax = b.x - a.x, bay = b.y - a.y, baz = b.z - a.z;
  const oax = o.x - a.x, oay = o.y - a.y, oaz = o.z - a.z;
  const baba = bax * bax + bay * bay + baz * baz;
  const bard = bax * d.x + bay * d.y + baz * d.z;
  const baoa = bax * oax + bay * oay + baz * oaz;
  const rdoa = d.x * oax + d.y * oay + d.z * oaz;
  const oaoa = oax * oax + oay * oay + oaz * oaz;
  const A = baba - bard * bard;
  let B = baba * rdoa - baoa * bard;
  let C = baba * oaoa - baoa * baoa - r * r * baba;
  let h = B * B - A * C;
  if (h < 0) return -1;
  // the side: where the ray meets the round body between the ends
  let y;
  if (A > 1e-9) {
    const t = (-B - Math.sqrt(h)) / A;
    y = baoa + t * bard;
    if (y > 0 && y < baba) return t;
  } else y = bard > 0 ? 0 : baba; // along the axis: the near end
  // else one of the round ends
  const end = y <= 0 ? a : b;
  const cx = o.x - end.x, cy = o.y - end.y, cz = o.z - end.z;
  B = d.x * cx + d.y * cy + d.z * cz;
  C = cx * cx + cy * cy + cz * cz - r * r;
  h = B * B - C;
  return h > 0 ? -B - Math.sqrt(h) : -1;
}

/**
 * The zones of one soldier. R: his rig (soldiermodel.rig), armL/armR his arms,
 * inner the model (at rest, as loaded: its bones not yet posed).
 */
export function createHitZones(R, armL, armR, inner) {
  const B = R.B;
  inner.updateWorldMatrix(true, true);
  const at = (b) => new THREE.Vector3().setFromMatrixPosition(b.matrixWorld);
  // his own up and forward at rest, in the world
  const up = new THREE.Vector3(0, 1, 0).transformDirection(inner.matrixWorld);
  const fwd = new THREE.Vector3(0, 0, 1).transformDirection(inner.matrixWorld);
  const off = (p, u = 0, f = 0) => p.clone().addScaledVector(up, u).addScaledVector(fwd, f);
  const inv = new THREE.Matrix4();
  /** A point on him at rest, carried by bone b. */
  const pin = (b, p) => ({ b, l: p.clone().applyMatrix4(inv.copy(b.matrixWorld).invert()) });
  const caps = [];
  /** A capsule (or a ball, a = b) of zone `zone`, its ends carried by bones ba and bb. */
  const cap = (zone, side, ba, pa, bb, pb, r, part = zone) => caps.push({ zone, part, side, a: pin(ba, pa), b: pin(bb, pb), r, A: new THREE.Vector3(), B: new THREE.Vector3() });

  const hip = at(B.hip), waist = at(B.waist), sp2 = at(B.sp2), head = at(B.head);
  const thL = at(B.thighL), thR = at(B.thighR), caL = at(B.calfL), caR = at(B.calfR), ftL = at(B.footL), ftR = at(B.footR);
  const sL = at(armL.S), sR = at(armR.S), eL = at(armL.E), eR = at(armR.E), hL = at(armL.H), hR = at(armR.H);
  const neckBase = sL.clone().add(sR).multiplyScalar(0.5);
  const skull = off(head, 0.1, 0.02);
  const beyond = (a, b, k) => b.clone().add(b.clone().sub(a).multiplyScalar(k));

  cap("head", 0, B.head, skull, B.head, skull, 0.118);
  cap("neck", 0, B.sp2, off(neckBase, 0.02, 0), B.head, off(head, 0.03, 0), 0.062);
  cap("chest", 0, B.sp2, off(sp2, 0, 0.02), B.sp2, off(neckBase, -0.01, 0.01), 0.165);
  cap("chest", 0, B.sp2, off(sL, 0.01, 0), B.sp2, off(sR, 0.01, 0), 0.09, "shoulders");
  cap("belly", 0, B.waist, off(waist, 0, 0.02), B.sp2, off(sp2, -0.02, 0.02), 0.15);
  cap("pelvis", 0, B.hip, hip, B.waist, waist, 0.14);
  cap("pelvis", 0, B.hip, off(thL, 0.02, 0), B.hip, off(thR, 0.02, 0), 0.115);
  for (const [s, S, E, H, th, ca, ft] of [[1, sL, eL, hL, thL, caL, ftL], [-1, sR, eR, hR, thR, caR, ftR]]) {
    const arm = s > 0 ? armL : armR;
    cap("arm", s, arm.S, S, arm.E, E, 0.056);
    cap("forearm", s, arm.E, E, arm.H, beyond(E, H, 0.4), 0.046);
    const [bt, bc, bf] = s > 0 ? [B.thighL, B.calfL, B.footL] : [B.thighR, B.calfR, B.footR];
    cap("thigh", s, bt, th, bc, ca, 0.088);
    cap("shin", s, bc, ca, bf, ft, 0.064);
    cap("foot", s, bf, off(ft, -0.05, -0.02), bf, off(ft, -0.07, 0.13), 0.05);
  }

  let posedAt = -1;
  // part: which capsule ("shoulders" of the chest's two); normal: out from its axis at the point
  const hit = { t: 0, zone: "", part: "", side: 0, point: new THREE.Vector3(), normal: new THREE.Vector3() };
  const ab = new THREE.Vector3();
  return {
    caps,
    /** Carry the capsules to the pose drawn now (once per stamp). */
    pose(stamp) {
      if (stamp === posedAt) return;
      posedAt = stamp;
      for (const c of caps) {
        c.A.copy(c.a.l).applyMatrix4(c.a.b.matrixWorld);
        c.B.copy(c.b.l).applyMatrix4(c.b.b.matrixWorld);
      }
    },
    /** The first zone along a ray (o, unit d) nearer than maxT: { t, zone, part, side, point, normal } (reused), or null. */
    test(o, d, maxT, stamp) {
      this.pose(stamp);
      let best = maxT, found = null;
      for (const c of caps) {
        const t = rayCapsule(o, d, c.A, c.B, c.r);
        if (t >= 0 && t < best) (best = t), (found = c);
      }
      if (!found) return null;
      hit.t = best;
      hit.zone = found.zone;
      hit.part = found.part;
      hit.side = found.side;
      hit.point.copy(o).addScaledVector(d, best);
      // the nearest point of the axis, and out from it
      ab.subVectors(found.B, found.A);
      const L = ab.lengthSq();
      const u = L > 1e-9 ? Math.min(1, Math.max(0, hit.normal.subVectors(hit.point, found.A).dot(ab) / L)) : 0;
      hit.normal.copy(found.A).addScaledVector(ab, u).sub(hit.point).negate().normalize();
      return hit;
    },
  };
}
