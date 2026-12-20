// The settings panel: one tab per section of settings.js, a row per setting
// (a slider with its value, a switch or a list). Every change is applied at
// once (settings.js tells main.js); the quality tier is applied on the next
// start, which the panel offers.
import { SPEC, settings } from "./settings.js";
import { CHALLENGES, progress } from "./challenges.js";

// Quick profiles (Gráficos): only what weighs on the frame rate; the look
// (brightness, grain, lens…) stays as the player left it
const PROFILES = [
  ["Rendimiento", { quality: "low", resolution: 0.8, dynamicRes: true, scopeBlur: 0.5, bloom: 0.8 }],
  ["Equilibrado", { quality: "auto", resolution: 1, dynamicRes: true, scopeBlur: 1, bloom: 1 }],
  ["Máxima", { quality: "high", resolution: 1.25, dynamicRes: true, scopeBlur: 1, bloom: 1 }],
];

export function createSettingsMenu(root, { onClose, onBench, onEditLayout } = {}) {
  const el = document.createElement("div");
  el.className = "settings";
  el.hidden = true;
  el.setAttribute("role", "dialog");
  el.setAttribute("aria-label", "Ajustes");
  const sections = [...new Set(Object.values(SPEC).map((s) => s.sec))];
  el.innerHTML = `<header><h2>AJUSTES</h2><button type="button" class="reset">Restablecer</button><button type="button" class="done">Listo</button></header>
<div class="tabs">${sections.map((s, i) => `<button type="button" data-sec="${s}" class="${i ? "" : "on"}">${s}</button>`).join("")}</div>
<div class="list"></div>`;
  root.append(el);
  const list = el.querySelector(".list");
  let current = sections[0];
  let needsRestart = false;

  const row = (key) => {
    const s = SPEC[key];
    const r = document.createElement("div");
    r.className = "row";
    const id = "set-" + key;
    const v = settings.get(key);
    if (s.choices) {
      const locked = (val) => s.locks && !progress.unlocked(s.locks, val);
      const opt = ([val, name]) => `<option value="${val}"${val === v ? " selected" : ""}${locked(val) ? " disabled" : ""}>${locked(val) ? "🔒 " : ""}${name}</option>`;
      // (choices with a third element, a group, in their groups)
      const groups = [...new Set(s.choices.map((c) => c[2]).filter(Boolean))];
      const opts = groups.length ? groups.map((gname) => `<optgroup label="${gname}">${s.choices.filter((c) => c[2] === gname).map(opt).join("")}</optgroup>`).join("") : s.choices.map(opt).join("");
      r.innerHTML = `<label for="${id}">${s.label}</label><select id="${id}">${opts}</select>`;
      r.querySelector("select").addEventListener("change", (e) => {
        const raw = e.target.value;
        const val = typeof s.def === "number" ? Number(raw) : raw;
        settings.set(key, val);
        if (s.reload) (needsRestart = true), render();
      });
    } else if (typeof s.def === "boolean") {
      r.innerHTML = `<label for="${id}">${s.label}</label><input id="${id}" type="checkbox"${v ? " checked" : ""} />`;
      r.querySelector("input").addEventListener("change", (e) => settings.set(key, e.target.checked));
    } else {
      r.innerHTML = `<label for="${id}">${s.label}</label><output>${s.fmt ? s.fmt(v) : v}</output><input id="${id}" type="range" min="${s.min}" max="${s.max}" step="${s.step}" value="${v}" />`;
      const out = r.querySelector("output");
      r.querySelector("input").addEventListener("input", (e) => {
        const val = Number(e.target.value);
        out.textContent = s.fmt ? s.fmt(val) : val;
        settings.set(key, val);
      });
    }
    return r;
  };
  function render() {
    list.innerHTML = "";
    if (current === "Gráficos") {
      const r = document.createElement("div");
      r.className = "row profiles";
      r.innerHTML = `<label>Perfil rápido</label><div class="seg">${PROFILES.map(([name, p], i) => `<button type="button" data-i="${i}" class="${Object.entries(p).every(([k, v]) => settings.get(k) === v) ? "on" : ""}">${name}</button>`).join("")}</div>`;
      r.querySelector(".seg").addEventListener("click", (e) => {
        const b = e.target.closest("button");
        if (!b) return;
        const p = PROFILES[Number(b.dataset.i)][1];
        if (p.quality !== settings.get("quality")) needsRestart = true;
        for (const [k, v] of Object.entries(p)) settings.set(k, v);
        render();
      });
      list.append(r);
    }
    for (const k of Object.keys(SPEC)) if (SPEC[k].sec === current) list.append(row(k));
    if (current === "Gráficos") {
      const n = document.createElement("p");
      n.className = "note";
      n.innerHTML = needsRestart
        ? `La calidad nueva se aplica al reiniciar. <button type="button" class="restart">Reiniciar ahora</button>`
        : "Más resolución y nitidez = imagen más clara a lo lejos, con más carga para el móvil. La resolución dinámica baja la resolución sola si el juego no llega a 60 FPS.";
      n.querySelector(".restart")?.addEventListener("click", () => location.reload());
      list.append(n);
      if (onBench) {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "bench-btn";
        b.textContent = "Prueba de rendimiento (20 s)";
        b.addEventListener("click", () => onBench());
        list.append(b);
      }
    }
    if (current === "Interfaz" && onEditLayout) {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "bench-btn";
      b.textContent = "Editar botones táctiles";
      b.addEventListener("click", () => onEditLayout());
      list.append(b);
    }
    if (current === "Desafíos") {
      const box = document.createElement("div");
      box.className = "challenges";
      box.innerHTML = `<p class="note">${progress.count} de ${CHALLENGES.length} completados. Lo que ganas se elige arriba.</p>` +
        CHALLENGES.map((c) => {
          const { have, n, done } = progress.of(c);
          return `<div class="ch${done ? " done" : ""}"><b>${done ? "✔ " : ""}${c.name}</b><span>${c.text}</span><i style="--p:${((have / n) * 100).toFixed(0)}%"></i><small>${done ? "Desbloqueado: " : `${have} / ${n} · `}${progress.rewardName(c)}</small></div>`;
        }).join("");
      list.append(box);
    }
    if (current === "Controles") {
      const n = document.createElement("p");
      n.className = "note";
      n.textContent = "Teclado: WASD mover · Mayús correr · C/Ctrl agacharse (corriendo: deslizarse) · clic derecho o Z apuntar · Q/E asomarse · G granada · H humo · F abrir puerta o revisar el arma · T 1ª/3ª persona · X cambiar de hombro · V cambiar de mira · B posición del arma · R recargar · Esc/P pausa. Táctil: toca la munición para revisar el arma; ◀ ▶ para asomarse. Mando: sticks, LT/L3 correr, B agacharse.";
      list.append(n);
    }
  }
  el.querySelector(".tabs").addEventListener("click", (e) => {
    const b = e.target.closest("button");
    if (!b) return;
    current = b.dataset.sec;
    for (const t of el.querySelectorAll(".tabs button")) t.classList.toggle("on", t === b);
    render();
  });
  el.querySelector(".done").addEventListener("click", () => api.close());
  el.querySelector(".reset").addEventListener("click", () => {
    settings.reset();
    render();
  });
  // keys typed in the panel are for the panel, not the game
  el.addEventListener("keydown", (e) => e.key !== "Escape" && e.stopPropagation());
  const api = {
    get open() {
      return !el.hidden;
    },
    show() {
      render();
      el.hidden = false;
    },
    close() {
      el.hidden = true;
      onClose?.();
    },
  };
  return api;
}
