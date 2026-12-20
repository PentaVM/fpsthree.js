// The performance test (Ajustes → Gráficos): 20 s walking a fixed kind of
// route through the yard with soldiers in it, the frame times measured as the
// game is really played (the dynamic resolution included), then what it
// found and what to change: the scene's resolution or the quality tier.
import { settings } from "./settings.js";

const LENGTH = 20; // s
const WALK = 3.4; // m/s

export function createBench({ ui, world, quality, govScale, onEnd }) {
  let on = false, t = 0, last = 0, route = null, along = 0, seg = 0, dir = 1, yaw = 0;
  const frames = [], scales = [];
  const tag = document.createElement("div");
  tag.className = "bench-tag";
  tag.hidden = true;
  ui.append(tag);
  const panel = document.createElement("div");
  panel.className = "hud-pause bench";
  panel.hidden = true;
  ui.append(panel);

  // a walk from where the player stands to somewhere 45..75 m off, by the soldiers' own path finding
  function makeRoute() {
    const g = world.game, p = world.player.position;
    for (let k = 0; k < 40; k++) {
      const a = Math.random() * Math.PI * 2, d = 45 + Math.random() * 30;
      const path = g.findPath(p.x, p.z, p.x + Math.cos(a) * d, p.z + Math.sin(a) * d, 9000);
      if (!path) continue;
      let len = 0;
      for (let i = 1; i < path.length; i++) len += Math.hypot(path[i][0] - path[i - 1][0], path[i][1] - path[i - 1][1]);
      if (len > 35) return path;
    }
    return null;
  }
  const pointAt = (u) => {
    // a point at fraction u of the route (for the soldiers' places)
    const i = Math.min(route.length - 1, Math.max(1, Math.round(u * (route.length - 1))));
    return route[i];
  };

  function start() {
    world.game.restart();
    route = makeRoute();
    if (!route) return false;
    on = true;
    t = along = 0;
    last = performance.now();
    seg = 0;
    dir = 1;
    frames.length = scales.length = 0;
    const S = world.game.state;
    S.between = 1e9; // no waves: the soldiers are the test's own
    // soldiers along the way, a little to the side of it
    for (const u of [0.3, 0.5, 0.7, 0.95]) {
      const [x, z] = pointAt(u);
      for (const [ox, oz] of [[2.5, 0], [-2.5, 0], [0, 2.5], [0, -2.5], [0, 0]]) if (world.player.free(x + ox, z + oz) && world.game.spawnAt(x + ox, z + oz)) break;
    }
    const [x0, z0] = route[0], [x1, z1] = route[1];
    yaw = Math.atan2(-(x1 - x0), -(z1 - z0));
    tag.hidden = false;
    return true;
  }

  /** Before the player's update: the body walks the route; the frame is counted. */
  function update(dt) {
    if (!on) return;
    // the clock on the wall, not the game's (which a slow frame clamps)
    const now = performance.now(), real = Math.min(1, (now - last) / 1000);
    last = now;
    t += real;
    if (t > 0.6 && real > 0) {
      // (the first frames after the restart are not the game's own)
      frames.push(real);
      scales.push(govScale());
    }
    world.game.state.hp = 100;
    // along the route, back again at its end
    let step = WALK * dt;
    while (step > 0) {
      const a = route[seg], b = route[seg + dir];
      if (!b) {
        dir = -dir;
        if (!route[seg + dir]) break;
        continue;
      }
      const L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1e-6;
      const left = L - along;
      if (step < left) {
        along += step;
        step = 0;
      } else {
        step -= left;
        along = 0;
        seg += dir;
      }
    }
    const a = route[seg], b = route[seg + dir] ?? a;
    const L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
    const x = a[0] + ((b[0] - a[0]) * along) / L, z = a[1] + ((b[1] - a[1]) * along) / L;
    world.player.place(x, z);
    // the head turns toward the way ahead, sweeping the stacks either side
    let want = Math.atan2(-(b[0] - a[0]), -(b[1] - a[1])) + Math.sin(t * 0.7) * 0.55;
    let d = want - yaw;
    while (d > Math.PI) d -= Math.PI * 2;
    while (d < -Math.PI) d += Math.PI * 2;
    yaw += d * (1 - Math.exp(-dt / 0.5));
    world.player.face(yaw);
    tag.textContent = `PRUEBA DE RENDIMIENTO · ${Math.max(0, Math.ceil(LENGTH - t))} s`;
    if (t >= LENGTH) finish();
  }

  function finish() {
    on = false;
    tag.hidden = true;
    world.game.restart();
    const n = frames.length;
    if (!n) return onEnd?.();
    const sorted = [...frames].sort((p, q) => q - p);
    const mean = frames.reduce((p, q) => p + q, 0) / n;
    const avg = 1 / mean;
    // the 1 % low: the frame time that 1 % of the frames are slower than
    const low = 1 / sorted[Math.min(n - 1, Math.floor(n * 0.01))];
    const scale = scales.reduce((p, q) => p + q, 0) / n;
    const res = settings.get("resolution");
    const q = settings.get("quality");
    const tierNow = q === "auto" ? quality : q;
    // what to change, if anything
    let advice, apply = null;
    if (avg >= 55 && low >= 40 && scale >= 0.9) {
      if (tierNow === "low") (advice = "Tu móvil va sobrado en calidad Ligera: prueba la calidad Alta."), (apply = { quality: "high" });
      else if (res < 1.3) (advice = "Va sobrado: puedes subir la resolución de la escena para una imagen más nítida."), (apply = { resolution: Math.min(1.5, +(res + 0.15).toFixed(2)) });
      else advice = "Va sobrado con esta configuración. No hace falta cambiar nada.";
    } else if (avg >= 55) {
      advice = `Mantiene 60 FPS bajando la resolución sola (al ${Math.round(scale * 100)} % de media).` + (tierNow === "high" && scale < 0.75 ? " Si ves la imagen borrosa, la calidad Ligera la deja más definida." : " Está bien así.");
      if (tierNow === "high" && scale < 0.75) apply = { quality: "low" };
    } else if (avg >= 42) {
      if (res > 0.75) (advice = "Casi llega a 60 FPS: baja un poco la resolución de la escena."), (apply = { resolution: Math.max(0.6, +(res - 0.15).toFixed(2)), dynamicRes: true });
      else if (tierNow === "high") (advice = "Casi llega a 60 FPS: la calidad Ligera lo dejará estable."), (apply = { quality: "low" });
      else advice = "Casi llega a 60 FPS con la configuración más ligera. Cierra otras apps y deja la resolución dinámica activada.";
    } else {
      if (tierNow === "high") (advice = "Va justo: cambia a calidad Ligera."), (apply = { quality: "low", dynamicRes: true });
      else if (res > 0.65) (advice = "Va justo: baja la resolución de la escena."), (apply = { resolution: 0.6, dynamicRes: true });
      else advice = "Este móvil va al límite incluso con la configuración más ligera.";
    }
    const tierName = { high: "Alta", low: "Ligera" }[tierNow] ?? tierNow;
    panel.innerHTML = `<div class="bench-card"><h2>RESULTADO</h2>
<div class="bench-nums"><div><b>${Math.round(avg)}</b><span>FPS de media</span></div><div><b>${Math.round(low)}</b><span>FPS en el 1 % más lento</span></div><div><b>${Math.round(scale * 100)} %</b><span>resolución dinámica media</span></div></div>
<p>Calidad ${tierName} · escena al ${Math.round(res * 100)} % · ${n} fotogramas en ${Math.round(mean * n)} s</p>
<p class="advice">${advice}</p>
<div class="menu">${apply ? `<button type="button" class="apply">Aplicar${apply.quality ? " y reiniciar" : ""}</button>` : ""}<button type="button" class="ghost close">Cerrar</button></div></div>`;
    panel.hidden = false;
    panel.querySelector(".close").addEventListener("click", () => ((panel.hidden = true), onEnd?.()));
    panel.querySelector(".apply")?.addEventListener("click", () => {
      for (const [k, v] of Object.entries(apply)) settings.set(k, v);
      panel.hidden = true;
      if (apply.quality) location.reload();
      else onEnd?.();
    });
    onEnd?.({ avg, low, scale, shown: true });
  }

  return {
    start,
    update,
    get active() {
      return on;
    },
    /** the numbers so far (for tests) */
    get frames() {
      return frames.length;
    },
    stop() {
      if (on) (t = LENGTH), finish();
    },
    /** Called off (the app went to the background): no result. */
    abort() {
      if (!on) return;
      on = false;
      tag.hidden = true;
      world.game.restart();
    },
  };
}
