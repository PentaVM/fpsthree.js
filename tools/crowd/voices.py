"""The voices of the dead, and the sounds of the rounds. python3 tools/crowd/voices.py <folder of clips> godot/sounds
The clips are public domain (CC0) recordings from freesound.org, by way of ESC-50 (github.com/karolpiczak/ESC-50): a
cow in distress, a pig falling asleep, snores, coughs, a werewolf's breath, a cupboard that cracks. A vocoder takes each apart
into its pitch, its throat and its breath: they are given a man's throat and the pitch of one who no longer feels it."""
import sys, os, numpy as np, pyworld as pw, glob
import scipy.io.wavfile as W
from scipy.signal import butter, sosfilt, sosfiltfilt, resample_poly, fftconvolve
SR = 44100
SRC, OUT = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)

def clip(name, a=0.0, b=5.0):
    f = glob.glob(os.path.join(SRC, name + '-*.wav'))[0]
    sr, x = W.read(f)
    x = x.astype(np.float64)
    x = x if x.ndim == 1 else x.mean(1)
    assert sr == SR
    x = x[int(a * SR):int(b * SR)]
    return x / (np.abs(x).max() + 1e-9)

def band(x, lo=None, hi=None, n=2):
    if lo: x = sosfilt(butter(n, lo, 'hp', fs=SR, output='sos'), x)
    if hi: x = sosfilt(butter(n, hi, 'lp', fs=SR, output='sos'), x)
    return x

def bell(x, f, db, q=1.4):
    a = 10 ** (db / 40); w = 2 * np.pi * f / SR; al = np.sin(w) / (2 * q); c = np.cos(w)
    b = np.array([1 + al * a, -2 * c, 1 - al * a]); d = np.array([1 + al / a, -2 * c, 1 - al / a])
    return sosfilt(np.r_[b / d[0], d / d[0]][None], x)

def smooth(n, hz):
    """A slow random line, about nought and one wide."""
    k = max(2, int(n / SR * hz) + 3)
    return np.interp(np.linspace(0, k - 1.001, n), np.arange(k), rng.normal(size=k))

def fade(x, a=0.02, b=0.08):
    n, m = int(a * SR), int(b * SR)
    x = x.copy(); x[:n] *= np.linspace(0, 1, n) ** 2; x[-m:] *= np.linspace(1, 0, m) ** 1.5
    return x

def voice(x, f0, throat=1.0, length=None, breath=0.0, rough=0.0):
    """x said again: f0(u) its pitch over its length, its formants moved by `throat`, so much air and so much of a croak."""
    breath *= .3; rough *= .62
    f, t = pw.harvest(x, SR, f0_floor=55, f0_ceil=700)
    f = pw.stonemask(x, f, t, SR)
    sp = pw.cheaptrick(x, f, t, SR); ap = pw.d4c(x, f, t, SR)
    n = len(t); m = n if length is None else int(length / 0.005)
    at = np.linspace(0, n - 1.001, m); i = at.astype(int); w = (at - i)[:, None]
    sp = np.exp(np.log(sp[i]) * (1 - w) + np.log(sp[i + 1]) * w); ap = ap[i] * (1 - w) + ap[i + 1] * w
    k = np.arange(sp.shape[1]) / throat
    k0 = np.clip(k.astype(int), 0, sp.shape[1] - 2); kw = np.clip(k - k0, 0, 1)
    sp = np.exp(np.log(sp[:, k0]) * (1 - kw) + np.log(sp[:, k0 + 1]) * kw)
    ap = np.clip(ap[:, k0] * (1 - kw) + ap[:, k0 + 1] * kw + breath * np.linspace(0.2, 1, sp.shape[1]), 1e-3, 1.0)
    u = np.linspace(0, 1, m)
    fo = np.array([f0(q) for q in u]) * np.exp(np.interp(np.linspace(0, 1, m), np.linspace(0, 1, max(4, m // 5)), rng.normal(size=max(4, m // 5))) * 0.02)
    fo *= np.exp(np.interp(u, np.linspace(0, 1, 9), rng.normal(size=9)) * 0.07)
    y = pw.synthesize(fo.astype(np.float64), sp.copy(order='C'), ap.copy(order='C'), SR)
    if rough: # (every other beat of the cords weaker, and now and then none)
        ph = np.cumsum(np.interp(np.arange(len(y)), np.arange(m) * 0.005 * SR, fo)) / SR
        am = 0.5 + 0.5 * np.cos(np.pi * ph + 0.6 * smooth(len(y), 9)); y *= 1 - rough * am ** 1.6
        y *= np.clip(1 + rough * 0.6 * smooth(len(y), 23), 0.1, 2)
    return y / (np.abs(y).max() + 1e-9)

def slow(x, k):
    """k times as long, and as deep."""
    return np.interp(np.arange(0, len(x) - 1, 1 / k), np.arange(len(x)), x)

def lay(*parts):
    n = max(int(at * SR) + len(x) for x, at, g in parts); o = np.zeros(n)
    for x, at, g in parts:
        i = int(at * SR); o[i:i + len(x)] += x * g
    return o

def shape(n, pts):
    p = np.array(pts); return np.interp(np.linspace(0, 1, n), p[:, 0], p[:, 1])

def crush(x, k=2.0): return np.tanh(x * k) / np.tanh(k)

def save(name, x, db=-3.0, a=0.01, b=0.06, warm=0.06):
    x = band(x, 45); x = fade(x, a, b)
    if warm: # (a mouth's own small room)
        ir = rng.normal(size=int(0.09 * SR)) * np.exp(-np.arange(int(0.09 * SR)) / SR / 0.018); x = np.r_[x, np.zeros(1500)] + warm * fftconvolve(np.r_[x, np.zeros(1500)], ir)[:len(x) + 1500]
    x = x / np.abs(x).max() * 10 ** (db / 20)
    W.write(os.path.join(OUT, name + '.wav'), SR, (x * 32767).astype(np.int16)); print(name, '%.2f s' % (len(x) / SR), 'rms %.1f' % (20 * np.log10(np.sqrt((x ** 2).mean()))))

line = lambda *p: (lambda u: float(np.interp(u, [q[0] for q in p], [q[1] for q in p])))
moo = [clip('5-194899-A', .35, 1.25), clip('5-194899-B', .1, 1.25), clip('5-194899-B', 1.35, 2.5), clip('5-194899-C', .6, 2.45), clip('5-194899-D', .2, 2.2), clip('3-163727-A', .1, 1.9)]
grunt = [clip('2-158746-A', .1, 2.0), clip('2-158746-A', 2.4, 3.6), clip('2-158746-B', .0, .75), clip('2-158746-B', 1.95, 3.1), clip('2-158746-C', .0, .8)]
snore = [clip('1-20545-A', 0, 1.0), clip('5-233312-A', 3.1, 4.4), clip('5-236288-A', 1.75, 3.1), clip('4-183882-A', 0, 1.2)]
wolf = clip('5-261464-A', 0, 2.3); cough = clip('3-146873-A', 0, 1.2); laugh = clip('4-167571-A', 0, 2.2)
squeal = clip('3-233151-A', 0, 1.75); munch = clip('5-127990-A', 0, 5); crack = [clip('3-103401-A', .35, .95), clip('3-103401-A', 1.95, 2.6), clip('3-103401-A', 3.5, 4.25), clip('3-103401-D', 4.4, 5)]
knock = clip('1-103999-A', 0, 1.0); thud = clip('2-133889-A', .15, .9)

# ---- a groan, far off in what is left of him
F = [line((0, 96), (.3, 112), (1, 70)), line((0, 78), (.5, 92), (1, 74)), line((0, 120), (.2, 104), (1, 82)), line((0, 88), (.6, 118), (1, 90)), line((0, 105), (1, 62)), line((0, 82), (.25, 100), (.6, 78), (1, 84))]
for i in range(6):
    L = [1.9, 2.4, 1.6, 2.1, 2.7, 1.8][i]; n = int(L * SR)
    a = voice(moo[i], F[i], [1.32, 1.2, 1.4, 1.28, 1.18, 1.36][i], L, .25, .75)[:n]
    g = voice(grunt[i % 5], lambda u: F[i](u) * .75, 1.05, L, .5, .5)[:n]
    s = band(slow(snore[i % 4], 1.15), 90, 3800)
    x = lay((a * shape(len(a), [(0, .2), (.2, 1), (.7, .8), (1, 0)]), 0, 1.0), (g * shape(len(g), [(0, 1), (.4, .5), (1, .7)]), 0, .30), (s, .25 * (i % 3), .13))
    save('z_idle%d' % (i + 1), crush(bell(bell(x, 620, 4), 2600, -4), 1.6), -4)
# ---- near: he has seen one
F = [line((0, 110), (.4, 165), (1, 95)), line((0, 140), (.5, 120), (1, 150)), line((0, 95), (.3, 150), (1, 84)), line((0, 170), (1, 98)), line((0, 122), (.7, 180), (1, 110))]
for i in range(5):
    L = [1.2, 1.4, 1.0, 1.3, 1.1][i]
    a = voice(moo[(i + 2) % 6], F[i], [1.45, 1.35, 1.5, 1.3, 1.42][i], L, .2, .9)
    g = voice(grunt[(i + 1) % 5], lambda u: F[i](u) * .5, 1.0, L, .4, .8)
    x = lay((a * shape(len(a), [(0, .1), (.12, 1), (.75, .9), (1, 0)]), 0.05, 1.0), (g, 0, .45), (band(wolf[:int(L * SR)], 200, 6000), 0, .10))
    save('z_near%d' % (i + 1), crush(bell(bell(x, 800, 5), 3000, 3), 1.8), -2.5)
# ---- as he strikes
for i in range(4):
    L = [.75, .62, .85, .7][i]; f = [line((0, 130), (.35, 240), (1, 120)), line((0, 190), (.3, 260), (1, 150)), line((0, 110), (.5, 210), (1, 130)), line((0, 160), (.4, 200), (1, 90))][i]
    a = voice(moo[[0, 3, 1, 4][i]][:int(1.0 * SR)], f, 1.5, L, .15, .9)
    q = voice(squeal[int(.2 * i * SR):int((.2 * i + .9) * SR)], lambda u: f(u) * .9, .72, L, .4, .7)
    g = slow(grunt[(i + 3) % 5], 1.25)[:int(L * SR)]
    x = lay((a, 0, 1.0), (q, 0, .42), (g, 0, .35)); x *= shape(len(x), [(0, .3), (.15, 1), (.6, .85), (1, 0)])
    save('z_strike%d' % (i + 1), crush(bell(x, 1100, 5), 2.2), -1.5)
# ---- his last
for i in range(5):
    L = [1.1, .8, 1.3, .9, 1.0][i]; hi = [170, 210, 140, 190, 155][i]
    f = line((0, hi), (.15, hi * 1.15), (.5, hi * .7), (1, 48))
    a = voice(moo[(i + 4) % 6], f, 1.38, L, .3, .8)
    c = slow(cough[int([0, .42, .8, 0, .42][i] * SR):][:int(.42 * SR)], 1.35)
    b = band(munch[int((.4 + .7 * i) * SR):int((.4 + .7 * i + L) * SR)], 250, 5000) # (what bubbles in it)
    x = lay((a * shape(len(a), [(0, .6), (.1, 1), (.5, .6), (1, 0)]), 0, 1.0), (c, 0, .55), (b * shape(len(b), [(0, 0), (.4, .8), (1, .2)]), .1, .5))
    save('z_die%d' % (i + 1), crush(bell(x, 700, 4), 2.0), -2.5)
# ---- the big one
for i in range(2):
    L = [2.9, 2.5][i]; f = [line((0, 60), (.3, 104), (.7, 88), (1, 44)), line((0, 85), (.25, 120), (1, 50))][i]
    a = voice(moo[3 + i], f, .92, L, .15, .9); q = voice(squeal, lambda u: f(u) * 1.0, .5, L, .3, .8); g = voice(grunt[i], lambda u: f(u) * .5, .7, L, .3, .9)
    n = int(L * SR); sub = np.sin(2 * np.pi * np.cumsum([f(u) * .5 for u in np.linspace(0, 1, n)]) / SR) * shape(n, [(0, 0), (.2, 1), (1, 0)])
    x = lay((a, 0, 1.0), (q, .08, .4), (g, 0, .5), (sub, 0, .35)); x *= shape(len(x), [(0, .2), (.12, 1), (.7, .9), (1, 0)])
    save('z_boss%d' % (i + 1), crush(bell(x, 420, 5), 2.0), -1, warm=.12)

# ---- wood that gives, and wood nailed on again
for i in range(4):
    c = crack[i]; k = int(np.argmax(np.abs(c))); c = c[max(0, k - 900):][:int(.5 * SR)]
    t = slow(thud[int(.0 * SR):int(.28 * SR)], 1.0 + .12 * i)
    save('plank_break%d' % (i + 1), crush(lay((band(c, 120) * shape(len(c), [(0, 1), (.4, .6), (1, 0)]), 0, 1.0), (slow(c, 1.7)[:int(.45 * SR)], .01, .5), (t, .005, .8)), 2.4), -2, .001, .1)
def ping(fs, d, n): t = np.arange(int(n * SR)) / SR; return sum(g * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / (d / (1 + .4 * j))) for j, (f, g) in enumerate(fs))
for i in range(3):
    n = rng.normal(size=int(.05 * SR)) * np.exp(-np.arange(int(.05 * SR)) / SR / .004)
    w = slow(knock[int(.0 * SR):int(.2 * SR)], 1.5 - .12 * i)
    p = ping([(2350 + 130 * i, 1), (3910, .6), (5830, .4), (7340, .2)], .05, .3)
    save('hammer%d' % (i + 1), crush(lay((w / np.abs(w).max(), 0, 1.0), (band(n, 900), 0, .5), (p, 0, .16)), 1.8), -3, .0005, .05)
# ---- a gate's chain
x = np.zeros(int(.9 * SR))
for j in range(26):
    at = int((.02 + .62 * rng.beta(1.1, 2.0)) * SR); p = ping([(rng.uniform(1900, 5200), 1), (rng.uniform(3000, 9000), .7), (rng.uniform(5000, 11000), .4)], rng.uniform(.012, .05), .2) * rng.uniform(.2, 1)
    x[at:at + len(p)] += p[:len(x) - at]
save('chain', crush(x, 1.4), -6, .001, .1)
# ---- nails through cloth and skin, a cut, a body opened
for i in range(3):
    n = band(rng.normal(size=int(.26 * SR)), 700 + 200 * i, 7000); n *= shape(len(n), [(0, 0), (.18, 1), (.35, .3), (.5, .8), (1, 0)]) * np.clip(1 + .7 * smooth(len(n), 90), .1, 3)
    t = slow(thud[:int(.16 * SR)], 1.6); m = band(munch[int((1.2 + i * .5) * SR):int((1.4 + i * .5) * SR)], 200, 6000)
    save('claw%d' % (i + 1), crush(lay((n / np.abs(n).max(), 0, .5), (t / np.abs(t).max(), .05, .9), (m / np.abs(m).max(), .06, .5)), 2.0), -3, .003, .05)
for i in range(4):
    m = munch[int((.3 + i * 1.05) * SR):int((.95 + i * 1.05) * SR)]; m = slow(band(m, 150), .8 + .15 * i); m /= np.abs(m).max()
    t = slow(thud[:int(.2 * SR)], 1.9); c = crack[i][:int(.09 * SR)]
    save('gore%d' % (i + 1), crush(lay((m * shape(len(m), [(0, 1), (.2, .8), (1, 0)]), .012, 1.0), (t / np.abs(t).max(), 0, 1.0), (c / np.abs(c).max(), 0, .5)), 2.2), -2, .001, .12)
for i in range(2): # (the blade)
    n = band(rng.normal(size=int(.3 * SR)), 2500, 11000); n *= shape(len(n), [(0, 0), (.3, 1), (.45, .3), (1, 0)])
    m = band(munch[int((2.3 + i * .4) * SR):int((2.6 + i * .4) * SR)], 300); m /= np.abs(m).max()
    save('stab%d' % (i + 1), crush(lay((n / np.abs(n).max(), 0, .35), (m, .07, 1.0), (ping([(3100, 1), (4870, .5)], .03, .1), .06, .08)), 1.8), -3, .003, .06)
t = slow(thud[:int(.3 * SR)], 1.25); t /= np.abs(t).max()
save('butt', crush(lay((t, 0, 1.0), (band(rng.normal(size=int(.04 * SR)), 300, 3000) * np.linspace(1, 0, int(.04 * SR)) ** 2 * .4, 0, .7), (ping([(410, 1), (780, .5)], .03, .2), 0, .25)), 2.2), -2, .0005, .08)
# ---- the till
n = [(1318, 1), (2637, .5), (3951, .25)]; m = [(1975, 1), (3951, .5), (5925, .25)]
save('buy', lay((ping(n, .16, .5), 0, .7), (ping(m, .3, .8), .085, 1.0), (band(rng.normal(size=1500), 4000) * np.linspace(1, 0, 1500) ** 2 * .3, 0, .5)), -9, .002, .2)
# ---- a round begins: low brass that is no brass, and a bell far off; it ends: the same, let go
def drone(fs, L, env, open_):
    t = np.arange(int(L * SR)) / SR; x = 0
    for f in fs:
        for d in (-.6, 0, .5):
            ph = 2 * np.pi * np.cumsum(np.full(len(t), f * 2 ** (d / 120)) * (1 + .002 * smooth(len(t), 3))) / SR
            x = x + sum(np.sin(h * ph + h) * open_ ** h / h ** .4 for h in range(1, 14))
    return x / np.abs(x).max() * shape(len(t), env)
b = ping([(174.6, .8), (349, 1), (419, .7), (523, .4), (698, .5), (1046, .2)], 1.6, 4.2)
save('round', crush(lay((drone([43.65, 65.4, 87.3, 103.8], 4.2, [(0, 0), (.08, .4), (.3, 1), (.55, .7), (1, 0)], .72), 0, 1.0), (b / np.abs(b).max(), .02, .6), (voice(laugh, line((0, 80), (1, 45)), .8, 2.6, .6, .8), 1.1, .10)), 1.5), -5, .01, .8, .2)
save('round_end', crush(lay((drone([43.65, 65.4, 87.3, 110], 4.4, [(0, 0), (.12, 1), (.5, .6), (1, 0)], .6), 0, 1.0), (b / np.abs(b).max(), 0, .35)), 1.3), -7, .02, 1.2, .2)
