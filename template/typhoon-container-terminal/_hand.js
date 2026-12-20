// lookdev: one first-person hand alone, posed by the query.
// ?side=R|L &c=a,b,c (every finger's curl) &t=a,b,c (thumb) &k=scale &view=palm|back|side|thumb
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { loadSoldierModel, createFirstPersonArms, handFrame, CURL, pose } from "./soldiermodel.js";
const p = new URLSearchParams(location.search);
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(innerWidth, innerHeight);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
document.body.append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x5a6068);
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
const dl = new THREE.DirectionalLight(0xffffff, 2); dl.position.set(1, 2, 1.5); scene.add(dl);
await loadSoldierModel();
const { createActorMaterials } = await import("./actors.js");
const mats = createActorMaterials({ renderer, env: scene.environment, uniforms: {}, plain: true });
const arms = createFirstPersonArms(mats);
scene.add(arms.group);
arms.place(new THREE.Vector3(0, 0, 0.45));
const side = p.get("side") || "R";
const nums = (k, d) => (p.has(k) ? p.get(k).split(",").map(Number) : d);
const c = nums("c", null), t = nums("t", null);
const base = p.has("pose") ? arms.poses[p.get("pose")] : pose({ fingers: [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], thumb: [0, 0, 0], roll: 0.55 });
const ps = { ...base, fingers: c ? [c, c, c, c] : base.fingers, thumb: t || base.thumb };
if (p.has("k")) arms.setHandScale(Number(p.get("k")));
// the hand at the origin: fingers forward (-z), palm facing inward (to -x for the right hand)
const H = handFrame(new THREE.Vector3(0, 0, -1), new THREE.Vector3(side === "R" ? -1 : 1, 0, 0), new THREE.Vector3(0, 0, 0));
arms.solve(side, H, new THREE.Vector3(side === "R" ? 0.3 : -0.3, -0.4, 0.2), ps);
const view = p.get("view") || "side";
const cam = new THREE.PerspectiveCamera(35, innerWidth / innerHeight, 0.005, 20);
const s = side === "R" ? 1 : -1;
const at = { side: [0.35 * s, 0.05, -0.05], palm: [-0.35 * s, 0.02, -0.05], back: [0.3 * s, 0.25, 0.05], thumb: [0, 0.35, -0.05], front: [0, 0.03, -0.4] }[view];
cam.position.set(...at);
cam.lookAt(0, 0, -0.07);
renderer.render(scene, cam);
window.__done = true;
