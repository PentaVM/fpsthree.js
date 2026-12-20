// Hands that hold, not hands that pass through.
//
// The gloves' own vertices are their hitbox: each finger joint carries the
// vertices of the glove that ride on its bone, the palm those on the hand bone.
// The rifle (and its magazine) is its own mesh, every triangle of it near a
// hand. A grip is solved once, when the rifle is built:
//   - the palm slides along its normal until the glove lies on the metal: no gap,
//     no overlap;
//   - each finger starts open and closes, knuckle first; a joint stops the
//     moment the glove from it to the fingertip touches, and the joints past it
//     go on closing, so the finger wraps round what it holds;
//   - a finger told how to lie (the trigger finger along the frame) closes to
//     that, or until it touches, whichever comes first.
// What comes out is a hand frame and joint angles: the pose the arms' IK
// already takes (armsrig.js), so nothing at runtime costs more.
import * as THREE from "three";

const V = (x, y, z) => new THREE.Vector3(x, y, z);

/** Every n-th of a list, at most `max` of them. */
const thin = (list, max) => {
  if (list.length <= max) return list;
  const out = [], step = list.length / max;
  for (let i = 0; i < max; i++) out.push(list[Math.floor(i * step)]);
  return out;
};

/**
 * The hand's shape, in the hand frame's own space (x thumb side, y along the
 * fingers, z out of the palm; metres, as the arms are drawn), at the hand bone.
 * arm: armFromBones' arm; inner: the model; scale: how much larger the model is drawn than its own units.
 */
export function measureHand(inner, arm, gloves, scale) {
  inner.updateMatrixWorld(true);
  const innerInv = inner.matrixWorld.clone().invert();
  const fi = arm.frame0.clone().invert();
  const H0 = arm.rest.get(arm.H).p;
  const loc = (v) => v.clone().sub(H0).applyQuaternion(fi).multiplyScalar(scale);
  const chains = [...arm.fingers, arm.thumb].map((bones) => ({ bones, b: bones.map((bn) => loc(arm.rest.get(bn).p)), pts: [[], [], []] }));
  const which = new Map();
  chains.forEach((c, ci) => c.bones.forEach((bn, k) => which.set(bn, [ci, k])));
  let palm = [];
  const v = V(0, 0, 0);
  for (const mesh of gloves) {
    const si = mesh.geometry.attributes.skinIndex, sw = mesh.geometry.attributes.skinWeight;
    const bones = mesh.skeleton.bones;
    mesh.updateMatrixWorld(true);
    for (let i = 0; i < si.count; i++) {
      let best = 0, bw = -1;
      for (let c = 0; c < 4; c++) if (sw.getComponent(i, c) > bw) (bw = sw.getComponent(i, c)), (best = si.getComponent(i, c));
      const bone = bones[best];
      const hit = which.get(bone);
      if (!hit && !(arm.palmBones ? arm.palmBones.has(bone) : bone === arm.H)) continue;
      mesh.getVertexPosition(i, v);
      const p = loc(v.applyMatrix4(mesh.matrixWorld).applyMatrix4(innerInv));
      if (hit) chains[hit[0]].pts[hit[1]].push(p);
      else palm.push(p);
    }
  }
  // the last joint has no bone past it: its glove runs to the fingertip
  for (const c of chains) {
    const d2 = c.b[2].clone().sub(c.b[1]).normalize();
    const ext = Math.max(...c.pts[2].map((p) => p.clone().sub(c.b[2]).dot(d2)), c.b[2].distanceTo(c.b[1]) * 0.6);
    c.b.push(c.b[2].clone().addScaledVector(d2, ext));
  }
  // each joint's glove, kept as offsets from the joint
  for (const c of chains) c.pts = c.pts.map((l, k) => thin(l, 30).map((p) => p.sub(c.b[k])));
  // the hand's own glove: the palm and the heel, the sides (the back never meets the rifle)
  palm = thin(palm.filter((p) => p.z > -0.004), 80);
  // (a thumb that closes about its own axis, across the palm: armFromBones' thumbAx, here in the hand's frame)
  return { chains, palm, thumbAx: arm.thumbAx ? arm.thumbAx.clone().applyQuaternion(fi).normalize() : null };
}

/**
 * The triangles of some meshes, put in the space `toSpace` maps their world into,
 * kept only where they come near `near` (points in that space, within `reach`).
 * dist(p): how far the nearest of them is (Infinity past `pad`).
 */
export function makeCollider(meshes, toSpace, near, reach = 0.2, { cell = 0.01, pad = 0.006 } = {}) {
  const tris = [];
  const a = V(0, 0, 0), b = V(0, 0, 0), c = V(0, 0, 0), m = new THREE.Matrix4();
  const box = new THREE.Box3();
  for (const p of near) box.expandByPoint(p);
  box.expandByScalar(reach);
  const tri = new THREE.Triangle();
  for (const mesh of meshes) {
    const g = mesh.geometry, pos = g.attributes.position, idx = g.index;
    if (!pos) continue;
    m.multiplyMatrices(toSpace, mesh.matrixWorld);
    const n = idx ? idx.count : pos.count;
    for (let t = 0; t < n; t += 3) {
      const i0 = idx ? idx.getX(t) : t, i1 = idx ? idx.getX(t + 1) : t + 1, i2 = idx ? idx.getX(t + 2) : t + 2;
      a.fromBufferAttribute(pos, i0).applyMatrix4(m);
      b.fromBufferAttribute(pos, i1).applyMatrix4(m);
      c.fromBufferAttribute(pos, i2).applyMatrix4(m);
      if (!box.intersectsTriangle(tri.set(a, b, c))) continue;
      tris.push(new THREE.Triangle(a.clone(), b.clone(), c.clone()));
    }
  }
  // a grid of cells, each with the triangles that come within `pad` of it
  const grid = new Map();
  const key = (i, j, k) => (i * 73856093) ^ (j * 19349663) ^ (k * 83492791);
  const tb = new THREE.Box3();
  tris.forEach((t, ti) => {
    tb.makeEmpty().expandByPoint(t.a).expandByPoint(t.b).expandByPoint(t.c).expandByScalar(pad);
    const i0 = Math.floor(tb.min.x / cell), i1 = Math.floor(tb.max.x / cell);
    const j0 = Math.floor(tb.min.y / cell), j1 = Math.floor(tb.max.y / cell);
    const k0 = Math.floor(tb.min.z / cell), k1 = Math.floor(tb.max.z / cell);
    for (let i = i0; i <= i1; i++)
      for (let j = j0; j <= j1; j++)
        for (let k = k0; k <= k1; k++) {
          const kk = key(i, j, k);
          let l = grid.get(kk);
          if (!l) grid.set(kk, (l = []));
          l.push(ti);
        }
  });
  const cp = V(0, 0, 0);
  return {
    count: tris.length,
    dist(p) {
      const l = grid.get(key(Math.floor(p.x / cell), Math.floor(p.y / cell), Math.floor(p.z / cell)));
      if (!l) return Infinity;
      let best = Infinity;
      for (const ti of l) {
        tris[ti].closestPointToPoint(p, cp);
        const d = cp.distanceToSquared(p);
        if (d < best) best = d;
      }
      return Math.sqrt(best);
    },
  };
}

const AX = V(1, 0, 0);

/**
 * Solves a grip.
 * shape: measureHand's; frame: the hand frame wanted (Matrix4, in the collider's space);
 * col: makeCollider's; opts.fingers: per finger (index, middle, ring, little, thumb)
 *   "close" (wrap until it touches) or angles to close to (stopping early at a touch);
 * opts.seat: slide the palm onto the surface (default true).
 * Returns { frame, fingers: [[a,a,a] x4], thumb: [a,a,a], gap, touch } (gap: how far the
 * palm moved along its normal; touch: which fingers ended on the metal).
 */
export function solveGrasp(shape, frame, col, opts = {}) {
  const skin = opts.skin ?? 0.0012; // how close the glove comes: touching, not into
  const mode = opts.fingers || ["close", "close", "close", "close", "close"];
  const F = frame.clone();
  const zAx = V(0, 0, 1).transformDirection(frame);
  const w = V(0, 0, 0), q = new THREE.Quaternion(), o = V(0, 0, 0);
  const at = (p) => w.copy(p).applyMatrix4(F);
  // ---- the palm onto the surface
  let gap = 0, seated = false, inside = false;
  if (opts.seat !== false) {
    const range = opts.seatRange ?? 0.04, step = 0.0006;
    const place = (s) => F.copy(frame).premultiply(new THREE.Matrix4().makeTranslation(zAx.x * s, zAx.y * s, zAx.z * s));
    const blocked = (s) => {
      place(s);
      for (const p of opts.palm || shape.palm) if (col.dist(at(p)) < skin) return true;
      return false;
    };
    let s = -range;
    if (!blocked(s)) {
      while (s + step <= range && !blocked(s + step)) s += step;
      seated = s < range - step * 1.5;
      gap = seated ? s : 0; // nothing under the palm: it stays where it was asked to be
    } else inside = true;
    place(gap);
  }
  // ---- the fingers: from open, closing
  const OPEN = opts.open || shape.open || [-0.55, -0.25, -0.15], OPEN_T = opts.openThumb || shape.openThumb || [-0.35, -0.15, -0.1];
  const MAX = [1.55, 1.75, 1.3], MAX_T = [0.9, 1.0, 0.9];
  const WT = [1, 1.2, 0.9];
  // the glove from joint `from` to the tip touches anything?
  const ZX = V(0, 0, 1), side = new THREE.Quaternion();
  const touches = (c, ang, from, splay = 0, test = col) => {
    const P = c.b[0].clone();
    const ax = c === shape.chains[4] && shape.thumbAx ? shape.thumbAx : AX;
    let cum = 0;
    side.setFromAxisAngle(ZX, splay);
    for (let k = 0; k < 3; k++) {
      cum += ang[k];
      q.setFromAxisAngle(ax, cum).premultiply(side);
      if (k >= from) for (const d of c.pts[k]) if (test.dist(at(o.copy(d).applyQuaternion(q).add(P))) < skin) return true;
      P.add(o.copy(c.b[k + 1]).sub(c.b[k]).applyQuaternion(q));
    }
    return false;
  };
  const touch = [];
  const splay = (opts.splay || [0, 0, 0, 0, 0]).slice();
  const close = (c, ci, sp) => {
    const thumb = ci === 4;
    const goal = Array.isArray(mode[ci]) ? mode[ci] : thumb ? MAX_T : MAX;
    const ang = (thumb ? OPEN_T : OPEN).slice();
    // (a finger the open hand already pushes into the metal stays open)
    if (touches(c, ang, 0, sp)) return { ang, hit: "open" };
    let hit = false;
    const live = [true, true, true];
    for (let it = 0; it < 500 && live.some(Boolean); it++)
      for (let j = 0; j < 3; j++) {
        if (!live[j]) continue;
        const was = ang[j];
        ang[j] = Math.min(goal[j], ang[j] + 0.007 * WT[j]);
        if (ang[j] === was) live[j] = false;
        else if (touches(c, ang, j, sp)) (ang[j] = was), (live[j] = false), (hit = true);
      }
    return { ang, hit };
  };
  const result = shape.chains.map((c, ci) => {
    // a finger that must find one part (the trigger finger, the trigger): turned aside
    // at the knuckle, as little as will do, until it closes onto that part
    const want = opts.reach?.[ci];
    if (want) {
      let best = null;
      for (let i = 0; i <= 24; i++) {
        const sp = (i % 2 ? 1 : -1) * Math.ceil(i / 2) * 0.03;
        const r = close(c, ci, sp);
        if (r.hit === true) {
          // (touching the wanted part: the glove a hair further would meet it)
          const near = touches(c, r.ang.map((a, k) => a + (k === 2 ? 0.03 : 0.015)), 0, sp, want);
          if (near) {
            best = { ...r, sp };
            break;
          }
        }
      }
      if (best) return (splay[ci] = best.sp), touch.push(true), best.ang;
    }
    const r = close(c, ci, splay[ci]);
    touch.push(r.hit);
    return r.ang;
  });
  return { frame: F, fingers: result.slice(0, 4), thumb: result[4], splay, gap, touch, seated, inside };
}

/**
 * One finger to a point: the joint angles (and the turn aside at the knuckle)
 * that put its pad (the middle of its last joint) on `target` (the collider's
 * space), its first two joints clear of the metal. The trigger finger onto the
 * trigger. frame: the hand frame (a solved grip's).
 */
export function reachPoint(shape, frame, ci, target, col, { skin = 0.0012, splay = [-0.45, 0.45] } = {}) {
  const c = shape.chains[ci];
  const ax = ci === 4 && shape.thumbAx ? shape.thumbAx : AX;
  const ZX = V(0, 0, 1), side = new THREE.Quaternion(), q = new THREE.Quaternion();
  const P = V(0, 0, 0), o = V(0, 0, 0), w = V(0, 0, 0), pad = V(0, 0, 0);
  const cost = (a0, a1, sp) => {
    const ang = [a0, a1, a1 * 0.65];
    P.copy(c.b[0]);
    side.setFromAxisAngle(ZX, sp);
    let cum = 0, hits = 0;
    for (let k = 0; k < 3; k++) {
      cum += ang[k];
      q.setFromAxisAngle(ax, cum).premultiply(side);
      if (k < 2) for (const d of c.pts[k]) if (col.dist(w.copy(o.copy(d).applyQuaternion(q).add(P)).applyMatrix4(frame)) < skin) hits++;
      if (k === 2) pad.copy(o.copy(c.b[3]).sub(c.b[2]).multiplyScalar(0.55).applyQuaternion(q)).add(P).applyMatrix4(frame);
      P.add(o.copy(c.b[k + 1]).sub(c.b[k]).applyQuaternion(q));
    }
    return pad.distanceTo(target) + hits * 0.004;
  };
  let best = { e: Infinity };
  for (let a0 = -0.3; a0 <= 1.4; a0 += 0.1)
    for (let a1 = 0; a1 <= 2.0; a1 += 0.1)
      for (let sp = splay[0]; sp <= splay[1] + 1e-6; sp += 0.075) {
        const e = cost(a0, a1, sp);
        if (e < best.e) best = { e, a0, a1, sp };
      }
  // finer, round the best
  for (let step = 0.04; step > 0.004; step *= 0.5)
    for (const [d0, d1, ds] of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
      const t = { a0: best.a0 + d0 * step, a1: Math.max(0, best.a1 + d1 * step), sp: Math.min(splay[1], Math.max(splay[0], best.sp + ds * step)) };
      const e = cost(t.a0, t.a1, t.sp);
      if (e < best.e) best = { e, ...t };
    }
  return { ang: [best.a0, best.a1, best.a1 * 0.65], splay: best.sp, miss: best.e };
}

/**
 * A hand as solveGrasp left it, as points in the collider's space: every
 * finger's glove, posed, and the palm's. (The other hand holds onto these.)
 */
export function posedPoints(shape, g) {
  const out = [], q = new THREE.Quaternion(), side = new THREE.Quaternion(), o = V(0, 0, 0), ZX = V(0, 0, 1);
  shape.chains.forEach((c, ci) => {
    const ang = ci < 4 ? g.fingers[ci] : g.thumb;
    const ax = ci === 4 && shape.thumbAx ? shape.thumbAx : AX;
    const P = c.b[0].clone();
    side.setFromAxisAngle(ZX, g.splay?.[ci] || 0);
    let cum = 0;
    for (let k = 0; k < 3; k++) {
      cum += ang[k];
      q.setFromAxisAngle(ax, cum).premultiply(side);
      for (const d of c.pts[k]) out.push(o.copy(d).applyQuaternion(q).add(P).applyMatrix4(g.frame).clone());
      P.add(o.copy(c.b[k + 1]).sub(c.b[k]).applyQuaternion(q));
    }
  });
  for (const p of shape.palm) out.push(p.clone().applyMatrix4(g.frame));
  return out;
}

/** A collider of points (a posed hand's): dist is to the nearest, less `radius`. */
export function makePointCollider(points, radius = 0.004, cell = 0.01) {
  const grid = new Map();
  const key = (i, j, k) => (i * 73856093) ^ (j * 19349663) ^ (k * 83492791);
  for (const p of points) {
    const i = Math.floor(p.x / cell), j = Math.floor(p.y / cell), k = Math.floor(p.z / cell);
    for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) for (let c = -1; c <= 1; c++) {
      const kk = key(i + a, j + b, k + c);
      let l = grid.get(kk);
      if (!l) grid.set(kk, (l = []));
      l.push(p);
    }
  }
  return {
    count: points.length,
    dist(p) {
      const l = grid.get(key(Math.floor(p.x / cell), Math.floor(p.y / cell), Math.floor(p.z / cell)));
      if (!l) return Infinity;
      let best = Infinity;
      for (const q of l) best = Math.min(best, q.distanceToSquared(p));
      return Math.sqrt(best) - radius;
    },
  };
}
/** Two colliders as one. */
export const bothColliders = (a, b) => ({ count: a.count + b.count, dist: (p) => Math.min(a.dist(p), b.dist(p)) });

/** How good a grip is: fingers on the metal and wrapped, the palm on it, nothing through it. */
export function gripScore(g, weights = [1, 1, 1, 1, 0.8]) {
  let s = g.seated ? 2 : g.inside ? -6 : -2;
  g.touch.forEach((t, i) => {
    const w = weights[i];
    if (!w) return;
    const ang = i < 4 ? g.fingers[i] : g.thumb;
    const curl = ang[0] + ang[1] + ang[2];
    if (t === "open") s -= 3 * w;
    else if (t) s += w * (1 + 0.35 * Math.min(Math.max(curl, 0), 2.6) / 2.6);
    else s -= 0.8 * w;
  });
  return s;
}

/**
 * Looks round a hand frame for a better grip: small moves and turns, kept when
 * they score higher (gripScore). For tuning (the lookdev page bakes the answer);
 * returns the best frame as asked (before the palm is seated) and its grip.
 */
export function planGrasp(shape, frame, col, opts = {}, { iters = 160, move = 0.012, turn = 0.18, seed = 7, weights, keep } = {}) {
  let r = seed;
  const rnd = () => ((r = (r * 16807) % 2147483647) / 2147483647) * 2 - 1;
  let best = frame.clone(), g = solveGrasp(shape, best, col, opts), score = gripScore(g, weights);
  const p = V(0, 0, 0), q = new THREE.Quaternion(), sc = V(1, 1, 1), ax = V(0, 0, 0), dq = new THREE.Quaternion();
  for (let i = 0; i < iters; i++) {
    const k = 1 - (i / iters) * 0.75;
    best.decompose(p, q, sc);
    p.add(V(rnd(), rnd(), rnd()).multiplyScalar(move * k));
    ax.set(rnd(), rnd(), rnd()).normalize();
    dq.setFromAxisAngle(ax, turn * k * Math.abs(rnd()));
    q.premultiply(dq);
    const cand = new THREE.Matrix4().compose(p, q, sc.set(1, 1, 1));
    if (keep && !keep(cand)) continue;
    const gc = solveGrasp(shape, cand, col, opts), sc2 = gripScore(gc, weights);
    if (sc2 > score) (best = cand), (g = gc), (score = sc2);
  }
  return { frame: best, grip: g, score };
}
