// Gloved hands and full arms in long sleeves. A hand is modelled once, open,
// in its own frame (wrist at the origin, fingers along +y, the palm facing
// +z, the thumb on +x for a right hand) and curled by joint angles; a left
// hand is the same mesh mirrored. An arm is a two-bone chain solved each
// frame from the shoulder to the wrist, so the sleeve bends at an elbow
// wherever the rifle takes the hand.
import * as THREE from "three";
import { rbox } from "./kit.js";
import { merge } from "./actors.js";

const M = new THREE.Matrix4();
const rotX = (a) => new THREE.Matrix4().makeRotationX(a);
const rotZ = (a) => new THREE.Matrix4().makeRotationZ(a);
const rotY = (a) => new THREE.Matrix4().makeRotationY(a);
const move = (x, y, z) => new THREE.Matrix4().makeTranslation(x, y, z);

/** A glove finger or thumb as capsules chained along +y; returns geometries
 *  (glove) and dorsal guard plates (shell). */
function chain(base, rot0, segs, curls, radii, glove, shell, plates = true) {
  let m = base.clone().multiply(rot0);
  segs.forEach((len, i) => {
    m.multiply(rotX(curls[i]));
    const r = radii[i];
    const cyl = new THREE.CylinderGeometry(r * 0.94, r, len, 10, 1).translate(0, len / 2, 0);
    cyl.applyMatrix4(m);
    const joint = new THREE.SphereGeometry(r * 0.96, 10, 8).translate(0, len, 0);
    joint.applyMatrix4(m);
    glove.push(cyl, joint);
    if (plates && i < 2) {
      // a hard TPR plate over the back of the segment
      const pl = rbox(r * 1.5, 0.0035, len * 0.78, 0.0015, 0, len * 0.5, -(r + 0.0012), 0, 0, 0, 1);
      pl.applyMatrix4(m);
      shell.push(pl);
    }
    m.multiply(move(0, len, 0));
  });
}

/** One right hand, curled. pose: { index, middle, ring, pinky: [a,b,c], thumb: {rot:[x,y,z], curl:[a,b,c]} } */
export function handGeometry(pose) {
  const glove = [], shell = [];
  // the palm and the back of the hand, padded
  glove.push(rbox(0.086, 0.100, 0.030, 0.011, 0, 0.046, 0, 0, 0, 0, 3));
  glove.push(rbox(0.060, 0.034, 0.018, 0.008, 0.012, 0.012, 0.006, 0, 0, 0, 2)); // the heel pad
  // the cuff: a neoprene collar over the sleeve's end, with a strap
  glove.push(new THREE.CylinderGeometry(0.0395, 0.0365, 0.052, 18, 1).translate(0, -0.022, 0));
  shell.push(rbox(0.060, 0.026, 0.0095, 0.004, 0, -0.012, -0.0385, 0, 0, 0, 2)); // the wrist strap
  shell.push(rbox(0.074, 0.030, 0.011, 0.005, 0, 0.074, -0.0185, 0, 0, 0, 2)); // knuckle guard
  for (let i = 0; i < 4; i++) shell.push(rbox(0.012, 0.004, 0.028, 0.0015, 0.0285 - i * 0.0195, 0.052, -0.0195, 0, 0, 0, 1)); // ribs
  const fingers = [
    ["index", 0.0315, [0.043, 0.026, 0.0225], [0.0098, 0.0094, 0.0088]],
    ["middle", 0.0105, [0.047, 0.029, 0.0235], [0.0100, 0.0096, 0.0090]],
    ["ring", -0.0105, [0.043, 0.027, 0.0225], [0.0096, 0.0092, 0.0086]],
    ["pinky", -0.0305, [0.035, 0.022, 0.0195], [0.0088, 0.0084, 0.0078]],
  ];
  for (const [name, x, segs, radii] of fingers) {
    const c = pose[name];
    // the knuckle line is a little splayed, as a hand closes
    chain(move(x, 0.094, 0), new THREE.Matrix4(), segs, c, radii, glove, shell);
  }
  const t = pose.thumb;
  const tb = move(0.040, 0.014, 0.004);
  const tr = rotZ(t.rot[2]).multiply(rotY(t.rot[1])).multiply(rotX(t.rot[0]));
  chain(tb, tr, [0.042, 0.033, 0.027], t.curl, [0.0122, 0.0108, 0.0098], glove, shell, false);
  return { glove: merge(glove), shell: merge(shell) };
}

// Poses. Fingers curl toward the palm (+z) joint by joint.
export const POSES = {
  // right hand on the pistol grip, the trigger finger laid straight along the frame
  grip: {
    index: [0.12, 0.10, 0.06],
    middle: [1.25, 1.40, 0.85],
    ring: [1.30, 1.45, 0.90],
    pinky: [1.30, 1.40, 0.85],
    thumb: { rot: [0.55, -0.35, -0.7], curl: [0.7, 0.55, 0.35] },
  },
  // left hand under the handguard: a C of the fingers, the thumb along the side
  fore: {
    index: [1.05, 1.20, 0.80],
    middle: [1.10, 1.25, 0.85],
    ring: [1.15, 1.30, 0.85],
    pinky: [1.15, 1.25, 0.80],
    thumb: { rot: [0.35, 0.25, -0.55], curl: [0.35, 0.30, 0.2] },
  },
};

/** A hand as a group of two meshes; `left` mirrors it. */
export function createHand(mats, pose, left = false) {
  const { glove, shell } = handGeometry(pose);
  const g = new THREE.Group();
  const a = new THREE.Mesh(glove, mats.glove);
  const b = new THREE.Mesh(shell, mats.shell);
  a.frustumCulled = b.frustumCulled = false;
  g.add(a, b);
  const holder = new THREE.Group();
  holder.add(g);
  if (left) g.scale.x = -1;
  return holder;
}

// ---------------------------------------------------------------- the arm
const UP = new THREE.Vector3(0, 1, 0);
const tmpA = new THREE.Vector3(), tmpB = new THREE.Vector3(), tmpC = new THREE.Vector3(), tmpQ = new THREE.Quaternion();

/** A sleeved arm: upper arm, forearm and the elbow, solved by two-bone IK. */
export function createArm(mats, { upper = 0.30, fore = 0.27, scale = 1, length = 1, shoulder: showShoulder = true } = {}) {
  const L1 = upper * length, L2 = fore * length;
  const g = new THREE.Group();
  const seg = (r0, r1) => {
    const m = new THREE.Mesh(new THREE.CylinderGeometry(r1, r0, 1, 18, 1), mats.cloth);
    m.frustumCulled = false;
    g.add(m);
    return m;
  };
  const upperM = seg(0.043 * scale, 0.039 * scale);
  const foreM = seg(0.039 * scale, 0.0335 * scale);
  const elbow = new THREE.Mesh(new THREE.SphereGeometry(0.0395 * scale, 16, 12), mats.cloth);
  const shoulder = new THREE.Mesh(new THREE.SphereGeometry(0.044 * scale, 16, 12), mats.cloth);
  elbow.frustumCulled = shoulder.frustumCulled = false;
  g.add(elbow);
  if (showShoulder) g.add(shoulder);
  const place = (mesh, a, b, extend = 0) => {
    tmpA.subVectors(b, a);
    const len = tmpA.length() + extend;
    tmpA.normalize();
    mesh.position.copy(a).addScaledVector(tmpA, len / 2);
    mesh.quaternion.setFromUnitVectors(UP, tmpA);
    mesh.scale.set(1, len, 1);
  };
  const reach = new THREE.Vector3();
  const elbowPos = new THREE.Vector3();
  return {
    group: g,
    elbow: elbowPos,
    L1,
    L2,
    /** shoulder, wrist: Vector3 in the group's space; pole: where the elbow points (a direction). */
    solve(S, W, pole) {
      const to = tmpB.subVectors(W, S);
      let d = to.length();
      const dmax = L1 + L2 - 0.002, dmin = Math.abs(L1 - L2) + 0.01;
      const dc = Math.max(dmin, Math.min(dmax, d));
      const u = to.normalize();
      const a = (L1 * L1 - L2 * L2 + dc * dc) / (2 * dc);
      const h = Math.sqrt(Math.max(0, L1 * L1 - a * a));
      // the pole's part across the shoulder-wrist line
      const pp = tmpC.copy(pole).addScaledVector(u, -pole.dot(u));
      if (pp.lengthSq() < 1e-6) pp.set(0, -1, 0).addScaledVector(u, u.y);
      pp.normalize();
      elbowPos.copy(S).addScaledVector(u, a).addScaledVector(pp, h);
      // if the wrist is out of reach the forearm stops where the hand is
      const w = d > dmax ? reach.copy(S).addScaledVector(u, dmax) : W;
      place(upperM, S, elbowPos);
      place(foreM, elbowPos, w, 0.03); // runs a little into the glove's cuff
      elbow.position.copy(elbowPos);
      shoulder.position.copy(S);
    },
  };
}
