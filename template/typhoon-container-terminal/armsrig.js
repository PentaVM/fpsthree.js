// The player's arms: the sleeved, gloved model from assets/arms.glb, posed in code.
// "Gloves for fps game" by bobeer (https://sketchfab.com/bobeer), CC BY 4.0.
//
// The file is a skinned pair of arms with a 47-bone rig and no animation, built
// hanging straight down in centimetres, facing +z. Here it is scaled to metres,
// turned to face -z like a camera, and each arm is solved every frame:
//   shoulder -> elbow -> wrist  : two-bone IK toward the wrist the hand needs
//   wrist / hand                : turned to the hand frame the rifle asks for
//   fingers                     : curled about the palm by the angles given
// so the sleeves bend at the elbow and the gloves close on the grips.
import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { clone as cloneSkinned } from "three/addons/utils/SkeletonUtils.js";

export const ARMS = {
  url: "./assets/arms.glb",
  scale: 0.0112, // model centimetres to metres, a little over life size (it is a first-person view)
};
let PROTO = null;

/** Load the arms once. Resolves to true when they will be used. */
export async function loadArmsModel(url = ARMS.url) {
  try {
    const gltf = await new GLTFLoader().loadAsync(url);
    PROTO = gltf.scene;
    return true;
  } catch (err) {
    console.warn("arms model not loaded, using the code-built arms:", err);
    PROTO = null;
    return false;
  }
}
export const armsModel = () => !!PROTO;

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const Q = () => new THREE.Quaternion();

const kids = (b) => b.children.filter((c) => c.isBone);
const chain = (b, n) => {
  const out = [];
  while (b && out.length < n) (out.push(b), (b = kids(b)[0]));
  return out;
};
const basisQ = (x, y, z) => new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(x, y, z));
const arc = (a, b) => new THREE.Quaternion().setFromUnitVectors(a, b);

/**
 * Reads one arm off a skeleton and keeps its rest pose in the model's own frame.
 * bones: { S shoulder (upper arm), E elbow, W wrist, H hand (== W when the hand bone is the wrist),
 *          fingers: [[b,b,b] x4], thumb: [b,b,b], root: the shoulder bone's parent }
 * palm: the rest direction the palm faces; fingerDir: the rest direction the fingers point.
 */
export function armFromBones(inner, bones, sign, palm, fingerDir = V(0, -1, 0)) {
  const { S, E, W, H, fingers, thumb } = bones;
  const rest = new Map();
  const wp = new THREE.Vector3(), wq = new THREE.Quaternion(), ws = new THREE.Vector3();
  const inv = inner.matrixWorld.clone().invert();
  const remember = (b) => {
    new THREE.Matrix4().multiplyMatrices(inv, b.matrixWorld).decompose(wp, wq, ws);
    rest.set(b, { p: wp.clone(), q: wq.clone() });
  };
  [S, E, W, H, ...fingers.flat(), ...thumb, S.parent].forEach(remember);
  const n0 = palm.clone().normalize(), f0 = fingerDir.clone().normalize();
  // x thumb side, y fingers, z palm (a left hand's thumb is at -x)
  const frame0 = basisQ(new THREE.Vector3().crossVectors(f0, n0), f0, n0);
  return { S, E, W, H, fingers, thumb, rest, n0, f0, frame0, sign, l1: rest.get(E).p.distanceTo(rest.get(S).p), l2: rest.get(W).p.distanceTo(rest.get(E).p) };
}

function readArm(inner, shoulderName, sign) {
  const S = inner.getObjectByName(shoulderName);
  const E = kids(S)[0], W = kids(E)[0], H = kids(W)[0];
  const [idx, mid, ring, pinky, thumb] = kids(H);
  // the palm faces the body: -x for the +x arm (the character's left), +x for the other
  return armFromBones(inner, { S, E, W, H, fingers: [idx, mid, ring, pinky].map((b) => chain(b, 3)), thumb: chain(thumb, 3) }, sign, V(-sign, 0, 0));
}

const _p = V(0, 0, 0), _q = Q(), _s = V(1, 1, 1), _m4 = new THREE.Matrix4();
/** Sets a bone's world rotation (model frame) given its parent's already-set world rotation. */
const setWorld = (bone, worldQ, parentWorldQ) => {
  bone.quaternion.copy(parentWorldQ).invert().multiply(worldQ);
};

/**
 * Poses one arm. shoulder / pole are points and hand a Matrix4 in the space toInner maps into the model's frame
 * (hand: x thumb side, y fingers, z palm normal, at the palm). moveShoulder puts the shoulder bone at `shoulder`;
 * otherwise the arm hangs from wherever its shoulder bone already is (a body that is posed first).
 */
export function solveArm(arm, toInner, shoulder, hand, pole, pose, moveShoulder = true) {
  const { S, E, W, H, rest } = arm;
  _m4.multiplyMatrices(toInner, hand);
  _m4.decompose(_p, _q, _s);
  const palm = _p.clone();
  const Rd = _q.clone().normalize().multiply(arm.frame0.clone().invert()); // rest -> wanted
  const palmRest = rest.get(H).p.clone().add(pose.palm(arm));
  const handPos = palm.clone().sub(palmRest.clone().sub(rest.get(H).p).applyQuaternion(Rd));
  const wristPos = handPos.clone().sub(rest.get(H).p.clone().sub(rest.get(W).p).applyQuaternion(Rd));

  const sP = shoulder.clone().applyMatrix4(toInner);
  const poleP = pole.clone().applyMatrix4(toInner);
  const d0 = wristPos.clone().sub(sP);
  const d = d0.length();
  const dir = d0.clone().multiplyScalar(1 / Math.max(d, 1e-6));
  const dd = THREE.MathUtils.clamp(d, Math.abs(arm.l1 - arm.l2) + arm.l1 * 0.02, (arm.l1 + arm.l2) * 0.998);
  const a = (arm.l1 * arm.l1 - arm.l2 * arm.l2 + dd * dd) / (2 * dd);
  const h = Math.sqrt(Math.max(arm.l1 * arm.l1 - a * a, 0));
  const pv = poleP.clone().sub(sP);
  pv.addScaledVector(dir, -pv.dot(dir));
  if (pv.lengthSq() < 1e-8) pv.set(0, -1, 0).addScaledVector(dir, dir.y);
  pv.normalize();
  const elbow = sP.clone().addScaledVector(dir, a).addScaledVector(pv, h);
  const wrist = sP.clone().addScaledVector(dir, dd);

  const rootQ = rest.get(S.parent).q;
  if (moveShoulder) S.position.copy(sP).sub(rest.get(S.parent).p).applyQuaternion(rootQ.clone().invert());
  const dirSE0 = rest.get(E).p.clone().sub(rest.get(S).p).normalize();
  const dirSE = elbow.clone().sub(sP).normalize();
  const parentQ = arm.parentQ ? arm.parentQ() : rootQ; // the parent's world rotation as the body has posed it
  const qS = arc(dirSE0, dirSE).multiply(rest.get(S).q);
  setWorld(S, qS, parentQ);

  const dirEW0 = rest.get(W).p.clone().sub(rest.get(E).p).normalize();
  const dirEW = wrist.clone().sub(elbow).normalize();
  const arcE = arc(dirEW0, dirEW);
  const nF = arm.n0.clone().applyQuaternion(arcE);
  const nH = arm.n0.clone().applyQuaternion(Rd);
  nF.addScaledVector(dirEW, -nF.dot(dirEW)).normalize();
  nH.addScaledVector(dirEW, -nH.dot(dirEW)).normalize();
  const roll = Math.atan2(dirEW.dot(new THREE.Vector3().crossVectors(nF, nH)), nF.dot(nH));
  const qE = new THREE.Quaternion().setFromAxisAngle(dirEW, roll * pose.roll).multiply(arcE).multiply(rest.get(E).q);
  setWorld(E, qE, qS);

  const qW = Rd.clone().multiply(rest.get(W).q);
  setWorld(W, qW, qE);
  let qH = qW;
  if (H !== W) {
    qH = Rd.clone().multiply(rest.get(H).q);
    setWorld(H, qH, qW);
  }
  const axis = new THREE.Vector3().crossVectors(arm.f0, arm.n0).normalize();
  const curlChain = (bones, angles, ax, pQ) => {
    let cum = 0, pq = pQ;
    for (let i = 0; i < bones.length; i++) {
      cum += angles[i] || 0;
      const wq = Rd.clone().multiply(new THREE.Quaternion().setFromAxisAngle(ax, cum)).multiply(rest.get(bones[i]).q);
      setWorld(bones[i], wq, pq);
      pq = wq;
    }
  };
  for (let i = 0; i < 4; i++) curlChain(arm.fingers[i], pose.fingers[i], axis, qH);
  curlChain(arm.thumb, pose.thumb, pose.thumbAxis ? pose.thumbAxis(arm) : axis, qH);
  return { elbow, wrist, reach: d, dd };
}

export const POSE0 = {
  palm: () => V(0, 0, 0),
  roll: 0.5,
  fingers: [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]],
  thumb: [0, 0, 0],
};

/** Two arms, in a group whose origin is the viewmodel's origin. */
export function createArmsRig(mats, { scale = ARMS.scale } = {}) {
  const wrapper = new THREE.Group();
  wrapper.name = "arms";
  const inner = cloneSkinned(PROTO);
  wrapper.add(inner);
  wrapper.updateMatrixWorld(true);
  inner.traverse((o) => {
    if (!o.isSkinnedMesh) return;
    o.frustumCulled = false; // bones move them far from the bind pose's bounds
    o.material = mats.adopt(o.material);
    o.renderOrder = 1;
  });
  const L = readArm(inner, "joint_00", +1); // +x in the file: the character's left
  const R = readArm(inner, "joint24_023", -1);
  // the whole thing faces -z, scaled to metres
  wrapper.rotation.y = Math.PI;
  wrapper.scale.setScalar(scale);
  wrapper.updateMatrixWorld(true);
  const toInner = new THREE.Matrix4().copy(wrapper.matrix).invert();

  return {
    group: wrapper,
    left: L,
    right: R,
    /**
     * side: "L" or "R"; shoulder and pole are points in the viewmodel's space; hand is a Matrix4
     * (x thumb side, y fingers, z palm normal) at the palm; pose gives the finger curls.
     */
    solve(side, shoulder, hand, pole, pose = POSE0) {
      wrapper.updateMatrixWorld(true);
      solveArm(side === "L" ? L : R, toInner, shoulder, hand, pole, { ...POSE0, ...pose });
    },
  };
}
