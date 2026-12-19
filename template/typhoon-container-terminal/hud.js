// The screen furniture of the game: health, ammunition, the reticle, hit
// markers, damage direction, banners and the touch controls. Everything is
// DOM over the canvas. The controls are built for thumbs on a phone held
// sideways:
//   left half   a floating stick (touch anywhere, drag to walk; push it to the
//               rim to run)
//   right half  drag to look (the turn is smoothed and scaled down when aiming)
//   FIRE        a large button at the right thumb; hold to keep firing, and
//               keep dragging the same thumb to look while firing
//   AIM         a toggle: hold the rifle at the hip, or raise it to the sight
//   RELOAD      a small button
// With a keyboard and mouse: WASD, Shift, mouse look (click to capture), left
// button fire, right button (hold) aim, R reload, Q toggle aim, Esc release.

const el = (tag, cls, html = "") => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (html) e.innerHTML = html;
  return e;
};

export function createHud({ root, player, onFire, onAim, onReload, onRestart, onPause, onCrouch, onRun, onSight, onCarry }) {
  root.innerHTML = "";
  const coarse = matchMedia("(pointer: coarse)").matches || "ontouchstart" in window;

  // ---- readouts
  const top = el("div", "hud-top");
  const health = el("div", "hud-health", `<div class="bar"><i></i></div><b>100</b>`);
  const wave = el("div", "hud-wave", `<span class="w">OLEADA 1</span><span class="k">Hostiles: 0</span>`);
  top.append(health, wave);
  const ammo = el("div", "hud-ammo", `<b class="mag">30</b><span class="res">/ 180</span><em class="state"></em>`);
  const reticle = el("div", "hud-reticle", `<i></i><i></i><i></i><i></i>`);
  const marker = el("div", "hud-marker", `<i></i><i></i><i></i><i></i>`);
  // under the marker: what the round did (a kill, in the head, kills in a row)
  const killTag = el("div", "hud-killtag");
  const vignette = el("div", "hud-vignette");
  // under fire: a dark closing-in of the edges when rounds crack by
  const suppressEl = el("div", "hud-suppress");
  const arcs = el("div", "hud-arcs");
  const banner = el("div", "hud-banner");
  const toast = el("div", "hud-toast");
  const death = el("div", "hud-death", `<div><h2>ABATIDO</h2><p class="stats"></p><button type="button">Reintentar</button></div>`);
  death.hidden = true;
  const lock = el("div", "hud-lock", "Clic para capturar el ratón · WASD mover · Mayús correr · C agacharse · botón derecho apuntar · V cambiar mira · B posición del arma · R recargar · Esc/P pausa");
  lock.hidden = coarse;
  // the stance and the sight in use, under the ammunition
  const stance = el("div", "hud-stance", `<span class="st-c">DE PIE</span><span class="st-s">MIRA 3,6×</span>`);
  const fps = el("div", "hud-fps", "");
  fps.hidden = true;
  root.append(suppressEl, vignette, arcs, reticle, marker, killTag, top, ammo, stance, banner, toast, death, lock, fps);

  // ---- touch controls
  let stickEl = null, stickKnob = null;
  const state = { aim: false, firing: false };
  const touch = { move: null, look: null, fire: null };
  const zoneL = el("div", "zone zone-l"), zoneR = el("div", "zone zone-r");
  const btnFire = el("button", "btn btn-fire", `<span>FUEGO</span>`);
  const btnAim = el("button", "btn btn-aim", `<span>APUNTAR</span>`);
  const btnReload = el("button", "btn btn-reload", `<span>RECARGAR</span>`);
  const btnPause = el("button", "btn btn-pause", `<span>II</span>`);
  const btnRun = el("button", "btn btn-run", `<span>CORRER</span>`);
  const btnCrouch = el("button", "btn btn-crouch", `<span>AGACHAR</span>`);
  const btnSight = el("button", "btn btn-sight", `<span>MIRA</span>`);
  const btnCarry = el("button", "btn btn-carry", `<span>ARMA</span>`);
  for (const b of [btnFire, btnAim, btnReload, btnPause, btnRun, btnCrouch, btnSight, btnCarry]) b.type = "button";
  stickEl = el("div", "stick", `<i></i>`);
  stickKnob = stickEl.firstChild;
  stickEl.hidden = true;
  root.append(zoneL, zoneR, stickEl, btnFire, btnAim, btnReload, btnPause, btnRun, btnCrouch, btnSight, btnCarry);
  document.body.classList.toggle("touch", coarse);

  const R = 64; // stick radius in px
  const input = player.input;
  const point = (t) => ({ x: t.clientX, y: t.clientY, id: t.identifier });
  const find = (list, id) => {
    for (const t of list) if (t.identifier === id) return t;
    return null;
  };

  zoneL.addEventListener("touchstart", (e) => {
    e.preventDefault();
    if (touch.move) return;
    const t = e.changedTouches[0];
    touch.move = { ...point(t), ox: t.clientX, oy: t.clientY };
    stickEl.hidden = false;
    stickEl.style.left = t.clientX + "px";
    stickEl.style.top = t.clientY + "px";
    stickKnob.style.transform = "translate(-50%,-50%)";
  }, { passive: false });
  const moveMove = (e) => {
    if (!touch.move) return;
    const t = find(e.touches, touch.move.id);
    if (!t) return;
    e.preventDefault();
    let dx = t.clientX - touch.move.ox, dy = t.clientY - touch.move.oy;
    const d = Math.hypot(dx, dy);
    if (d > R) {
      // the stick drags with the thumb: the origin follows past the rim
      touch.move.ox += (dx / d) * (d - R);
      touch.move.oy += (dy / d) * (d - R);
      dx = t.clientX - touch.move.ox;
      dy = t.clientY - touch.move.oy;
      stickEl.style.left = touch.move.ox + "px";
      stickEl.style.top = touch.move.oy + "px";
    }
    const k = Math.min(1, Math.hypot(dx, dy) / R);
    const a = Math.atan2(dy, dx);
    stickKnob.style.transform = `translate(calc(-50% + ${Math.cos(a) * k * R * 0.8}px), calc(-50% + ${Math.sin(a) * k * R * 0.8}px))`;
    const dead = 0.12;
    const m = k < dead ? 0 : (k - dead) / (1 - dead);
    input.mx = Math.cos(a) * m;
    input.mz = -Math.sin(a) * m;
    // pushed to the rim, forward: a run (the CORRER button latches one)
    input.run = k > 0.97 && input.mz > 0.75;
  };
  const endMove = (e) => {
    if (!touch.move) return;
    for (const t of e.changedTouches)
      if (t.identifier === touch.move.id) {
        touch.move = null;
        input.mx = input.mz = 0;
        input.run = false;
        stickEl.hidden = true;
      }
  };

  // look: a drag anywhere on the right, also while a thumb holds FIRE
  const LOOK = 0.52;
  let touchCurve = 0.5;
  const startLook = (e) => {
    e.preventDefault();
    if (touch.look) return;
    const t = e.changedTouches[0];
    touch.look = point(t);
  };
  zoneR.addEventListener("touchstart", startLook, { passive: false });
  const moveLook = (e) => {
    for (const key of ["look", "fire"]) {
      const s = touch[key];
      if (!s) continue;
      const t = find(e.touches, s.id);
      if (!t) continue;
      if (key === "fire" && !s.look) {
        // the thumb on FIRE only turns the view after it has moved off the button's centre
        if (Math.hypot(t.clientX - s.x0, t.clientY - s.y0) < 14) continue;
        s.look = true;
        s.x = t.clientX;
        s.y = t.clientY;
        continue;
      }
      e.preventDefault();
      // a response curve: slow drags stay fine for aiming, fast swipes turn far
      const dx = t.clientX - s.x, dy = t.clientY - s.y;
      const now = e.timeStamp || performance.now();
      const dts = Math.max(4, Math.min(50, now - (s.t || now - 16))) / 1000;
      s.t = now;
      const v = Math.hypot(dx, dy) / dts; // px/s
      const gain = 1 + touchCurve * Math.min(1.6, Math.max(0, (v - 350) / 900));
      input.lookX += dx * LOOK * 2.2 * gain;
      input.lookY += dy * LOOK * 2.2 * gain;
      s.x = t.clientX;
      s.y = t.clientY;
    }
  };
  const endLook = (e) => {
    for (const t of e.changedTouches) {
      if (touch.look && t.identifier === touch.look.id) touch.look = null;
      if (touch.fire && t.identifier === touch.fire.id) {
        touch.fire = null;
        state.firing = false;
        btnFire.classList.remove("on");
      }
    }
    endMove(e);
  };
  addEventListener("touchmove", (e) => { moveMove(e); moveLook(e); }, { passive: false });
  addEventListener("touchend", endLook);
  addEventListener("touchcancel", endLook);

  btnFire.addEventListener("touchstart", (e) => {
    e.preventDefault();
    if (touch.fire) return;
    const t = e.changedTouches[0];
    touch.fire = { ...point(t), x0: t.clientX, y0: t.clientY, look: false };
    state.firing = true;
    btnFire.classList.add("on");
  }, { passive: false });
  const aimToggle = () => {
    state.aim = !state.aim;
    btnAim.classList.toggle("on", state.aim);
    onAim?.(state.aim);
  };
  btnAim.addEventListener("touchstart", (e) => { e.preventDefault(); aimToggle(); }, { passive: false });
  btnReload.addEventListener("touchstart", (e) => { e.preventDefault(); onReload?.(); }, { passive: false });
  const tap = (b, f) => b.addEventListener("touchstart", (e) => { e.preventDefault(); f?.(); }, { passive: false });
  tap(btnRun, onRun);
  tap(btnCrouch, onCrouch);
  tap(btnSight, onSight);
  tap(btnCarry, onCarry);
  btnPause.addEventListener("touchstart", (e) => { e.preventDefault(); onPause?.(); }, { passive: false });
  btnPause.addEventListener("click", () => onPause?.());

  // ---- keyboard and mouse
  const canvas = document.getElementById("scene");
  addEventListener("keydown", (e) => {
    if (e.repeat) return;
    if (e.code === "Space") (e.preventDefault(), (state.firing = true));
    if (e.code === "KeyR") onReload?.();
    if (e.code === "KeyQ") aimToggle();
    if (e.code === "KeyP" || e.code === "Escape") onPause?.();
    if (e.code === "KeyV") onSight?.();
    if (e.code === "KeyB") onCarry?.();
  });
  addEventListener("keyup", (e) => {
    if (e.code === "Space") state.firing = false;
  });
  canvas.addEventListener("mousedown", (e) => {
    if (document.pointerLockElement !== canvas) {
      canvas.requestPointerLock?.();
      return;
    }
    if (e.button === 0) state.firing = true;
    if (e.button === 2) {
      state.aim = true;
      onAim?.(true);
    }
  });
  addEventListener("mouseup", (e) => {
    if (e.button === 0) state.firing = false;
    if (e.button === 2 && document.pointerLockElement === canvas) {
      state.aim = false;
      btnAim.classList.remove("on");
      onAim?.(false);
    }
  });
  canvas.addEventListener("contextmenu", (e) => e.preventDefault());
  document.addEventListener("pointerlockchange", () => {
    lock.hidden = coarse || document.pointerLockElement === canvas;
    if (document.pointerLockElement !== canvas) state.firing = false;
  });
  death.querySelector("button").addEventListener("click", () => onRestart?.());
  death.querySelector("button").addEventListener("touchstart", (e) => { e.preventDefault(); onRestart?.(); }, { passive: false });

  // ---- what the game tells the screen
  const q = (s) => root.querySelector(s);
  const hpBar = q(".hud-health .bar i"), hpNum = q(".hud-health b");
  const magEl = q(".hud-ammo .mag"), resEl = q(".hud-ammo .res"), stateEl = q(".hud-ammo .state");
  const waveEl = q(".hud-wave .w"), hostileEl = q(".hud-wave .k");
  let bannerT = 0, toastT = 0, markT = 0, markLen = 0.22, vigT = 0, tagT = 0, streak = 0, lastKillT = -9, hudT = 0;
  const arcPool = [];
  let fpsN = 0, fpsT = 0, supT = 0;
  return {
    state,
    /** The interface settings: { crosshair, scale, opacity, fps }. */
    configure({ crosshair = true, scale = 1, opacity = 0.9, fps: showFps = false, curve = 0.5 } = {}) {
      touchCurve = curve;
      reticle.hidden = !crosshair;
      root.style.setProperty("--hud-scale", String(scale));
      root.style.setProperty("--btn-alpha", String(opacity));
      fps.hidden = !showFps;
    },
    /** What the stance line and the buttons show. */
    setStance({ crouch = false, run = false, sight = 0, carry = 0 } = {}) {
      btnCrouch.classList.toggle("on", crouch);
      btnRun.classList.toggle("on", run);
      btnSight.classList.toggle("on", sight === 1);
      stance.querySelector(".st-c").textContent = crouch ? "AGACHADO" : run ? "CORRIENDO" : "DE PIE";
      stance.querySelector(".st-s").textContent = (sight === 1 ? "HOLOGRÁFICA" : "MIRA 3,6×") + " · " + ["ALTA", "ESTÁNDAR", "COMPACTA", "BAJA"][carry];
    },
    /** Rounds cracking by: the edges darken for a moment (0..1). */
    suppress(a = 0.5) {
      supT = Math.min(1, supT + a);
    },
    setAimButton(on) {
      state.aim = on;
      btnAim.classList.toggle("on", on);
    },
    setHealth(hp, max = 100) {
      const f = Math.max(0, Math.min(1, hp / max));
      hpBar.style.transform = `scaleX(${f})`;
      hpBar.style.background = f > 0.5 ? "#9bd16b" : f > 0.25 ? "#e0b24a" : "#e0503a";
      hpNum.textContent = String(Math.ceil(Math.max(0, hp)));
    },
    setAmmo(mag, reserve, reloading) {
      magEl.textContent = String(mag);
      resEl.textContent = "/ " + reserve;
      magEl.classList.toggle("low", mag <= 8);
      stateEl.textContent = reloading ? "RECARGANDO" : mag === 0 ? "SIN BALAS · RECARGA" : "";
    },
    setWave(n, hostiles) {
      waveEl.textContent = "OLEADA " + n;
      hostileEl.textContent = "Hostiles: " + hostiles;
    },
    /** crosshair: open with spread (px), hidden when the sight is up */
    setReticle(aimAmount, spreadPx) {
      reticle.style.opacity = String(Math.max(0, 1 - aimAmount * 1.6) * 0.9);
      reticle.style.setProperty("--g", spreadPx.toFixed(1) + "px");
    },
    hitMarker(kill, head) {
      marker.className = "hud-marker on" + (kill ? " kill" : "") + (head ? " head" : "");
      markT = markLen = kill ? 0.5 : head ? 0.3 : 0.22;
      if (kill) {
        streak = hudT - lastKillT < 4 ? streak + 1 : 1;
        lastKillT = hudT;
        killTag.innerHTML = (head ? "<b>TIRO A LA CABEZA</b>" : "<b>BAJA</b>") + (streak > 1 ? ` <em>×${streak}</em>` : "");
        killTag.className = "hud-killtag on" + (head ? " head" : "");
        tagT = 1.3;
      }
    },
    /** damage from a bearing relative to where the player faces (radians, 0 = ahead) */
    damage(angle, amount) {
      vigT = Math.min(1, vigT + amount / 30);
      let a = arcPool.find((x) => x.t <= 0);
      if (!a) {
        a = { el: el("div", "arc"), t: 0 };
        arcs.append(a.el);
        arcPool.push(a);
      }
      a.t = 1.4;
      a.el.style.transform = `rotate(${angle}rad)`;
    },
    banner(text, sub = "", seconds = 2.6) {
      banner.innerHTML = `<h3>${text}</h3>${sub ? `<p>${sub}</p>` : ""}`;
      banner.classList.add("on");
      bannerT = seconds;
    },
    toast(text, seconds = 1.6) {
      toast.textContent = text;
      toast.classList.add("on");
      toastT = seconds;
    },
    showDeath(stats) {
      death.querySelector(".stats").innerHTML = stats;
      death.hidden = false;
      reticle.style.opacity = "0";
    },
    hideDeath() {
      death.hidden = true;
    },
    update(dt, hpRatio) {
      if (!fps.hidden) {
        fpsN++;
        fpsT += dt;
        if (fpsT >= 0.5) {
          fps.textContent = Math.round(fpsN / fpsT) + " FPS";
          fpsN = fpsT = 0;
        }
      }
      hudT += dt;
      if (markT > 0) {
        markT -= dt;
        // the marker punches out and settles: bigger at the moment of the hit
        const u = Math.max(0, markT / markLen);
        marker.style.transform = `scale(${(1 + 0.55 * u * u).toFixed(3)})`;
        marker.style.opacity = Math.min(1, u * 3).toFixed(3);
        if (markT <= 0) marker.className = "hud-marker";
      }
      if (tagT > 0 && (tagT -= dt) <= 0) killTag.className = "hud-killtag";
      if (bannerT > 0 && (bannerT -= dt) <= 0) banner.classList.remove("on");
      if (toastT > 0 && (toastT -= dt) <= 0) toast.classList.remove("on");
      vigT = Math.max(0, vigT - dt * 0.7);
      if (supT > 0 || suppressEl.style.opacity !== "0") {
        supT = Math.max(0, supT - dt * 1.4);
        suppressEl.style.opacity = supT.toFixed(3);
      }
      vignette.style.opacity = String(Math.min(1, vigT * 0.9 + (hpRatio < 0.3 ? (0.3 - hpRatio) * 1.8 : 0)));
      for (const a of arcPool) {
        if (a.t > 0) {
          a.t -= dt;
          a.el.style.opacity = String(Math.max(0, Math.min(1, a.t)));
        }
      }
    },
  };
}
