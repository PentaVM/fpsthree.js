// Grenades: the frag and the smoke (M5). Models: "Grenade" by DJMaesen and
// "M18 Smoke Grenade" by Vanillatography (CREDITS.md), in assets/frag.glb and
// assets/smoke.glb.
//   thrown   along the view, with the body's own way added; they fly, bounce
//            off the containers' steel and the apron, roll and come to rest
//   the frag goes off on its fuse: a flash and a fireball, fragments, grit,
//            dust, a scorch; it hurts whoever it can see (game.js), pushes the
//            loose things over, shakes the view
//   the smoke pops, hisses and pours out a cloud that grows to about nine
//            metres across and hangs for half a minute, drifting with the
//            gale: the soldiers cannot see through it (smokeBlocks)
import * as THREE from "three";
import { gltfLoader } from "./rifle.js";
import { QUAY_Z } from "./structures.js";

const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const rnd = (a, b) => a + Math.random() * (b - a);
const clamp = (x, a, b) => Math.max(a, Math.min(b, x));

export const GRENADE = {
  frag: { url: "./assets/frag.glb", height: 0.1, fuse: 2.9, r: 0.035 },
  smoke: { url: "./assets/smoke.glb", height: 0.145, fuse: 1.4, r: 0.03, burn: 9, linger: 14, radius: 4.6 },
};
const PROTO = {};
export async function loadGrenadeModels() {
  await Promise.all(
    Object.entries(GRENADE).map(async ([kind, k]) => {
      try {
        const gltf = await gltfLoader.loadAsync(k.url);
        const inner = gltf.scene;
        inner.updateMatrixWorld(true);
        const box = new THREE.Box3().setFromObject(inner);
        const size = box.getSize(V()), c = box.getCenter(V());
        // stood up, its middle at the origin, its height a real grenade's
        const s = k.height / Math.max(size.y, 1e-6);
        const g = new THREE.Group();
        inner.position.sub(c);
        const holder = new THREE.Group();
        holder.scale.setScalar(s);
        holder.add(inner);
        g.add(holder);
        PROTO[kind] = g;
      } catch (e) {
        console.warn("grenade model", kind, e);
      }
    }),
  );
}
/** A grenade to hold or throw: its model (or a plain stand-in). */
export function makeGrenade(kind, mats) {
  let g;
  if (PROTO[kind]) g = PROTO[kind].clone(true);
  else {
    g = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, GRENADE[kind].height, 12), new THREE.MeshStandardMaterial({ color: kind === "frag" ? 0x3d4a2c : 0x5a5f55, roughness: 0.7 }));
  }
  g.traverse((o) => {
    if (!o.isMesh) return;
    o.material = mats.adopt(o.material);
    o.castShadow = true;
  });
  return g;
}

/**
 * scene, mats, fx (effects.js), sound (gunsound.js), rayWall/wallN (game.js's
 * yard queries), hear(x, z) -> { dist, pan } from the player.
 */
export function createGrenades({ scene, mats, fx, sound, rayWall, wallN, hear }) {
  const flying = [];
  const pool = { frag: [], smoke: [] };
  for (const kind of ["frag", "smoke"])
    for (let i = 0; i < 4; i++) {
      const m = makeGrenade(kind, mats);
      m.visible = false;
      scene.add(m);
      pool[kind].push(m);
    }
  const light = new THREE.PointLight(0xffa65a, 0, 40, 2);
  light.castShadow = false;
  light.layers.enable(1);
  scene.add(light);
  let lightT = 0;
  const clouds = []; // the smoke's sight-blocking discs: { x, z, r, age, life, burnT }
  const step = V(), qa = new THREE.Quaternion(), ax = V();

  function explode(g, onBlast) {
    const p = g.p;
    g.mesh.visible = false;
    fx.explosion(p);
    light.position.copy(p).setY(p.y + 0.6);
    light.intensity = 6000;
    lightT = 0.25;
    const { dist, pan } = hear(p.x, p.z);
    sound.explosion(dist, pan);
    onBlast?.(p.clone());
  }
  function pop(g) {
    g.burnT = 0;
    const { dist, pan } = hear(g.p.x, g.p.z);
    sound.smokeHiss(dist, pan, GRENADE.smoke.burn);
    clouds.push({ x: g.p.x, z: g.p.z, r: 0, age: 0, life: GRENADE.smoke.burn + GRENADE.smoke.linger, src: g });
  }

  return {
    /** A grenade leaves the hand: kind, where, its velocity (world). */
    throw(kind, p, v) {
      const mesh = pool[kind].find((m) => !m.visible) ?? pool[kind][0];
      const old = flying.findIndex((g) => g.mesh === mesh);
      if (old >= 0) flying.splice(old, 1);
      mesh.visible = true;
      mesh.position.copy(p);
      flying.push({ kind, mesh, p: p.clone(), v: v.clone(), w: V(rnd(-14, 14), rnd(-6, 6), rnd(-14, 14)), t: 0, rest: false, burnT: -1, emitT: 0, done: false, bounces: 0 });
    },
    /** Is the line from a to b (on the ground) through a smoke cloud? */
    smokeBlocks(ax0, az0, bx, bz) {
      for (const c of clouds) {
        if (c.r < 0.8) continue;
        const dx = bx - ax0, dz = bz - az0, dd = dx * dx + dz * dz;
        const t = dd > 1e-9 ? clamp(((c.x - ax0) * dx + (c.z - az0) * dz) / dd, 0, 1) : 0;
        const px = ax0 + dx * t - c.x, pz = az0 + dz * t - c.z;
        if (px * px + pz * pz < c.r * c.r * 0.7) return true;
      }
      return false;
    },
    /** How deep in smoke a point is, 0..1 (the minimap's fog, the AI's doubt). */
    smokeAt(x, z) {
      let k = 0;
      for (const c of clouds) {
        if (c.r < 0.5) continue;
        const d = Math.hypot(x - c.x, z - c.z);
        k = Math.max(k, clamp(1 - d / c.r, 0, 1));
      }
      return k;
    },
    get clouds() {
      return clouds;
    },
    /** onBlast(p): a frag went off at p (damage is the game's). */
    update(dt, onBlast) {
      if (dt <= 0) return;
      if (lightT > 0) {
        lightT -= dt;
        light.intensity *= Math.exp(-dt / 0.06);
        if (lightT <= 0) light.intensity = 0;
      }
      for (let i = flying.length - 1; i >= 0; i--) {
        const g = flying[i];
        g.t += dt;
        // ---- the flight, in small steps
        if (!g.rest) {
          const n = Math.ceil(dt / (1 / 120));
          const h = dt / n;
          const r = GRENADE[g.kind].r;
          for (let k = 0; k < n; k++) {
            g.v.y -= 9.8 * h;
            step.copy(g.v).multiplyScalar(h);
            // the containers' sides (they stand up to about nine metres)
            if (g.p.y < 8.5 && (step.x || step.z)) {
              const t = rayWall(g.p.x, g.p.z, step.x, step.z, 1);
              if (t < 1) {
                const nx = wallN.x, nz = wallN.z;
                const vn = g.v.x * nx + g.v.z * nz;
                g.p.x += step.x * t + nx * 0.02;
                g.p.z += step.z * t + nz * 0.02;
                g.p.y += step.y;
                if (vn < 0) {
                  g.v.x -= 1.4 * vn * nx;
                  g.v.z -= 1.4 * vn * nz;
                  g.v.multiplyScalar(0.7);
                  g.w.set(rnd(-12, 12), rnd(-6, 6), rnd(-12, 12));
                  const { dist, pan } = hear(g.p.x, g.p.z);
                  sound.bounce(Math.min(1, -vn / 8), dist, pan, true);
                }
                continue;
              }
            }
            g.p.add(step);
            const gy = (g.p.z < QUAY_Z ? -3 : 0) + r;
            if (g.p.y < gy) {
              g.p.y = gy;
              if (g.v.y < -1.4) {
                const { dist, pan } = hear(g.p.x, g.p.z);
                sound.bounce(Math.min(1, -g.v.y / 9), dist, pan, false);
                g.v.y *= -0.32;
                g.v.x *= 0.62;
                g.v.z *= 0.62;
                g.w.multiplyScalar(0.6);
                g.bounces++;
              } else {
                // rolling on the wet concrete, slowing
                g.v.y = 0;
                const f = Math.exp(-h * 3.5);
                g.v.x *= f;
                g.v.z *= f;
                if (g.v.x * g.v.x + g.v.z * g.v.z < 0.01) (g.rest = true), g.v.set(0, 0, 0);
              }
            }
          }
          const wl = g.w.length();
          if (wl > 1e-3) g.mesh.quaternion.premultiply(qa.setFromAxisAngle(ax.copy(g.w).divideScalar(wl), wl * dt));
          if (g.p.y <= r + 0.001) g.w.multiplyScalar(Math.exp(-dt * 3));
        } else {
          // at rest: it rolls over onto its side (a can, a ball with a lever: neither stands)
          ax.set(0, 1, 0).applyQuaternion(g.mesh.quaternion);
          if (Math.abs(ax.y) > 0.03) {
            const hz = V(ax.x, 0, ax.z);
            if (hz.lengthSq() < 1e-4) hz.set(1, 0, 0);
            qa.setFromUnitVectors(ax, hz.normalize());
            g.mesh.quaternion.premultiply(new THREE.Quaternion().slerp(qa, Math.min(1, dt * 8)));
          }
        }
        g.mesh.position.copy(g.p);
        // ---- the fuse
        if (g.kind === "frag") {
          if (g.t >= GRENADE.frag.fuse) {
            explode(g, onBlast);
            flying.splice(i, 1);
          }
        } else {
          if (g.burnT < 0 && g.t >= GRENADE.smoke.fuse) pop(g);
          if (g.burnT >= 0) {
            g.burnT += dt;
            g.emitT -= dt;
            const burning = g.burnT < GRENADE.smoke.burn;
            if (burning && g.emitT <= 0) {
              g.emitT = g.burnT < 2 ? 0.07 : 0.15;
              // pouring out of the can's top, then rolling outward and up
              const a = Math.random() * 6.28, out = rnd(0.6, 2.4);
              fx.cloud(V(g.p.x, g.p.y + 0.15, g.p.z), {
                v: V(Math.cos(a) * out, rnd(0.6, 1.6), Math.sin(a) * out),
                s0: 0.4, s1: rnd(4.2, 6.2), grow: rnd(2.5, 4), life: rnd(20, 27), hold: 0.62,
                c: [0.72, 0.73, 0.75], a: 1.5, drag: 0.9, rise: 0.07,
              });
            }
            if (g.burnT > GRENADE.smoke.burn + 0.5) (g.mesh.visible = false), flying.splice(i, 1);
          }
        }
      }
      // ---- the clouds' reach: growing while it burns, drifting with the wind, thinning out
      for (let i = clouds.length - 1; i >= 0; i--) {
        const c = clouds[i];
        c.age += dt;
        if (c.src && c.src.mesh.visible) (c.x = c.src.p.x + c.age * 0.1), (c.z = c.src.p.z);
        else c.x += dt * 0.1;
        const R = GRENADE.smoke.radius;
        const grow = clamp(c.age / 5, 0, 1), fade = clamp((c.life - c.age) / 6, 0, 1);
        c.r = R * Math.sqrt(grow) * fade;
        if (c.age >= c.life) clouds.splice(i, 1);
      }
    },
    clear() {
      for (const g of flying) g.mesh.visible = false;
      flying.length = 0;
      clouds.length = 0;
      light.intensity = 0;
    },
  };
}
