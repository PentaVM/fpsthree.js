#!/usr/bin/env python3
"""What the migrated maps sound of, made from its physics like the yard's (bake-foley.py): doors of wood,
steps on boards, on litter and on the forest's floor, rounds into wood, the night outside, an empty building.
Writes godot/sounds/<name>.wav (mono, 44.1 kHz)."""
import importlib.util, io, os, contextlib
import numpy as np

SR = 44100
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "bake-foley.py")).read().split("# a boot on soaked concrete")[0]
g = {"__file__": os.path.abspath(__file__), "__name__": "foley"}
exec(compile(src, "bake-foley.py", "exec"), g)
T, noise, band, env, modes, add, room, save = (g[k] for k in ("T", "noise", "band", "env", "modes", "add", "room", "save"))
rng = np.random.default_rng(23)
g["rng"] = rng


def creak(d, f0, f1, k=1.0):
    """A hinge: stick and slip, each slip ringing the leaf."""
    y = np.zeros(int(SR * (d + 0.2)))
    t = 0.0
    while t < d:
        u = t / d
        f = f0 + (f1 - f0) * u + rng.normal() * f0 * 0.05
        x = modes(T(0.05), [420 + 60 * rng.random(), 910, 1630 + 200 * rng.random(), 2700], [0.012, 0.009, 0.006, 0.004], [1, 0.8, 0.5, 0.25])
        add(y, x, t, k * (0.35 + 0.65 * np.sin(np.pi * min(u * 1.15, 1.0))) * (0.6 + 0.4 * rng.random()))
        t += 1.0 / f
    return y


def knock(d, low, k=1.0):
    t = T(d)
    return (modes(t, [low, low * 1.62, low * 2.4, low * 3.9, low * 6.1], [0.09, 0.06, 0.04, 0.02, 0.012], [1, 0.8, 0.55, 0.35, 0.2]) + band(noise(d), 200, 3000) * env(t, 0.001, 0.012) * 1.4) * k


y = np.zeros(int(SR * 1.15))
add(y, band(noise(0.05), 1500, 7000) * env(T(0.05), 0.001, 0.006), 0.0, 1.0)
add(y, modes(T(0.12), [1850, 3120, 5200], [0.02, 0.012, 0.006], [1, 0.7, 0.4]), 0.01, 0.6)
add(y, knock(0.3, 130, 0.5), 0.05)
add(y, creak(0.62, 34, 78, 0.55), 0.12)
save("wood_open", room(y, 0.18, 0.35), 0.55)
y = np.zeros(int(SR * 1.0))
add(y, creak(0.34, 70, 40, 0.4), 0.0)
add(y, knock(0.5, 92, 1.5), 0.36)
add(y, modes(T(0.12), [1700, 2900, 4800], [0.018, 0.012, 0.006], [1, 0.7, 0.4]), 0.372, 0.6)
save("wood_close", room(y, 0.2, 0.4), 0.7)
for i in (1, 2):
    y = np.zeros(int(SR * 0.34))
    add(y, knock(0.3, 190 + 40 * i, 1.0), 0.0)
    add(y, band(noise(0.2), 1200, 9000) * env(T(0.2), 0.001, 0.02), 0.001, 1.6)
    for _ in range(12):
        add(y, band(noise(0.02), 2500, 11000) * env(T(0.02), 0.0005, 0.003), 0.01 + rng.random() ** 2 * 0.22, 0.5 * rng.random())
    save("impact_wood%d" % i, y, 0.7)
# steps: boards that give, grit on tiles, needles and earth
for i in range(1, 5):
    y = np.zeros(int(SR * 0.36))
    add(y, knock(0.3, 78 + rng.random() * 22, 0.9), 0.0)
    add(y, knock(0.25, 105 + rng.random() * 25, 0.45), 0.07 + rng.random() * 0.02)
    if i % 2:
        add(y, creak(0.14, 60, 90, 0.10), 0.08)
    save("step_wood%d" % i, y, 0.5)
    y = np.zeros(int(SR * 0.34))
    y += band(noise(0.34), 70, 320) * env(T(0.34), 0.002, 0.022) * 2.4
    for at, d in ((0.0, 0.03), (0.075, 0.05)):
        for _ in range(26):
            add(y, band(noise(0.012), 1800, 9000) * env(T(0.012), 0.0004, 0.002), at + rng.random() ** 1.3 * d * 2.2, 0.7 * rng.random())
    save("step_dry%d" % i, y, 0.42)
    y = np.zeros(int(SR * 0.46))
    y += band(noise(0.46), 50, 210) * env(T(0.46), 0.004, 0.035) * 2.6 + band(noise(0.46), 500, 3400) * env(T(0.46), 0.02, 0.06) * 0.5
    for _ in range(16):
        add(y, band(noise(0.02), 1400, 6500) * env(T(0.02), 0.0006, 0.004), rng.random() * 0.24, 0.8 * rng.random() ** 2)
    save("step_wood_land%d" % i if False else "step_earth%d" % i, y, 0.42)


def loop(y, s):
    """Its end melted into its beginning."""
    n = int(SR * s)
    k = np.linspace(0, 1, n)
    y[:n] = y[:n] * np.sqrt(k) + y[-n:] * np.sqrt(1 - k)
    return y[:-n]


# the woods at night: wind that comes and goes high in the firs, crickets far off, a branch now and then
D = 26.0
t = T(D)
w = band(noise(D), 180, 900) * 0.8 + band(noise(D), 900, 3600) * 0.35
sw = np.interp(t, np.linspace(0, D, 15), np.r_[0.4, rng.random(13) * 0.9 + 0.15, 0.4])
y = w * sw
for f, k in ((4150, 0.05), (4480, 0.035), (3890, 0.025)):
    ph = rng.random() * 6
    chirp = (np.sin(2 * np.pi * 0.62 * (f / 4150) * t + ph) > 0.1) * np.clip(np.sin(2 * np.pi * 14.5 * t), 0, 1) ** 2
    y += np.sin(2 * np.pi * f * t + 0.6 * np.sin(2 * np.pi * 29 * t)) * band(chirp, 1, 90) * k
for _ in range(5):
    add(y, room(knock(0.12, 420 + rng.random() * 300, 0.5), 0.5, 0.8), rng.random() * (D - 3), 0.18)
y = loop(y, 2.0)
save("woods", y, 0.4)
# an empty building: the air in its ducts, drops, something settling
t = T(D)
y = band(noise(D), 35, 140) * 1.4 * np.interp(t, np.linspace(0, D, 9), np.r_[0.8, rng.random(7) * 0.5 + 0.6, 0.8]) + band(noise(D), 300, 900) * 0.05
for _ in range(9):
    f0 = 900 + rng.random() * 900
    tt = T(0.09)
    add(y, room(np.sin(2 * np.pi * (f0 * tt + f0 * 3 * tt * tt)) * np.exp(-tt / 0.018), 0.9, 1.6, 40, 0.3), rng.random() * (D - 4), 0.35 + rng.random() * 0.3)
for _ in range(3):
    add(y, room(modes(T(0.6), [61, 143, 233, 410], [0.3, 0.2, 0.12, 0.05], [1, 0.6, 0.3, 0.2]), 0.7, 2.0, 40, 0.4), rng.random() * (D - 6) + 1, 0.3)
save("hollow", loop(y, 2.0), 0.35)
