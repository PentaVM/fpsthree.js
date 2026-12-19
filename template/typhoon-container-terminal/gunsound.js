// The rifle and the fight, synthesised in Web Audio like the storm (no
// recordings): a shot is a crack of filtered noise over a low thump, with a
// ringing tail that the wet yard gives back; a shot from far away arrives
// later, duller and quieter, from where it was fired.
export function createGunSound() {
  let ctx = null, master = null, noise = null, tail = null, verb = null;
  let muted = false;
  function build() {
    ctx = new (window.AudioContext || window.webkitAudioContext)();
    master = ctx.createGain();
    master.gain.value = muted ? 0 : 0.9;
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -14;
    comp.ratio.value = 6;
    master.connect(comp).connect(ctx.destination);
    const len = Math.floor(ctx.sampleRate * 1.2);
    noise = ctx.createBuffer(1, len, ctx.sampleRate);
    const d = noise.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    // a short synthetic room: the stacks and the wet ground, a decaying noise
    const ir = ctx.createBuffer(2, Math.floor(ctx.sampleRate * 1.6), ctx.sampleRate);
    for (let c = 0; c < 2; c++) {
      const a = ir.getChannelData(c);
      for (let i = 0; i < a.length; i++) a[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / a.length, 3.2) * (i < 900 ? 0.4 : 1);
    }
    verb = ctx.createConvolver();
    verb.buffer = ir;
    const vg = ctx.createGain();
    vg.gain.value = 0.55;
    verb.connect(vg).connect(master);
    tail = ctx.createGain();
    tail.gain.value = 1;
    tail.connect(verb);
  }
  const chain = (pan) => {
    const g = ctx.createGain();
    let last = g;
    if (ctx.createStereoPanner) {
      const p = ctx.createStereoPanner();
      p.pan.value = Math.max(-1, Math.min(1, pan));
      g.connect(p);
      last = p;
    }
    last.connect(master);
    last.connect(tail);
    return g;
  };
  const burst = (out, t, dur, f0, f1, q, vol, type = "bandpass") => {
    const s = ctx.createBufferSource();
    s.buffer = noise;
    s.loop = true;
    const f = ctx.createBiquadFilter();
    f.type = type;
    f.Q.value = q;
    f.frequency.setValueAtTime(f0, t);
    f.frequency.exponentialRampToValueAtTime(Math.max(40, f1), t + dur);
    const g = ctx.createGain();
    g.gain.setValueAtTime(vol, t);
    g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    s.connect(f).connect(g).connect(out);
    s.start(t, Math.random() * 0.5);
    s.stop(t + dur + 0.05);
  };
  const thump = (out, t, f0, f1, dur, vol) => {
    const o = ctx.createOscillator();
    o.type = "sine";
    o.frequency.setValueAtTime(f0, t);
    o.frequency.exponentialRampToValueAtTime(f1, t + dur);
    const g = ctx.createGain();
    g.gain.setValueAtTime(vol, t);
    g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    o.connect(g).connect(out);
    o.start(t);
    o.stop(t + dur + 0.02);
  };
  const click = (out, t, f, vol = 0.3, dur = 0.03) => burst(out, t, dur, f, f * 0.6, 4, vol);
  return {
    get started() {
      return !!ctx;
    },
    start() {
      if (!ctx) build();
      if (ctx.state === "suspended") ctx.resume();
    },
    setMuted(v) {
      muted = v;
      if (master) master.gain.setTargetAtTime(v ? 0 : 0.9, ctx.currentTime, 0.05);
    },
    /** A rifle shot. dist in metres (0 = the player's own), pan -1..1. */
    shot(dist = 0, pan = 0, own = false) {
      if (!ctx || ctx.state !== "running") return;
      const delay = Math.min(1.2, dist / 340);
      const t = ctx.currentTime + delay;
      const near = 1 / (1 + dist * 0.05);
      const out = chain(own ? 0 : pan);
      out.gain.value = own ? 1 : 0.9 * near;
      const dull = 1 / (1 + dist / 60); // far shots lose their crack
      burst(out, t, 0.06, 5200 * dull + 700, 900, 0.8, 1.0 * (own ? 1 : 0.8));
      burst(out, t, 0.22, 2400 * dull + 400, 260, 0.6, 0.8);
      burst(out, t + 0.02, 0.5, 900, 120, 0.5, 0.35, "lowpass");
      thump(out, t, own ? 120 : 90, 38, 0.14, own ? 1.2 : 0.8 * near);
    },
    /** A round that goes by close. */
    crack(pan = 0) {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(pan);
      out.gain.value = 0.5;
      burst(out, ctx.currentTime, 0.09, 6500, 2500, 1.4, 0.7);
    },
    impact(dist = 6, pan = 0, flesh = false) {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(pan);
      out.gain.value = 0.5 / (1 + dist * 0.12);
      if (flesh) {
        burst(out, ctx.currentTime, 0.1, 380, 140, 1.2, 0.9);
        thump(out, ctx.currentTime, 110, 55, 0.09, 0.9);
      } else burst(out, ctx.currentTime, 0.07, 3600, 1500, 3, 0.8);
    },
    hurt() {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(0);
      out.gain.value = 0.8;
      thump(out, ctx.currentTime, 90, 45, 0.18, 1.1);
      burst(out, ctx.currentTime, 0.18, 700, 200, 0.7, 0.5, "lowpass");
    },
    hitConfirm(kill) {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(0);
      out.gain.value = kill ? 0.5 : 0.3;
      click(out, ctx.currentTime, kill ? 1500 : 2300, 0.9, 0.05);
    },
    reload(step) {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(0.2);
      out.gain.value = 0.55;
      const t = ctx.currentTime;
      if (step === "out") (click(out, t, 900, 0.9, 0.04), burst(out, t + 0.03, 0.12, 300, 120, 1, 0.5, "lowpass"));
      if (step === "in") (click(out, t, 1300, 1, 0.03), click(out, t + 0.04, 700, 0.9, 0.05));
      if (step === "done") (click(out, t, 1800, 0.7, 0.025), click(out, t + 0.06, 1100, 0.8, 0.04));
    },
    empty() {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(0);
      out.gain.value = 0.5;
      click(out, ctx.currentTime, 1700, 0.8, 0.03);
    },
  };
}
