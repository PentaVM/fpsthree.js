#!/usr/bin/env python3
"""The sounds the web game never had, made from their physics (numpy, no recordings):
wet footsteps, bodies and loose things falling, thunder, a container's groan in the wind,
the room's tail for a shot, a heartbeat. Writes godot/sounds/<name>.wav (mono, 44.1 kHz)."""
import numpy as np, wave, os
SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot", "sounds")
rng = np.random.default_rng(11)

def T(s): return np.arange(int(SR * s)) / SR
def noise(s): return rng.standard_normal(int(SR * s))
def band(x, lo, hi, soft=0.25):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (np.maximum(lo, 1) / np.maximum(f, 1)) ** (2 / soft)) * 1 / (1 + (np.maximum(f, 1) / hi) ** (2 / soft))
    return np.fft.irfft(X * g, len(x))
def env(t, a, d): return np.minimum(1, t / max(a, 1e-5)) * np.exp(-np.maximum(0, t - a) / d)
def modes(t, freqs, decays, amps): return sum(a * np.sin(2 * np.pi * f * t + rng.random() * 6.28) * np.exp(-t / d) for f, d, a in zip(freqs, decays, amps))
def add(y, x, at, k=1.0):
    i = int(at * SR); n = min(len(x), len(y) - i)
    if n > 0: y[i:i + n] += x[:n] * k
def room(x, wet=0.25, dec=0.5, n=26, spread=0.12):
    y = np.concatenate([x, np.zeros(int(SR * dec))]); o = y.copy()
    for _ in range(n):
        d = rng.random() ** 1.5 * spread + 0.008; add(o, band(x, 80, 5200 * np.exp(-d * 6)), d, wet * np.exp(-d / (dec * .35)) * (1 if rng.random() < .5 else -1) * .5)
    return o
def save(name, y, peak=0.8):
    n = int(SR * 0.004); y = y.copy(); y[-n:] *= np.linspace(1, 0, n)
    y = np.tanh(y / np.max(np.abs(y)) * 1.15) / np.tanh(1.15) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype(np.int16).tobytes())
    print(name, round(len(y) / SR, 2))

# a boot on soaked concrete: heel, the sole rolling, water pressed out and falling back
for k in range(1, 7):
    y = np.zeros(int(SR * 0.42)); t = T(0.42)
    y += band(noise(.42), 60, 260) * env(t, .002, .028) * 3.2
    y += band(noise(.42), 900, 5200) * env(t, .003, .02) * .35
    roll = .055 + rng.random() * .03
    x = band(noise(.3), 300, 2600) * env(T(.3), .012, .045) * .7; add(y, x, roll)
    for _ in range(14 + int(rng.random() * 12)):  # drops: short chirps rising as the bubble closes
        at = .02 + rng.random() ** 1.6 * .3; d = .006 + rng.random() * .012; tt = T(d * 5); f0 = 900 + rng.random() * 3200
        add(y, np.sin(2 * np.pi * (f0 * tt + f0 * 2.2 * tt * tt / (d * 5))) * np.exp(-tt / d), at, .05 + rng.random() * .1)
    x = band(noise(.34), 1800, 9000) * env(T(.34), .03, .07) * .35; add(y, x, .03)
    save(f"step{k}", y, .55)
# running: a harder landing and a real splash
for k in range(1, 5):
    y = np.zeros(int(SR * 0.5)); t = T(.5)
    y += band(noise(.5), 50, 220) * env(t, .002, .035) * 4.2 + band(noise(.5), 700, 4200) * env(t, .002, .03) * .6
    add(y, band(noise(.42), 1500, 10000) * env(T(.42), .02, .09), .02, .75)
    for _ in range(34):
        at = .02 + rng.random() ** 1.5 * .4; d = .004 + rng.random() * .012; tt = T(d * 5); f0 = 1000 + rng.random() * 4200
        add(y, np.sin(2 * np.pi * (f0 * tt + f0 * 2 * tt * tt / (d * 5))) * np.exp(-tt / d), at, .06 + rng.random() * .12)
    save(f"run_step{k}", y, .7)
# the web gear on the move
for k in (1, 2):
    y = np.zeros(int(SR * .5))
    for _ in range(5): add(y, band(noise(.12), 500, 3800) * env(T(.12), .02, .03), rng.random() * .3, .5 + rng.random())
    for _ in range(3): add(y, modes(T(.1), [2300 + rng.random() * 900, 4100 + rng.random() * 900], [.012, .008], [1, .6]), rng.random() * .3, .12)
    save(f"rattle{k}", y, .3)
# a man going down: the thud of the trunk, limbs after, cloth, plates, wet ground
for k in (1, 2, 3):
    y = np.zeros(int(SR * .9)); t = T(.9)
    y += band(noise(.9), 35, 150) * env(t, .004, .07) * 6 + np.sin(2 * np.pi * (62 * t - 30 * t * t)) * env(t, .003, .08) * 1.2
    y += band(noise(.9), 300, 2400) * env(t, .006, .05) * .7
    add(y, band(noise(.5), 45, 230) * env(T(.5), .004, .045), .13 + rng.random() * .08, 3.0)
    add(y, band(noise(.5), 60, 300) * env(T(.5), .004, .035), .24 + rng.random() * .1, 1.8)
    add(y, band(noise(.6), 1400, 8000) * env(T(.6), .03, .12), .02, .45)
    for _ in range(4): add(y, modes(T(.15), [1700 + rng.random() * 1800, 3900], [.02, .012], [1, .5]), .05 + rng.random() * .3, .12)
    save(f"body_fall{k}", y, .85)
# a rifle on concrete: aluminium and steel, a few knocks
for k in (1, 2):
    y = np.zeros(int(SR * .9)); at = 0
    for j in range(4):
        a = .9 ** j * (1 if j == 0 else .3 + rng.random() * .5); s = rng.random() * .15 + .92
        x = modes(T(.4), np.array([310, 742, 1180, 1890, 2660, 3920, 5200]) * s, [.05, .045, .05, .06, .04, .03, .02], [1.2, 1, .8, .6, .5, .35, .2]) + band(noise(.4), 400, 6000) * env(T(.4), .001, .012) * 1.6
        add(y, x, at, a); at += .07 + rng.random() * .12
    save(f"gun_drop{k}", y, .75)
for k in (1, 2):
    y = np.zeros(int(SR * .5)); at = 0
    for j in range(3):
        s = .9 + rng.random() * .25
        add(y, modes(T(.2), np.array([820, 1650, 2540, 4100]) * s, [.02, .018, .014, .01], [1, .8, .5, .3]) + band(noise(.2), 700, 7000) * env(T(.2), .001, .008), at, .8 ** j)
        at += .05 + rng.random() * .07
    save(f"mag_drop{k}", y, .6)
# an empty drum, a crate
for k in (1, 2):
    s = .93 + rng.random() * .14; t = T(1.5)
    y = modes(t, np.array([88, 146, 213, 334, 482, 655, 910, 1270]) * s, [.45, .4, .36, .28, .22, .16, .1, .07], [1.6, 1.5, 1.2, 1, .8, .6, .45, .3]) + band(noise(1.5), 200, 3500) * env(t, .001, .02) * 1.6
    save(f"drum{k}", y, .85)
    t = T(.4); y = modes(t, np.array([165, 290, 430, 690, 980]) * s, [.05, .04, .035, .02, .015], [1.4, 1.2, 1, .6, .4]) + band(noise(.4), 200, 3000) * env(t, .001, .02) * 1.4
    save(f"crate{k}", y, .75)
# thunder: a branching channel heard from its near end to its far one
for k, (near, dur) in enumerate([(1.0, 9), (.45, 11), (.1, 13)], 1):
    n = int(SR * dur); y = np.zeros(n); at = .02
    for j in range(int(26 + 20 * near)):
        d = .15 + rng.random() * .9; lo = 22 + rng.random() * 25; hi = 90 + 900 * near * rng.random() * np.exp(-at / 2.5) + 60
        x = band(noise(d * 4), lo, hi) * env(T(d * 4), .01 + (1 - near) * .25 * rng.random(), d)[:len(noise(0)) or None] if False else band(rng.standard_normal(int(SR * d * 4)), lo, hi) * env(np.arange(int(SR * d * 4)) / SR, .008 + (1 - near) * .3 * rng.random(), d)
        add(y, x / (np.max(np.abs(x)) + 1e-9), at, (.35 + .65 * rng.random()) * np.exp(-at / (dur * .32)))
        at += rng.random() ** 2 * dur * .06 + .02
    if near > .6:  # the crack of the nearest branch
        for j in range(9): add(y, band(noise(.3), 300, 7000) * env(T(.3), .0008, .02 + rng.random() * .03), .0 + rng.random() * .22, .55 * rng.random() + .15)
    y *= np.linspace(1, 0, n) ** .6
    save(f"thunder{k}", y, .95)
# stacked steel working in the gusts
for k in (1, 2, 3):
    t = T(3.2); y = np.zeros(len(t)); f = 46 + rng.random() * 30
    fm = f * (1 + .05 * np.sin(2 * np.pi * (.7 + rng.random()) * t) + .03 * np.interp(t, np.linspace(0, 3.2, 24), rng.standard_normal(24)))
    ph = 2 * np.pi * np.cumsum(fm) / SR
    stick = np.clip(np.interp(t, np.linspace(0, 3.2, 90), rng.random(90)) * 1.8 - .7, 0, 1)
    for h, a in [(1, 1), (2, .8), (3.02, .7), (4.97, .5), (7.1, .32), (11.3, .15)]: y += a * np.sin(ph * h) * stick
    y *= np.sin(np.pi * t / 3.2) ** 1.4
    save(f"creak{k}", room(y, .5, 1.2), .5)
for k in (1, 2):  # a lashing bar or a loose door knocking a box far off
    t = T(2.0); s = .9 + rng.random() * .2
    y = modes(t, np.array([58, 97, 141, 226, 317, 463, 701]) * s, [.7, .6, .5, .35, .25, .15, .1], [1.6, 1.4, 1.1, .8, .6, .4, .3]) + band(noise(2), 100, 1600) * env(t, .002, .03) * 1.5
    save(f"boom{k}", room(y, .6, 1.4, 40, .3), .6)
# the yard's answer to an unsuppressed shot: slapback off the stacks
y = np.zeros(int(SR * 1.9))
for _ in range(70):
    d = .03 + rng.random() ** 1.7 * 1.2; x = band(noise(.25), 90, 3200 * np.exp(-d * 1.8) + 200) * env(T(.25), .002, .03 + d * .05)
    add(y, x, d, np.exp(-d / .33) * (.4 + rng.random()))
save("tail_yard", y, .6)
y = np.zeros(int(SR * .8))  # the heart when hurt
for at, a in ((0, 1), (.19, .65)): add(y, np.sin(2 * np.pi * (58 * T(.25) - 60 * T(.25) ** 2)) * env(T(.25), .008, .045), at, a)
save("heart", y, .8)
# a round into flesh is the web's; a slide on wet concrete is ours
t = T(.9); save("slide", band(noise(.9), 500, 7000) * np.minimum(1, t / .04) * np.exp(-np.maximum(0, t - .25) / .2) + band(noise(.9), 60, 300) * env(t, .01, .1) * 2, .6)
t = T(.5); save("whoosh", band(noise(.5), 250, 1800) * np.exp(-((t - .16) / .07) ** 2), .5)
t = T(.05); save("ui", modes(t, [1900, 2850], [.008, .006], [1, .5]), .35)
t = T(.9); y = np.zeros(len(t))
for i, f in enumerate((523, 784, 1047)): add(y, modes(T(.6), [f, f * 2, f * 3.01], [.16, .1, .06], [1, .35, .12]), i * .09)
save("unlock", y, .45)
# the vest's plates: a round stopped (ceramic under cloth), one giving way, one pushed home
for k in (1, 2, 3):
    t = T(.28); y = band(noise(.28), 90, 420) * env(t, .001, .03) * 2.6 + band(noise(.28), 1800, 7500) * env(t, .0005, .007) * .9
    y += modes(t, np.array([1130, 1720, 2640, 3900]) * (.94 + rng.random() * .12), [.02, .014, .01, .006], [.5, .4, .3, .2]); save(f"plate_hit{k}", y, .7)
t = T(.6); y = band(noise(.6), 70, 380) * env(t, .001, .05) * 3.0 + band(noise(.6), 1500, 9000) * env(t, .0005, .012) * 1.5
for _ in range(26):
    f = 1500 + rng.random() * 4800; add(y, modes(T(.08), [f, f * 1.51], [.009, .006], [1, .6]), .012 + rng.random() ** 2 * .3, .12 + rng.random() * .3)
save("plate_break", y, .8)
t = T(.55); y = band(noise(.55), 700, 5200) * (np.exp(-((t - .1) / .06) ** 2) * .5 + np.exp(-((t - .2) / .035) ** 2) * .35)
add(y, band(noise(.2), 80, 500) * env(T(.2), .001, .03) * 2.2 + modes(T(.2), [420, 910, 1500], [.03, .02, .01], [.5, .35, .2]), .27); save("plate_in", y, .6)
