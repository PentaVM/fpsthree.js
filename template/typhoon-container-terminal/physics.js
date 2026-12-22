// The world's physics: Rapier (rapier3d-compat, Apache-2.0, the engine and its
// WebAssembly in one module). One world for everything that falls, rolls and
// collides: the loose things on the apron (physprops.js), the grenades
// (grenades.js), the fallen soldiers' bodies (ragdoll.js) and their rifles.
//
//   the yard     the apron is a slab whose top is y = 0, the sea floor 3 m down
//                past the quay's edge; every solid the player bumps into
//                (engine.js toSolid) is a box standing on the apron, as tall as
//                what it is (a stack of boxes its tiers, a mast its height);
//                the 20 ft boxes with doors get a roof, and their doors come
//                and go as they open and shut (solid.off)
//   the player   a capsule that the game moves: it shoves what it walks into
//   the clock    fixed steps of 1/60 s; what is drawn is blended between the
//                last two steps, so the motion is smooth at any frame rate
//
// The game's own walking (player.js, the soldiers) stays on the flat solids;
// this world is for things that tumble.
import * as THREE from "three";
import RAPIER from "@dimforge/rapier3d-compat";

export { RAPIER };
/** Collision groups: who touches whom. */
export const GROUP = { STATIC: 1, PROP: 2, BODY: 4, PLAYER: 8, NADE: 16, GUN: 32 };
/** A collider's groups: what it is (member) and what it touches (filter). */
export const groups = (member, filter = 0xffff) => ((member & 0xffff) << 16) | (filter & 0xffff);
export const STEP = 1 / 60;

let ready = null;
/** Start the engine (its WebAssembly) once; true when it can be used. */
export function loadPhysics() {
  return (ready ||= RAPIER.init().then(
    () => true,
    (e) => (console.warn("physics: the engine did not start", e), false),
  ));
}

const qY = new THREE.Quaternion(), AY = new THREE.Vector3(0, 1, 0);
const rotY = (ry) => {
  qY.setFromAxisAngle(AY, ry || 0);
  return { x: qY.x, y: qY.y, z: qY.z, w: qY.w };
};

/**
 * solids: the game's (engine.js toSolid, each .ref the collider it came from;
 * ref.h its height in metres, 3 if not given); roofs: [{ cx, cz, ry, hx, hz, y }];
 * quayZ: where the apron ends and the sea begins.
 */
export function createPhysics({ solids = [], roofs = [], quayZ = -70, extent = 420 } = {}) {
  const world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
  world.timestep = STEP;
  const yard = world.createRigidBody(RAPIER.RigidBodyDesc.fixed());
  const still = groups(GROUP.STATIC, 0xffff ^ GROUP.STATIC);
  const add = (desc, fr = 0.7, rest = 0.15) => world.createCollider(desc.setFriction(fr).setRestitution(rest).setCollisionGroups(still), yard);
  // the apron (top at 0) and its face down to the sea floor
  add(RAPIER.ColliderDesc.cuboid(extent, 2, (extent - quayZ) / 2).setTranslation(0, -2, (extent + quayZ) / 2), 0.8, 0.2);
  add(RAPIER.ColliderDesc.cuboid(extent, 1, extent / 2).setTranslation(0, -4, quayZ - extent / 2), 0.9, 0.05);
  // the solids, as tall as they are
  const doors = [];
  for (const s of solids) {
    const h = s.ref?.h ?? 3;
    const c = add(RAPIER.ColliderDesc.cuboid(s.hx, h / 2, s.hz).setTranslation(s.cx, h / 2, s.cz).setRotation(rotY(s.ry)), 0.6, 0.25);
    if (s.ref?.door) doors.push({ s, c, off: false });
  }
  for (const r of roofs) add(RAPIER.ColliderDesc.cuboid(r.hx, 0.05, r.hz).setTranslation(r.cx, r.y + 0.05, r.cz).setRotation(rotY(r.ry)), 0.6, 0.25);

  // the player: a capsule the game moves
  const pBody = world.createRigidBody(RAPIER.RigidBodyDesc.kinematicPositionBased().setTranslation(0, 0.9, 0));
  world.createCollider(RAPIER.ColliderDesc.capsule(0.55, 0.3).setCollisionGroups(groups(GROUP.PLAYER, GROUP.PROP | GROUP.BODY | GROUP.GUN)), pBody);

  // ---- bodies drawn in the scene: their last two steps, blended
  const tracked = new Map(); // body -> its record
  /** Draw body b through fn(position, quaternion) after each step (blended). Returns an untrack(). */
  function track(b, fn) {
    const t = { b, fn, p0: new THREE.Vector3(), q0: new THREE.Quaternion(), p1: new THREE.Vector3(), q1: new THREE.Quaternion(), still: false };
    read(t, t.p1, t.q1);
    t.p0.copy(t.p1);
    t.q0.copy(t.q1);
    tracked.set(b, t);
    return () => tracked.delete(b);
  }
  function read(t, p, q) {
    const a = t.b.translation(), r = t.b.rotation();
    p.set(a.x, a.y, a.z);
    q.set(r.x, r.y, r.z, r.w);
  }
  const pb = new THREE.Vector3(), qb = new THREE.Quaternion();

  // bodies that belong together (a dead soldier's parts and his rifle) do not
  // collide with each other: they start overlapping, and the joints keep the
  // limbs in their places; they still collide with everyone else's
  const owner = new Map();
  const hooks = {
    filterContactPair(c1, c2, b1, b2) {
      const o = owner.get(b1);
      return o !== undefined && o === owner.get(b2) ? null : RAPIER.SolverFlags.COMPUTE_IMPULSE;
    },
    filterIntersectionPair: () => true,
  };
  // (the hooks are only asked with an event queue; nothing is read from it)
  const events = new RAPIER.EventQueue(false);
  let acc = 0, alpha = 1;
  const ray = new RAPIER.Ray({ x: 0, y: 0, z: 0 }, { x: 0, y: 0, z: 1 });
  const api = {
    RAPIER,
    world,
    yard,
    GROUP,
    groups,
    track,
    /** Move the player's capsule (feet at p). */
    player(p) {
      const t = pBody.translation(), to = { x: p.x, y: p.y + 0.85, z: p.z };
      // a jump of more than a stride (a respawn, a test's teleport) is a move, not a shove through everything between
      if ((t.x - to.x) ** 2 + (t.y - to.y) ** 2 + (t.z - to.z) ** 2 > 4) pBody.setTranslation(to, true);
      else pBody.setNextKinematicTranslation(to);
    },
    /** Advance by dt (seconds of play). */
    step(dt) {
      // the doors: their leaves come and go
      for (const d of doors)
        if (d.off !== !!d.s.off) {
          d.off = !!d.s.off;
          d.c.setEnabled(!d.off);
        }
      acc += Math.min(dt, 0.1);
      let n = 0;
      while (acc >= STEP && n < 4) {
        for (const t of tracked.values()) {
          t.p0.copy(t.p1);
          t.q0.copy(t.q1);
        }
        world.step(events, hooks);
        events.clear();
        for (const t of tracked.values()) read(t, t.p1, t.q1);
        acc -= STEP;
        n++;
      }
      if (n === 4) acc = 0; // a long stall: catch up no further
      alpha = acc / STEP;
      for (const t of tracked.values()) {
        const asleep = t.b.isSleeping();
        if (asleep && t.still) continue;
        t.still = asleep;
        pb.lerpVectors(t.p0, t.p1, asleep ? 1 : alpha);
        qb.slerpQuaternions(t.q0, t.q1, asleep ? 1 : alpha);
        t.fn(pb, qb);
      }
    },
    /**
     * The first collider of the given groups that a ray (o, unit d) meets
     * before maxT: { t, collider, point, normal } or null.
     */
    raycast(o, d, maxT, mask = 0xffff, exclude = null) {
      ray.origin.x = o.x;
      ray.origin.y = o.y;
      ray.origin.z = o.z;
      ray.dir.x = d.x;
      ray.dir.y = d.y;
      ray.dir.z = d.z;
      const hit = world.castRayAndGetNormal(ray, maxT, true, undefined, groups(0xffff, mask), undefined, exclude ?? undefined);
      if (!hit) return null;
      const t = hit.timeOfImpact;
      return {
        t,
        collider: hit.collider,
        point: new THREE.Vector3(o.x + d.x * t, o.y + d.y * t, o.z + d.z * t),
        normal: new THREE.Vector3(hit.normal.x, hit.normal.y, hit.normal.z),
      };
    },
    /**
     * Every dynamic body of the given groups near p pushed out from it: an
     * impulse of `strength` N s at the centre, falling off (perKg: a change of
     * velocity of `strength` m/s instead, the same for light and heavy parts).
     */
    blast(p, strength, radius, mask = GROUP.PROP | GROUP.BODY | GROUP.GUN | GROUP.NADE, perKg = false) {
      const out = [];
      world.forEachRigidBody((b) => {
        if (!b.isDynamic()) return;
        const c = b.collider(0);
        if (!c || !((c.collisionGroups() >>> 16) & mask)) return;
        const a = b.translation();
        const dx = a.x - p.x, dy = a.y - p.y, dz = a.z - p.z, d = Math.hypot(dx, dy, dz);
        if (d > radius) return;
        out.push([b, dx, dy, dz, d]);
      });
      for (const [b, dx, dy, dz, d] of out) {
        const k = ((strength * (1 - d / radius)) / Math.max(1, d) / Math.max(d, 1e-3)) * (perKg ? b.mass() : 1);
        b.applyImpulse({ x: dx * k, y: Math.max(dy, 0.4 * d) * k, z: dz * k }, true);
      }
    },
    /** How far between the last two steps what is drawn is (0..1). */
    get alpha() {
      return alpha;
    },
    /** A body put somewhere by hand: drawn there at once, not blended from where it was. */
    snap(b) {
      const t = tracked.get(b);
      if (!t) return;
      read(t, t.p1, t.q1);
      t.p0.copy(t.p1);
      t.q0.copy(t.q1);
      t.still = false;
      t.fn(t.p1, t.q1);
    },
    /** Remove a body and its colliders and joints. */
    /** Mark a body as one of a set that does not collide among itself (its colliders need ActiveHooks.FILTER_CONTACT_PAIRS). */
    own(b, id) {
      owner.set(b.handle, id);
    },
    remove(b) {
      if (!b) return;
      tracked.delete(b);
      owner.delete(b.handle);
      if (world.getRigidBody(b.handle)) world.removeRigidBody(b);
    },
  };
  return api;
}
