// lookdev: the viewmodel alone, from the eye and from outside.
// ?view=eye|side|top|front|back  &aim=0..1  &reload=seconds &dry=1 &sprint=1 &m=ar15 (raw model)
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { loadRifleModel, gltfLoader } from "./rifle.js";
import { loadSoldierModel } from "./soldiermodel.js";
import { createViewmodel, POSE, SHOULDERS, RT } from "./viewmodel.js";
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
await Promise.all([loadRifleModel(), loadSoldierModel()]);
const { createActorMaterials } = await import("./actors.js");
const mats = createActorMaterials({ renderer, env, uniforms: {}, plain: true });
const camera = new THREE.PerspectiveCamera(104, innerWidth / innerHeight, 0.06, 100);
scene.add(camera);
const fxlog = [];
if (p.has("hp")) {
  const [x, y, z, yaw, pitch, roll] = p.get("hp").split(",").map(Number);
  POSE.hip.pos.set(x, y, z);
  Object.assign(POSE.hip, { yaw, pitch, roll });
}
if (p.has("rt")) { const v = p.get("rt").split(",").map(Number); Object.assign(RT, { x: v[0], y: v[1], z: v[2], roll: v[3], pitch: v[4], yaw: v[5] }); }
if (p.has("sh")) SHOULDERS.hip.set(...p.get("sh").split(",").map(Number));
if (p.has("fovh")) camera.userData.vmFov = Number(p.get("fovh"));
const vm = createViewmodel({ camera, mats, fx: { dropMagazine: () => fxlog.push("drop") } });
const aim = Number(p.get("aim") || 0), rl = Number(p.get("reload") || -1);
const events = (n) => fxlog.push(n);
for (let i = 0; i < 60; i++) vm.update(1 / 60, { aiming: aim > 0.5, speed: p.has("sprint") ? 4.4 : 0, phase: 0, running: p.has("sprint"), events });
if (rl >= 0) {
  if (p.has("dry")) for (let i = 0; i < 1; i++) vm.fire(true);
  vm.startReload(p.has("dry"));
  for (let t = 0; t < rl; t += 1 / 60) vm.update(1 / 60, { aiming: false, speed: 0, phase: 0, running: false, events });
}
if (p.has("fire")) { vm.fire(); vm.update(0.02, { aiming: aim > 0.5, speed: 0, phase: 0, running: false }); }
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
renderer.render(scene, cam);
window.__done = fxlog;
