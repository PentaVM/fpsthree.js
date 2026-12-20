// lookdev: the viewmodel alone, from the eye and from outside.
// ?view=eye|side|top|front|back  &aim=0..1  &reload=seconds &dry=1 &sprint=1 &m=ar15 (raw model)
// &w=<weapon id> (weapons.js) &shells=n (a shotgun's reload)
import * as THREE from "three";
import * as GRASP from "./grasp.js";
import { GRIP, handFrame } from "./soldiermodel.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { loadRifleModel, gltfLoader } from "./rifle.js";
import { loadSoldierModel } from "./soldiermodel.js";
import { createViewmodel, POSE, SHOULDERS, RT, CARRIES } from "./viewmodel.js";
const p = new URLSearchParams(location.search);
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(innerWidth, innerHeight);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
document.body.append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x5a6068);
const env = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environment = env;
const dl = new THREE.DirectionalLight(0xffffff, 2); dl.position.set(1, 2, 1.5); scene.add(dl);
dl.layers.enableAll();
const W = p.get("w") || "ar15";
const { loadWeapons } = await import("./weapons.js");
const { loadGrenadeModels } = await import("./grenades.js");
await Promise.all([loadRifleModel(), loadSoldierModel(), W === "ar15" ? null : loadWeapons([W]), p.has("thr") ? loadGrenadeModels() : null]);
const { createActorMaterials } = await import("./actors.js");
const mats = createActorMaterials({ renderer, env, uniforms: {}, plain: true });
const camera = new THREE.PerspectiveCamera(104, innerWidth / innerHeight, 0.06, 100);
scene.add(camera);
const fxlog = [];
if (p.has("spp")) {
  const [x, y, z, yaw, pitch, roll] = p.get("spp").split(",").map(Number);
  POSE.sprint.pos.set(x, y, z);
  Object.assign(POSE.sprint, { yaw, pitch, roll });
}
if (p.has("hp")) {
  const [x, y, z, yaw, pitch, roll] = p.get("hp").split(",").map(Number);
  CARRIES[0].pos.set(x, y, z);
  Object.assign(CARRIES[0], { yaw, pitch, roll });
}
if (p.has("rt")) { const v = p.get("rt").split(",").map(Number); Object.assign(RT, { x: v[0], y: v[1], z: v[2], roll: v[3], pitch: v[4], yaw: v[5] }); }
if (p.has("sh")) CARRIES[0].sh.set(...p.get("sh").split(",").map(Number));
if (p.has("fovh")) camera.userData.vmFov = Number(p.get("fovh"));
const vm = createViewmodel({ camera, mats, weapon: W, fx: { dropMagazine: () => fxlog.push("drop") } });
window.__vm = vm;
// &sight=1: the holographic sight (the scope flipped aside); &carry=0..3
if (p.has("sight")) vm.sight = Number(p.get("sight"));
if (p.has("carry")) vm.carry = Number(p.get("carry"));
window.__THREE = THREE;
window.__GRASP = GRASP;
window.__GRIP = GRIP;
window.__handFrame = handFrame;
const gi = vm.grip.info, f2 = (a) => a.map((x) => +x.toFixed(2));
console.log("GRIP", JSON.stringify({ ms: gi.ms | 0, tris: gi.tris, gaps: gi.gaps.map((g) => +g.toFixed(4)), R: gi.R.fingers.map(f2), Rt: f2(gi.R.thumb), Rf: f2(gi.Rf.fingers[0]), L: gi.L.fingers.map(f2), Lt: f2(gi.L.thumb), Lm: gi.Lm.fingers.map(f2), touch: [gi.R.touch, gi.Rf.touch, gi.L.touch, gi.Lm.touch], splayF: gi.Rf.splay }));
const aim = Number(p.get("aim") || 0), rl = Number(p.get("reload") || -1);
const events = (n) => fxlog.push(n);
for (let i = 0; i < 60; i++) vm.update(1 / 60, { aiming: aim > 0.5, speed: p.has("sprint") ? 4.4 : 0, phase: Number(p.get("ph") || 0), running: p.has("sprint"), events, crouch: p.has("crouch") ? 1 : 0 });
if (rl >= 0) {
  if (p.has("dry")) for (let i = 0; i < 1; i++) vm.fire(true);
  vm.startReload(p.has("dry"), Number(p.get("shells") || 3));
  for (let t = 0; t < rl; t += 1 / 60) vm.update(1 / 60, { aiming: false, speed: 0, phase: 0, running: false, events });
}
if (p.has("insp")) {
  vm.inspect();
  for (let t = 0; t < Number(p.get("insp")); t += 1 / 60) vm.update(1 / 60, { aiming: false, speed: 0, phase: 0, running: false, events });
}
if (p.has("low")) {
  vm.lowered = true;
  for (let i = 0; i < 90; i++) vm.update(1 / 60, { aiming: false, speed: 0, phase: 0, running: false, events });
}
if (p.has("thr")) {
  vm.throwGrenade(p.get("kind") || "frag");
  for (let t = 0; t < Number(p.get("thr")); t += 1 / 60) vm.update(1 / 60, { aiming: false, speed: 0, phase: 0, running: false, events });
}
if (p.has("fire")) { vm.fire(); vm.update(0.02, { aiming: aim > 0.5, speed: 0, phase: 0, running: false }); }
// &pump=t: a shot, then t seconds of the stroke that follows it
if (p.has("pump")) {
  vm.fire();
  for (let t = 0; t < Number(p.get("pump")); t += 1 / 60) vm.update(1 / 60, { aiming: aim > 0.5, speed: 0, phase: 0, running: false, events: (n) => console.log("EV " + n) });
}
camera.updateMatrixWorld(true);
const view = p.get("view") || "eye";
let cam = vm.cam;
if (view !== "eye") {
  cam = new THREE.PerspectiveCamera(Number(p.get("fov") || 40), innerWidth / innerHeight, 0.01, 50);
  cam.layers.enableAll();
  const d = Number(p.get("d") || 1.1);
  const c = { side: [d, 0, -0.25], left: [-d, 0, -0.25], top: [0.05, d, -0.25], front: [0.15, 0.1, -d - 0.3], back: [0.15, 0.25, d * 0.6], low: [0.5, -0.6, -0.4] }[view];
  cam.position.set(...c);
  if (view === "top") cam.up.set(0, 0, -1);
  cam.lookAt(Number(p.get("lx") || 0.05), Number(p.get("ly") || -0.12), Number(p.get("lz") || -0.3));
}
if (p.has("rv")) {
  // a camera in the rifle's own space: rv its place, rlook what it looks at
  cam = new THREE.PerspectiveCamera(Number(p.get("fov") || 40), innerWidth / innerHeight, 0.005, 50);
  cam.layers.enableAll();
  vm.rifle.updateMatrixWorld(true);
  cam.position.copy(vm.rifle.localToWorld(new THREE.Vector3(...p.get("rv").split(",").map(Number))));
  cam.up.copy(new THREE.Vector3(0, 1, 0).transformDirection(vm.rifle.matrixWorld));
  cam.lookAt(vm.rifle.localToWorld(new THREE.Vector3(...(p.get("rlook") || "0,-0.08,0.06").split(",").map(Number))));
}
if (p.has("axes")) {
  const { GRIP } = await import("./soldiermodel.js");
  vm.rifle.updateMatrix();
  for (const k of ["R", "L"]) {
    const ax = new THREE.AxesHelper(0.08);
    ax.matrixAutoUpdate = false;
    ax.matrix.multiplyMatrices(vm.rifle.matrix, GRIP[k]);
    ax.layers.enableAll();
    ax.material.depthTest = false;
    ax.renderOrder = 99;
    vm.root.add(ax);
  }
}
if (p.has("aimfov")) vm.cam.fov = Number(p.get("aimfov"));
// &noL=1 / &noR=1: one hand hidden (to see the other's grip)
for (const k of ["L", "R"]) if (p.has("no" + k)) vm.arms.hands[k].mesh.visible = false;
// &ghost=1: the gun see-through (the hands' grip on it)
if (p.has("ghost")) vm.rifle.traverse((o) => o.isMesh && (o.material = Object.assign(o.material.clone(), { transparent: true, opacity: 0.25, depthWrite: false })));
renderer.render(scene, cam);
window.__done = fxlog;
