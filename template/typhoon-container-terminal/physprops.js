// Loose things on the apron that answer to the world: traffic cones, steel
// drums, wooden crates, jerrycans. Each is a rigid body (mass, inertia,
// velocity and spin) under gravity, standing on the ground through points on
// its hull: each point that goes below the ground takes an impulse (it bounces
// as hard as its material lets it and slides as its friction lets it), so a
// cone shot at its top tips over and rolls on its base's edge, a drum falls and
// rolls away, a crate lands flat and stays. The yard's walls push them back,
// they shove one another, the player walks into them and knocks them aside,
// and every round that reaches one pushes it at the point it hit.
// Bodies at rest sleep until something wakes them, so a still yard costs nothing.
import * as THREE from "three";
import { pushOut, gapTo } from "./engine.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const G = 9.81;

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

// Each kind: its mesh (origin at the centre of mass), the hull points it stands
// on, a box for the rounds to hit, mass (kg), inertia about its centre, and its
// material's bounce, friction and how it sounds and shows a hit.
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
    return { geo, pts, half: V(0.2, 0.375, 0.2), boxY: 0.375 - cy, mass: 3.2, I: V(0.09, 0.05, 0.09), bounce: 0.25, mu: 0.7, rough: 0.6, metal: 0, hit: "ground", r: 0.26 };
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
    return { geo, pts, half: V(r, h / 2, r), boxY: 0, mass: m, I: V((m * (3 * r * r + h * h)) / 12, (m * r * r) / 2, (m * (3 * r * r + h * h)) / 12), bounce: 0.3, mu: 0.45, rough: 0.45, metal: 0.6, hit: "metal", r: 0.5 };
  },
  crate: () => {
    // a wooden crate, slatted
    const hx = 0.32, hy = 0.24, hz = 0.24;
    const parts = [{ geo: new THREE.BoxGeometry(hx * 2 - 0.02, hy * 2 - 0.02, hz * 2 - 0.02), color: 0x6b4a2a }];
    for (const y of [-hy + 0.04, 0, hy - 0.04]) parts.push({ geo: new THREE.BoxGeometry(hx * 2, 0.07, hz * 2).translate(0, y, 0), color: 0x8a6a40 });
    for (const x of [-hx + 0.03, hx - 0.03]) parts.push({ geo: new THREE.BoxGeometry(0.06, hy * 2, hz * 2 + 0.004).translate(x, 0, 0), color: 0x7a5a34 });
    const m = 14;
    return { geo: painted(parts), pts: corners(hx, hy, hz, 0), half: V(hx, hy, hz), boxY: 0, mass: m, I: V((m * (hy * hy + hz * hz) * 4) / 12, (m * (hx * hx + hz * hz) * 4) / 12, (m * (hx * hx + hy * hy) * 4) / 12), bounce: 0.15, mu: 0.75, rough: 0.85, metal: 0, hit: "ground", r: 0.42 };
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
    return { geo: painted(parts), pts: corners(hx, hy, hz, 0), half: V(hx, hy, hz), boxY: 0, mass: m, I: V((m * (hy * hy + hz * hz) * 4) / 12, (m * (hx * hx + hz * hz) * 4) / 12, (m * (hx * hx + hy * hy) * 4) / 12), bounce: 0.3, mu: 0.55, rough: 0.55, metal: 0.4, hit: "metal", r: 0.3 };
  },
};

/**
 * scene; mats: the actors' materials (their adopt() lights a material as the
 * soldiers are lit); solids: the yard's (engine.js); spots: [{ kind, x, z, ry, down }].
 */
export function createPhysProps({ scene, mats, solids, spots, sound = null, fx = null }) {
  const bodies = [];
  const shapes = {};
  const materials = {};
  for (const s of spots) {
    if (gapTo(solids, s.x, s.z) < 0.7) continue; // not into a wall
    const k = (shapes[s.kind] ||= KINDS[s.kind]());
    const m = (materials[s.kind] ||= mats.adopt(new THREE.MeshStandardMaterial({ vertexColors: true, roughness: k.rough, metalness: k.metal })));
    const mesh = new THREE.Mesh(s.kind === "drum" ? KINDS.drum().geo : k.geo, m); // (each drum its own paint)
    mesh.castShadow = mesh.receiveShadow = true;
    scene.add(mesh);
    const b = {
      kind: s.kind, k, mesh, home: s,
      pos: V(0, 0, 0), q: new THREE.Quaternion(), v: V(0, 0, 0), w: V(0, 0, 0),
      invM: 1 / k.mass, invI: V(1 / k.I.x, 1 / k.I.y, 1 / k.I.z),
      sleep: 0, asleep: false, lastHit: 0,
    };
    bodies.push(b);
  }
  // ---- standing (or lying) where the yard left them
  function place(b) {
    const s = b.home, k = b.k;
    b.q.setFromEuler(new THREE.Euler(s.down ? Math.PI / 2 : 0, s.ry || 0, 0, "YXZ"));
    // resting on its lowest hull point
    let low = Infinity;
    for (const p of k.pts) low = Math.min(low, p.clone().applyQuaternion(b.q).y);
    b.pos.set(s.x, -low + 0.001, s.z);
    b.v.set(0, 0, 0);
    b.w.set(0, 0, 0);
    b.asleep = false;
    b.sleep = 0;
    sync(b);
  }
  const sync = (b) => {
    b.mesh.position.copy(b.pos);
    b.mesh.quaternion.copy(b.q);
  };
  bodies.forEach(place);

  // ---- impulses
  const r = V(0, 0, 0), tmp = V(0, 0, 0), tmp2 = V(0, 0, 0), qi = new THREE.Quaternion();
  /** The inverse inertia (world) applied to a vector. */
  const invIw = (b, vec, out) => {
    qi.copy(b.q).invert();
    out.copy(vec).applyQuaternion(qi);
    out.set(out.x * b.invI.x, out.y * b.invI.y, out.z * b.invI.z);
    return out.applyQuaternion(b.q);
  };
  /** Push body b with impulse J (N s, world) at the world point p. */
  function impulse(b, J, p, wake = true) {
    b.v.addScaledVector(J, b.invM);
    r.copy(p).sub(b.pos);
    b.w.add(invIw(b, tmp.crossVectors(r, J), tmp2));
    if (wake) (b.asleep = false), (b.sleep = 0);
  }

  // ---- one step
  const pw = V(0, 0, 0), vp = V(0, 0, 0), n = V(0, 1, 0), t = V(0, 0, 0), dq = new THREE.Quaternion(), ax = V(0, 0, 0);
  function step(b, h) {
    const k = b.k;
    b.v.y -= G * h;
    // air and rolling drag, a little
    b.v.multiplyScalar(1 - 0.02 * h);
    b.w.multiplyScalar(1 - 0.35 * h);
    // the ground under each hull point
    let touching = 0;
    for (let it = 0; it < 2; it++)
      for (const lp of k.pts) {
        pw.copy(lp).applyQuaternion(b.q).add(b.pos);
        if (pw.y > 0.002) continue; // (a hair's slop: resting is touching)
        touching++;
        r.copy(pw).sub(b.pos);
        vp.copy(b.w).cross(r).add(b.v);
        const vn = vp.y;
        // normal: stop it going in, bounce back what the material gives
        const kn = b.invM + n.dot(tmp.crossVectors(invIw(b, tmp2.crossVectors(r, n), tmp2), r));
        let jn = 0;
        if (vn < 0) {
          jn = (-(1 + (vn < -1 ? k.bounce : 0)) * vn) / kn;
          impulse(b, tmp.set(0, jn, 0), pw, false);
        }
        // and out of the ground, gently
        if (pw.y < 0) b.pos.y += -pw.y * 0.25;
        // friction: against the slide, no more than the grip allows
        r.copy(pw).sub(b.pos);
        vp.copy(b.w).cross(r).add(b.v);
        t.set(vp.x, 0, vp.z);
        const vt = t.length();
        if (vt > 1e-5) {
          t.divideScalar(vt);
          const kt = b.invM + t.dot(tmp.crossVectors(invIw(b, tmp2.crossVectors(r, t), tmp2), r));
          const jt = Math.min(vt / kt, k.mu * Math.max(jn, G * h * k.mass / Math.max(1, k.pts.length / 3)));
          impulse(b, tmp.copy(t).multiplyScalar(-jt), pw, false);
        }
      }
    // resting on several points and barely moving: the contact soaks it up (no jitter)
    if (touching >= 6 && b.v.lengthSq() < 0.05 && b.w.lengthSq() < 0.2) {
      b.v.multiplyScalar(1 - Math.min(1, 6 * h));
      b.w.multiplyScalar(1 - Math.min(1, 6 * h));
    }
    // integrate
    b.pos.addScaledVector(b.v, h);
    const wl = b.w.length();
    if (wl > 1e-6) {
      dq.setFromAxisAngle(ax.copy(b.w).divideScalar(wl), wl * h);
      b.q.premultiply(dq).normalize();
    }
    return touching;
  }

  // ---- the player's legs and the yard's walls
  const flat = { x: 0, z: 0 };
  function walls(b) {
    flat.x = b.pos.x;
    flat.z = b.pos.z;
    if (pushOut(flat, solids, b.k.r)) {
      const dx = flat.x - b.pos.x, dz = flat.z - b.pos.z, d = Math.hypot(dx, dz) || 1;
      // the velocity into the wall is lost (and a little comes back)
      const into = (b.v.x * dx + b.v.z * dz) / d;
      if (into < 0) (b.v.x -= (1.3 * into * dx) / d), (b.v.z -= (1.3 * into * dz) / d);
      b.pos.x = flat.x;
      b.pos.z = flat.z;
    }
  }

  const api = {
    bodies,
    /** The nearest body a ray (o, unit d) meets before maxT: { t, body, point, normal } or null. */
    raycast(o, d, maxT) {
      let best = null;
      const lo = V(0, 0, 0), ld = V(0, 0, 0);
      for (const b of bodies) {
        // a quick sphere test first
        tmp.copy(b.pos).sub(o);
        const along = tmp.dot(d);
        if (along < -1 || along > maxT + 1) continue;
        if (tmp.lengthSq() - along * along > 1.2) continue;
        // into the body's own frame: a box
        qi.copy(b.q).invert();
        lo.copy(o).sub(b.pos).applyQuaternion(qi);
        lo.y -= b.k.boxY;
        ld.copy(d).applyQuaternion(qi);
        const h = b.k.half;
        let t0 = -Infinity, t1 = Infinity, axis = -1, sgn = 1;
        for (let a = 0; a < 3; a++) {
          const oa = lo.getComponent(a), da = ld.getComponent(a), ha = h.getComponent(a);
          if (Math.abs(da) < 1e-9) {
            if (Math.abs(oa) > ha) (t0 = Infinity);
            continue;
          }
          let ta = (-ha - oa) / da, tb = (ha - oa) / da, s = -1;
          if (ta > tb) ([ta, tb] = [tb, ta]), (s = 1);
          if (ta > t0) (t0 = ta), (axis = a), (sgn = s);
          if (tb < t1) t1 = tb;
        }
        if (t0 > t1 || t1 < 0 || t0 > maxT || t0 < 0) continue;
        if (!best || t0 < best.t) {
          const nl = V(0, 0, 0).setComponent(axis, sgn);
          best = { t: t0, body: b, point: o.clone().addScaledVector(d, t0), normal: nl.applyQuaternion(b.q) };
        }
      }
      return best;
    },
    /** A round arrives: a push along its way at the point it hit (N s). */
    shoot(hit, dir, push = 4.2) {
      impulse(hit.body, tmp.copy(dir).multiplyScalar(push), hit.point);
      hit.body.lastHit = 0;
      return hit.body.k.hit;
    },
    /** A blast, a fall: every body near p pushed outward. */
    blast(p, strength = 30, radius = 4) {
      for (const b of bodies) {
        const d = b.pos.distanceTo(p);
        if (d > radius) continue;
        const dir = b.pos.clone().sub(p).normalize();
        dir.y = Math.max(dir.y, 0.4);
        impulse(b, dir.multiplyScalar((strength * (1 - d / radius)) / Math.max(1, d)), b.pos.clone().add(V(0, 0.1, 0)));
      }
    },
    /** Each frame: the player's position and velocity (they walk into things). */
    update(dt, player = null) {
      dt = Math.min(dt, 0.05);
      for (const b of bodies) {
        b.lastHit += dt;
        // the player's shins: a body in the way is shoved along, and tips if it is tall
        if (player) {
          const dx = b.pos.x - player.position.x, dz = b.pos.z - player.position.z;
          const reach = 0.36 + b.k.r * 0.8, d = Math.hypot(dx, dz);
          if (d < reach && d > 1e-4) {
            const nx = dx / d, nz = dz / d;
            const pv = player.velocity, toward = pv.x * nx + pv.z * nz;
            const rel = b.v.x * nx + b.v.z * nz;
            if (toward > 0.2 && rel < toward * 1.1) {
              // kicked at shin height, along the way the player walks
              const J = (toward * 1.25 - rel) * b.k.mass * 0.7;
              impulse(b, tmp.set(nx * J, 0, nz * J), V(b.pos.x - nx * b.k.r * 0.5, Math.min(0.35, b.pos.y + 0.25), b.pos.z - nz * b.k.r * 0.5));
            }
            // and never through the legs
            b.pos.x = player.position.x + nx * reach;
            b.pos.z = player.position.z + nz * reach;
          }
        }
        if (b.asleep) continue;
        const n = Math.max(1, Math.ceil(dt / (1 / 180)));
        const h = dt / n;
        let touching = 0;
        for (let i = 0; i < n; i++) touching = step(b, h);
        walls(b);
        // one another: round bodies that do not overlap
        for (const o of bodies) {
          if (o === b) continue;
          tmp.copy(b.pos).sub(o.pos);
          tmp.y *= 0.5;
          const d = tmp.length(), min = (b.k.r + o.k.r) * 0.8;
          if (d < min && d > 1e-4) {
            tmp.divideScalar(d);
            const push = (min - d) * 0.5;
            b.pos.addScaledVector(tmp, push);
            o.pos.addScaledVector(tmp, -push);
            const rv = tmp2.copy(b.v).sub(o.v).dot(tmp);
            if (rv < 0) {
              const j = (-1.2 * rv) / (b.invM + o.invM);
              b.v.addScaledVector(tmp, j * b.invM);
              o.v.addScaledVector(tmp, -j * o.invM);
              o.asleep = false;
              o.sleep = 0;
            }
          }
        }
        // a knock on the ground: heard
        if (touching && b.v.y < -1.6 && sound?.clunk && b.lastHit > 0.05) {
          const far = player ? Math.hypot(b.pos.x - player.position.x, b.pos.z - player.position.z) : 4;
          sound.clunk(Math.min(1, -b.v.y / 5) / (1 + far * 0.25), 0);
          b.lastHit = 0;
        }
        // still for a while: asleep
        if (touching && b.v.lengthSq() < 0.012 && b.w.lengthSq() < 0.03) {
          b.sleep += dt;
          if (b.sleep > 0.6) (b.asleep = true), b.v.set(0, 0, 0), b.w.set(0, 0, 0);
        } else b.sleep = 0;
        // (anything that gets lost under the ground or far off comes home)
        if (b.pos.y < -2 || !Number.isFinite(b.pos.x)) place(b);
        sync(b);
      }
    },
    /** Back where the yard left them. */
    reset() {
      bodies.forEach(place);
    },
  };
  return api;
}
