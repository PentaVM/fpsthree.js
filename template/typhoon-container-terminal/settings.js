// The player's settings: graphics, view, controls and interface. Kept in
// localStorage, read by main.js (the picture), player.js (the controls),
// viewmodel.js (the carry) and hud.js (the screen); the menu (menu.js) edits
// them. Every change is told to whoever listens.

// (v2: the defaults went back to the camera's own look; older saved values are left behind)
import { CAMOS, RETICLES } from "./challenges.js";

const KEY = "tifon.settings.v2";

/** Each setting: default, and for the menu its label, section and range or choices. */
export const SPEC = {
  // ---- graphics
  quality: { def: "auto", sec: "Gráficos", label: "Calidad", choices: [["auto", "Automática"], ["high", "Alta"], ["low", "Ligera"]], reload: true },
  resolution: { def: 1, sec: "Gráficos", label: "Resolución de la escena", min: 0.6, max: 1.5, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  dynamicRes: { def: true, sec: "Gráficos", label: "Resolución dinámica (mantiene 60 FPS)" },
  sharpen: { def: 0.8, sec: "Gráficos", label: "Nitidez", min: 0, max: 2, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  lens: { def: 0, sec: "Gráficos", label: "Distorsión de lente (cámara de pecho)", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  brightness: { def: 0.15, sec: "Gráficos", label: "Brillo", min: -1, max: 1.5, step: 0.05, fmt: (v) => (v >= 0 ? "+" : "") + v.toFixed(2) + " EV" },
  clarity: { def: 0.25, sec: "Gráficos", label: "Claridad (menos niebla y sombras más abiertas)", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  grain: { def: 0.75, sec: "Gráficos", label: "Grano del sensor", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  wetLens: { def: 0.4, sec: "Gráficos", label: "Agua en la lente", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  vignette: { def: 0.8, sec: "Gráficos", label: "Viñeta", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  bloom: { def: 1, sec: "Gráficos", label: "Resplandor de luces", min: 0, max: 2, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  scopeBlur: { def: 1, sec: "Gráficos", label: "Desenfoque alrededor de la mira", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  // ---- the arsenal: the guns carried (weapons.js), a primary and a sidearm
  // (choices: [value, name, group]; the menu shows the groups)
  primary: {
    def: "ar15", sec: "Arsenal", label: "Arma principal",
    choices: [
      ["ar15", "AR-15 SPR · mira 3,6× y holográfica, supresor", "Fusiles de asalto"],
      ["ak47", "AK-47 · 7,62 mm, mira de hierro", "Fusiles de asalto"],
      ["rifle1", "AK Táctico · 7,62 mm, punto rojo", "Fusiles de asalto"],
      ["m4a1", "M4A1 · 5,56 mm, mira de asa", "Fusiles de asalto"],
      ["m16a2", "M16A2 · 5,56 mm, ráfaga de 3", "Fusiles de asalto"],
      ["scarl", "FN SCAR-L · 5,56 mm, mira de diópter", "Fusiles de asalto"],
      ["g36c", "HK G36C · 5,56 mm, diópter en el asa", "Fusiles de asalto"],
      ["g36k", "HK G36K · 5,56 mm, visor 3× del asa", "Fusiles de asalto"],
      ["l85a2", "L85A2 · bullpup, diópter", "Fusiles de asalto"],
      ["aug", "Steyr AUG A3 · bullpup, visor 1,5×", "Fusiles de asalto"],
      ["sig556", "SIG 556 · 5,56 mm", "Fusiles de asalto"],
      ["m14", "M14 EBR · 7,62 mm semiautomático", "Tiradores"],
      ["svd", "SVD Dragunov · 7,62 mm, visor 4×", "Tiradores"],
      ["sr25", "SR-25 · 7,62 mm, visor 4×", "Tiradores"],
      ["m82", "Barrett M82A1 · .50 BMG, visor 6×", "Tiradores"],
      ["uzi", "Uzi · 9 mm", "Subfusiles"],
      ["mp5", "HK MP5 · 9 mm", "Subfusiles"],
      ["ump45", "HK UMP45 · .45 ACP", "Subfusiles"],
      ["vector", "KRISS Vector · .45 ACP, 1100 dpm", "Subfusiles"],
      ["evo", "CZ Scorpion EVO 3 · 9 mm", "Subfusiles"],
      ["m1014", "M1014 · escopeta semiautomática", "Escopetas"],
      ["rem31", "Remington 31 · escopeta de corredera", "Escopetas"],
      ["r870", "Remington 870 · escopeta de corredera", "Escopetas"],
      ["maverick", "Maverick 88 · bombeo, empuñadura de pistola", "Escopetas"],
    ],
  },
  secondary: {
    def: "g18", sec: "Arsenal", label: "Pistola",
    choices: [["g18", "Glock 18 · 9 mm automática"], ["m9", "Beretta M9 · 9 mm"], ["deagle", "Desert Eagle · .50 AE"], ["b93r", "Beretta 93R · 9 mm, ráfaga de 3"], ["tti", "TTI Combat Master · 9 mm"]],
  },
  // ---- view and weapon
  view: { def: 1, sec: "Vista y arma", label: "Cámara", choices: [[1, "Tercera persona (dinámica)"], [0, "Primera persona"]] },
  tpDist: { def: 1, sec: "Vista y arma", label: "Distancia de la cámara (3ª persona)", min: 0.7, max: 1.5, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  shoulder: { def: 1, sec: "Vista y arma", label: "Hombro (3ª persona)", choices: [[1, "Derecho"], [-1, "Izquierdo"]] },
  fov: { def: 104, sec: "Vista y arma", label: "Campo de visión", min: 85, max: 115, step: 1, fmt: (v) => v + "°" },
  carry: { def: 2, sec: "Vista y arma", label: "Posición del arma", choices: [[0, "Alta"], [1, "Estándar"], [2, "Compacta"], [3, "Baja (lista)"]] },
  sight: { def: 0, sec: "Vista y arma", label: "Mira al apuntar", choices: [[0, "Telescópica 3,6×"], [1, "Holográfica (telescópica al costado)"]] },
  headBob: { def: 1, sec: "Vista y arma", label: "Movimiento de cámara", min: 0, max: 1.5, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  weaponSway: { def: 1, sec: "Vista y arma", label: "Balanceo del arma", min: 0, max: 1.5, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  // ---- controls
  sens: { def: 1, sec: "Controles", label: "Sensibilidad", min: 0.3, max: 2.5, step: 0.05, fmt: (v) => v.toFixed(2) + "×" },
  aimSens: { def: 0.55, sec: "Controles", label: "Sensibilidad apuntando", min: 0.2, max: 1.2, step: 0.05, fmt: (v) => v.toFixed(2) + "×" },
  invertY: { def: false, sec: "Controles", label: "Invertir eje vertical" },
  aimAssist: { def: 0.6, sec: "Controles", label: "Asistencia de apuntado", min: 0, max: 1, step: 0.05, fmt: (v) => (v ? Math.round(v * 100) + " %" : "No") },
  vibration: { def: 0.7, sec: "Controles", label: "Vibración (móvil)", min: 0, max: 1, step: 0.05, fmt: (v) => (v ? Math.round(v * 100) + " %" : "No") },
  gyro: { def: 0, sec: "Controles", label: "Giroscopio (móvil)", choices: [[0, "No"], [1, "Solo al apuntar"], [2, "Siempre"]] },
  gyroSens: { def: 1, sec: "Controles", label: "Sensibilidad del giroscopio", min: 0.3, max: 2.5, step: 0.05, fmt: (v) => v.toFixed(2) + "×" },
  touchCurve: { def: 0.5, sec: "Controles", label: "Aceleración táctil (giros rápidos)", min: 0, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  crouchToggle: { def: true, sec: "Controles", label: "Agacharse alterna (en vez de mantener)" },
  sprintToggle: { def: false, sec: "Controles", label: "Correr alterna (en vez de mantener)" },
  // ---- interface
  minimap: { def: true, sec: "Interfaz", label: "Minimapa" },
  minimapSize: { def: 1, sec: "Interfaz", label: "Tamaño del minimapa", min: 0.7, max: 1.5, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  minimapRotate: { def: true, sec: "Interfaz", label: "Minimapa gira con la vista" },
  crosshair: { def: true, sec: "Interfaz", label: "Retícula de cadera" },
  hudScale: { def: 1, sec: "Interfaz", label: "Tamaño de la interfaz", min: 0.75, max: 1.4, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  hudOpacity: { def: 0.9, sec: "Interfaz", label: "Opacidad de los botones", min: 0.25, max: 1, step: 0.05, fmt: (v) => Math.round(v * 100) + " %" },
  fps: { def: false, sec: "Interfaz", label: "Mostrar FPS" },
  // ---- what the challenges unlock (challenges.js): a locked choice shows, greyed
  camo: { def: "none", sec: "Desafíos", label: "Camuflaje del fusil", choices: Object.entries(CAMOS).map(([k, c]) => [k, c.name]), locks: "camo" },
  reticle: { def: "cross", sec: "Desafíos", label: "Retícula de cadera", choices: Object.entries(RETICLES).map(([k, c]) => [k, c.name]), locks: "reticle" },
};

const listeners = new Set();
const values = {};
for (const [k, s] of Object.entries(SPEC)) values[k] = s.def;
try {
  const saved = JSON.parse(localStorage.getItem(KEY) || "{}");
  // (m3: the lens's bend now starts off; a value kept from before is dropped)
  if (!(saved._m >= 3)) delete saved.lens;
  for (const k of Object.keys(SPEC)) if (k in saved && typeof saved[k] === typeof SPEC[k].def) values[k] = saved[k];
} catch {
  /* private mode, or a broken entry: the defaults stand */
}

export const settings = {
  get(k) {
    return values[k];
  },
  /** Every value, read only. */
  get all() {
    return { ...values };
  },
  set(k, v) {
    if (!(k in SPEC) || values[k] === v) return;
    values[k] = v;
    try {
      localStorage.setItem(KEY, JSON.stringify({ ...values, _m: 3 }));
    } catch {
      /* not kept, still applied */
    }
    for (const f of listeners) f(k, v);
  },
  reset() {
    for (const [k, s] of Object.entries(SPEC)) settings.set(k, s.def);
  },
  /** f(key, value) on every change; returns the unsubscribe. */
  on(f) {
    listeners.add(f);
    return () => listeners.delete(f);
  },
};
