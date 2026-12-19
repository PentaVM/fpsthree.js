// The enemy soldier: "Soldier Full Tactical Gear" by DanlyVostok
// (https://sketchfab.com/1799danly), CC BY 4.0. assets/soldier.glb is a fully
// rigged (114-bone) soldier in olive fatigues, plate carrier, helmet with
// headset, goggles and gloves, in metres, facing +z, with an idle clip that is
// not used: the pose is made in code every frame, like the player's arms.
//   legs   : a stride from the speed, swung from the thighs and bent at the knees
//   torso  : leans into the aim and tips with the target's height
//   arms   : two-bone IK to the grips of the same AR-15 the player carries
//   death  : he falls, the rifle drops
import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { clone as cloneSkinned } from "three/addons/utils/SkeletonUtils.js";
import { createRifle } from "./rifle.js";
import { armFromBones, solveArm, POSE0 } from "./armsrig.js";
import { HAND_R } from "./viewmodel.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const Qn = () => new THREE.Quaternion();
const ease = (t) => t * t * (3 - 2 * t);
const AXX = V(1, 0, 0), AXY = V(0, 1, 0), AXZ = V(0, 0, 1);

export const SOLDIER = { url: "./assets/soldier.glb", scale: 1.03, rifleScale: 0.94 };
let PROTO = null;

export async function loadSoldierModel(url = SOLDIER.url) {
  try {
    const gltf = await new GLTFLoader().loadAsync(url);
    PROTO = gltf.scene;
    PROTO.updateMatrixWorld(true);
    return true;
  } catch (err) {
    console.warn("soldier model not loaded, using the code-built soldier:", err);
    PROTO = null;
    return false;
  }
}
export const soldierModel = () => !!PROTO;

// where the soldier's left hand holds the rifle: the rear of the handguard, close in (his arms are short)
const HAND_L_S = (() => {
  const Y = V(1, 0, 0.05).normalize(), Z = V(0, 1, 0);
  const X = new THREE.Vector3().crossVectors(Y, Z);
  return new THREE.Matrix4().makeBasis(X, Y, Z).setPosition(V(-0.055, -0.052, -0.16));
})();

const RY = new THREE.Matrix4().makeRotationY(Math.PI);
const RYQ = new THREE.Quaternion().setFromAxisAngle(AXY, Math.PI);

export function createModelSoldier(mats, variant = 0) {
  const root = new THREE.Group();
  root.name = "soldier";
  const wrapper = new THREE.Group();
  wrapper.rotation.y = Math.PI; // the model faces +z; the game's soldiers face -z
  wrapper.scale.setScalar(SOLDIER.scale);
  root.add(wrapper);
  const inner = cloneSkinned(PROTO);
  wrapper.add(inner);
  inner.traverse((o) => {
    if (!o.isSkinnedMesh) return;
    o.frustumCulled = false;
    o.material = mats.adopt(o.material);
    // a night yard is dark and a soldier has to be seen: a share of his own colour is lit from within
    const m = o.material;
    if (!m.userData.lifted && m.map && !m.transparent) {
      m.userData.lifted = true;
      m.emissive = new THREE.Color(0.2, 0.2, 0.2);
      m.emissiveMap = m.map;
      m.envMapIntensity = 1.6;
      m.needsUpdate = true;
    }
  });
  wrapper.updateMatrixWorld(true);

  const bone = (n) => inner.getObjectByName("CC_Base_" + n);
  const B = {
    waist: bone("Waist_033"), sp1: bone("Spine01_034"), sp2: bone("Spine02_035"), head: bone("Head_038"),
    thighL: bone("L_Thigh_03"), calfL: bone("L_Calf_04"), footL: bone("L_Foot_05"),
    thighR: bone("R_Thigh_018"), calfR: bone("R_Calf_021"), footR: bone("R_Foot_022"),
    hip: bone("Hip_01"),
  };

  // rest data, in the model's frame
  const inv = inner.matrixWorld.clone().invert();
  const rel = new THREE.Matrix4(), rp = new THREE.Vector3(), rq = new THREE.Quaternion(), rs = new THREE.Vector3();
  const restW = new Map(), restL = new Map();
  inner.traverse((o) => {
    if (!o.isBone) return;
    rel.multiplyMatrices(inv, o.matrixWorld).decompose(rp, rq, rs);
    restW.set(o, rq.clone());
    restL.set(o, o.quaternion.clone());
  });
  const restP = new Map();
  inner.traverse((o) => {
    if (!o.isBone) return;
    rel.multiplyMatrices(inv, o.matrixWorld).decompose(rp, rq, rs);
    restP.set(o, rp.clone());
  });
  /** Turn a bone by D, a rotation in the model's axes, on top of whatever its parent has done. */
  const rot = (b, axis, angle) => {
    const Pr = restW.get(b.parent) || Qn();
    const D = new THREE.Quaternion().setFromAxisAngle(axis, angle);
    b.quaternion.copy(Pr).invert().multiply(D).multiply(Pr).multiply(restL.get(b));
  };
  const rot2 = (b, a1, ang1, a2, ang2) => {
    const Pr = restW.get(b.parent) || Qn();
    const D = new THREE.Quaternion().setFromAxisAngle(a1, ang1).premultiply(new THREE.Quaternion().setFromAxisAngle(a2, ang2));
    b.quaternion.copy(Pr).invert().multiply(D).multiply(Pr).multiply(restL.get(b));
  };

  // the arms
  const mkArm = (side) => {
    const p = side === "L" ? "L_" : "R_";
    const sign = side === "L" ? +1 : -1;
    const H = bone(p + "Hand_0" + (side === "L" ? "55" : "81"));
    const fingerNames = side === "L"
      ? [["Index1_059", "Index2_060", "Index3_061"], ["Mid1_056", "Mid2_057", "Mid3_058"], ["Ring1_062", "Ring2_063", "Ring3_064"], ["Pinky1_065", "Pinky2_066", "Pinky3_067"], ["Thumb1_068", "Thumb2_069", "Thumb3_070"]]
      : [["Index1_091", "Index2_092", "Index3_093"], ["Mid1_082", "Mid2_083", "Mid3_084"], ["Ring1_085", "Ring2_086", "Ring3_087"], ["Pinky1_094", "Pinky2_095", "Pinky3_096"], ["Thumb1_088", "Thumb2_089", "Thumb3_090"]];
    const fingers = fingerNames.map((c) => c.map((n) => bone(p + n)));
    const S = bone(p + (side === "L" ? "Upperarm_050" : "Upperarm_074"));
    const E = bone(p + (side === "L" ? "Forearm_051" : "Forearm_077"));
    // the hand's own frame at rest: fingers toward the knuckles, the palm on the thumb's side (a left hand's thumb is at -x)
    const f0 = restP.get(fingers[1][0]).clone().sub(restP.get(H)).normalize();
    let t = restP.get(fingers[4][0]).clone().sub(restP.get(fingers[1][0]));
    t.addScaledVector(f0, -t.dot(f0)).normalize();
    const n0 = new THREE.Vector3().crossVectors(sign > 0 ? t.clone().negate() : t, f0);
    const arm = armFromBones(inner, { S, E, W: H, H, fingers: fingers.slice(0, 4), thumb: fingers[4] }, sign, n0, f0);
    arm.parentQ = () => {
      rel.multiplyMatrices(inner.matrixWorld.clone().invert(), S.parent.matrixWorld).decompose(rp, rq, rs);
      return rq.clone();
    };
    return arm;
  };
  const armL = mkArm("L"), armR = mkArm("R");

  // the rifle: the same model the player holds, a little smaller
  const rifle = createRifle(mats);
  rifle.scale.setScalar(SOLDIER.rifleScale);
  rifle.children.forEach((c) => (c.frustumCulled = false));
  root.add(rifle);
  const flash = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.34, 0.34), mats.flash);
  const star2 = star.clone();
  star2.rotation.z = Math.PI / 4;
  const cone = new THREE.Mesh(new THREE.ConeGeometry(0.05, 0.28, 8, 1, true).rotateX(-Math.PI / 2).translate(0, 0, -0.14), mats.flash);
  flash.add(star, star2, cone);
  flash.visible = false;
  for (const c of flash.children) c.frustumCulled = false;
  rifle.userData.muzzle.add(flash);

  const S = { phase: variant * 1.7, aim: 0, dead: false, fall: 0, flashT: 0, stride: 0, recoil: 0, hurt: 0, drop: 0, fallVel: 0, breath: variant };
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const rm = new THREE.Matrix4(), hm = new THREE.Matrix4(), hm2 = new THREE.Matrix4();
  const toInner = new THREE.Matrix4().copy(wrapper.matrix).invert();
  const spineRest = restP.get(B.sp2);
  const pivot = spineRest.clone().applyMatrix4(wrapper.matrix); // chest, in the root's frame
  const poleR = V(0.35, -1, 0.1), poleL = V(-0.4, -1, 0.1);
  const POSE_R = { ...POSE0, palm: () => V(0, 0, 0), roll: 0.5 };
  const POSE_L = { ...POSE0, palm: () => V(0, 0, 0), roll: 0.5 };
  const qD = new THREE.Quaternion(), qa = new THREE.Quaternion();
  const sh = V(0, 0, 0);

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
    update(dt, { speed = 0, aim = 0, pitch = 0 }) {
      S.flashT = Math.max(0, S.flashT - dt);
      flash.visible = S.flashT > 0;
      S.recoil = Math.max(0, S.recoil - dt * 8);
      S.hurt = Math.max(0, S.hurt - dt * 3);
      if (S.dead) {
        S.fall = Math.min(1, S.fall + dt / 0.9);
        const f = ease(S.fall);
        root.rotation.x = -f * (Math.PI / 2 - 0.06);
        root.position.y = f * 0.06;
        // the rifle falls from his hands
        S.drop = Math.min(1, S.drop + dt / 0.5);
        const e = S.drop * S.drop;
        rifle.position.y = S.dropY0 + (0.05 - S.dropY0) * e;
        rifle.rotation.x += dt * 3 * (1 - S.drop);
        return;
      }
      S.aim += (aim - S.aim) * (1 - Math.exp(-dt / 0.18));
      S.stride += (Math.min(1, speed / 3.0) - S.stride) * (1 - Math.exp(-dt / 0.15));
      S.phase += dt * (1.5 + speed * 1.05) * Math.PI * 2 * (speed > 0.05 ? 1 : 0.2) * 0.6;
      S.breath += dt;
      const A = S.stride, a = ease(S.aim);
      const swing = Math.sin(S.phase) * 0.62 * A;
      const kneeL = Math.max(0, -Math.sin(S.phase + 0.9)) * 1.0 * A + 0.05;
      const kneeR = Math.max(0, Math.sin(S.phase + 0.9)) * 1.0 * A + 0.05;
      // forward is a turn about +x of minus the angle in the model's frame; a knee bends the other way
      rot(B.thighL, AXX, -swing - 0.04);
      rot(B.thighR, AXX, swing - 0.04);
      rot(B.calfL, AXX, kneeL + 0.04);
      rot(B.calfR, AXX, kneeR + 0.04);
      rot(B.footL, AXX, -kneeL * 0.25 - swing * 0.2);
      rot(B.footR, AXX, -kneeR * 0.25 + swing * 0.2);
      // a bob in the hips, the body leaning into the aim
      B.hip.position.y = (restHipY - (Math.abs(Math.cos(S.phase)) * 0.03 * A + a * 0.02) / SOLDIER.scale / hipUnit);
      const lean = 0.10 * a + 0.05 * (1 - a) * (A > 0.1 ? 1 : 0);
      const tip = -pitch * 0.5 * a + S.hurt * 0.25;
      const yawTw = Math.sin(S.phase) * 0.07 * A + a * 0.12;
      rot(B.waist, AXX, (lean + tip) * 0.34);
      rot2(B.sp1, AXX, (lean + tip) * 0.33, AXY, yawTw * 0.5);
      rot2(B.sp2, AXX, (lean + tip) * 0.33 + Math.sin(S.breath * 1.7) * 0.01, AXY, yawTw * 0.5);
      rot(B.head, AXX, -(lean + tip) * 0.7 + pitch * 0.3 * a);

      wrapper.updateMatrixWorld(true);
      // the chest as it is now, in the root's frame
      rel.multiplyMatrices(inner.matrixWorld.clone().invert(), B.sp2.matrixWorld).decompose(rp, rq, rs);
      qD.copy(rq).multiply(restW.get(B.sp2).clone().invert()); // chest rotation in the model's axes
      const chestQ = RYQ.clone().multiply(qD).multiply(RYQ.clone().invert()); // ...in the root's
      const chestP = rp.clone().applyMatrix4(wrapper.matrix);

      // the rifle: low ready across the front, then up to the shoulder, riding the chest
      const lo = { p: V(0.10, -0.06, -0.20), pitch: -0.95, yaw: 0.28 };
      const hi = { p: V(0.06, 0.205, -0.20), pitch: pitch * 0.6, yaw: 0.0 };
      const pos = V(0, 0, 0).lerpVectors(lo.p, hi.p, a);
      pos.z += 0.03 * S.recoil;
      pos.y += Math.sin(S.phase * 2) * 0.006 * A;
      pos.applyQuaternion(chestQ).add(chestP);
      eul.set(lo.pitch + (hi.pitch - lo.pitch) * a + 0.05 * S.recoil, lo.yaw * (1 - a), 0);
      rifle.position.copy(pos);
      rifle.quaternion.copy(chestQ).multiply(qa.setFromEuler(eul));
      rifle.updateMatrix();
      rm.copy(rifle.matrix);

      // hands on the grips
      toInner.copy(wrapper.matrix).invert();
      hm.multiplyMatrices(rm, HAND_R);
      hm2.multiplyMatrices(rm, HAND_L_S);
      const shoulder = (arm) => {
        rel.multiplyMatrices(inner.matrixWorld.clone().invert(), arm.S.matrixWorld).decompose(rp, rq, rs);
        return sh.copy(rp).applyMatrix4(wrapper.matrix).clone();
      };
      solveArm(armR, toInner, shoulder(armR), hm, poleR, POSE_R, false);
      wrapper.updateMatrixWorld(true);
      solveArm(armL, toInner, shoulder(armL), hm2, poleL, POSE_L, false);
    },
    fire() {
      S.flashT = 0.05;
      S.recoil = 1;
      const s = 0.8 + Math.random() * 0.6;
      flash.scale.set(s, s, 0.8 + Math.random() * 0.8);
      flash.rotation.z = Math.random() * 6.28;
    },
    flinch() {
      S.hurt = 1;
    },
    die() {
      if (S.dead) return;
      S.dead = true;
      S.fall = 0;
      S.drop = 0;
      S.dropY0 = rifle.position.y;
      flash.visible = false;
      // the arms drop to his sides
      for (const arm of [armL, armR]) {
        arm.S.quaternion.copy(restL.get(arm.S));
        arm.E.quaternion.copy(restL.get(arm.E));
        arm.H.quaternion.copy(restL.get(arm.H));
      }
      // (the rifle keeps the world transform it had)
    },
    reset() {
      S.dead = false;
      S.fall = 0;
      S.drop = 0;
      root.rotation.set(0, root.rotation.y, 0);
      root.position.y = 0;
    },
  };
  const restHipY = B.hip.position.y;
  // the hip bone's own units: how many of its local units are a metre (the file keeps its skeleton in centimetres)
  const hipUnit = (() => {
    const p0 = B.hip.getWorldPosition(new THREE.Vector3());
    B.hip.position.y += 1;
    wrapper.updateMatrixWorld(true);
    const p1 = B.hip.getWorldPosition(new THREE.Vector3());
    B.hip.position.y -= 1;
    wrapper.updateMatrixWorld(true);
    return p1.distanceTo(p0) / SOLDIER.scale; // metres per local unit, in the model
  })();
  return api;
}
