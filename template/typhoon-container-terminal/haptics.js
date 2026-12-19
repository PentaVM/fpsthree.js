// The phone's vibration motor, for the fight (navigator.vibrate: the APK asks
// for the VIBRATE permission, scripts/android-setup.mjs). A short tick per
// round, a firmer pulse for a hit and a double one for a kill, a thud scaled
// by the damage taken, a long one at death. strength 0 turns it off.
export function createHaptics() {
  const can = typeof navigator !== "undefined" && typeof navigator.vibrate === "function";
  let strength = 0.7, busyUntil = 0;
  const now = () => performance.now();
  /** pattern: ms or [on, off, on…]; prio: a stronger buzz may cut a weaker one short */
  function buzz(pattern, prio = 0) {
    if (!can || strength <= 0) return;
    const t = now();
    if (t < busyUntil && prio < 1) return;
    const p = (Array.isArray(pattern) ? pattern : [pattern]).map((v, i) => (i % 2 ? v : Math.max(1, Math.round(v * (0.4 + 0.6 * strength)))));
    try {
      navigator.vibrate(p);
    } catch {
      /* a page without a user gesture yet: nothing */
    }
    busyUntil = t + p.reduce((a, b) => a + b, 0);
  }
  return {
    get supported() {
      return can;
    },
    configure({ strength: s } = {}) {
      if (s != null) strength = Math.max(0, Math.min(1, s));
      if (strength <= 0 && can) navigator.vibrate(0);
    },
    fire: () => buzz(11),
    hit: (kill, head) => buzz(kill ? (head ? [34, 40, 48] : [28, 40, 36]) : head ? [22, 25, 16] : 18, 1),
    hurt: (dmg) => buzz(Math.min(140, 40 + dmg * 6), 1),
    reload: () => buzz(22),
    death: () => buzz([180, 60, 260], 1),
  };
}
