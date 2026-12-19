// Aim assist, for thumbs and gamepads (a mouse is left alone). Three parts,
// all scaled by the player's strength (settings.js "aimAssist"):
//   friction   the view turns slower while the sight is over a soldier, so a
//              thumb does not slide off him
//   magnetism  while the player turns or walks, the view is drawn a little
//              toward the soldier nearest the sight, more at the sight
//   snap       raising the sight with a soldier near the crosshair swings it
//              most of the way onto his chest
// Only soldiers alive, drawn, and with nothing solid between are candidates;
// the pull never exceeds a few degrees a second, so it helps, never plays.
import * as THREE from "three";

const CHEST = 1.3, HEAD = 1.62;

export function createAimAssist({ player, game }) {
  const seen = new Map(); // enemy -> { clear, t }
  let wasAiming = false, snapT = 0;
  const snap = { yaw: 0, pitch: 0 };
  const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));

  /** The soldier nearest the sight now: { e, yawErr, pitchErr, ang, radius } or null. */
  function nearest(eyeY) {
    const px = player.position.x, pz = player.position.z;
    let best = null;
    const now = performance.now();
    for (const e of game.enemies) {
      if (!e.alive || !e.sol.root.visible) continue;
      const dx = e.x - px, dz = e.z - pz, d = Math.hypot(dx, dz);
      if (d < 1.2 || d > 90) continue;
      // what is between, looked at ten times a second
      let s = seen.get(e);
      if (!s || now - s.t > 100) seen.set(e, (s = { clear: game.lineClear(px, pz, e.x, e.z), t: now }));
      if (!s.clear) continue;
      const tYaw = Math.atan2(-dx, -dz);
      // the chest up close, nearer the collar far off (a head-and-shoulders target)
      const y = THREE.MathUtils.lerp(CHEST, (CHEST + HEAD) * 0.5, Math.min(1, d / 40)) - eyeY;
      const tPitch = Math.atan2(y, d);
      const yawErr = wrap(tYaw - player.yaw), pitchErr = tPitch - player.pitch;
      const ang = Math.hypot(yawErr, pitchErr);
      // how big he is to the eye: half a body's width, plus a margin for the thumb
      const radius = Math.atan(0.42 / d) + 0.012;
      if (!best || ang / radius < best.ang / best.radius) best = { e, yawErr, pitchErr, ang, radius, d };
    }
    return best;
  }

  return {
    /** Each frame, before the player moves. strength 0..1; aiming; turning: the player is turning or walking. */
    update(dt, { strength = 0.6, aiming = false, turning = false, eyeY = 1.42 } = {}) {
      const a = player.assist;
      a.slow = 1;
      if (strength <= 0 || player.dead || player.mouse) {
        wasAiming = aiming;
        snapT = 0;
        return;
      }
      const t = nearest(eyeY);
      if (t) {
        const R1 = t.radius * (aiming ? 1.6 : 2.2); // friction's reach
        const R2 = t.radius * (aiming ? 4 : 5.5); // magnetism's reach
        if (t.ang < R1) a.slow = 1 - strength * (aiming ? 0.55 : 0.42) * (1 - t.ang / R1);
        if (turning && t.ang < R2) {
          // a pull that grows toward the target and fades at the reach's edge
          const fall = 1 - t.ang / R2;
          const rate = strength * (aiming ? 5.5 : 3.2) * fall * dt;
          a.yaw += t.yawErr * Math.min(0.5, rate);
          a.pitch += t.pitchErr * Math.min(0.5, rate * 0.8);
        }
        // raising the sight: a quick swing onto him, if he is near the crosshair
        if (aiming && !wasAiming && t.ang < Math.max(0.16, t.radius * 6)) {
          snap.yaw = t.yawErr * (0.55 + 0.35 * strength);
          snap.pitch = t.pitchErr * (0.55 + 0.35 * strength);
          snapT = 0.14;
        }
      }
      if (snapT > 0) {
        const k = Math.min(1, dt / snapT);
        a.yaw += snap.yaw * k;
        a.pitch += snap.pitch * k;
        snap.yaw *= 1 - k;
        snap.pitch *= 1 - k;
        snapT -= dt;
        if (!aiming) snapT = 0;
      }
      wasAiming = aiming;
    },
  };
}
