// lookdev: a soldier's ragdoll (ragdoll.js) on a patch of apron beside a container.
// window.__drop(o): a fresh soldier at (o.x, o.z) facing o.yaw, killed by a
//   round o.J (N s, world) at o.at ("head" | "chest" | "legs") with velocity o.vel;
//   o.blast: a grenade's push from that point instead.
// window.__run(seconds): steps the physics and poses him.
// window.__view(name, d, h): front | side | back | top | an angle
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { loadRifleModel } from "./rifle.js";
import { loadSoldierModel, createModelSoldier, useRagdolls, CC } from "./soldiermodel.js";
import { loadPhysics, createPhysics, GROUP } from "./physics.js";
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(innerWidth, innerHeight);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.shadowMap.enabled = true;
document.body.append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x6a7078);
const env = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environment = env;
const dl = new THREE.DirectionalLight(0xffffff, 2.2);
dl.position.set(2, 6, 3);
dl.castShadow = true;
dl.shadow.mapSize.set(2048, 2048);
Object.assign(dl.shadow.camera, { left: -4, right: 4, top: 4, bottom: -4 });
scene.add(dl);
scene.add(new THREE.HemisphereLight(0xdde4ee, 0x404040, 1.2));
const ground = new THREE.Mesh(new THREE.PlaneGeometry(30, 30), new THREE.MeshStandardMaterial({ color: 0x555a60, roughness: 0.9 }));
ground.rotation.x = -Math.PI / 2;
ground.receiveShadow = true;
scene.add(ground);
const grid = new THREE.GridHelper(30, 60, 0x222222, 0x3a3d42);
grid.position.y = 0.002;
scene.add(grid);
// a container on its side of the patch: 2.44 wide, 2.59 tall, 6.06 long, at x = 2.2
const box = { cx: 2.2 + 1.22, cz: 0, hx: 1.22, hz: 3.03, ry: 0, ref: { h: 2.59 } };
const cm = new THREE.Mesh(new THREE.BoxGeometry(2.44, 2.59, 6.06), new THREE.MeshStandardMaterial({ color: 0x8a3a2a, roughness: 0.7 }));
cm.position.set(box.cx, 1.295, box.cz);
cm.castShadow = cm.receiveShadow = true;
scene.add(cm);
await Promise.all([loadPhysics(), loadRifleModel(), loadSoldierModel()]);
const { createActorMaterials } = await import("./actors.js");
const mats = createActorMaterials({ renderer, env, uniforms: {}, plain: true });
const physics = createPhysics({ solids: [box], extent: 40, quayZ: -30 });
useRagdolls(physics);
// (the player's capsule out of the way)
physics.player({ x: 50, y: 0, z: 50 });
const camera = new THREE.PerspectiveCamera(40, innerWidth / innerHeight, 0.05, 100);
let sol = null;
const V = (x, y, z) => new THREE.Vector3(x, y, z);
window.__drop = (o = {}) => {
  if (sol) sol.reset(), scene.remove(sol.root);
  sol = createModelSoldier(mats, 0);
  scene.add(sol.root);
  sol.root.traverse((m) => m.isMesh && (m.castShadow = true));
  sol.root.position.set(o.x ?? 0, 0, o.z ?? 0);
  sol.root.rotation.y = o.yaw ?? 0;
  // a few frames of standing, aiming
  for (let i = 0; i < 10; i++) sol.update(1 / 60, { speed: o.speed ?? 0, aim: 1, pitch: 0 });
  sol.root.updateWorldMatrix(true, true);
  const part = { head: CC.B.head, chest: CC.B.sp2, legs: CC.B.calfL, belly: CC.B.waist }[o.at ?? "chest"];
  let bone = null;
  sol.root.traverse((b) => b.isBone && b.name.includes(part) && !bone && (bone = b));
  const point = bone ? bone.getWorldPosition(V(0, 0, 0)) : V(0, 1.3, 0);
  const J = o.J ? V(...o.J) : V(0, 0, 0);
  sol.die(V(0, 0, 1), o.at === "head", { vel: o.vel ? V(...o.vel) : V(0, 0, 0), point, J });
  if (o.blast) physics.blast(V(...o.blast), o.blastK ?? 14, 8.5, GROUP.BODY | GROUP.GUN, true);
  return { point: point.toArray(), parts: sol.ragdoll?.parts.length };
};
window.__run = (secs = 1) => {
  for (let t = 0; t < secs - 1e-9; t += 1 / 60) {
    physics.step(1 / 60);
    sol.update(1 / 60, {});
  }
  sol.root.updateMatrixWorld(true);
  const p = sol.ragdoll.where();
  return { pelvis: p.toArray().map((v) => +v.toFixed(2)), asleep: sol.ragdoll.parts.every((P) => P.rb.isSleeping()), ys: sol.ragdoll.parts.map((P) => P.name + ":" + P.rb.translation().y.toFixed(2)).join(" ") };
};
window.__view = (name = "front", d = 4, h = 1.6) => {
  const c = sol ? sol.ragdoll.where() : V(0, 0.5, 0);
  if (name === "top") camera.position.set(c.x, 6, c.z + 0.01);
  else {
    const a = { front: 0, side: Math.PI / 2, back: Math.PI, left: -Math.PI / 2 }[name] ?? Number(name);
    camera.position.set(c.x + Math.sin(a) * d, h, c.z + Math.cos(a) * d);
  }
  camera.lookAt(c.x, 0.3, c.z);
  renderer.render(scene, camera);
};
// ---- the living: his hit zones (hitzones.js) and how he takes a round
// window.__stand(o): a soldier at (o.x, o.z) facing o.yaw, aiming (o.aim), not dead.
// window.__shoot(from, at, k): a round from `from` toward `at` (world); returns the zone hit.
// window.__live(seconds): time passes for him. window.__zones(true): the capsules drawn.
let zoneMeshes = [];
const zoneMat = new THREE.MeshBasicMaterial({ color: 0x40ff60, wireframe: true, transparent: true, opacity: 0.6, depthTest: false });
window.__stand = (o = {}) => {
  if (sol) sol.reset(), scene.remove(sol.root);
  sol = createModelSoldier(mats, 0);
  scene.add(sol.root);
  sol.root.traverse((m) => m.isMesh && (m.castShadow = true));
  sol.root.position.set(o.x ?? 0, 0, o.z ?? 0);
  sol.root.rotation.y = o.yaw ?? 0;
  for (let i = 0; i < 20; i++) sol.update(1 / 60, { speed: o.speed ?? 0, aim: o.aim ?? 1, pitch: 0 });
  sol.root.updateMatrixWorld(true);
  return true;
};
let standAim = 1;
window.__shoot = (from, at, k = 1, caliber = "5.56") => {
  sol.root.updateMatrixWorld(true);
  const o = V(...from), d = V(...at).sub(o).normalize();
  const h = sol.zones.test(o, d, 100, Math.random());
  if (!h) return null;
  // his helmet or a plate first (armor.js)
  const a = sol.armor.take(h.part, h.normal, d, caliber);
  const yaw = sol.root.rotation.y, c = Math.cos(yaw), sn = Math.sin(yaw);
  const lx = d.x * c - d.z * sn, lz = d.x * sn + d.z * c;
  const p = sol.root.position;
  const side = h.side || Math.max(-1, Math.min(1, ((h.point.x - p.x) * -c + (h.point.z - p.z) * sn) / 0.16));
  const off = sol.react(h.zone, side, V(lx, 0, lz), k * (a?.stopped ? 0.75 : 1));
  return { zone: h.zone, part: h.part, side: +side.toFixed(2), t: +h.t.toFixed(3), off: +off.toFixed(2), armour: a, helmet: sol.armor.helmet, plates: sol.armor.plates.slice() };
};
window.__live = (secs = 0.2, aim = standAim) => {
  for (let t = 0; t < secs - 1e-9; t += 1 / 60) physics.step(1 / 60), sol.update(1 / 60, { speed: 0, aim, pitch: 0 });
  sol.root.updateMatrixWorld(true);
  if (zoneMeshes.length) window.__zones(true);
};
// wounds that stay (soldiermodel wounds): __wound({ legL, armL, armR, low, unarmed }); __walk(s, speed, aim)
window.__wound = (w) => sol.wounds(w, V(0, 0, 0));
window.__walk = (secs = 1, speed = 2, aim = 0.4, pitch = 0) => {
  for (let t = 0; t < secs - 1e-9; t += 1 / 60) physics.step(1 / 60), sol.update(1 / 60, { speed, aim, pitch });
  sol.root.updateMatrixWorld(true);
};
window.__zones = (show = true) => {
  for (const m of zoneMeshes) scene.remove(m);
  zoneMeshes = [];
  if (!show) return;
  sol.zones.pose(Math.random());
  for (const c of sol.zones.caps) {
    const len = c.A.distanceTo(c.B);
    const m = new THREE.Mesh(new THREE.CapsuleGeometry(c.r, len, 4, 10), zoneMat);
    m.position.copy(c.A).add(c.B).multiplyScalar(0.5);
    if (len > 1e-4) m.quaternion.setFromUnitVectors(V(0, 1, 0), c.B.clone().sub(c.A).normalize());
    m.renderOrder = 9;
    scene.add(m);
    zoneMeshes.push(m);
  }
};
window.__look = (name = "front", d = 3.2, h = 1.3, ly = 1.0) => {
  const c = sol.root.position;
  const a = { front: Math.PI, side: Math.PI / 2, back: 0, left: -Math.PI / 2, frontR: Math.PI * 0.75 }[name] ?? Number(name);
  const yaw = sol.root.rotation.y + a;
  camera.position.set(c.x + Math.sin(yaw) * d, h, c.z + Math.cos(yaw) * d);
  camera.lookAt(c.x, ly, c.z);
  renderer.render(scene, camera);
};
window.__physics = physics;
window.__sol = () => sol;
window.__THREE = THREE;
window.__ready = true;
