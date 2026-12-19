// The settings panel: one tab per section of settings.js, a row per setting
// (a slider with its value, a switch or a list). Every change is applied at
// once (settings.js tells main.js); the quality tier is applied on the next
// start, which the panel offers.
import { SPEC, settings } from "./settings.js";

export function createSettingsMenu(root, { onClose, onBench } = {}) {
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
      r.innerHTML = `<label for="${id}">${s.label}</label><select id="${id}">${s.choices.map(([val, name]) => `<option value="${val}"${val === v ? " selected" : ""}>${name}</option>`).join("")}</select>`;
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
    if (current === "Controles") {
      const n = document.createElement("p");
      n.className = "note";
      n.textContent = "Teclado: WASD mover · Mayús correr · C/Ctrl agacharse · clic derecho o Q apuntar · V cambiar de mira · B posición del arma · R recargar · Esc/P pausa. Mando: sticks, LT/L3 correr, B agacharse.";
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
