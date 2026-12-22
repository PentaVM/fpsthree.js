/*! Typhoon Container Port: Photoreal Chest Cam 1.1.0 | SkillBay Agent Skill | https://skillbay.dev/skills/typhoon-container-terminal | MIT License */
// The visitor is the camera: an action cam strapped to the chest of someone
// walking the yard. Keyboard, mouse, touch and gamepad move the body; the
// camera rides on it with the step bounce, torso sway and the wind shoving
// at it, so it never moves like a floating game camera. A gamepad (an Xbox
// pad, or any the browser maps as standard) needs no mouse: its A button or
// either stick takes over from the walk the page plays by itself. In a
// headset (main.js, "the headset") the body is the visitor's own and this
// file only says where a step may go (stepTo, free, clearance).
import * as THREE from "three";
import { QUAY_Z } from "./structures.js";
import { toSolid, pushOut, gapTo } from "./engine.js";

export const EYE = 1.42; // chest-strap height of a 1.80 m person

// Six fixed lookdev frames: [position, look-at]. Every round of the lookdev
// renders exactly these, so rounds compare like for like.
export const SHOTS = [
  { name: "lane canyon", pos: [34, EYE, -5.2], look: [-10, -0.9, -6.6], roll: -0.06 },
  { name: "door end", pos: [3.4, EYE, -16.6], look: [6.2, 0.96, -19.2], roll: 0.075 },
  { name: "along the quay to the crane", pos: [-110, EYE, -56], look: [10, 22.5, -56], roll: -0.045 },
  { name: "mast up the aisle", pos: [3.5, EYE, -30], look: [0, 4.5, 21.3], roll: 0.055 },
  { name: "reefer row", pos: [-20, EYE, 22.2], look: [-40, 0.65, 26], roll: -0.07 },
  { name: "apron wide", pos: [-62, EYE, -56], look: [30, 4.2, -30], roll: 0.05 },
];

// Where a new game starts: the lane between blocks A and B, facing the quay.
const SPAWN = [40, -4.6];
const WALK = 2.6, RUN = 5.0; // m/s
const CROUCH_WALK = 1.25, CROUCH_DROP = 0.36; // crouched: slower, and the chest that much lower

function smoothNoise(t, seed) {
  // sum of incommensurate sines, cheap and repeatable
  return (
    Math.sin(t * 1.13 + seed) * 0.5 +
    Math.sin(t * 2.71 + seed * 1.7) * 0.3 +
    Math.sin(t * 5.37 + seed * 2.3) * 0.2
  );
}

export function createPlayer({ camera, canvas, colliders, storm, calm = false }) {
  const pos = new THREE.Vector3(SPAWN[0], 0, SPAWN[1]);
  let yaw = Math.PI / 2, pitch = -0.03; // facing -x (down the lane)
  let yawS = yaw, pitchS = pitch; // the body's turn (it follows the input late, with weight)
  let yawC = yaw, pitchC = pitch; // the view's turn: only the finest jitter filtered out, so the aim answers at once
  let speed = 0, phase = 0;
  let engaged = true; // a game: the body answers from the first frame
  let shot = null;
  // what the on-screen sticks and buttons (hud.js) hand over each frame
  const input = { mx: 0, mz: 0, run: false, lookX: 0, lookY: 0 };
  let aiming = false, dead = false;
  // the player's settings (settings.js, through main.js)
  const cfg = { sens: 1, aimSens: 0.55, invertY: false, bob: 1, crouchToggle: true, sprintToggle: false, gyro: 0, gyroSens: 1 };
  // what aim assist (aimassist.js) hands over each frame: a slower turn near a
  // target, and a pull toward it (radians this frame)
  const assist = { slow: 1, yaw: 0, pitch: 0 };
  // the gyroscope: turn rate about the view's up and right axes (rad/s), landscape aware
  const gyro = { yaw: 0, pitch: 0, t: 0 };
  addEventListener("devicemotion", (e) => {
    const r = e.rotationRate;
    if (!r || r.beta === null) return;
    const ang = (screen.orientation?.angle ?? window.orientation ?? 90) % 360;
    const d = Math.PI / 180;
    // landscape: the device's x axis is the world's up (or down), its y axis the view's left (or right)
    if (ang === 90) (gyro.yaw = r.beta * d), (gyro.pitch = -r.gamma * d);
    else if (ang === 270 || ang === -90) (gyro.yaw = -r.beta * d), (gyro.pitch = r.gamma * d);
    else (gyro.yaw = r.gamma * d), (gyro.pitch = r.beta * d);
    gyro.t = performance.now();
  });
  // crouching: wanted (a toggle or a held key), and how far down the body is
  let crouchOn = false, crouchHeld = false, crouchK = 0, runLatched = false, runMoved = false, padCrouch = false;
  // leaning out (Q/E, or the HUD's arrows): wanted side -1..1 and how far out the body is
  let leanWant = 0, leanK = 0;
  // a slide: crouching while running drops the body to the ground for a moment, carried on
  const slide = { t: 0, dir: new THREE.Vector2(), v: 0, cool: 0 };
  const SLIDE_T = 0.85;
  let onSlide = null;
  const trySlide = () => {
    if (dead || slide.cool > 0 || speed < 3.6 || move.lengthSq() < 0.2) return false;
    slide.t = SLIDE_T;
    slide.v = Math.max(speed, RUN) * 1.3;
    slide.dir.set(vel.x, vel.z);
    if (slide.dir.lengthSq() < 1e-4) slide.dir.set(-Math.sin(yaw), -Math.cos(yaw));
    slide.dir.normalize();
    slide.cool = 1.2;
    crouchOn = true;
    runLatched = false;
    onSlide?.();
    return true;
  };
  // recoil and hits kick the view: a spring that settles back, plus a share that stays
  const kick = { pitch: 0, yaw: 0, roll: 0, vp: 0, vy: 0, vr: 0 };
  // the body's motion as the camera feels it: velocity (world), sideways and forward
  // speed (the body's own frame), the turn, the run, and a shake that dies away
  const vel = new THREE.Vector3();
  const dyn = { fwd: 0, side: 0, accel: 0, turn: 0, run: 0, tilt: 0, nod: 0, shake: 0, lastYaw: null, lastFwd: 0 };
  const keys = new Set();
  const move = new THREE.Vector2();
  const look = new THREE.Vector2();

  // ---- input ----
  addEventListener("keydown", (e) => {
    if (e.target && /INPUT|TEXTAREA|SELECT/.test(e.target.tagName)) return;
    keys.add(e.code);
    if (e.repeat) return;
    if (e.code === "KeyC" || e.code === "ControlLeft") {
      if (trySlide()) return;
      if (cfg.crouchToggle) crouchOn = !crouchOn;
      else crouchHeld = true;
    }
    if ((e.code === "ShiftLeft" || e.code === "ShiftRight") && cfg.sprintToggle) {
      runLatched = !runLatched;
      if (runLatched) crouchOn = false;
    }
  });
  addEventListener("keyup", (e) => {
    keys.delete(e.code);
    if (e.code === "KeyC" || e.code === "ControlLeft") crouchHeld = false;
  });
  addEventListener("blur", () => keys.clear());
  canvas.addEventListener("mousemove", (e) => {
    if (document.pointerLockElement === canvas) {
      look.x += e.movementX;
      look.y += e.movementY;
    }
  });
  const solids = colliders.map(toSolid);
  const collide = (p, r = 0.38) => {
    pushOut(p, solids, r);
    p.z = Math.max(QUAY_Z + 1.2, Math.min(70, p.z));
    p.x = Math.max(-190, Math.min(190, p.x));
  };
  const clearance = (x, z) => gapTo(solids, x, z);
  const probe = new THREE.Vector3(), rightV = new THREE.Vector3();

  const tmpQ = new THREE.Quaternion();
  const eul = new THREE.Euler(0, 0, 0, "YXZ");
  let gustNow = 0;
  // the storm's swell right now (main.js): squalls push harder than lulls
  let windK = 1;
  return {
    set windK(v) {
      windK = v;
    },
    get gust() {
      return gustNow;
    },
    get speed() {
      return speed;
    },
    get stepPhase() {
      return phase;
    },
    get engaged() {
      return engaged;
    },
    /** Whether a key, a thumb or a gamepad stick is moving the body now. */
    get active() {
      if (keys.size > 0 || input.mx || input.mz || input.lookX || input.lookY) return true;
      const pads = navigator.getGamepads ? navigator.getGamepads() : [];
      for (const pad of pads) if (pad && pad.axes.some((v) => Math.abs(v) > 0.15)) return true;
      return false;
    },
    get position() {
      return pos;
    },
    get yaw() {
      return yaw;
    },
    get yawSmooth() {
      return yawS;
    },
    engage() {
      engaged = true;
      shot = null;
    },
    /** What the HUD hands over: { mx, mz, run } held, { lookX, lookY } as
     *  pixels of turn since the last frame (they are consumed by update). */
    input,
    get pitch() {
      return pitch;
    },
    set aiming(v) {
      aiming = !!v;
    },
    /** The player's settings: { sens, aimSens, invertY, bob, crouchToggle, sprintToggle }. */
    configure(c) {
      Object.assign(cfg, c);
    },
    /** Aim assist's hand on the view: { slow, yaw, pitch } (aimassist.js). */
    assist,
    /** Whether the view is being turned by a mouse (aim assist stays out of a mouse's way). */
    get mouse() {
      return document.pointerLockElement === canvas;
    },
    /** Crouch: wanted now (the HUD's button toggles it). */
    get crouching() {
      return crouchOn || crouchHeld;
    },
    set crouching(v) {
      crouchOn = !!v;
      if (crouchOn) runLatched = false;
    },
    toggleCrouch() {
      if (trySlide()) return true;
      crouchOn = !(crouchOn || crouchHeld);
      crouchHeld = false;
      if (crouchOn) runLatched = false;
      return crouchOn;
    },
    /** How far down the body is, 0 standing .. 1 crouched. */
    get crouch() {
      return crouchK;
    },
    /** Lean out to a side: -1 left, 0 straight, 1 right. */
    set lean(v) {
      leanWant = Math.max(-1, Math.min(1, v || 0));
    },
    /** How far out the body leans now, -1..1. */
    get leanAmount() {
      return leanK;
    },
    /** In a slide: 0..1 (how much of it is left, eased). */
    get slideAmount() {
      return slide.t > 0 ? Math.min(1, slide.t / 0.2, (SLIDE_T - slide.t) / 0.08 + 0.3) : 0;
    },
    set onSlide(f) {
      onSlide = f;
    },
    /** The camera is behind the body (main.js): leaning and the chest's sway are the body's, not the lens's. */
    thirdPerson: false,
    /** The run, latched by the HUD's button or a toggled key. */
    get runLatched() {
      return runLatched;
    },
    set runLatched(v) {
      runLatched = !!v;
      if (runLatched) crouchOn = false;
    },
    /** Height of the chest camera now (for whoever aims at it). */
    get eyeHeight() {
      return EYE - CROUCH_DROP * crouchK - this.slideAmount * 0.38;
    },
    get aiming() {
      return aiming;
    },
    set dead(v) {
      dead = !!v;
      if (dead) speed = 0;
    },
    get dead() {
      return dead;
    },
    /** Throw the view: pitch up, yaw and roll sideways (radians); a share of the
     *  pitch and yaw stays, as recoil climbs. */
    /** A short tremor of the view (a shot's blast, a hit close by): 0..1. */
    shake(a) {
      dyn.shake = Math.min(1, dyn.shake + a);
    },
    /** The body's velocity (world, m/s). */
    get velocity() {
      return vel;
    },
    /** fwd, side (m/s in the body's frame), turn (rad/s), run (0..1), smoothed. */
    get motion() {
      return dyn;
    },
    jolt(p, y = 0, r = 0, keep = 0.35) {
      kick.vp += p * 10;
      kick.vy += y * 10;
      kick.vr += r * 10;
      pitch += p * keep;
      yaw += y * keep;
    },
    /** Back to the start of a new game. */
    respawn(x = SPAWN[0], z = SPAWN[1], heading = Math.PI / 2) {
      pos.set(x, 0, z);
      collide(pos);
      yaw = yawS = yawC = heading;
      pitch = pitchS = pitchC = -0.03;
      speed = 0;
      dead = false;
      kick.pitch = kick.yaw = kick.roll = kick.vp = kick.vy = kick.vr = 0;
    },
    /** Is a body of radius r free to stand at (x, z)? (enemies share the yard's solids) */
    solids,
    /** Turn the body to face a heading (radians, 0 looks down -z). */
    face(y) {
      yaw = yawS = yawC = y;
    },
    /** Stand the body at (x, z), pushed clear of anything there. */
    place(x, z) {
      pos.set(x, 0, z);
      collide(pos);
    },
    /** For a headset: how far a step from (x0, z0) toward (x1, z1) gets,
     *  taken in pieces of 10 cm, each pushed clear of every solid and kept
     *  inside the yard (so a step along a wall slides on it). Written into
     *  `out` ([x, z]); nothing is made. */
    stepTo(x0, z0, x1, z1, out) {
      const n = Math.max(1, Math.ceil(Math.hypot(x1 - x0, z1 - z0) / 0.1));
      probe.set(x0, 0, z0);
      for (let i = 0; i < n; i++) {
        probe.x += (x1 - x0) / n;
        probe.z += (z1 - z0) / n;
        collide(probe);
      }
      out[0] = probe.x;
      out[1] = probe.z;
      return out;
    },
    /** clear(), making nothing (for a headset's every frame). */
    free(x, z) {
      probe.set(x, 0, z);
      collide(probe);
      return Math.hypot(probe.x - x, probe.z - z) < 1e-6;
    },
    /** Would a body standing at (x, z) be pushed out of anything? */
    clear(x, z) {
      const p = new THREE.Vector3(x, 0, z);
      collide(p);
      return Math.hypot(p.x - x, p.z - z) < 1e-6;
    },
    /** Gap from (x, z) to the nearest solid, negative inside one. */
    clearance,
    /** How hard the wind gusts at time t, 0..1 (for a headset, whose body
     *  update() does not move). */
    gustAt: (t) => Math.max(0, smoothNoise(t * 0.33, 11)) * storm,
    /** A fixed lookdev shot: an index into SHOTS, or { pos, look, roll }. */
    setShot(i) {
      shot = typeof i === "object" ? i : SHOTS[i] ?? null;
    },
    /** Advance the body and place the camera. t is stage time. */
    update(dt, t, duration) {
      if (shot) {
        camera.position.set(...shot.pos);
        camera.up.set(0, 1, 0);
        camera.lookAt(...shot.look);
        // a chest mount never sits level, and the wind still leans on it
        camera.rotateZ(shot.roll || 0);
        const g = storm * 0.004;
        camera.rotateZ(smoothNoise(t * 1.6, 3) * g);
        camera.rotateX(smoothNoise(t * 1.9, 7) * g * 0.6);
        return;
      }
      let mx = 0, mz = 0, run = false;
      if (!dead) {
        if (keys.has("KeyW") || keys.has("ArrowUp")) mz += 1;
        if (keys.has("KeyS") || keys.has("ArrowDown")) mz -= 1;
        if (keys.has("KeyA") || keys.has("ArrowLeft")) mx -= 1;
        if (keys.has("KeyD") || keys.has("ArrowRight")) mx += 1;
        run = cfg.sprintToggle ? runLatched : keys.has("ShiftLeft") || keys.has("ShiftRight");
        if (runLatched) run = true;
        mx += input.mx;
        mz += input.mz;
        if (input.run) run = true;
        look.x += input.lookX;
        look.y += input.lookY;
        const pads = navigator.getGamepads ? navigator.getGamepads() : [];
        for (const pad of pads) {
          if (!pad) continue;
          const dz = (v) => (Math.abs(v) < 0.15 ? 0 : v);
          mx += dz(pad.axes[0]);
          mz -= dz(pad.axes[1]);
          look.x += dz(pad.axes[2]) * 900 * dt;
          look.y += dz(pad.axes[3]) * 600 * dt;
          if (pad.buttons[10]?.pressed || pad.buttons[6]?.value > 0.5) run = true;
          // B: crouch (a toggle)
          const b = !!pad.buttons[1]?.pressed;
          if (b && !padCrouch) crouchOn = !crouchOn;
          padCrouch = b;
        }
      }
      // running stands you up; a latched run ends when the body stops
      if (run && (mx || mz)) (crouchOn = false), (crouchHeld = false);
      const moving = Math.hypot(mx, mz) > 0.05;
      if (!runLatched) runMoved = false;
      else if (moving) runMoved = true;
      else if (runMoved && speed < 0.3) runLatched = runMoved = false;
      const crouchWant = !dead && (crouchOn || crouchHeld) ? 1 : 0;
      crouchK += (crouchWant - crouchK) * (1 - Math.exp(-dt / 0.13));
      input.lookX = input.lookY = 0;
      // aiming slows the turn: a finer hand on the sight
      const sens = (aiming ? cfg.aimSens : 1) * cfg.sens * assist.slow;
      yaw -= look.x * 0.0022 * sens;
      pitch -= look.y * 0.0022 * sens * (cfg.invertY ? -1 : 1);
      // the gyroscope turns the view as the phone turns (when asked for, and fresh)
      if (!dead && cfg.gyro && (cfg.gyro === 2 || aiming) && performance.now() - gyro.t < 250) {
        const g = cfg.gyroSens * (aiming ? 0.8 : 1);
        yaw += gyro.yaw * dt * g;
        pitch += gyro.pitch * dt * g * (cfg.invertY ? -1 : 1);
      }
      // aim assist's pull
      if (!dead) (yaw += assist.yaw), (pitch += assist.pitch);
      assist.yaw = assist.pitch = 0;
      // a chest mount turns with the torso: it can dip a long way, but it
      // only tips back as far as someone leaning back to look up
      pitch = Math.max(-1.0, Math.min(0.55, pitch));
      look.set(0, 0);
      {
        const len = Math.hypot(mx, mz);
        if (len > 1) (mx /= len), (mz /= len);
        move.set(mx, mz);
        const crouched = crouchK > 0.5;
        const target = (crouched ? (aiming ? CROUCH_WALK * 0.75 : CROUCH_WALK) : aiming ? WALK * 0.7 : run ? RUN : WALK) * Math.min(1, len);
        // quick to set off and quicker to stop: the feet answer the stick
        speed += (target - speed) * (1 - Math.exp(-dt / (target > speed ? 0.11 : 0.07)));
        const px = pos.x, pz = pos.z;
        slide.cool = Math.max(0, slide.cool - dt);
        if (slide.t > 0) {
          // sliding: carried along the way the run went, slowing on the wet concrete
          slide.t = Math.max(0, slide.t - dt);
          slide.v *= Math.exp(-dt * 1.6);
          speed = slide.v;
          pos.x += slide.dir.x * slide.v * dt;
          pos.z += slide.dir.y * slide.v * dt;
          if (slide.t === 0) speed = Math.min(speed, CROUCH_WALK);
        } else if (len > 0.01) {
          const fx = -Math.sin(yaw), fz = -Math.cos(yaw);
          const rx = Math.cos(yaw), rz = -Math.sin(yaw);
          const vx = (fx * mz + rx * mx) / Math.max(len, 1e-3), vz = (fz * mz + rz * mx) / Math.max(len, 1e-3);
          pos.x += vx * speed * dt;
          pos.z += vz * speed * dt;
        }
        // the wind pushes you inland in the open, a little
        pos.z += storm * 0.12 * dt * (pos.z < -36 ? 1 : 0.2);
        collide(pos);
        // what actually moved (walls stop it), in the body's frame
        if (dt > 0) vel.set((pos.x - px) / dt, 0, (pos.z - pz) / dt);
        const fwd = -Math.sin(yaw) * vel.x - Math.cos(yaw) * vel.z, side = Math.cos(yaw) * vel.x - Math.sin(yaw) * vel.z;
        const kv = 1 - Math.exp(-dt / 0.12);
        const accel = dt > 0 ? (fwd - dyn.lastFwd) / dt : 0;
        dyn.lastFwd = fwd;
        dyn.fwd += (fwd - dyn.fwd) * kv;
        dyn.side += (side - dyn.side) * kv;
        dyn.accel += (THREE.MathUtils.clamp(accel, -14, 14) - dyn.accel) * (1 - Math.exp(-dt / 0.08));
        if (dyn.lastYaw === null) dyn.lastYaw = yaw;
        const turn = dt > 0 ? (yaw - dyn.lastYaw) / dt : 0;
        dyn.lastYaw = yaw;
        dyn.turn += (THREE.MathUtils.clamp(turn, -8, 8) - dyn.turn) * (1 - Math.exp(-dt / 0.1));
        dyn.run += ((speed > 3.4 && !aiming ? 1 : 0) - dyn.run) * (1 - Math.exp(-dt / 0.25));
      }
      // the kick spring: recoil and hits throw the view, then it settles
      {
        const K = 90, C = 13;
        kick.vp += (-K * kick.pitch - C * kick.vp) * dt;
        kick.vy += (-K * kick.yaw - C * kick.vy) * dt;
        kick.vr += (-K * kick.roll - C * kick.vr) * dt;
        kick.pitch += kick.vp * dt;
        kick.yaw += kick.vy * dt;
        kick.roll += kick.vr * dt;
      }
      // step cycle: a chest cam bounces twice per stride and sways once
      const freq = speed > 3.4 ? 2.6 : crouchK > 0.5 ? 1.5 : 1.85;
      phase += dt * freq * Math.PI * 2 * Math.min(1, speed / 1.2);
      // calm (reduced motion): no step bounce, sway or buffeting. Aiming
      // steadies the body; the chest cam keeps its bob and sway otherwise.
      // (behind the body the camera is not on him: it floats steady, no step sway to roll the yard about)
      const amp = calm ? 0 : Math.min(1, speed / 1.45) * (speed > 3.4 ? 1.7 : 1) * (aiming ? 0.55 : 1) * (1 - crouchK * 0.35) * cfg.bob * (this.thirdPerson ? 0.2 : 1);
      const bob = Math.cos(phase) * 0.018 * amp;
      const sway = Math.sin(phase * 0.5) * 0.014 * amp;
      // body weight: the torso turns after the input, not with it
      const k = 1 - Math.exp(-dt / 0.09);
      yawS += (yaw - yawS) * k;
      pitchS += (pitch - pitchS) * k;
      const kc = 1 - Math.exp(-dt / 0.016);
      yawC += (yaw - yawC) * kc;
      pitchC += (pitch - pitchC) * kc;
      // wind: slow lean plus gust-driven buffeting
      const gust = Math.max(0, smoothNoise(t * 0.33, 11)) * storm * windK;
      gustNow = gust;
      const buffet = calm ? 0 : (smoothNoise(t * 9.7, 2) * 0.6 + smoothNoise(t * 15.3, 4) * 0.4) * gust * 0.004;
      const lean = calm ? 0 : smoothNoise(t * 0.7, 9) * storm * 0.006;
      const right = rightV.set(Math.cos(yawS), 0, -Math.sin(yawS));
      // the body's weight in the view: it leans into a strafe and a turn, nods
      // back as it sets off and forward as it stops, and each footfall lands
      const live = calm ? 0 : cfg.bob;
      const tiltTo = (-dyn.side * 0.011 - dyn.turn * 0.012) * (aiming ? 0.4 : 1) * live;
      dyn.tilt += (THREE.MathUtils.clamp(tiltTo, -0.05, 0.05) - dyn.tilt) * (1 - Math.exp(-dt / 0.14));
      const nodTo = THREE.MathUtils.clamp(-dyn.accel * 0.0028, -0.025, 0.025) * live * (aiming ? 0.4 : 1);
      dyn.nod += (nodTo - dyn.nod) * (1 - Math.exp(-dt / 0.1));
      // the foot lands at the bottom of the bounce: a short, sharp dip
      const land = Math.pow(Math.max(0, -Math.cos(phase)), 6) * amp;
      // a shot's tremor: fast, small, gone in a moment
      dyn.shake *= Math.exp(-dt / 0.07);
      const sh = dyn.shake * live;
      const tremor = (f, o) => Math.sin(t * f + o) * sh;
      // crouching: down, with a small dip past the bottom as the knees take the weight
      const dip = Math.sin(Math.min(1, crouchK) * Math.PI) * 0.025 * (crouchOn || crouchHeld ? 1 : -0.4);
      // leaning: out to the side round a corner, not while running or sliding, and not into a wall
      {
        let want = dead || speed > 3.4 || slide.t > 0 ? 0 : leanWant;
        if (want) {
          probe.set(pos.x + right.x * want * 0.5, 0, pos.z + right.z * want * 0.5);
          const px = probe.x, pz = probe.z;
          collide(probe, 0.18);
          const got = Math.hypot(probe.x - pos.x, probe.z - pos.z) / 0.5;
          if (Math.hypot(probe.x - px, probe.z - pz) > 1e-4) want *= Math.max(0, Math.min(1, got - 0.15));
        }
        leanK += (want - leanK) * (1 - Math.exp(-dt / 0.11));
      }
      const slideK = this.slideAmount;
      camera.position.set(pos.x, EYE - CROUCH_DROP * crouchK - dip + bob - land * 0.006 - slideK * 0.38, pos.z).addScaledVector(right, sway + leanK * 0.42);
      eul.set(
        pitchC + kick.pitch + Math.sin(phase) * 0.004 * amp - land * 0.006 + dyn.nod + buffet * 0.7 + tremor(91, 0) * 0.0035,
        yawC + kick.yaw + Math.sin(phase * 0.5) * 0.012 * amp + buffet + tremor(77, 1.3) * 0.003,
        kick.roll + Math.sin(phase * 0.5) * 0.012 * amp + lean + buffet * 1.3 + dyn.tilt + tremor(63, 2.1) * 0.005 - leanK * 0.16 * (this.thirdPerson ? 0.35 : 1) + slideK * 0.06,
      );
      tmpQ.setFromEuler(eul);
      camera.quaternion.copy(tmpQ);
    },
  };
}

// ---------------------------------------------------------------- nothing may be walked through
// The rule of the walk: nothing a walker can see at body height may be walked
// through. This is the check for it, for anyone who adds to the yard. It
// lays a grid of points over every drawn surface between shin and head
// height and counts the points where a body could still stand. The answer
// must be none; when it is not, `where` says which spots need a solid.
/**
 * @param scene   the scene
 * @param clear   (x, z) => true when a body may stand there (player.clear)
 * @param low     anything lower is stepped over (metres)
 * @param high    anything higher is walked under
 * @param grain   spacing of the points on a surface
 * @returns {{ points: number, tested: number, where: Array<[number, number, number]> }}
 *   points a body could stand on, points tested, and the worst 2 m cells as [x, z, points]
 */
export function walkThroughs({ scene, clear, low = 0.3, high = 1.75, grain = 0.25 }) {
  const a = new THREE.Vector3(), b = new THREE.Vector3(), c = new THREE.Vector3();
  const world = new THREE.Matrix4(), box = new THREE.Box3();
  const seen = new Map(), cells = new Map();
  let points = 0, tested = 0;
  const probe = (x, y, z) => {
    if (y < low || y > high) return;
    tested++;
    // surfaces are mostly upright, so the same spot on the ground comes up again and again
    const key = Math.round(x * 25) * 100003 + Math.round(z * 25);
    let free = seen.get(key);
    if (free === undefined) seen.set(key, (free = clear(x, z)));
    if (!free) return;
    points++;
    const cell = `${Math.round(x / 2) * 2},${Math.round(z / 2) * 2}`;
    cells.set(cell, (cells.get(cell) ?? 0) + 1);
  };
  scene.updateMatrixWorld();
  scene.traverse((o) => {
    // rain, spray, glare and sky are drawn by shader, not standing in the yard
    if (!o.isMesh || !o.visible || !o.material.visible || o.material.isShaderMaterial) return;
    const g = o.geometry, pos = g.attributes.position, index = g.index;
    if (!pos) return;
    if (!g.boundingBox) g.computeBoundingBox();
    const n = index ? index.count : pos.count;
    for (let k = 0, copies = o.isInstancedMesh ? o.count : 1; k < copies; k++) {
      if (o.isInstancedMesh) (o.getMatrixAt(k, world), world.premultiply(o.matrixWorld));
      else world.copy(o.matrixWorld);
      box.copy(g.boundingBox).applyMatrix4(world);
      if (box.min.y > high || box.max.y < low) continue;
      for (let i = 0; i < n; i += 3) {
        a.fromBufferAttribute(pos, index ? index.getX(i) : i).applyMatrix4(world);
        b.fromBufferAttribute(pos, index ? index.getX(i + 1) : i + 1).applyMatrix4(world);
        c.fromBufferAttribute(pos, index ? index.getX(i + 2) : i + 2).applyMatrix4(world);
        if (Math.max(a.y, b.y, c.y) < low || Math.min(a.y, b.y, c.y) > high) continue;
        const edge = Math.max(a.distanceTo(b), b.distanceTo(c), c.distanceTo(a));
        const div = Math.min(40, Math.max(1, Math.ceil(edge / grain)));
        for (let u = 0; u <= div; u++)
          for (let v = 0; v <= div - u; v++) {
            const fu = u / div, fv = v / div, fw = 1 - fu - fv;
            probe(a.x * fu + b.x * fv + c.x * fw, a.y * fu + b.y * fv + c.y * fw, a.z * fu + b.z * fv + c.z * fw);
          }
      }
    }
  });
  const where = [...cells].map(([cell, count]) => [...cell.split(",").map(Number), count]).sort((p, q) => q[2] - p[2]).slice(0, 12);
  return { points, tested, where };
}
