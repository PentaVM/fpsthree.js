// An enemy soldier, whole: boots, trousers with knee pads, a camouflage
// blouse under a plate carrier with magazine pouches and a radio, a helmet
// with night-vision mount and goggles over a balaclava (no skin shows), long
// sleeves, gloves, and the same AR-15 the player carries, shouldered or held
// low. Two legs that stride, a torso that leans into the aim, arms solved to
// the rifle's grips each frame, and a fall when he is shot. Built from shared
// geometry and the same 4096 px sheets as the player's arms.
import * as THREE from "three";
import { box, rbox, rod, cyl, lathe, at } from "./kit.js";
import { merge } from "./actors.js";
import { createRifle } from "./rifle.js";
import { createHand, createArm, POSES } from "./hands.js";
import { HAND_R, HAND_L } from "./viewmodel.js";
import { soldierModel, createModelSoldier } from "./soldiermodel.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const ease = (t) => t * t * (3 - 2 * t);
const HIP = 0.94; // pelvis height

export const BODY = { head: 1.64, shoulderY: 1.46, hip: HIP };

let CACHE = null;
function geometries() {
  if (CACHE) return CACHE;
  const g = {};
  // ---- the torso: blouse, carrier, pouches, radio, belt  (y measured from the pelvis)
  const cloth = [], vest = [], shell = [], face = [], helmet = [], lens = [], dark = [];
  cloth.push(rbox(0.31, 0.54, 0.20, 0.07, 0, 0.30, 0, 0, 0, 0, 3)); // chest and belly under the carrier
  cloth.push(rbox(0.31, 0.17, 0.20, 0.07, 0, 0.0, 0, 0, 0, 0, 3)); // hips
  cloth.push(rod(V(0, 0.54, 0), V(0, 0.66, 0), 0.062, 12)); // neck
  vest.push(rbox(0.345, 0.40, 0.235, 0.04, 0, 0.335, 0, 0, 0, 0, 3)); // front/back plates
  vest.push(rbox(0.07, 0.07, 0.25, 0.02, 0.15, 0.55, 0, 0, 0, 0, 2)); // shoulder straps
  vest.push(rbox(0.07, 0.07, 0.25, 0.02, -0.15, 0.55, 0, 0, 0, 0, 2));
  vest.push(rbox(0.36, 0.085, 0.25, 0.025, 0, 0.115, 0, 0, 0, 0, 2)); // the cummerbund
  for (let i = 0; i < 3; i++) shell.push(rbox(0.082, 0.125, 0.052, 0.014, -0.115 + i * 0.115, 0.26, -0.150, 0, 0, 0, 2)); // magazine pouches
  for (let i = 0; i < 3; i++) shell.push(rbox(0.07, 0.012, 0.056, 0.004, -0.115 + i * 0.115, 0.325, -0.150, 0, 0, 0, 1)); // flaps
  shell.push(rbox(0.095, 0.15, 0.058, 0.014, 0.14, 0.10, -0.145, 0, 0, 0, 2)); // utility pouch
  shell.push(rbox(0.11, 0.17, 0.06, 0.012, 0.10, 0.36, 0.158, 0, 0, 0, 2)); // radio on the back
  shell.push(rod(V(0.12, 0.44, 0.17), V(0.14, 0.64, 0.17), 0.004, 5)); // its antenna
  shell.push(rbox(0.29, 0.09, 0.05, 0.01, 0, 0.36, -0.145, 0, 0, 0, 1)); // admin panel
  shell.push(rbox(0.09, 0.07, 0.04, 0.01, -0.14, 0.51, -0.14, 0, 0, 0, 1)); // comms pouch
  // ---- head: balaclava, helmet with NVG mount, goggles
  const headY = BODY.head - HIP;
  const skull = new THREE.SphereGeometry(0.112, 18, 14).scale(0.92, 1.08, 1.0).translate(0, headY, 0);
  face.push(skull);
  face.push(rod(V(0, headY - 0.07, -0.05), V(0, headY - 0.07, -0.025), 0.082, 12)); // the chin and mouth cover
  const helm = new THREE.SphereGeometry(0.142, 20, 12, 0, Math.PI * 2, 0, Math.PI * 0.56).scale(1.0, 0.95, 1.08).translate(0, headY + 0.03, 0.005);
  helmet.push(helm);
  helmet.push(new THREE.TorusGeometry(0.14, 0.012, 6, 22).rotateX(Math.PI / 2).scale(1, 1, 1.05).translate(0, headY - 0.005, 0.005)); // rim
  shell.push(rbox(0.055, 0.045, 0.03, 0.008, 0, headY + 0.055, -0.135, 0, 0, 0, 1)); // NVG mount
  shell.push(rbox(0.03, 0.05, 0.06, 0.008, 0.125, headY + 0.015, 0, 0, 0, 0, 1)); // rail on the side
  shell.push(rbox(0.03, 0.05, 0.06, 0.008, -0.125, headY + 0.015, 0, 0, 0, 0, 1));
  shell.push(rbox(0.012, 0.09, 0.03, 0.005, 0.085, headY - 0.085, -0.02, 0.0, 0, 0.1, 1)); // chin strap
  shell.push(rbox(0.012, 0.09, 0.03, 0.005, -0.085, headY - 0.085, -0.02, 0.0, 0, -0.1, 1));
  shell.push(rbox(0.205, 0.06, 0.04, 0.02, 0, headY - 0.01, -0.095, 0, 0, 0, 3)); // goggle frame
  lens.push(rbox(0.085, 0.045, 0.012, 0.015, 0.048, headY - 0.01, -0.118, 0, 0, 0, 2));
  lens.push(rbox(0.085, 0.045, 0.012, 0.015, -0.048, headY - 0.01, -0.118, 0, 0, 0, 2));
  dark.push(rbox(0.15, 0.012, 0.01, 0.004, 0, headY - 0.065, -0.1, 0, 0, 0, 1)); // the mask's mouth line
  g.torso = { cloth: merge(cloth), vest: merge(vest), shell: merge(shell), face: merge(face), helmet: merge(helmet), lens: merge(lens), dark: merge(dark) };
  // ---- a leg: thigh in trousers, knee pad, shin, boot with a lugged sole
  const thigh = [rod(V(0, 0, 0), V(0, -0.44, 0), 0.082, 14, 0.098)];
  const knee = [rbox(0.085, 0.11, 0.045, 0.02, 0, 0, -0.06, 0, 0, 0, 2)];
  const shin = [rod(V(0, 0, 0), V(0, -0.43, 0), 0.058, 12, 0.074)];
  const pocket = [rbox(0.03, 0.15, 0.13, 0.012, 0.082, -0.19, 0, 0, 0, 0, 2)]; // cargo pocket
  const bootG = [
    rbox(0.105, 0.125, 0.17, 0.03, 0, -0.045, -0.035, 0, 0, 0, 3),
    rbox(0.10, 0.055, 0.115, 0.02, 0, -0.1, -0.075, 0, 0, 0, 2),
  ];
  const sole = [rbox(0.112, 0.035, 0.265, 0.016, 0, -0.118, -0.05, 0, 0, 0, 2)];
  for (let i = 0; i < 7; i++) sole.push(box(0.112, 0.012, 0.014, 0, -0.139, -0.15 + i * 0.037));
  g.leg = { thigh: merge(thigh), knee: merge(knee), shin: merge(shin), pocket: merge(pocket), boot: merge(bootG), sole: merge(sole) };
  return (CACHE = g);
}

/** A soldier. `mats` from actors.js; `variant` varies the walk and the stance. */
export function createSoldier(mats, variant = 0) {
  if (soldierModel()) return createModelSoldier(mats, variant);
  const G = geometries();
  const root = new THREE.Group();
  root.rotation.order = "YXZ";
  const mesh = (geo, mat, parent) => {
    const m = new THREE.Mesh(geo, mat);
    m.frustumCulled = true;
    parent.add(m);
    return m;
  };
  // pelvis / upper body pivot at the hips
  const pelvis = new THREE.Group();
  pelvis.position.y = HIP;
  root.add(pelvis);
  const upper = new THREE.Group();
  pelvis.add(upper);
  const T = G.torso;
  mesh(T.cloth, mats.cloth, upper);
  mesh(T.vest, mats.vest, upper);
  mesh(T.shell, mats.shell, upper);
  mesh(T.face, mats.face, upper);
  mesh(T.helmet, mats.helmet, upper);
  mesh(T.lens, mats.lens, upper);
  mesh(T.dark, mats.dark, upper);
  // legs
  const legs = [];
  for (const sx of [-1, 1]) {
    const hip = new THREE.Group();
    hip.position.set(sx * 0.1, HIP - 0.02, 0);
    root.add(hip);
    mesh(G.leg.thigh, mats.cloth, hip);
    const kneeP = new THREE.Group();
    kneeP.position.y = -0.44;
    hip.add(kneeP);
    mesh(G.leg.knee, mats.shell, kneeP);
    mesh(G.leg.shin, mats.cloth, kneeP);
    mesh(G.leg.pocket, mats.cloth, hip).scale.x = sx;
    const ankle = new THREE.Group();
    ankle.position.y = -0.43;
    kneeP.add(ankle);
    mesh(G.leg.boot, mats.boot, ankle);
    mesh(G.leg.sole, mats.shell, ankle);
    legs.push({ hip, knee: kneeP, ankle });
  }
  // the rifle, the hands and the arms live in the upper body's space
  const rifle = createRifle(mats);
  rifle.children.forEach((c) => (c.frustumCulled = true));
  upper.add(rifle);
  const handR = createHand(mats, POSES.grip, false), handL = createHand(mats, POSES.fore, true);
  upper.add(handR, handL);
  const armR = createArm(mats, { scale: 0.92, length: 1.08, shoulder: true }), armL = createArm(mats, { scale: 0.92, length: 1.08, shoulder: true });
  upper.add(armR.group, armL.group);
  // flash at the muzzle
  const flash = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.34, 0.34), mats.flash);
  const star2 = star.clone();
  star2.rotation.z = Math.PI / 4;
  const cone = new THREE.Mesh(new THREE.ConeGeometry(0.05, 0.28, 8, 1, true).rotateX(-Math.PI / 2).translate(0, 0, -0.14), mats.flash);
  flash.add(star, star2, cone);
  flash.visible = false;
  for (const c of flash.children) c.frustumCulled = false;
  rifle.userData.muzzle.add(flash);

  const S = {
    phase: variant * 1.7,
    aim: 0, // 0 low ready .. 1 shouldered
    dead: false,
    fall: 0, // 0..1
    flashT: 0,
    lean: 0,
    stride: 0,
    recoil: 0,
    pitch: 0,
    hurt: 0,
  };
  const SHOULDER_R = V(0.205, 0.51, 0.0), SHOULDER_L = V(-0.205, 0.51, 0.0);
  const POLE_R = V(0.35, -1, 0.1), POLE_L = V(-0.4, -1, 0.1);
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const rm = new THREE.Matrix4(), hm = new THREE.Matrix4();
  const wr = V(0, 0, 0), wl = V(0, 0, 0), wrist = V(0, -0.022, 0);

  const api = {
    root,
    rifle,
    get dead() {
      return S.dead;
    },
    get fall() {
      return S.fall;
    },
    muzzle: rifle.userData.muzzle,
    /** speed in m/s on the ground, aim 0..1, pitch the torso's lean up/down in radians */
    update(dt, { speed = 0, aim = 0, pitch = 0, time = 0 }) {
      S.flashT = Math.max(0, S.flashT - dt);
      flash.visible = S.flashT > 0;
      S.recoil = Math.max(0, S.recoil - dt * 8);
      S.hurt = Math.max(0, S.hurt - dt * 3);
      if (S.dead) {
        S.fall = Math.min(1, S.fall + dt / 0.9);
        const f = ease(S.fall);
        root.rotation.x = -f * (Math.PI / 2 - 0.06); // falls onto his back
        root.position.y = f * 0.06;
        return;
      }
      S.aim += (aim - S.aim) * (1 - Math.exp(-dt / 0.18));
      S.stride += (Math.min(1, speed / 3.0) - S.stride) * (1 - Math.exp(-dt / 0.15));
      S.phase += dt * (1.5 + speed * 1.05) * Math.PI * 2 * (speed > 0.05 ? 1 : 0.2) * 0.6;
      const A = S.stride;
      // legs: a stride that opens with speed
      const swing = Math.sin(S.phase) * 0.62 * A;
      legs[0].hip.rotation.x = swing;
      legs[1].hip.rotation.x = -swing;
      legs[0].knee.rotation.x = Math.max(0, -Math.sin(S.phase + 0.9)) * 1.0 * A + 0.06;
      legs[1].knee.rotation.x = Math.max(0, Math.sin(S.phase + 0.9)) * 1.0 * A + 0.06;
      legs[0].ankle.rotation.x = -legs[0].knee.rotation.x * 0.25 - swing * 0.2;
      legs[1].ankle.rotation.x = -legs[1].knee.rotation.x * 0.25 + swing * 0.2;
      pelvis.position.y = HIP - Math.abs(Math.cos(S.phase)) * 0.03 * A - S.aim * 0.02;
      pelvis.rotation.y = Math.sin(S.phase) * 0.07 * A;
      // the upper body leans into the aim, and tips with the target's height
      upper.rotation.set(-pitch * 0.5 * S.aim + 0.05 * (1 - S.aim), -pelvis.rotation.y * 1.6 - S.aim * 0.12, 0);
      // rifle: low ready across the front, then up to the shoulder
      const lo = { p: V(0.09, 0.34, -0.20), pitch: -0.95, yaw: 0.28, roll: 0.0 };
      const hi = { p: V(0.075, 0.455, -0.255), pitch: pitch * 0.6, yaw: 0.0, roll: 0.0 };
      const a = ease(S.aim);
      const pos = V(0, 0, 0).lerpVectors(lo.p, hi.p, a);
      pos.z += 0.03 * S.recoil;
      pos.y += Math.sin(S.phase * 2) * 0.006 * A;
      eul.set(lo.pitch + (hi.pitch - lo.pitch) * a + 0.05 * S.recoil, lo.yaw * (1 - a), 0);
      rifle.position.copy(pos);
      rifle.quaternion.setFromEuler(eul);
      rifle.updateMatrix();
      rm.copy(rifle.matrix);
      hm.multiplyMatrices(rm, HAND_R);
      handR.matrix.copy(hm);
      handR.matrixAutoUpdate = false;
      wr.copy(wrist).applyMatrix4(hm);
      hm.multiplyMatrices(rm, HAND_L);
      handL.matrix.copy(hm);
      handL.matrixAutoUpdate = false;
      wl.copy(wrist).applyMatrix4(hm);
      armR.solve(SHOULDER_R, wr, POLE_R);
      armL.solve(SHOULDER_L, wl, POLE_L);
    },
    /** One round fired: flash and kick. */
    fire() {
      S.flashT = 0.05;
      S.recoil = 1;
      const s = 0.8 + Math.random() * 0.6;
      flash.scale.set(s, s, 0.8 + Math.random() * 0.8);
      flash.rotation.z = Math.random() * 6.28;
    },
    /** Hit: a flinch (the torso jerks). */
    flinch() {
      S.hurt = 1;
    },
    die() {
      if (S.dead) return;
      S.dead = true;
      S.fall = 0;
      flash.visible = false;
    },
    reset() {
      S.dead = false;
      S.fall = 0;
      root.rotation.set(0, root.rotation.y, 0);
      root.position.y = 0;
    },
  };
  return api;
}
