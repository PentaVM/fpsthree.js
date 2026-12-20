// Challenges and what they unlock (M12): rifle camouflages and hip reticles.
// Progress adds up over every game on this device (localStorage); game.js
// reports what happens, the menu (menu.js) lists the challenges and lets you
// pick what you have won, the HUD and the rifle wear it (hud.js, rifle.js).

const KEY = "tifon.progress.v1";

/** Rifle finishes: three colours for the blotches (linear-ish sRGB hex), and how metallic. */
export const CAMOS = {
  none: { name: "Pavonado (de serie)" },
  storm: { name: "Tormenta", cols: [0x8a8d90, 0x55585b, 0x26282a], metal: 0 },
  rust: { name: "Óxido", cols: [0x8a4a2a, 0xb07040, 0x3a2414], metal: 0 },
  navy: { name: "Naval", cols: [0x3a5a80, 0x7090b8, 0x1c2840], metal: 0 },
  sand: { name: "Arena", cols: [0xd0b88e, 0x9a8460, 0x6a5a40], metal: 0 },
  typhoon: { name: "Tifón", cols: [0x8a1c1c, 0x1a1a1a, 0xc04a34], metal: 0 },
  gold: { name: "Oro", cols: [0xc9a13b, 0xe3c56a, 0x8d6d22], metal: 0.85 },
};
/** Hip reticles: the class the HUD puts on it. */
export const RETICLES = {
  cross: { name: "Cruz (de serie)" },
  dot: { name: "Punto" },
  ring: { name: "Círculo" },
  fine: { name: "Cruz fina" },
  chevron: { name: "Ángulos" },
};

/** stat: what counts; n: how many; once: within one game (else over all of them). */
export const CHALLENGES = [
  { id: "kills25", name: "Primeras bajas", text: "Abate 25 enemigos", stat: "kills", n: 25, reward: ["camo", "storm"] },
  { id: "heads15", name: "Ojo de halcón", text: "15 bajas de un tiro a la cabeza", stat: "headshots", n: 15, reward: ["reticle", "dot"] },
  { id: "nades5", name: "Granadero", text: "5 bajas con granada", stat: "nadeKills", n: 5, reward: ["camo", "rust"] },
  { id: "wall3", name: "Atravesador", text: "3 bajas a través de un contenedor", stat: "wallbangs", n: 3, reward: ["camo", "navy"] },
  { id: "lights3", name: "Apagón", text: "Apaga 3 reflectores a tiros", stat: "lightsOut", n: 3, reward: ["reticle", "ring"] },
  { id: "slide3", name: "En plancha", text: "3 bajas deslizándote", stat: "slideKills", n: 3, reward: ["camo", "sand"] },
  { id: "wave5", name: "Superviviente", text: "Llega a la oleada 5 en una partida", stat: "wave", n: 5, once: true, reward: ["camo", "typhoon"] },
  { id: "acc", name: "Tirador", text: "Termina una partida con 10+ bajas y 45 % de precisión", stat: "accGames", n: 1, reward: ["reticle", "fine"] },
  { id: "doors", name: "A cubierto", text: "Abate a 5 enemigos desde dentro de un contenedor", stat: "boxKills", n: 5, reward: ["reticle", "chevron"] },
  { id: "kills150", name: "Leyenda del puerto", text: "Abate 150 enemigos", stat: "kills", n: 150, reward: ["camo", "gold"] },
];

const load = () => {
  try {
    const p = JSON.parse(localStorage.getItem(KEY)) || {};
    return { stats: p.stats || {}, done: p.done || [] };
  } catch {
    return { stats: {}, done: [] };
  }
};
let P = load();
const save = () => {
  try {
    localStorage.setItem(KEY, JSON.stringify(P));
  } catch {
    /* private mode: kept for this visit only */
  }
};

function check() {
  const won = [];
  for (const c of CHALLENGES) {
    if (P.done.includes(c.id)) continue;
    if ((P.stats[c.stat] || 0) >= c.n) (P.done.push(c.id), won.push(c));
  }
  if (won.length) save();
  return won;
}

export const progress = {
  /** Over every game: add n to a stat. Returns the challenges this completed. */
  add(stat, n = 1) {
    if (!n) return [];
    P.stats[stat] = (P.stats[stat] || 0) + n;
    save();
    return check();
  },
  /** The best of a stat in one game (the wave reached). */
  best(stat, v) {
    if (v <= (P.stats[stat] || 0)) return [];
    P.stats[stat] = v;
    save();
    return check();
  },
  /** How far along a challenge is: { have, n, done }. */
  of(c) {
    return { have: Math.min(c.n, P.stats[c.stat] || 0), n: c.n, done: P.done.includes(c.id) };
  },
  /** Is a camo or reticle won? (the ones of series always) */
  unlocked(kind, id) {
    if ((kind === "camo" && id === "none") || (kind === "reticle" && id === "cross")) return true;
    return CHALLENGES.some((c) => P.done.includes(c.id) && c.reward[0] === kind && c.reward[1] === id);
  },
  rewardName(c) {
    const [kind, id] = c.reward;
    return (kind === "camo" ? "Camuflaje " : "Retícula ") + (kind === "camo" ? CAMOS : RETICLES)[id].name;
  },
  get count() {
    return P.done.length;
  },
};
