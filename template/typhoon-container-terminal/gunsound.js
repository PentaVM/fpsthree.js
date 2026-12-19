// The rifle and the fight, synthesised in Web Audio like the storm (no
// recordings): a shot is a crack of filtered noise over a low thump, with a
// ringing tail that the wet yard gives back; a shot from far away arrives
// later, duller and quieter, from where it was fired. The player's rifle
// wears a suppressor: the boom is gone, the bullet's own supersonic crack
// stays, and the action's clatter is heard. Brass rings on the concrete,
// magazines clunk, rounds whine off steel.
export function createGunSound() {
  let ctx = null, master = null, noise = null, tail = null, verb = null, echo = null;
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
    // the slapback of the container walls either side of the lanes: two
    // dull repeats a few tens of metres off, and a third from the far stacks
    echo = ctx.createGain();
    echo.gain.value = 1;
    const dull = ctx.createBiquadFilter();
    dull.type = "lowpass";
    dull.frequency.value = 2200;
    echo.connect(dull);
    [[0.085, 0.34, -0.5], [0.16, 0.24, 0.6], [0.31, 0.14, -0.2]].forEach(([dt, g, pan]) => {
      const d = ctx.createDelay(1);
      d.delayTime.value = dt;
      const gg = ctx.createGain();
      gg.gain.value = g;
      let last = gg;
      if (ctx.createStereoPanner) {
        const p = ctx.createStereoPanner();
        p.pan.value = pan;
        gg.connect(p);
        last = p;
      }
      dull.connect(d).connect(gg);
      last.connect(master);
      last.connect(tail);
    });
  }
  const chain = (pan, echoed = 0) => {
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
    if (echoed > 0) {
      const send = ctx.createGain();
      send.gain.value = echoed;
      last.connect(send).connect(echo);
    }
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
  // a struck piece of metal: a few inharmonic partials, each dying away
  const ring = (out, t, f, vol, dur, partials = [1, 2.76, 5.4, 8.93]) => {
    partials.forEach((m, i) => {
      const o = ctx.createOscillator();
      o.type = "sine";
      o.frequency.setValueAtTime(f * m * (1 + (Math.random() - 0.5) * 0.02), t);
      const g = ctx.createGain();
      g.gain.setValueAtTime(vol / (1 + i * 0.7), t);
      g.gain.exponentialRampToValueAtTime(0.0005, t + dur / (1 + i * 0.5));
      o.connect(g).connect(out);
      o.start(t);
      o.stop(t + dur + 0.02);
    });
  };
  const live = () => ctx && ctx.state === "running";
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
      if (!live()) return;
      const delay = Math.min(1.2, dist / 340);
      const t = ctx.currentTime + delay;
      const near = 1 / (1 + dist * 0.05);
      const out = chain(own ? 0 : pan, own ? 0.55 : 0.8 * near);
      const vary = 0.94 + Math.random() * 0.12; // no two shots alike
      if (own) {
        // suppressed: the bullet's supersonic crack, a cough from the cans,
        // the gas at the port, the bolt carrier's clatter and the buffer spring
        out.gain.value = 0.9;
        burst(out, t, 0.03, 8000 * vary, 3000, 0.9, 0.95, "highpass");
        burst(out, t, 0.1, 1900 * vary, 400, 0.7, 0.6);
        burst(out, t + 0.003, 0.18, 560 * vary, 100, 0.6, 0.5, "lowpass");
        burst(out, t + 0.006, 0.05, 3600, 1800, 1.5, 0.22); // gas at the ejection port
        thump(out, t, 105 * vary, 40, 0.1, 0.85);
        click(out, t + 0.026, 2400 + Math.random() * 300, 0.4, 0.018);
        click(out, t + 0.05, 1500 + Math.random() * 200, 0.32, 0.025);
        ring(out, t + 0.03, 1900 + Math.random() * 200, 0.045, 0.12);
        ring(out, t + 0.045, 620 * vary, 0.035, 0.2, [1, 1.93, 3.31]); // the buffer spring
        return;
      }
      // unsuppressed, his: a boom, the crack, and the yard rolling it back
      out.gain.value = 0.95 * near;
      const dull = 1 / (1 + dist / 60); // far shots lose their crack
      burst(out, t, 0.06, 5200 * dull * vary + 700, 900, 0.8, 0.85);
      burst(out, t, 0.24, 2400 * dull + 400, 260, 0.6, 0.85);
      burst(out, t + 0.02, 0.6, 900, 110, 0.5, 0.45, "lowpass");
      thump(out, t, 85 * vary, 34, 0.18, 0.95 * near);
      // the roll down the lanes, late and low
      burst(out, t + 0.22 + dist / 500, 0.9, 500, 90, 0.5, 0.18 * (0.4 + near), "lowpass");
    },
    /** A round that goes by close: its sonic crack, then the whiz of it passing. */
    crack(pan = 0) {
      if (!live()) return;
      const out = chain(pan, 0.3);
      out.gain.value = 0.6;
      const t = ctx.currentTime;
      burst(out, t, 0.012, 9000, 5000, 0.7, 1, "highpass");
      burst(out, t + 0.004, 0.09, 6500, 2500, 1.4, 0.7);
      // the whiz: a band of noise sweeping down as it goes by
      const side = chain(-pan * 0.6);
      side.gain.value = 0.35;
      burst(side, t + 0.01, 0.22, 3800 + Math.random() * 800, 900, 5, 0.6);
    },
    /** Cloth and kit: a step at a run, a crouch, the rifle shouldered. vol 0..1. */
    gear(vol = 0.5, pan = 0) {
      if (!live()) return;
      const out = chain(pan);
      out.gain.value = 0.32 * Math.min(1, vol);
      const t = ctx.currentTime;
      burst(out, t, 0.16, 1200, 500, 0.6, 0.45, "lowpass"); // cloth
      burst(out, t + 0.02, 0.1, 3400, 2200, 2, 0.18); // webbing
      if (Math.random() < 0.6) ring(out, t + 0.03 + Math.random() * 0.03, 2600 + Math.random() * 900, 0.04, 0.08, [1, 1.6, 2.4]); // a buckle
    },
    /** The sight raised to the eye (on) or lowered: cloth, and the cheek on the stock. */
    aim(on) {
      if (!live()) return;
      const out = chain(0.1);
      out.gain.value = 0.28;
      const t = ctx.currentTime;
      burst(out, t, on ? 0.14 : 0.1, on ? 900 : 1300, on ? 400 : 600, 0.6, 0.5, "lowpass");
      if (on) click(out, t + 0.12, 700, 0.35, 0.03);
    },
    /** The scope's flip mount swinging aside or back and latching. */
    flip() {
      if (!live()) return;
      const out = chain(0.25);
      out.gain.value = 0.5;
      const t = ctx.currentTime;
      click(out, t, 1600, 0.6, 0.02);
      burst(out, t + 0.02, 0.2, 2600, 900, 2, 0.12);
      click(out, t + 0.3, 2100, 0.9, 0.02);
      ring(out, t + 0.3, 1750, 0.05, 0.12, [1, 2.4, 4.1]);
    },
    /** Knees down (or up): kit settling, a knee pad on wet concrete. */
    crouch(down) {
      if (!live()) return;
      const out = chain(0);
      out.gain.value = 0.4;
      const t = ctx.currentTime;
      burst(out, t, 0.22, 900, 300, 0.5, 0.5, "lowpass");
      if (down) (thump(out, t + 0.12, 120, 60, 0.07, 0.5), burst(out, t + 0.12, 0.08, 1800, 700, 1, 0.25));
    },
    /** A round arriving. kind: "metal" | "ground" | "body". */
    impact(dist = 6, pan = 0, kind = "metal") {
      if (!live()) return;
      if (kind === true) kind = "body";
      if (kind === false) kind = "metal";
      const out = chain(pan);
      const t = ctx.currentTime + Math.min(0.3, dist / 900);
      out.gain.value = 0.55 / (1 + dist * 0.1);
      if (kind === "body") {
        burst(out, t, 0.1, 380, 140, 1.2, 0.9);
        thump(out, t, 110, 55, 0.09, 0.9);
      } else if (kind === "ground") {
        burst(out, t, 0.09, 1400, 300, 0.8, 0.8);
        burst(out, t + 0.01, 0.2, 3000, 1500, 0.5, 0.25, "highpass"); // the splash
        thump(out, t, 80, 40, 0.06, 0.5);
      } else {
        // a container's steel wall: a sharp hit and the panel ringing
        burst(out, t, 0.05, 4200, 1800, 2.5, 0.9);
        ring(out, t, 380 + Math.random() * 160, 0.22, 0.5, [1, 1.58, 2.31, 3.9]);
      }
    },
    /** A round glancing off steel and whining away. */
    ricochet(pan = 0, dist = 10) {
      if (!live()) return;
      const out = chain(pan);
      out.gain.value = 0.35 / (1 + dist * 0.08);
      const t = ctx.currentTime + 0.02;
      const o = ctx.createOscillator();
      o.type = "sawtooth";
      const f0 = 2600 + Math.random() * 1400;
      o.frequency.setValueAtTime(f0, t);
      o.frequency.exponentialRampToValueAtTime(f0 * 0.35, t + 0.45);
      const f = ctx.createBiquadFilter();
      f.type = "bandpass";
      f.Q.value = 6;
      f.frequency.setValueAtTime(f0, t);
      f.frequency.exponentialRampToValueAtTime(f0 * 0.35, t + 0.45);
      const g = ctx.createGain();
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(0.5, t + 0.03);
      g.gain.exponentialRampToValueAtTime(0.0005, t + 0.45);
      o.connect(f).connect(g).connect(out);
      o.start(t);
      o.stop(t + 0.5);
    },
    /** Brass on the ground: vol 0..1 (how hard), wet: duller on the soaked concrete. */
    tink(vol = 1, pan = 0, dist = 1) {
      if (!live()) return;
      const out = chain(pan);
      out.gain.value = Math.min(1, vol) * 0.3 / (1 + dist * 0.3);
      const t = ctx.currentTime;
      ring(out, t, 3100 + Math.random() * 900, 0.5, 0.18 + Math.random() * 0.1, [1, 1.47, 2.09, 2.97]);
      click(out, t, 5000, 0.4, 0.012);
    },
    /** A magazine hitting the ground. */
    clunk(vol = 1, pan = 0) {
      if (!live()) return;
      const out = chain(pan);
      out.gain.value = Math.min(1, vol) * 0.6;
      const t = ctx.currentTime;
      thump(out, t, 160, 70, 0.08, 0.8);
      burst(out, t, 0.08, 1600, 500, 1.5, 0.7);
      ring(out, t + 0.005, 900 + Math.random() * 200, 0.06, 0.15, [1, 2.2, 3.7]);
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
      const t = ctx.currentTime;
      out.gain.value = kill ? 0.5 : 0.32;
      // a dry tick for a hit; a kill adds a low knock and a short bright ring
      click(out, t, 2600, 0.9, 0.025);
      click(out, t + 0.012, 1800, 0.6, 0.03);
      if (kill) (thump(out, t + 0.01, 140, 60, 0.12, 0.8), ring(out, t + 0.02, 1320, 0.08, 0.25, [1, 2, 3.01]));
    },
    /** The reload's sounds, each at its moment in the hands' motion (viewmodel.js). */
    reload(step) {
      if (!live()) return;
      const out = chain(0.2);
      out.gain.value = 0.6;
      const t = ctx.currentTime;
      switch (step) {
        case "release": // the mag catch, the magazine sliding out
          click(out, t, 1200, 0.9, 0.03);
          burst(out, t + 0.02, 0.14, 2200, 800, 1.2, 0.35);
          break;
        case "pouch": // the hand in the vest: cloth and the new magazine coming out
          burst(out, t, 0.25, 900, 300, 0.5, 0.35, "lowpass");
          burst(out, t + 0.12, 0.12, 2000, 900, 1, 0.25);
          break;
        case "seat": // in, home, the catch snapping over
          burst(out, t, 0.06, 1600, 600, 1.4, 0.6);
          click(out, t + 0.05, 1300, 1, 0.03);
          click(out, t + 0.08, 700, 0.9, 0.05);
          ring(out, t + 0.05, 1450, 0.05, 0.1);
          break;
        case "slap": // the bolt slamming home
          click(out, t, 900, 0.8, 0.02);
          click(out, t + 0.02, 1900, 1, 0.03);
          thump(out, t + 0.02, 180, 80, 0.06, 0.6);
          ring(out, t + 0.02, 2100, 0.07, 0.15);
          break;
        // (the old steps, for anything that still calls them)
        case "out":
          click(out, t, 900, 0.9, 0.04), burst(out, t + 0.03, 0.12, 300, 120, 1, 0.5, "lowpass");
          break;
        case "in":
          click(out, t, 1300, 1, 0.03), click(out, t + 0.04, 700, 0.9, 0.05);
          break;
        case "done":
          click(out, t, 1800, 0.7, 0.025), click(out, t + 0.06, 1100, 0.8, 0.04);
          break;
      }
    },
    empty() {
      if (!ctx || ctx.state !== "running") return;
      const out = chain(0);
      out.gain.value = 0.5;
      click(out, ctx.currentTime, 1700, 0.8, 0.03);
    },
  };
}
