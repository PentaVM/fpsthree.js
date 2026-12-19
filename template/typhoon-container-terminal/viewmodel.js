// What the player sees of themselves: two sleeved arms in tactical gloves
// holding the AR-15, riding on the chest camera. The rifle moves between a
// hip carry and the sight picture (aim), kicks and settles with every shot,
// lags behind a turn, bobs with the stride, and is reloaded by the left hand.
// The arms are solved each frame from the shoulders to wherever the rifle
// puts the hands, so the sleeves bend at the elbows.
import * as THREE from "three";
import { createRifle, rifleModel } from "./rifle.js";
import { createHand, createArm, POSES } from "./hands.js";
import { armsModel, createArmsRig } from "./armsrig.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const ease = (t) => t * t * (3 - 2 * t);
const clamp01 = (x) => Math.max(0, Math.min(1, x));

/** A transform from the hand's finger direction y and palm normal z (made
 *  square to each other), and the thumb side x from those, at a position. */
function basis(y, z, p) {
  const Y = y.clone().normalize();
  const Z = z.clone().addScaledVector(Y, -z.dot(Y)).normalize();
  const X = new THREE.Vector3().crossVectors(Y, Z);
  return new THREE.Matrix4().makeBasis(X, Y, Z).setPosition(p);
}

// Hand poses in the rifle's space (see hands.js: x thumb side, y fingers, z palm).
// Right hand: palm on the right of the grip, fingers forward then round the front.
// Left hand: palm up under the handguard, fingers across to the right, thumb forward.
// One set for the code-built rifle and one for the model's, which is built to a different layout.
const SETS = {
  built: {
    R: basis(V(0.08, -0.417, -0.905), V(-1, 0, 0), V(0.030, -0.078, 0.082)),
    L: basis(V(1, 0, 0.05), V(0, 1, 0), V(-0.060, -0.056, -0.285)),
    LMAG: basis(V(1, 0, 0), V(0, 1, 0), V(-0.050, -0.118, -0.050)),
    aim: V(0.0, -0.0838, -0.2980),
  },
  model: {
    R: basis(V(0.08, -0.417, -0.905), V(-1, 0, 0), V(0.030, -0.078, 0.082)),
    L: basis(V(1, 0, 0.05), V(0, 1, 0), V(-0.012, -0.058, -0.285)),
    LMAG: basis(V(1, 0, 0), V(0, 1, 0), V(-0.050, -0.118, -0.050)),
    aim: V(0.0, -0.0838, -0.2980),
  },
};
export let HAND_R = SETS.built.R, HAND_L = SETS.built.L;
let HAND_L_MAG = SETS.built.LMAG;
const POSE = {
  hip: { pos: V(0.115, -0.205, -0.430), yaw: 0.07, pitch: 0.02, roll: -0.03 },
  aim: { pos: V(0.0, -0.0838, -0.2980), yaw: 0.0, pitch: 0.0, roll: 0.0 },
};
/** Picks the hand poses (and the sight picture) for whichever rifle is in use. Call after the rifle model has loaded. */
export function selectHandPoses() {
  const set = rifleModel() ? SETS.model : SETS.built;
  HAND_R = set.R;
  HAND_L = set.L;
  HAND_L_MAG = set.LMAG;
  const sight = rifleModel() ? rifleModel().sight : null;
  // the sight on the camera's axis, its window a fixed distance from the eye
  POSE.aim.pos.copy(sight ? V(-sight.x, -sight.y, -SIGHT_DIST - sight.z) : set.aim);
}
const SIGHT_DIST = 0.40;
// How the model's gloves close: curls in radians for the three joints of each finger, and the thumb.
const POSE_RIG = {
  R: { fingers: [[0.5, 0.7, 0.5], [1.0, 1.2, 0.8], [1.0, 1.2, 0.8], [1.0, 1.2, 0.8]], thumb: [0.2, 0.4, 0.3], palm: (a) => V(-a.sign * 0.0, -2.0, 0) },
  L: { fingers: [[0.9, 1.1, 0.8], [0.9, 1.1, 0.8], [0.9, 1.1, 0.8], [0.9, 1.1, 0.8]], thumb: [0.1, 0.3, 0.2], palm: (a) => V(-a.sign * 0.0, -2.0, 0) },
};
const SHOULDER_R = V(0.20, -0.22, -0.02), SHOULDER_L = V(-0.20, -0.22, -0.02);
const POLE_R = V(0.25, -1, 0.7), POLE_L = V(-0.25, -1, 0.7);
export const FOV_HIP = 104, FOV_AIM = 64;

export function createViewmodel({ camera, mats }) {
  const root = new THREE.Group();
  root.name = "viewmodel";
  camera.add(root);

  selectHandPoses();
  const rifle = createRifle(mats);
  root.add(rifle);
  // the arms: the model's, solved on a skeleton; or the code-built ones
  const rig = armsModel() ? createArmsRig(mats) : null;
  let handR, handL, armR, armL;
  if (rig) root.add(rig.group);
  else {
    handR = createHand(mats, POSES.grip, false);
    handL = createHand(mats, POSES.fore, true);
    root.add(handR, handL);
    armR = createArm(mats, { scale: 1.0, length: 1.4, shoulder: false });
    armL = createArm(mats, { scale: 1.0, length: 1.4, shoulder: false });
    root.add(armR.group, armL.group);
  }

  // the muzzle flash lives on the muzzle
  const flash = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.2, 0.2), mats.flash);
  const star2 = star.clone();
  star2.rotation.z = Math.PI / 4;
  const cone = new THREE.Mesh(new THREE.ConeGeometry(0.03, 0.16, 8, 1, true).rotateX(-Math.PI / 2).translate(0, 0, -0.08), mats.flash);
  flash.add(star, star2, cone);
  flash.visible = false;
  for (const m of flash.children) m.frustumCulled = false;
  rifle.userData.muzzle.add(flash);

  const st = {
    aim: 0, // 0 hip .. 1 sight picture
    kick: 0, // recoil, 0..1 decaying
    kickYaw: 0,
    flashT: 0,
    reload: -1, // seconds into a reload, -1 when none
    lagX: 0, lagY: 0, vx: 0, vy: 0,
    lastYaw: null, lastPitch: null,
    bobT: 0,
    sprint: 0,
  };
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const q = new THREE.Quaternion(), q2 = new THREE.Quaternion();
  const rm = new THREE.Matrix4(), hm = new THREE.Matrix4(), hm2 = new THREE.Matrix4();
  const wristLocal = V(0, -0.022, 0);
  const wr = V(0, 0, 0), wl = V(0, 0, 0);
  const sMag = new THREE.Vector3(), sMagQ = new THREE.Quaternion(), sMagS = new THREE.Vector3();
  const lm = new THREE.Matrix4();
  const camEul = new THREE.Euler(0, 0, 0, "YXZ");
  const RELOAD_T = 2.4;

  function handMatrices(reloadT) {
    // the left hand: on the handguard, down to the magazine and back
    let k = 0;
    if (reloadT >= 0) {
      const u = reloadT / RELOAD_T;
      k = u < 0.16 ? ease(u / 0.16) : u < 0.74 ? 1 : 1 - ease((u - 0.74) / 0.2);
    }
    const a = HAND_L, b = HAND_L_MAG;
    a.decompose(sMag, sMagQ, sMagS);
    const p0 = sMag.clone(), q0 = sMagQ.clone();
    b.decompose(sMag, sMagQ, sMagS);
    const p = p0.lerp(sMag, clamp01(k)), qq = q0.slerp(sMagQ, clamp01(k));
    return lm.compose(p, qq, V(1, 1, 1));
  }

  return {
    root,
    rifle,
    get muzzle() {
      return rifle.userData.muzzle;
    },
    arms: rig ? { R: rig.group, L: rig.group } : { R: armR.group, L: armL.group },
    rig,
    get reloading() {
      return st.reload >= 0;
    },
    get aimAmount() {
      return st.aim;
    },
    /** One shot: kick the rifle and flash the muzzle. */
    fire() {
      st.kick = Math.min(1.4, st.kick + 0.75);
      st.kickYaw = (Math.random() - 0.5) * 2;
      st.flashT = 0.045;
      flash.rotation.z = Math.random() * 6.28;
      const s = 0.8 + Math.random() * 0.5;
      flash.scale.set(s, s, 0.8 + Math.random() * 0.6);
    },
    startReload() {
      if (st.reload < 0) st.reload = 0;
    },
    /** Reload's progress as it passes the point where the new magazine seats (once). */
    update(dt, { aiming, speed, phase, running, mode = "play" }) {
      // aim
      const target = aiming && st.reload < 0 ? 1 : 0;
      st.aim += (target - st.aim) * (1 - Math.exp(-dt / 0.065));
      if (Math.abs(target - st.aim) < 0.001) st.aim = target;
      const a = ease(clamp01(st.aim));
      camera.fov = FOV_HIP + (FOV_AIM - FOV_HIP) * a;
      camera.updateProjectionMatrix();
      st.kick = Math.max(0, st.kick - dt * 7.5);
      st.flashT = Math.max(0, st.flashT - dt);
      flash.visible = st.flashT > 0;

      // how fast the view is turning (the rifle lags behind it)
      camEul.setFromQuaternion(camera.quaternion);
      if (st.lastYaw === null) (st.lastYaw = camEul.y), (st.lastPitch = camEul.x);
      let dy = camEul.y - st.lastYaw;
      if (dy > Math.PI) dy -= Math.PI * 2;
      if (dy < -Math.PI) dy += Math.PI * 2;
      const dp = camEul.x - st.lastPitch;
      st.lastYaw = camEul.y;
      st.lastPitch = camEul.x;
      const inv = dt > 0 ? 1 / dt : 0;
      const wantX = THREE.MathUtils.clamp(-dy * inv * 0.0026, -0.05, 0.05) * (1 - a * 0.6);
      const wantY = THREE.MathUtils.clamp(dp * inv * 0.0022, -0.04, 0.04) * (1 - a * 0.6);
      const k = 1 - Math.exp(-dt / 0.07);
      st.lagX += (wantX - st.lagX) * k;
      st.lagY += (wantY - st.lagY) * k;

      // the stride
      const move = Math.min(1, speed / 2.3);
      const run = running ? 1 : 0;
      st.sprint += (run * move - st.sprint) * (1 - Math.exp(-dt / 0.2));
      const bobAmp = move * (1 - a * 0.75);
      const bx = Math.cos(phase * 0.5) * 0.007 * bobAmp;
      const by = Math.abs(Math.sin(phase * 0.5 + 0.3)) * 0.009 * bobAmp - 0.003 * bobAmp;

      // pose: hip to aim, then sprint's low carry
      const P = POSE.hip, Q = POSE.aim;
      const pos = V(0, 0, 0).lerpVectors(P.pos, Q.pos, a);
      let yaw = P.yaw + (Q.yaw - P.yaw) * a, pitch = P.pitch + (Q.pitch - P.pitch) * a, roll = P.roll + (Q.roll - P.roll) * a;
      // sprint: rifle across the body, muzzle down-left
      pos.x += -0.07 * st.sprint;
      pos.y += -0.045 * st.sprint;
      yaw += 0.42 * st.sprint;
      pitch += -0.22 * st.sprint;
      roll += 0.12 * st.sprint;
      // recoil: back into the shoulder, muzzle up, a little sideways
      const kk = st.kick * st.kick * (1 - 0.45 * a);
      pos.z += 0.040 * kk;
      pos.y += 0.004 * kk;
      pitch += 0.060 * kk;
      yaw += 0.012 * kk * st.kickYaw;
      // lag and bob
      pos.x += st.lagX + bx;
      pos.y += st.lagY + by;
      yaw += st.lagX * 1.2;
      pitch += st.lagY * 1.2;

      // reload: dip, mag out, mag in, up
      let magY = 0, magOut = 0, magShow = true;
      if (st.reload >= 0) {
        st.reload += dt;
        const u = st.reload / RELOAD_T;
        const dip = u < 0.12 ? ease(u / 0.12) : u < 0.82 ? 1 : 1 - ease((u - 0.82) / 0.16);
        pos.y += -0.045 * dip;
        pos.x += -0.020 * dip;
        pitch += 0.10 * dip;
        roll += -0.20 * dip;
        if (u > 0.2 && u < 0.34) {
          const e = (u - 0.2) / 0.14;
          magY = -0.45 * e * e;
          magOut = -0.08 * e;
        } else if (u >= 0.34 && u < 0.46) magShow = false;
        else if (u >= 0.46 && u < 0.64) {
          const e = 1 - (u - 0.46) / 0.18;
          magY = -0.22 * e * e;
          magOut = 0.03 * e;
        } else if (u >= 0.64 && u < 0.7) pos.z += 0.02 * Math.sin(((u - 0.64) / 0.06) * Math.PI); // the slap
        if (u >= 1) st.reload = -1;
      }
      rifle.userData.mag.visible = magShow;
      rifle.userData.mag.position.set(magOut, magY, 0);

      eul.set(pitch, yaw, roll);
      q.setFromEuler(eul);
      rifle.position.copy(pos);
      rifle.quaternion.copy(q);
      rifle.updateMatrix();
      rm.copy(rifle.matrix);

      // hands on the rifle
      hm.multiplyMatrices(rm, HAND_R);
      const left = handMatrices(st.reload);
      if (rig) {
        rig.solve("R", SHOULDER_R, hm, POLE_R, POSE_RIG.R);
        hm2.multiplyMatrices(rm, left);
        rig.solve("L", SHOULDER_L, hm2, POLE_L, POSE_RIG.L);
        return;
      }
      handR.matrix.copy(hm);
      handR.matrixAutoUpdate = false;
      wr.copy(wristLocal).applyMatrix4(hm);
      hm.multiplyMatrices(rm, left);
      handL.matrix.copy(hm);
      handL.matrixAutoUpdate = false;
      wl.copy(wristLocal).applyMatrix4(hm);
      armR.solve(SHOULDER_R, wr, POLE_R);
      armL.solve(SHOULDER_L, wl, POLE_L);
    },
  };
}
