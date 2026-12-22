// The player's own character, seen from behind in the third-person view
// (main.js). assets/character.glb: "CODMW2 - Custom Velikan gmod/garry's mod"
// (CREDITS.md), a ValveBiped skeleton in inches, standing y up and facing +z,
// baked down to one atlas and one skinned mesh. The pose is made here every
// frame, in layers, as the engines' animation graphs do:
//   legs    motion capture (locomotion.js: walk, jog, backwards, crouched,
//           idle), blended by speed and way and played through a two-bone IK
//           per leg: the ankle where the clip puts it, the knee toward the
//           clip's knee, the foot and toes turned as the clip turns them.
//           Standing, a turn of the view twists the body over planted feet
//           until the hips are too far round, and the feet step after it.
//   torso   the clip's chest sway (less of it while aiming) under an aim
//           layer: the spine turns back from the hips to the aim, bends with
//           the look, leans into Q/E. Shouldered, the chest is bladed (the
//           support shoulder forward), the head comes down and over onto the
//           stock and the riflescope comes to the right eye.
//   rifle   the stock's butt in the right shoulder's pocket (between the
//           collarbone and the shoulder joint), pointed at what the crosshair
//           is on: shouldered when aiming or firing, at a low ready walking,
//           across the chest running, rolled to the left hand in a reload,
//           held low in the left hand alone while the right throws
//   arms    solved to the rifle's grips (soldiermodel.js GRIP), the firing
//           elbow down and in, the support arm along the handguard; the
//           collarbones lift and come forward with the shoulder
//   throw   the right hand leaves the grip for a grenade on the vest, draws
//           back over the shoulder as the chest winds up, comes over and lets
//           go, follows through across the body and goes back to the grip
import * as THREE from "three";
import { clone as cloneSkinned } from "three/addons/utils/SkeletonUtils.js";
import { createRifle, createMagazine, gltfLoader, rifleModel, RIFLE } from "./rifle.js";
import { rig, VALVE, GRIP, CURL, pose, handFrame, muzzleFlash } from "./soldiermodel.js";
import { WEAPON, createGun, weaponProto } from "./weapons.js";
import { solveArm, useHinge } from "./armsrig.js";
import { suppressedFlash } from "./viewmodel.js";
import { makeGrenade } from "./grenades.js";
import { createGait, locomotionLoaded } from "./locomotion.js";

const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const Qn = () => new THREE.Quaternion();
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const clamp01 = (x) => clamp(x, 0, 1);
const ease = (t) => t * t * (3 - 2 * t);
const smooth = (a, b, x) => ease(clamp01((x - a) / (b - a)));
const AXX = V(1, 0, 0), AXY = V(0, 1, 0), AXZ = V(0, 0, 1);
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

// Seen from behind against the lamps he is a silhouette. A soft fill on him alone (as a
// camera operator's bounce card would give), strongest where he faces the lens, so the
// body and the gun read: added to his materials' indirect light, in the scene's units.
export const HERO_FILL = { value: 0.15 };
function withFill(m) {
  if (m.userData.fill) return m;
  m.userData.fill = true;
  const prev = m.onBeforeCompile;
  m.onBeforeCompile = (s, r) => {
    prev?.call(m, s, r);
    s.uniforms.uHeroFill = HERO_FILL;
    s.fragmentShader = "uniform float uHeroFill;\n" + s.fragmentShader.replace(
      "#include <lights_fragment_end>",
      "#include <lights_fragment_end>\n  reflectedLight.indirectDiffuse += material.diffuseColor * uHeroFill * (0.35 + 0.65 * saturate(dot(geometryNormal, geometryViewDir)));",
    );
  };
  const key = m.customProgramCacheKey?.bind(m);
  m.customProgramCacheKey = () => (key ? key() : "") + "-hero";
  m.needsUpdate = true;
  return m;
}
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
export const characterModel = () => !!PROTO && locomotionLoaded();

// the left hand round a magazine (as viewmodel.js holds it), in the magazine's space
const HAND_ON_MAG = handFrame(V(0.15, -0.35, -0.92), V(1, 0.05, 0.15), V(-0.046, 0.02, 0.05));

// The pose's measures (metres and radians; offsets in the chest's frame as
// the root sees it: x the right, y up, -z ahead).
export const STANCE = {
  pocket: V(-0.09, 0.01, -0.01), // the shoulder's pocket, from the right shoulder joint: in, down, ahead
  blade: 0.34, // the chest turned, the support shoulder forward: shouldered
  bladeReady: 0.16, // and at the ready
  lowReady: 0.42, // the muzzle down at the low ready
  hunch: 0.18, // the chest over the rifle, shouldered
  headDown: 0.45, // the head onto the stock: down, and over to it
  headTilt: 0.4,
  eye: V(-1.25, 3.1, 3.25), // the right eye from the head bone, standing (model units, the model's frame)
  relief: 0.075, // the eye behind the riflescope's eyepiece
  clav: { protR: 0.07, protL: 0.16, liftR: 0.2, liftL: 0.04 }, // the collarbones shouldered: forward, up
  one: { hand: V(-0.3, -0.36, -0.16), pitch: 1.15, yaw: 0.15, roll: 0.4 }, // the rifle in the left hand alone (a throw)
  port: V(0.0, -0.16, -0.36), // running: the rifle across the chest, the muzzle down to the left
  portAng: V(0.5, 0.8, 0.55),
  reload: V(0.07, -0.1, -0.34),
  // a pistol: the firing thumb along the frame's left side under the slide (not over it); the
  // support hand's heel on the left grip panel, its fingers round the firing hand's under the
  // trigger guard, its thumb forward along the frame under the firing one
  pistol: {
    thumbR: [-0.6, 0.0, 0.0],
    L: { fingers: V(0.15, -0.28, -0.95), palm: V(0.95, 0.15, 0.1), at: V(-0.037, 0.035, 0.047) },
    curlL: [[0.95, 1.2, 0.7], [1.05, 1.3, 0.75], [1.1, 1.3, 0.75], [1.15, 1.25, 0.7]],
    thumbL: [-0.6, -0.2, 0.0],
  },
  weld: 0.75, // how much of the way to the eye the rifle goes (the rest stays at the shoulder)
};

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
    o.material = withFill(mats.adopt(o.material));
  });
  wrapper.add(inner);
  wrapper.updateMatrixWorld(true);
  const R = rig(inner, wrapper, VALVE);
  const { B, rot, restL, restP, restW } = R;
  const armL = useHinge(R.mkArm("L")), armR = useHinge(R.mkArm("R"));
  const unit = CHARACTER.scale; // metres per model unit
  const toes = { L: R.bone("L_Toe0_078"), R: R.bone("R_Toe0_074") };

  // ---- the legs' measures (model units)
  const Lt = restP.get(B.calfL).distanceTo(restP.get(B.thighL));
  const Lc = restP.get(B.footL).distanceTo(restP.get(B.calfL));
  const legU = Lt + Lc;
  const ankleY = (restP.get(B.footL).y + restP.get(B.footR).y) / 2; // the ankles over the ground, standing
  const thighC = restP.get(B.thighL).clone().add(restP.get(B.thighR)).multiplyScalar(0.5);
  const pelvisOff = thighC.clone().sub(restP.get(B.hip)); // the hip joints' centre from the pelvis bone
  const gait = createGait(legU * unit);
  // the pelvis's parent, as it stands (it does not move)
  const pelvisParentM = new THREE.Matrix4().multiplyMatrices(inner.matrixWorld.clone().invert(), B.hip.parent.matrixWorld);
  const pelvisParentQ = new THREE.Quaternion().setFromRotationMatrix(pelvisParentM);
  const pelvisParentInv = pelvisParentM.clone().invert();
  // each leg's rest frames: along the bone, the knee's front (+z) across it
  const legs = {};
  for (const s of ["L", "R"]) {
    const T = B["thigh" + s], C = B["calf" + s], F = B["foot" + s];
    const d1 = restP.get(C).clone().sub(restP.get(T)).normalize();
    const d2 = restP.get(F).clone().sub(restP.get(C)).normalize();
    const frame = (d) => {
      const z = AXZ.clone().addScaledVector(d, -d.z).normalize();
      return new THREE.Matrix4().makeBasis(V().crossVectors(d, z), d, z);
    };
    legs[s] = { T, C, F, toe: toes[s], f1: frame(d1).invert(), f2: frame(d2).invert(), thighOff: restP.get(T).clone().sub(restP.get(B.hip)) };
  }

  // the player's rifle: the riflescope and the suppressor, as in the hands
  let rifle = createRifle(mats, { scope: true, suppressor: true, ocular: false, shadows: true, camo: true });
  root.add(rifle);
  let flash = suppressedFlash(mats);
  rifle.userData.muzzle.add(flash);
  // ---- the other guns (weapons.js), each in a holder in the AR-15's space with
  // its grip where the AR-15's is: the hands, the shouldered stance and the
  // reload all carry over. A pistol has a stance of its own (below).
  const guns = new Map([["ar15", { group: rifle, flash, magC: rifleModel().magCenter.clone(), def: WEAPON.ar15 }]]);
  let held0 = guns.get("ar15");
  function gunFor(id) {
    if (guns.has(id)) return guns.get(id);
    const def = WEAPON[id], g = createGun(id, mats, { shadows: true });
    const off = RIFLE.grip.clone().sub(g.userData.P.grip);
    g.position.copy(off);
    const outer = new THREE.Group();
    outer.name = id;
    outer.add(g);
    outer.userData = { muzzle: g.userData.muzzle, eject: g.userData.eject, mag: g.userData.mag };
    const fl = muzzleFlash(mats, def.kind === "pistol" ? 0.55 : def.kind === "shotgun" ? 1.2 : 0.9);
    g.userData.muzzle.add(fl);
    outer.visible = false;
    root.add(outer);
    const h = { group: outer, flash: fl, magC: weaponProto(id).magCenter.clone().add(off), def };
    guns.set(id, h);
    return h;
  }
  // a pistol's support hand, in the AR-15's space (the pistol's grip at RIFLE.grip): thumbs forward,
  // the heel of the palm on the left grip panel, the fingers over the firing hand's
  // the support hand well out on the handguard (the arm near straight, as it is held now)
  const LFAR = handFrame(V(0.86, 0.12, -0.5), V(0.12, 1, 0.1), V(-0.06, -0.068, -0.36));
  const pistolL = () => {
    const L = STANCE.pistol.L;
    return handFrame(L.fingers, L.palm, RIFLE.grip.clone().add(L.at));
  };
  let PISTOL_L = pistolL();
  const pistolPoses = () => ({
    R: pose({ ...CURL.R, thumb: STANCE.pistol.thumbR }),
    Rfire: pose({ ...CURL.Rfire, thumb: STANCE.pistol.thumbR }),
    L: pose({ ...CURL.L, fingers: STANCE.pistol.curlL, thumb: STANCE.pistol.thumbL }),
  });
  let PP = pistolPoses();
  // the magazine in the left hand during a reload
  const loose = createMagazine(mats);
  loose.visible = false;
  root.add(loose);
  loose.traverse((o) => o.isMesh && (o.castShadow = true));
  // a grenade in the right hand while it is thrown
  const held = { frag: makeGrenade("frag", mats), smoke: makeGrenade("smoke", mats) };
  for (const g of Object.values(held)) (g.visible = false), root.add(g);
  const handW = V(); // the throwing hand's palm, in the root's frame

  const S = {
    crouch: 0, ready: 0, port: 0, aim: 0, run: 0, lean: 0, slide: 0, twist: 0, turning: 0, lastYaw: null,
    recoil: 0, flashT: 0, hurt: 0, hurtDir: 0, breath: 0, lastFire: 9, dead: false, death: null, throwK: 0,
  };
  const PR = pose(CURL.R), PRfire = pose(CURL.Rfire), PL = pose(CURL.L), PLmag = pose(CURL.Lmag), Popen = pose(CURL.open);
  const RYQ = Qn().setFromAxisAngle(AXY, Math.PI), RYQi = RYQ.clone().invert();
  const rel = new THREE.Matrix4(), rp = V(), rq = Qn(), rs = V(1, 1, 1);
  const rm = new THREE.Matrix4(), hmR = new THREE.Matrix4(), hmL = new THREE.Matrix4(), magM = new THREE.Matrix4(), tM = new THREE.Matrix4();
  const toInner = new THREE.Matrix4(), innerInv = new THREE.Matrix4();
  const sh = V(), aimL = V(), tmp = V(), tmp2 = V(), qa = Qn(), qb = Qn(), qc = Qn(), look = new THREE.Matrix4();
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  const pA = V(), qA = Qn(), sA = V(), pB = V(), qB = Qn(), sB = V();
  const mixM = (a, b, k, out) => {
    a.decompose(pA, qA, sA);
    b.decompose(pB, qB, sB);
    return out.compose(pA.lerp(pB, k), qA.slerp(qB, k), sA.set(1, 1, 1));
  };
  const gun = { v: V(), w: V(), rest: Qn(), settled: false };
  const twistBones = [[B.wristL, armL, 0.75], [B.ulnaL, armL, 0.4], [B.wristR, armR, 0.75], [B.ulnaR, armR, 0.4]].filter((x) => x[0]);
  const dq = Qn(), restHi = Qn();
  const W = new Map(); // the bones' turns this frame, in the model's frame
  const setW = (b, q, parentQ) => {
    W.set(b, q);
    b.quaternion.copy(parentQ).invert().multiply(q);
  };
  const spine = [[B.waist, 0.22], [B.sp1, 0.45], [B.sp1b, 0.7], [B.sp2, 1]].filter((x) => x[0]);
  const Y = (a) => new THREE.Quaternion().setFromAxisAngle(AXY, a);
  const X = (a) => new THREE.Quaternion().setFromAxisAngle(AXX, a);
  const Z = (a) => new THREE.Quaternion().setFromAxisAngle(AXZ, a);

  // ---- a leg, in the model's units and frame: the ankle placed, the knee to its way
  const Tp = V(), Ap = V(), Kp = V(), u1 = V(), pv = V(), mb = new THREE.Matrix4(), qT = Qn(), qK = Qn();
  const basis = (d, fwd, out) => {
    const z = fwd.clone().addScaledVector(d, -fwd.dot(d)).normalize();
    return out.makeBasis(V().crossVectors(d, z), d, z);
  };
  function solveLeg(s, P0, pelvisQ, pelvisW, pelvisPos) {
    const g = legs[s], P = P0[s];
    Tp.copy(g.thighOff).applyQuaternion(pelvisQ).add(pelvisPos);
    Ap.set(P.a.x * legU, ankleY + P.a.y * legU, P.a.z * legU);
    u1.subVectors(Ap, Tp);
    let d = u1.length();
    u1.multiplyScalar(1 / Math.max(d, 1e-6));
    d = clamp(d, Math.abs(Lt - Lc) + 0.5, legU * 0.9995);
    const a = (Lt * Lt - Lc * Lc + d * d) / (2 * d);
    const h = Math.sqrt(Math.max(Lt * Lt - a * a, 0));
    pv.copy(P.p).addScaledVector(u1, -P.p.dot(u1));
    if (pv.lengthSq() < 1e-8) pv.set(0, 0, 1);
    pv.normalize();
    Kp.copy(Tp).addScaledVector(u1, a).addScaledVector(pv, h);
    Ap.copy(Tp).addScaledVector(u1, d);
    // the thigh along hip-knee, its front to the knee's way; the shin likewise
    qT.setFromRotationMatrix(basis(V().subVectors(Kp, Tp).normalize(), pv, mb).multiply(g.f1)).multiply(restW.get(g.T));
    setW(g.T, qT.clone(), pelvisW);
    qK.setFromRotationMatrix(basis(V().subVectors(Ap, Kp).normalize(), pv, mb).multiply(g.f2)).multiply(restW.get(g.C));
    setW(g.C, qK.clone(), qT);
    const qF = P.f.clone().multiply(restW.get(g.F));
    setW(g.F, qF, qK);
    if (g.toe) {
      const side = V(1, 0, 0).applyQuaternion(P.f);
      setW(g.toe, Qn().setFromAxisAngle(side, P.b).multiply(P.f).multiply(restW.get(g.toe)), qF);
    }
  }
  /** A pose turned about the feet's ground point (radians about +y). */
  const yq = Qn();
  function turnPose(P, a) {
    if (Math.abs(a) < 1e-5) return;
    yq.setFromAxisAngle(AXY, a);
    P.hip.applyQuaternion(yq);
    P.hq.premultiply(yq);
    for (const s of ["L", "R"]) {
      P[s].a.applyQuaternion(yq);
      P[s].f.premultiply(yq);
      P[s].p.applyQuaternion(yq);
    }
  }
  // a slide: down on the hip, leaning back, the left leg out ahead, the right folded under
  const SLIDE = {
    hip: V(0.02, 0.3, -0.05), hq: X(-0.55).multiply(Y(0.25)),
    L: { a: V(0.16, 0.05, 0.92), f: X(-0.35), b: 0, p: V(0.2, 1, 0.2).normalize() },
    R: { a: V(-0.02, 0.03, -0.12), f: X(0.9).multiply(Y(0.4)), b: -0.6, p: V(-0.5, -0.2, 1).normalize() },
  };
  const blendPose = (P, Q, k) => {
    P.hip.lerp(Q.hip, k);
    P.hq.slerp(Q.hq, k);
    for (const s of ["L", "R"]) {
      P[s].a.lerp(Q[s].a, k);
      P[s].f.slerp(Q[s].f, k);
      P[s].b += (Q[s].b - P[s].b) * k;
      P[s].p.lerp(Q[s].p, k).normalize();
    }
  };

  // ---- the right hand through a throw: times (0..1) and hand frames in the chest's frame
  // (the fingers' way, the palm's normal, the palm's place; x the right, y up, -z ahead)
  const THROW = [
    [0.0, null], // the grip
    [0.17, [V(0.1, -0.9, -0.3), V(-0.9, 0, -0.3), V(0.12, -0.26, -0.15)]], // at the vest's pouch
    [0.3, [V(-0.2, 0.6, -0.8), V(-0.8, -0.2, 0.3), V(0.02, -0.06, -0.3)]], // the grenade before the chest
    [0.47, [V(0.15, 0.85, 0.5), V(0.1, -0.4, -1), V(0.24, 0.24, 0.22)]], // drawn back over the shoulder
    [0.56, [V(0, 0.75, -0.65), V(0, -0.6, -0.8), V(0.15, 0.32, -0.32)]], // over the top: let go
    [0.7, [V(-0.3, -0.7, -0.6), V(-0.6, 0.3, -0.6), V(-0.12, -0.12, -0.5)]], // followed through, across
    [0.86, [V(0.1, -0.6, -0.8), V(-0.9, 0, -0.2), V(0.1, -0.2, -0.32)]], // on its way back
    [1.0, null],
  ];
  const RELEASE = 0.56; // (game.js lets the grenade go at this point of the throw)
  const keyM = THROW.map(() => new THREE.Matrix4());
  const catmull = (p0, p1, p2, p3, t, out) => {
    const t2 = t * t, t3 = t2 * t;
    const c = (a, b, c2, d) => 0.5 * (2 * b + (-a + c2) * t + (2 * a - 5 * b + 4 * c2 - d) * t2 + (-a + 3 * b - 3 * c2 + d) * t3);
    return out.set(c(p0.x, p1.x, p2.x, p3.x), c(p0.y, p1.y, p2.y, p3.y), c(p0.z, p1.z, p2.z, p3.z));
  };
  const kp = [V(), V(), V(), V()], kq = [Qn(), Qn()], ks = V();

  const api = {
    root,
    get rifle() {
      return rifle;
    },
    /** The gun carried (weapons.js id). */
    setWeapon(id) {
      const h = gunFor(id);
      if (h === held0) return;
      const was = rifle;
      h.group.position.copy(was.position);
      h.group.quaternion.copy(was.quaternion);
      was.visible = false;
      flash.update(0);
      held0 = h;
      rifle = h.group;
      flash = h.flash;
      rifle.visible = true;
    },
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
     *      lean -1..1, slide 0..1, throw (-1, or 0..1 of a throw), throwKind }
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
      const fwd = o.fwd || 0, side = o.side || 0;
      S.crouch += ((o.crouch || 0) - S.crouch) * k(0.1);
      S.run += ((o.run || 0) - S.run) * k(0.15);
      S.lean += ((o.lean || 0) - S.lean) * k(0.1);
      S.slide += ((o.slide || 0) - S.slide) * k(0.08);
      S.aim += ((o.aim || 0) - S.aim) * k(0.08);
      S.breath += dt;
      const fired = S.lastFire < 0.9 ? 1 : 0;
      const reloading = o.reload >= 0;
      const throwing = o.throw >= 0;
      const tu = throwing ? o.throw : -1;
      // shouldered: aiming or firing; otherwise at the low ready; across the chest running
      const readyTo = throwing || reloading ? 0 : Math.max(S.aim, fired);
      S.ready += (readyTo - S.ready) * k(readyTo > S.ready ? 0.07 : 0.16);
      const portTo = !throwing && !reloading && !fired && S.aim < 0.3 ? S.run : 0;
      S.port += (portTo - S.port) * k(0.12);
      S.throwK = tu >= 0 ? smooth(0, 0.16, tu) * (1 - smooth(0.8, 1, tu)) : 0;
      const sh1 = ease(S.ready); // shouldered, 0..1

      // ---- standing, a turn of the view twists the body over planted feet
      const yaw = root.rotation.y;
      if (S.lastYaw === null) S.lastYaw = yaw;
      const dYaw = wrap(yaw - S.lastYaw);
      S.lastYaw = yaw;
      const moving = Math.hypot(fwd, side) > 0.3;
      if (moving || S.slide > 0.05) (S.twist *= 1 - k(0.12)), (S.turning = 0);
      else {
        S.twist = clamp(S.twist - dYaw, -1.3, 1.3);
        // too far round: the feet step after the body
        if (Math.abs(S.twist) > 0.75) S.turning = 1;
        if (S.turning > 0) {
          S.twist *= 1 - k(0.14);
          if (Math.abs(S.twist) < 0.06) S.turning = 0;
        }
      }
      const step = S.turning > 0 ? clamp01(Math.abs(S.twist) * 1.4) : 0;

      // ---- the legs: the clips, then the IK (the model's frame: x the left, z ahead)
      const P = gait.update(dt, { vx: -side, vz: fwd + step * 0.55, crouch: S.crouch });
      turnPose(P, S.twist);
      if (S.slide > 0.01) blendPose(P, SLIDE, ease(S.slide));
      P.hip.x += S.lean * 0.07; // (Q/E: the hips go the other way from the lean)
      const pelvisQ = P.hq.clone();
      const pelvisW = pelvisQ.clone().multiply(restW.get(B.hip));
      const pelvisPos = V(P.hip.x * legU, ankleY + P.hip.y * legU, P.hip.z * legU).sub(pelvisOff.clone().applyQuaternion(pelvisQ));
      W.clear();
      setW(B.hip, pelvisW, pelvisParentQ);
      B.hip.position.copy(pelvisPos).applyMatrix4(pelvisParentInv);
      solveLeg("L", P, pelvisQ, pelvisW, pelvisPos);
      solveLeg("R", P, pelvisQ, pelvisW, pelvisPos);

      // ---- the torso: the aim layer over the clip's chest
      const pitch = o.pitch || 0;
      const tw = tu >= 0 ? throwTwist(tu) : null;
      const blade = -(STANCE.bladeReady + (STANCE.blade - STANCE.bladeReady) * sh1) * (1 - S.port) * (1 - S.throwK) - S.port * 0.12 + (tw ? tw.yaw : 0);
      const lookShare = 0.55 + 0.2 * sh1; // how much of the look the spine takes (the head the rest)
      const fwdLean = S.run * 0.08 * (1 - S.aim) + S.crouch * 0.16 + STANCE.hunch * sh1 + S.hurt * 0.25 - S.slide * 0.25 + (tw ? tw.pitch : 0);
      const roll = S.lean * 0.4 + S.hurt * S.hurtDir * 0.12;
      const br = Math.sin(S.breath * 1.6) * 0.012 * (1 - 0.6 * sh1);
      const sway = 0.6 - 0.35 * sh1; // the clip's chest under a shouldered rifle: steadier
      const chest = Y(blade).multiply(X(-pitch * lookShare + fwdLean + br)).multiply(Z(roll)).multiply(Qn().slerp(P.cq, sway));
      // the spine: from the hips round to the chest, bone by bone
      let parentQ = pelvisW;
      for (const [b, f] of spine) {
        const q = Qn().copy(pelvisQ).slerp(chest, f).multiply(restW.get(b));
        setW(b, q, parentQ);
        parentQ = q;
      }
      const chestW = parentQ;
      // the head: to the aim, the rest of the look; shouldered, down and over onto the stock
      const head = Y(-blade * 0.85 * (1 - S.throwK * 0.6))
        .multiply(X(-pitch * (1 - lookShare) - fwdLean * 0.6 + STANCE.headDown * sh1))
        .multiply(Z(-roll * 0.6 + STANCE.headTilt * sh1))
        .multiply(Qn().slerp(P.dq, 0.3 * (1 - sh1)));
      const headD = chest.clone().multiply(head);
      if (B.neck) {
        const nq = Qn().copy(chest).slerp(headD, 0.45).multiply(restW.get(B.neck));
        setW(B.neck, nq, chestW);
        setW(B.head, headD.clone().multiply(restW.get(B.head)), nq);
      } else setW(B.head, headD.clone().multiply(restW.get(B.head)), chestW);
      // the collarbones: up and forward with a shouldered rifle (the right into the stock, the left reaching)
      for (const [b, s] of [[B.clavR, -1], [B.clavL, 1]]) {
        if (!b) continue;
        const C0 = STANCE.clav;
        const prot = (s > 0 ? C0.protL : C0.protR) * sh1 + 0.03;
        const lift = (s > 0 ? C0.liftL : C0.liftR) * sh1;
        setW(b, chest.clone().multiply(Y(-prot * s)).multiply(Z(lift * s)).multiply(restW.get(b)), chestW);
      }
      wrapper.updateMatrixWorld(true);

      // the chest as it is now, in the root's frame (x the right, -z ahead)
      innerInv.copy(inner.matrixWorld).invert();
      rel.multiplyMatrices(innerInv, B.sp2.matrixWorld).decompose(rp, rq, rs);
      const chestQ = RYQ.clone().multiply(chest).multiply(RYQi);
      const chestP = rp.clone().applyMatrix4(wrapper.matrix).applyMatrix4(tilt.matrix);
      const inChest = (x, y, z) => V(x, y, z).applyQuaternion(chestQ).add(chestP);
      const shoulderR = R.where(armR.S, V()).applyMatrix4(tilt.matrix);
      // the right eye, as the head is now
      rel.multiplyMatrices(innerInv, B.head.matrixWorld).decompose(rp, rq, rs);
      const eyeP = STANCE.eye.clone().applyQuaternion(headD).add(rp).applyMatrix4(wrapper.matrix).applyMatrix4(tilt.matrix);

      // ---- the rifle
      if (o.aimAt) {
        aimL.copy(o.aimAt);
        root.worldToLocal(aimL);
      } else aimL.set(0, 1.5 + Math.sin(pitch) * 10, -Math.cos(pitch) * 10);
      const pocket = STANCE.pocket.clone().applyQuaternion(chestQ).add(shoulderR);
      // (a point too close would turn the rifle sideways)
      tmp.copy(aimL).sub(pocket);
      if (tmp.z > -1.5) tmp.z = -1.5;
      look.lookAt(V(), tmp, AXY);
      const qAim = Qn().setFromRotationMatrix(look);
      tmp.normalize();
      // shouldered: the butt in the pocket, then toward the eye for the cheek weld
      const posAim = pocket.clone().sub(RIFLE.butt.clone().applyQuaternion(qAim));
      {
        const ocular = RIFLE.ocular.clone().applyQuaternion(qAim).add(posAim);
        const d = eyeP.clone().addScaledVector(tmp, STANCE.relief).sub(ocular);
        if (d.length() > 0.08) d.setLength(0.08);
        posAim.addScaledVector(d, STANCE.weld);
      }
      if (api.debug) {
        const ocular0 = RIFLE.ocular.clone().applyQuaternion(qAim).add(posAim);
        api.debug = { eyeToOcular: eyeP.clone().addScaledVector(tmp, STANCE.relief).sub(ocular0).applyQuaternion(chestQ.clone().invert()).toArray().map((v) => +v.toFixed(3)), buttToPocket: RIFLE.butt.clone().applyQuaternion(qAim).add(posAim).sub(pocket).applyQuaternion(chestQ.clone().invert()).toArray().map((v) => +v.toFixed(3)), eyeOverShoulder: eyeP.clone().sub(shoulderR).applyQuaternion(chestQ.clone().invert()).toArray().map((v) => +v.toFixed(3)) };
      }
      // the recoil: back into the shoulder, the muzzle up
      posAim.addScaledVector(tmp, -S.recoil * 0.03);
      const qShot = qAim.clone().multiply(qa.setFromEuler(eul.set(S.recoil * 0.06, 0, 0)));
      // the low ready: turned down about the butt, the muzzle low ahead
      const qLow = qAim.clone().multiply(qa.setFromEuler(eul.set(-STANCE.lowReady, 0.06, 0.04)));
      const posLow = pocket.clone().add(V(0.01, -0.03, 0.02).applyQuaternion(chestQ)).sub(RIFLE.butt.clone().applyQuaternion(qLow));
      const pistol = held0.def.kind === "pistol";
      if (pistol) {
        // a pistol: both arms out (isosceles), the sights on the line from the eye,
        // the grip at arm's length; at the ready, pulled in to the chest, the muzzle down ahead
        posAim.copy(eyeP).addScaledVector(tmp, 0.5).add(V(0, -0.075, 0).applyQuaternion(chestQ)).sub(RIFLE.grip.clone().applyQuaternion(qAim));
        posAim.addScaledVector(tmp, -S.recoil * 0.02);
        posLow.copy(inChest(0.03, -0.12, -0.3)).sub(RIFLE.grip.clone().applyQuaternion(qLow));
      }
      // running: across the chest, the muzzle down and to the left
      const posPort = inChest(STANCE.port.x, STANCE.port.y, STANCE.port.z);
      const qPort = chestQ.clone().multiply(qa.setFromEuler(eul.set(-STANCE.portAng.x, STANCE.portAng.y, STANCE.portAng.z)));
      // a reload: in closer, the magazine well rolled toward the left hand
      const ru = reloading ? o.reload : -1;
      const rk = reloading ? Math.sin(Math.PI * clamp01(ru * 1.15)) : 0;
      const posRel = inChest(STANCE.reload.x, STANCE.reload.y, STANCE.reload.z);
      const qRel = chestQ.clone().multiply(qa.setFromEuler(eul.set(-0.28, 0.25, 0.55)));
      // a throw: low in the left hand alone, the muzzle down ahead, the butt back by the right hip
      // (placed by the left hand: the handguard in it at the left hip, the muzzle down ahead, the stock up along the side)
      const qOne = chestQ.clone().multiply(qa.setFromEuler(eul.set(-STANCE.one.pitch, STANCE.one.yaw, STANCE.one.roll)));
      const posOne = inChest(STANCE.one.hand.x, STANCE.one.hand.y, STANCE.one.hand.z).sub(GRIP.Lnear.elements.slice(12, 15).reduce((v, x, i) => v.setComponent(i, x), V()).applyQuaternion(qOne));

      rifle.position.lerpVectors(posLow, posAim, sh1);
      rifle.quaternion.copy(qLow).slerp(qShot, sh1);
      if (S.port > 1e-3) {
        rifle.position.lerp(posPort, ease(S.port));
        rifle.quaternion.slerp(qPort, ease(S.port));
      }
      if (rk > 0) {
        rifle.position.lerp(posRel, rk);
        rifle.quaternion.slerp(qRel, rk);
      }
      if (S.throwK > 0) {
        rifle.position.lerp(posOne, S.throwK);
        rifle.quaternion.slerp(qOne, S.throwK);
      }
      // walking at the ready, the rifle rides the steps a little
      rifle.position.y += Math.sin(P.phase * Math.PI * 4) * 0.006 * P.move * (1 - sh1);
      rifle.updateMatrix();
      rm.copy(rifle.matrix);

      // ---- the hands
      hmR.multiplyMatrices(rm, GRIP.R);
      // the support hand along the handguard: further out shouldered
      if (held0.def.kind === "pistol") hmL.multiplyMatrices(rm, PISTOL_L);
      else mixM(tM.multiplyMatrices(rm, GRIP.L), magM.multiplyMatrices(rm, LFAR), 0.35 + sh1 * 0.65, hmL);
      if (api.retune) (PISTOL_L = pistolL()), (PP = pistolPoses()), (api.retune = false);
      let leftPose = pistol ? PP.L : PL, rightPose = S.lastFire < 0.12 ? (pistol ? PP.Rfire : PRfire) : pistol ? PP.R : PR, magOut = false;
      if (reloading) {
        // the magazine's place through the reload, in the root's frame
        const c = held0.magC;
        const home = tM.multiplyMatrices(rm, new THREE.Matrix4().makeTranslation(c.x, c.y, c.z)).clone();
        const low = tM.multiplyMatrices(rm, new THREE.Matrix4().makeTranslation(c.x, c.y - 0.14, c.z + 0.02)).clone();
        const pouch = new THREE.Matrix4().compose(inChest(-0.11, 0, 0).add(V(0, -0.36, -0.12)), chestQ.clone().multiply(qa.setFromEuler(eul.set(0.35, 0.2, 0.3))), V(1, 1, 1));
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
      // a throw: the right hand's own way, from the grip and back to it
      held.frag.visible = held.smoke.visible = false;
      // the firing elbow: down by the side at the ready, out and up shouldered (about
      // 45 degrees: the upper arm off the vest, the shoulder's pocket made by it)
      let poleR = inChest(0.55 + 0.25 * sh1, -0.55 + 0.3 * sh1, 0.3 - 0.2 * sh1);
      if (throwing) {
        const frame = (f) => handFrame(f[0].clone().applyQuaternion(chestQ), f[1].clone().applyQuaternion(chestQ), inChest(f[2].x, f[2].y, f[2].z));
        for (let i = 0; i < THROW.length; i++) keyM[i].copy(THROW[i][1] ? frame(THROW[i][1]) : hmR);
        let i = 0;
        while (i < THROW.length - 2 && tu > THROW[i + 1][0]) i++;
        const t = ease(clamp01((tu - THROW[i][0]) / (THROW[i + 1][0] - THROW[i][0])));
        for (let j = 0; j < 4; j++) keyM[clamp(i - 1 + j, 0, THROW.length - 1)].decompose(kp[j], qA, ks);
        keyM[i].decompose(pA, kq[0], ks);
        keyM[i + 1].decompose(pB, kq[1], ks);
        catmull(kp[0], kp[1], kp[2], kp[3], t, pA);
        hmR.compose(pA, kq[0].slerp(kq[1], t), sA.set(1, 1, 1));
        // the elbow: out and down to the vest, up and back drawn, over and down after
        const pDraw = inChest(0.6, 0.25, 0.35), pOver = inChest(0.55, 0.3, -0.15), pDown = inChest(0.3, -0.7, -0.1);
        const wDraw = smooth(0.25, 0.42, tu) * (1 - smooth(0.5, 0.58, tu));
        const wOver = smooth(0.5, 0.56, tu) * (1 - smooth(0.6, 0.7, tu));
        const wDown = smooth(0.6, 0.7, tu) * (1 - smooth(0.85, 1, tu));
        poleR.multiplyScalar(1 - wDraw - wOver - wDown).addScaledVector(pDraw, wDraw).addScaledVector(pOver, wOver).addScaledVector(pDown, wDown);
        const inHand = tu > 0.16 && tu < RELEASE;
        rightPose = inHand ? PLmag : tu > 0.06 && tu < 0.9 ? Popen : PR;
        if (inHand) {
          const g = held[o.throwKind] ?? held.frag;
          g.visible = true;
          g.position.set(0, 0.07, 0.04).applyMatrix4(hmR);
          g.quaternion.setFromRotationMatrix(hmR);
        }
        // the left hand holds the rifle alone: its fingers round the handguard harder
        leftPose = PLmag;
      }
      handW.setFromMatrixPosition(hmR);
      loose.visible = magOut && held0.def.id === "ar15";
      rifle.userData.mag.visible = !magOut;
      toInner.multiplyMatrices(tilt.matrix, wrapper.matrix).invert();
      const shoulder = (arm) => R.where(arm.S, sh).applyMatrix4(tilt.matrix).clone();
      // elbows: the firing one down and a little out (the compact modern hold), the support one under the handguard
      // the support elbow: under the handguard and a little out, not tucked into the ribs
      const poleL = inChest(-0.5 - 0.1 * sh1, -0.75, -0.15 - 0.15 * sh1 - 0.1 * S.throwK);
      solveArm(armR, toInner, shoulder(armR), hmR, poleR, rightPose, false);
      wrapper.updateMatrixWorld(true);
      solveArm(armL, toInner, shoulder(armL), hmL, poleL, leftPose, false);
      // the forearm's twist bones share the hand's roll about the forearm (not its bend at the
      // wrist): the sleeve turns along its length as a forearm does, no candy-wrapper wrists
      for (const [b, arm, share] of twistBones) {
        dq.copy(restL.get(arm.H)).invert().premultiply(arm.H.quaternion);
        const ax = arm.twistAx ?? (arm.twistAx = restP.get(arm.H).clone().sub(restP.get(arm.E)).applyQuaternion(restW.get(arm.E).clone().invert()).normalize());
        const th = 2 * Math.atan2(dq.x * ax.x + dq.y * ax.y + dq.z * ax.z, dq.w);
        b.quaternion.copy(restHi.setFromAxisAngle(ax, wrap(th) * share)).multiply(restL.get(b));
        api.twist && (api.twist[b.name] = +wrap(th).toFixed(2));
      }
    },
    /** Where the throwing (right) hand is now (world): a grenade leaves it. */
    handR(out) {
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
      // (the fall is posed over the rest: what the IK and the aim set goes back to it)
      inner.traverse((b) => b.isBone && b.quaternion.copy(restL.get(b)));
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
      S.twist = S.turning = 0;
      S.lastYaw = null;
      tilt.quaternion.identity();
      tilt.position.set(0, 0, 0);
      tilt.updateMatrix();
      inner.traverse((b) => b.isBone && b.quaternion.copy(restL.get(b)));
    },
  };

  /** The chest's wind-up and throw (radians of yaw and pitch over the hips) at a point of a throw. */
  function throwTwist(u) {
    const wind = smooth(0.25, 0.47, u) * (1 - smooth(0.5, 0.6, u));
    const over = smooth(0.5, 0.62, u) * (1 - smooth(0.72, 0.95, u));
    return { yaw: -0.5 * wind + 0.42 * over, pitch: -0.18 * wind + 0.22 * over };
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
      if (l > 1e-6) rifle.quaternion.premultiply(qc.setFromAxisAngle(tmp2.normalize(), l));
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
