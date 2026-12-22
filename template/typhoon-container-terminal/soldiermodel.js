// The soldier: "Soldier Full Tactical Gear" by DanlyVostok
// (https://sketchfab.com/1799danly), CC BY 4.0. assets/soldier.glb is a fully
// rigged (114-bone) soldier in olive fatigues, plate carrier, helmet with
// headset, goggles and gloves, in metres, facing +z. The pose is made in code
// every frame. One skeleton, three uses:
//   createModelSoldier   an enemy: stride, lean into the aim, arms solved to
//                        his rifle's grips; dead, a ragdoll (ragdoll.js) and
//                        his rifle dropped as a body of its own (or, with no
//                        physics, a fall that follows the shot)
//   createPlayerBody     the player's own body, seen when looking down: the
//                        same soldier without head or arms, legs on the stride
//   createFirstPersonArms the player's arms: the jacket's sleeves and the
//                        gloves of the same model (cut from it once), solved
//                        to the rifle the camera carries
import * as THREE from "three";
import { clone as cloneSkinned } from "three/addons/utils/SkeletonUtils.js";
import { createRifle, gltfLoader } from "./rifle.js";
import { armFromBones, solveArm, POSE0 } from "./armsrig.js";
import { measureHand } from "./grasp.js";
import { createRagdoll } from "./ragdoll.js";
import { createHitZones } from "./hitzones.js";
import { createArmor } from "./armor.js";
import { GROUP, groups } from "./physics.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const Qn = () => new THREE.Quaternion();
const ease = (t) => t * t * (3 - 2 * t);
const clamp01 = (x) => Math.max(0, Math.min(1, x));
const AXX = V(1, 0, 0), AXY = V(0, 1, 0), AXZ = V(0, 0, 1);

export const SOLDIER = { url: "./assets/soldier.glb", scale: 1.03, rifleScale: 0.94 };
let PROTO = null;
let ARM_GEO = null; // the jacket cut down to its sleeves (createFirstPersonArms)

export async function loadSoldierModel(url = SOLDIER.url) {
  const [gltf] = await Promise.all([gltfLoader.loadAsync(url), loadHandModels()]);
  PROTO = gltf.scene;
  PROTO.updateMatrixWorld(true);
  return true;
}
// The player's own hands: an anatomical hand with every joint of a real one
// (wrist, metacarpals, three phalanges a finger, the thumb's three), from the
// WebXR Input Profiles (assets/hands, MIT). The soldier's gloves are a few
// blocks for the fingers, fine at a soldier's distance and not in front of the
// eyes: in first person his gloves give way to these, gloved in code.
let HANDS = null;
export async function loadHandModels(base = "./assets/hands/") {
  if (HANDS) return;
  const [l, r] = await Promise.all(["left", "right"].map((s) => gltfLoader.loadAsync(base + s + ".glb")));
  HANDS = { L: l.scene, R: r.scene };
}
export const soldierModel = () => !!PROTO;

const matName = (o) => o.material?.name ?? "";
const HEAD_MATS = ["Mark_HeadMasked", "Mark_Helmet1", "Mark_SunGlusses_Glus", "Mark_Eye"];

// ---------------------------------------------------------------- hands on the rifle
/** A hand frame: fingers (metacarpals) along y, palm normal along z, at the hand bone. */
export function handFrame(fingers, palm, at) {
  const Y = fingers.clone().normalize();
  const Z = palm.clone().addScaledVector(Y, -palm.dot(Y)).normalize();
  const X = new THREE.Vector3().crossVectors(Y, Z);
  return new THREE.Matrix4().makeBasis(X, Y, Z).setPosition(at);
}
// In the rifle's space (rifle.js). The right hand round the pistol grip: the
// palm against its right side, the knuckles along it, the metacarpals forward
// and a little down, the trigger finger laid along the frame. The left hand
// under the handguard: palm up, fingers round its right side, thumb along the
// left pointing to the muzzle.
export const GRIP = {
  R: handFrame(V(0.0, -0.4, -0.92), V(-1, 0.05, 0.1), V(0.03, -0.06, 0.112)),
  L: handFrame(V(0.86, 0.12, -0.5), V(0.12, 1, 0.1), V(-0.06, -0.068, -0.27)),
  // (the enemies hold closer in: their arms are their own length, not a camera's)
  Lnear: handFrame(V(0.86, 0.12, -0.5), V(0.12, 1, 0.1), V(-0.06, -0.068, -0.17)),
};
// How the gloves close (radians per joint: knuckle, middle, tip), and the thumb's.
export const CURL = {
  R: { fingers: [[0.1, 0.25, 0.2], [1.15, 1.45, 0.9], [1.2, 1.5, 0.9], [1.25, 1.45, 0.85]], thumb: [0.35, 0.5, 0.3], roll: 0.55 },
  Rfire: { fingers: [[0.35, 0.75, 0.45], [1.15, 1.45, 0.9], [1.2, 1.5, 0.9], [1.25, 1.45, 0.85]], thumb: [0.35, 0.5, 0.3], roll: 0.55 },
  L: { fingers: [[0.75, 1.0, 0.6], [0.85, 1.1, 0.65], [0.9, 1.15, 0.7], [0.95, 1.1, 0.65]], thumb: [0.05, 0.15, 0.1], roll: 0.55 },
  // round a magazine
  Lmag: { fingers: [[0.9, 1.0, 0.6], [1.0, 1.1, 0.7], [1.05, 1.15, 0.7], [1.1, 1.1, 0.7]], thumb: [0.4, 0.4, 0.3], roll: 0.55 },
  open: { fingers: [[0.2, 0.25, 0.15], [0.25, 0.3, 0.2], [0.3, 0.35, 0.2], [0.35, 0.35, 0.2]], thumb: [0.1, 0.1, 0.1], roll: 0.55 },
};
export const pose = (c) => ({ ...POSE0, palm: () => V(0, 0, 0), roll: c.roll, fingers: c.fingers, thumb: c.thumb });

// ---------------------------------------------------------------- the skeleton
// A skeleton's names: the bones the code poses, by their role. CC: this
// soldier (CC_Base_ bones); VALVE: a ValveBiped skeleton (assets/character.glb,
// character.js). Both models stand y up and face +z, so the same turns pose both.
export const CC = {
  find: (inner) => (n) => inner.getObjectByName("CC_Base_" + n),
  B: {
    hip: "Hip_01", waist: "Waist_033", sp1: "Spine01_034", sp2: "Spine02_035", head: "Head_038",
    thighL: "L_Thigh_03", calfL: "L_Calf_04", footL: "L_Foot_05",
    thighR: "R_Thigh_018", calfR: "R_Calf_021", footR: "R_Foot_022",
    clavL: "L_Clavicle_049", clavR: "R_Clavicle_073",
    upL: "L_Upperarm_050", upR: "R_Upperarm_074",
  },
  arm: {
    L: { S: "L_Upperarm_050", E: "L_Forearm_051", H: "L_Hand_055",
      fingers: [["Index1_059", "Index2_060", "Index3_061"], ["Mid1_056", "Mid2_057", "Mid3_058"], ["Ring1_062", "Ring2_063", "Ring3_064"], ["Pinky1_065", "Pinky2_066", "Pinky3_067"], ["Thumb1_068", "Thumb2_069", "Thumb3_070"]].map((c) => c.map((n) => "L_" + n)) },
    R: { S: "R_Upperarm_074", E: "R_Forearm_077", H: "R_Hand_081",
      fingers: [["Index1_091", "Index2_092", "Index3_093"], ["Mid1_082", "Mid2_083", "Mid3_084"], ["Ring1_085", "Ring2_086", "Ring3_087"], ["Pinky1_094", "Pinky2_095", "Pinky3_096"], ["Thumb1_088", "Thumb2_089", "Thumb3_090"]].map((c) => c.map((n) => "R_" + n)) },
  },
};
// (three.js drops the dots from node names: ValveBiped.Bip01_Pelvis is ValveBipedBip01_Pelvis)
const squash = (n) => n.replace(/[^A-Za-z0-9]/g, "").toLowerCase();
const vbFingers = (side, a) => a.map((k) => [0, 1, 2].map((j) => `${side}_Finger${k}${j || ""}_0${(side === "L" ? FL : FR)[k] + j}`));
const FL = { 1: 46, 2: 43, 3: 40, 4: 37, 0: 49 }, FR = { 1: 22, 2: 19, 3: 16, 4: 13, 0: 25 };
export const VALVE = {
  find: (inner) => {
    const map = new Map();
    inner.traverse((o) => o.isBone && map.set(squash(o.name), o));
    return (n) => map.get(squash("ValveBiped.Bip01_" + n));
  },
  B: {
    hip: "Pelvis_00", waist: "Spine_01", sp1: "Spine1_02", sp1b: "Spine2_03", sp2: "Spine4_04", neck: "Neck1_05", head: "Head1_06",
    thighL: "L_Thigh_075", calfL: "L_Calf_076", footL: "L_Foot_077",
    thighR: "R_Thigh_071", calfR: "R_Calf_072", footR: "R_Foot_073",
    clavL: "L_Clavicle_032", clavR: "R_Clavicle_08",
    upL: "L_UpperArm_033", upR: "R_UpperArm_09",
    wristL: "L_Wrist_053", wristR: "R_Wrist_029", ulnaL: "L_Ulna_052", ulnaR: "R_Ulna_028",
  },
  arm: {
    L: { S: "L_UpperArm_033", E: "L_Forearm_034", H: "L_Hand_035", fingers: vbFingers("L", [1, 2, 3, 4, 0]) },
    R: { S: "R_UpperArm_09", E: "R_Forearm_010", H: "R_Hand_011", fingers: vbFingers("R", [1, 2, 3, 4, 0]) },
  },
};

export function rig(inner, wrapper, P = CC) {
  const bone = P.find(inner);
  const B = {};
  for (const [k, n] of Object.entries(P.B)) B[k] = bone(n) ?? null;
  const inv = inner.matrixWorld.clone().invert();
  const rel = new THREE.Matrix4(), rp = new THREE.Vector3(), rq = new THREE.Quaternion(), rs = new THREE.Vector3();
  const restW = new Map(), restL = new Map(), restP = new Map(), restPos = new Map();
  inner.traverse((o) => {
    if (!o.isBone) return;
    rel.multiplyMatrices(inv, o.matrixWorld).decompose(rp, rq, rs);
    restW.set(o, rq.clone());
    restP.set(o, rp.clone());
    restL.set(o, o.quaternion.clone());
    restPos.set(o, o.position.clone());
  });
  const qa = Qn(), qb = Qn();
  /** Turn a bone by an angle about an axis of the model, over its rest pose. */
  const rot = (b, axis, angle, axis2, angle2) => {
    const Pr = restW.get(b.parent) || qb.identity();
    qa.setFromAxisAngle(axis, angle);
    if (axis2) qa.premultiply(new THREE.Quaternion().setFromAxisAngle(axis2, angle2));
    b.quaternion.copy(Pr).invert().multiply(qa).multiply(Pr).multiply(restL.get(b));
  };
  const mkArm = (side) => {
    const sign = side === "L" ? +1 : -1;
    const A = P.arm[side];
    const H = bone(A.H);
    const fingers = A.fingers.map((c) => c.map((n) => bone(n)));
    const S = bone(A.S);
    const E = bone(A.E);
    // the hand's own frame at rest: fingers toward the knuckles, the palm's normal from the thumb's side
    const f0 = restP.get(fingers[1][0]).clone().sub(restP.get(H)).normalize();
    const t = restP.get(fingers[4][0]).clone().sub(restP.get(fingers[1][0]));
    t.addScaledVector(f0, -t.dot(f0)).normalize();
    const n0 = new THREE.Vector3().crossVectors(sign > 0 ? t.clone().negate() : t, f0);
    const arm = armFromBones(inner, { S, E, W: H, H, fingers: fingers.slice(0, 4), thumb: fingers[4] }, sign, n0, f0);
    const m = new THREE.Matrix4(), pp = V(0, 0, 0), pq = Qn(), ps = V(1, 1, 1), iv = new THREE.Matrix4();
    arm.parentQ = () => {
      iv.copy(inner.matrixWorld).invert();
      m.multiplyMatrices(iv, S.parent.matrixWorld).decompose(pp, pq, ps);
      return pq;
    };
    return arm;
  };
  // the hips' "up" in their parent's own space, one model unit long: hipDrop
  // lowers them by metres, whatever the skeleton's units and axes
  const hipUp = (() => {
    const pm = new THREE.Matrix4().multiplyMatrices(inv, B.hip.parent.matrixWorld);
    const r = new THREE.Matrix3().setFromMatrix4(pm).invert();
    return V(0, 1, 0).applyMatrix3(r);
  })();
  const hipRest = restPos.get(B.hip).clone();
  const unit = wrapper.scale.x; // metres per model unit
  const hipDrop = (m, side = 0, fwd = 0) => {
    B.hip.position.copy(hipRest).addScaledVector(hipUp, -m / unit);
    if (side || fwd) {
      const pm = new THREE.Matrix4().multiplyMatrices(inv, B.hip.parent.matrixWorld);
      const r = new THREE.Matrix3().setFromMatrix4(pm).invert();
      B.hip.position.add(V(side / unit, 0, fwd / unit).applyMatrix3(r));
    }
  };
  /** A bone's place in the wrapper's parent's space, as posed now. */
  const where = (b, out = V(0, 0, 0)) => {
    rel.multiplyMatrices(inner.matrixWorld.clone().invert(), b.matrixWorld).decompose(rp, rq, rs);
    return out.copy(rp).applyMatrix4(wrapper.matrix);
  };
  return { bone, B, restW, restL, restP, restPos, rot, mkArm, where, hipDrop };
}

/** A stride: thighs swing, knees bend, feet roll; the hips bob. phase in radians, A 0..1. */
export function stride(R, phase, A, crouch = 0, kneel = 0, side = 1, limpL = 0, limpR = 0) {
  const { B, rot } = R;
  const swing = Math.sin(phase) * 0.55 * A;
  // limpL/R 0..1: a hurt leg kept stiff (it barely bends) and swung short
  // kneel 0..1: down on one knee (side +1 the left, -1 the right): that thigh
  // upright and its shin along the ground, the other foot planted ahead
  const g = kneel, down = side > 0, up = !down;
  const kneeL = Math.max(0, -Math.sin(phase + 0.9)) * 0.95 * A + 0.06 + crouch * 1.1 + g * 1.45;
  const kneeR = Math.max(0, Math.sin(phase + 0.9)) * 0.95 * A + 0.06 + crouch * 1.1 + g * 1.45;
  rot(B.thighL, AXX, -swing * (1 - 0.45 * limpL) - 0.05 - crouch * 0.75 + g * (down ? 0.1 : -1.35));
  rot(B.thighR, AXX, swing * (1 - 0.45 * limpR) - 0.05 - crouch * 0.75 + g * (up ? 0.1 : -1.35));
  rot(B.calfL, AXX, kneeL * (1 - 0.6 * limpL) + 0.25 * limpL * (1 - A));
  rot(B.calfR, AXX, kneeR * (1 - 0.6 * limpR) + 0.25 * limpR * (1 - A));
  rot(B.footL, AXX, -kneeL * 0.25 - swing * 0.25 + crouch * 0.3 + g * (down ? 0.9 : 0.35));
  rot(B.footR, AXX, -kneeR * 0.25 + swing * 0.25 + crouch * 0.3 + g * (up ? 0.9 : 0.35));
  return swing;
}

// assets/soldier.glb carries a far version of him beside the full one: per
// material one joined, simplified mesh (LOD_<material>, about a tenth of the
// triangles, 8 draws instead of 23) on the same skin, so the same bones move it.
const isLod = (o) => o.name.startsWith("LOD_");
function cloneFor(mats, { lod = false } = {}) {
  const inner = cloneSkinned(PROTO);
  const near = [], far = [], drop = [];
  inner.traverse((o) => {
    if (!o.isSkinnedMesh && !o.isMesh) return;
    if (isLod(o)) {
      if (!lod) return void drop.push(o);
      far.push(o);
      o.visible = false;
    } else near.push(o);
    o.frustumCulled = false;
    o.material = mats.adopt(o.material);
  });
  for (const o of drop) o.removeFromParent();
  inner.userData.detail = { near, far };
  return inner;
}

// The physics world the dead fall in (physics.js): set by the game.
let PHYS = null;
export function useRagdolls(physics) {
  PHYS = physics;
}

/** How far the hips come down (m) with the legs folded by `crouch` (stride's): thigh 0.45 m, shin 0.43 m. */
const legDrop = (c) => 0.45 * (1 - Math.cos(0.75 * c)) + 0.43 * (1 - Math.cos(0.35 * c));
/** ... and down on one knee by g (stride's kneel): between the knee on the ground and the other foot. */
const kneelDrop = (g) => 0.88 - 0.5 * (0.45 * Math.cos(0.1 * g) + 0.43 * Math.cos(1.55 * g) + 0.45 * Math.cos(1.35 * g) + 0.43 * Math.cos(0.1 * g));

// ---------------------------------------------------------------- an enemy
export function createModelSoldier(mats, variant = 0) {
  const root = new THREE.Group();
  root.name = "soldier";
  const tilt = new THREE.Group(); // the fall turns about the feet
  root.add(tilt);
  const wrapper = new THREE.Group();
  wrapper.rotation.y = Math.PI; // the model faces +z; the game's soldiers face -z
  wrapper.scale.setScalar(SOLDIER.scale);
  tilt.add(wrapper);
  const inner = cloneFor(mats, { lod: true });
  wrapper.add(inner);
  wrapper.updateMatrixWorld(true);
  const R = rig(inner, wrapper);
  let farNow = false;
  const { B, rot, restL, restPos } = R;
  const armL = R.mkArm("L"), armR = R.mkArm("R");
  const hipUnit = (() => {
    const p0 = B.hip.getWorldPosition(V(0, 0, 0));
    B.hip.position.y += 1;
    wrapper.updateMatrixWorld(true);
    const p1 = B.hip.getWorldPosition(V(0, 0, 0));
    B.hip.position.y -= 1;
    wrapper.updateMatrixWorld(true);
    return p1.distanceTo(p0) / SOLDIER.scale;
  })();
  const restHip = restPos.get(B.hip).clone();
  // where he can be hit (hitzones.js), on his bones as drawn
  const zones = createHitZones(R, armL, armR, inner);
  // his helmet and plates (armor.js)
  const armor = createArmor({ inner, head: B.head, root, physics: () => PHYS });
  /** Near or far model shown, and the helmet only while he wears it. */
  function showDetail() {
    const { near, far: lo } = inner.userData.detail;
    const far = farNow && lo.length > 0;
    for (const o of near) o.visible = !far;
    for (const o of lo) o.visible = far;
    if (!armor.helmet) for (const m of armor.meshes) m.visible = false;
  }

  // his rifle: the same model, without the riflescope or the suppressor (his shots are loud and bright)
  const rifle = createRifle(mats, { scope: false, suppressor: false });
  rifle.scale.setScalar(SOLDIER.rifleScale);
  root.add(rifle);
  // its size, for the body it becomes when he drops it (in its own frame, scaled)
  rifle.updateWorldMatrix(true, true);
  const rifleBox = new THREE.Box3().setFromObject(rifle);
  const flash = muzzleFlash(mats, 1.6);
  rifle.userData.muzzle.add(flash);

  const S = { phase: variant * 1.7, aim: 0, dead: false, fall: 0, flashT: 0, stride: 0, recoil: 0, hurt: 0, hurtDir: 0, breath: variant * 3.1, death: null, downK: 0, scoot: 0 };
  // A hit's reaction: springs the round kicks, each back to rest (or held a
  // moment at a target: down on his knees, the rifle down). Angles in radians.
  //   pitch  the trunk forward (+) or back      twist  the trunk round (+ his left back)
  //   roll   the trunk over to his left (+)     nod / turn  the head
  //   knee   how far his legs fold (0..1)       dip  the rifle down (0..1)
  //   kneeL/kneeR  one knee further than the other
  // Wounds that stay (set by the game, wounds()): legL/R, armL/R 0..1; low 0..1 bent
  // double, keeping low; unarmed: the rifle dropped (his right arm, the one on the grip, is useless)
  // down: on the ground, wounded (sat back on the left hand, the rifle in the right)
  const W = { legL: 0, legR: 0, armL: 0, armR: 0, low: 0, unarmed: false, down: false };
  const spring = (K, C) => ({ x: 0, v: 0, to: 0, hold: 0, K, C });
  const SP = {
    pitch: spring(95, 13), twist: spring(80, 11), roll: spring(90, 13), nod: spring(120, 12), turn: spring(100, 12),
    knee: spring(45, 11), kneeL: spring(45, 11), kneeR: spring(45, 11), dip: spring(40, 10),
  };
  function springs(dt) {
    for (const k in SP) {
      const p = SP[k];
      p.hold = Math.max(0, p.hold - dt);
      const to = p.hold > 0 ? p.to : 0;
      // (in two half steps: the stiff ones stay steady at a low frame rate)
      for (let i = 0; i < 2; i++) {
        p.v += (p.K * (to - p.x) - p.C * p.v) * dt * 0.5;
        p.x += p.v * dt * 0.5;
      }
    }
  }
  const kick = (k, v, to = 0, hold = 0) => {
    SP[k].v += v;
    if (hold > 0) (SP[k].to = Math.max(SP[k].hold > 0 ? SP[k].to : 0, to)), (SP[k].hold = Math.max(SP[k].hold, hold));
  };
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const rm = new THREE.Matrix4(), hm = new THREE.Matrix4(), hm2 = new THREE.Matrix4();
  const toInner = new THREE.Matrix4().copy(wrapper.matrix).invert();
  const poleR = V(0.4, -1, 0.15), poleL = V(-0.5, -1, 0.1);
  const PR = pose(CURL.R), PL = pose(CURL.L);
  const qD = Qn(), qa = Qn(), RYQ = Qn().setFromAxisAngle(AXY, Math.PI), RYQi = RYQ.clone().invert();
  const rel = new THREE.Matrix4(), rp = V(0, 0, 0), rq = Qn(), rs = V(1, 1, 1);
  const sh = V(0, 0, 0), tmp = V(0, 0, 0);
  // the dropped rifle's flight, in the root's frame
  const gun = { v: V(0, 0, 0), w: V(0, 0, 0), rest: Qn(), settled: false };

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
    /** Drawn far off (or small on the screen): the light version of him. */
    detail(far) {
      if (far === farNow) return;
      farNow = far;
      showDetail();
    },
    /** His helmet and plates (armor.js). */
    armor,
    get far() {
      return farNow;
    },
    /** speed in m/s on the ground, aim 0..1, pitch the torso's lean up/down in radians */
    update(dt, { speed = 0, aim = 0, pitch = 0 }) {
      S.flashT = Math.max(0, S.flashT - dt);
      flash.update(S.flashT);
      S.recoil = Math.max(0, S.recoil - dt * 8);
      S.hurt = Math.max(0, S.hurt - dt * 3);
      if (S.dead) {
        if (S.rag) ragdollFrame();
        else dying(dt);
        return;
      }
      // down: he goes in about half a second, and stays
      S.downK = W.down ? Math.min(1, S.downK + dt * 2.2) : Math.max(0, S.downK - dt * 1.5);
      const D = ease(S.downK);
      S.scoot += dt * Math.min(1, (W.down ? speed : 0) / 0.3) * 7;
      if (D > 0) (aim = Math.max(aim, D)), (speed *= 1 - D);
      S.aim += (aim - S.aim) * (1 - Math.exp(-dt / 0.18));
      S.stride += (Math.min(1, speed / 3.0) - S.stride) * (1 - Math.exp(-dt / 0.15));
      // a hurt leg is off the ground as soon as it can be: its stance is hurried
      const stanceL = Math.max(0, Math.sin(S.phase + 0.9)), stanceR = Math.max(0, -Math.sin(S.phase + 0.9));
      const hobble = W.legL * stanceL + W.legR * stanceR;
      S.phase += dt * (1.5 + speed * 1.05) * Math.PI * 2 * (speed > 0.05 ? 1 : 0.2) * 0.6 * (1 + 0.9 * hobble);
      S.breath += dt;
      springs(dt);
      const A = S.stride, a = ease(S.aim);
      // a fighting stance: knees soft when shouldered; a hit folds them further
      const fold = Math.max(0, SP.knee.x), bendL = Math.max(0, SP.kneeL.x), bendR = Math.max(0, SP.kneeR.x);
      const kneel = Math.min(1, Math.max(bendL, bendR));
      const crouch = a * 0.12 + fold * 0.62 * (1 - kneel) + W.low * 0.45;
      const still = 1 - Math.min(1, fold * 1.5 + kneel * 2);
      stride(R, S.phase, A * still, crouch, kneel, bendL >= bendR ? 1 : -1, W.legL, W.legR);
      const drop = Math.abs(Math.cos(S.phase)) * 0.03 * A * still + a * 0.03 + a * 0.0144 + legDrop(crouch) - legDrop(a * 0.12) + kneelDrop(kneel)
        + 0.07 * hobble * A; // (he sinks onto the hurt leg)
      B.hip.position.y = restHip.y - (drop * (1 - D) + 0.76 * D) / SOLDIER.scale / hipUnit;
      if (D > 0) {
        // sat on the ground, legs out ahead (the left knee up), shoving himself back with them
        const sL = Math.max(0, Math.sin(S.scoot)), sR = Math.max(0, -Math.sin(S.scoot));
        rot(B.thighL, AXX, -1.2 * D - 0.25 * sL * D, AXZ, 0.14 * D);
        rot(B.thighR, AXX, -1.62 * D - 0.2 * sR * D, AXZ, -0.12 * D);
        rot(B.calfL, AXX, (1.25 + 0.4 * sL) * D);
        rot(B.calfR, AXX, (0.1 + 0.5 * sR) * D);
        rot(B.footL, AXX, -0.35 * D);
        rot(B.footR, AXX, 0.25 * D);
      }
      const lean = 0.12 * a + 0.06 * (1 - a) * (A > 0.1 ? 1 : 0);
      const tip = (-pitch * 0.5 * a + S.hurt * 0.3 + fold * 0.25 + kneel * 0.15 + W.low * 0.4 + (W.unarmed ? 0.15 : 0)) * (1 - D) + SP.pitch.x - 0.8 * D;
      const twist = Math.sin(S.phase) * 0.07 * A + a * 0.12 + S.hurt * S.hurtDir * 0.3 + SP.twist.x - 0.15 * D;
      // (+ over to his left: the trunk leans over a hurt leg while it bears him)
      const roll = SP.roll.x + 0.3 * (W.legL * stanceL - W.legR * stanceR) * A + 0.18 * D; // (down: over onto the propping hand)
      rot(B.waist, AXX, (lean + tip) * 0.34, AXZ, -roll * 0.4);
      rot(B.sp1, AXX, (lean + tip) * 0.33, AXY, twist * 0.5);
      rot(B.sp2, AXX, (lean + tip) * 0.33 + Math.sin(S.breath * 1.7) * 0.012, AXY, twist * 0.5);
      // (the head keeps the eyes level through the trunk's lean, then takes its own snap)
      rot(B.head, AXX, -(lean + tip) * 0.7 + pitch * 0.3 * a + SP.nod.x, AXY, SP.turn.x - roll * 0.3);

      wrapper.updateMatrixWorld(true);
      // the chest as it is now, in the root's frame
      rel.multiplyMatrices(inner.matrixWorld.clone().invert(), B.sp2.matrixWorld).decompose(rp, rq, rs);
      qD.copy(rq).multiply(R.restW.get(B.sp2).clone().invert());
      const chestQ = RYQ.clone().multiply(qD).multiply(RYQi);
      const chestP = rp.clone().applyMatrix4(wrapper.matrix);

      const toShoulder = (arm) => R.where(arm.S, sh).clone();
      toInner.copy(wrapper.matrix).invert();
      if (W.unarmed) {
        // no rifle: the right arm hangs, the left hand holds the wound
        hang(armR, -1, toShoulder(armR));
        wrapper.updateMatrixWorld(true);
        const sR = toShoulder(armR), eR = R.where(armR.E, V(0, 0, 0));
        const at = sR.lerp(eR, 0.5).add(V(-0.02, 0, -0.07));
        hm2.copy(handFrame(V(1, -0.25, 0.2), V(0.1, 0, 1), at));
        solveArm(armL, toInner, toShoulder(armL), hm2, V(-0.3, -1, -0.5), PL, false);
        return;
      }

      // the rifle: low ready across the front, then up into the shoulder, riding the chest
      const lo = { p: V(0.1, -0.06, -0.2), pitch: -0.95, yaw: 0.28 };
      const hi = { p: V(0.06, 0.2, -0.2), pitch: pitch * 0.6, yaw: 0.0 };
      const pos = V(0, 0, 0).lerpVectors(lo.p, hi.p, a);
      pos.z += 0.035 * S.recoil;
      // hit in the arm (or knocked down): the muzzle drops
      const dip = Math.max(0, SP.dip.x);
      pos.y -= dip * 0.14;
      pos.z += dip * 0.04;
      pos.y += Math.sin(S.phase * 2) * 0.006 * A;
      // held by the right hand alone (the left arm hurt), lower; a hurt right arm shakes
      const oneHand = W.armL >= 0.5 || D > 0.5;
      if (oneHand) (pos.y -= 0.06), (pos.x += 0.03);
      const shake = W.armR * 0.006 + (oneHand ? 0.004 : 0);
      if (shake) (pos.x += Math.sin(S.breath * 23) * shake), (pos.y += Math.sin(S.breath * 31 + 1) * shake);
      pos.applyQuaternion(chestQ).add(chestP);
      // (down, his trunk leans back: the muzzle comes level again, and round to where he looks)
      eul.set(lo.pitch + (hi.pitch - lo.pitch) * a + 0.06 * S.recoil - dip * 0.7 - 0.8 * D, lo.yaw * (1 - a) + dip * 0.25 - 0.22 * D, 0);
      rifle.position.copy(pos);
      rifle.quaternion.copy(chestQ).multiply(qa.setFromEuler(eul));
      rifle.updateMatrix();
      rm.copy(rifle.matrix);

      // hands on the grips
      toInner.copy(wrapper.matrix).invert();
      hm.multiplyMatrices(rm, GRIP.R);
      hm2.multiplyMatrices(rm, GRIP.Lnear);
      solveArm(armR, toInner, toShoulder(armR), hm, poleR, PR, false);
      wrapper.updateMatrixWorld(true);
      if (D > 0.5) {
        // the left hand flat on the ground behind him, the arm propping him up
        const s0 = toShoulder(armL);
        hm2.copy(handFrame(V(-0.35, 0, 1), V(0, -1, 0), V(s0.x - 0.16, 0.035, s0.z + 0.18)));
        solveArm(armL, toInner, s0, hm2, V(s0.x - 0.6, s0.y + 0.1, s0.z + 0.5), PL, false);
      } else if (oneHand) hang(armL, 1, toShoulder(armL));
      else solveArm(armL, toInner, toShoulder(armL), hm2, poleL, PL, false);
    },
    /**
     * Wounds that stay: { legL, legR, armL, armR } 0..1 (a leg limps, the left
     * arm hangs from 0.5, the right one shakes), low 0..1 (keeping low),
     * unarmed (the rifle dropped: give vel, his velocity, the first time).
     */
    wounds(w, vel = null) {
      Object.assign(W, w);
      W.low = Math.min(1, Math.max(0, W.low));
      if (W.unarmed && !gunBody && PHYS && !S.dead) dropRifle(vel, null, true);
    },
    fire() {
      S.flashT = 0.05;
      S.recoil = 1;
      flash.shot();
    },
    /** Hit: the torso jerks away from the side it was hit on (-1 left .. 1 right). */
    flinch(side = 0) {
      S.hurt = 1;
      S.hurtDir = side;
    },
    /** His hit zones (hitzones.js). */
    zones,
    /**
     * A round that did not kill him: how he takes it. zone (hitzones.js);
     * side +1 his left, -1 his right (0 the middle); dir the round's way in
     * the root's frame (x, z; he faces -z); k how hard it hits (1 a rifle
     * round, 0.7 a pistol's, 2 and up a heavy rifle's or a load of buckshot).
     * Returns how long it puts him off his aim (s).
     */
    react(zone, side, dir, k = 1) {
      if (S.dead) return 0;
      k = Math.min(3, Math.max(0.2, k));
      // the round's way in his own frame: back (+) is along the root's +z, across (+) toward his left (root -x)
      const back = Math.max(-0.3, dir.z), across = -dir.x;
      const r = () => 0.8 + Math.random() * 0.4;
      switch (zone) {
        case "head":
          // the head thrown back and round, the trunk after it
          kick("nod", -back * 13 * k * r());
          kick("turn", (side || across) * 5 * k * r());
          kick("pitch", -back * 3 * k);
          kick("knee", 1.5 * k, 0.35, 0.5);
          kick("dip", 3, 0.8, 0.7);
          return 0.9;
        case "neck":
          kick("nod", 4 * k * r());
          kick("pitch", 2.5 * k);
          kick("knee", 2 * k, 0.3, 0.6);
          kick("dip", 3, 0.7, 0.8);
          return 1;
        case "chest":
          // knocked back, turned by the side it came in on
          kick("pitch", -back * 5.2 * k * r());
          kick("twist", (side * back + across * 0.4) * 5 * k * r());
          kick("roll", across * 1.4 * k);
          if (k > 1.6) kick("knee", 2 * k, 0.55, 0.8), kick("dip", 3, 0.6, 0.6);
          return 0.35 + 0.15 * k;
        case "belly":
        case "pelvis":
          // doubles over
          kick("pitch", (zone === "belly" ? 6.5 : 4.5) * k * r());
          kick("knee", 2.4 * k, 0.25 + 0.2 * Math.min(1, Math.max(0, k - 0.5)), 0.55);
          kick("twist", side * 1.5 * k);
          kick("dip", 2, 0.45, 0.5);
          return 0.55 + 0.15 * k;
        case "arm":
        case "forearm":
          // spun round by it, the rifle down
          kick("twist", (side * Math.max(0.3, back) + across * 0.3) * 6 * k * r());
          kick("roll", side * 1.2 * k);
          kick("dip", 5 * k, 0.9, zone === "arm" ? 0.9 : 0.7);
          return 0.8 + 0.2 * k;
        default: {
          // a leg: it gives, down on that knee, the trunk over toward it
          const leg = side >= 0 ? "kneeL" : "kneeR";
          const down = zone === "foot" ? 0.5 : 0.75 + 0.25 * Math.min(1, Math.max(0, k - 0.6));
          kick(leg, 6 * k, down, 0.7 + 0.35 * k);
          kick("knee", 2 * k, 0.3, 0.6 + 0.3 * k);
          kick("roll", side * 2.2 * k * r());
          kick("pitch", 1.8 * k);
          kick("dip", 2.5, 0.5, 0.6);
          return 0.9 + 0.3 * k;
        }
      }
    },
    /** A blast he lived through: nearly thrown off his feet, away from it (dir in the root's frame). */
    stun(dir, k = 1) {
      if (S.dead) return;
      kick("pitch", (dir.z > 0 ? -3 : 3) * k);
      kick("roll", -dir.x * 3 * k);
      kick("knee", 3 * k, 0.6, 0.9 * k);
      kick("dip", 3, 0.9, 1);
      kick("nod", 4 * (Math.random() - 0.5) * k);
    },
    /**
     * He falls. dir: the bullet's way in the root's frame (x, z); head: dropped
     * where he stood. With physics: vel his velocity (world), and the round's
     * push J (N s, world) at the point it hit.
     */
    die(dir = V(0, 0, 1), head = false, { vel = null, point = null, J = null } = {}) {
      if (S.dead) return;
      S.dead = true;
      S.fall = 0;
      flash.update(0);
      if (PHYS) {
        // the fingers let go; the rest of him is where it was, and from here the physics has him
        for (const arm of [armL, armR]) for (const f of [...arm.fingers.flat(), ...arm.thumb]) f.quaternion.copy(restL.get(f));
        root.updateWorldMatrix(true, true);
        S.rag = createRagdoll(PHYS, { R, inner, armL, armR }, { vel: vel ?? V(0, 0, 0) });
        if (point && J) S.rag.hit(point, J);
        if (!gunBody) dropRifle(vel, J);
        S.fall = 1;
        return;
      }
      const d = V(dir.x, 0, dir.z);
      if (d.lengthSq() < 1e-6) d.set(0, 0, 1);
      d.normalize();
      // a head shot drops him in place, over a little to a side; a body shot pushes him along the bullet
      const r = Math.random();
      if (head || r < 0.3) d.set(d.x * 0.4 + (Math.random() - 0.5) * 1.2, 0, d.z * 0.4 + (r < 0.15 ? -0.9 : 0.6)).normalize();
      const axis = new THREE.Vector3().crossVectors(AXY, d).normalize();
      S.death = {
        t: 0,
        axis,
        dir: d,
        forward: d.z < -0.3, // falling on his face
        knees: head ? 1.3 : 0.6 + Math.random() * 0.6,
        twist: (Math.random() - 0.5) * 0.8,
        dur: head ? 0.95 : 1.15 + Math.random() * 0.3,
        pitch0: 0,
      };
      // the arms go limp, the rifle leaves the hands
      for (const arm of [armL, armR]) {
        arm.S.quaternion.copy(restL.get(arm.S));
        arm.E.quaternion.copy(restL.get(arm.E));
        arm.H.quaternion.copy(restL.get(arm.H));
        for (const f of [...arm.fingers.flat(), ...arm.thumb]) f.quaternion.copy(restL.get(f));
      }
      gun.v.set(d.x * 0.6 + (Math.random() - 0.5) * 0.6, 0.6 + Math.random() * 0.5, d.z * 0.6 + (Math.random() - 0.5) * 0.4);
      gun.w.set((Math.random() - 0.5) * 6, (Math.random() - 0.5) * 5, (Math.random() - 0.5) * 8);
      // it comes to rest on its side, pointing wherever it fell
      gun.rest.setFromEuler(new THREE.Euler(0, rifle.rotation.y + (Math.random() - 0.5) * 2.5, Math.random() < 0.5 ? Math.PI / 2 : -Math.PI / 2, "YXZ"));
      gun.settled = false;
    },
    /** The ragdoll while he lies dead (ragdoll.js), or null. */
    get ragdoll() {
      return S.rag ?? null;
    },
    reset() {
      if (S.rag) S.rag.dispose(), (S.rag = null);
      if (gunBody) PHYS?.remove(gunBody), (gunBody = null), rifle.scale.setScalar(SOLDIER.rifleScale);
      if (rifle.parent !== root) root.add(rifle);
      Object.assign(W, { legL: 0, legR: 0, armL: 0, armR: 0, low: 0, unarmed: false, down: false });
      S.downK = 0;
      S.dead = false;
      S.fall = 0;
      S.death = null;
      for (const k in SP) Object.assign(SP[k], { x: 0, v: 0, hold: 0, to: 0 });
      armor.reset();
      showDetail();
      tilt.quaternion.identity();
      tilt.position.set(0, 0, 0);
      root.rotation.set(0, root.rotation.y, 0);
      root.position.y = 0;
      for (const b of [B.waist, B.sp1, B.sp2, B.head]) b.quaternion.copy(restL.get(b));
    },
  };

  // ---- dead, with physics: the rifle a body of its own, the bones on the ragdoll
  let gunBody = null;
  const gm = new THREE.Matrix4(), gp = V(0, 0, 0), gq = Qn(), gs = V(1, 1, 1), rootInv = new THREE.Matrix4();
  function dropRifle(vel, J, detach = false) {
    const { RAPIER, world } = PHYS;
    rifle.matrixWorld.decompose(gp, gq, gs);
    const c = rifleBox.getCenter(V(0, 0, 0)), h = rifleBox.getSize(V(0, 0, 0)).multiplyScalar(0.5);
    // out of the hands, falling with him, a little turned by the shot
    const v = vel ?? V(0, 0, 0);
    gunBody = world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic().setTranslation(gp.x, gp.y, gp.z).setRotation(gq)
        .setLinvel(v.x + (J ? J.x * 0.02 : 0), v.y + 0.4, v.z + (J ? J.z * 0.02 : 0))
        .setAngvel({ x: (Math.random() - 0.5) * 5, y: (Math.random() - 0.5) * 4, z: (Math.random() - 0.5) * 6 })
        .setLinearDamping(0.1).setAngularDamping(0.6).setCcdEnabled(true),
    );
    world.createCollider(
      RAPIER.ColliderDesc.cuboid(Math.max(0.01, h.x), Math.max(0.01, h.y), Math.max(0.01, h.z)).setTranslation(c.x, c.y, c.z)
        .setMass(3.4).setFriction(0.7).setRestitution(0.15)
        .setCollisionGroups(groups(GROUP.GUN, GROUP.STATIC | GROUP.PROP | GROUP.BODY | GROUP.PLAYER | GROUP.NADE))
        .setActiveHooks(RAPIER.ActiveHooks.FILTER_CONTACT_PAIRS),
      gunBody,
    );
    // (it starts in his hands: it passes through him, not through the others)
    if (S.rag) PHYS.own(gunBody, S.rag.id);
    gs.setScalar(1); // (the box is measured with the rifle's scale already in it)
    rootInv.copy(root.matrixWorld).invert();
    // dropped by a man who walks on: it is the yard's now, not his
    if (detach && root.parent) (root.parent.attach(rifle), rootInv.identity());
    PHYS.track(gunBody, (p, q) => {
      gm.compose(p, q, gs).premultiply(rootInv).decompose(rifle.position, rifle.quaternion, rifle.scale);
      rifle.scale.setScalar(SOLDIER.rifleScale);
    });
  }
  /** An arm that hangs: the hand by the thigh, palm in (side +1 his left: the root's -x). */
  const hangM = new THREE.Matrix4();
  function hang(arm, side, sh0) {
    const at = sh0.clone().add(V(-side * 0.07, -0.57, -0.04));
    hangM.copy(handFrame(V(0, -1, -0.05), V(side, 0, 0), at));
    solveArm(arm, toInner, sh0, hangM, V(-side * 0.3, 0, 0.7), side > 0 ? PL : PR, false);
  }
  function ragdollFrame() {
    S.rag.pose();
  }

  const tq = Qn();
  function dying(dt) {
    const D = S.death;
    D.t += dt;
    const u = clamp01(D.t / D.dur);
    S.fall = u;
    // 1. the hit and the knees: the legs give, the hips sink
    const k = ease(clamp01(D.t / 0.35));
    const knee = D.knees * k * (1 - 0.6 * ease(clamp01((D.t - 0.5) / 0.6)));
    rot(B.thighL, AXX, -knee * 0.55 - D.twist * 0.2);
    rot(B.thighR, AXX, -knee * 0.5 + D.twist * 0.2);
    rot(B.calfL, AXX, knee);
    rot(B.calfR, AXX, knee * 0.9);
    rot(B.footL, AXX, knee * 0.3);
    rot(B.footR, AXX, knee * 0.3);
    B.hip.position.y = restHip.y - (knee * 0.18 * (1 - u * 0.5)) / SOLDIER.scale / hipUnit;
    // 2. the torso: jerked by the bullet, then slack, the head lolling
    const jerk = Math.sin(clamp01(D.t / 0.25) * Math.PI) * 0.35;
    const slump = (D.forward ? 0.55 : -0.2) * ease(u);
    rot(B.waist, AXX, (jerk * (D.forward ? 1 : -1) + slump) * 0.4, AXY, D.twist * 0.5 * u);
    rot(B.sp1, AXX, slump * 0.4, AXY, D.twist * 0.4 * u);
    rot(B.sp2, AXX, slump * 0.3);
    rot(B.head, AXX, (D.forward ? 0.4 : -0.5) * ease(u), AXZ, D.twist * 0.6 * u);
    // the limp arms swing out a little as he goes over
    rot(armL.S, AXZ, -0.25 * u, AXX, -0.3 * u);
    rot(armR.S, AXZ, 0.25 * u, AXX, -0.3 * u);
    // 3. over he goes, about his feet, faster and faster, and a small bounce on the ground
    const g = clamp01((D.t - 0.12) / (D.dur - 0.12));
    let ang = g * g * (Math.PI / 2 - 0.1);
    if (D.t > D.dur) ang = Math.PI / 2 - 0.1 - Math.exp(-(D.t - D.dur) * 9) * Math.sin((D.t - D.dur) * 22) * 0.05;
    tq.setFromAxisAngle(D.axis, ang);
    tilt.quaternion.copy(tq);
    // lying flat he is a torso's depth off the ground, and his knees took him lower first
    tilt.position.y = Math.sin(ang) * 0.12 - knee * 0.05 * (1 - g);
    tilt.position.x = D.dir.x * knee * 0.12;
    tilt.position.z = D.dir.z * knee * 0.12;
    // the rifle, in free fall in the root's frame, comes to rest on its side
    if (!gun.settled) {
      gun.v.y -= 9.8 * dt;
      rifle.position.addScaledVector(gun.v, dt);
      tmp.copy(gun.w).multiplyScalar(dt);
      const l = tmp.length();
      if (l > 1e-6) rifle.quaternion.premultiply(qa.setFromAxisAngle(tmp.normalize(), l));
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
    if (rifle.position.y < 0.05 && gun.v.lengthSq() < 4) rifle.quaternion.slerp(gun.rest, 1 - Math.exp(-dt / 0.1));
  }
  return api;
}

// ---------------------------------------------------------------- the muzzle's flash
/** An open-flash star and cone at a muzzle (for rifles without a suppressor). size scales it. */
export function muzzleFlash(mats, size = 1) {
  const g = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.22 * size, 0.22 * size), mats.flashStar);
  const star2 = star.clone();
  star2.rotation.z = Math.PI / 4;
  const side = new THREE.PlaneGeometry(0.08 * size, 0.26 * size).rotateX(-Math.PI / 2).translate(0, 0, -0.12 * size);
  const s1 = new THREE.Mesh(side, mats.flashSide), s2 = new THREE.Mesh(side, mats.flashSide);
  s2.rotation.z = Math.PI / 2;
  g.add(star, star2, s1, s2);
  for (const c of g.children) c.frustumCulled = false;
  g.visible = false;
  return Object.assign(g, {
    shot() {
      g.rotation.z = Math.random() * 6.28;
      const s = 0.75 + Math.random() * 0.5;
      g.scale.set(s, s, 0.7 + Math.random() * 0.7);
    },
    update(t) {
      g.visible = t > 0;
    },
  });
}

// ---------------------------------------------------------------- the player's body
/** The player's own body below the chest camera: no head and no arms (the
 *  arms are drawn with the rifle), legs on the stride. Its root stands at the
 *  player's feet, facing -z. */
export function createPlayerBody(mats) {
  const root = new THREE.Group();
  root.name = "player-body";
  const wrapper = new THREE.Group();
  wrapper.rotation.y = Math.PI;
  wrapper.scale.setScalar(SOLDIER.scale);
  root.add(wrapper);
  const inner = cloneFor(mats);
  wrapper.add(inner);
  inner.traverse((o) => {
    if (!o.isMesh) return;
    // (the belt's pouches and the plates sit right under the lens: they would fill the view)
    if (HEAD_MATS.includes(matName(o)) || ["Mark_Gloves_1", "Mark_Pouches_1", "Mark_Plate_1"].includes(matName(o))) o.visible = false;
    o.castShadow = true;
  });
  wrapper.updateMatrixWorld(true);
  const R = rig(inner, wrapper);
  const { B, rot, restPos } = R;
  // the chest, the arms and the head fold away to nothing at their joints:
  // the camera is strapped where the chest would be, and looking down shows
  // the belt, the legs and the boots
  for (const b of [B.sp2, B.upL, B.upR, B.head]) b.scale.setScalar(1e-4);
  const restHip = restPos.get(B.hip).clone();
  const hipUnit = (() => {
    const p0 = B.hip.getWorldPosition(V(0, 0, 0));
    B.hip.position.y += 1;
    wrapper.updateMatrixWorld(true);
    const p1 = B.hip.getWorldPosition(V(0, 0, 0));
    B.hip.position.y -= 1;
    wrapper.updateMatrixWorld(true);
    return p1.distanceTo(p0) / SOLDIER.scale;
  })();
  // the chest's front, where the camera is strapped (the root's frame, at rest)
  const chest = R.where(B.sp2, V(0, 0, 0));
  let A = 0;
  return {
    root,
    chestHeight: chest.y,
    /** speed m/s, phase the step cycle (radians), lean the torso's pitch, crouch 0..1 */
    update(dt, { speed = 0, phase = 0, lean = 0, aim = 0, crouch = 0 }) {
      A += (Math.min(1, speed / 3) - A) * (1 - Math.exp(-dt / 0.15));
      stride(R, phase * 0.5, A, crouch * 0.6 + aim * 0.08);
      B.hip.position.y = restHip.y - (Math.abs(Math.cos(phase * 0.5)) * 0.025 * A + crouch * 0.28 + aim * 0.02) / SOLDIER.scale / hipUnit;
      // the torso bends with the look down, so the legs show under the camera
      rot(B.waist, AXX, lean * 0.35);
      rot(B.sp1, AXX, lean * 0.3);
      rot(B.sp2, AXX, lean * 0.2);
    },
  };
}

// ---------------------------------------------------------------- the player's arms
/** The jacket cut down to its sleeves: triangles all of whose corners hang mostly on an arm's bones. */
function sleevesOf(mesh) {
  if (ARM_GEO) return ARM_GEO;
  const g = mesh.geometry;
  const bones = mesh.skeleton.bones;
  const armBone = bones.map((b) => {
    for (let o = b; o; o = o.parent) if (/_Upperarm_/.test(o.name)) return true;
    return false;
  });
  const si = g.attributes.skinIndex, sw = g.attributes.skinWeight;
  const w = new Float32Array(si.count);
  for (let i = 0; i < si.count; i++) {
    let s = 0;
    for (let c = 0; c < 4; c++) if (armBone[si.getComponent(i, c)]) s += sw.getComponent(i, c);
    w[i] = s;
  }
  const idx = g.index ? g.index.array : null;
  const n = idx ? idx.length : si.count;
  const keep = [];
  for (let t = 0; t < n; t += 3) {
    const a = idx ? idx[t] : t, b = idx ? idx[t + 1] : t + 1, c = idx ? idx[t + 2] : t + 2;
    if (Math.min(w[a], w[b], w[c]) > 0.92) keep.push(a, b, c);
  }
  ARM_GEO = g.clone();
  ARM_GEO.setIndex(keep);
  return ARM_GEO;
}

/** The player's arms: sleeves and gloves of the soldier model. Its group's
 *  space is the space the hands are given in (the viewmodel's); `place` sets
 *  where the shoulders are. */
/**
 * Puts an anatomical hand (HANDS) on an arm's hand bone: its wrist on the
 * wrist, its palm and fingers turned to the arm's own hand frame, life size.
 * The arm's fingers become its phalanges (armsrig.js curls them), each
 * finger's first joint turning on its metacarpal and the thumb's on the wrist.
 */
function attachHand(inner, arm, side, mat, cuffMat = mat) {
  const scene = cloneSkinned(HANDS[side]);
  const bones = new Map();
  let mesh = null;
  scene.traverse((o) => {
    if (o.isBone) bones.set(o.name, o);
    if (o.isSkinnedMesh) mesh = o;
  });
  const F = ["index-finger", "middle-finger", "ring-finger", "pinky-finger"];
  const wrist = bones.get("wrist");
  // (the joints come side by side, as WebXR tracks them: chained here, each to the one before, where it stands)
  scene.updateMatrixWorld(true);
  for (const f of F) ["metacarpal", "phalanx-proximal", "phalanx-intermediate", "phalanx-distal", "tip"].reduce((par, k) => (par.attach(bones.get(f + "-" + k)), bones.get(f + "-" + k)), wrist);
  ["thumb-metacarpal", "thumb-phalanx-proximal", "thumb-phalanx-distal", "thumb-tip"].reduce((par, k) => (par.attach(bones.get(k)), bones.get(k)), wrist);
  const meta = F.map((f) => bones.get(f + "-metacarpal"));
  const chains = F.map((f) => ["phalanx-proximal", "phalanx-intermediate", "phalanx-distal"].map((k) => bones.get(f + "-" + k)));
  const thumb = ["thumb-metacarpal", "thumb-phalanx-proximal", "thumb-phalanx-distal"].map((k) => bones.get(k));
  scene.updateMatrixWorld(true);
  const wp = (b) => b.getWorldPosition(V(0, 0, 0));
  // its own frame, as the arm's is found (rig.mkArm): fingers to the middle knuckle, the thumb's
  // side along the row of knuckles (the palm's plane holds both: its normal is the palm's)
  const W = wp(wrist), Mk = wp(chains[1][0]);
  const f = Mk.clone().sub(W).normalize();
  const t = wp(chains[0][0]).sub(wp(chains[3][0]));
  t.addScaledVector(f, -t.dot(f)).normalize();
  const n = new THREE.Vector3().crossVectors(side === "L" ? t.clone().negate() : t, f);
  const Rw = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(new THREE.Vector3().crossVectors(f, n), f, n));
  // in the model's frame: turned to the arm's hand frame, the wrist on the hand bone, metres to model units
  inner.updateMatrixWorld(true);
  const innerInv = inner.matrixWorld.clone().invert();
  const s = 1 / new THREE.Vector3().setFromMatrixScale(inner.matrixWorld).x;
  const q = arm.frame0.clone().multiply(Rw.clone().invert());
  const D = new THREE.Matrix4().compose(arm.rest.get(arm.H).p, q, V(s, s, s));
  const fromH = new THREE.Matrix4().multiplyMatrices(innerInv, arm.H.matrixWorld);
  const X = fromH.invert().multiply(D);
  // a pivot at the wrist (the hand grows about it), the hand's wrist at its origin
  const pivot = new THREE.Group();
  pivot.name = "hand-" + side;
  X.decompose(pivot.position, pivot.quaternion, pivot.scale);
  const sLocal = pivot.scale.x;
  scene.position.copy(W).negate();
  pivot.add(scene);
  arm.H.add(pivot);
  // the glove's cuff: the hand ends at the wrist, the sleeve a hand's width up the forearm. A tube
  // of the wrist's own section (measured off the hand) runs from the wrist into the sleeve, on the
  // forearm (the hand bends at the wrist, the cuff stays with the arm)
  let cuff;
  {
    const pos = mesh.geometry.attributes.position, v = V(0, 0, 0), nn = n.clone().normalize();
    let a0 = Infinity, a1 = -Infinity, b0 = Infinity, b1 = -Infinity;
    for (let i = 0; i < pos.count; i++) {
      v.fromBufferAttribute(pos, i).sub(W);
      const d = v.dot(f);
      if (d < -0.004 || d > 0.012) continue;
      const a = v.dot(t), b = v.dot(nn);
      (a0 = Math.min(a0, a)), (a1 = Math.max(a1, a)), (b0 = Math.min(b0, b)), (b1 = Math.max(b1, b));
    }
    const len = 0.16;
    const tube = new THREE.Mesh(new THREE.CylinderGeometry(1, 1.12, 1, 20, 1, true).translate(0, -0.5, 0), cuffMat);
    tube.name = "cuff";
    tube.scale.set((a1 - a0) / 2, len, (b1 - b0) / 2);
    tube.frustumCulled = false;
    // at the wrist, along the forearm, turned as the hand is at rest
    const Wp = arm.rest.get(arm.H).p, Ep = arm.rest.get(arm.E).p;
    const fa = Wp.clone().sub(Ep).normalize();
    const xa = V(1, 0, 0).applyQuaternion(arm.frame0);
    xa.addScaledVector(fa, -xa.dot(fa)).normalize();
    const za = new THREE.Vector3().crossVectors(xa, fa);
    const D = new THREE.Matrix4().makeBasis(xa, fa, za).scale(V(s, s, s)).setPosition(Wp.clone().addScaledVector(fa, 0.006 * s));
    const fromE = new THREE.Matrix4().multiplyMatrices(innerInv, arm.E.matrixWorld);
    cuff = new THREE.Group();
    cuff.name = "cuff-" + side;
    fromE.invert().multiply(D).decompose(cuff.position, cuff.quaternion, cuff.scale);
    cuff.add(tube);
    arm.E.add(cuff);
  }
  mesh.material = mat;
  mesh.frustumCulled = false;
  mesh.castShadow = false;
  // the phalanges become the arm's fingers, with their rest in the model's frame
  inner.updateMatrixWorld(true);
  const wp2 = V(0, 0, 0), wq = Qn(), ws = V(1, 1, 1), m = new THREE.Matrix4();
  for (const b of [wrist, ...meta, ...chains.flat(), ...thumb]) {
    m.multiplyMatrices(innerInv, b.matrixWorld).decompose(wp2, wq, ws);
    arm.rest.set(b, { p: wp2.clone(), q: wq.clone() });
  }
  arm.fingers = chains;
  arm.thumb = thumb;
  arm.fparents = [...meta, wrist];
  arm.palmBones = new Set([wrist, ...meta]);
  // the thumb closes toward the palm, about the line across it (its length x the palm's normal)
  arm.thumbAx = arm.rest.get(thumb[2]).p.clone().sub(arm.rest.get(thumb[0]).p).cross(arm.n0).normalize();
  return { pivot, scene, mesh, s: sLocal, cuff, cs: cuff.scale.x };
}

const sw0 = V(0, 0, 0), hand2 = new THREE.Matrix4();
export function createFirstPersonArms(mats, { reach = 1.24 } = {}) {
  const group = new THREE.Group();
  group.name = "fp-arms";
  const wrapper = new THREE.Group();
  wrapper.rotation.y = Math.PI;
  // a camera on the chest sees the hands further off than eyes would: the arms are a little longer
  wrapper.scale.setScalar(SOLDIER.scale * reach);
  group.add(wrapper);
  const inner = cloneFor(mats);
  wrapper.add(inner);
  inner.traverse((o) => {
    if (!o.isMesh) return;
    const n = matName(o);
    if (n === "Mark_Kitel_1" && o.geometry.attributes.position.count > 2000) o.geometry = sleevesOf(o);
    else if (n !== "Mark_Gloves_1") o.visible = false;
  });
  wrapper.updateMatrixWorld(true);
  const R = rig(inner, wrapper);
  const L = R.mkArm("L"), Rr = R.mkArm("R");
  // where his gloves' knuckles were (the grips were placed for them): the new hands' knuckles go there
  const gloves = [];
  inner.traverse((o) => o.isSkinnedMesh && matName(o) === "Mark_Gloves_1" && gloves.push(o));
  const knuckle0 = { L: measureHand(inner, L, gloves, wrapper.scale.x).chains[1].b[0], R: measureHand(inner, Rr, gloves, wrapper.scale.x).chains[1].b[0] };
  // the hands: the anatomical ones on the soldier's wrists, his gloves hidden
  const gloveMat = mats.adopt(new THREE.MeshStandardMaterial({ name: "fpGlove", color: 0x3b3d33, roughness: 0.86, metalness: 0 }));
  inner.traverse((o) => o.isMesh && matName(o) === "Mark_Gloves_1" && (o.visible = false));
  // (the cuff, a plain mesh, has its own copy: one material on skinned and plain meshes
  // alike makes the renderer look its program up again at every draw)
  const cuffMat = twinMaterial(gloveMat);
  const hands = { L: attachHand(inner, L, "L", gloveMat, cuffMat), R: attachHand(inner, Rr, "R", gloveMat, cuffMat) };
  // each hand's shape, measured at rest at life size, for grips that touch (grasp.js)
  const shapes = { L: measureHand(inner, L, [hands.L.mesh], wrapper.scale.x), R: measureHand(inner, Rr, [hands.R.mesh], wrapper.scale.x) };
  for (const k of ["L", "R"]) (shapes[k].open = [-0.08, -0.04, 0]), (shapes[k].openThumb = [-0.1, -0.05, 0]);
  // the shoulders' rest midpoint, in the wrapper's frame (before any placing)
  const mid = R.restP.get(R.B.upL).clone().add(R.restP.get(R.B.upR)).multiplyScalar(0.5);
  const toInner = new THREE.Matrix4();
  const shL = V(0, 0, 0), shR = V(0, 0, 0);
  const poses = { R: pose(CURL.R), Rfire: pose(CURL.Rfire), L: pose(CURL.L), Lmag: pose(CURL.Lmag), open: pose(CURL.open) };
  const blendPose = (a, b, k) => ({
    ...a,
    fingers: a.fingers.map((f, i) => f.map((v, j) => v + (b.fingers[i][j] - v) * k)),
    splay: a.splay || b.splay ? [0, 1, 2, 3, 4].map((i) => (a.splay?.[i] || 0) + ((b.splay?.[i] || 0) - (a.splay?.[i] || 0)) * k) : undefined,
    thumb: a.thumb.map((v, j) => v + (b.thumb[j] - v) * k),
  });
  // a gun drawn larger than life gets hands as much larger (the two in true proportion)
  const scaled = new Map();
  const shapeAt = (sh, k) => ({
    ...sh,
    chains: sh.chains.map((c) => ({ ...c, b: c.b.map((v) => v.clone().multiplyScalar(k)), pts: c.pts.map((l) => l.map((v) => v.clone().multiplyScalar(k))) })),
    palm: sh.palm.map((v) => v.clone().multiplyScalar(k)),
  });
  return {
    group,
    poses,
    blendPose,
    shapes,
    hands,
    /** The hands' size: k times life (the gun's own scale in the hands). */
    setHandScale(k) {
      for (const h of Object.values(hands)) h.pivot.scale.setScalar(h.s * k), h.cuff.scale.setScalar(h.cs * k);
    },
    /** How far a hand frame placed for the gloves moves (in its own axes) to put these hands' knuckles where theirs were, at k times life. */
    knuckleShift(side, k) {
      return knuckle0[side].clone().sub(shapes[side].chains[1].b[0].clone().multiplyScalar(k));
    },
    /** The hands' shapes at k times life. */
    shapesAt(k) {
      if (!scaled.has(k)) scaled.set(k, { L: shapeAt(shapes.L, k), R: shapeAt(shapes.R, k) });
      return scaled.get(k);
    },
    meshes: (() => {
      const out = [];
      inner.traverse((o) => o.isMesh && o.visible && out.push(o));
      return out;
    })(),
    /** Put the shoulders' midpoint at `at` (the group's space), the body squared to -z. */
    place(at) {
      wrapper.position.set(0, 0, 0);
      wrapper.updateMatrix();
      const m = mid.clone().applyMatrix4(wrapper.matrix);
      wrapper.position.copy(at).sub(m);
      wrapper.updateMatrix();
      wrapper.updateMatrixWorld(true);
    },
    /** Where each shoulder is now (the group's space). */
    shoulders() {
      R.where(L.S, shL);
      R.where(Rr.S, shR);
      return { L: shL, R: shR };
    },
    /** side "L" | "R"; hand: a hand frame (handFrame) in the group's space; pole: where the elbow points. */
    solve(side, hand, pole, p, after = null) {
      group.updateMatrixWorld(true);
      toInner.copy(wrapper.matrix).invert();
      const arm = side === "L" ? L : Rr;
      const r = solveArm(arm, toInner, R.where(arm.S, sw0), hand, pole, p, false);
      if (!after) return r;
      // moved by `after` (the group's space) from where the hand ended up, not from where it was
      // sent: an arm at full stretch leaves the hand short, and the move starts from there
      const sm = sw0.clone().applyMatrix4(toInner);
      const short = r.wrist.clone().sub(sm).transformDirection(wrapper.matrix).multiplyScalar((r.dd - r.reach) * wrapper.scale.x);
      hand2.copy(hand);
      hand2.elements[12] += short.x + after.x;
      hand2.elements[13] += short.y + after.y;
      hand2.elements[14] += short.z + after.z;
      return solveArm(arm, toInner, R.where(arm.S, sw0), hand2, pole, p, false);
    },
  };
}

/**
 * The pieces of one figure (jacket, trousers, gloves, LOD copies...) come
 * from the file each with its own skeleton, all over the same bones and the
 * same rest pose: one skeleton then serves them all. The bone matrices are
 * worked out and sent to the graphics card once a frame per figure instead
 * of once per piece (31 for a soldier), and the picture is the same.
 */
export function shareSkeletons(root) {
  const byKey = new Map();
  let shared = 0;
  root.traverse((o) => {
    if (!o.isSkinnedMesh) return;
    const sk = o.skeleton;
    const key = sk.bones.map((b) => b.id).join(",");
    const list = byKey.get(key) ?? [];
    byKey.set(key, list);
    const same = list.find((t) => t.boneInverses.every((m, i) => m.equals(sk.boneInverses[i])));
    if (same && same !== sk) {
      o.skeleton = same;
      shared++;
    } else if (!same) list.push(sk);
  });
  return shared;
}

/** A copy of a material that draws exactly as it does (its shader hook and program key included). */
export function twinMaterial(m) {
  const c = m.clone();
  c.onBeforeCompile = m.onBeforeCompile;
  c.customProgramCacheKey = m.customProgramCacheKey;
  return c;
}
