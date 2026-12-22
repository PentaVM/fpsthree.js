// A fallen soldier's body: a ragdoll in the physics world (physics.js). When
// he dies, twelve rigid bodies take the place of his pose, each where its
// bone was at that moment and moving as he was: pelvis, belly, chest, head,
// upper arms, forearms (with the hands), thighs and shins (with the feet).
// Joints hold them together as a body is held, each with the reach it has:
//   knees and elbows   hinges that bend one way only
//   hips and shoulders a wide swing forward, less back, out to the side, a twist
//   the spine, the neck a little of each, the neck more
// The limits are measured from his rest pose, in his own axes (y up, facing
// +z, x his left), and a little friction in every joint keeps the limbs from
// flapping. The shot that killed him pushes the part it hit; a blast throws
// the whole body. From then on gravity does the rest: he crumples, slumps
// against a container, slides off a stack, rolls down onto the apron.
//
// Each frame the bones take the bodies' places (the skin follows); the rest of
// the skeleton (hands, feet, fingers, the clavicles) keeps the pose it had.
import * as THREE from "three";
import { GROUP, groups } from "./physics.js";

const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const X = V(1, 0, 0), Y = V(0, 1, 0), Z = V(0, 0, 1);

// The joints' reach, radians. flex: about the axis that bends the child
// toward `toward` (positive that way); side: out toward `toward`; twist: about
// the bone. (The shoulders' side range is from a T pose, corrected below for
// how far his arms hang at rest.)
const JOINTS = {
  waist: { flex: [Z, -0.3, 0.75], side: [X, -0.3, 0.3], twist: [-0.35, 0.35] },
  chest: { flex: [Z, -0.25, 0.5], side: [X, -0.25, 0.25], twist: [-0.3, 0.3] },
  neck: { flex: [Z, -0.55, 0.85], side: [X, -0.5, 0.5], twist: [-0.9, 0.9] },
  hipL: { flex: [Z, -0.35, 1.9], side: [X, -0.25, 0.9], twist: [-0.5, 0.5] },
  hipR: { flex: [Z, -0.35, 1.9], side: [X.clone().negate(), -0.25, 0.9], twist: [-0.5, 0.5] },
  knee: { flex: [Z.clone().negate(), -0.02, 2.3], side: [X, -0.06, 0.06], twist: [-0.1, 0.1] },
  shoulder: { flex: [Z, -0.7, 1.5], side: [Y, -1.6, 1.0], twist: [-1.1, 1.1] },
  elbow: { flex: [Z, -0.05, 2.4], side: [Y, -0.1, 0.1], twist: [-0.8, 0.8] },
};

// masses (kg) of a soldier in kit, about 85 in all
const MASS = { pelvis: 12, belly: 9, chest: 19, head: 5.5, up: 2.6, fore: 1.9, thigh: 8.8, shin: 4.6 };

/**
 * physics: the world (physics.js); sol: the soldier's rig, { R (soldiermodel
 * rig), inner, armL, armR }; vel: his velocity (world, m/s).
 */
let ids = 0;
export function createRagdoll(physics, { R, inner, armL, armR }, { vel = V() } = {}) {
  const id = ++ids;
  const { RAPIER, world } = physics;
  const B = R.B;
  // where each bone is now and how it is turned, in the world
  const dp = V(), dq = new THREE.Quaternion(), ds = V();
  inner.updateWorldMatrix(true, true);
  const at = (b) => V().setFromMatrixPosition(b.matrixWorld);
  const turn = (b) => (b.matrixWorld.decompose(dp, dq, ds), dq.clone());
  const scale = (b) => (b.matrixWorld.decompose(dp, dq, ds), ds.x);
  // a bone's rest direction toward another, in his own axes
  const restDir = (a, b) => R.restP.get(b).clone().sub(R.restP.get(a)).normalize();

  const member = groups(GROUP.BODY, GROUP.STATIC | GROUP.PROP | GROUP.PLAYER | GROUP.NADE | GROUP.GUN);
  const parts = [];
  /** A part: a body at bone b (turned as his own axes, as the bone is turned from rest), its colliders, its mass. */
  function part(name, b, mass, shapes) {
    const p = at(b);
    // the body's frame is his own axes, carried by the bone: bone = body x restW
    const q = turn(b).multiply(R.restW.get(b).clone().invert());
    const qi = q.clone().invert();
    const rb = world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic()
        .setTranslation(p.x, p.y, p.z)
        .setRotation(q)
        .setLinvel(vel.x, vel.y, vel.z)
        .setLinearDamping(0.12)
        .setAngularDamping(1.1)
        .setAdditionalSolverIterations(4),
    );
    const local = (w) => w.clone().sub(p).applyQuaternion(qi);
    const each = mass / shapes.length;
    for (const s of shapes) {
      let desc;
      if (s.ball) {
        desc = RAPIER.ColliderDesc.ball(s.r).setTranslation(...local(s.ball).toArray());
      } else if (s.box) {
        desc = RAPIER.ColliderDesc.cuboid(...s.half).setTranslation(...local(s.box).toArray());
      } else {
        // a capsule from point a to point b (world)
        const a = local(s.a), c = local(s.b);
        const d = c.clone().sub(a), len = d.length();
        const rq = new THREE.Quaternion().setFromUnitVectors(Y, d.clone().normalize());
        desc = RAPIER.ColliderDesc.capsule(Math.max(0.01, len / 2 - s.r * 0.6), s.r)
          .setTranslation(...a.clone().add(c).multiplyScalar(0.5).toArray())
          .setRotation(rq);
      }
      world.createCollider(desc.setMass(each).setFriction(0.8).setRestitution(0.05).setCollisionGroups(member).setActiveHooks(RAPIER.ActiveHooks.FILTER_CONTACT_PAIRS), rb);
    }
    physics.own(rb, id);
    const P = { name, bone: b, rb, s: scale(b), q, pos: p.clone() };
    parts.push(P);
    return P;
  }
  const W = at; // (world positions read once, below)
  const hip = W(B.hip), waist = W(B.waist), sp2 = W(B.sp2), head = W(B.head);
  const thL = W(B.thighL), thR = W(B.thighR), caL = W(B.calfL), caR = W(B.calfR), ftL = W(B.footL), ftR = W(B.footR);
  const sL = W(armL.S), sR = W(armR.S), eL = W(armL.E), eR = W(armR.E), hL = W(armL.H), hR = W(armR.H);
  // his own axes in the world now (the pelvis's), for offsets like "up from the head bone"
  const qHip = turn(B.hip).multiply(R.restW.get(B.hip).clone().invert());
  const up = Y.clone().applyQuaternion(qHip), fwd = Z.clone().applyQuaternion(qHip);
  const off = (p, u, f) => p.clone().addScaledVector(up, u).addScaledVector(fwd, f);
  const beyond = (a, b, k) => b.clone().add(b.clone().sub(a).multiplyScalar(k));

  const pelvis = part("pelvis", B.hip, MASS.pelvis, [{ a: thL, b: thR, r: 0.12 }, { a: hip, b: waist, r: 0.13 }]);
  const belly = part("belly", B.waist, MASS.belly, [{ a: waist, b: sp2, r: 0.125 }]);
  const chest = part("chest", B.sp2, MASS.chest, [{ a: sp2, b: off(head, -0.06, 0), r: 0.14 }, { a: sL, b: sR, r: 0.075 }]);
  const skull = part("head", B.head, MASS.head, [{ ball: off(head, 0.09, 0.02), r: 0.11 }]);
  const upL = part("upL", armL.S, MASS.up, [{ a: sL, b: eL, r: 0.05 }]);
  const upR = part("upR", armR.S, MASS.up, [{ a: sR, b: eR, r: 0.05 }]);
  const foL = part("foL", armL.E, MASS.fore, [{ a: eL, b: beyond(eL, hL, 0.35), r: 0.045 }]);
  const foR = part("foR", armR.E, MASS.fore, [{ a: eR, b: beyond(eR, hR, 0.35), r: 0.045 }]);
  const tL = part("thL", B.thighL, MASS.thigh, [{ a: thL, b: caL, r: 0.078 }]);
  const tR = part("thR", B.thighR, MASS.thigh, [{ a: thR, b: caR, r: 0.078 }]);
  const footBox = (ft) => ({ box: off(ft, -0.045, 0.06), half: [0.05, 0.035, 0.11] });
  const shL = part("shL", B.calfL, MASS.shin, [{ a: caL, b: ftL, r: 0.058 }, footBox(ftL)]);
  const shR = part("shR", B.calfR, MASS.shin, [{ a: caR, b: ftR, r: 0.058 }, footBox(ftR)]);

  // ---- the joints
  const raw = world.impulseJoints.raw;
  const fx = V(), fy = V(), fz = V(), fq = new THREE.Quaternion();
  const joints = [];
  /** Join child c to parent p at world point w; t: the child bone's rest direction (his axes); spec from JOINTS. */
  function join(p, c, w, t, spec, sideRange = null) {
    const [ft, f0, f1] = spec.flex, [st, s0, s1] = spec.side;
    // the hinge: the axis that turns t toward `ft`; the side: about the axis that turns t toward `st`
    const a = V().crossVectors(t, ft).normalize();
    const tw = t.clone().addScaledVector(a, -a.dot(t)).normalize();
    const b = V().crossVectors(a, tw).normalize();
    const anchor = (P) => w.clone().sub(P.pos).applyQuaternion(P.q.clone().invert());
    const jd = RAPIER.JointData.generic(anchor(p), anchor(c), a, RAPIER.JointAxesMask.LinX | RAPIER.JointAxesMask.LinY | RAPIER.JointAxesMask.LinZ);
    const j = world.createImpulseJoint(jd, p.rb, c.rb, true);
    j.setContactsEnabled(false);
    // which of the joint's own axes are the twist and the side (it picks them itself from the hinge)
    const F = j.frameX1();
    fq.set(F.x, F.y, F.z, F.w);
    fx.set(1, 0, 0).applyQuaternion(fq);
    fy.set(0, 1, 0).applyQuaternion(fq);
    fz.set(0, 0, 1).applyQuaternion(fq);
    const slot = (u) => {
      const dy = u.dot(fy), dz = u.dot(fz);
      return Math.abs(dy) > Math.abs(dz) ? [4, Math.sign(dy)] : [5, Math.sign(dz)];
    };
    // positive about b turns tw toward b x tw: is that toward `st`?
    const sideSign = Math.sign(V().crossVectors(b, tw).dot(st)) || 1;
    const [r0, r1] = sideRange ?? [s0, s1];
    const lim = (axis, lo, hi, sign = 1) => raw.jointSetLimits(j.handle, axis, sign > 0 ? lo : -hi, sign > 0 ? hi : -lo);
    lim(3, f0, f1, Math.sign(a.dot(fx)) || 1);
    const [ta, ts] = slot(tw);
    lim(ta, spec.twist[0], spec.twist[1], ts);
    const [sa, ss] = slot(b);
    lim(sa, r0, r1, ss * sideSign);
    // a little friction in the joint
    for (const ax of [3, 4, 5]) raw.jointConfigureMotorVelocity(j.handle, ax, 0, 0.35);
    joints.push(j);
    return j;
  }
  const rd = restDir;
  join(pelvis, belly, waist, rd(B.waist, B.sp2), JOINTS.waist);
  join(belly, chest, sp2, rd(B.sp2, B.head), JOINTS.chest);
  join(chest, skull, head, rd(B.sp2, B.head), JOINTS.neck);
  join(pelvis, tL, thL, rd(B.thighL, B.calfL), JOINTS.hipL);
  join(pelvis, tR, thR, rd(B.thighR, B.calfR), JOINTS.hipR);
  join(tL, shL, caL, rd(B.calfL, B.footL), JOINTS.knee);
  join(tR, shR, caR, rd(B.calfR, B.footR), JOINTS.knee);
  for (const [up, fo, arm, s, e] of [[upL, foL, armL, sL, eL], [upR, foR, armR, sR, eR]]) {
    const t = rd(arm.S, arm.E);
    // how far the arm hangs below level at rest: the side range is from a T pose
    const droop = Math.asin(Math.max(-1, Math.min(1, -t.y)));
    const [, s0, s1] = JOINTS.shoulder.side;
    join(chest, up, s, t, JOINTS.shoulder, [s0 + droop, s1 + droop]);
    join(up, fo, e, rd(arm.E, arm.H), JOINTS.elbow);
  }

  // ---- the bones follow the bodies
  const bq = new THREE.Quaternion(), bp = V(), bs = V(), pm = new THREE.Matrix4(), lm = new THREE.Matrix4();
  // what each bone was before, to give back when he gets up again (reset)
  const saved = parts.map((P) => ({ b: P.bone, p: P.bone.position.clone(), q: P.bone.quaternion.clone(), s: P.bone.scale.clone() }));
  const order = [pelvis, belly, chest, skull, upL, foL, upR, foR, tL, shL, tR, shR];
  let settled = false; // asleep, and posed so once
  const api = {
    id,
    parts,
    pelvis,
    /** Pose the bones from the bodies (after the physics has stepped). */
    pose() {
      const asleep = parts.every((P) => P.rb.isSleeping());
      if (asleep && settled) return;
      settled = asleep;
      for (const P of order) {
        const b = P.bone, t = P.rb.translation(), r = P.rb.rotation();
        bp.set(t.x, t.y, t.z);
        bq.set(r.x, r.y, r.z, r.w).multiply(R.restW.get(b));
        bs.setScalar(P.s);
        b.parent.updateWorldMatrix(true, false);
        lm.compose(bp, bq, bs);
        pm.copy(b.parent.matrixWorld).invert();
        lm.premultiply(pm).decompose(b.position, b.quaternion, b.scale);
      }
    },
    /** Push the part nearest a world point (N s). */
    hit(point, J) {
      let best = null, bd = Infinity;
      for (const P of parts) {
        const t = P.rb.translation();
        const d = (t.x - point.x) ** 2 + (t.y - point.y) ** 2 + (t.z - point.z) ** 2;
        if (d < bd) (bd = d), (best = P);
      }
      best?.rb.applyImpulseAtPoint(J, point, true);
    },
    /** Where the pelvis is (world). */
    where(out = V()) {
      const t = pelvis.rb.translation();
      return out.set(t.x, t.y, t.z);
    },
    /** Gone: bodies out of the world, the bones as they were. */
    dispose() {
      for (const P of parts) physics.remove(P.rb);
      parts.length = 0;
      for (const s of saved) (s.b.position.copy(s.p), s.b.quaternion.copy(s.q), s.b.scale.copy(s.s));
    },
  };
  return api;
}
