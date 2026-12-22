// lookdev: the third-person character alone, lit, on a grid.
// window.__sim(o, seconds): drives character.update with o (fwd, side, aim,
// pitch, crouch, run, reload, throw, lean, slide, yaw...) for that long;
// o.throwTo / o.reloadTo run a throw or reload from o.throw / o.reload on.
// window.__view(name, d, h): back | backR (over the right shoulder) | side | left | front | top
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { loadRifleModel } from "./rifle.js";
import { loadCharacterModel, createCharacter, STANCE } from "./character.js";
import { loadLocomotion } from "./locomotion.js";
import { loadGrenadeModels } from "./grenades.js";
import { loadWeapons } from "./weapons.js";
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
dl.position.set(2, 4, 3);
dl.castShadow = true;
dl.shadow.mapSize.set(2048, 2048);
Object.assign(dl.shadow.camera, { left: -2, right: 2, top: 2, bottom: -2 });
scene.add(dl);
scene.add(new THREE.HemisphereLight(0xdde4ee, 0x404040, 1.2));
const ground = new THREE.Mesh(new THREE.PlaneGeometry(20, 20), new THREE.MeshStandardMaterial({ color: 0x555a60, roughness: 0.9 }));
ground.rotation.x = -Math.PI / 2;
ground.receiveShadow = true;
scene.add(ground);
const grid = new THREE.GridHelper(20, 40, 0x222222, 0x3a3d42);
grid.position.y = 0.002;
scene.add(grid);
await Promise.all([loadRifleModel(), loadCharacterModel(), loadLocomotion(), loadGrenadeModels(), loadWeapons()]);
const { createActorMaterials } = await import("./actors.js");
const mats = createActorMaterials({ renderer, env, uniforms: {}, plain: true });
const hero = createCharacter(mats);
scene.add(hero.root);
const camera = new THREE.PerspectiveCamera(40, innerWidth / innerHeight, 0.05, 100);
const aimAt = new THREE.Vector3();
const base = { speed: 0, fwd: 0, side: 0, aim: 0, pitch: 0, crouch: 0, run: 0, reload: -1, lean: 0, slide: 0, throw: -1, throwKind: "frag" };
let yaw = 0;
window.__sim = (o = {}, secs = 1, dt = 1 / 60) => {
  const q = { ...base, ...o };
  let t = 0;
  const marks = [];
  for (; t < secs - 1e-9; t += dt) {
    if (o.yawRate) yaw += o.yawRate * dt;
    if (o.fire && Math.floor((t + dt) * (o.fire)) > Math.floor(t * o.fire)) hero.fire();
    hero.root.rotation.y = yaw;
    const f = Math.max(-1, Math.min(1, t / secs));
    if (o.throwTo !== undefined) q.throw = o.throw + (o.throwTo - o.throw) * f;
    if (o.reloadTo !== undefined) q.reload = o.reload + (o.reloadTo - o.reload) * f;
    q.speed = Math.hypot(q.fwd, q.side);
    lastPitch = q.pitch;
    lastCrouch = q.crouch;
    // the crosshair's point: straight along the look, 20 m off
    aimAt.set(-Math.sin(yaw) * Math.cos(q.pitch) * 20, 1.55 + Math.sin(q.pitch) * 20, -Math.cos(yaw) * Math.cos(q.pitch) * 20);
    q.aimAt = aimAt;
    hero.update(dt, q);
  }
  hero.root.updateMatrixWorld(true);
  return marks;
};
let lastPitch = 0, lastCrouch = 0;
// the game's own third-person camera (main.js): over the right shoulder, back along the look
window.__game = (aimK = 0, fov, sideO, upO) => {
  const side = sideO ?? 0.55 + aimK * 0.13, dist = (2.3 - lastCrouch * 0.3) * (1 - aimK * 0.42);
  camera.fov = fov ?? 44 / (1 + 0.32 * aimK);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
  const f = new THREE.Vector3(0, Math.sin(lastPitch), -Math.cos(lastPitch));
  camera.position.set(side, 1.42 - 0.36 * lastCrouch + 0.24 + (upO ?? 0.1 - 0.18 * aimK), 0).addScaledVector(f, -dist);
  camera.lookAt(camera.position.clone().add(f));
  renderer.render(scene, camera);
  camera.fov = 40;
  camera.updateProjectionMatrix();
};
window.__view = (name = "backR", d = 3, h = 1.4, ly = 1.1) => {
  if (name === "game") return window.__game(d === 3 ? 0 : d);
  const a = { back: 0, backR: 0.45, side: -Math.PI / 2, left: Math.PI / 2, front: Math.PI, frontR: Math.PI * 0.8, frontL: -Math.PI * 0.8, top: 0 }[name] ?? Number(name);
  const ax = a + yaw;
  camera.position.set(Math.sin(ax) * d, h, Math.cos(ax) * d);
  camera.lookAt(0, ly, 0);
  renderer.render(scene, camera);
};
window.__hero = hero;
const w0 = new URLSearchParams(location.search).get("w");
if (w0) hero.setWeapon(w0);
window.__STANCE = STANCE;
window.__THREE = THREE;
window.__ready = true;
// a camera anywhere, looking at a point (the root's frame: -z ahead); hand: "R" | "L" looks at that palm
window.__cam = (p, t, fov = 40) => {
  if (t === "R") t = hero.handR(new THREE.Vector3()).toArray();
  camera.fov = fov;
  camera.updateProjectionMatrix();
  camera.position.set(...p);
  camera.lookAt(...t);
  renderer.render(scene, camera);
  camera.fov = 40;
  camera.updateProjectionMatrix();
};
