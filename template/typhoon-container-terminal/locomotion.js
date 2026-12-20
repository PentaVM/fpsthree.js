// The player character's legs, from motion capture: assets/locomotion.json
// holds cycles baked off two libraries (CREDITS.md) into leg lengths, so any
// skeleton can play them through its own leg IK (character.js):
//   idle, walk, jog          Quaternius, Universal Animation Library (CC0)
//   cidle, cwalk, cback      the same, crouched (cback: cwalk played backwards)
//   back                     CMU Graphics Lab Motion Capture Database, 69_34
//   jogback                  the jog played backwards
// Each cycle starts as the left foot lands and holds, per phase sample: the
// hip joints' centre (sway; height over the ankles' ground), the pelvis,
// chest and head turns over their rest, and per leg the ankle's place, the
// foot's turn, the toe's bend and the knee's direction.
// Playing it (as the blend spaces of the engines do):
//   speed      the clips of one way are weighted by speed between their own
//              speeds, one phase drives them all; off the ends a clip is
//              played faster or slower and its stride stretched to match
//   way        ahead or behind: the walk/jog set or the backwards set, with a
//              hysteresis band at the sides and a short cross-fade between
//   warp       a way between: the hips turn part of the angle, the strides
//              the rest (orientation warping), the spine turns back to the aim
//   crouch     the crouched sets blended in by how far down the body is
//   idle       its own clip on its own clock, faded in as the body stops
import * as THREE from "three";

let DATA = null;
export async function loadLocomotion(url = "./assets/locomotion.json") {
  try {
    const res = await fetch(url);
    if (!res.ok) throw new Error(res.status);
    const j = await res.json();
    const clips = {};
    for (const [k, c] of Object.entries(j.clips)) {
      const o = { name: k, speed: c.speed, dur: c.dur, n: j.n };
      for (const f of ["hip", "hq", "cq", "dq", "aL", "fL", "bL", "pL", "aR", "fR", "bR", "pR"]) o[f] = Float32Array.from(c[f]);
      // each ankle's middle place over the cycle: a stride is stretched about it
      for (const s of ["L", "R"]) {
        const a = o["a" + s];
        let x = 0, z = 0;
        for (let i = 0; i < j.n; i++) (x += a[i * 3]), (z += a[i * 3 + 2]);
        o["h" + s] = [x / j.n, z / j.n];
      }
      clips[k] = o;
    }
    DATA = clips;
    return true;
  } catch (e) {
    console.warn("locomotion", e);
    return false;
  }
}
export const locomotionLoaded = () => !!DATA;

const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
const smooth = (a, b, x) => {
  const t = clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
};
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

/** A pose in leg lengths, in the model's frame (y up, +z ahead, +x the left). */
export function newPose() {
  const q = () => new THREE.Quaternion(0, 0, 0, 0);
  return {
    hip: new THREE.Vector3(), hq: q(), cq: q(), dq: q(),
    L: { a: new THREE.Vector3(), f: q(), b: 0, p: new THREE.Vector3() },
    R: { a: new THREE.Vector3(), f: q(), b: 0, p: new THREE.Vector3() },
    w: 0,
  };
}
const _q = new THREE.Quaternion();
function addQ(acc, arr, i0, i1, u, w) {
  // (a sum of weighted quaternions on one hemisphere, normalised at the end)
  const a = i0 * 4, b = i1 * 4;
  let x = arr[a] + (arr[b] - arr[a]) * u, y = arr[a + 1] + (arr[b + 1] - arr[a + 1]) * u;
  let z = arr[a + 2] + (arr[b + 2] - arr[a + 2]) * u, ww = arr[a + 3] + (arr[b + 3] - arr[a + 3]) * u;
  if (arr[a] * arr[b] + arr[a + 1] * arr[b + 1] + arr[a + 2] * arr[b + 2] + arr[a + 3] * arr[b + 3] < 0) {
    // (the two samples on opposite hemispheres: take the second's twin)
    x = arr[a] - (arr[b] + arr[a]) * u;
    y = arr[a + 1] - (arr[b + 1] + arr[a + 1]) * u;
    z = arr[a + 2] - (arr[b + 2] + arr[a + 2]) * u;
    ww = arr[a + 3] - (arr[b + 3] + arr[a + 3]) * u;
  }
  const s = acc.x * x + acc.y * y + acc.z * z + acc.w * ww < 0 ? -w : w;
  acc.x += x * s;
  acc.y += y * s;
  acc.z += z * s;
  acc.w += ww * s;
}
function addV(acc, arr, i0, i1, u, w) {
  const a = i0 * 3, b = i1 * 3;
  acc.x += (arr[a] + (arr[b] - arr[a]) * u) * w;
  acc.y += (arr[a + 1] + (arr[b + 1] - arr[a + 1]) * u) * w;
  acc.z += (arr[a + 2] + (arr[b + 2] - arr[a + 2]) * u) * w;
}
/** Adds a clip at a phase (0..1), weighted, its strides stretched by k, into a pose. */
function addClip(P, c, phase, w, k = 1) {
  if (w <= 1e-4) return;
  const x = (((phase % 1) + 1) % 1) * c.n;
  const i0 = Math.floor(x) % c.n, i1 = (i0 + 1) % c.n, u = x - Math.floor(x);
  addV(P.hip, c.hip, i0, i1, u, w);
  // a stride cut short stands taller: less of the knees' bend it was made with
  P.hip.y += clamp(1 - k, 0, 0.6) * 0.1 * w;
  addQ(P.hq, c.hq, i0, i1, u, w);
  addQ(P.cq, c.cq, i0, i1, u, w);
  addQ(P.dq, c.dq, i0, i1, u, w);
  for (const s of ["L", "R"]) {
    const L = P[s], a = c["a" + s], h = c["h" + s];
    const ax = a[i0 * 3] + (a[i1 * 3] - a[i0 * 3]) * u, ay = a[i0 * 3 + 1] + (a[i1 * 3 + 1] - a[i0 * 3 + 1]) * u, az = a[i0 * 3 + 2] + (a[i1 * 3 + 2] - a[i0 * 3 + 2]) * u;
    L.a.x += (h[0] + (ax - h[0]) * Math.min(k, 1.15)) * w;
    L.a.y += ay * w;
    L.a.z += (h[1] + (az - h[1]) * k) * w;
    addQ(L.f, c["f" + s], i0, i1, u, w);
    const b = c["b" + s];
    L.b += (b[i0] + (b[i1] - b[i0]) * u) * w;
    addV(L.p, c["p" + s], i0, i1, u, w);
  }
  P.w += w;
}
function clearPose(P) {
  P.hip.set(0, 0, 0);
  P.hq.set(0, 0, 0, 0);
  P.cq.set(0, 0, 0, 0);
  P.dq.set(0, 0, 0, 0);
  for (const s of ["L", "R"]) {
    P[s].a.set(0, 0, 0);
    P[s].f.set(0, 0, 0, 0);
    P[s].b = 0;
    P[s].p.set(0, 0, 0);
  }
  P.w = 0;
}
function finishPose(P) {
  const w = P.w || 1;
  P.hip.multiplyScalar(1 / w);
  for (const q of [P.hq, P.cq, P.dq, P.L.f, P.R.f]) q.lengthSq() > 1e-9 ? q.normalize() : q.identity();
  for (const s of ["L", "R"]) {
    P[s].a.multiplyScalar(1 / w);
    P[s].b /= w;
    P[s].p.lengthSq() > 1e-9 ? P[s].p.normalize() : P[s].p.set(0, 0, 1);
  }
}

/**
 * The legs' player. legLen: the character's hip-to-ankle length in metres
 * (the clips' speeds are in leg lengths a second).
 */
export function createGait(legLen) {
  const C = DATA;
  const mps = (c) => c.speed * legLen;
  // the sets: anchors of a clip played at a speed (m/s). A clip can stand at
  // two speeds: the walk is stretched to a brisk walk before the jog takes
  // over, and the jog played slower and shorter is the easy jog of a 2.6 m/s
  // advance (past about 2 m/s people run, not walk)
  const A = (c, v) => {
    const r = v / mps(c);
    const cad = Math.pow(r, r < 1 ? 0.18 : 0.45); // the cadence takes part of it, the stride the rest
    return { c, v, rate: cad / c.dur, k: r / cad };
  };
  const SETS = {
    fwd: [A(C.walk, mps(C.walk)), A(C.walk, 2.1), A(C.jog, 3.0), A(C.jog, mps(C.jog))],
    back: [A(C.back, mps(C.back)), A(C.back, 1.7), A(C.jogback, 2.9), A(C.jogback, mps(C.jogback))],
    cfwd: [A(C.cwalk, mps(C.cwalk))],
    cback: [A(C.cback, mps(C.cback))],
  };
  const st = {
    phase: 0, idleT: 0, back: 0, backOn: false, vx: 0, vz: 0, warp: 0, crouch: 0,
  };
  const out = newPose();
  const yq = new THREE.Quaternion(), yq2 = new THREE.Quaternion(), Y = new THREE.Vector3(0, 1, 0);

  /** A set's anchors' weights at a speed, the phase rate (cycles a second) and each one's stride stretch. */
  function weigh(set, speed) {
    const ws = set.map(() => 0), ks = set.map((a) => a.k);
    let rate = 0;
    const n = set.length;
    if (speed <= set[0].v || speed >= set[n - 1].v) {
      const i = speed <= set[0].v ? 0 : n - 1;
      const r = speed / set[i].v;
      const cad = Math.pow(Math.max(r, 0.05), r < 1 ? 0.55 : 0.45);
      ws[i] = 1;
      rate = set[i].rate * cad;
      ks[i] = set[i].k * (r / cad);
    } else {
      for (let i = 0; i < n - 1; i++) {
        const a = set[i].v, b = set[i + 1].v;
        if (speed >= a && speed <= b) {
          const u = (speed - a) / (b - a);
          ws[i] = 1 - u;
          ws[i + 1] = u;
          rate = (1 - u) * set[i].rate + u * set[i + 1].rate;
          break;
        }
      }
    }
    return { ws, rate, ks };
  }

  /**
   * vx, vz: the body's velocity in the model's frame (m/s: +z ahead, +x the
   * left); crouch 0..1. Returns the pose, with yaw: how far the hips are turned
   * from the aim (radians, about +y), for the spine to turn back.
   */
  function update(dt, { vx, vz, crouch = 0 }) {
    // (the velocity eased a little: a key's press is not a step)
    const kv = 1 - Math.exp(-dt / 0.09);
    st.vx += (vx - st.vx) * kv;
    st.vz += (vz - st.vz) * kv;
    st.crouch = crouch;
    const speed = Math.hypot(st.vx, st.vz);
    const ang = Math.atan2(st.vx, st.vz); // 0 ahead, +pi/2 the left
    // ahead or behind, with a band at the sides that keeps what it was
    if (speed > 0.3) {
      if (!st.backOn && Math.abs(ang) > 1.92) st.backOn = true;
      else if (st.backOn && Math.abs(ang) < 1.4) st.backOn = false;
    }
    st.back += ((st.backOn ? 1 : 0) - st.back) * (1 - Math.exp(-dt / 0.11));
    // the warp: what the hips take of the way's angle off their set's own
    const offF = clamp(ang, -1.95, 1.95), offB = clamp(wrap(ang - Math.PI), -1.95, 1.95);
    const off = st.back > 0.5 ? offB : offF;
    const hipPart = 0.62;
    const moveK = smooth(0.05, 0.7, speed);
    const warpTo = off * hipPart * moveK;
    st.warp += (warpTo - st.warp) * (1 - Math.exp(-dt / 0.13));
    // strides along the way: what the hips do not take
    const strideTurn = (off - off * hipPart) * moveK;
    // slower strides on the sides (a step across is shorter)
    const across = Math.abs(Math.sin(off - st.warp));
    const sideK = 1 - 0.22 * across;

    const sets = [
      [SETS.fwd, (1 - st.back) * (1 - crouch)],
      [SETS.back, st.back * (1 - crouch)],
      [SETS.cfwd, (1 - st.back) * crouch],
      [SETS.cback, st.back * crouch],
    ];
    let rate = 0, wsum = 0;
    const plan = [];
    for (const [set, w] of sets) {
      if (w <= 1e-4) continue;
      const r = weigh(set, Math.max(speed, 0.05) / sideK);
      plan.push([set, w, r]);
      rate += r.rate * w;
      wsum += w;
    }
    rate /= wsum || 1;
    st.phase = (st.phase + rate * dt) % 1;
    st.idleT += dt;

    clearPose(out);
    const m = moveK;
    for (const [set, w, r] of plan) set.forEach((an, i) => addClip(out, an.c, st.phase, w * r.ws[i] * m, r.ks[i] * sideK));
    // standing still: the idle (its own clock)
    if (m < 0.999) {
      addClip(out, C.idle, st.idleT / C.idle.dur, (1 - m) * (1 - crouch));
      addClip(out, C.cidle, st.idleT / C.cidle.dur, (1 - m) * crouch);
    }
    finishPose(out);
    // the strides turned to the way they go (about each foot's middle place)
    if (Math.abs(strideTurn) > 1e-3) {
      const c = Math.cos(strideTurn), s = Math.sin(strideTurn);
      for (const sd of ["L", "R"]) {
        const a = out[sd].a;
        const hx = sd === "L" ? 0.11 : -0.11; // (the lanes the feet keep)
        const x = a.x - hx, z = a.z;
        a.x = hx + x * c + z * s;
        a.z = -x * s + z * c;
        // the toes and knees go some way with them
        yq2.setFromAxisAngle(Y, strideTurn * 0.45);
        out[sd].f.premultiply(yq2);
        out[sd].p.applyQuaternion(yq2);
      }
    }
    // the whole of the legs and the hips turned by the warp
    if (Math.abs(st.warp) > 1e-4) {
      yq.setFromAxisAngle(Y, st.warp);
      out.hip.applyQuaternion(yq);
      out.hq.premultiply(yq);
      for (const sd of ["L", "R"]) {
        out[sd].a.applyQuaternion(yq);
        out[sd].f.premultiply(yq);
        out[sd].p.applyQuaternion(yq);
      }
    }
    out.yaw = st.warp;
    out.speed = speed;
    out.phase = st.phase;
    out.move = m;
    return out;
  }
  return { update, state: st };
}
