// Loose things on the apron that answer to the world: traffic cones, steel
// drums, wooden crates, jerrycans. Each is a rigid body in the physics world
// (physics.js, Rapier) with its real shape, mass and inertia, its material's
// bounce and grip: a cone shot at its top tips over and rolls on its base's
// edge, a drum falls and rolls away, a crate lands flat and stays. They hit
// the containers' sides (and land on top of a stack), knock into one another
// and into the fallen soldiers, the player walks into them and shoves them
// aside, and every round that reaches one pushes it at the point it hit.
// Bodies at rest sleep until something wakes them, so a still yard costs nothing.
import * as THREE from "three";
import { gapTo } from "./engine.js";
import { GROUP, groups } from "./physics.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);

// ---------------------------------------------------------------- the things
/** A geometry with a colour per vertex, from parts { geo, color }. */
function painted(parts) {
  const geos = parts.map(({ geo, color }) => {
    const g = geo.index ? geo.toNonIndexed() : geo;
    const c = new THREE.Color(color);
    const n = g.attributes.position.count, col = new Float32Array(n * 3);
    for (let i = 0; i < n; i++) col.set([c.r, c.g, c.b], i * 3);
    g.setAttribute("color", new THREE.BufferAttribute(col, 3));
    if (!g.attributes.uv) g.setAttribute("uv", new THREE.BufferAttribute(new Float32Array(n * 2), 2));
    return g;
  });
  const out = new THREE.BufferGeometry();
  for (const k of ["position", "normal", "color", "uv"]) {
    const size = geos[0].attributes[k].itemSize;
    const arr = new Float32Array(geos.reduce((s, g) => s + g.attributes[k].count * size, 0));
    let o = 0;
    for (const g of geos) arr.set(g.attributes[k].array, o), (o += g.attributes[k].array.length);
    out.setAttribute(k, new THREE.BufferAttribute(arr, size));
  }
  out.computeBoundingSphere();
  return out;
}
const ring = (r, y, n) => Array.from({ length: n }, (_, i) => V(Math.cos((i / n) * 6.283) * r, y, Math.sin((i / n) * 6.283) * r));
const corners = (hx, hy, hz, cy = hy) => {
  const out = [];
  for (const x of [-hx, hx]) for (const y of [-hy, hy]) for (const z of [-hz, hz]) out.push(V(x, y + cy, z));
  return out;
};

// Each kind: its mesh (origin at the centre of mass), the points of its hull,
// mass (kg), inertia about its centre, its material's bounce, friction and how
// it sounds and shows a hit, and its shape for the physics.
const KINDS = {
  cone: () => {
    // 750 mm traffic cone: a square rubber base, a hollow orange cone with two white reflective bands
    const cy = 0.2; // the centre of mass: low, the base is heavy
    const lathe = (pts) => new THREE.LatheGeometry(pts.map(([r, y]) => new THREE.Vector2(r, y - cy)), 18);
    const R = (y) => 0.14 - (y - 0.035) * (0.11 / 0.715);
    const geo = painted([
      { geo: new THREE.BoxGeometry(0.4, 0.035, 0.4).translate(0, 0.0175 - cy, 0), color: 0x141414 },
      { geo: lathe([[0.168, 0.035], [0.143, 0.058], [R(0.27), 0.27]]), color: 0xd2491a },
      { geo: lathe([[R(0.27), 0.27], [R(0.37), 0.37]]), color: 0xd8d6cf },
      { geo: lathe([[R(0.37), 0.37], [R(0.47), 0.47]]), color: 0xd2491a },
      { geo: lathe([[R(0.47), 0.47], [R(0.62), 0.62]]), color: 0xd8d6cf },
      { geo: lathe([[R(0.62), 0.62], [R(0.735), 0.735], [0.022, 0.75], [0.0, 0.752]]), color: 0xd2491a },
    ]);
    const pts = [...corners(0.2, 0.0175, 0.2, 0.0175 - cy), V(0, 0.75 - cy, 0), ...ring(0.08, 0.45 - cy, 6)];
    return { geo, pts, shape: "hull", half: V(0.2, 0.375, 0.2), boxY: 0.375 - cy, mass: 3.2, I: V(0.09, 0.05, 0.09), bounce: 0.25, mu: 0.7, rough: 0.6, metal: 0, hit: "ground", r: 0.26 };
  },
  drum: () => {
    // a 200 litre steel drum, empty: two rolling hoops, the lid's rim
    const r = 0.29, h = 0.88;
    const body = new THREE.CylinderGeometry(r, r, h, 28, 1, false);
    const hoop = (y) => new THREE.TorusGeometry(r + 0.006, 0.012, 6, 28).rotateX(Math.PI / 2).translate(0, y, 0);
    const rim = (y) => new THREE.TorusGeometry(r - 0.004, 0.01, 6, 28).rotateX(Math.PI / 2).translate(0, y, 0);
    const color = [0x1f4f8a, 0x8a2318, 0x2f5a2a][Math.floor(Math.random() * 3)];
    const geo = painted([
      { geo: body, color },
      { geo: hoop(-h / 6), color },
      { geo: hoop(h / 6), color },
      { geo: rim(h / 2), color: 0x555555 },
      { geo: rim(-h / 2), color: 0x555555 },
    ]);
    const pts = [...ring(r, -h / 2, 12), ...ring(r, h / 2, 12), ...ring(r + 0.01, -h / 6, 8), ...ring(r + 0.01, h / 6, 8)];
    const m = 17;
    return { geo, pts, shape: ["cyl", h / 2, r], half: V(r, h / 2, r), boxY: 0, mass: m, I: V((m * (3 * r * r + h * h)) / 12, (m * r * r) / 2, (m * (3 * r * r + h * h)) / 12), bounce: 0.3, mu: 0.45, rough: 0.45, metal: 0.6, hit: "metal", r: 0.5 };
  },
  crate: () => {
    // a wooden crate, slatted
    const hx = 0.32, hy = 0.24, hz = 0.24;
    const parts = [{ geo: new THREE.BoxGeometry(hx * 2 - 0.02, hy * 2 - 0.02, hz * 2 - 0.02), color: 0x6b4a2a }];
    for (const y of [-hy + 0.04, 0, hy - 0.04]) parts.push({ geo: new THREE.BoxGeometry(hx * 2, 0.07, hz * 2).translate(0, y, 0), color: 0x8a6a40 });
    for (const x of [-hx + 0.03, hx - 0.03]) parts.push({ geo: new THREE.BoxGeometry(0.06, hy * 2, hz * 2 + 0.004).translate(x, 0, 0), color: 0x7a5a34 });
    const m = 14;
    return { geo: painted(parts), pts: corners(hx, hy, hz, 0), shape: ["box", hx, hy, hz], half: V(hx, hy, hz), boxY: 0, mass: m, I: V((m * (hy * hy + hz * hz) * 4) / 12, (m * (hx * hx + hz * hz) * 4) / 12, (m * (hx * hx + hy * hy) * 4) / 12), bounce: 0.15, mu: 0.75, rough: 0.85, metal: 0, hit: "ground", r: 0.42 };
  },
  can: () => {
    // a steel jerrycan, NATO green
    const hx = 0.085, hy = 0.235, hz = 0.175;
    const parts = [
      { geo: new THREE.BoxGeometry(hx * 2, hy * 2 - 0.04, hz * 2), color: 0x3d4a2c },
      { geo: new THREE.BoxGeometry(hx * 1.6, 0.05, hz * 1.4).translate(0, hy - 0.025, -0.02), color: 0x3d4a2c },
      { geo: new THREE.CylinderGeometry(0.025, 0.025, 0.05, 10).rotateX(-0.6).translate(0, hy + 0.01, hz - 0.04), color: 0x222222 },
    ];
    const m = 4.5;
    return { geo: painted(parts), pts: corners(hx, hy, hz, 0), shape: ["box", hx, hy, hz], half: V(hx, hy, hz), boxY: 0, mass: m, I: V((m * (hy * hy + hz * hz) * 4) / 12, (m * (hx * hx + hz * hz) * 4) / 12, (m * (hx * hx + hy * hy) * 4) / 12), bounce: 0.3, mu: 0.55, rough: 0.55, metal: 0.4, hit: "metal", r: 0.3 };
  },
};

/**
 * scene; mats: the actors' materials (their adopt() lights a material as the
 * soldiers are lit); physics: the world (physics.js); solids: the yard's
 * (engine.js); spots: [{ kind, x, z, ry, down }].
 */
export function createPhysProps({ scene, mats, physics, solids, spots, sound = null }) {
  const { RAPIER } = physics;
  const bodies = [];
  const byCollider = new Map();
  const shapes = {};
  const materials = {};
  const member = groups(GROUP.PROP, 0xffff);
  for (const s of spots) {
    if (gapTo(solids, s.x, s.z) < 0.7) continue; // not into a wall
    const k = (shapes[s.kind] ||= KINDS[s.kind]());
    const m = (materials[s.kind] ||= mats.adopt(new THREE.MeshStandardMaterial({ vertexColors: true, roughness: k.rough, metalness: k.metal })));
    const mesh = new THREE.Mesh(s.kind === "drum" ? KINDS.drum().geo : k.geo, m); // (each drum its own paint)
    mesh.castShadow = mesh.receiveShadow = true;
    scene.add(mesh);
    // the body: its shape, and the mass and inertia the kind gives it (a cone's weight is in its base)
    const rb = physics.world.createRigidBody(RAPIER.RigidBodyDesc.dynamic().setLinearDamping(0.05).setAngularDamping(0.4).setCcdEnabled(s.kind === "can"));
    let desc;
    if (k.shape === "hull") desc = RAPIER.ColliderDesc.convexHull(new Float32Array(k.pts.flatMap((p) => [p.x, p.y, p.z])));
    else if (k.shape[0] === "cyl") desc = RAPIER.ColliderDesc.cylinder(k.shape[1], k.shape[2]);
    else desc = RAPIER.ColliderDesc.cuboid(k.shape[1], k.shape[2], k.shape[3]);
    desc.setMassProperties(k.mass, { x: 0, y: 0, z: 0 }, { x: k.I.x, y: k.I.y, z: k.I.z }, { x: 0, y: 0, z: 0, w: 1 });
    desc.setRestitution(k.bounce).setFriction(k.mu).setCollisionGroups(member);
    const col = physics.world.createCollider(desc, rb);
    const b = { kind: s.kind, k, mesh, home: s, rb, vy: 0, lastHit: 0 };
    byCollider.set(col.handle, b);
    bodies.push(b);
    physics.track(rb, (p, q) => {
      mesh.position.copy(p);
      mesh.quaternion.copy(q);
    });
  }
  // ---- standing (or lying) where the yard left them
  const q = new THREE.Quaternion(), e = new THREE.Euler();
  function place(b) {
    const s = b.home, k = b.k;
    q.setFromEuler(e.set(s.down ? Math.PI / 2 : 0, s.ry || 0, 0, "YXZ"));
    // resting on its lowest hull point
    let low = Infinity;
    for (const p of k.pts) low = Math.min(low, p.clone().applyQuaternion(q).y);
    b.rb.setTranslation({ x: s.x, y: -low + 0.002, z: s.z }, false);
    b.rb.setRotation({ x: q.x, y: q.y, z: q.z, w: q.w }, false);
    b.rb.setLinvel({ x: 0, y: 0, z: 0 }, false);
    b.rb.setAngvel({ x: 0, y: 0, z: 0 }, false);
    b.rb.sleep();
    physics.snap(b.rb);
  }
  bodies.forEach(place);

  const tmp = V(0, 0, 0);
  const api = {
    bodies,
    /** The nearest body a ray (o, unit d) meets before maxT: { t, body, point, normal } or null. */
    raycast(o, d, maxT) {
      const hit = physics.raycast(o, d, maxT, GROUP.PROP);
      if (!hit) return null;
      const body = byCollider.get(hit.collider.handle);
      return body ? { t: hit.t, body, point: hit.point, normal: hit.normal } : null;
    },
    /** A round arrives: a push along its way at the point it hit (N s). */
    shoot(hit, dir, push = 4.2) {
      tmp.copy(dir).multiplyScalar(push);
      hit.body.rb.applyImpulseAtPoint(tmp, hit.point, true);
      hit.body.lastHit = 0;
      return hit.body.k.hit;
    },
    /** A blast: every body near p pushed outward. */
    blast(p, strength = 30, radius = 4) {
      physics.blast(p, strength, radius, GROUP.PROP);
    },
    /** Each frame, after the physics has stepped: knocks heard, strays brought home. */
    update(dt, player = null) {
      for (const b of bodies) {
        b.lastHit += dt;
        if (b.rb.isSleeping()) {
          b.vy = 0;
          continue;
        }
        const v = b.rb.linvel(), a = b.rb.translation();
        // a knock on the ground or a wall: falling fast, then not
        if (b.vy < -1.6 && v.y > b.vy + 1.2 && sound?.clunk && b.lastHit > 0.05) {
          const far = player ? Math.hypot(a.x - player.position.x, a.z - player.position.z) : 4;
          sound.clunk(Math.min(1, -b.vy / 5) / (1 + far * 0.25), 0);
          b.lastHit = 0;
        }
        b.vy = v.y;
        // (anything that gets lost under the ground or into the sea comes home)
        if (a.y < -2.5 || !Number.isFinite(a.x)) place(b);
      }
    },
    /** Back where the yard left them. */
    reset() {
      bodies.forEach(place);
    },
  };
  return api;
}
