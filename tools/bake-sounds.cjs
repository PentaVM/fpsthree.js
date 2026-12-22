// Records the web game's synthesised sounds (gunsound.js, sound.js: Web Audio,
// no recordings) to WAV files for Godot: each call is played into an
// OfflineAudioContext standing in for the AudioContext, and rendered.
// Writes godot/sounds/<name>.wav (mono for what Godot places in 3D, stereo for
// the storm's bed). Run with the dev server on :5180:  node tools/bake-sounds.cjs
const { chromium } = require("playwright");
const fs = require("fs"), path = require("path");
const OUT = path.join(__dirname, "..", "godot", "sounds");
// name: [module, call, seconds, channels]
const SOUNDS = {
  own_shot1: ["gun", "shot(0, 0, true)", 1.4, 1],
  own_shot2: ["gun", "shot(0, 0, true)", 1.4, 1],
  own_shot3: ["gun", "shot(0, 0, true)", 1.4, 1],
  enemy_near1: ["gun", "shot(8, 0, false)", 2.2, 1],
  enemy_near2: ["gun", "shot(8, 0, false)", 2.2, 1],
  enemy_mid: ["gun", "shot(30, 0, false)", 2.6, 1],
  enemy_far: ["gun", "shot(70, 0, false)", 3.0, 1],
  ricochet1: ["gun", "ricochet(0, 6)", 1.2, 1],
  ricochet2: ["gun", "ricochet(0, 6)", 1.2, 1],
  impact_metal: ["gun", "impact(6, 0, 'metal')", 0.8, 1],
  impact_ground: ["gun", "impact(6, 0, 'ground')", 0.8, 1],
  hurt: ["gun", "hurt()", 0.8, 1],
  hit: ["gun", "hitConfirm(false, false)", 0.5, 1],
  hit_head: ["gun", "hitConfirm(false, true)", 0.5, 1],
  kill: ["gun", "hitConfirm(true, false)", 0.7, 1],
  reload_release: ["gun", "reload('release')", 0.8, 1],
  reload_pouch: ["gun", "reload('pouch')", 0.8, 1],
  reload_seat: ["gun", "reload('seat')", 0.8, 1],
  empty: ["gun", "empty()", 0.5, 1],
  aim_on: ["gun", "aim(true)", 0.5, 1],
  aim_off: ["gun", "aim(false)", 0.5, 1],
  crouch_down: ["gun", "crouch(true)", 0.6, 1],
  crouch_up: ["gun", "crouch(false)", 0.6, 1],
  gear: ["gun", "gear(0.7, 0)", 0.5, 1],
  tink: ["gun", "tink(1, 0, 1)", 0.6, 1],
  clunk: ["gun", "clunk(1, 0)", 0.6, 1],
  callout: ["gun", "callout(20, 0, 'contact')", 1.6, 1],
  storm: ["storm", "", 12, 2],
  pin: ["gun", "pin()", 0.8, 1],
  bounce_ground: ["gun", "bounce(1, 2, 0, false)", 0.6, 1],
  bounce_metal: ["gun", "bounce(1, 2, 0, true)", 0.8, 1],
  explosion_near: ["gun", "explosion(6, 0)", 4.5, 1],
  explosion_far: ["gun", "explosion(45, 0)", 5, 1],
  lamp_out: ["gun", "lampOut(12, 0)", 2.4, 1],
  door_open: ["gun", "door(true, 1.5, 0)", 1.8, 1],
  door_close: ["gun", "door(false, 1.5, 0)", 1.8, 1],
  smoke_hiss: ["gun", "smokeHiss(3, 0, 9)", 9.6, 1],
  crack1: ["gun", "crack(0)", 0.5, 1],
  crack2: ["gun", "crack(0)", 0.5, 1],
  crack3: ["gun", "crack(0)", 0.5, 1],
  flip: ["gun", "flip()", 0.5, 1],
  call_contact: ["gun", "callout(8, 0, 'contact')", 1.6, 1],
  call_moving: ["gun", "callout(8, 0, 'moving')", 1.6, 1],
  call_down: ["gun", "callout(8, 0, 'down')", 1.6, 1],
  call_hurt: ["gun", "callout(8, 0, 'hurt')", 1.6, 1],
  impact_body1: ["gun", "impact(5, 0, 'body')", 0.6, 1],
  impact_body2: ["gun", "impact(5, 0, 'body')", 0.6, 1],
  impact_metal2: ["gun", "impact(5, 0, 'metal')", 0.8, 1],
  impact_metal3: ["gun", "impact(5, 0, 'metal')", 0.8, 1],
  reload_slap: ["gun", "reload('slap')", 0.6, 1],
  reload_shell: ["gun", "reload('shell')", 0.6, 1],
  reload_pumpBack: ["gun", "reload('pumpBack')", 0.6, 1],
  reload_pumpFwd: ["gun", "reload('pumpFwd')", 0.6, 1],
  reload_draw: ["gun", "reload('draw')", 0.7, 1],
};
// each gun's own shot (weapons.js "sound"), three takes
const W = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "godot", "data", "weapons.json"), "utf8"));
for (const id of W.order) {
  const snd = W.weapons[id].def.sound;
  if (snd.kind !== "suppressed") for (const k of [1, 2]) SOUNDS[`shot_${id}${k}`] = ["gun", `ownShot(${JSON.stringify(snd)})`, 2.4, 1];
}
// node tools/bake-sounds.cjs [regex]: only the names that match
const ONLY = process.argv[2] ? new RegExp(process.argv[2]) : null;
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  p.on("pageerror", (e) => console.log("PE", e.message));
  await p.goto("http://127.0.0.1:5180/template/typhoon-container-terminal/_char.html");
  await p.waitForFunction(() => window.__sim, null, { timeout: 240000 });
  fs.mkdirSync(OUT, { recursive: true });
  for (const [name, [mod, call, secs, ch]] of Object.entries(SOUNDS)) {
    if (ONLY && !ONLY.test(name)) continue;
    const b64 = await p.evaluate(async ({ mod, call, secs, ch }) => {
      const base = "/template/typhoon-container-terminal/";
      const RATE = 44100;
      let off = null;
      const Real = window.AudioContext;
      window.AudioContext = function () {
        off = new OfflineAudioContext(2, Math.floor(RATE * secs), RATE);
        off.resume = () => Promise.resolve();
        Object.defineProperty(off, "state", { get: () => "running" });
        return off;
      };
      try {
        if (mod === "gun") {
          const { createGunSound } = await import(base + "gunsound.js");
          const g = createGunSound();
          g.start();
          // eslint-disable-next-line no-new-func
          new Function("g", "g." + call)(g);
        } else {
          const { createSound } = await import(base + "sound.js");
          let s = 7;
          const rand = () => ((s = (s * 16807) % 2147483647) / 2147483647);
          const snd = createSound({ storm: 1, rand });
          snd.start();
        }
      } finally {
        window.AudioContext = Real;
      }
      const buf = await off.startRendering();
      // 16-bit PCM WAV
      const n = buf.length, chans = ch;
      const data = new DataView(new ArrayBuffer(44 + n * 2 * chans));
      const w = (o, s) => { for (let i = 0; i < s.length; i++) data.setUint8(o + i, s.charCodeAt(i)); };
      w(0, "RIFF"); data.setUint32(4, 36 + n * 2 * chans, true); w(8, "WAVEfmt ");
      data.setUint32(16, 16, true); data.setUint16(20, 1, true); data.setUint16(22, chans, true);
      data.setUint32(24, RATE, true); data.setUint32(28, RATE * 2 * chans, true); data.setUint16(32, 2 * chans, true); data.setUint16(34, 16, true);
      w(36, "data"); data.setUint32(40, n * 2 * chans, true);
      const L = buf.getChannelData(0), R = buf.getChannelData(1);
      let peak = 0;
      for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(L[i]), Math.abs(R[i]));
      for (let i = 0; i < n; i++) {
        if (chans === 1) data.setInt16(44 + i * 2, Math.max(-1, Math.min(1, (L[i] + R[i]) * 0.5)) * 32767, true);
        else { data.setInt16(44 + i * 4, Math.max(-1, Math.min(1, L[i])) * 32767, true); data.setInt16(46 + i * 4, Math.max(-1, Math.min(1, R[i])) * 32767, true); }
      }
      const u8 = new Uint8Array(data.buffer);
      let bs = "";
      for (let i = 0; i < u8.length; i += 0x8000) bs += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
      return [btoa(bs), peak];
    }, { mod, call, secs, ch });
    fs.writeFileSync(path.join(OUT, name + ".wav"), Buffer.from(b64[0], "base64"));
    console.log(name, "peak", b64[1].toFixed(3));
  }
  await b.close();
})();
