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
import { createFirstPersonArms, GRIP, handFrame, pose as curlPose } from "./soldiermodel.js";
import { WEAPON, createGun, createGunMagazine, weaponProto } from "./weapons.js";
import { makeCollider, solveGrasp, reachPoint, posedPoints, makePointCollider, bothColliders } from "./grasp.js";
import { makeGrenade } from "./grenades.js";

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
// ---- a grenade thrown in the right hand (game.js: its THROW_T and RELEASE_T). The gun drops
// away in the left; the right hand leaves the grip, takes the grenade from the vest, shows it,
// draws back beside the head and throws overhand, the arm following through across the body.
// Keys in the camera's space: [t, where (the hand), its fingers, its palm].
/** A pump gun's stroke after a shot (s): starts as the kick settles, back, held a beat, home. */
export const PUMP = { start: 0.14, back: 0.29, hold: 0.33, home: 0.47, T: 0.52 };
export const THROW = { T: 1.1, release: 0.616 };
const THROW_KEYS = [
  [0.14, V(0.17, -0.37, -0.2), V(-0.1, -1, -0.25), V(-1, 0, 0.1)],
  [0.3, V(0.09, -0.11, -0.3), V(-0.3, 0.5, -1), V(-1, 0.35, 0.1)],
  [0.5, V(0.17, 0.01, -0.14), V(0.1, 1, 0.3), V(-0.35, 0.1, -1)],
  [THROW.release, V(0.08, -0.02, -0.47), V(-0.05, 0.3, -1), V(0, -1, -0.25)],
  [0.8, V(-0.03, -0.27, -0.36), V(-0.35, -0.6, -0.75), V(-0.55, -0.15, 0.45)],
].map(([t, p, f, n]) => ({ t, m: handFrame(f, n, p) }));
const POLE_THROW = V(0.9, -0.35, 0.5);
// the fingers round a grenade
const BALL = curlPose({ fingers: [[1.0, 1.15, 0.8], [1.05, 1.2, 0.85], [1.1, 1.2, 0.85], [1.15, 1.2, 0.8]], thumb: [0.55, 0.5, 0.4], roll: 0.55 });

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
// a pistol: the magazine drops out of the grip, a new one comes up from the
// belt and is thumbed home with the heel of the hand; empty, the slide is racked overhand
const RELOAD_P = {
  tac: { T: 1.55, release: 0.22, pouch: 0.5, seat: 1.02, back: 1.2, slap: -1 },
  dry: { T: 1.95, release: 0.22, pouch: 0.5, seat: 1.02, back: 1.62, slap: 1.32 },
};
// a shotgun: shell by shell into the loading port, each one pushed up the tube
// with the thumb; empty, the bolt handle is pulled back and let go
const SHELL = { first: 0.38, each: 0.52, rack: 0.55, out: 0.3 };
// the gun's turn and shift in a pistol's and a shotgun's reload (as RT)
const RT_P = { x: -0.025, y: 0.04, z: 0.06, roll: -0.25, pitch: 0.3, yaw: 0.25 };
const RT_S = { x: -0.04, y: 0.05, z: -0.02, roll: -0.75, pitch: 0.12, yaw: 0.3 };
// The carries of a pistol: held out in both hands below the line of sight,
// and at a run close in to the chest, muzzle down
const PISTOL = {
  hip: { pos: V(0.075, -0.085, -0.41), yaw: 0.07, pitch: 0.06, roll: -0.05, sh: V(0.0, -0.11, 0.06) },
  // at the sight the arms push out (isosceles): the shoulders come forward
  aimSh: V(0.0, -0.12, -0.03),
  sprint: { pos: V(0.05, -0.17, -0.25), yaw: 0.3, pitch: -0.85, roll: 0.25 },
};
// how far the eye sits behind the rear sight, by sight
const RELIEF = { aperture: 0.075, ghost: 0.1, notch: 0.3, glock: 0.47, "3dot": 0.47, square: 0.47 };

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

// the AR-15's grip and handguard, where PLANNED's hands are: another gun's hands start
// from them, carried to its own grip and handguard
const AR_GRIP = RIFLE.grip, AR_SUPPORT = V(0, -0.045, -0.264);
// the sight picture through iron sights: a small zoom, as the eye leans into the stock
const IRON_MAG = { rifle: 1.3, shotgun: 1.22, pistol: 1.15 };
const vmFovFor = (mag) => THREE.MathUtils.radToDeg(2 * Math.atan(Math.tan(THREE.MathUtils.degToRad(VM_FOV_HIP / 2)) / mag));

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

export function createViewmodel({ camera, mats, fx = null, weapon = "ar15" }) {
  const cam = new THREE.PerspectiveCamera(VM_FOV_HIP, camera.aspect, 0.02, 20);
  cam.layers.set(VM_LAYER);
  camera.add(cam);
  const root = new THREE.Group();
  root.name = "viewmodel";
  camera.add(root);

  const arms = createFirstPersonArms(mats);
  root.add(arms.group);
  // ---- the guns the hands can hold (weapons.js), one kit each, built when first
  // drawn: the gun, the magazine the left hand brings (spare), the one that
  // drops (falling), the muzzle's flash, and the grips solved on its mesh.
  // K is the one in the hands; rifle, spare, falling, flash, grip and magHome are its.
  const kits = new Map();
  let K = null, rifle = null, spare = null, falling = null, flash = null, grip = null, magHome = null;
  const setLayer = () => root.traverse((o) => o.layers.set(VM_LAYER));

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
    rack: 0, // a pistol's slide or a bolt handle pulled by hand, 0..1
    pumpT: -1, // a pump gun's forend worked after a shot (s), -1 at rest
    pump: 0, // how far back it is, 0..1
    tip: 0, // how far the gun is turned for the reload
    cancel: -1, // s since a reload was cut short, -1 when not
    cancelTip: 0,
    outFrom: new THREE.Matrix4(),
    pending: null, // the gun coming next (a switch), null when not
    holster: 0,
    throwT: -1, // s into a grenade's throw (THROW), -1 when not
    throwKind: "frag",
  };
  // the grenades the right hand shows (one of each kind, made when first thrown)
  const nadesHeld = {};
  const nadeHeld = (kind) => {
    if (!nadesHeld[kind]) {
      const g = makeGrenade(kind, mats);
      g.traverse((o) => {
        o.layers.set(VM_LAYER);
        o.castShadow = false;
        o.frustumCulled = false;
      });
      g.visible = false;
      root.add(g);
      nadesHeld[kind] = g;
    }
    return nadesHeld[kind];
  };
  const thrA = new THREE.Matrix4(), thrB = new THREE.Matrix4(), thrPole = V(0, 0, 0);
  /** The right hand's place in the throw at t (from `from`, the grip, and back to it). */
  const throwHand = (t, from, out) => {
    const keys = [{ t: 0, m: from }, ...THROW_KEYS, { t: THROW.T, m: from }];
    let i = 0;
    while (i < keys.length - 2 && t > keys[i + 1].t) i++;
    const a = keys[i], b = keys[i + 1];
    let u = Math.min(1, Math.max(0, (t - a.t) / (b.t - a.t)));
    // the throw itself fast and late, the rest eased
    u = b.t === THROW.release ? u * u * u : ease(u);
    return mix(a.m, b.m, u, out);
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
  const pumpV = V(0, 0, 0);
  const rm = new THREE.Matrix4(), hand = new THREE.Matrix4(), tmpM = new THREE.Matrix4(), magM = new THREE.Matrix4();
  const pA = V(0, 0, 0), qA = new THREE.Quaternion(), sA = V(1, 1, 1), pB = V(0, 0, 0), qB = new THREE.Quaternion(), sB = V(1, 1, 1);
  const shoulder = V(0, 0, 0);

  // ---- the magazine's path and the hand on it, in the rifle's space
  const magAt = (dy, dz, tilt, out) => {
    // dy, dz: down and forward of home (along the well's slant); tilt: rocked forward about the mag's centre
    const c = K.magCenter, a = K.magAxis;
    return out.compose(V(c.x, c.y - dy * a.y - dz * 0, c.z - dy * a.z - dz), new THREE.Quaternion().setFromEuler(new THREE.Euler(tilt, 0, 0.0)), V(1, 1, 1));
  };
  // the left hand round a magazine: palm on its left side, index along its front, thumb on its back
  const HAND_ON_MAG = handFrame(V(0.15, -0.35, -0.92), V(1, 0.05, 0.15), V(-0.046, 0.02, 0.05));
  // where a new magazine comes from: the vest, low and left, out of sight
  const POUCH = new THREE.Matrix4().compose(V(-0.16, -0.36, 0.12), new THREE.Quaternion().setFromEuler(new THREE.Euler(0.5, 0.3, 0.4)), V(1, 1, 1));
  // the palm that hits the bolt catch on the left of the receiver (each gun's, kit.slap)
  const SLAP = handFrame(V(0.15, 0.25, -0.95), V(1, 0.1, 0), V(-0.062, -0.03, 0.09));
  // a pistol's slide racked overhand: the palm over its top, fingers down its right side
  const RACK = (P) => handFrame(V(0.55, -0.35, -0.2), V(0.15, -1, 0.1), V(-0.045, P.rear.y + 0.05, P.rear.z - 0.015));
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

  // ---- the grips, solved against the gun's own mesh: palms on the metal, fingers closed round it
  function solveGrips(kit) {
    const t0 = performance.now();
    const gun = kit.gun;
    gun.position.set(0, 0, 0);
    gun.quaternion.identity();
    gun.updateMatrixWorld(true);
    const toR = gun.matrixWorld.clone().invert();
    const skip = new Set();
    kit.flash.traverse((o) => skip.add(o));
    kit.gun.userData.sights?.traverse((o) => skip.add(o));
    const meshes = [];
    gun.traverse((o) => o.isMesh && !skip.has(o) && !o.material.isShaderMaterial && meshes.push(o));
    const F = startFrames(kit);
    // (the frames were placed for the soldier's gloves: these hands' knuckles go where those were)
    for (const [k, side] of [["R", "R"], ["L", "L"], ["mag", "L"]]) {
      const d = arms.knuckleShift(side, kit.scale);
      F[k] = F[k].clone().multiply(M().makeTranslation(d.x, d.y, d.z));
    }
    const at = (m) => V(0, 0, 0).setFromMatrixPosition(m);
    const col = makeCollider(meshes, toR, [at(F.R), at(F.L), at(F.mag)], 0.17);
    // (the hands as large as the gun is drawn: the two in true proportion)
    const { R: sR, L: sL } = arms.shapesAt(kit.scale);
    // right: round the grip, thumb over it, the trigger finger through the guard onto the trigger's face
    const tr = kit.def.trig, sc = kit.scale, bz = kit.def.carryZ || 0;
    const guard = kit.ar ? null : tr ? { face: V(0, tr[0] * sc, tr[1] * sc + bz), under: tr[2] * sc, blade: [(tr[1] - 0.012) * sc + bz, (tr[1] - 0.0075) * sc + bz] } : triggerFace(col, sc);
    if (!kit.ar) F.R = gripFrame(kit, col, sR, guard);
    // (on a grip found on the metal, only the palm under the knuckles seats it: its heel and the
    // thumb's root wrap the backstrap, as a hand's soft palm does, where a flat one would stand off it)
    const kRow = sR.chains[1].b[0].y - 0.03 * kit.scale;
    const tf = kit.ar ? arTrigger(gun, toR) : guard.face;
    // the grip, and the trigger finger onto the trigger: it may turn up toward the thumb at its
    // knuckle (a rifle's trigger sits high in a tall guard, over the knuckle)
    const R = solveGrasp(sR, F.R, col, { fingers: ["close", "close", "close", "close", "close"], palm: kit.ar ? undefined : sR.palm.filter((q) => q.y > kRow) });
    const idx = reachPoint(sR, R.frame, 0, tf, col, { splay: [-0.85, 0.25] });
    R.fingers[0] = idx.ang;
    R.splay[0] = idx.splay;
    R.trigger = { at: tf, miss: idx.miss };
    // the thumb round the back of the grip to its left side, by the trigger finger's knuckle (a pistol's: on the frame)
    if (!kit.ar) {
      const k0 = sR.chains[0].b[0].clone().applyMatrix4(R.frame), gf = gripFrame.last;
      const pt = V(-(gf.w + 0.009 * kit.scale), k0.y + (kit.kind === "pistol" ? 0.014 : 0.004) * kit.scale, k0.z - 0.004 * kit.scale);
      const th = reachPoint(sR, R.frame, 4, pt, col);
      R.thumb = th.ang;
      R.splay[4] = th.splay;
      R.thumbMiss = th.miss;
    }
    // firing: the same finger pressing back (the trigger goes with it)
    const Rf = { ...R, fingers: [R.fingers[0].map((a, k) => a + [0.05, 0.12, 0.08][k]), ...R.fingers.slice(1)] };
    // left: under the handguard; a pistol's wraps the right hand (no metal to close on: a fixed clasp)
    let L;
    if (kit.kind === "pistol") {
      // a pistol's support hand closes over the right hand's fingers (they are its metal), the heel of
      // its palm on the grip's left panel, the thumb forward along the frame under the right one's
      const both = bothColliders(col, makePointCollider(posedPoints(sR, R), 0.0035 * kit.scale));
      const gf = gripFrame.last, sc = kit.scale;
      // its knuckles at the grip's left front, outside the right hand's fingertips, in a row down the
      // grip; its fingers forward from there, to wrap round in front of the right hand's
      const fr = handFrame(V(0.2, -0.12, -1).normalize(), V(1, 0.05, 0.25).normalize(), V(0, 0, 0));
      const kL = sL.chains[1].b[0].clone().applyMatrix4(fr);
      const dzL = Math.max(...sL.palm.filter((q) => q.y > sL.chains[1].b[0].y - 0.03 * sc).map((q) => q.z));
      const KL = V(-(gf.w + 0.012 * sc + 0.8 * dzL), gf.yK - 0.004 * sc, (gf.hi ? gf.hi.f : kit.P.grip.z) - 0.004 * sc);
      fr.setPosition(KL.sub(kL));
      L = solveGrasp(sL, fr, both, { fingers: ["close", "close", "close", "close", [0.2, 0.2, 0.15]] });
      const th = reachPoint(sL, L.frame, 4, V(-(gf.w + 0.011 * kit.scale), tf.y + 0.02 * kit.scale, tf.z - 0.03 * kit.scale), both);
      L.thumb = th.ang;
      L.splay[4] = th.splay;
    } else L = solveGrasp(sL, F.L, col);
    const Lm = solveGrasp(sL, F.mag, col);
    const pose = (base, g) => ({ ...base, fingers: g.fingers, thumb: g.thumb, splay: g.splay ?? base.splay });
    kit.poses = { R: pose(arms.poses.R, R), Rfire: pose(arms.poses.Rfire, Rf), L: pose(arms.poses.L, L), Lmag: pose(arms.poses.Lmag, Lm) };
    return { R: R.frame, L: L.frame, mag: M().copy(kit.magHome).invert().multiply(Lm.frame), info: { col, F, gf: gripFrame.last, onMag: F.mag, ms: performance.now() - t0, tris: col.count, gaps: [R.gap, L.gap, Lm.gap], R, Rf, L, Lm } };
  }
  /**
   * The trigger and its guard, found on the gun's own metal. Weapon space puts
   * the trigger at z 0 under the bore. The collider knows surfaces, not insides
   * (a part is its faces), so: looking down the gun's middle a little in front
   * of the trigger, the first surface under the bore is the frame's underside
   * (the guard's opening starts there), the next the guard bar's inside, the
   * next its underside. Across the opening at mid height, from the front, the
   * first faces met are the trigger blade's; its back face is where the pad goes.
   */
  function triggerFace(col, sc) {
    const p = V(0, 0, -0.01 * sc);
    const hits = [];
    let on = false;
    for (let y = -0.004; y > -0.14 * sc && hits.length < 6; y -= 0.0005) {
      p.y = y;
      const s = col.dist(p) < 0.0012;
      if (s && !on) hits.push(y);
      on = s;
    }
    // (past the bore and the slide's faces: the opening is the tallest gap among the first few)
    let top = -0.02 * sc, bottom = -0.05 * sc, under = bottom - 0.006 * sc, best = 0;
    for (let i = 0; i + 1 < hits.length; i++) {
      const gap = hits[i] - hits[i + 1];
      if (gap > best && gap > 0.012 * sc) (best = gap), (top = hits[i]), (bottom = hits[i + 1]), (under = hits[i + 2] !== undefined && bottom - hits[i + 2] < 0.014 * sc ? hits[i + 2] : bottom - 0.006 * sc);
    }
    const y = top + (bottom - top) * 0.55;
    let front = null, back = null;
    p.set(0, y, -0.006 * sc);
    for (let z = -0.006 * sc; z < 0.04 * sc; z += 0.0004) {
      p.z = z;
      const s = col.dist(p) < 0.0012;
      if (s) (front ??= z), (back = z);
      else if (front !== null) break;
    }
    if (front === null) (front = 0), (back = 0.004 * sc);
    // (the pad's middle a finger's half-width behind the blade)
    return { face: V(0, y, back + 0.0075 * sc), top, bottom, under, blade: [front, back] };
  }
  /**
   * The right hand on the grip, found on the gun's own metal: the knuckles in
   * a row up the grip's slant (the grip in the hand as a handle is, across the
   * palm), the middle finger's knuckle at the front strap's right corner just
   * under the guard, the palm against the right side. solveGrasp seats it.
   */
  function gripFrame(kit, col, shape, guard) {
    const sc = kit.scale, G = kit.P.grip;
    const p = V(0, 0, 0);
    // the grip's section at a height: its front and back (down the middle)
    // (the collider knows surfaces, not insides: a section's ends are its outermost surfaces)
    const section = (y) => {
      p.set(0, y, G.z);
      let f = null, b = null;
      for (let z = guard.blade[1] + 0.006 * sc; z < G.z + 0.07 * sc; z += 0.0007) if (((p.z = z), col.dist(p) < 0.0012)) (f ??= z), (b = z);
      return f === null ? null : { f, b, c: (f + b) / 2 };
    };
    const yK = guard.under - (kit.kind === "pistol" ? 0.01 : 0.016) * sc; // (the middle finger's knuckle a finger's half-width under the guard)
    const hi = section(yK), lo = section(yK - 0.035 * sc);
    const g = hi && lo ? V(0, -0.035 * sc, lo.c - hi.c).normalize() : V(0, -0.94, 0.34);
    // the grip's half width, at the knuckles' height
    let w = 0.014 * sc;
    if (hi) {
      p.set(0, yK, hi.c);
      for (let x = 0.05 * sc; x > 0; x -= 0.0005) if (((p.x = x), col.dist(p) < 0.0012)) { w = x; break; }
    }
    // the metacarpals in line with the forearm (the wrist straight): toward the target more than
    // square to the grip, so the grip lies across the palm on the slant, as a hand holds one
    const fingers = V(1, 0, 0).cross(g).normalize().lerp(V(0, -0.08, -1).normalize(), kit.kind === "pistol" ? 0.8 : 0.35).normalize();
    const fr = handFrame(fingers, V(-1, 0, 0), V(0, 0, 0));
    // (the knuckles stand off the grip's side by the palm's thickness under them)
    const kRow = shape.chains[1].b[0].y - 0.03 * sc;
    const dz = Math.max(...shape.palm.filter((q) => q.y > kRow).map((q) => q.z));
    const K = V(w + 0.6 * dz, yK, (hi ? hi.f : G.z - 0.02 * sc) + 0.006 * sc);
    const k0 = shape.chains[1].b[0].clone().applyMatrix4(fr);
    gripFrame.last = { yK, hi, lo, w, K: K.clone(), g, guard };
    return fr.setPosition(K.sub(k0));
  }
  /** The AR-15's: its own trigger part, the pad on its back face. */
  function arTrigger(gun, toR) {
    const box = new THREE.Box3();
    gun.userData.trigger.traverse((o) => o.isMesh && box.union(new THREE.Box3().setFromObject(o).applyMatrix4(toR)));
    return V(0.003, box.max.y + (box.min.y - box.max.y) * 0.55, box.max.z + 0.003);
  }
  /** Where the hands start before they are seated: the AR-15's planned grips, carried to the gun's own grip and handguard. */
  function startFrames(kit) {
    const R0 = M().fromArray(PLANNED.R), L0 = M().fromArray(PLANNED.L), mag0 = M().fromArray(PLANNED.mag);
    if (kit.ar) return { R: R0, L: L0, mag: mag0 };
    const P = kit.P, adj = kit.def.hands || {};
    const shift = (m, d) => (m.elements[12] += d.x, m.elements[13] += d.y, m.elements[14] += d.z, m);
    const o = (v, a) => (a ? v.add(V(...a)) : v);
    let R, L;
    if (kit.kind === "pistol") {
      // a pistol's: high on the grip, the backstrap in the web of the hand, the
      // forearm in line with the bore behind it (the wrist a hand's width back),
      // the knuckles round the front strap
      R = handFrame(V(-0.12, -0.5, -0.86), V(-0.9, -0.05, -0.42), o(P.grip.clone().add(V(0.018, 0.05, 0.08)), adj.R));
      // the support hand: the heel of its palm in the gap the right hand leaves on
      // the left of the grip, its fingers over the right hand's, thumb forward along the frame
      // (thumbs forward: the support hand's metacarpals nearly level, pointing at
      // the target, its knuckles at the front strap under the trigger guard; its
      // wrist cocked down behind the left grip panel, the forearm rising to it)
      L = handFrame(V(0.15, -0.28, -0.95), V(0.95, 0.15, 0.1), o(P.grip.clone().add(V(-0.047, 0.045, 0.06)), adj.L));
    } else R = shift(R0.clone(), P.grip.clone().sub(AR_GRIP).add(V(...(adj.R || [0, 0, 0]))));
    if (kit.kind === "pistol") {
    } else L = shift(L0.clone(), P.support.clone().sub(AR_SUPPORT).add(V(...(adj.L || [0, 0, 0]))));
    // the hand round the magazine: as on the AR-15's, carried to this magazine
    const arMag = rifleModel().magCenter;
    const mag = shift(mag0.clone(), kit.magCenter.clone().sub(arMag));
    return { R, L, mag };
  }

  // ---- a kit: everything the hands need of one gun
  const shellMat = (() => {
    const red = new THREE.MeshStandardMaterial({ color: 0x8a1712, roughness: 0.5, metalness: 0 });
    const brass = new THREE.MeshStandardMaterial({ color: 0xb08a3e, roughness: 0.3, metalness: 1 });
    return { red: mats.adopt ? mats.adopt(red) : red, brass: mats.adopt ? mats.adopt(brass) : brass };
  })();
  /** A 12-gauge shell, along y, the brass base at the bottom (in the left hand's fingers). */
  function shellMesh() {
    const g = new THREE.Group();
    const hull = new THREE.Mesh(new THREE.CylinderGeometry(0.0103, 0.0103, 0.054, 16).translate(0, 0.031, 0), shellMat.red);
    const base = new THREE.Mesh(new THREE.CylinderGeometry(0.0108, 0.0108, 0.012, 16).translate(0, 0.002, 0), shellMat.brass);
    g.add(hull, base);
    return g;
  }
  function buildKit(id) {
    if (kits.has(id)) return kits.get(id);
    const def = WEAPON[id], ar = id === "ar15";
    const kit = { id, def, ar, kind: def.kind };
    if (ar) {
      kit.gun = createRifle(mats, { scope: true, suppressor: true, camo: true });
      kit.spare = createMagazine(mats);
      kit.falling = createMagazine(mats);
      kit.flash = suppressedFlash(mats);
      kit.P = { grip: RIFLE.grip, support: AR_SUPPORT, muzzle: RIFLE.muzzle };
      kit.magCenter = rifleModel().magCenter.clone();
      kit.magAxis = V(0, 1, 0);
      kit.slap = SLAP;
      kit.travel = 0.068;
      kit.scale = 1;
    } else {
      const pr = weaponProto(id);
      // In the hands the gun is drawn at the arms' own scale: the arms are a
      // body's a quarter larger than life (a camera on the chest sees them
      // further off than eyes would), so a gun at its true size would look a
      // toy in those hands (the gloves are 0.14 m wrist to knuckles, a hand's
      // 0.10). kit space: metres at that scale.
      const sc = (kit.scale = def.fpScale ?? (def.kind === "pistol" ? 1.4 : 1.18));
      const inner = createGun(id, mats);
      inner.scale.setScalar(sc);
      kit.gun = new THREE.Group();
      kit.gun.name = id;
      kit.gun.add(inner);
      kit.gun.userData = inner.userData;
      // a long gun sits further back in the hands (the stock past the shoulder, the
      // forend where the left arm reaches): its parts all go back with it
      const back = V(0, 0, def.carryZ || 0);
      inner.position.copy(back);
      kit.P = Object.fromEntries(Object.entries(pr.P).map(([k, v]) => [k, v.isVector3 ? v.clone().multiplyScalar(sc).add(back) : v]));
      kit.magCenter = pr.magCenter.clone().multiplyScalar(sc).add(back);
      const sl = THREE.MathUtils.degToRad(def.magSlant || 0);
      kit.magAxis = V(0, Math.cos(sl), -Math.sin(sl));
      const shotgun = def.kind === "shotgun";
      kit.spare = shotgun ? shellMesh() : createGunMagazine(id, mats);
      kit.spare.scale.setScalar(sc);
      kit.falling = shotgun ? null : createGunMagazine(id, mats);
      kit.flash = openFlash(mats, def.flash ?? (def.kind === "pistol" ? 0.75 : shotgun ? 1.5 : 1.15));
      // (in the gun's own units: the slide is a part of it)
      kit.travel = def.kind === "pistol" ? def.slideTravel ?? 0.026 : pr.P.boltTravel?.z ?? 0.06;
      // what the left hand works when the gun ran dry
      if (def.kind === "pistol") kit.slap = RACK(kit.P);
      else if (id === "m4a1") kit.slap = SLAP.clone().setPosition(V(-0.062, -0.03, 0.09).add(V(0, 0, kit.magCenter.z - rifleModel().magCenter.z)));
      else {
        // the bolt handle (the bolt's part, or by the ejection port), pulled with the hand over the top
        const box = new THREE.Box3().setFromObject(kit.gun.userData.slide);
        const hd = box.isEmpty() ? kit.P.eject.clone().add(V(0.02, -0.005, -0.03)) : box.getCenter(V(0, 0, 0));
        kit.handle = hd;
        kit.slap = handFrame(V(0.75, -0.45, -0.3), V(0.25, -1, 0.1), V(hd.x - 0.075, hd.y + 0.07, hd.z + 0.065));
      }
    }
    kit.gun.userData.muzzle.add(kit.flash);
    if (def.kind === "shotgun") kit.portHand = handFrame(V(0.1, 0.15, -1), V(0.05, 1, 0.05), kit.P.loadPort.clone().add(V(-0.005, -0.03, 0.075)));
    kit.magHome = new THREE.Matrix4().makeTranslation(kit.magCenter.x, kit.magCenter.y, kit.magCenter.z);
    kit.grip = solveGrips(kit);
    // ---- at the sight: the eye on the sight line, the line straight ahead
    if (!ar) {
      const P = kit.P, d = P.front.clone().sub(P.rear).normalize();
      const relief = def.relief ?? RELIEF[def.sights?.rear] ?? 0.1;
      const qa = new THREE.Quaternion().setFromUnitVectors(d, V(0, 0, -1));
      const e = new THREE.Euler().setFromQuaternion(qa, "YXZ");
      const eye = P.rear.clone().addScaledVector(d, -relief);
      kit.aim = { pos: eye.applyQuaternion(qa).negate(), pitch: e.x, yaw: 0, roll: 0 };
      kit.ironMag = def.scope?.mag ?? def.ironMag ?? IRON_MAG[def.kind];
      kit.fovAim = def.scope ? VM_FOV_AIM : vmFovFor(kit.ironMag);
      // (a telescopic sight's eyepiece on the picture: its radius and the eye behind it, kit units)
      if (def.scope) kit.scopeEye = { r: def.scope.r * kit.scale, relief: P.rear.z + relief - (def.scope.ocular[2] * kit.scale + (def.carryZ || 0)) };
    }
    kit.plans = def.kind === "pistol" ? RELOAD_P : RELOAD;
    kit.rt = def.kind === "pistol" ? RT_P : def.kind === "shotgun" ? RT_S : RT;
    kit.drawT = def.kind === "pistol" ? 0.45 : 0.75;
    kit.recoil = def.recoil ?? 1;
    for (const o of [kit.gun, kit.spare, kit.falling]) if (o) (o.visible = false), root.add(o);
    kit.gun.traverse((o) => o.layers.set(VM_LAYER));
    kit.spare.traverse((o) => o.layers.set(VM_LAYER));
    kit.falling?.traverse((o) => o.layers.set(VM_LAYER));
    kits.set(id, kit);
    return kit;
  }
  /** The gun in the hands now: its kit's parts become the hands'. */
  function useKit(id) {
    const kit = buildKit(id);
    if (K) (K.gun.visible = false), (K.spare.visible = false), K.falling && (K.falling.visible = false);
    K = kit;
    rifle = kit.gun;
    spare = kit.spare;
    falling = kit.falling;
    flash = kit.flash;
    grip = kit.grip;
    magHome = kit.magHome;
    rifle.visible = true;
    arms.setHandScale(K.scale);
    setLayer();
    api.rifle = rifle;
    api.grip = grip;
    st.reload = -1;
    st.empty = false;
    st.bolt = st.rack = st.pump = 0;
    st.pumpT = -1;
    dropT = -1;
    st.plan = K.plans.tac;
    if (rifle.userData.round) rifle.userData.round.visible = true;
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
      if (K.kind === "pistol") magAt(0.1, 0, 0, mA); // lined up under the grip, along it
      else magAt(0.11, 0.015, 0.22, mA); // lined up under the well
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
      mix(mA, K.slap, k, outHand);
      bow(outHand, k, -0.02, 0.012, 0);
      // a pistol's slide comes back with the hand and goes home as it lets go
      if (K.kind === "pistol") {
        const pull = Math.sin(Math.PI * seg(u, P.slap, P.slap + 0.2));
        outHand.elements[14] += K.travel * K.scale * pull;
        st.rack = pull;
      }
      if (k2 > 0) mix(K.slap, grip.L, k2, outHand), bow(outHand, k2, -0.03, -0.02, 0);
    } else {
      // back to the handguard
      const from = P.slap > 0 ? K.slap : mA.multiplyMatrices(magHome, grip.mag);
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
  // a shotgun's: the left hand from the vest to the loading port with a shell, again and again
  const SHELL_IN_HAND = new THREE.Matrix4().compose(V(0.004, 0.083, 0.018), new THREE.Quaternion(), V(1, 1, 1));
  function shellPose(u, outHand, outShell) {
    const P = st.plan, port = K.portHand, vest = mA.multiplyMatrices(toRifle, POUCH);
    let show = false;
    if (u < P.ins[0] - SHELL.each * 0.6) {
      // off the forend, down to the vest
      mix(grip.L, vest, ease(seg(u, 0.03, P.ins[0] - SHELL.each * 0.6)), outHand);
    } else if (u < P.last + 0.12) {
      // each shell: up from the vest to the port, pushed in, back down for the next
      let i = 0;
      while (i < P.ins.length - 1 && u > P.ins[i] + 0.12) i++;
      const t = P.ins[i], up0 = t - SHELL.each * 0.6;
      if (u < t) {
        const k = ease(seg(u, up0, t));
        mix(vest, port, k, outHand);
        bow(outHand, k, -0.04, -0.01, 0.01);
        show = true;
      } else {
        // the thumb pushes it home: the hand rides up into the port, then away
        const k = seg(u, t, t + 0.12);
        outHand.copy(port);
        outHand.elements[13] += 0.018 * Math.sin(Math.PI * Math.min(1, k * 1.6));
        outHand.elements[14] -= 0.01 * k;
        show = k < 0.35;
        if (i < P.ins.length - 1) {
          // and down for the next one
          const k2 = ease(seg(u, t + 0.12, P.ins[i + 1] - SHELL.each * 0.6));
          if (k2 > 0) mix(port, vest, k2, outHand), (show = false);
        }
      }
    } else if (P.rack > 0 && u < P.rack + 0.3) {
      // empty: the bolt handle back and let go
      const k = ease(seg(u, P.last + 0.12, P.rack));
      mix(port, K.slap, k, outHand);
      bow(outHand, k, 0.02, 0.03, 0);
      const pull = Math.sin(Math.PI * seg(u, P.rack - 0.02, P.rack + 0.16));
      outHand.elements[14] += K.travel * K.scale * pull;
      st.rack = Math.max(st.rack, pull);
    } else {
      const from = P.rack > 0 ? K.slap : port;
      const k = ease(seg(u, P.rack > 0 ? P.rack + 0.3 : P.last + 0.12, P.T));
      mix(from, grip.L, k, outHand);
      bow(outHand, k, -0.02, -0.02, 0);
    }
    if (show) outShell.multiplyMatrices(outHand, SHELL_IN_HAND);
    return show;
  }

  const api = {
    root,
    rifle: null,
    cam,
    arms,
    grip: null,
    /** The gun in the hands (its id, weapons.js), and its def. */
    get weapon() {
      return st.pending || K.id;
    },
    get def() {
      return K.def;
    },
    /** Whether it has an optic (the AR-15's riflescope and holographic sight) or is aimed down iron sights. */
    get hasOptic() {
      return K.ar;
    },
    /** Make the kits of these guns now (grips solved), so a switch later does not stall. */
    prepare(ids) {
      for (const id of ids) buildKit(id);
    },
    /** Change guns: the one in the hands goes down, the other comes up (instant: at once). Returns the time it takes. */
    setWeapon(id, instant = false) {
      if (K && K.id === id && !st.pending) return 0;
      if (!K || instant) {
        st.pending = null;
        useKit(id);
        if (instant) st.draw = 1;
        return 0;
      }
      buildKit(id);
      st.pending = id;
      st.reload = -1;
      st.inspect = -1;
      return 0.22 + kits.get(id).drawT;
    },
    get switching() {
      return !!st.pending || st.draw < 1;
    },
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
      const e = K.scopeEye ?? { r: RIFLE.scopeR, relief: EYE_RELIEF };
      return Math.tan(Math.atan((e.r * 0.93) / e.relief)) / Math.tan(THREE.MathUtils.degToRad(cam.fov / 2));
    },
    /** One shot: the kick, the bolt, the flash. */
    fire(lastRound = false) {
      const a = st.aim;
      st.shotsInRow = st.sinceShot < 0.25 ? st.shotsInRow + 1 : 0;
      st.sinceShot = 0;
      // the kick: each gun's share of the AR-15's; a pistol's flips up more than it shoves back
      const r = K.recoil, pist = K.kind === "pistol";
      const h = (1 - a * 0.55) * Math.sqrt(r) * (pist ? 0.75 : 1), hr = (1 - a * 0.55) * r * (pist ? 1.25 : 1);
      // back into the shoulder, up at the muzzle, a wobble sideways that grows through a burst
      kickPV.z += (0.55 + Math.random() * 0.15) * h;
      kickPV.y += (0.12 + Math.random() * 0.05) * h;
      kickPV.x += (Math.random() - 0.5) * 0.1 * h;
      const climb = Math.min(1, st.shotsInRow / 6);
      kickRV.x += (1.4 + Math.random() * 0.6) * hr;
      kickRV.y += (Math.random() - 0.5) * (0.5 + climb * 0.9) * hr;
      kickRV.z += (Math.random() - 0.5) * 1.6 * hr;
      // (a pump gun's action stays shut: the hand works it after the kick)
      if (K.def?.action === "pump") st.pumpT = lastRound ? -1 : 0;
      else st.boltT = 0;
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
    /** A grenade thrown in the right hand (THROW: its length and the moment it leaves the hand). */
    throwGrenade(kind = "frag") {
      st.throwT = 0;
      st.throwKind = kind;
      st.inspect = -1;
    },
    get throwing() {
      return st.throwT >= 0;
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
    /** A reload; a shotgun's loads `shells` one by one ("shell" each), and racks the bolt if it ran dry. Returns its length. */
    startReload(dry = false, shells = 1) {
      if (st.reload >= 0 || st.pending) return;
      st.reload = 0;
      st.stage = 0;
      st.cancel = -1;
      if (K.kind === "shotgun") {
        const n = Math.max(1, shells), ins = [];
        for (let i = 0; i < n; i++) ins.push(SHELL.first + i * SHELL.each);
        const last = ins[n - 1], rack = dry || st.empty ? last + SHELL.rack : -1;
        st.plan = { shotgun: true, ins, last, rack, slap: rack, release: -1, seat: -1, T: (rack > 0 ? rack + 0.3 : last + 0.12) + SHELL.out };
      } else st.plan = dry || st.empty ? K.plans.dry : K.plans.tac;
      return st.plan.T;
    },
    /** A shotgun's reload cut short (the trigger): the hand goes back to the forend. */
    cancelReload() {
      if (st.reload < 0) return;
      st.outFrom.copy(mC);
      st.cancelTip = st.tip;
      st.cancel = 0;
      st.reload = -1;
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
      if (!K.ar) return K.ironMag;
      const k = ease(st.sightK);
      return SCOPE_MAG + (HOLO_MAG - SCOPE_MAG) * k;
    },
    /** Whether the riflescope's picture is the one at the eye (vs. the holographic sight or iron sights). */
    get scopeShare() {
      return K.ar ? 1 - ease(st.sightK) : K.scopeEye ? 1 : 0;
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
    reloadTime(dry, shells = 1) {
      if (K.kind === "shotgun") return SHELL.first + (Math.max(1, shells) - 1) * SHELL.each + (dry ? SHELL.rack + 0.3 : 0.12) + SHELL.out;
      return (dry ? K.plans.dry : K.plans.tac).T;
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
      const fk = K.ar ? ease(st.sightK) : 0;
      if (K.ar) {
        const sc = rifle.userData.scope;
        // a quick swing with a small bounce as it latches
        const ang = FLIP_ANGLE * (fk + Math.sin(fk * Math.PI) * 0.06);
        flipQ.setFromAxisAngle(zAxis, ang);
        sc.quaternion.copy(flipQ);
        sc.position.copy(FLIP_HINGE).sub(dX.copy(FLIP_HINGE).applyQuaternion(flipQ));
      }
      const aimFov = K.ar ? VM_FOV_AIM + (VM_FOV_HOLO - VM_FOV_AIM) * fk : K.fovAim;
      cam.fov = VM_FOV_HIP + (aimFov - VM_FOV_HIP) * a;
      // the eyepiece: coated glass from aside, the reticle at the sight
      if (rifle.userData.lens) rifle.userData.lens.uniforms.uAim.value = THREE.MathUtils.smoothstep(st.aim, 0.5, 1) * (1 - fk);
      if (rifle.userData.holo) rifle.userData.holo.uniforms.uOn.value = THREE.MathUtils.smoothstep(st.aim, 0.45, 1) * fk;
      // ---- the carry: eased toward the one chosen, and lower and closer crouched
      {
        const c = K.kind === "pistol" ? PISTOL.hip : CARRIES[st.carry], k = 1 - Math.exp(-dt / 0.16);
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
      // (and a switch: the gun in the hands goes down first)
      if (st.pending) {
        st.holster = Math.min(1, (st.holster || 0) + dt / 0.22);
        if (st.holster >= 1) {
          useKit(st.pending);
          st.pending = null;
          st.holster = 0;
          st.draw = 0;
        }
      }
      st.draw = Math.min(1, st.draw + dt / K.drawT);
      const dr = Math.max(1 - ease(st.draw), st.pending ? ease(st.holster) : 0);

      // ---- the carry: hip to sight, sprint, stride, breath
      const P = carry, S = K.kind === "pistol" ? PISTOL.sprint : POSE.sprint;
      const Q = aimQ;
      if (K.ar) Q.pos.lerpVectors(POSE.aim.pos, POSE.holo.pos, fk), (Q.pitch = 0);
      else Q.pos.copy(K.aim.pos), (Q.pitch = K.aim.pitch);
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
        const tip = (st.tip = Math.min(1.08, tipIn) * (1 - ease(seg(u, R.T - 0.5, R.T))));
        // up into view, rolled onto its right side, muzzle high: the well and the left hand in sight
        const rt = K.rt;
        pos.x += rt.x * tip;
        pos.y += rt.y * tip;
        pos.z += rt.z * tip;
        roll += rt.roll * tip;
        pitch += rt.pitch * tip;
        yaw += rt.yaw * tip;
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
        if (R.shotgun) {
          // each shell pushed home; then, if it ran dry, the bolt let go
          while (st.stage < R.ins.length && u >= R.ins[st.stage] + 0.04) {
            st.stage++;
            events?.("shell");
            kickPV.y += 0.3;
            kickRV.x += 0.4;
          }
          if (R.rack > 0 && st.stage === R.ins.length && u >= R.rack + 0.12) {
            st.stage++;
            events?.("slap");
            kickPV.z += 0.4;
            kickRV.z -= 0.6;
            st.empty = false;
            st.bolt = 0;
          }
        } else {
          fire("release", { i: 1, t: R.release });
          fire("pouch", { i: 2, t: R.pouch });
          fire("seat", { i: 3, t: R.seat });
          if (R.slap > 0) fire("slap", { i: 4, t: R.slap });
          magShow = u >= R.seat || u < R.release;
        }
        if (u >= R.T) {
          st.reload = -1;
          events?.("done");
        }
      }
      // a reload cut short: the gun comes back from wherever it had got to
      if (st.cancel >= 0) {
        st.cancel += dt;
        const k = st.cancelTip * (1 - ease(seg(st.cancel, 0, 0.22))), rt = K.rt;
        pos.x += rt.x * k;
        pos.y += rt.y * k;
        pos.z += rt.z * k;
        roll += rt.roll * k;
        pitch += rt.pitch * k;
        yaw += rt.yaw * k;
        if (st.cancel > 0.22) st.cancel = -1;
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
      // ---- a grenade: the gun drops away and rolls in the left hand while the right throws
      let thw = 0;
      if (st.throwT >= 0) {
        st.throwT += dt;
        if (st.throwT >= THROW.T) {
          st.throwT = -1;
          for (const g of Object.values(nadesHeld)) g.visible = false;
        } else {
          const t = st.throwT;
          thw = ease(Math.min(1, t / 0.2)) * (1 - ease(Math.max(0, (t - 0.86) / (THROW.T - 0.86))));
          pos.x -= 0.06 * thw;
          pos.y -= 0.1 * thw;
          pos.z += 0.02 * thw;
          pitch -= 0.38 * thw;
          yaw += 0.2 * thw;
          roll += 0.35 * thw;
        }
      }
      // ---- a pump gun worked after the shot: the forend back (the hull out), then home
      st.pump = 0;
      if (st.pumpT >= 0) {
        const t0 = st.pumpT, t = (st.pumpT += dt);
        if (st.reload >= 0 || t >= PUMP.T) st.pumpT = -1;
        else {
          if (t0 < PUMP.back && t >= PUMP.back) events?.("pumpBack");
          if (t0 < PUMP.home && t >= PUMP.home) events?.("pumpFwd");
          st.pump = t < PUMP.start ? 0 : t < PUMP.back ? ease((t - PUMP.start) / (PUMP.back - PUMP.start)) : t < PUMP.hold ? 1 : t < PUMP.home ? 1 - ease((t - PUMP.hold) / (PUMP.home - PUMP.hold)) : 0;
          // the gun turns a little toward the working hand and dips with the stroke
          const w = Math.sin(Math.PI * Math.min(1, Math.max(0, (t - PUMP.start) / (PUMP.T - PUMP.start))));
          roll -= 0.06 * w * (1 - st.aim * 0.6);
          pitch -= 0.025 * st.pump;
          pos.z += 0.008 * st.pump;
        }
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
      st.trigger = Math.max(0, st.trigger - dt / 0.06);
      if (K.ar) {
        rifle.userData.bolt.position.z = 0.068 * st.bolt;
        rifle.userData.trigger.rotation.x = -0.25 * st.trigger;
        if (st.dustOpen > 0) st.dustOpen = Math.min(1, st.dustOpen + dt / 0.05);
        rifle.userData.dust.rotation.z = -1.9 * ease(st.dustOpen);
      } else {
        // a pistol's slide, a rifle's bolt handle: back with each shot, locked back on empty, racked by hand
        rifle.userData.slide.position.z = K.travel * Math.max(st.bolt, st.rack, st.pump);
      }
      // (shown for at least the frame it was fired in, however long that frame)
      flash.update(st.flashT);
      st.flashShown = st.flashT;
      st.flashT = Math.max(0, st.flashT - dt);

      // ---- the arms
      const sh = shoulder.lerpVectors(carry.sh, K.kind === "pistol" ? PISTOL.aimSh : SHOULDERS.aim, a);
      sh.y += -0.03 * sp;
      arms.place(sh);
      // right hand on the grip, the finger pressing as the shot breaks
      hand.multiplyMatrices(rm, grip.R);
      const KP = K.poses;
      if (st.throwT >= 0) {
        // the right hand throws: fingers round the grenade from the vest to the release, open after
        const t = st.throwT;
        throwHand(t, hand, tmpM);
        const fist = arms.blendPose(arms.poses.open, BALL, ease(Math.min(1, Math.max(0, (t - 0.1) / 0.1))));
        const p = t < THROW.release ? arms.blendPose(KP.R, fist, ease(Math.min(1, t / 0.1))) : arms.blendPose(arms.poses.open, KP.R, ease(Math.max(0, (t - 0.85) / (THROW.T - 0.85))));
        const pole = thrPole.copy(POLE_R).lerp(POLE_THROW, thw);
        api.reachR = arms.solve("R", tmpM, pole, p);
        const g = nadeHeld(st.throwKind);
        g.visible = t > 0.12 && t < THROW.release;
        if (g.visible) {
          // in the palm: out from it, along the fingers
          const s = K.scale;
          thrA.makeTranslation(0.006 * s, 0.045 * s, 0.038 * s);
          thrB.multiplyMatrices(tmpM, thrA);
          thrB.decompose(g.position, g.quaternion, g.scale);
          g.scale.setScalar(s);
        }
      } else api.reachR = arms.solve("R", hand, POLE_R, arms.blendPose(KP.R, KP.Rfire, st.trigger));
      // left hand: on the handguard, or wherever the reload has it
      st.rack = 0;
      if (st.reload >= 0) {
        spareShow = st.plan.shotgun ? shellPose(st.reload, mC, magM) : reloadPose(st.reload, mC, magM);
        left.multiplyMatrices(rm, mC);
        const onMag = st.plan.shotgun ? spareShow || st.reload < st.plan.last : st.reload > st.plan.release - 0.1 && st.reload < st.plan.seat + 0.05;
        arms.solve("L", left, POLE_L, onMag ? KP.Lmag : KP.L);
        if (spareShow) {
          tmpM.multiplyMatrices(rm, magM);
          tmpM.decompose(spare.position, spare.quaternion, spare.scale);
          spare.scale.setScalar(K.scale);
        }
      } else if (st.cancel >= 0) {
        mix(st.outFrom, grip.L, ease(seg(st.cancel, 0, 0.22)), mC);
        left.multiplyMatrices(rm, mC);
        arms.solve("L", left, POLE_L, KP.L);
      } else {
        left.multiplyMatrices(rm, grip.L);
        // (with the forend as it is worked)
        arms.solve("L", left, POLE_L, KP.L, st.pump > 0 ? pumpV.set(0, 0, K.travel * K.scale * st.pump).transformDirection(rm).multiplyScalar(K.travel * K.scale * st.pump) : null);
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
          fx?.dropMagazine(falling.matrixWorld, dropV.clone().transformDirection(camera.matrixWorld).multiplyScalar(dropV.length()), falling.userData.round.visible, K.id);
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
  useKit(weapon);
  return api;
}

// ---------------------------------------------------------------- an open muzzle's flash
// No suppressor: a bright star and a cone of fire out of the muzzle, bigger the
// bigger the round (size), different every shot.
export function openFlash(mats, size = 1) {
  const g = new THREE.Group();
  const star = new THREE.Mesh(new THREE.PlaneGeometry(0.13, 0.13), mats.flashStar);
  const star2 = star.clone();
  star2.rotation.z = 0.8;
  const side = new THREE.PlaneGeometry(0.07, 0.2).rotateX(-Math.PI / 2).translate(0, 0, -0.09);
  const s1 = new THREE.Mesh(side, mats.flashSide), s2 = new THREE.Mesh(side, mats.flashSide), s3 = new THREE.Mesh(side, mats.flashSide);
  s2.rotation.z = Math.PI / 3;
  s3.rotation.z = -Math.PI / 3;
  g.add(star, star2, s1, s2, s3);
  for (const c of g.children) c.frustumCulled = false;
  g.visible = false;
  let pop = 1;
  return Object.assign(g, {
    shot(first) {
      pop = size * (first ? 1.25 : 0.85 + Math.random() * 0.4);
      g.rotation.z = Math.random() * 6.28;
    },
    update(t) {
      g.visible = t > 0;
      if (t > 0) {
        const k = t / 0.05;
        g.scale.set(pop * (0.7 + 0.3 * k), pop * (0.7 + 0.3 * k), pop * (0.5 + 0.8 * k));
      }
    },
  });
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
