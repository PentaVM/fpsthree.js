// lookdev only: the weapon models, one per cell, side view.
//   ?file=<url>&cell=W,H&cols=N  (groups = the children of the node holding the guns)
import * as THREE from "three";
import { GLTFLoader as GLTFLoader0 } from "three/addons/loaders/GLTFLoader.js";
import { MeshoptDecoder } from "three/addons/libs/meshopt_decoder.module.js";
class GLTFLoader extends GLTFLoader0 { constructor() { super(); this.setMeshoptDecoder(MeshoptDecoder); } }
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
const q = new URLSearchParams(location.search);
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(1);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
document.body.appendChild(renderer.domElement);
const pm = new THREE.PMREMGenerator(renderer);
const env = pm.fromScene(new RoomEnvironment(), 0.04).texture;
window.__guns = async (file, { cw = 400, ch = 220, cols = 4, only = null, yaw = 0, pitch = 0, zoom = 1 } = {}) => {
  const gltf = await new GLTFLoader().loadAsync(file);
  const root = gltf.scene;
  root.updateMatrixWorld(true);
  // the node with the most children holding meshes = the guns
  let best = root, bn = 0;
  root.traverse((o) => { const n = o.children.filter((c) => { let m = false; c.traverse((d) => (m ||= d.isMesh)); return m; }).length; if (n > bn) (bn = n, best = o); });
  let groups = best.children.filter((c) => { let m = false; c.traverse((d) => (m ||= d.isMesh)); return m; });
  if (bn <= 1 || q.has("whole") || window.__whole) groups = [root];
  if (only) groups = groups.filter((g) => only.includes(g.name));
  const rows = Math.ceil(groups.length / cols);
  renderer.setSize(cw * cols, ch * rows);
  renderer.setScissorTest(true);
  const info = [];
  for (let i = 0; i < groups.length; i++) {
    const g = groups[i];
    const scene = new THREE.Scene();
    scene.environment = env;
    scene.background = new THREE.Color(0x3a3e44);
    scene.add(new THREE.HemisphereLight(0xffffff, 0x404040, 0.6));
    const sun = new THREE.DirectionalLight(0xffffff, 1.6); sun.position.set(1, 2, 3); scene.add(sun);
    const holder = new THREE.Group(); scene.add(holder);
    const clone = g.clone(true);
    // keep its world transform
    g.updateMatrixWorld(true);
    clone.matrixAutoUpdate = false; clone.matrix.copy(g.matrixWorld);
    holder.add(clone);
    holder.updateMatrixWorld(true);
    const box = new THREE.Box3().setFromObject(holder);
    const size = box.getSize(new THREE.Vector3()), c = box.getCenter(new THREE.Vector3());
    let tris = 0; clone.traverse((o) => o.isMesh && (tris += (o.geometry.index ? o.geometry.index.count : o.geometry.attributes.position.count) / 3));
    info.push({ name: g.name, size: size.toArray().map((v) => +v.toFixed(3)), tris });
    // principal axes of the vertices: the longest across the screen, the thinnest toward the camera
    const C = [[0,0,0],[0,0,0],[0,0,0]], m = new THREE.Vector3(); let n = 0; const pts = [];
    clone.traverse((o) => { if (!o.isMesh) return; const a = o.geometry.attributes.position; const mw = o.matrixWorld;
      for (let k = 0; k < a.count; k += Math.max(1, (a.count / 4000) | 0)) { const v = new THREE.Vector3().fromBufferAttribute(a, k).applyMatrix4(mw); pts.push(v); m.add(v); n++; } });
    m.divideScalar(n);
    for (const v of pts) { const d = [v.x - m.x, v.y - m.y, v.z - m.z]; for (let a = 0; a < 3; a++) for (let b = 0; b < 3; b++) C[a][b] += d[a] * d[b]; }
    const E = jacobi(C); // columns = eigenvectors, sorted by value desc
    const e1 = new THREE.Vector3(...E[0]), e3 = new THREE.Vector3(...E[2]);
    let up = new THREE.Vector3().crossVectors(e3, e1).normalize();
    if (q.has("flip")) up.negate();
    // extent along the axes
    let lo = [1e9,1e9,1e9], hi = [-1e9,-1e9,-1e9]; const axs = [e1, up, e3];
    for (const v of pts) axs.forEach((ax, k) => { const t = v.clone().sub(m).dot(ax); lo[k] = Math.min(lo[k], t); hi[k] = Math.max(hi[k], t); });
    const ctr = m.clone(); axs.forEach((ax, k) => ctr.addScaledVector(ax, (lo[k] + hi[k]) / 2));
    const L = Math.max((hi[0] - lo[0]) / (cw / ch), hi[1] - lo[1]) * 1.12;
    const cam = new THREE.OrthographicCamera(-L * cw / ch / 2 / zoom, L * cw / ch / 2 / zoom, L / 2 / zoom, -L / 2 / zoom, -100 * L, 100 * L);
    const dir = e3.clone(); dir.applyAxisAngle(up, yaw);
    cam.position.copy(ctr).addScaledVector(dir, 10 * L); cam.up.copy(up); cam.lookAt(ctr);
    info[info.length - 1].axes = [e1, up, e3].map((v) => v.toArray().map((x) => +x.toFixed(2)));
    const x = (i % cols) * cw, y = (rows - 1 - Math.floor(i / cols)) * ch;
    renderer.setViewport(x, y, cw, ch); renderer.setScissor(x, y, cw, ch);
    renderer.render(scene, cam);
  }
  return info;
};
window.__ready = true;

function jacobi(A) {
  const a = A.map((r) => r.slice()), v = [[1,0,0],[0,1,0],[0,0,1]];
  for (let it = 0; it < 50; it++) {
    let p = 0, qq = 1; for (const [i, j] of [[0,1],[0,2],[1,2]]) if (Math.abs(a[i][j]) > Math.abs(a[p][qq])) (p = i, qq = j);
    if (Math.abs(a[p][qq]) < 1e-12) break;
    const th = 0.5 * Math.atan2(2 * a[p][qq], a[qq][qq] - a[p][p]), c = Math.cos(th), s = Math.sin(th);
    for (let k = 0; k < 3; k++) { const x = a[k][p], y = a[k][qq]; a[k][p] = c * x - s * y; a[k][qq] = s * x + c * y; }
    for (let k = 0; k < 3; k++) { const x = a[p][k], y = a[qq][k]; a[p][k] = c * x - s * y; a[qq][k] = s * x + c * y; }
    for (let k = 0; k < 3; k++) { const x = v[k][p], y = v[k][qq]; v[k][p] = c * x - s * y; v[k][qq] = s * x + c * y; }
  }
  const ev = [0,1,2].map((i) => ({ val: a[i][i], vec: [v[0][i], v[1][i], v[2][i]] })).sort((x, y) => y.val - x.val);
  return ev.map((e) => e.vec);
}

// A gun in weapon space (scripts/weapons/probe.mjs) against a ruler: grid every
// cm, labels every 5 cm, from the right (+x), the left, above or behind.
// marks: [[x,y,z,"label"],...] drawn as red dots.
window.__ruler = async (file, { views = ["right", "left", "top"], cw = 900, ch = 420, marks = [], pad = 0.02, crop = null } = {}) => {
  const gltf = await new GLTFLoader().loadAsync(file + "?" + Math.random());
  const gun = gltf.scene;
  const ex = gun.getObjectByName("gun")?.userData || {};
  for (const [k, v] of Object.entries(ex.points || {})) if (Array.isArray(v) && v.length === 3) marks.push([...v, k]);
  for (const n of window.__hide || []) { const o = gun.getObjectByName(n); if (o) o.visible = false; }
  // crop: [[x0,y0,z0],[x1,y1,z1]], a part of the gun to look at closely
  const box = crop ? new THREE.Box3(new THREE.Vector3(...crop[0]), new THREE.Vector3(...crop[1])) : new THREE.Box3().setFromObject(gun);
  renderer.setSize(cw, ch * views.length);
  renderer.setScissorTest(true);
  const out = [];
  views.forEach((view, i) => {
    const scene = new THREE.Scene();
    scene.environment = env;
    scene.background = new THREE.Color(0x30343a);
    scene.add(new THREE.HemisphereLight(0xffffff, 0x404040, 0.7));
    const sun = new THREE.DirectionalLight(0xffffff, 1.4); sun.position.set(1, 2, 1.5); scene.add(sun);
    scene.add(gun.clone());
    // axes: h (screen right), v (screen up), d (toward the camera)
    const A = { right: ["-z", "y", "x"], left: ["z", "y", "-x"], top: ["-z", "-x", "y"], back: ["x", "y", "z"], front: ["-x", "y", "-z"] }[view];
    const vec = (s) => { const v = new THREE.Vector3(); v[s.slice(-1)] = s[0] === "-" ? -1 : 1; return v; };
    const h = vec(A[0]), v = vec(A[1]), d = vec(A[2]);
    const lo = [box.min.dot(h), box.max.dot(h)].sort((a, b) => a - b), lv = [box.min.dot(v), box.max.dot(v)].sort((a, b) => a - b);
    const w = lo[1] - lo[0] + pad * 2, hh = lv[1] - lv[0] + pad * 2;
    const s = Math.max(w / cw, hh / ch);
    const ch0 = (lo[0] + lo[1]) / 2, cv0 = (lv[0] + lv[1]) / 2;
    const cam = new THREE.OrthographicCamera(-cw * s / 2, cw * s / 2, ch * s / 2, -ch * s / 2, crop ? 2 - Math.max(box.max.dot(d), box.min.dot(d)) - 0.001 : -10, crop ? 2 - Math.min(box.max.dot(d), box.min.dot(d)) + 0.02 : 10);
    cam.position.copy(h.clone().multiplyScalar(ch0)).add(v.clone().multiplyScalar(cv0)).add(d.clone().multiplyScalar(2));
    cam.up.copy(v); cam.lookAt(cam.position.clone().sub(d));
    // grid lines in the plane through the gun's back (away from the camera)
    const pts = [], pts5 = [];
    const back = Math.min(box.min.dot(d), box.max.dot(d)) - 0.01;
    for (let a = Math.floor((ch0 - cw * s / 2) * 100); a <= (ch0 + cw * s / 2) * 100; a++) {
      const arr = a % 5 === 0 ? pts5 : pts;
      const p = h.clone().multiplyScalar(a / 100).add(d.clone().multiplyScalar(back));
      arr.push(p.clone().addScaledVector(v, cv0 - ch * s), p.clone().addScaledVector(v, cv0 + ch * s));
    }
    for (let a = Math.floor((cv0 - ch * s / 2) * 100); a <= (cv0 + ch * s / 2) * 100; a++) {
      const arr = a % 5 === 0 ? pts5 : pts;
      const p = v.clone().multiplyScalar(a / 100).add(d.clone().multiplyScalar(back));
      arr.push(p.clone().addScaledVector(h, ch0 - cw * s), p.clone().addScaledVector(h, ch0 + cw * s));
    }
    scene.add(new THREE.LineSegments(new THREE.BufferGeometry().setFromPoints(pts), new THREE.LineBasicMaterial({ color: 0x454b53 })));
    scene.add(new THREE.LineSegments(new THREE.BufferGeometry().setFromPoints(pts5), new THREE.LineBasicMaterial({ color: 0x6a7480 })));
    // the axes through the origin
    const ax = [h.clone().multiplyScalar(-5), h.clone().multiplyScalar(5), v.clone().multiplyScalar(-5), v.clone().multiplyScalar(5)].map((p) => p.add(d.clone().multiplyScalar(back + 0.001)));
    scene.add(new THREE.LineSegments(new THREE.BufferGeometry().setFromPoints(ax), new THREE.LineBasicMaterial({ color: 0x00c0ff })));
    for (const m of marks) {
      const dot = new THREE.Mesh(new THREE.SphereGeometry(s * 4, 8, 6), new THREE.MeshBasicMaterial({ color: 0xff2020, depthTest: false }));
      dot.position.set(m[0], m[1], m[2]); dot.renderOrder = 9; scene.add(dot);
    }
    const y0 = (views.length - 1 - i) * ch;
    renderer.setViewport(0, y0, cw, ch); renderer.setScissor(0, y0, cw, ch);
    renderer.render(scene, cam);
    out.push({ view, h: A[0], v: A[1], hRange: [ch0 - cw * s / 2, ch0 + cw * s / 2].map((x) => +x.toFixed(3)), vRange: [cv0 - ch * s / 2, cv0 + ch * s / 2].map((x) => +x.toFixed(3)), cmPerPx: +(s * 100).toFixed(4) });
  });
  return out;
};

// The sight picture: the eye on the line through the rear and front sights,
// `relief` behind the rear one, looking down it at a target 25 m away.
window.__sightPic = async (file, { relief = 0.08, fov = 30, cw = 480, ch = 360, cols = 1, i = 0, total = 1, label = "" } = {}) => {
  const gltf = await new GLTFLoader().loadAsync(file + "?" + Math.random());
  const gun = gltf.scene;
  const ex = gun.getObjectByName("gun")?.userData || {};
  const P = ex.points;
  const rear = new THREE.Vector3(...P.rear), front = new THREE.Vector3(...P.front);
  const dir = front.clone().sub(rear).normalize();
  const eye = rear.clone().addScaledVector(dir, -relief);
  const scene = new THREE.Scene();
  scene.environment = env;
  scene.background = new THREE.Color(0x8fa3b8);
  scene.add(new THREE.HemisphereLight(0xffffff, 0x404040, 0.8));
  const sun = new THREE.DirectionalLight(0xffffff, 1.5); sun.position.set(1, 2, 1); scene.add(sun);
  scene.add(gun);
  // a target: a black disc with a white ring, 25 m down the sight line
  const tgt = new THREE.Group();
  tgt.add(new THREE.Mesh(new THREE.CircleGeometry(0.25, 32), new THREE.MeshBasicMaterial({ color: 0x111111 })));
  const ring = new THREE.Mesh(new THREE.RingGeometry(0.3, 0.5, 32), new THREE.MeshBasicMaterial({ color: 0xffffff })); tgt.add(ring);
  tgt.position.copy(eye).addScaledVector(dir, 25); tgt.lookAt(eye); scene.add(tgt);
  const cam = new THREE.PerspectiveCamera(fov, cw / ch, 0.01, 100);
  cam.position.copy(eye); cam.up.set(0, 1, 0); cam.lookAt(eye.clone().add(dir));
  const rows = Math.ceil(total / cols);
  if (i === 0) { renderer.setSize(cw * cols, ch * rows); renderer.setScissorTest(true); renderer.setClearColor(0); renderer.clear(); }
  const x = (i % cols) * cw, y = (rows - 1 - Math.floor(i / cols)) * ch;
  renderer.setViewport(x, y, cw, ch); renderer.setScissor(x, y, cw, ch);
  renderer.render(scene, cam);
  return { dir: dir.toArray().map((v) => +v.toFixed(4)), pitchDeg: +(Math.asin(dir.y) * 57.3).toFixed(2), yawDeg: +(Math.atan2(dir.x, -dir.z) * 57.3).toFixed(2) };
};
