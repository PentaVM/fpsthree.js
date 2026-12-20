// What the player sees of themselves: the soldier model's own sleeves and
// gloves holding the whole AR-15 (riflescope, holographic sight, suppressor).
//
// It is drawn in a pass of its own (main.js, post.js composite): layer 1 only,
// through a camera of its own that rides on the chest camera, into a
// multisampled target, then laid over the finished picture with the picture's
// own exposure and tone curve. So the rifle is never smeared by the camera's
// motion blur, never ghosted by the frame-to-frame build-up, never bent by the
// action cam's lens and never pushed into a wall: it is always sharp.
//
// The motion is springs, not keyframes: the rifle lags behind a turn, bobs
// with the stride, kicks back into the shoulder and climbs with each shot and
// settles; the bolt carrier cycles through the port, the trigger is pulled,
// the dust cover flips open on the first shot. The sight picture puts the
// riflescope's eyepiece on the eye: the world zooms behind it (main.js) and
// its reticle sits on the aim line. A reload is a sequence the left hand
// performs: the old magazine drops away (and falls to the ground, effects.js),
// a new one comes up from the vest, is rocked into the well and slapped home,
// and if the rifle ran dry the bolt catch is hit to send the bolt home.
import * as THREE from "three";
import { createRifle, createMagazine, RIFLE, rifleModel } from "./rifle.js";
import { createFirstPersonArms, GRIP, handFrame } from "./soldiermodel.js";
import { makeCollider, solveGrasp } from "./grasp.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const ease = (t) => t * t * (3 - 2 * t);
const clamp01 = (x) => Math.max(0, Math.min(1, x));
const seg = (u, a, b) => clamp01((u - a) / (b - a));

export const VM_LAYER = 1;
// The world's lens draws its centre about 2.1 times larger than its 104 degrees
// would; the rifle's camera matches that centre, so whatever leaves the rifle
// (smoke, a casing, a tracer) lines up with it.
export const FOV_HIP = 104, VM_FOV_HIP = 62;
// The riflescope's magnification over the hip view's centre, and the rifle's
// camera at the sight (the eyepiece then fills most of the picture's height).
export const SCOPE_MAG = 3.6, VM_FOV_AIM = 34;
const EYE_RELIEF = 0.085;
// The holographic sight (with the riflescope flipped to the side on its
// mount): no magnification of its own, so the world and the rifle are zoomed
// alike, as an eye that leans into the stock sees them.
export const VM_FOV_HOLO = 46;
export const HOLO_MAG = Math.tan(THREE.MathUtils.degToRad(VM_FOV_HIP / 2)) / Math.tan(THREE.MathUtils.degToRad(VM_FOV_HOLO / 2));
// the riflescope's flip mount: a hinge along the bore's direction, right of
// and under the scope's tube; it swings the scope a quarter turn out of the line of sight
const FLIP_HINGE = V(0.013, 0.031, 0);
const FLIP_ANGLE = -Math.PI * 0.6;

// Carries, in the camera's space: the rifle's origin (the trigger, on the bore) and its turn.
export const POSE = {
  hip: { pos: V(0.09, -0.08, -0.29), yaw: 0.11, pitch: 0.04, roll: -0.055 },
  aim: { pos: V(-RIFLE.ocular.x, -RIFLE.ocular.y, -EYE_RELIEF - RIFLE.ocular.z), yaw: 0, pitch: 0, roll: 0 },
  // the cheek on the stock, the eye behind the holographic sight's window
  holo: { pos: V(-RIFLE.holo.x, -RIFLE.holo.y, -EYE_RELIEF - 0.075 - RIFLE.ocular.z), yaw: 0, pitch: 0, roll: 0 },
  sprint: { pos: V(0.07, -0.12, -0.26), yaw: 0.55, pitch: -0.2, roll: 0.3 },
};
// the shoulders' midpoint, under and behind the chest camera; they come
// forward into the sight picture
export const SHOULDERS = { hip: V(0.0, -0.1, 0.1), aim: V(0.02, -0.12, 0.03) };
// The carries the player can choose (settings.js "carry"): high (the sight
// near the eye line), standard, compact (tucked close, the elbows in) and low
// ready (muzzle down, out of the way of the view).
// Each keeps the rifle where the compact carry has it from the shoulders (the
// reach the left arm has to the handguard): the shoulders go with the rifle.
const COMPACT = { pos: V(0.075, -0.11, -0.235), sh: V(0.0, -0.1, 0.12) };
// (never higher or nearer the eye than the compact's, where the cut of the
// sleeves would show: a high carry comes a little closer instead)
const carryAt = (pos, yaw, pitch, roll) => {
  const sh = pos.clone().sub(COMPACT.pos).add(COMPACT.sh);
  sh.y = Math.min(sh.y, COMPACT.sh.y);
  sh.z = Math.max(sh.z, 0.1);
  return { pos, yaw, pitch, roll, sh };
};
export const CARRIES = [
  carryAt(V(0.09, -0.08, -0.255), 0.11, 0.04, -0.055),
  carryAt(V(0.12, -0.155, -0.31), 0.2, 0.02, -0.085),
  carryAt(COMPACT.pos.clone(), 0.16, 0.06, -0.12),
  carryAt(V(0.095, -0.135, -0.28), 0.3, -0.3, -0.14),
];
const POLE_R = V(0.7, -1, 0.3), POLE_L = V(-0.15, -1, -0.35);

// A look at the rifle (F): keys of an offset to its pose, [t, x, y, z, pitch,
// yaw, roll]. It comes up and in, rolls onto its right side to show the left
// (the magazine, the selector), over onto its left to show the ejection port
// and the bolt, tips the muzzle up along the sights, and goes back.
const INSPECT = [
  [0, 0, 0, 0, 0, 0, 0],
  [0.55, -0.03, 0.03, 0.03, 0.1, -0.22, -0.7],
  [1.35, -0.028, 0.034, 0.035, 0.13, -0.28, -0.8],
  [2.0, -0.02, 0.03, 0.03, 0.16, 0.22, 0.55],
  [2.6, -0.015, 0.032, 0.032, 0.2, 0.26, 0.62],
  [3.05, -0.01, 0.055, 0.04, 0.42, 0.05, -0.08],
  [3.6, 0, 0, 0, 0, 0, 0],
];
const INSPECT_T = INSPECT[INSPECT.length - 1][0];
const inspectAt = (t, out) => {
  let i = 1;
  while (i < INSPECT.length - 1 && INSPECT[i][0] < t) i++;
  const A = INSPECT[i - 1], B = INSPECT[i];
  const u = Math.max(0, Math.min(1, (t - A[0]) / (B[0] - A[0])));
  const k = u * u * (3 - 2 * u);
  for (let j = 1; j < 7; j++) out[j - 1] = A[j] + (B[j] - A[j]) * k;
  return out;
};
const inspK = [0, 0, 0, 0, 0, 0];
// the rifle's turn and shift through a reload
export const RT = { x: -0.06, y: 0.035, z: -0.05, roll: -0.4, pitch: 0.12, yaw: 0.45 };
// ---- the reload, as times in seconds
const RELOAD = {
  tac: { T: 2.35, release: 0.42, pouch: 0.78, seat: 1.42, back: 1.62, slap: -1 },
  dry: { T: 2.75, release: 0.42, pouch: 0.78, seat: 1.42, back: 1.95, slap: 1.72 },
};

/** A critically damped spring toward a target (per component of a vector). */
const dX = new THREE.Vector3(); // (no allocation in a frame: a phone's garbage collector stutters)
function spring(x, v, target, dt, freq) {
  const w = freq * Math.PI * 2;
  const n = Math.max(1, Math.ceil(dt / 0.008));
  const h = dt / n;
  for (let i = 0; i < n; i++) {
    v.addScaledVector(dX.copy(x).sub(target), -w * w * h).addScaledVector(v, -2 * w * h);
    x.addScaledVector(v, h);
  }
}

// The hands' frames on the rifle (its space), found by grasp.js's planGrasp
// against the rifle's own mesh (the lookdev page, _vm.html, finds them again):
// the right hand round the pistol grip, the left under the handguard, the left
// round the magazine. Seated and closed on the metal when the rifle is built.
const PLANNED = {
  R: [-0.11476, 0.81764, -0.56418, 0, 0.17996, -0.54142, -0.82127, 0, -0.97696, -0.19577, -0.08501, 0, 0.04501, -0.01426, 0.13707, 1],
  L: [0.43816, -0.04258, 0.89789, 0, 0.89821, 0.05962, -0.4355, 0, -0.03499, 0.99731, 0.06436, 0, -0.06112, -0.06799, -0.26446, 1],
  mag: [0.04309, -0.79182, 0.60923, 0, 0.13996, -0.599, -0.78842, 0, 0.98922, 0.11924, 0.08501, 0, -0.06095, -0.12322, -0.07407, 1],
};

/** A spring that overshoots and settles (per component): the weight of the rifle in the hands. */
function wobble(x, v, target, dt, freq, damp) {
  const w = freq * Math.PI * 2;
  const n = Math.max(1, Math.ceil(dt / 0.008));
  const h = dt / n;
  for (let i = 0; i < n; i++) {
    v.addScaledVector(dX.copy(x).sub(target), -w * w * h).addScaledVector(v, -2 * damp * w * h);
    x.addScaledVector(v, h);
  }
}

export function createViewmodel({ camera, mats, fx = null }) {
  const cam = new THREE.PerspectiveCamera(VM_FOV_HIP, camera.aspect, 0.02, 20);
  cam.layers.set(VM_LAYER);
  camera.add(cam);
  const root = new THREE.Group();
  root.name = "viewmodel";
  camera.add(root);

  const rifle = createRifle(mats, { scope: true, suppressor: true, camo: true });
  root.add(rifle);
  const arms = createFirstPersonArms(mats);
  root.add(arms.group);
  // the magazine the left hand brings from the vest
  const spare = createMagazine(mats);
  spare.visible = false;
  root.add(spare);
  // a dropped magazine falls here (the rifle's camera) until it is out of sight, then joins the world
  const falling = createMagazine(mats);
  falling.visible = false;
  root.add(falling);
  const flash = suppressedFlash(mats);
  rifle.userData.muzzle.add(flash);

  const setLayer = () => root.traverse((o) => o.layers.set(VM_LAYER));
  setLayer();

  const st = {
    aim: 0,
    aimV: 0,
    sprint: 0,
    bob: 0,
    flashT: 0,
    reload: -1,
    plan: RELOAD.tac,
    stage: 0,
    empty: false,
    inspect: -1, // s into a look at the rifle (INSPECT), -1 when not
    lowered: 0, // 0..1: nothing left to fire, the rifle hangs low
    dry: 0, // the trigger's click on an empty chamber, dying away
    bolt: 0, // 0 home, 1 back
    boltT: 1,
    dustOpen: 0,
    trigger: 0,
    lastYaw: null,
    lastPitch: null,
    shotsInRow: 0,
    sinceShot: 9,
    breath: 0,
    t: 0,
    draw: 0, // 0: lowered (coming up into the hands), 1: carried
    sight: 0, // the sight chosen: 0 the riflescope, 1 the holographic sight (scope flipped aside)
    sightK: 0, // where the flip mount is, eased toward the choice
    carry: 0, // the carry chosen (CARRIES)
    crouch: 0,
    sway: 1, // the player's share of the sway and the stride (settings.js)
    runPh: 0,
  };
  const carry = { pos: V(0, 0, 0), yaw: 0, pitch: 0, roll: 0, sh: V(0, 0, 0) };
  {
    const c = CARRIES[0];
    carry.pos.copy(c.pos), (carry.yaw = c.yaw), (carry.pitch = c.pitch), (carry.roll = c.roll), carry.sh.copy(c.sh);
  }
  const flipQ = new THREE.Quaternion(), zAxis = V(0, 0, 1);
  const aimQ = { pos: V(0, 0, 0), yaw: 0, pitch: 0, roll: 0 }, posT = V(0, 0, 0), lagT = V(0, 0, 0);
  // springs: the rifle's offset (position) and turn (pitch, yaw, roll) on top of its carry
  const kickP = V(0, 0, 0), kickPV = V(0, 0, 0), kickR = V(0, 0, 0), kickRV = V(0, 0, 0);
  const lagR = V(0, 0, 0), lagRV = V(0, 0, 0), ZERO = V(0, 0, 0);
  const dropV = V(0, 0, 0), dropW = V(0, 0, 0);
  // the body's motion felt in the hands: offset (x across, y up, z back) and roll, springy
  const inertP = V(0, 0, 0), inertPV = V(0, 0, 0), inertR = V(0, 0, 0), inertRV = V(0, 0, 0), inW = V(0, 0, 0), inWR = V(0, 0, 0);
  let dropT = -1;

  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const q = new THREE.Quaternion();
  const camEul = new THREE.Euler(0, 0, 0, "YXZ");
  const rm = new THREE.Matrix4(), hand = new THREE.Matrix4(), tmpM = new THREE.Matrix4(), magM = new THREE.Matrix4();
  const pA = V(0, 0, 0), qA = new THREE.Quaternion(), sA = V(1, 1, 1), pB = V(0, 0, 0), qB = new THREE.Quaternion(), sB = V(1, 1, 1);
  const shoulder = V(0, 0, 0);

  // ---- the magazine's path and the hand on it, in the rifle's space
  const magHome = new THREE.Matrix4().makeTranslation(rifleModel().magCenter.x, rifleModel().magCenter.y, rifleModel().magCenter.z);
  const magAt = (dy, dz, tilt, out) => {
    // dy, dz: down and forward of home; tilt: rocked forward about the mag's centre
    const c = rifleModel().magCenter;
    return out.compose(V(c.x, c.y - dy, c.z - dz), new THREE.Quaternion().setFromEuler(new THREE.Euler(tilt, 0, 0.0)), V(1, 1, 1));
  };
  // the left hand round a magazine: palm on its left side, index along its front, thumb on its back
  const HAND_ON_MAG = handFrame(V(0.15, -0.35, -0.92), V(1, 0.05, 0.15), V(-0.046, 0.02, 0.05));
  // where a new magazine comes from: the vest, low and left, out of sight
  const POUCH = new THREE.Matrix4().compose(V(-0.16, -0.36, 0.12), new THREE.Quaternion().setFromEuler(new THREE.Euler(0.5, 0.3, 0.4)), V(1, 1, 1));
  // the palm that hits the bolt catch on the left of the receiver
  const SLAP = handFrame(V(0.15, 0.25, -0.95), V(1, 0.1, 0), V(-0.062, -0.03, 0.09));
  const mix = (a, b, k, out) => {
    a.decompose(pA, qA, sA);
    b.decompose(pB, qB, sB);
    return out.compose(pA.lerp(pB, k), qA.slerp(qB, k), sA.set(1, 1, 1));
  };
  const M = () => new THREE.Matrix4();
  const mA = M(), mB = M(), mC = M(), toRifle = M();
  // a hand never travels in a straight line: it bows out along the way (rifle space, metres)
  const bow = (out, k, x, y, z) => {
    const b = Math.sin(Math.PI * k);
    out.elements[12] += x * b;
    out.elements[13] += y * b;
    out.elements[14] += z * b;
    return out;
  };

  // ---- the grips, solved against the rifle's own mesh: palms on the metal, fingers closed round it
  const grip = solveGrips();
  function solveGrips() {
    const t0 = performance.now();
    rifle.position.set(0, 0, 0);
    rifle.quaternion.identity();
    rifle.updateMatrixWorld(true);
    const toR = rifle.matrixWorld.clone().invert();
    const skip = new Set();
    flash.traverse((o) => skip.add(o));
    const meshes = [];
    rifle.traverse((o) => o.isMesh && !skip.has(o) && !o.material.isShaderMaterial && meshes.push(o));
    const onMag = M().fromArray(PLANNED.mag);
    const at = (m) => V(0, 0, 0).setFromMatrixPosition(m);
    const gR = M().fromArray(PLANNED.R), gL = M().fromArray(PLANNED.L);
    const col = makeCollider(meshes, toR, [at(gR), at(gL), at(onMag)], 0.17);
    const sR = arms.shapes.R, sL = arms.shapes.L;
    // right: the trigger finger laid along the frame, the rest round the grip, the thumb over it
    // (the model's rest hand is half closed: these angles are from there, so a straight finger is negative)
    const R = solveGrasp(sR, gR, col, { fingers: [[-0.42, -0.2, -0.1], "close", "close", "close", "close"] });
    // firing: the trigger finger closes until it meets the trigger
    const trig = [];
    rifle.userData.trigger.traverse((o) => o.isMesh && trig.push(o));
    const colT = makeCollider(trig, toR, [at(gR)], 0.17);
    const Rf = solveGrasp(sR, R.frame, col, { seat: false, fingers: ["close", ...R.fingers.slice(1), R.thumb], reach: [colT] });
    const L = solveGrasp(sL, gL, col);
    const Lm = solveGrasp(sL, onMag, col);
    const set = (pose, g) => ((pose.fingers = g.fingers), (pose.thumb = g.thumb), (pose.splay = g.splay));
    set(arms.poses.R, R);
    set(arms.poses.Rfire, Rf);
    set(arms.poses.L, L);
    set(arms.poses.Lmag, Lm);
    return { R: R.frame, L: L.frame, mag: M().copy(magHome).invert().multiply(Lm.frame), info: { col, onMag, ms: performance.now() - t0, tris: col.count, gaps: [R.gap, L.gap, Lm.gap], R, Rf, L, Lm } };
  }

  /** The left hand's frame (rifle space) and the new magazine's, through a reload at time u. */
  function reloadPose(u, outHand, outMag) {
    const P = st.plan;
    let magVisible = false;
    // 0 .. release: from the handguard to the old magazine
    if (u < P.release) {
      const k = ease(seg(u, 0.05, P.release - 0.04));
      mA.multiplyMatrices(magHome, grip.mag);
      mix(grip.L, mA, k, outHand);
    } else if (u < P.pouch) {
      // the old one goes; the hand dives to the vest
      const k = ease(seg(u, P.release, P.pouch));
      mA.multiplyMatrices(magHome, grip.mag);
      mB.multiplyMatrices(toRifle, POUCH);
      mix(mA, mB, k, outHand);
      bow(outHand, k, -0.035, -0.02, 0.02);
    } else if (u < P.seat) {
      // up with a new one: under the well, rocked forward, then in
      magVisible = true;
      const k1 = ease(seg(u, P.pouch, P.seat - 0.22));
      const k2 = ease(seg(u, P.seat - 0.22, P.seat));
      magAt(0.11, 0.015, 0.22, mA); // lined up under the well
      mB.multiplyMatrices(toRifle, POUCH).multiply(mC.copy(grip.mag).invert()); // the mag in the pouch
      mix(mB, mA, k1, outMag);
      // up from the vest wide of the rifle, then in under the well
      bow(outMag, k1, -0.05, -0.025, -0.02);
      if (k2 > 0) mix(mA, magHome, k2, outMag);
      outHand.multiplyMatrices(outMag, grip.mag);
    } else if (P.slap > 0 && u < P.back) {
      // seated; the palm swings to the bolt catch and hits it
      const k = ease(seg(u, P.seat + 0.05, P.slap));
      const k2 = ease(seg(u, P.slap + 0.02, P.back));
      mA.multiplyMatrices(magHome, grip.mag);
      mix(mA, SLAP, k, outHand);
      bow(outHand, k, -0.02, 0.012, 0);
      if (k2 > 0) mix(SLAP, grip.L, k2, outHand), bow(outHand, k2, -0.03, -0.02, 0);
    } else {
      // back to the handguard
      const from = P.slap > 0 ? SLAP : mA.multiplyMatrices(magHome, grip.mag);
      // a tactical reload: the seated magazine gets a tug, to be sure it caught
      if (P.slap < 0) {
        const tug = Math.sin(Math.PI * seg(u, P.seat + 0.03, P.seat + 0.17));
        from.elements[13] -= 0.007 * tug;
      }
      const k = ease(seg(u, P.slap > 0 ? P.back - 0.15 : P.seat + 0.17, P.slap > 0 ? P.back + 0.25 : P.back + 0.12));
      mix(from, grip.L, k, outHand);
      bow(outHand, k, -0.025, -0.03, 0);
    }
    return magVisible;
  }

  const api = {
    root,
    rifle,
    cam,
    arms,
    grip,
    get muzzle() {
      return rifle.userData.muzzle;
    },
    get eject() {
      return rifle.userData.eject;
    },
    get reloading() {
      return st.reload >= 0;
    },
    get aimAmount() {
      return st.aim;
    },
    get lens() {
      return rifle.userData.lens;
    },
    /** The muzzle's flash, 1 at the shot, fading to 0. */
    get flash() {
      return (st.flashShown || 0) / 0.05;
    },
    /** The riflescope's eyepiece radius on the picture (share of its half height) at the sight. */
    scopeRadius() {
      return Math.tan(Math.atan(RIFLE.scopeR * 0.93 / EYE_RELIEF)) / Math.tan(THREE.MathUtils.degToRad(cam.fov / 2));
    },
    /** One shot: the kick, the bolt, the flash. */
    fire(lastRound = false) {
      const a = st.aim;
      st.shotsInRow = st.sinceShot < 0.25 ? st.shotsInRow + 1 : 0;
      st.sinceShot = 0;
      const h = 1 - a * 0.55;
      // back into the shoulder, up at the muzzle, a wobble sideways that grows through a burst
      kickPV.z += (0.55 + Math.random() * 0.15) * h;
      kickPV.y += (0.12 + Math.random() * 0.05) * h;
      kickPV.x += (Math.random() - 0.5) * 0.1 * h;
      const climb = Math.min(1, st.shotsInRow / 6);
      kickRV.x += (1.4 + Math.random() * 0.6) * h;
      kickRV.y += (Math.random() - 0.5) * (0.5 + climb * 0.9) * h;
      kickRV.z += (Math.random() - 0.5) * 1.6 * h;
      st.boltT = 0;
      st.dustOpen = Math.max(st.dustOpen, 0.0001);
      st.trigger = 1;
      st.flashT = 0.05;
      flash.shot(st.shotsInRow === 0);
      if (lastRound) (st.empty = true), (rifle.userData.round.visible = false);
      st.inspect = -1;
    },
    /** Look the rifle over (not while reloading or at the sight). */
    inspect() {
      if (st.reload >= 0 || st.aim > 0.2 || st.inspect >= 0 || st.draw < 1) return false;
      st.inspect = 0;
      return true;
    },
    get inspecting() {
      return st.inspect >= 0;
    },
    /** Nothing left to fire: the rifle hangs low until there is. */
    set lowered(v) {
      st.lowWant = v ? 1 : 0;
    },
    /** The trigger pulled on an empty chamber: a click, a twitch of the hands. */
    dryClick() {
      st.trigger = 1;
      st.dry = 1;
      kickRV.x += 0.25;
      st.inspect = -1;
    },
    startReload(dry = false) {
      if (st.reload >= 0) return;
      st.reload = 0;
      st.plan = dry || st.empty ? RELOAD.dry : RELOAD.tac;
      st.stage = 0;
      return st.plan.T;
    },
    /** The sight in use: 0 the riflescope, 1 the holographic sight (the scope flips aside). */
    get sight() {
      return st.sight;
    },
    set sight(v) {
      st.sight = v ? 1 : 0;
    },
    toggleSight() {
      st.sight = 1 - st.sight;
      return st.sight;
    },
    /** How far the scope is flipped aside, 0..1. */
    get sightAmount() {
      return st.sightK;
    },
    /** The world's magnification at the sight now (main.js zooms the scene by it). */
    get magnification() {
      const k = ease(st.sightK);
      return SCOPE_MAG + (HOLO_MAG - SCOPE_MAG) * k;
    },
    /** Whether the riflescope's picture is the one at the eye (vs. the holographic sight). */
    get scopeShare() {
      return 1 - ease(st.sightK);
    },
    /** The carry (CARRIES index), eased into. */
    get carry() {
      return st.carry;
    },
    set carry(i) {
      st.carry = Math.max(0, Math.min(CARRIES.length - 1, i | 0));
    },
    cycleCarry() {
      st.carry = (st.carry + 1) % CARRIES.length;
      return st.carry;
    },
    /** The player's share of the rifle's sway and stride, 0..1.5. */
    set sway(v) {
      st.sway = v;
    },
    /** Bring the rifle up from low (a new life, the start). */
    draw() {
      st.draw = 0;
    },
    /** The magazine filled without a reload (a new life, a cleared wave): the bolt goes home. */
    refill() {
      st.reload = -1; // a reload cut short by death ends here too
      st.empty = false;
      st.bolt = 0;
      rifle.userData.round.visible = true;
    },
    reloadTime(dry) {
      return (dry ? RELOAD.dry : RELOAD.tac).T;
    },
    /** Called each frame. events: (name) for "release" | "pouch" | "seat" | "slap" | "done". */
    update(dt, { aiming, speed, phase, running, strafe = 0, motion = null, events = null, crouch = 0 }) {
      st.t += dt;
      st.sinceShot += dt;
      st.breath += dt;
      // ---- the sight picture
      const want = aiming && st.reload < 0 && st.sprint < 0.3 ? 1 : 0;
      // a little faster in than out, eased at both ends
      const rate = want ? 1 / 0.21 : 1 / 0.17;
      st.aim = clamp01(st.aim + Math.sign(want - st.aim) * dt * rate);
      const a = ease(st.aim);
      const run = running && speed > 3 && st.reload < 0 ? 1 : 0;
      st.sprint += (run - st.sprint) * (1 - Math.exp(-dt / 0.14));
      // ---- the flip mount: the scope swings out of (or back into) the line of sight
      st.sightK = clamp01(st.sightK + Math.sign(st.sight - st.sightK) * dt / 0.32);
      const fk = ease(st.sightK);
      {
        const sc = rifle.userData.scope;
        // a quick swing with a small bounce as it latches
        const ang = FLIP_ANGLE * (fk + Math.sin(fk * Math.PI) * 0.06);
        flipQ.setFromAxisAngle(zAxis, ang);
        sc.quaternion.copy(flipQ);
        sc.position.copy(FLIP_HINGE).sub(dX.copy(FLIP_HINGE).applyQuaternion(flipQ));
      }
      const aimFov = VM_FOV_AIM + (VM_FOV_HOLO - VM_FOV_AIM) * fk;
      cam.fov = VM_FOV_HIP + (aimFov - VM_FOV_HIP) * a;
      // the eyepiece: coated glass from aside, the reticle at the sight
      if (rifle.userData.lens) rifle.userData.lens.uniforms.uAim.value = THREE.MathUtils.smoothstep(st.aim, 0.5, 1) * (1 - fk);
      if (rifle.userData.holo) rifle.userData.holo.uniforms.uOn.value = THREE.MathUtils.smoothstep(st.aim, 0.45, 1) * fk;
      // ---- the carry: eased toward the one chosen, and lower and closer crouched
      {
        const c = CARRIES[st.carry], k = 1 - Math.exp(-dt / 0.16);
        carry.pos.lerp(c.pos, k);
        carry.yaw += (c.yaw - carry.yaw) * k;
        carry.pitch += (c.pitch - carry.pitch) * k;
        carry.roll += (c.roll - carry.roll) * k;
        carry.sh.lerp(c.sh, k);
        st.crouch += (crouch - st.crouch) * (1 - Math.exp(-dt / 0.12));
      }
      cam.aspect = camera.aspect;
      cam.updateProjectionMatrix();

      // ---- how fast the view turns: the rifle trails it
      camEul.setFromQuaternion(camera.quaternion);
      if (st.lastYaw === null) (st.lastYaw = camEul.y), (st.lastPitch = camEul.x);
      let dy = camEul.y - st.lastYaw;
      if (dy > Math.PI) dy -= Math.PI * 2;
      if (dy < -Math.PI) dy += Math.PI * 2;
      const dp = camEul.x - st.lastPitch;
      st.lastYaw = camEul.y;
      st.lastPitch = camEul.x;
      const inv = dt > 0 ? 1 / dt : 0;
      const lagK = 1 - a * 0.75;
      const target = lagT.set(THREE.MathUtils.clamp(-dp * inv * 0.03, -0.09, 0.09), THREE.MathUtils.clamp(-dy * inv * 0.035, -0.11, 0.11), THREE.MathUtils.clamp(dy * inv * 0.02, -0.06, 0.06)).multiplyScalar(lagK);
      lagR.lerp(target, 1 - Math.exp(-dt / 0.06));
      spring(kickP, kickPV, ZERO, dt, 4.2);
      spring(kickR, kickRV, ZERO, dt, 3.4);

      // ---- the body's motion in the hands: setting off leaves the rifle behind,
      // stopping throws it forward, a strafe swings it out and rolls it; it overshoots and settles
      const aimK = 1 - a * 0.7;
      if (motion) {
        inW.set(-motion.side * 0.009, -Math.abs(motion.fwd) * 0.0025 - Math.abs(motion.side) * 0.0015, motion.fwd * 0.005).multiplyScalar(aimK);
        inW.z += -motion.accel * 0.0016 * aimK;
        inWR.set(motion.accel * 0.004 * aimK, 0, motion.side * 0.028 * aimK);
      } else inW.set(0, 0, 0), inWR.set(0, 0, 0);
      wobble(inertP, inertPV, inW, dt, 2.1, 0.45);
      wobble(inertR, inertRV, inWR, dt, 1.8, 0.5);
      // ---- coming up into the hands
      st.draw = Math.min(1, st.draw + dt / 0.75);
      const dr = 1 - ease(st.draw);

      // ---- the carry: hip to sight, sprint, stride, breath
      const P = carry, S = POSE.sprint;
      const Q = aimQ;
      Q.pos.lerpVectors(POSE.aim.pos, POSE.holo.pos, fk);
      const pos = posT.lerpVectors(P.pos, Q.pos, a);
      let pitch = P.pitch + (Q.pitch - P.pitch) * a, yaw = P.yaw + (Q.yaw - P.yaw) * a, roll = P.roll + (Q.roll - P.roll) * a;
      const sp = ease(st.sprint);
      pos.lerp(S.pos, sp);
      pitch += (S.pitch - pitch) * sp;
      yaw += (S.yaw - yaw) * sp;
      roll += (S.roll - roll) * sp;
      const move = Math.min(1, speed / 2.3);
      const amp = move * (1 - a * 0.8) * (1 + sp * 0.8) * st.sway;
      // running: the rifle is carried across the chest and pumps with the arms,
      // a beat each step (the hands swing it across and back once a stride)
      if (sp > 0.01) {
        const pump = Math.sin(phase * 0.5) * sp * st.sway;
        const beat = Math.abs(Math.sin(phase * 0.5)) * sp * st.sway;
        pos.x += pump * 0.022;
        pos.y += beat * 0.016 - 0.008 * sp;
        pos.z += -beat * 0.012;
        yaw += pump * 0.09;
        roll += pump * 0.12;
        pitch += beat * 0.05;
      }
      // crouched: lower, closer, canted a little; steadier at the sight
      if (st.crouch > 0.001) {
        const c = st.crouch * (1 - a);
        pos.y -= 0.012 * c;
        pos.z += 0.015 * c;
        roll -= 0.06 * c;
        pitch += 0.03 * c;
      }
      // a figure of eight: across once a stride, up and down twice; each footfall lands
      pos.x += Math.sin(phase * 0.5) * 0.009 * amp;
      pos.y += -Math.abs(Math.cos(phase * 0.5)) * 0.011 * amp + 0.004 * amp;
      const land = Math.pow(Math.max(0, -Math.cos(phase)), 6) * amp;
      pos.y -= land * 0.005;
      pitch -= land * 0.012;
      roll += Math.sin(phase * 0.5) * 0.025 * amp;
      yaw += Math.sin(phase * 0.5) * 0.012 * amp;
      // leaning into a strafe
      roll += -strafe * 0.05 * (1 - a * 0.7);
      // breath: slow, small, steadier at the sight
      const br = (1 - a * 0.75) * (1 - move);
      pitch += Math.sin(st.breath * 1.3) * 0.006 * br + Math.sin(st.breath * 0.47) * 0.003;
      yaw += Math.sin(st.breath * 0.9 + 1.3) * 0.004 * br;
      pos.y += Math.sin(st.breath * 1.3) * 0.0015 * br;
      // the kick and the lag (the rifle's weight: it turns late and slides aside as it does)
      pos.addScaledVector(kickP, 0.075);
      pitch += kickR.x * 0.06 + lagR.x;
      yaw += kickR.y * 0.03 + lagR.y;
      roll += kickR.z * 0.03 + lagR.z;
      pos.x += lagR.y * 0.09 * (1 - a * 0.8);
      pos.y += lagR.x * 0.07 * (1 - a * 0.8);
      // the body's motion
      pos.add(inertP);
      pitch += inertR.x;
      roll += inertR.z;
      // idle: the hands are never quite still
      const idle = (1 - move) * (1 - a * 0.8);
      pos.x += (Math.sin(st.t * 0.61) * 0.6 + Math.sin(st.t * 1.37 + 2) * 0.4) * 0.0018 * idle;
      roll += Math.sin(st.t * 0.43 + 1) * 0.006 * idle;
      // drawn: up from below the frame, turned in, then settled
      pos.y -= dr * 0.2;
      pos.x += dr * 0.04;
      pitch -= dr * 0.7;
      roll += dr * 0.6;
      yaw += dr * 0.3;

      // ---- the reload: the rifle rolls to show the well to the left hand
      let magShow = true, spareShow = false;
      const left = hand;
      if (st.reload >= 0) {
        st.reload += dt;
        const u = st.reload, R = st.plan;
        // in with a small overshoot (the wrists roll it past and back), out eased
        const ti = seg(u, 0, 0.34);
        const tipIn = ti < 1 ? 1 - Math.pow(1 - ti, 3) * (1 + 2.2 * ti) + Math.sin(Math.PI * ti) * 0.06 : 1;
        const tip = Math.min(1.08, tipIn) * (1 - ease(seg(u, R.T - 0.5, R.T)));
        // up into view, rolled onto its right side, muzzle high: the well and the left hand in sight
        pos.x += RT.x * tip;
        pos.y += RT.y * tip;
        pos.z += RT.z * tip;
        roll += RT.roll * tip;
        pitch += RT.pitch * tip;
        yaw += RT.yaw * tip;
        // the seat: a shove up the well, the rifle answers
        const shove = Math.max(0, 1 - Math.abs(u - R.seat) / 0.06);
        pos.y += 0.006 * shove;
        const slap = R.slap > 0 ? Math.max(0, 1 - Math.abs(u - R.slap) / 0.05) : 0;
        pos.x += 0.006 * slap;
        roll += -0.05 * slap;
        const fire = (name, at) => {
          if (st.stage < at.i && u >= at.t) {
            st.stage = at.i;
            events?.(name);
            if (name === "release") dropMagazine();
            // the rifle answers the hands: lighter as the magazine falls, a jolt
            // up the well as the new one seats, a knock sideways at the bolt catch
            if (name === "release") (kickPV.y += 0.25), (kickRV.z += 0.5);
            if (name === "seat") (kickPV.y += 0.7), (kickRV.x += 1.1), (kickRV.z -= 0.4);
            if (name === "slap") (kickPV.x += 0.45), (kickRV.z -= 1.2), (kickRV.y += 0.4);
            if (name === "seat") rifle.userData.round.visible = true;
            if (name === "slap" || (name === "seat" && !st.empty)) st.boltT = st.empty ? 0.5 : st.boltT;
            if (name === "slap") (st.empty = false), (st.bolt = 0);
          }
        };
        fire("release", { i: 1, t: R.release });
        fire("pouch", { i: 2, t: R.pouch });
        fire("seat", { i: 3, t: R.seat });
        if (R.slap > 0) fire("slap", { i: 4, t: R.slap });
        magShow = u >= R.seat || u < R.release;
        if (u >= R.T) {
          st.reload = -1;
          events?.("done");
        }
      }

      // ---- a look at the rifle (cut short by the sight, a run, a reload)
      if (st.inspect >= 0) {
        st.inspect += dt;
        if (st.inspect >= INSPECT_T || a > 0.15 || sp > 0.3 || st.reload >= 0) st.inspect = -1;
        else {
          const K = inspectAt(st.inspect, inspK);
          pos.x += K[0];
          pos.y += K[1];
          pos.z += K[2];
          pitch += K[3];
          yaw += K[4];
          roll += K[5];
        }
      }
      // ---- empty, nothing in reserve: the muzzle hangs toward the ground
      st.lowered += ((st.lowWant || 0) * (1 - a) - st.lowered) * (1 - Math.exp(-dt / 0.35));
      if (st.lowered > 0.001) {
        const L = st.lowered;
        pos.y -= 0.025 * L;
        pos.z += 0.02 * L;
        pitch -= 0.3 * L;
        yaw += 0.18 * L;
        roll -= 0.12 * L;
      }
      st.dry = Math.max(0, st.dry - dt * 6);
      pitch += st.dry * st.dry * 0.012;

      eul.set(pitch, yaw, roll);
      q.setFromEuler(eul);
      rifle.position.copy(pos);
      rifle.quaternion.copy(q);
      rifle.updateMatrix();
      rm.copy(rifle.matrix);
      toRifle.copy(rm).invert();

      // ---- the rifle's own parts
      // the bolt carrier: back and home in a shot's cycle; held back on an empty magazine
      st.boltT = Math.min(1, st.boltT + dt / 0.075);
      const cyc = st.boltT < 0.4 ? st.boltT / 0.4 : st.boltT < 1 ? 1 - (st.boltT - 0.4) / 0.6 : 0;
      st.bolt = st.empty && st.boltT >= 0.4 ? 1 : cyc;
      rifle.userData.bolt.position.z = 0.068 * st.bolt;
      st.trigger = Math.max(0, st.trigger - dt / 0.06);
      rifle.userData.trigger.rotation.x = -0.25 * st.trigger;
      if (st.dustOpen > 0) st.dustOpen = Math.min(1, st.dustOpen + dt / 0.05);
      rifle.userData.dust.rotation.z = -1.9 * ease(st.dustOpen);
      // (shown for at least the frame it was fired in, however long that frame)
      flash.update(st.flashT);
      st.flashShown = st.flashT;
      st.flashT = Math.max(0, st.flashT - dt);

      // ---- the arms
      const sh = shoulder.lerpVectors(carry.sh, SHOULDERS.aim, a);
      sh.y += -0.03 * sp;
      arms.place(sh);
      // right hand on the grip, the finger pressing as the shot breaks
      hand.multiplyMatrices(rm, grip.R);
      arms.solve("R", hand, POLE_R, arms.blendPose(arms.poses.R, arms.poses.Rfire, st.trigger));
      // left hand: on the handguard, or wherever the reload has it
      if (st.reload >= 0) {
        spareShow = reloadPose(st.reload, mC, magM);
        left.multiplyMatrices(rm, mC);
        const onMag = st.reload > st.plan.release - 0.1 && st.reload < st.plan.seat + 0.05;
        arms.solve("L", left, POLE_L, onMag ? arms.poses.Lmag : arms.poses.L);
        if (spareShow) {
          tmpM.multiplyMatrices(rm, magM);
          tmpM.decompose(spare.position, spare.quaternion, spare.scale);
        }
      } else {
        left.multiplyMatrices(rm, grip.L);
        arms.solve("L", left, POLE_L, arms.poses.L);
      }
      rifle.userData.mag.visible = magShow;
      spare.visible = spareShow;

      // ---- a dropped magazine, falling out of sight
      if (dropT >= 0) {
        dropT += dt;
        dropV.y -= 9.8 * dt;
        falling.position.addScaledVector(dropV, dt);
        falling.rotateOnAxis(dropW.clone().normalize(), dropW.length() * dt);
        if (dropT > 0.32) {
          // out of sight below: it carries on in the world
          falling.visible = false;
          dropT = -1;
          falling.updateMatrixWorld(true);
          fx?.dropMagazine(falling.matrixWorld, dropV.clone().transformDirection(camera.matrixWorld).multiplyScalar(dropV.length()), falling.userData.round.visible);
        }
      }
    },
  };

  function dropMagazine() {
    rifle.updateMatrixWorld(true);
    const mag = rifle.userData.mag;
    mag.updateMatrixWorld(true);
    tmpM.copy(root.matrixWorld).invert().multiply(mag.matrixWorld);
    tmpM.decompose(falling.position, falling.quaternion, falling.scale);
    falling.visible = true;
    falling.userData.round.visible = rifle.userData.round.visible; // a tactical reload drops a magazine with rounds left
    // it falls out of the well, turning a little
    dropV.set(-0.15, -0.9, 0.2).applyQuaternion(rifle.quaternion);
    dropW.set(2 + Math.random(), (Math.random() - 0.5) * 2, 1.5);
    dropT = 0;
  }
  return api;
}

// ---------------------------------------------------------------- the suppressor's flash
// A suppressor keeps most of the fire inside: what shows is a small, short
// star at its end, a hot glow in its ports, and the first shot after a pause
// "pops" bigger (the oxygen in the cans burns).
export function suppressedFlash(mats) {
  const g = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.09, 0.09), mats.flashStar);
  const star2 = star.clone();
  star2.rotation.z = 0.9;
  const side = new THREE.PlaneGeometry(0.035, 0.11).rotateX(-Math.PI / 2).translate(0, 0, -0.05);
  const s1 = new THREE.Mesh(side, mats.flashSide), s2 = new THREE.Mesh(side, mats.flashSide);
  s2.rotation.z = Math.PI / 2;
  g.add(star, star2, s1, s2);
  for (const c of g.children) c.frustumCulled = false;
  g.visible = false;
  let pop = 1;
  return Object.assign(g, {
    shot(first) {
      pop = first ? 1.9 : 0.85 + Math.random() * 0.35;
      g.rotation.z = Math.random() * 6.28;
      g.scale.set(pop, pop, pop * (0.8 + Math.random() * 0.5));
    },
    update(t) {
      g.visible = t > 0;
      if (t > 0) {
        const k = t / 0.05;
        g.scale.setScalar(pop * (0.6 + 0.4 * k));
      }
    },
  });
}
