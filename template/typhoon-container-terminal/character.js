// The player's own character, seen from behind in the third-person view
// (main.js). assets/character.glb: "CODMW2 - Custom Velikan gmod/garry's mod"
// (CREDITS.md), a ValveBiped skeleton in inches, standing y up and facing +z,
// baked down to one atlas and one skinned mesh. Nothing is animated in the
// file: every frame the pose is made here.
//   legs    a gait with planted feet: each foot steps along the hips' line,
//           a two-bone solve per leg keeps the sole on the ground, the hips
//           turn toward a strafe (and away from it, walking backwards)
//   torso   turned back to the aim over the hips, bent with the look up and
//           down, leaned into Q/E, crouched, sliding
//   rifle   shouldered and pointed at what the crosshair is on; at the port
//           when running; rolled for the magazine in a reload; kicked by
//           each shot; dropped in a fall
//   hands   solved to the rifle's grips (soldiermodel.js GRIP), the left one
//           taking the magazine out to the vest and back in a reload
import * as THREE from "three";
import { clone as cloneSkinned } from "three/addons/utils/SkeletonUtils.js";
import { createRifle, createMagazine, gltfLoader, rifleModel } from "./rifle.js";
import { rig, VALVE, GRIP, CURL, pose, handFrame } from "./soldiermodel.js";
import { solveArm } from "./armsrig.js";
import { suppressedFlash } from "./viewmodel.js";
import { makeGrenade } from "./grenades.js";

const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const Qn = () => new THREE.Quaternion();
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const clamp01 = (x) => clamp(x, 0, 1);
const ease = (t) => t * t * (3 - 2 * t);
const AXX = V(1, 0, 0), AXY = V(0, 1, 0), AXZ = V(0, 0, 1);
const TAU = Math.PI * 2;
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

export const CHARACTER = { url: "./assets/character.glb", scale: 0.0254 * 1.03 };
let PROTO = null;
export async function loadCharacterModel(url = CHARACTER.url) {
  try {
    const gltf = await gltfLoader.loadAsync(url);
    PROTO = gltf.scene;
    PROTO.updateMatrixWorld(true);
    return true;
  } catch (e) {
    console.warn("character model", e);
    return false;
  }
}
export const characterModel = () => !!PROTO;

// the left hand round a magazine (as viewmodel.js holds it), in the magazine's space
const HAND_ON_MAG = handFrame(V(0.15, -0.35, -0.92), V(1, 0.05, 0.15), V(-0.046, 0.02, 0.05));
const MAG_IN_HAND = HAND_ON_MAG.clone().invert();

/** The character, its root at the player's feet, facing -z. */
export function createCharacter(mats) {
  const root = new THREE.Group();
  root.name = "player-character";
  const tilt = new THREE.Group(); // a fall turns about the feet
  root.add(tilt);
  const wrapper = new THREE.Group();
  wrapper.rotation.y = Math.PI;
  wrapper.scale.setScalar(CHARACTER.scale);
  tilt.add(wrapper);
  const inner = cloneSkinned(PROTO);
  inner.traverse((o) => {
    if (!o.isMesh) return;
    o.frustumCulled = false;
    o.castShadow = true;
    o.material = mats.adopt(o.material);
  });
  wrapper.add(inner);
  wrapper.updateMatrixWorld(true);
  const R = rig(inner, wrapper, VALVE);
  const { B, rot, restL, restP } = R;
  const armL = R.mkArm("L"), armR = R.mkArm("R");
  const unit = CHARACTER.scale;
  // the legs' measures, in metres
  const Lt = restP.get(B.calfL).distanceTo(restP.get(B.thighL)) * unit;
  const Lc = restP.get(B.footL).distanceTo(restP.get(B.calfL)) * unit;
  const hipY = restP.get(B.thighL).y * unit; // the hip joints over the ground, standing
  const ankleY = restP.get(B.footL).y * unit;
  const legLen = hipY - ankleY;

  // the player's rifle: the riflescope and the suppressor, as in the hands
  const rifle = createRifle(mats, { scope: true, suppressor: true, ocular: false, shadows: true, camo: true });
  root.add(rifle);
  const flash = suppressedFlash(mats);
  rifle.userData.muzzle.add(flash);
  // the magazine in the left hand during a reload
  const loose = createMagazine(mats);
  loose.visible = false;
  root.add(loose);
  loose.traverse((o) => o.isMesh && (o.castShadow = true));
  // a grenade in the left hand while it is thrown
  const held = { frag: makeGrenade("frag", mats), smoke: makeGrenade("smoke", mats) };
  for (const g of Object.values(held)) (g.visible = false), root.add(g);
  const handW = V();

  const S = {
    phase: 0, A: 0, legYaw: 0, back: 0, crouch: 0, ready: 0.6, aim: 0, run: 0, lean: 0, slide: 0,
    recoil: 0, flashT: 0, hurt: 0, hurtDir: 0, breath: 0, lastFire: 9, dead: false, death: null, fall: 0,
  };
  const PR = pose(CURL.R), PRfire = pose(CURL.Rfire), PL = pose(CURL.L), PLmag = pose(CURL.Lmag);
  const RYQ = Qn().setFromAxisAngle(AXY, Math.PI), RYQi = RYQ.clone().invert();
  const rel = new THREE.Matrix4(), rp = V(), rq = Qn(), rs = V(1, 1, 1), qD = Qn();
  const rm = new THREE.Matrix4(), hmR = new THREE.Matrix4(), hmL = new THREE.Matrix4(), magM = new THREE.Matrix4(), tM = new THREE.Matrix4();
  const toInner = new THREE.Matrix4();
  const sh = V(), aimL = V(), tmp = V(), tmp2 = V(), qa = Qn(), qb = Qn(), look = new THREE.Matrix4();
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const pA = V(), qA = Qn(), sA = V(), pB = V(), qB = Qn(), sB = V();
  const mixM = (a, b, k, out) => {
    a.decompose(pA, qA, sA);
    b.decompose(pB, qB, sB);
    return out.compose(pA.lerp(pB, k), qA.slerp(qB, k), sA.set(1, 1, 1));
  };
  const gun = { v: V(), w: V(), rest: Qn(), settled: false };
  const LEFT = { thigh: B.thighL, calf: B.calfL, foot: B.footL, off: 0 };
  const RIGHT = { thigh: B.thighR, calf: B.calfR, foot: B.footR, off: Math.PI };
  const twistBones = [[B.wristL, armL, 0.6], [B.ulnaL, armL, 0.3], [B.wristR, armR, 0.6], [B.ulnaR, armR, 0.3]].filter((x) => x[0]);
  const dq = Qn(), restHi = Qn();

  /** One leg: the foot's place along the hips' line (fwd, metres ahead of the
   *  hip) and its lift, solved for the thigh and the knee; the sole kept flat. */
  function leg(L, fwd, lift, drop, toe) {
    const h = clamp(legLen - drop - lift, 0.05, (Lt + Lc) * 0.999);
    const D = clamp(Math.hypot(fwd, h), Math.abs(Lt - Lc) + 0.01, (Lt + Lc) * 0.999);
    const knee = Math.PI - Math.acos(clamp((Lt * Lt + Lc * Lc - D * D) / (2 * Lt * Lc), -1, 1));
    const thigh = Math.atan2(fwd, h) + Math.acos(clamp((Lt * Lt + D * D - Lc * Lc) / (2 * Lt * D), -1, 1));
    return { thigh, knee, foot: thigh - knee + toe };
  }
  const setLeg = (L, a) => {
    rot(L.thigh, AXX, -a.thigh);
    rot(L.calf, AXX, a.knee);
    rot(L.foot, AXX, a.foot);
  };
  const lerpLeg = (a, b, k) => ({ thigh: a.thigh + (b.thigh - a.thigh) * k, knee: a.knee + (b.knee - a.knee) * k, foot: a.foot + (b.foot - a.foot) * k });

  const api = {
    root,
    rifle,
    get muzzle() {
      return rifle.userData.muzzle;
    },
    get eject() {
      return rifle.userData.eject;
    },
    get dead() {
      return S.dead;
    },
    /** The head's height over the feet now (the camera's pivot follows it). */
    headY: restP.get(B.head).y * unit,
    /**
     * o: { speed, fwd, side (m/s in the body's frame), aim 0..1, pitch (rad),
     *      crouch 0..1, run 0..1, aimAt (world point or null), reload (-1, or 0..1 of a reload),
     *      lean -1..1, slide 0..1 }
     */
    update(dt, o) {
      dt = Math.min(dt, 0.05);
      S.flashT = Math.max(0, S.flashT - dt);
      flash.update(S.flashT);
      S.recoil = Math.max(0, S.recoil - dt * 9);
      S.hurt = Math.max(0, S.hurt - dt * 3);
      S.lastFire += dt;
      if (S.dead) return void dying(dt);
      const k = (tau) => 1 - Math.exp(-dt / tau);
      const speed = o.speed || 0, fwd = o.fwd || 0, side = o.side || 0;
      const moving = Math.hypot(fwd, side) > 0.25;
      S.crouch += ((o.crouch || 0) - S.crouch) * k(0.1);
      S.run += ((o.run || 0) - S.run) * k(0.15);
      S.lean += ((o.lean || 0) - S.lean) * k(0.1);
      S.slide += ((o.slide || 0) - S.slide) * k(0.08);
      S.aim += ((o.aim || 0) - S.aim) * k(0.08);
      const fired = S.lastFire < 0.9 ? 1 : 0;
      const reloading = o.reload >= 0;
      // the rifle up at the shoulder: aiming or firing; at the ready walking; at the port running
      const throwing = o.throw >= 0;
      const readyTo = throwing ? 0.15 : reloading ? 0.35 : Math.max(S.aim, fired, 0.62) * (1 - S.run * (1 - fired));
      S.ready += (readyTo - S.ready) * k(0.12);
      S.breath += dt;

      // ---- the legs: the hips toward where the body goes, a step along their line
      const md = Math.atan2(side, fwd);
      const backTo = moving && Math.abs(md) > 1.95 ? 1 : 0;
      S.back += (backTo - S.back) * k(0.12);
      let yawTo = 0;
      if (moving) yawTo = S.back > 0.5 ? clamp(wrap(md - Math.PI), -1.0, 1.0) * 0.8 : clamp(md, -1.3, 1.3) * 0.75;
      S.legYaw += (yawTo - S.legYaw) * k(0.14);
      S.A += (Math.min(1, speed / 1.0) - S.A) * k(0.1);
      const cadence = 0.7 + speed * 0.17; // strides a second
      const dir = S.back > 0.5 ? -1 : 1;
      S.phase += dt * cadence * TAU * dir * (speed > 0.05 ? 1 : 0);
      // a run is more in the air than on the ground
      const stance = 0.5 - S.run * 0.12;
      // how far a foot goes back while it is on the ground: the body's way in that time
      const stepLen = clamp((speed * stance) / cadence, 0, 1.4) * S.A;
      const lift = (0.09 + S.run * 0.1) * S.A * (1 - S.crouch * 0.4);
      const crouchDrop = S.crouch * 0.36;
      const bob = (0.025 + S.run * 0.03) * S.A * Math.abs(Math.sin(S.phase * 2 + 0.5));
      const drop = crouchDrop + bob + S.aim * 0.02 + 0.015;
      const foot = (L) => {
        const u = ((((S.phase + L.off) / TAU) % 1) + 1) % 1;
        let f, up = 0, toe = 0;
        if (u < stance) f = stepLen / 2 - stepLen * (u / stance);
        else {
          const s = (u - stance) / (1 - stance);
          f = -stepLen / 2 + stepLen * ease(s);
          up = Math.sin(Math.PI * s) * lift;
          toe = Math.sin(Math.PI * Math.min(1, s * 1.6)) * 0.35 * S.A;
        }
        // crouched, the feet sit a little apart front to back
        f += S.crouch * (L.off ? -0.12 : 0.16);
        return leg(L, f, up, drop, toe);
      };
      let aL = foot(LEFT), aR = foot(RIGHT);
      // a slide: down on the hip, the left leg out ahead, the right folded under
      if (S.slide > 0.01) {
        const sL = { thigh: 1.35, knee: 0.15, foot: 0.4 }, sR = { thigh: 0.55, knee: 2.0, foot: -0.6 };
        aL = lerpLeg(aL, sL, S.slide);
        aR = lerpLeg(aR, sR, S.slide);
      }
      const hipTurn = S.legYaw * (1 - S.slide);
      rot(B.hip, AXY, -hipTurn, AXZ, S.slide * 0.25);
      setLeg(LEFT, aL);
      setLeg(RIGHT, aR);
      R.hipDrop(drop + S.slide * 0.42, -S.lean * 0.08, S.slide * 0.1);

      // ---- the torso: back round to the aim, bent with the look, leaned
      const pitch = o.pitch || 0;
      const runLean = S.run * 0.22 * (1 - S.aim);
      const slideBack = -S.slide * 0.55;
      const tip = -pitch * (0.35 + 0.25 * S.ready) + runLean + slideBack + S.hurt * 0.25 + S.crouch * 0.18;
      const twist = hipTurn + S.ready * 0.18 + Math.sin(S.phase) * 0.05 * S.A * (1 - S.ready);
      const roll = S.lean * 0.42 + S.hurt * S.hurtDir * 0.12;
      const br = Math.sin(S.breath * 1.6) * 0.01;
      rot(B.waist, AXX, tip * 0.25, AXY, twist * 0.35);
      qb.setFromAxisAngle(AXZ, roll * 0.3);
      B.waist.quaternion.premultiply(qa.copy(restW(B.waist.parent)).invert().multiply(qb).multiply(restW(B.waist.parent)));
      rot(B.sp1, AXX, tip * 0.25, AXY, twist * 0.25);
      B.sp1.quaternion.premultiply(qa.copy(restW(B.sp1.parent)).invert().multiply(qb).multiply(restW(B.sp1.parent)));
      if (B.sp1b) rot(B.sp1b, AXX, tip * 0.2 + br, AXY, twist * 0.2);
      rot(B.sp2, AXX, tip * 0.2 + br, AXY, twist * 0.2);
      B.sp2.quaternion.premultiply(qa.copy(restW(B.sp2.parent)).invert().multiply(qb.setFromAxisAngle(AXZ, roll * 0.4)).multiply(restW(B.sp2.parent)));
      // the head keeps to the aim: what the torso did not take of the look, and level against the lean
      rot(B.head, AXX, -pitch * 0.3 - tip * 0.2, AXY, -twist * 0.25 + S.ready * 0.1);
      B.head.quaternion.premultiply(qa.copy(restW(B.head.parent)).invert().multiply(qb.setFromAxisAngle(AXZ, -roll * 0.5)).multiply(restW(B.head.parent)));

      wrapper.updateMatrixWorld(true);
      // the chest as it is now, in the root's frame
      rel.multiplyMatrices(inner.matrixWorld.clone().invert(), B.sp2.matrixWorld).decompose(rp, rq, rs);
      qD.copy(rq).multiply(R.restW.get(B.sp2).clone().invert());
      const chestQ = RYQ.clone().multiply(qD).multiply(RYQi);
      const chestP = rp.clone().applyMatrix4(wrapper.matrix).applyMatrix4(tilt.matrix);

      // ---- the rifle
      // shouldered: the stock in the right shoulder's pocket, pointed at the aim point
      const hi = V(0.085, 0.045, -0.3).applyQuaternion(chestQ).add(chestP);
      hi.z += S.recoil * 0.035;
      if (o.aimAt) {
        aimL.copy(o.aimAt);
        root.worldToLocal(aimL);
      } else aimL.set(hi.x, hi.y + Math.sin(pitch) * 10, hi.z - Math.cos(pitch) * 10);
      // (a point too close would turn the rifle sideways)
      tmp.copy(aimL).sub(hi);
      if (tmp.z > -1.5) tmp.z = -1.5;
      look.lookAt(V(), tmp, AXY);
      const qHi = Qn().setFromRotationMatrix(look);
      qHi.multiply(qa.setFromEuler(eul.set(S.recoil * 0.07, 0, 0)));
      // at the port: across the chest, muzzle down and to the left
      const lo = V(0.03, -0.17, -0.26).applyQuaternion(chestQ).add(chestP);
      const qLo = chestQ.clone().multiply(qa.setFromEuler(eul.set(-0.75, 0.55, 0.35)));
      // a reload: in closer, the magazine well rolled toward the left hand
      const ru = reloading ? o.reload : -1;
      const rk = reloading ? Math.sin(Math.PI * clamp01(ru * 1.15)) : 0;
      const rP = V(0.06, -0.07, -0.25).applyQuaternion(chestQ).add(chestP);
      const qR = chestQ.clone().multiply(qa.setFromEuler(eul.set(-0.25, 0.25, 0.55)));
      const rd = ease(S.ready);
      rifle.position.lerpVectors(lo, hi, rd);
      rifle.quaternion.copy(qLo).slerp(qHi, rd);
      if (rk > 0) {
        rifle.position.lerp(rP, rk);
        rifle.quaternion.slerp(qR, rk);
      }
      rifle.position.y += Math.sin(S.phase * 2) * 0.008 * S.A * (1 - S.aim);
      rifle.updateMatrix();
      rm.copy(rifle.matrix);

      // ---- the hands
      hmR.multiplyMatrices(rm, GRIP.R);
      hmL.multiplyMatrices(rm, GRIP.Lnear);
      let leftPose = PL, magOut = false;
      if (reloading) {
        // the magazine's place through the reload, in the root's frame
        const c = rifleModel().magCenter;
        const home = tM.multiplyMatrices(rm, new THREE.Matrix4().makeTranslation(c.x, c.y, c.z)).clone();
        const low = tM.multiplyMatrices(rm, new THREE.Matrix4().makeTranslation(c.x, c.y - 0.14, c.z + 0.02)).clone();
        const pouch = new THREE.Matrix4().compose(V(-0.11, 0, 0).applyQuaternion(chestQ).add(chestP).add(V(0, -0.36, -0.12)), chestQ.clone().multiply(qa.setFromEuler(eul.set(0.35, 0.2, 0.3))), V(1, 1, 1));
        const seg = (a, b) => clamp01((ru - a) / (b - a));
        let hand = null;
        if (ru < 0.12) hand = mixM(hmL, magM.multiplyMatrices(home, HAND_ON_MAG), ease(seg(0, 0.12)), new THREE.Matrix4());
        else if (ru < 0.8) {
          if (ru < 0.22) mixM(home, low, ease(seg(0.12, 0.22)), magM);
          else if (ru < 0.4) mixM(low, pouch, ease(seg(0.22, 0.4)), magM);
          else if (ru < 0.5) magM.copy(pouch).multiply(tM.makeTranslation(0, Math.sin(seg(0.4, 0.5) * Math.PI) * -0.03, 0));
          else if (ru < 0.72) mixM(pouch, low, ease(seg(0.5, 0.72)), magM);
          else mixM(low, home, ease(seg(0.72, 0.8)), magM);
          hand = new THREE.Matrix4().multiplyMatrices(magM, HAND_ON_MAG);
          magOut = ru >= 0.12;
          leftPose = PLmag;
          loose.position.setFromMatrixPosition(magM);
          loose.quaternion.setFromRotationMatrix(magM);
        } else hand = mixM(magM.multiplyMatrices(home, HAND_ON_MAG), hmL, ease(seg(0.8, 1)), new THREE.Matrix4());
        hmL.copy(hand);
      }
      // a throw: the left hand goes back over the shoulder with the grenade, comes over and lets go
      held.frag.visible = held.smoke.visible = false;
      if (throwing) {
        const u = o.throw;
        const at = (x, y, z) => V(x, y, z).applyQuaternion(chestQ).add(chestP);
        const frame = (fingers, palm, p) => handFrame(fingers.applyQuaternion(chestQ), palm.applyQuaternion(chestQ), p);
        const back = frame(V(0.1, 1, 0.3), V(0.2, 0, -1), at(-0.2, 0.22, 0.22));
        const over = frame(V(0, 0.6, -1), V(0.2, -1, 0), at(-0.12, 0.32, -0.42));
        const seg = (a, b) => clamp01((u - a) / (b - a));
        const tmpM2 = new THREE.Matrix4();
        if (u < 0.35) mixM(hmL, back, ease(seg(0, 0.35)), tmpM2);
        else if (u < 0.52) mixM(back, over, ease(seg(0.35, 0.52)), tmpM2);
        else mixM(over, hmL, ease(seg(0.52, 1)), tmpM2);
        hmL.copy(tmpM2);
        leftPose = u < 0.5 ? PLmag : PL;
        if (u < 0.5) {
          const g = held[o.throwKind] ?? held.frag;
          g.visible = true;
          g.position.set(0, 0.075, 0.035).applyMatrix4(hmL);
          g.quaternion.setFromRotationMatrix(hmL);
        }
      }
      handW.setFromMatrixPosition(hmL);
      loose.visible = magOut;
      rifle.userData.mag.visible = !magOut;
      toInner.multiplyMatrices(tilt.matrix, wrapper.matrix).invert();
      const shoulder = (arm) => R.where(arm.S, sh).applyMatrix4(tilt.matrix).clone();
      // elbows: the right out and down, the left under the handguard
      const poleR = V(0.55, 0.9, 0.2).applyQuaternion(chestQ).add(chestP);
      const poleL = V(-0.35, 0.6, -0.1).applyQuaternion(chestQ).add(chestP);
      solveArm(armR, toInner, shoulder(armR), hmR, poleR, S.lastFire < 0.12 ? PRfire : PR, false);
      wrapper.updateMatrixWorld(true);
      solveArm(armL, toInner, shoulder(armL), hmL, poleL, leftPose, false);
      // the forearm's twist bones share a part of the hand's turn (no candy-wrapper wrists)
      for (const [b, arm, share] of twistBones) {
        dq.copy(restL.get(arm.H)).invert().premultiply(arm.H.quaternion);
        b.quaternion.copy(restHi.identity().slerp(dq, share)).multiply(restL.get(b));
      }
    },
    /** Where the left hand is now (world): a grenade leaves it. */
    handL(out) {
      return root.localToWorld(out.copy(handW));
    },
    fire() {
      S.flashT = 0.05;
      S.recoil = 1;
      S.lastFire = 0;
      flash.shot(true);
    },
    /** Hit: a jerk away from the side it came from (-1 left .. 1 right). */
    flinch(side = 0) {
      S.hurt = 1;
      S.hurtDir = side;
    },
    /** The fall. dir: the way it goes, in the root's frame. */
    die(dir = V(0, 0, 1)) {
      if (S.dead) return;
      S.dead = true;
      held.frag.visible = held.smoke.visible = false;
      flash.update(0);
      loose.visible = false;
      rifle.userData.mag.visible = true;
      const d = V(dir.x, 0, dir.z);
      if (d.lengthSq() < 1e-6) d.set(0, 0, 1);
      d.normalize();
      S.death = { t: 0, axis: V().crossVectors(AXY, d).normalize(), dir: d, forward: d.z < -0.3, knees: 0.7 + Math.random() * 0.5, twist: (Math.random() - 0.5) * 0.8, dur: 1.2 };
      for (const arm of [armL, armR]) {
        arm.S.quaternion.copy(restL.get(arm.S));
        arm.E.quaternion.copy(restL.get(arm.E));
        arm.H.quaternion.copy(restL.get(arm.H));
        for (const f of [...arm.fingers.flat(), ...arm.thumb]) f.quaternion.copy(restL.get(f));
      }
      gun.v.set(d.x * 0.6 + (Math.random() - 0.5) * 0.6, 0.6 + Math.random() * 0.5, d.z * 0.6);
      gun.w.set((Math.random() - 0.5) * 6, (Math.random() - 0.5) * 5, (Math.random() - 0.5) * 8);
      gun.rest.setFromEuler(new THREE.Euler(0, rifle.rotation.y + (Math.random() - 0.5) * 2.5, Math.random() < 0.5 ? Math.PI / 2 : -Math.PI / 2, "YXZ"));
      gun.settled = false;
    },
    reset() {
      S.dead = false;
      S.death = null;
      S.recoil = S.hurt = 0;
      S.lastFire = 9;
      tilt.quaternion.identity();
      tilt.position.set(0, 0, 0);
      tilt.updateMatrix();
      inner.traverse((b) => b.isBone && b.quaternion.copy(restL.get(b)));
    },
  };
  function restW(b) {
    return R.restW.get(b) || qb.identity();
  }

  const tq = Qn();
  function dying(dt) {
    const D = S.death;
    D.t += dt;
    const u = clamp01(D.t / D.dur);
    const kk = ease(clamp01(D.t / 0.35));
    const knee = D.knees * kk * (1 - 0.6 * ease(clamp01((D.t - 0.5) / 0.6)));
    rot(B.thighL, AXX, -knee * 0.55 - D.twist * 0.2);
    rot(B.thighR, AXX, -knee * 0.5 + D.twist * 0.2);
    rot(B.calfL, AXX, knee);
    rot(B.calfR, AXX, knee * 0.9);
    rot(B.footL, AXX, -knee * 0.3);
    rot(B.footR, AXX, -knee * 0.3);
    R.hipDrop(knee * 0.18 * (1 - u * 0.5));
    const jerk = Math.sin(clamp01(D.t / 0.25) * Math.PI) * 0.35;
    const slump = (D.forward ? 0.55 : -0.2) * ease(u);
    rot(B.waist, AXX, (jerk * (D.forward ? 1 : -1) + slump) * 0.4, AXY, D.twist * 0.5 * u);
    rot(B.sp1, AXX, slump * 0.4, AXY, D.twist * 0.4 * u);
    rot(B.sp2, AXX, slump * 0.3);
    rot(B.head, AXX, (D.forward ? 0.4 : -0.5) * ease(u), AXZ, D.twist * 0.6 * u);
    rot(armL.S, AXZ, 0.6 - 0.25 * u, AXX, -0.3 * u);
    rot(armR.S, AXZ, -0.6 + 0.25 * u, AXX, -0.3 * u);
    const g = clamp01((D.t - 0.12) / (D.dur - 0.12));
    let ang = g * g * (Math.PI / 2 - 0.1);
    if (D.t > D.dur) ang = Math.PI / 2 - 0.1 - Math.exp(-(D.t - D.dur) * 9) * Math.sin((D.t - D.dur) * 22) * 0.05;
    tilt.quaternion.copy(tq.setFromAxisAngle(D.axis, ang));
    tilt.position.set(D.dir.x * knee * 0.12, Math.sin(ang) * 0.12 - knee * 0.05 * (1 - g), D.dir.z * knee * 0.12);
    tilt.updateMatrix();
    if (!gun.settled) {
      gun.v.y -= 9.8 * dt;
      rifle.position.addScaledVector(gun.v, dt);
      tmp2.copy(gun.w).multiplyScalar(dt);
      const l = tmp2.length();
      if (l > 1e-6) rifle.quaternion.premultiply(qa.setFromAxisAngle(tmp2.normalize(), l));
      if (rifle.position.y < 0.03) {
        rifle.position.y = 0.03;
        if (gun.v.y < -1) {
          gun.v.y *= -0.25;
          gun.v.x *= 0.5;
          gun.v.z *= 0.5;
          gun.w.multiplyScalar(0.4);
        } else {
          gun.v.set(0, 0, 0);
          gun.w.set(0, 0, 0);
          gun.settled = true;
        }
      }
    } else rifle.quaternion.slerp(gun.rest, 1 - Math.exp(-dt / 0.06));
  }
  return api;
}
