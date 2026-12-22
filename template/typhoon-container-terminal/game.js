// The game: the player's rifle (ammunition, recoil, reloads), hostile soldiers
// who find their way through the yard and shoot back, health on both sides, and
// waves of them. It sits on the page's pieces: the player's body and camera
// (player.js), the rifle and arms the camera carries (viewmodel.js), the soldier
// model (soldiermodel.js), what the shots leave behind (effects.js), the HUD
// (hud.js) and the synthesised gun sounds (gunsound.js).
//
// Shooting is hit-scan: a ray from the camera against the soldiers' bodies and
// against the yard's solids (the same upright boxes the walkers collide with).
// Soldiers move on a grid of the yard's free ground, found by A*.
import { WEAPON } from "./weapons.js";
import * as THREE from "three";
import { createModelSoldier, useRagdolls } from "./soldiermodel.js";
import { GROUP } from "./physics.js";
import { zoneDamage } from "./hitzones.js";
import { gapTo } from "./engine.js";
import { QUAY_Z } from "./structures.js";
import { records } from "./records.js";
import { progress } from "./challenges.js";
import { createGrenades } from "./grenades.js";
import { THROW } from "./viewmodel.js";

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const rnd = (a, b) => a + Math.random() * (b - a);

// ---- tuning
// (each gun's own numbers: weapons.js; the reload takes as long as the hands do: viewmodel.js)
export const TUNE = {
  playerHP: 100,
  regenAfter: 6, // s without being hit
  regenRate: 7, // hp/s
  enemyHP: 100,
  downChance: 0.3, // a round that would kill him (not in the head) puts him on the ground instead
  pool: 6, // soldiers alive at once, at most (each is an 84 000-triangle model)
};
const GRID = { cell: 1.2, x0: -190, x1: 190, z0: QUAY_Z + 1.2, z1: 70, r: 0.5 };
const EYE_H = 1.42;

export function createGame({ scene, camera, player, hud, sound, vm, mats, fx, physics, props = null, haptics = null, hero = null, lamps = null, doors = null, loadout = ["ar15", "g18"] }) {
  // ---- the guns carried: a primary and a sidearm; GUN is the one in the hands.
  // Each keeps its own rounds (S.mag and S.reserve are the one in the hands').
  const kit = { guns: loadout.slice(), slot: 0, ammo: {} };
  let GUN = WEAPON[kit.guns[0]];
  const full = (id) => ({ mag: WEAPON[id].mag, reserve: WEAPON[id].reserve });
  for (const id of kit.guns) kit.ammo[id] = full(id);
  // the lightning's flash right now, 0..1 (main.js sets it each frame)
  let stormFlash = 0, stormK = 1;
  const solids = player.solids;
  const cam = camera;

  // ------------------------------------------------------------ geometry queries against the yard
  /** Distance along a ray (in the ground plane) to the first solid, or Infinity. dx, dz need not be unit. */
  // the face the last rayWall hit came through (world x, z)
  const wallN = { x: 0, z: 0 };
  // and the box itself, with where the ray comes out of it (bullets.penetrate)
  const wallHit = { b: null, exit: 0 };
  // With oy, dy (a shot's height and climb along the same t) a solid is as tall as it
  // stands (ref.h; 9 m, over the stacks, when not given): a round passes over a cone, a
  // barrier or a bin, or comes down onto its top.
  function rayWall(ox, oz, dx, dz, maxT, skip = null, oy = null, dy = 0) {
    let best = maxT;
    wallHit.b = null;
    wallHit.top = false;
    for (const b of solids) {
      if (b === skip || b.off) continue;
      const wx = ox - b.cx, wz = oz - b.cz;
      // quick reject: the box's circle against the segment
      const px = wx, pz = wz;
      const dd = dx * dx + dz * dz;
      const t0 = dd > 1e-12 ? clamp(-(px * dx + pz * dz) / dd, 0, best) : 0;
      const cx = px + dx * t0, cz = pz + dz * t0;
      if (cx * cx + cz * cz > b.reach * b.reach) continue;
      // into the box's frame
      const lox = wx * b.c - wz * b.s, loz = wx * b.s + wz * b.c;
      const ldx = dx * b.c - dz * b.s, ldz = dx * b.s + dz * b.c;
      let tmin = 0, tmax = Infinity, face = 0;
      if (Math.abs(ldx) < 1e-9) {
        if (Math.abs(lox) > b.hx) continue;
      } else {
        let t1 = (-b.hx - lox) / ldx, t2 = (b.hx - lox) / ldx;
        if (t1 > t2) [t1, t2] = [t2, t1];
        if (t1 > tmin) (tmin = t1), (face = 1);
        tmax = Math.min(tmax, t2);
        if (tmin > tmax) continue;
      }
      if (Math.abs(ldz) < 1e-9) {
        if (Math.abs(loz) > b.hz) continue;
      } else {
        let t1 = (-b.hz - loz) / ldz, t2 = (b.hz - loz) / ldz;
        if (t1 > t2) [t1, t2] = [t2, t1];
        if (t1 > tmin) (tmin = t1), (face = 2);
        tmax = Math.min(tmax, t2);
        if (tmin > tmax) continue;
      }
      let top = false;
      if (oy !== null) {
        const h = b.ref?.h ?? 9;
        if (oy + dy * tmin > h) {
          // over it where it comes in: down onto its top before it leaves, or past it
          if (dy >= -1e-6) continue;
          const tt = (h - oy) / dy;
          if (tt > tmax) continue;
          (tmin = tt), (top = true);
        }
      }
      if (tmin < best) {
        best = tmin;
        wallHit.b = b;
        wallHit.top = top;
        wallHit.exit = tmax;
        // the face it came in through, back in the world's frame
        const lx = face === 1 ? -Math.sign(ldx) : 0, lz = face === 2 ? -Math.sign(ldz) : 0;
        wallN.x = lx * b.c + lz * b.s;
        wallN.z = -lx * b.s + lz * b.c;
      }
    }
    return best;
  }
  /** Is there a clear line (on the ground plane) between two points? */
  const lineClear = (ax, az, bx, bz) => {
    const dx = bx - ax, dz = bz - az;
    return rayWall(ax, az, dx, dz, 1) >= 1;
  };
  /** Can a soldier see the player? His eyes to the player's chest: over a cone or a bin, and
   *  over a barrier unless the player is down behind it. */
  const lineSee = (ax, az, bx, bz) => {
    const dx = bx - ax, dz = bz - az, hb = 1.25 - 0.55 * (player.crouch ?? 0);
    return rayWall(ax, az, dx, dz, 1, null, 1.5, hb - 1.5) >= 1;
  };

  // ------------------------------------------------------------ the navigation grid
  const NX = Math.ceil((GRID.x1 - GRID.x0) / GRID.cell), NZ = Math.ceil((GRID.z1 - GRID.z0) / GRID.cell);
  const blocked = new Uint8Array(NX * NZ);
  const cellX = (i) => GRID.x0 + (i + 0.5) * GRID.cell, cellZ = (j) => GRID.z0 + (j + 0.5) * GRID.cell;
  const toI = (x) => clamp(Math.floor((x - GRID.x0) / GRID.cell), 0, NX - 1), toJ = (z) => clamp(Math.floor((z - GRID.z0) / GRID.cell), 0, NZ - 1);
  // (doors open and shut: the grid takes every doorway as open, and a soldier who meets a shut one opens it)
  const navSolids = solids.filter((b) => !b.ref?.door);
  const buildGrid = () => {
    for (let j = 0; j < NZ; j++) for (let i = 0; i < NX; i++) blocked[j * NX + i] = gapTo(navSolids, cellX(i), cellZ(j)) < GRID.r ? 1 : 0;
  };
  buildGrid();
  // A*: g, parent and a stamp per cell, a binary heap of open cells
  const G = new Float32Array(NX * NZ), PAR = new Int32Array(NX * NZ), STAMP = new Uint32Array(NX * NZ), CLOSED = new Uint32Array(NX * NZ);
  let stamp = 0;
  const heap = [];
  const heapPush = (n, f) => {
    heap.push([f, n]);
    let i = heap.length - 1;
    while (i > 0) {
      const p = (i - 1) >> 1;
      if (heap[p][0] <= heap[i][0]) break;
      [heap[p], heap[i]] = [heap[i], heap[p]];
      i = p;
    }
  };
  const heapPop = () => {
    const top = heap[0], last = heap.pop();
    if (heap.length) {
      heap[0] = last;
      let i = 0;
      for (;;) {
        const l = 2 * i + 1, r = l + 1;
        let m = i;
        if (l < heap.length && heap[l][0] < heap[m][0]) m = l;
        if (r < heap.length && heap[r][0] < heap[m][0]) m = r;
        if (m === i) break;
        [heap[m], heap[i]] = [heap[i], heap[m]];
        i = m;
      }
    }
    return top;
  };
  /** nearest free cell to a point */
  const freeCell = (x, z) => {
    const i0 = toI(x), j0 = toJ(z);
    if (!blocked[j0 * NX + i0]) return j0 * NX + i0;
    for (let r = 1; r < 8; r++)
      for (let dj = -r; dj <= r; dj++)
        for (let di = -r; di <= r; di++) {
          if (Math.max(Math.abs(di), Math.abs(dj)) !== r) continue;
          const i = i0 + di, j = j0 + dj;
          if (i < 0 || j < 0 || i >= NX || j >= NZ) continue;
          if (!blocked[j * NX + i]) return j * NX + i;
        }
    return -1;
  };
  const NB = [[1, 0, 1], [-1, 0, 1], [0, 1, 1], [0, -1, 1], [1, 1, 1.4142], [-1, 1, 1.4142], [1, -1, 1.4142], [-1, -1, 1.4142]];
  /** A path of world points (x, z) from a to b, or null. */
  function findPath(ax, az, bx, bz, maxNodes = 9000) {
    const s = freeCell(ax, az), e = freeCell(bx, bz);
    if (s < 0 || e < 0) return null;
    stamp++;
    heap.length = 0;
    const ei = e % NX, ej = (e / NX) | 0;
    const h = (n) => {
      const dx = Math.abs((n % NX) - ei), dz = Math.abs(((n / NX) | 0) - ej);
      return Math.max(dx, dz) + 0.4142 * Math.min(dx, dz);
    };
    G[s] = 0;
    STAMP[s] = stamp;
    PAR[s] = -1;
    heapPush(s, h(s));
    let expanded = 0, found = false;
    while (heap.length && expanded < maxNodes) {
      const [, n] = heapPop();
      if (CLOSED[n] === stamp) continue;
      CLOSED[n] = stamp;
      expanded++;
      if (n === e) {
        found = true;
        break;
      }
      const ni = n % NX, nj = (n / NX) | 0;
      for (const [di, dj, c] of NB) {
        const i = ni + di, j = nj + dj;
        if (i < 0 || j < 0 || i >= NX || j >= NZ) continue;
        const m = j * NX + i;
        if (blocked[m] || CLOSED[m] === stamp) continue;
        if (di && dj && (blocked[nj * NX + i] || blocked[j * NX + ni])) continue; // no cutting corners
        const g = G[n] + c;
        if (STAMP[m] !== stamp || g < G[m]) {
          STAMP[m] = stamp;
          G[m] = g;
          PAR[m] = n;
          heapPush(m, g + h(m));
        }
      }
    }
    if (!found) return null;
    const cells = [];
    for (let n = e; n >= 0; n = PAR[n]) cells.push(n);
    cells.reverse();
    // string-pull: skip cells while the straight line stays clear
    const pts = [[ax, az]];
    let anchor = 0;
    const P = cells.map((n) => [cellX(n % NX), cellZ((n / NX) | 0)]);
    const wide = (x0, z0, x1, z1) => {
      // a body is not a line: test the line and two parallel to it
      const dx = x1 - x0, dz = z1 - z0, l = Math.hypot(dx, dz) || 1, nx = (-dz / l) * 0.38, nz = (dx / l) * 0.38;
      return lineClear(x0, z0, x1, z1) && lineClear(x0 + nx, z0 + nz, x1 + nx, z1 + nz) && lineClear(x0 - nx, z0 - nz, x1 - nx, z1 - nz);
    };
    let ax0 = ax, az0 = az;
    for (let k = 1; k < P.length; k++) {
      if (!wide(ax0, az0, P[k][0], P[k][1])) {
        const prev = P[k - 1];
        pts.push(prev);
        ax0 = prev[0];
        az0 = prev[1];
        anchor = k - 1;
      }
    }
    pts.push([bx, bz]);
    return pts;
  }

  // ------------------------------------------------------------ the muzzle's light
  // one light for the player's muzzle flash: it lights the rain and the walls for a few frames
  const muzzleLight = new THREE.PointLight(0xffb866, 0, 22, 2);
  muzzleLight.castShadow = false;
  muzzleLight.layers.enable(1); // it lights the rifle and the hands as well (viewmodel.js VM_LAYER)
  scene.add(muzzleLight);
  let lightT = 0;

  // ------------------------------------------------------------ state
  const S = {
    hp: TUNE.playerHP,
    mag: GUN.mag,
    reserve: GUN.reserve,
    reloadT: -1,
    reloadLen: 0,
    cooldown: 0,
    inRow: 0,
    spread: 0, // recoil build-up
    sinceHit: 99,
    wave: 0,
    queue: 0,
    spawnT: 0,
    between: 3, // seconds to the next wave, -1 while one is on
    kills: 0,
    shots: 0,
    hits: 0,
    headshots: 0,
    dead: false,
    deadT: 0,
    paused: false,
    time: 0,
    startedAt: 0,
    // grenades: carried, and a throw under way (s into it, -1 when none)
    frag: 2,
    smoke: 2,
    throwT: -1,
    throwKind: "frag",
    thrown: false,
    nadeKills: 0,
    wallbangs: 0, // kills through a box
    lightsOut: 0, // lamps shot out
    slideKills: 0,
    boxKills: 0, // from inside a container
  };
  // (character.js: the right hand lets go at 0.56 of the throw, over the top)
  const THROW_T = THROW.T, RELEASE_T = THROW.release;

  // ------------------------------------------------------------ enemies
  const enemies = [];
  // the dead fall as ragdolls in the physics world (ragdoll.js)
  if (physics) useRagdolls(physics);
  const tmpV = V(0, 0, 0), tmpA = V(0, 0, 0), tmpB = V(0, 0, 0), camPos = V(0, 0, 0), camDir = V(0, 0, 0);
  for (let i = 0; i < TUNE.pool; i++) {
    const sol = createModelSoldier(mats, i);
    sol.root.visible = false;
    sol.root.rotation.order = "YXZ";
    scene.add(sol.root);
    enemies.push({
      sol,
      alive: false,
      hp: 0,
      x: 0, z: 0, yaw: 0,
      state: "idle",
      path: null, pathI: 0, repath: 0,
      speed: 0,
      aimT: 0, burst: 0, burstGap: 0, fireT: 0,
      sees: false, seeT: 0, lastSeen: V(0, 0, 0),
      strafe: 1, strafeT: 0,
      stuck: 0, lastX: 0, lastZ: 0,
      stagger: 0, deadT: 0,
      skill: 1,
    });
  }
  const alive = () => enemies.filter((e) => e.alive).length;
  const hostiles = () => alive() + S.queue;

  function spawnEnemy(e) {
    // somewhere out of sight, a fair way off, that has a way to the player
    const px = player.position.x, pz = player.position.z;
    for (let tries = 0; tries < 60; tries++) {
      const a = Math.random() * Math.PI * 2, d = rnd(30, 75);
      const x = clamp(px + Math.cos(a) * d, GRID.x0 + 4, GRID.x1 - 4), z = clamp(pz + Math.sin(a) * d, GRID.z0 + 2, GRID.z1 - 2);
      if (blocked[toJ(z) * NX + toI(x)]) continue;
      if (Math.hypot(x - px, z - pz) < 26) continue;
      if (tries < 40 && lineClear(px, pz, x, z)) continue; // prefer out of sight
      if (enemies.some((o) => o.alive && Math.hypot(o.x - x, o.z - z) < 4)) continue;
      const path = findPath(x, z, px, pz, 6000);
      if (!path) continue;
      e.x = x;
      e.z = z;
      e.yaw = Math.atan2(-(px - x), -(pz - z));
      e.path = path;
      e.pathI = 1;
      e.repath = rnd(1, 2);
      return true;
    }
    return false;
  }
  function activate(e) {
    e.alive = true;
    e.kx = e.kz = 0;
    // wounds that stay (wound()): legs and arms 0..1, his left (L) and right (R)
    e.wound = { legL: 0, legR: 0, armL: 0, armR: 0, low: 0, unarmed: false, down: false };
    e.downed = false;
    e.crawlTo = null;
    e.lx = e.lz = undefined;
    e.vx = e.vz = 0;
    e.hp = TUNE.enemyHP;
    e.state = "hunt";
    e.sees = false;
    e.seeT = 0;
    e.aimT = 0;
    e.burst = 0;
    e.burstGap = rnd(0.2, 1.0);
    e.stagger = 0;
    e.stuck = 0;
    e.deadT = 0;
    e.skill = clamp(0.75 + S.wave * 0.07, 0.75, 1.5);
    // what kind of fighter: from the second wave some flank, from the third a few rush
    const r = Math.random();
    e.role = S.wave >= 3 && r < 0.15 ? "rush" : S.wave >= 2 && r < 0.45 ? "flank" : "cover";
    e.flankSide = Math.random() < 0.5 ? -1 : 1;
    e.flanked = false;
    e.mode = "hunt";
    e.modeT = 0;
    e.cover = e.peek = null;
    e.coverCD = rnd(0.5, 2);
    e.cycles = e.bursts = 0;
    e.fellBack = false;
    e.retreat = false;
    e.spotted = -99;
    e.sol.reset();
    e.sol.root.visible = true;
    e.sol.root.position.set(e.x, 0, e.z);
    e.sol.root.rotation.set(0, e.yaw, 0);
    e.lastSeen.set(player.position.x, 0, player.position.z);
  }

  const bearingTo = (x, z) => {
    // angle of (x, z) relative to the way the player faces (0 ahead, positive to the right)
    const dx = x - player.position.x, dz = z - player.position.z, y = player.yawSmooth;
    return Math.atan2(dx * Math.cos(y) - dz * Math.sin(y), dx * -Math.sin(y) + dz * -Math.cos(y));
  };
  const panFor = (x, z) => Math.sin(bearingTo(x, z));

  // an enemy fires one round
  const enemyDir = V(0, 0, 0), missTo = V(0, 0, 0), UPN = V(0, 1, 0), wallNrm = V(0, 0, 0);
  function enemyShoot(e, dist) {
    e.sol.fire();
    // from his muzzle (where he is drawn this frame; else where it would be)
    const m = tmpA.set(e.x - Math.sin(e.yaw) * 0.9, 1.4, e.z - Math.cos(e.yaw) * 0.9);
    if (e.sol.root.visible) e.sol.muzzle.getWorldPosition(m);
    camPos.set(player.position.x, player.eyeHeight ?? EYE_H, player.position.z);
    const open = lineSee(e.x, e.z, player.position.x, player.position.z) && !nades.smokeBlocks(e.x, e.z, player.position.x, player.position.z);
    sound.shot(dist, panFor(e.x, e.z), false);
    enemyDir.copy(camPos).sub(m).normalize();
    if (e.sol.root.visible) fx.enemyMuzzle(m, enemyDir);
    let hit = false;
    if (open && !S.dead) {
      let p = clamp(0.8 - dist * 0.0105, 0.1, 0.72) * (player.speed > 1.6 ? 0.78 : 1) * (e.skill) * (player.aiming ? 0.92 : 1);
      // crouched: a smaller target (and behind the low cover of the yard more often)
      p *= 1 - 0.32 * (player.crouch ?? 0);
      p *= e.burst === 0 ? 0.6 : 1; // the first round of a burst is the one that goes wide
      // one-handed, or with a shaking right arm: wide
      p *= (e.wound?.armL >= 0.5 ? 0.5 : 1) * (1 - 0.45 * (e.wound?.armR ?? 0));
      p *= e.downed ? 0.5 : 1; // one-handed from the ground
      hit = Math.random() < p;
    }
    // every third round of his belt is a tracer
    const tracer = Math.random() < 0.38;
    if (hit) {
      const dmg = Math.round(rnd(6, 10) * (0.9 + S.wave * 0.06));
      hurtPlayer(dmg, e.x, e.z);
      if (tracer) fx.tracer(m, tmpB.copy(camPos).add(V(rnd(-0.25, 0.25), rnd(-0.5, 0.1), rnd(-0.25, 0.25))), { enemy: true, speed: 300 });
    } else {
      // a miss: wide of the player, on into the wall behind or the ground
      const off = V(rnd(-1, 1), rnd(-0.7, 0.4), rnd(-1, 1)).multiplyScalar(0.9 + dist * 0.02);
      const d = missTo.copy(camPos).add(off).sub(m).normalize();
      // how far it goes: the first wall, the ground, or out of the yard
      let t = rayWall(m.x, m.z, d.x, d.z, 120, null, m.y, d.y), kind = "metal";
      wallNrm.set(wallN.x, 0, wallN.z);
      if (m.y + d.y * t > 9) t = 120;
      if (d.y < -1e-4 && -m.y / d.y < t) (t = -m.y / d.y), (kind = "ground");
      missTo.copy(m).addScaledVector(d, t);
      if (tracer || dist < 25) fx.tracer(m, missTo, { enemy: true, speed: 300, bright: tracer ? 1 : 0.35 });
      if (open && dist > 4 && Math.random() < 0.5) {
        sound.crack(panFor(e.x, e.z));
        // suppressed: the view darkens at its edges for a moment and flinches
        hud.suppress?.(0.55);
        player.shake?.(0.18);
      }
      if (t < 119) {
        const near = missTo.distanceTo(camPos);
        if (near < 40) fx.impact(missTo, kind === "ground" ? UPN : wallNrm, kind, d);
        sound.impact(near, panFor(missTo.x, missTo.z), kind);
      }
    }
  }

  function hurtPlayer(dmg, fromX, fromZ) {
    if (S.dead) return;
    S.hp -= dmg;
    S.sinceHit = 0;
    haptics?.hurt(dmg);
    hud.damage(bearingTo(fromX, fromZ), dmg, { x: fromX, z: fromZ });
    sound.hurt();
    player.jolt(rnd(0.004, 0.02), rnd(-0.03, 0.03), rnd(-0.04, 0.04), 0.2);
    hero?.flinch(Math.sin(bearingTo(fromX, fromZ)));
    player.shake?.(0.9);
    if (S.hp <= 0) die();
  }

  function die() {
    S.hp = 0;
    S.dead = true;
    S.deadT = 0;
    player.dead = true;
    player.aiming = false;
    hud.setAimButton(false);
    player.jolt(-0.2, 0.08, 0.6, 0);
    haptics?.death();
  }

  // ---- enemy brain. Most of them fight from cover: run to the side of a
  // container out of the player's line, wait, lean out to fire a burst or two,
  // duck back, and move on when the cover no longer covers. Some flank wide to
  // the player's side; a few rush. A wounded one falls back to cover further
  // off. The first to spot the player calls it over the radio, and the others
  // near him come to where he was seen.
  const isEdge = (i, j) => {
    for (const [di, dj] of NB) {
      const a = i + di, b = j + dj;
      if (a < 0 || b < 0 || a >= NX || b >= NZ || blocked[b * NX + a]) return true;
    }
    return false;
  };
  const freeAt = (x, z) => !blocked[toJ(z) * NX + toI(x)];
  function findCover(e, px, pz, away = false) {
    let best = null, bestS = Infinity;
    const de = Math.hypot(px - e.x, pz - e.z);
    for (let k = 0; k < 44; k++) {
      const a = Math.random() * Math.PI * 2, r = 1.5 + Math.random() * (away ? 16 : 11);
      const i = toI(e.x + Math.cos(a) * r), j = toJ(e.z + Math.sin(a) * r);
      if (blocked[j * NX + i] || !isEdge(i, j)) continue;
      const cx = cellX(i), cz = cellZ(j);
      const dp = Math.hypot(px - cx, pz - cz);
      if (dp < 9 || dp > 50 || (away && dp < de + 4)) continue;
      if (lineClear(cx, cz, px, pz)) continue; // seen from there: no cover
      if (enemies.some((o) => o !== e && o.alive && o.cover && Math.hypot(o.cover[0] - cx, o.cover[1] - cz) < 2.5)) continue;
      // a place to lean out from: a step to a side, square to the line to the player
      const ux = (px - cx) / dp, uz = (pz - cz) / dp;
      let peek = null;
      for (const st of [1.0, 1.6]) {
        for (const s of [1, -1]) {
          const qx = cx - uz * s * st, qz = cz + ux * s * st;
          if (freeAt(qx, qz) && lineClear(qx, qz, px, pz) && lineClear(cx, cz, qx, qz)) {
            peek = [qx, qz];
            break;
          }
        }
        if (peek) break;
      }
      if (!peek) continue;
      // close to him, at his fighting distance from the player (further when falling back)
      const sc = Math.hypot(cx - e.x, cz - e.z) + Math.abs(dp - (away ? de + 12 : Math.min(de, 24))) * 0.5;
      if (sc < bestS) (bestS = sc), (best = { cover: [cx, cz], peek });
    }
    return best;
  }
  function goCover(e, c, retreat = false) {
    const path = findPath(e.x, e.z, c.cover[0], c.cover[1], 4000);
    if (!path || path.length > 14) return false;
    e.cover = c.cover;
    e.peek = c.peek;
    e.path = path;
    e.pathI = 1;
    e.mode = "toCover";
    e.modeT = 0;
    e.cycles = 0;
    e.retreat = retreat;
    return true;
  }
  const leaveCover = (e, wait = 2) => {
    e.cover = e.peek = null;
    e.mode = "hunt";
    e.modeT = 0;
    e.coverCD = wait + Math.random() * 1.5;
    e.repath = 0;
  };
  let calloutAt = -9;
  function callout(e, kind) {
    for (const o of enemies) {
      if (o === e || !o.alive || o.sees || Math.hypot(o.x - e.x, o.z - e.z) > 50) continue;
      o.lastSeen.copy(e.lastSeen);
      lastSeenTimes.set(o, S.time);
      o.repath = Math.min(o.repath, 0.3 + Math.random() * 0.6);
    }
    if (S.time - calloutAt > 2.5) {
      calloutAt = S.time;
      sound.callout?.(Math.hypot(e.x - player.position.x, e.z - player.position.z), panFor(e.x, e.z), kind);
    }
  }
  /** Along his path: the unit way to go (into mv), or false at its end. */
  const mv = { x: 0, z: 0 };
  function follow(e) {
    if (!e.path || e.pathI >= e.path.length) return false;
    let [wx, wz] = e.path[e.pathI];
    let d = Math.hypot(wx - e.x, wz - e.z);
    while (d < 0.7 && e.pathI < e.path.length - 1) {
      e.pathI++;
      [wx, wz] = e.path[e.pathI];
      d = Math.hypot(wx - e.x, wz - e.z);
    }
    if (d < 0.3) return false;
    mv.x = (wx - e.x) / d;
    mv.z = (wz - e.z) / d;
    return true;
  }
  /** Aim and fire bursts at the player; true while he is shooting. */
  function engage(e, dt, dist) {
    if (e.wound?.unarmed) return false;
    e.aimT += dt;
    // a hurt arm aims slower; moving low he does not shoot
    const slow = 1 + 1.2 * Math.max(e.wound?.armR ?? 0, (e.wound?.armL ?? 0) >= 0.5 ? 0.8 : 0);
    if (!(e.aimT > (0.55 / e.skill) * slow * (e.downed ? 1.6 : 1) && e.stagger <= 0)) return false;
    if (e.burst > 0) {
      e.fireT -= dt;
      if (e.fireT <= 0) {
        e.fireT = 0.11;
        enemyShoot(e, dist);
        e.burst--;
        if (e.burst === 0) (e.burstGap = rnd(0.7, 1.6) / e.skill), e.bursts++;
      }
      return true;
    }
    e.burstGap -= dt;
    if (e.burstGap <= 0) {
      e.burst = e.downed ? 1 + ((Math.random() * 2) | 0) : 3 + ((Math.random() * 3) | 0);
      e.fireT = 0;
    }
    return false;
  }

  /**
   * A wound that stays (soldiermodel.js wounds): a leg limps (slower, no running,
   * no flanking or rushing), the left arm (on the handguard) hangs and he fires
   * one-handed, the right one (on the grip) shakes and, hit hard, lets the rifle
   * go: unarmed, he gets to cover and stays down. Low on blood, he keeps low.
   */
  function wound(e, part, side, dmg) {
    const w = e.wound, s = side >= 0 ? "L" : "R";
    if (part === "thigh" || part === "shin" || part === "foot") w["leg" + s] = Math.min(1, w["leg" + s] + dmg / 22);
    else if (part === "arm" || part === "forearm") w["arm" + s] = Math.min(1, w["arm" + s] + dmg / 30);
    if (w.legL + w.legR > 0.3 && e.role !== "cover") e.role = "cover";
    let disarm = false;
    if (w.armR >= 0.9 && !w.unarmed) {
      w.unarmed = disarm = true;
      e.burst = 0;
      callout(e, "hurt");
      // to cover, well away, and he stays there
      const c = findCover(e, player.position.x, player.position.z, true);
      if (c) goCover(e, c, true);
    }
    e.sol.wounds(w, disarm ? V(e.vx || 0, 0, e.vz || 0) : null);
  }

  /**
   * A hit that would have killed him puts him on the ground instead (some of the
   * time: not in the head, not a round that tore through): sat back on one hand,
   * the rifle in the other, a little blood left. He calls it in on the radio and
   * the others come; he fires from there, shuffles back to cover if it is close,
   * and bleeds out in the end. Any round finishes him.
   */
  function goDown(e) {
    e.downed = true;
    e.hp = rnd(16, 26);
    e.bleed = rnd(35, 55);
    e.burst = 0;
    e.aimT = 0;
    e.stagger = 0.6;
    e.mode = "down";
    e.path = null;
    const w = e.wound;
    Object.assign(w, { down: true, low: 0 });
    e.sol.wounds(w);
    const c = findCover(e, player.position.x, player.position.z, false);
    e.crawlTo = c && Math.hypot(c.cover[0] - e.x, c.cover[1] - e.z) < 6 ? c.cover : null;
    // on the radio: the others come to where he saw the player last
    e.lastSeen.set(player.position.x, 0, player.position.z);
    calloutAt = -99;
    callout(e, "hurt");
    for (const o of enemies) if (o !== e && o.alive && !o.downed && Math.hypot(o.x - e.x, o.z - e.z) < 70 && o.mode !== "toCover") (o.mode = "hunt"), (o.repath = 0);
    hud.toast("HERIDO EN EL SUELO · PIDE REFUERZOS", 1.4);
  }

  function enemyThink(e, dt) {
    const px = player.position.x, pz = player.position.z;
    const dx = px - e.x, dz = pz - e.z, dist = Math.hypot(dx, dz);
    e.seeT -= dt;
    if (e.seeT <= 0) {
      e.seeT = 0.2 + Math.random() * 0.1;
      let see = dist < 85 && !S.dead && lineSee(e.x, e.z, px, pz) && !nades.smokeBlocks(e.x, e.z, px, pz);
      // the dark and the rain: he sees you at fifty metres under working floods,
      // half that where they are shot out, at any range if you have just fired
      // or the lightning lights the yard
      const lit = lamps ? lamps.lightAt(px, pz) : 1;
      const range = (24 + 28 * lit) * (1 - 0.18 * (player.crouch ?? 0)) * (1.2 - 0.2 * stormK);
      if (see && dist > range && S.time - lastShotAt > 1.2 && stormFlash < 0.25) see = false;
      if (see && !e.sees && S.time - e.spotted > 8) {
        e.spotted = S.time;
        e.lastSeen.set(px, 0, pz);
        callout(e, "contact");
      }
      e.sees = see;
      if (see) e.lastSeen.set(px, 0, pz);
    }
    e.stagger = Math.max(0, e.stagger - dt);
    e.strafeT -= dt;
    if (e.strafeT <= 0) {
      e.strafe = Math.random() < 0.5 ? -1 : 1;
      e.strafeT = rnd(1.2, 3);
    }
    e.coverCD -= dt;
    e.modeT += dt;
    let wantYaw = e.yaw, moveX = 0, moveZ = 0, speed = 0, aim = 0, pitch = 0;
    const faceP = () => {
      wantYaw = Math.atan2(-dx, -dz);
      pitch = Math.atan2((player.eyeHeight ?? EYE_H) - 1.45, Math.max(dist, 1));
    };
    if (e.downed) {
      // down: he bleeds, faces the player, shuffles back to cover if it is near, and fires
      // short bursts from where he sits; in the end he bleeds out
      e.bleed -= dt;
      if (e.bleed <= 0) return void killEnemy(e, V(0, 0, 1), false, { bled: true });
      if (e.crawlTo) {
        const cx = e.crawlTo[0] - e.x, cz = e.crawlTo[1] - e.z, d = Math.hypot(cx, cz);
        if (d > 0.3) (moveX = cx / d), (moveZ = cz / d), (speed = 0.35);
        else e.crawlTo = null;
      }
      wantYaw = Math.atan2(-(e.lastSeen.x - e.x), -(e.lastSeen.z - e.z));
      if (e.sees) (faceP(), (aim = 1), engage(e, dt, dist));
      aim = 1;
      // (his own legs carry him no further than that)
      e.wound.low = 0;
    } else
    // wounded: back to cover further off, once
    if (e.hp < 45 && !e.fellBack && e.role !== "rush") {
      e.fellBack = true;
      const c = findCover(e, px, pz, true);
      if (c && goCover(e, c, true)) callout(e, "hurt");
    }
    if (e.wound.unarmed && e.mode !== "toCover") {
      // no rifle: down behind his cover, watching; found there, he makes for another
      if (e.cover) {
        const d = Math.hypot(e.cover[0] - e.x, e.cover[1] - e.z);
        if (d > 0.35) (moveX = (e.cover[0] - e.x) / d), (moveZ = (e.cover[1] - e.z) / d), (speed = 2);
      }
      wantYaw = Math.atan2(-(e.lastSeen.x - e.x), -(e.lastSeen.z - e.z));
      e.burst = 0;
      if (((e.sees && dist < 8) || !e.cover) && e.coverCD <= 0) {
        e.coverCD = 4;
        const c = findCover(e, px, pz, true);
        if (c) goCover(e, c, true);
      }
    } else if (e.mode === "toCover") {
      // run to it, rifle half up
      if (follow(e)) (moveX = mv.x), (moveZ = mv.z), (speed = 3.4), (wantYaw = Math.atan2(-moveX, -moveZ));
      else (e.mode = "hide"), (e.modeT = 0), (e.hideT = rnd(0.6, 1.6) * (e.retreat ? 2 : 1));
      aim = 0.35;
      if (e.modeT > 9) leaveCover(e, 1);
    } else if (e.mode === "hide" || e.mode === "back") {
      // behind it: wait, face where the player is, then lean out again
      if (e.mode === "back") {
        const d = Math.hypot(e.cover[0] - e.x, e.cover[1] - e.z);
        if (d > 0.35) (moveX = (e.cover[0] - e.x) / d), (moveZ = (e.cover[1] - e.z) / d), (speed = 2.2);
        else (e.mode = "hide"), (e.modeT = 0), (e.hideT = rnd(0.8, 2.0) * (e.retreat ? 1.6 : 1));
      }
      wantYaw = Math.atan2(-(e.lastSeen.x - e.x), -(e.lastSeen.z - e.z));
      aim = 0.5;
      e.aimT = Math.max(0, e.aimT - dt * 2);
      if (e.mode === "hide") {
        e.hideT -= dt;
        if (e.sees && dist < 55) {
          // the cover no longer covers (the player moved): fight from here and find another
          faceP();
          aim = 1;
          engage(e, dt, dist);
          if (e.modeT > 1.2) leaveCover(e, 0.5);
        } else if (e.hideT <= 0) {
          if (e.cycles >= 3 || dist < 10) leaveCover(e, 2);
          else (e.mode = "peek"), (e.modeT = 0), (e.bursts = 0);
        }
      }
    } else if (e.mode === "peek") {
      // lean out to the side, shoot a burst or two, duck back
      const d = Math.hypot(e.peek[0] - e.x, e.peek[1] - e.z);
      if (d > 0.3) (moveX = (e.peek[0] - e.x) / d), (moveZ = (e.peek[1] - e.z) / d), (speed = 1.8);
      aim = 1;
      if (e.sees) {
        faceP();
        const firing = engage(e, dt, dist);
        if (!firing && (e.bursts >= 1 + (e.cycles & 1) || e.modeT > 3.5)) (e.mode = "back"), (e.modeT = 0), e.cycles++;
      } else {
        wantYaw = Math.atan2(-(e.lastSeen.x - e.x), -(e.lastSeen.z - e.z));
        if (e.modeT > 1.6) leaveCover(e, 0.5); // the player is not where he was
      }
      // hit while out: straight back in
      if (e.stagger > 0 && e.burst === 0) (e.mode = "back"), (e.modeT = 0), e.cycles++;
    } else if (e.sees && dist < 55) {
      // in the open: face him, aim, fire bursts, sidestep; then look for cover
      faceP();
      aim = 1;
      const firing = engage(e, dt, dist);
      const far = e.role === "rush" ? 12 : 28, close = e.role === "rush" ? 4 : 9;
      if (dist > far) (moveX = dx / dist), (moveZ = dz / dist), (speed = e.role === "rush" ? 2.6 : 1.7);
      else if (dist < close) (moveX = -dx / dist), (moveZ = -dz / dist), (speed = 1.3);
      else if (!firing) (moveX = (-dz / dist) * e.strafe), (moveZ = (dx / dist) * e.strafe), (speed = e.role === "rush" ? 2 : 1.1);
      if (e.role !== "rush" && e.coverCD <= 0 && e.burst === 0) {
        e.coverCD = 3 + Math.random() * 2;
        const c = findCover(e, px, pz);
        if (c) goCover(e, c);
      }
    } else {
      e.aimT = Math.max(0, e.aimT - dt * 2);
      e.burst = 0;
      // hunt: along the path to where he last knew you were, or to you;
      // a flanker first swings wide to the player's side
      e.repath -= dt;
      if (e.repath <= 0 || !e.path) {
        e.repath = rnd(1.6, 3);
        let tx = e.lastSeen.x || px, tz = e.lastSeen.z || pz;
        // not seen for a while: come looking where you are
        if (S.time - lastSeenAt(e) > 6) (tx = px), (tz = pz);
        if (e.role === "flank" && !e.flanked) {
          const y = player.yawSmooth, side = e.flankSide;
          const fx = px + Math.cos(y) * 13 * side + Math.sin(y) * 4, fz = pz - Math.sin(y) * 13 * side + Math.cos(y) * 4;
          if (Math.hypot(fx - e.x, fz - e.z) < 5 || e.modeT > 25 || !freeAt(fx, fz)) e.flanked = true;
          else (tx = fx), (tz = fz);
        }
        const path = findPath(e.x, e.z, tx, tz, 7000);
        if (path) (e.path = path), (e.pathI = 1);
      }
      if (follow(e)) {
        moveX = mv.x;
        moveZ = mv.z;
        speed = dist > 20 || e.role === "flank" ? 3.3 : 2.2;
        wantYaw = Math.atan2(-moveX, -moveZ);
      }
      aim = dist < 30 ? 0.6 : 0;
    }
    // turn
    let dy = wantYaw - e.yaw;
    while (dy > Math.PI) dy -= Math.PI * 2;
    while (dy < -Math.PI) dy += Math.PI * 2;
    e.yaw += clamp(dy, -dt * 5, dt * 5);
    // a hurt leg: no running, and slower than that; low on blood, he keeps low and slow
    const w = e.wound, leg = Math.max(w.legL, w.legR);
    if (leg > 0) speed = Math.min(speed, 3.4 - 2.2 * leg) * (1 - 0.3 * leg);
    const lowNow = (e.hp < 35 || w.unarmed) && !e.downed ? 1 : 0;
    if (lowNow) speed = Math.min(speed, 1.1);
    if (Math.abs(w.low - lowNow) > 1e-3) (w.low += clamp(lowNow - w.low, -dt * 2, dt * 2)), e.sol.wounds(w);
    // step (slides along solids; the others' bodies push him apart)
    const sp = e.downed ? speed : e.stagger > 0 ? speed * 0.3 : speed;
    tmpV.set(e.x + moveX * sp * dt, 0, e.z + moveZ * sp * dt);
    // a hit's shove, dying away
    if (e.kx || e.kz) {
      tmpV.x += e.kx * dt;
      tmpV.z += e.kz * dt;
      const f = Math.exp(-dt * 7);
      e.kx = Math.abs(e.kx * f) < 0.01 ? 0 : e.kx * f;
      e.kz = Math.abs(e.kz * f) < 0.01 ? 0 : e.kz * f;
    }
    for (const o of enemies) {
      if (o === e || !o.alive) continue;
      const ox = tmpV.x - o.x, oz = tmpV.z - o.z, od = Math.hypot(ox, oz);
      if (od < 0.8 && od > 1e-4) (tmpV.x += (ox / od) * (0.8 - od) * 0.5), (tmpV.z += (oz / od) * (0.8 - od) * 0.5);
    }
    pushOutSolid(tmpV);
    e.x = tmpV.x;
    e.z = tmpV.z;
    doors?.bump(e.x, e.z, S.time);
    // stuck? ask for a new path (out of cover, if that is where he was going)
    e.stuck += dt;
    if (e.stuck > 1) {
      if (Math.hypot(e.x - e.lastX, e.z - e.lastZ) < 0.25 && sp > 0.5) {
        e.repath = 0;
        if (e.mode !== "hunt") leaveCover(e, 1);
      }
      e.lastX = e.x;
      e.lastZ = e.z;
      e.stuck = 0;
    }
    e.speed += (sp - e.speed) * (1 - Math.exp(-dt / 0.2));
    e.aim = aim;
    e.pitch = pitch;
  }
  const lastSeenTimes = new WeakMap();
  const lastSeenAt = (e) => lastSeenTimes.get(e) ?? 0;
  const pushOutSolid = (p) => {
    // the solids' own push-out through the player's collision (radius 0.38), without the player
    for (let pass = 0; pass < 2; pass++) {
      let hit = false;
      for (const b of solids) {
        if (b.off) continue;
        const wx = p.x - b.cx, wz = p.z - b.cz;
        if (Math.abs(wx) > b.reach + 0.4 || Math.abs(wz) > b.reach + 0.4) continue;
        let lx = wx * b.c - wz * b.s, lz = wx * b.s + wz * b.c;
        const qx = clamp(lx, -b.hx, b.hx), qz = clamp(lz, -b.hz, b.hz);
        const ddx = lx - qx, ddz = lz - qz, d2 = ddx * ddx + ddz * ddz;
        if (d2 >= 0.16) continue;
        hit = true;
        if (d2 > 1e-8) {
          const d = Math.sqrt(d2);
          lx = qx + (ddx / d) * 0.4;
          lz = qz + (ddz / d) * 0.4;
        } else {
          const ex = b.hx - Math.abs(lx), ez = b.hz - Math.abs(lz);
          if (ex < ez) lx = (lx < 0 ? -1 : 1) * (b.hx + 0.4);
          else lz = (lz < 0 ? -1 : 1) * (b.hz + 0.4);
        }
        p.x = b.cx + lx * b.c + lz * b.s;
        p.z = b.cz - lx * b.s + lz * b.c;
      }
      if (!hit) break;
    }
  };

  // ------------------------------------------------------------ grenades (grenades.js)
  const nades = createGrenades({
    scene, mats, fx, sound, physics,
    hear: (x, z) => ({ dist: Math.hypot(x - player.position.x, z - player.position.z), pan: panFor(x, z) }),
  });
  const throwDir = V(0, 0, 0), throwP = V(0, 0, 0);
  function throwGrenade(kind = "frag") {
    if (S.dead || S.paused || S.throwT >= 0 || S.reloadT >= 0) return false;
    if (S[kind] <= 0) {
      hud.toast(kind === "frag" ? "SIN GRANADAS · llegan con la próxima oleada" : "SIN HUMO · llega con la próxima oleada", 1.4);
      return false;
    }
    S[kind]--;
    S.throwT = 0;
    S.throwKind = kind;
    S.thrown = false;
    vm.throwGrenade(kind); // the right hand throws it (viewmodel.js THROW: the same timing)
    sound.pin?.();
    player.aiming = false;
    hud.setAimButton(false);
    return true;
  }
  function releaseGrenade() {
    S.thrown = true;
    throwDir.set(0, 0, -1).applyQuaternion(cam.quaternion);
    if (hero && player.thirdPerson && hero.handR) hero.handR(throwP);
    else {
      cam.getWorldPosition(throwP);
      throwP.addScaledVector(throwDir, 0.35).add(V(Math.cos(player.yaw) * 0.18, -0.15, -Math.sin(player.yaw) * 0.18));
    }
    // (not out through a wall the hand is up against)
    const t = rayWall(player.position.x, player.position.z, throwP.x - player.position.x, throwP.z - player.position.z, 1);
    if (t < 1) throwP.set(player.position.x, throwP.y, player.position.z);
    const v = throwDir.clone().multiplyScalar(S.throwKind === "frag" ? 15 : 13.5).add(V(0, 3.2, 0)).addScaledVector(player.velocity, 0.6);
    nades.throw(S.throwKind, throwP, v);
  }
  /** A frag went off at p: whoever it can see is hurt, the loose things fly, the view shakes. */
  function blast(p) {
    for (const e of enemies) {
      if (!e.alive) continue;
      const d = Math.hypot(e.x - p.x, 1 - p.y, e.z - p.z);
      if (d > 8.5 || !lineClear(p.x, p.z, e.x, e.z)) continue;
      const dmg = 200 * Math.pow(1 - d / 8.5, 1.25);
      e.hp -= dmg;
      // the blast's way, in his own frame
      const bx = e.x - p.x, bz = e.z - p.z, bl = Math.hypot(bx, bz) || 1;
      const c = Math.cos(e.yaw), sn = Math.sin(e.yaw);
      const lx = (bx / bl) * c - (bz / bl) * sn, lz = (bx / bl) * sn + (bz / bl) * c;
      if (e.hp <= 0) {
        killEnemy(e, V(lx, 0, lz), false);
        S.nadeKills++;
        hud.hitMarker(true, false);
        sound.hitConfirm(true, false);
      } else {
        e.sol.stun(V(lx, 0, lz), Math.min(1.5, dmg / 40));
        e.stagger = 0.8 + Math.min(0.8, dmg / 80);
        e.kx = (e.kx || 0) + (bx / bl) * 1.2;
        e.kz = (e.kz || 0) + (bz / bl) * 1.2;
        e.lastSeen.set(player.position.x, 0, player.position.z);
        e.repath = Math.min(e.repath, 0.3);
        hud.hitMarker(false, false);
      }
    }
    const pd = Math.hypot(player.position.x - p.x, 1 - p.y, player.position.z - p.z);
    if (pd < 7.5 && lineClear(p.x, p.z, player.position.x, player.position.z)) hurtPlayer(Math.round(120 * Math.pow(1 - pd / 7.5, 1.2)), p.x, p.z);
    const k = clamp(1.4 - pd / 18, 0, 1.2);
    player.shake?.(k);
    player.jolt?.(0.01 * k, (Math.random() - 0.5) * 0.02 * k, (Math.random() - 0.5) * 0.05 * k, 0);
    if (pd < 25) haptics?.hurt(20 * k);
    hud.suppress?.(0.4 * k);
    props?.blast(p, 80, 7.5);
    // the dead (and those it just killed) thrown, their rifles too: a change of speed, the same for every part
    physics?.blast(p, 8, 8, GROUP.BODY | GROUP.GUN, true);
  }

  // ------------------------------------------------------------ the player's rifle
  let lastShotAt = -99;
  const rayOrigin = V(0, 0, 0), rayDir = V(0, 0, 0), hitP = V(0, 0, 0), muzzleW = V(0, 0, 0);
  /** Does a ray pass within r of c, ahead of its origin or from inside? */
  function rayNear(o, d, c, r) {
    const ox = c.x - o.x, oy = c.y - o.y, oz = c.z - o.z;
    const t = ox * d.x + oy * d.y + oz * d.z;
    const dd = ox * ox + oy * oy + oz * oz;
    return dd <= r * r || (t > 0 && dd - t * t <= r * r);
  }
  const headC = V(0, 0, 0), hitN = V(0, 0, 0);

  function fireRound() {
    S.mag--;
    S.shots++;
    S.cooldown = 60 / GUN.rpm;
    lastShotAt = S.time;
    const aimK = vm.aimAmount;
    const moving = clamp(player.speed / 2.3, 0, 1);
    // crouched, the shots group tighter (a braced body)
    const sp = GUN.spread;
    const cone = ((sp[0] * (1 - aimK) + sp[1] * aimK) * (1 + moving * 0.9) + S.spread * (0.014 - aimK * 0.009)) * (1 - 0.22 * (player.crouch ?? 0));
    S.spread = Math.min(1, S.spread + 0.11 * Math.sqrt(GUN.recoil));
    cam.getWorldPosition(rayOrigin);
    camDir.set(0, 0, -1).applyQuaternion(cam.quaternion);
    const third = hero && player.thirdPerson;
    if (third) {
      // behind the body the round still goes where the crosshair is, but it
      // starts level with the body: nothing between the lens and the back is hit
      const t0 = (player.position.x - rayOrigin.x) * camDir.x + (player.eyeHeight - rayOrigin.y) * camDir.y + (player.position.z - rayOrigin.z) * camDir.z;
      if (t0 > 0) rayOrigin.addScaledVector(camDir, t0);
    }
    // a shotgun's charge: its pellets spread by the choke round the aim's wander
    const pellets = GUN.pellets || 1;
    const cx = (Math.random() - 0.5) * (pellets > 1 ? cone * 0.6 : 0), cy = (Math.random() - 0.5) * (pellets > 1 ? cone * 0.6 : 0);
    for (let i = 0; i < pellets; i++) shootRay(pellets > 1 ? GUN.choke : cone, i);
    function shootRay(cone, i) {
    // a random point in the cone
    const r = Math.sqrt(Math.random()) * cone, a = Math.random() * Math.PI * 2;
    const right = V(1, 0, 0).applyQuaternion(cam.quaternion), up = V(0, 1, 0).applyQuaternion(cam.quaternion);
    rayDir.copy(camDir).addScaledVector(right, Math.cos(a) * r + cx).addScaledVector(up, Math.sin(a) * r + cy).normalize();
    const range = GUN.range * (pellets > 1 ? 1 : 1);
    // what it hits: the nearest of the yard, the ground and a soldier
    let tBest = range, surface = null;
    // (the yard's solids have no height of their own: a shot that climbs above the stacks passes over them)
    const tw = rayWall(rayOrigin.x, rayOrigin.z, rayDir.x, rayDir.z, range, null, rayOrigin.y, rayDir.y);
    let pierce = -1; // where a round that went through a box came out of it
    if (tw < range && rayOrigin.y + rayDir.y * tw < 9) {
      (tBest = tw), (surface = "metal"), wallHit.top ? wallNrm.set(0, 1, 0) : wallNrm.set(wallN.x, 0, wallN.z);
      // a box is two skins of 2 mm corrugated steel with air between: a rifle
      // round goes through both across its width, not along its length
      const b = wallHit.b, exit = wallHit.exit;
      if (b?.pen && !wallHit.top && exit - tw < 3.4) {
        // the hole in: sparks where it went in, a bright flake out the far side
        tmpV.copy(rayOrigin).addScaledVector(rayDir, tw);
        if (tw < 40) fx.impact(tmpV, wallNrm, "metal", rayDir);
        const ex = rayOrigin.x + rayDir.x * exit, ez = rayOrigin.z + rayDir.z * exit;
        if (exit < 40) fx.impact(tmpV.copy(rayOrigin).addScaledVector(rayDir, exit), rayDir, "metal", rayDir);
        const t2 = rayWall(ex, ez, rayDir.x, rayDir.z, range - exit, b, rayOrigin.y + rayDir.y * exit, rayDir.y);
        pierce = exit;
        tBest = exit + t2;
        surface = tBest < range && rayOrigin.y + rayDir.y * tBest < 9 ? "metal" : null;
        if (surface) wallNrm.set(wallN.x, 0, wallN.z);
        else tBest = Math.min(tBest, range);
      }
    }
    if (rayDir.y < -1e-4 && -rayOrigin.y / rayDir.y < tBest) (tBest = -rayOrigin.y / rayDir.y), (surface = "ground");
    // the soldiers: first a ball round each, then his own zones on his bones (hitzones.js)
    let target = null, part = null, side = 0, cap = null;
    for (const e of enemies) {
      if (!e.alive) continue;
      const dx = e.x - rayOrigin.x, dz = e.z - rayOrigin.z;
      if (dx * dx + dz * dz > (tBest + 2) * (tBest + 2)) continue;
      headC.set(e.x, 1.0, e.z);
      if (!rayNear(rayOrigin, rayDir, headC, 1.25)) continue;
      // (just moved there, not yet drawn: his bones carried there first)
      const rm = e.sol.root.matrixWorld.elements;
      if (Math.abs(rm[12] - e.x) + Math.abs(rm[14] - e.z) > 0.3) e.sol.root.updateMatrixWorld(true), (e.posed = NaN);
      const h = e.sol.zones.test(rayOrigin, rayDir, tBest, e.posed ?? S.time);
      e.posed = S.time;
      if (h) (tBest = h.t), (target = e), (part = h.zone), (side = h.side), (cap = h.part), hitN.copy(h.normal);
    }
    // the loose things on the apron (physprops.js): a round that meets one first pushes it
    const prop = props?.raycast(rayOrigin, rayDir, tBest);
    if (prop) (tBest = prop.t), (target = null), (surface = "prop");
    // a floodhead up on its mast
    const lamp = lamps?.raycast(rayOrigin, rayDir, tBest);
    if (lamp) (tBest = lamp.t), (target = null), (surface = "lamp");
    // a body on the ground, or a dropped rifle (physics.js): the round pushes it
    const fallen = physics?.raycast(rayOrigin, rayDir, tBest, GROUP.BODY | GROUP.GUN);
    if (fallen) (tBest = fallen.t), (target = null), (surface = "fallen");
    hitP.copy(rayOrigin).addScaledVector(rayDir, tBest);
    // where the muzzle is drawn, carried into the world (effects.js)
    if (third) hero.muzzle.getWorldPosition(muzzleW);
    else fx.heldToWorld(vm.muzzle, vm.cam, muzzleW);
    // every fourth round in the magazine is a tracer
    if (i === 0 && pellets === 1 && tBest > 4 && S.shots % 4 === 0) fx.tracer(muzzleW, hitP, { speed: 520 });
    // effects and damage
    if (target) {
      S.hits++;
      // his helmet or a plate (armor.js): stopped, or through with less
      const armour = target.sol.armor.take(cap, hitN, rayDir, GUN.caliber);
      const stopped = !!armour?.stopped;
      let dmg = zoneDamage(GUN.dmg, part) * rnd(0.9, 1.1) * (armour ? armour.keep : 1);
      // a shotgun's pellets lose their punch with the distance
      if (pellets > 1) dmg *= clamp(1.3 - tBest / GUN.range, 0.2, 1);
      // through steel the round arrives slowed and tumbling
      const through = pierce > 0 && tBest > pierce;
      if (through) dmg *= 0.55;
      if (target.hp - dmg <= 0) (through && S.wallbangs++), (player.slideAmount > 0.2 && S.slideKills++);
      target.hp -= dmg;
      if (stopped) {
        // sparks off the steel, a clang, and maybe a whine away
        fx.impact(hitP, hitN, "metal", rayDir);
        if (i < 3) sound.impact(tBest, panFor(target.x, target.z), "metal");
        if (i === 0 && Math.random() < 0.4) sound.ricochet(panFor(target.x, target.z), tBest);
      } else {
        fx.impact(hitP, tmpV.copy(rayDir).negate(), part === "head" ? "head" : "body", rayDir);
        if (i < 3) sound.impact(tBest, panFor(target.x, target.z), "body");
      }
      const headshot = part === "head" && !stopped;
      // (a round that would have killed him may put him on the ground instead: see goDown)
      let down = false;
      if (target.hp <= 0 && !target.downed && !target.wound.unarmed && !headshot && part !== "neck" && !through
        && target.hp > -30 && i === 0 && Math.random() < TUNE.downChance) (down = true), goDown(target);
      const kill = target.hp <= 0;
      hud.hitMarker(kill, headshot, stopped && !kill);
      sound.hitConfirm(kill, headshot);
      haptics?.hit(kill, headshot);
      if (headshot) S.headshots += kill ? 1 : 0;
      if (armour?.cracked && i === 0) hud.toast("PLACA ROTA", 0.9);
      // the bullet's way in his own frame, and the side it came from
      const c = Math.cos(target.yaw), sn = Math.sin(target.yaw);
      const lx = rayDir.x * c - rayDir.z * sn, lz = rayDir.x * sn + rayDir.z * c;
      if (kill) killEnemy(target, V(lx, 0, lz), headshot, { point: hitP.clone(), J: rayDir.clone().multiplyScalar(roundPush()) });
      else if (down) target.sol.react("chest", side || 0, tmpA.set(lx, 0, lz), 1);
      else {
        // he takes it (soldiermodel.js react): by where it hit, which side, how heavy the round;
        // on the trunk the side is where it went in, left (+) or right of his middle
        if (!side) side = clamp(((hitP.x - target.x) * -c + (hitP.z - target.z) * sn) / 0.16, -1, 1);
        const k = (GUN.dmg[0] / 35) * (through ? 0.6 : 1) * (stopped ? 0.75 : 1);
        const off = target.sol.react(part, side, tmpA.set(lx, 0, lz), k);
        if (!stopped) wound(target, part, side, dmg);
        target.stagger = Math.max(target.stagger, off);
        target.aimT *= part === "arm" || part === "forearm" ? 0 : 0.4;
        // and a step back along the round, less on the legs (they fold instead)
        const shove = (/thigh|shin|foot/.test(part) ? 0.25 : 0.7) * Math.min(2.5, k);
        target.kx = (target.kx || 0) + rayDir.x * shove;
        target.kz = (target.kz || 0) + rayDir.z * shove;
        target.lastSeen.set(player.position.x, 0, player.position.z);
        target.sees = true;
        target.seeT = 0.5;
      }
    } else if (surface === "lamp") {
      if (lamps.shoot(lamp.head, hitP, tBest)) {
        S.lightsOut++;
        hud.toast("REFLECTOR APAGADO · ZONA A OSCURAS", 1.6);
      }
    } else if (surface === "fallen") {
      const gun = (fallen.collider.collisionGroups() >>> 16) & GROUP.GUN;
      fx.impact(hitP, fallen.normal, gun ? "metal" : "body", rayDir);
      if (i < 2) sound.impact(tBest, 0, gun ? "metal" : "body");
      fallen.collider.parent()?.applyImpulseAtPoint(tmpV.copy(rayDir).multiplyScalar(roundPush() * (gun ? 0.25 : 0.6)), hitP, true);
    } else if (surface === "prop") {
      const kind = props.shoot(prop, rayDir);
      fx.impact(hitP, prop.normal, kind, rayDir);
      sound.impact(tBest, 0, kind);
    } else if (surface) {
      fx.impact(hitP, surface === "ground" ? UPN : wallNrm, surface, rayDir);
      if (i < 2) sound.impact(tBest, 0, surface);
      // a glancing round off steel whines away
      if (surface === "metal" && Math.abs(rayDir.x * wallNrm.x + rayDir.z * wallNrm.z) < 0.5 && Math.random() < 0.5) sound.ricochet(0, tBest);
    }
    }
    // the kick: up, a little sideways, less at the sight
    const k = (1 - aimK * 0.35) * GUN.recoil;
    player.jolt(rnd(0.010, 0.016) * k, rnd(-0.005, 0.005) * k, rnd(-0.004, 0.004), 0.45);
    player.shake?.(0.35 * Math.min(2, k));
    vm.fire(S.mag === 0);
    hero?.fire();
    haptics?.fire();
    if (third) fx.worldCasing(hero.eject);
    else fx.casing(vm.eject);
    S.inRow = S.time - lastRoundAt < 0.2 ? S.inRow + 1 : 1;
    lastRoundAt = S.time;
    if (GUN.sound.kind === "suppressed") sound.shot(0, 0, true);
    else sound.ownShot(GUN.sound);
    lightT = 0.04;
    // a suppressor lets out a fraction of the flash: the first round's pop more; an open muzzle all of it
    muzzleLight.intensity = GUN.sound.kind !== "suppressed" ? 2400 * Math.sqrt(GUN.recoil) : S.inRow === 1 ? 900 : 420;
    muzzleLight.position.copy(muzzleW);
    // soldiers who hear it come looking
    for (const e of enemies) if (e.alive && !e.sees && Math.hypot(e.x - player.position.x, e.z - player.position.z) < 90) (e.lastSeen.set(player.position.x, 0, player.position.z), (e.repath = Math.min(e.repath, 0.5)));
  }
  let lastRoundAt = -9, smokeT = 0, heat = 0, dryToldAt = -9;

  // what the challenges count (challenges.js): told as it happens, so a
  // challenge done mid-game says so at once
  const TRACKED = ["kills", "headshots", "nadeKills", "wallbangs", "lightsOut", "slideKills", "boxKills"];
  const told = Object.fromEntries(TRACKED.map((k) => [k, 0]));
  let toldWave = 0;
  function tellProgress() {
    const won = [];
    for (const k of TRACKED)
      if (S[k] > told[k]) {
        won.push(...progress.add(k, S[k] - told[k]));
        told[k] = S[k];
      }
    if (S.wave > toldWave) (won.push(...progress.best("wave", S.wave)), (toldWave = S.wave));
    for (const c of won) announce(c);
  }
  const announce = (c) => {
    hud.toast(`DESAFÍO «${c.name.toUpperCase()}» · ${progress.rewardName(c).toUpperCase()} DESBLOQUEADO`, 3.2);
    sound.hitConfirm?.(true, true);
  };

  /** How hard the gun in the hands' round pushes what it hits (N s): more for a heavy round, shared by a shotgun's pellets. */
  const roundPush = () => (14 + 12 * GUN.recoil) / Math.sqrt(GUN.pellets || 1);
  function killEnemy(e, dir = V(0, 0, -1), head = false, hit = {}) {
    if (doors?.inside(player.position.x, player.position.z)) S.boxKills++;
    e.alive = false;
    e.hp = 0;
    e.deadT = 0;
    e.dying = true;
    e.sol.die(dir, head, { vel: V(e.vx || 0, 0, e.vz || 0), ...hit });
    S.kills++;
    corpses.push(e);
  }
  const corpses = [];
  // the dead lie where they fell for a while; the pool's soldiers are few, so
  // when one is needed the longest dead (out of sight if possible) is taken
  const CORPSE_T = 45;
  function bury(e) {
    e.dying = false;
    e.sol.root.visible = false;
    e.sol.reset();
    const k = corpses.indexOf(e);
    if (k >= 0) corpses.splice(k, 1);
  }
  function oldestCorpse() {
    let best = null;
    for (const e of corpses) if (e.deadT > 4 && (!best || (!e.sol.root.visible && best.sol.root.visible) || (e.sol.root.visible === best.sol.root.visible && e.deadT > best.deadT))) best = e;
    return best;
  }

  function startReload() {
    if (S.dead || S.reloadT >= 0 || S.throwT >= 0 || S.mag >= GUN.mag + 1 || S.reserve <= 0 || vm.reloading || S.switchT > 0) return;
    // with a round still in the chamber it is a quick change; empty, the bolt has to be sent home too
    const dry = S.mag === 0;
    // a shotgun is loaded a shell at a time ("shell", vmEvent), as many as fit or are left
    const shells = Math.min(GUN.mag - S.mag + (dry ? 0 : 0), S.reserve);
    if (GUN.kind === "shotgun" && shells <= 0) return;
    S.reloadT = 0;
    S.reloadLen = vm.startReload(dry, shells) ?? vm.reloadTime(dry, shells);
    S.reloadDry = dry;
    player.aiming = false;
    hud.setAimButton(false);
  }
  /** The hands' reload, step by step (viewmodel.js calls this through main.js). */
  function vmEvent(name) {
    if (name === "release" || name === "pouch" || name === "seat" || name === "slap" || name === "shell" || name === "pumpBack" || name === "pumpFwd") sound.reload(name);
    if (name === "pumpBack") player.jolt?.(0.003, 0, -0.004, 0);
    if (name === "shell" && S.reloadT >= 0 && S.reserve > 0) (S.mag++, S.reserve--);
    if (name === "seat" || name === "slap") haptics?.reload();
    // the head follows the hands a little: a nod as the magazine seats, a flinch at the bolt catch
    if (name === "seat") player.jolt?.(-0.006, 0.002, 0.004, 0);
    if (name === "slap") player.jolt?.(0.004, -0.003, -0.006, 0);
    if (name === "release") player.jolt?.(0.002, 0, 0.003, 0);
  }

  // ------------------------------------------------------------ waves
  function startWave() {
    S.wave++;
    S.queue = Math.min(18, 3 + 2 * (S.wave - 1));
    S.between = -1;
    S.spawnT = 0;
    hud.banner("OLEADA " + S.wave, "Elimina a todos los hostiles");
  }
  function waveCleared() {
    S.between = 8;
    hud.banner("OLEADA SUPERADA", "Vida y munición repuestas", 3.2);
    S.hp = Math.min(TUNE.playerHP, S.hp + 40);
    S.reserve = GUN.reserve;
    for (const id of kit.guns) if (id !== GUN.id) (kit.ammo[id].reserve = WEAPON[id].reserve), (kit.ammo[id].mag = Math.max(kit.ammo[id].mag, WEAPON[id].mag));
    S.frag = Math.min(3, S.frag + 1);
    S.smoke = Math.min(3, S.smoke + 1);
    if (S.reloadT < 0) (S.mag = Math.max(S.mag, GUN.mag)), vm.refill?.();
  }

  function restart() {
    S.hp = TUNE.playerHP;
    for (const id of kit.guns) kit.ammo[id] = full(id);
    kit.slot = 0;
    GUN = WEAPON[kit.guns[0]];
    vm.setWeapon(GUN.id, true);
    hud.setWeapon?.(GUN, WEAPON[kit.guns[1]]);
    hero?.setWeapon?.(GUN.id);
    S.mag = GUN.mag;
    S.reserve = GUN.reserve;
    S.reloadT = -1;
    S.switchT = 0;
    vm.refill?.();
    vm.draw?.();
    props?.reset();
    S.cooldown = 0;
    S.burstLeft = 0;
    S.spread = 0;
    S.dead = false;
    S.wave = 0;
    S.queue = 0;
    S.between = 2.5;
    S.kills = S.shots = S.hits = S.headshots = S.nadeKills = S.wallbangs = S.lightsOut = S.slideKills = S.boxKills = 0;
    for (const k of TRACKED) told[k] = 0;
    S.frag = S.smoke = 2;
    S.throwT = -1;
    nades.clear();
    lamps?.reset();
    doors?.reset();
    S.startedAt = S.time;
    for (const e of enemies) {
      e.alive = false;
      e.dying = false;
      e.sol.root.visible = false;
      e.sol.reset();
    }
    corpses.length = 0;
    fx.clear();
    player.respawn();
    hud.hideDeath();
  }

  // ------------------------------------------------------------ the frame
  const frustum = new THREE.Frustum(), pm = new THREE.Matrix4(), sph = new THREE.Sphere();
  return {
    state: S,
    enemies,
    restart,
    reload: startReload,
    vmEvent,
    /** The gun in the hands (weapons.js def) and the two carried. */
    get weapon() {
      return GUN;
    },
    get loadout() {
      return kit.guns.slice();
    },
    /** To the other gun (slot 0 primary, 1 sidearm; none: the other one). */
    switchWeapon(slot = 1 - kit.slot) {
      if (S.dead || slot === kit.slot || S.throwT >= 0 || !kit.guns[slot]) return false;
      kit.ammo[GUN.id] = { mag: S.mag, reserve: S.reserve };
      S.reloadT = -1;
      kit.slot = slot;
      GUN = WEAPON[kit.guns[slot]];
      S.mag = kit.ammo[GUN.id].mag;
      S.reserve = kit.ammo[GUN.id].reserve;
      S.switchT = vm.setWeapon(GUN.id);
      S.spread = 0;
      sound.reload("draw");
      hud.setWeapon?.(GUN, WEAPON[kit.guns[1 - kit.slot]]);
      hero?.setWeapon?.(GUN.id);
      return true;
    },
    /** A new choice of guns (the Arsenal): taken up at once, full. */
    setLoadout(guns) {
      kit.guns = guns.slice();
      for (const id of kit.guns) kit.ammo[id] = full(id);
      kit.slot = 0;
      GUN = WEAPON[kit.guns[0]];
      S.mag = GUN.mag;
      S.reserve = GUN.reserve;
      S.reloadT = -1;
      S.switchT = vm.setWeapon(GUN.id);
      hud.setWeapon?.(GUN, WEAPON[kit.guns[1 - kit.slot]]);
      hero?.setWeapon?.(GUN.id);
    },
    /** The weather now (main.js): the lightning's flash 0..1 and the storm's swell. */
    weather(flash, k) {
      stormFlash = flash;
      stormK = k;
      // a strike lights every soldier on the apron for a moment: the radar marks them
      if (flash > 0.45) for (const e of enemies) if (e.alive) e.flashT = 1;
    },
    pause(v) {
      S.paused = v ?? !S.paused;
      return S.paused;
    },
    get paused() {
      return S.paused;
    },
    /** Test hook: put a soldier at (x, z), facing the player. */
    spawnAt(x, z) {
      const e = enemies.find((o) => !o.alive && !o.dying);
      if (!e) return null;
      e.x = x;
      e.z = z;
      e.yaw = Math.atan2(-(player.position.x - x), -(player.position.z - z));
      e.path = null;
      activate(e);
      return e;
    },
    /** Test hook: put him on the ground, wounded (goDown). */
    down(e) {
      goDown(e);
    },
    /** Test hook: a wound that stays (part a hit zone, side +1 his left), as a round of dmg would leave. */
    wound(e, part, side, dmg) {
      wound(e, part, side, dmg);
    },
    /** Test hook: the player takes damage. */
    hurt(n) {
      hurtPlayer(n, player.position.x - 5, player.position.z);
    },
    /** Test hook: every soldier alive falls. */
    killAll() {
      for (const e of enemies) if (e.alive) killEnemy(e);
    },
    lineClear,
    rayWall,
    throwGrenade,
    nades,
    /** A throw under way: 0..1, or -1. */
    get throwing() {
      return S.throwT >= 0 ? Math.min(1, S.throwT / THROW_T) : -1;
    },
    nav: { blocked, NX, NZ, GRID },
    /** A path of (x, z) points through the yard, or null (bench.js). */
    findPath,
    update(dt) {
      if (S.paused) {
        hud.update(dt, S.hp / TUNE.playerHP);
        return;
      }
      dt = Math.min(dt, 0.05);
      S.time += dt;
      // aim follows the HUD
      if (!S.dead) player.aiming = hud.state.aim && S.reloadT < 0;
      // ---- the rifle
      S.cooldown = Math.max(0, S.cooldown - dt);
      S.spread = Math.max(0, S.spread - dt * 1.6);
      if (S.reloadT >= 0) {
        S.reloadT += dt;
        if (S.reloadT >= S.reloadLen) {
          // a fresh magazine, and the round left in the chamber if there was one
          // (a shotgun's shells went in one by one as the hand pushed them: vmEvent)
          if (GUN.kind !== "shotgun") {
            const full = GUN.mag + (S.reloadDry ? 0 : 1);
            const need = full - S.mag, take = Math.min(need, S.reserve);
            S.mag += take;
            S.reserve -= take;
          }
          S.reloadT = -1;
        }
      }
      if (S.throwT >= 0) {
        S.throwT += dt;
        if (!S.thrown && S.throwT >= RELEASE_T && !S.dead) releaseGrenade();
        if (S.throwT >= THROW_T || S.dead) S.throwT = -1;
      }
      nades.update(dt, blast);
      lamps?.update(dt);
      tellProgress();
      doors?.update(dt, player.position);
      S.switchT = Math.max(0, (S.switchT || 0) - dt);
      // a semi-automatic fires once a pull: the trigger has to be let go between
      // (a press since the last frame counts as a pull, however short)
      const pulled = (hud.state.pulls ?? 0) !== S.pulls;
      S.pulls = hud.state.pulls ?? 0;
      if (!hud.state.firing || pulled) S.semiHeld = false;
      const trigger = hud.state.firing || pulled;
      // a shotgun's loading is cut short by the trigger, if there is a shell to fire
      if (trigger && S.reloadT >= 0 && GUN.kind === "shotgun" && S.mag > 0 && !S.semiHeld) (vm.cancelReload(), (S.reloadT = -1));
      // a burst gun: one pull, three rounds at its rate (held or not)
      const bursting = GUN.fire === "burst" && S.burstLeft > 0;
      if (!S.dead && (trigger || bursting) && S.reloadT < 0 && S.cooldown <= 0 && S.throwT < 0 && S.switchT <= 0 && (!S.semiHeld || bursting)) {
        if (GUN.fire !== "auto") S.semiHeld = true;
        if (GUN.fire === "burst") S.burstLeft = bursting ? S.burstLeft - 1 : 2;
        if (S.mag > 0) fireRound();
        else {
          S.burstLeft = 0;
          sound.empty();
          S.cooldown = 0.3;
          if (S.reserve <= 0) {
            // nothing left: the click, and a word on it now and then
            vm.dryClick?.();
            if (S.time - dryToldAt > 2.5) (dryToldAt = S.time), hud.toast("SIN MUNICIÓN · llega con la próxima oleada", 1.6);
          }
          startReload();
        }
      }
      if (!S.dead && S.mag === 0 && S.reloadT < 0 && S.reserve > 0 && !hud.state.firing && S.switchT <= 0) startReload();
      vm.lowered = !S.dead && S.mag === 0 && S.reserve <= 0 && S.reloadT < 0 && S.throwT < 0;
      if (S.frag !== shownNades[0] || S.smoke !== shownNades[1]) (shownNades[0] = S.frag), (shownNades[1] = S.smoke), hud.setGrenades?.(S.frag, S.smoke);
      // ---- the player
      S.sinceHit += dt;
      if (!S.dead && S.sinceHit > TUNE.regenAfter && S.hp < TUNE.playerHP) S.hp = Math.min(TUNE.playerHP, S.hp + TUNE.regenRate * dt);
      if (S.dead) {
        S.deadT += dt;
        if (S.deadT > 1.4 && !deathShown) {
          deathShown = true;
          tellProgress();
          if (S.kills >= 10 && S.shots > 0 && S.hits / S.shots >= 0.45) for (const c of progress.add("accGames")) announce(c);
          hud.showDeath(records.save({ wave: S.wave, kills: S.kills, headshots: S.headshots, shots: S.shots, hits: S.hits, time: S.time - S.startedAt }), S.shots);
        }
      } else deathShown = false;
      // ---- the waves
      if (!S.dead) {
        if (S.between >= 0) {
          S.between -= dt;
          if (S.between <= 0) startWave();
        } else {
          S.spawnT -= dt;
          const cap = Math.min(TUNE.pool, 3 + Math.ceil(S.wave / 2));
          if (S.queue > 0 && S.spawnT <= 0 && alive() < cap) {
            const e = enemies.find((o) => !o.alive && !o.dying) ?? oldestCorpse();
            if (e && spawnEnemy(e)) {
              if (e.dying) bury(e);
              activate(e);
              S.queue--;
              S.spawnT = 1.2;
            } else S.spawnT = 0.5;
          }
          if (S.queue === 0 && alive() === 0) waveCleared();
        }
      }
      // ---- the soldiers
      cam.updateMatrixWorld();
      pm.multiplyMatrices(cam.projectionMatrix, cam.matrixWorldInverse);
      frustum.setFromProjectionMatrix(pm);
      for (const e of enemies) {
        if (e.alive) {
          enemyThink(e, dt);
          if (e.sees) lastSeenTimes.set(e, S.time);
        }
        if (!e.alive && !e.dying) continue;
        const r = e.sol.root;
        if (e.dying) {
          e.deadT += dt;
          if (e.deadT > CORPSE_T) {
            bury(e);
            continue;
          }
          // where the body lies now (the radar, the culling)
          const rag = e.sol.ragdoll;
          if (rag) rag.where(tmpA), (e.x = tmpA.x), (e.z = tmpA.z);
        } else {
          // his velocity, for the fall if he is shot running
          if (e.lx !== undefined && dt > 0) (e.vx = (e.x - e.lx) / dt), (e.vz = (e.z - e.lz) / dt);
          e.lx = e.x;
          e.lz = e.z;
          r.position.set(e.x, 0, e.z);
          r.rotation.y = e.yaw;
        }
        sph.center.set(e.x, 1, e.z);
        sph.radius = 1.4;
        const dist = Math.hypot(e.x - player.position.x, e.z - player.position.z);
        const near = dist < 12;
        const visible = near || frustum.intersectsSphere(sph);
        r.visible = visible;
        if (!visible) continue;
        // how big he is on the screen: his distance over the sight's magnification.
        // Small, the light model; very small, his pose every other frame
        const seen = dist / (1 + Math.max(0, (vm.magnification || 1) - 1) * vm.aimAmount);
        e.sol.detail(e.sol.far ? seen > 20 : seen > 24);
        e.animDt = (e.animDt || 0) + dt;
        if (seen > 48 && !e.dying && (e.animTick = !e.animTick)) continue;
        e.sol.update(e.animDt, { speed: e.dying ? 0 : e.speed, aim: e.dying ? 0 : e.aim, pitch: e.pitch || 0 });
        e.animDt = 0;
      }
      // ---- effects
      // smoke curls from the suppressor after a string of shots
      heat = Math.max(0, heat - dt * 0.35);
      if (S.time - lastRoundAt < 0.02) heat = Math.min(1.5, heat + 0.12);
      smokeT -= dt;
      if (heat > 0.15 && smokeT <= 0 && S.time - lastRoundAt < 4) {
        smokeT = 0.09;
        if (hero && player.thirdPerson) hero.muzzle.getWorldPosition(muzzleW);
        else fx.heldToWorld(vm.muzzle, vm.cam, muzzleW);
        camDir.set(0, 0, -1).applyQuaternion(cam.quaternion);
        fx.muzzleSmoke(muzzleW, camDir, Math.min(1, heat - 0.15));
      }
      if (lightT > 0) {
        lightT -= dt;
        muzzleLight.intensity *= Math.exp(-dt / 0.015);
        if (lightT <= 0) muzzleLight.intensity = 0;
      }
      // ---- the screen
      hud.setHealth(S.hp);
      hud.setAmmo(S.mag, S.reserve, S.reloadT >= 0);
      hud.setWave(Math.max(S.wave, 1), hostiles());
      // (behind the body the crosshair stays up aiming, closed in: it is the only sight there)
      const tpAim = hero && player.thirdPerson;
      hud.setReticle(S.dead ? 1 : tpAim ? 0 : vm.aimAmount, 8 + (S.spread * 30 + (player.speed / 2.3) * 12) * (1 - vm.aimAmount * (tpAim ? 0.75 : 1)), tpAim && vm.aimAmount > 0.5);
      hud.update(dt, S.hp / TUNE.playerHP);
    },
  };
  // (deathShown lives in the closure above)
}
let deathShown = false;
const shownNades = [-1, -1];
