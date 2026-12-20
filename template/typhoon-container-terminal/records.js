// The best of every game played on this device (localStorage): the wave
// reached, the kills, the head shots, the accuracy (over 30 rounds or more)
// and the time alive. save() returns the game's line with what it beat.
const KEY = "tifon.records.v1";
const load = () => {
  try {
    return JSON.parse(localStorage.getItem(KEY)) || {};
  } catch {
    return {};
  }
};
export const records = {
  get all() {
    return load();
  },
  /** game: { wave, kills, headshots, shots, hits, time } → { game, best, beat: Set of keys } */
  save(game) {
    const best = load();
    const acc = game.shots >= 30 ? Math.round((game.hits / game.shots) * 100) : null;
    const now = { wave: game.wave, kills: game.kills, headshots: game.headshots, acc, time: Math.round(game.time) };
    const beat = new Set();
    const first = !best.games;
    for (const k of Object.keys(now)) {
      if (now[k] == null) continue;
      if (best[k] == null || now[k] > best[k]) {
        if (!first && now[k] > 0) beat.add(k);
        best[k] = now[k];
      }
    }
    best.games = (best.games || 0) + 1;
    try {
      localStorage.setItem(KEY, JSON.stringify(best));
    } catch {
      /* private mode: nothing kept */
    }
    return { game: now, best, beat };
  },
};
