"""The crowd's movements out of the CMU motion capture, as DeepMind's dm_control hands it over (HDF5, fitted to a
skeleton): cut, straightened, looped, and written without a body: each bone's frame (-y along it, x its hinge),
the place of the hips by the length of the legs, and how far one gets with each frame.

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from
NSF EIA-0196217.

python3 moves.py cmu_2020_dfe3e9e0.h5 moves.npz"""
import sys
import numpy as np
import body as B

FPS = 1 / 0.03
# (the bodies as the file has them: its walker's, less the left hip's joint, and the head's end)
SRC = ["root", "lfemur", "ltibia", "lfoot", "ltoes", "rhipjoint", "rfemur", "rtibia", "rfoot", "rtoes", "lowerback", "upperback", "thorax",
    "lowerneck", "upperneck", "head", "headend", "lclavicle", "lhumerus", "lradius", "lwrist", "lhand", "lfingers", "lthumb", "rclavicle", "rhumerus", "rradius", "rwrist", "rhand", "rfingers", "rthumb"]
OF = {"hip": "root", "sp1": "lowerback", "sp2": "upperback", "chest": "thorax", "neck": "lowerneck", "head": "head",
    "clavL": "lclavicle", "armL": "lhumerus", "foreL": "lradius", "handL": "lhand", "thighL": "lfemur", "calfL": "ltibia", "footL": "lfoot", "toeL": "ltoes"}
OF.update({k[:-1] + "R": "r" + v[1:] for k, v in list(OF.items()) if k[-1] == "L"})
N = len(B.NAMES)
IX = B.IX

# ---------------------------------------------------------------- turns
def mat(q):
    q = q / np.linalg.norm(q, axis=-1, keepdims=True)
    w, x, y, z = np.moveaxis(q, -1, 0)
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y), 2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x),
        2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)], -1).reshape(q.shape[:-1] + (3, 3))

def quat(m):
    from scipy.spatial.transform import Rotation as R
    s = m.shape[:-2]
    return np.roll(R.from_matrix(m.reshape(-1, 3, 3)).as_quat(), 1, axis=-1).reshape(s + (4,))

def about(axis, a):
    """Turns by a (radians, any shape) about an axis."""
    a = np.asarray(a, float)
    ax = np.asarray(axis, float) / np.linalg.norm(axis)
    return mat(np.concatenate([np.cos(a / 2)[..., None], np.sin(a / 2)[..., None] * ax], -1))

def slerp(a, b, t):
    d = (a * b).sum(-1, keepdims=True)
    b = np.where(d < 0, -b, b)
    d = np.clip(np.abs(d), 0, 1)
    w = np.arccos(d)
    s = np.maximum(np.sin(w), 1e-6)
    t = np.asarray(t, float)
    while t.ndim < a.ndim:
        t = t[..., None]
    q = np.where(d > 0.9995, a + (b - a) * t, (np.sin((1 - t) * w) * a + np.sin(t * w) * b) / s)
    return q / np.linalg.norm(q, axis=-1, keepdims=True)

def frame(down, x):
    """The frame with -y along `down` and x as near `x` as it goes."""
    y = -down / np.linalg.norm(down, axis=-1, keepdims=True)
    x = x - y * (x * y).sum(-1, keepdims=True)
    x = x / np.linalg.norm(x, axis=-1, keepdims=True)
    return np.stack([x, y, np.cross(x, y)], -1)

# ---------------------------------------------------------------- the capture
C = np.array([[1.0, 0, 0], [0, 0, 1], [0, -1, 0]]) # its z is up

class Take:
    """F (frames, bones, 3, 3), P the middle of the hip joints by leg length (frames, 3)."""
    def __init__(self, F, P):
        self.F, self.P = F, P
    def __len__(self):
        return len(self.F)
    def cut(self, a, b):
        return Take(self.F[a:b].copy(), self.P[a:b].copy())
    def turn(self, yaw):
        R = about([0, 1, 0], np.asarray(yaw) * np.ones(len(self)))
        return Take(R[:, None] @ self.F, np.einsum("tij,tj->ti", R, self.P))
    def mirror(self):
        M = np.diag([-1.0, 1, 1])
        F = M @ self.F @ M
        G = F.copy()
        for n in B.NAMES:
            if n[-1] in "LR" and n not in ("L", "R") and n[:-1] + "LR"["LR".index(n[-1]) ^ 1] in IX:
                G[:, IX[n]] = F[:, IX[n[:-1] + "LR"["LR".index(n[-1]) ^ 1]]]
        return Take(G, self.P * [-1, 1, 1])
    def heading(self):
        z = self.F[:, IX["hip"], :, 2]
        return np.unwrap(np.arctan2(z[:, 0], z[:, 2]))

def load(h, name, a=0.0, b=1e9):
    w = h["CMU_" + name + "/walkers/walker_0"]
    q = w["body_quaternions"][:].T.reshape(-1, 31, 4).astype(float)
    p = w["body_positions"][:].T.reshape(-1, 31, 3).astype(float)
    a, b = int(a * FPS), min(len(q), int(b * FPS))
    q, p = q[a:b], p[a:b]
    W = C @ mat(q)
    F = np.tile(np.eye(3), (len(W), N, 1, 1))
    for n, s in OF.items():
        F[:, IX[n]] = W[:, SRC.index(s)]
    floor = np.percentile(p[:, [3, 4, 8, 9], 2].min(1), 20)
    P = (p[:, 1] + p[:, 6]) / 2 @ C.T
    P[:, 1] -= floor - 0.04 # (its toes lie this high when it stands)
    leg = np.linalg.norm(p[0, 2] - p[0, 1]) + np.linalg.norm(p[0, 3] - p[0, 2])
    t = Take(F, P / leg)
    return smooth(t, 0.7)

def smooth(t, s):
    """Rid of the jitter."""
    from scipy.ndimage import gaussian_filter1d as g
    F = g(t.F, s, axis=0, mode="nearest")
    u, _, v = np.linalg.svd(F)
    return Take(u @ v, g(t.P, s, axis=0, mode="nearest"))

def straight(t):
    """Facing +z all along, going along z from the origin."""
    n = len(t)
    d = t.P[-1] - t.P[0]
    y = t.heading()
    k = np.arange(n) / max(n - 1, 1)
    # (what the walk turns by from end to end goes)
    t = t.turn(-(y[0] + (y[-1] - y[0]) * k)) if np.hypot(d[0], d[2]) < 0.3 else t.turn(-np.arctan2(d[0], d[2]))
    return t

def pose_gap(t, i, j):
    k = [IX[n] for n in ("hip", "chest", "head", "armL", "armR", "foreL", "foreR", "thighL", "thighR", "calfL", "calfR", "footL", "footR")]
    w = np.array([2, 2, 1, 1, 1, .7, .7, 2.5, 2.5, 2, 2, 1, 1])
    return (((t.F[i][k] - t.F[j][k]) ** 2).sum((1, 2)) * w).sum() + 6 * (t.P[i, 1] - t.P[j, 1]) ** 2

def loop(t, lo, hi, blend=8, tries=None):
    """The stretch that closes best on itself, between lo and hi seconds long, walked straight ahead."""
    n = len(t)
    h = t.heading()
    best = (1e9, 0, 0)
    u = t.turn(-h)
    for a in range(2, n - int(lo * FPS) - 2, 1):
        for b in range(a + int(lo * FPS), min(n - 2, a + int(hi * FPS))):
            bend = abs(h[b] - h[a])
            if bend > 0.45:
                continue
            g = pose_gap(u, a, b) + pose_gap(u, a + 1, b + 1) + pose_gap(u, a - 1, b - 1) + 2.0 * bend ** 2 - 0.12 * (b - a) / FPS
            if g < best[0]:
                best = (g, a, b)
    g, a, b = best
    c = t.cut(a, b + 1)
    y = h[a:b + 1]
    c = c.turn(-(y[0] + (y[-1] - y[0]) * np.arange(len(c)) / (len(c) - 1)))
    d = c.P[-1] - c.P[0]
    c = c.turn(-np.arctan2(d[0], d[2]))
    # the end leans over to the beginning
    m = len(c) - 1
    q = quat(c.F)
    s = min(blend, m // 3)
    w = np.zeros(m)
    w[m - s:] = (np.arange(1, s + 1) / (s + 1)) ** 2 * (3 - 2 * np.arange(1, s + 1) / (s + 1)) * 0.5
    w2 = np.zeros(m)
    w2[:s] = 0.5 * (1 - (np.arange(s) / s)) ** 2 * (1 + 2 * np.arange(s) / s)
    q0, q1 = q[0], q[m]
    off_end = np.arange(m) - m # frames before the seam
    F = q[:m].copy()
    delta = lambda x, y2: slerp(x, y2, 0.5)
    mid = delta(q0, q1)
    from scipy.spatial.transform import Rotation as R
    toR = lambda x: R.from_quat(np.roll(x, -1, axis=-1))
    d1 = (toR(mid) * toR(q1).inv()).as_rotvec() # added towards the end
    d0 = (toR(mid) * toR(q0).inv()).as_rotvec() # ... and at the beginning
    out = np.empty_like(c.F[:m])
    for f in range(m):
        k = d1 * (2 * w[f]) + d0 * (2 * w2[f])
        out[f] = R.from_rotvec(k).as_matrix() @ c.F[f]
    step = c.P[-1] - c.P[0]
    P = c.P[:m].copy()
    dy = (c.P[-1, 1] - c.P[0, 1])
    P[:, 1] += -dy * w + dy * w2
    P[:, 0] -= P[0, 0] + step[0] * np.arange(m) / m
    P[:, 2] -= P[0, 2]
    return Take(out, P), step[2], g, (a, b)

# ---------------------------------------------------------------- what makes them what they are
def lean(t, names, axis, deg):
    """These bones and all that hangs on them turned about an axis of the body (degrees, shared among them)."""
    kids = {n: [m for m in B.NAMES if n in chain(m)] for n in names}
    F = t.F.copy()
    for n in names:
        R = about(axis, np.radians(np.asarray(deg, float) / len(names)) * np.ones(len(t)))
        for m in kids[n]:
            F[:, IX[m]] = R @ F[:, IX[m]]
    return Take(F, t.P.copy())

def chain(n):
    o = []
    i = IX[n]
    while i >= 0:
        o.append(B.NAMES[i])
        i = B.PARENT[i]
    return o

def reach(t, side, up, out, k, bend=18.0, droop=35.0, roll=145.0):
    """An arm stretched forward: `up` degrees over the horizon of the chest, `out` to the side; k of it (0..1, may vary)."""
    s = 1.0 if side == "L" else -1.0
    n = len(t)
    one = np.ones(n)
    up, out, bend, droop = [np.radians(np.asarray(x, float) * one) for x in (up, out, bend, droop)]
    d = np.stack([s * np.sin(out) * np.cos(up), np.sin(up), np.cos(out) * np.cos(up)], -1)
    Ch = t.F[:, IX["chest"]]
    # (its elbow points down and out: the forearm folds inward and up)
    fold = np.stack([-s * 0.45 * one, 0.9 * one, 0.0 * one], -1)
    z = -(fold - d * (fold * d).sum(-1, keepdims=True))
    y = -d
    x = np.cross(y, z)
    x /= np.linalg.norm(x, axis=-1, keepdims=True)
    A = np.stack([x, y, np.cross(x, y)], -1)
    E = A @ about([1, 0, 0], bend)
    # (the palm down, the wrist let go)
    H = E @ about([0, 1, 0], np.radians(roll) * one * s) @ about([1, 0, 0], droop)
    F = t.F.copy()
    for name, R in (("arm", A), ("fore", E), ("hand", H)):
        i = IX[name + side]
        F[:, i] = mat(slerp(quat(F[:, i]), quat(Ch @ R), k * one))
    return Take(F, t.P.copy())

def wave(n, cycles, phase=0.0):
    return np.sin(2 * np.pi * (cycles * np.arange(n) / n + phase))

def ease(n, keys):
    """[(second, value)...] through the frames, softly."""
    t = np.arange(n) / FPS
    k = np.array(keys, float)
    i = np.clip(np.searchsorted(k[:, 0], t, "right") - 1, 0, len(k) - 2)
    u = np.clip((t - k[i, 0]) / np.maximum(k[i + 1, 0] - k[i, 0], 1e-6), 0, 1)
    return k[i, 1] + (k[i + 1, 1] - k[i, 1]) * u * u * (3 - 2 * u)

X, Y, Z = [1, 0, 0], [0, 1, 0], [0, 0, 1]
SPINE = ["sp1", "sp2", "chest"]
HEAD = ["neck", "head"]

def fingers(t, curl=(24, 40), spread=0.0, twitch=5.0, seed=0):
    """Claws, never quite still; and the jaw."""
    r = np.random.default_rng(seed)
    n = len(t)
    F = t.F
    for s in "LR":
        H = F[:, IX["hand" + s]]
        c = 1 if s == "L" else -1
        a, b = [np.radians(x + twitch * wave(n, r.integers(1, 4), r.random())) for x in curl]
        F[:, IX["fing" + s]] = H @ about(X, a)
        F[:, IX["tip" + s]] = F[:, IX["fing" + s]] @ about(X, b)
        F[:, IX["thumb" + s]] = H @ about(Z, np.radians(12.0 * c) * np.ones(n)) @ about(X, a * 0.5)
    J = np.radians(9.0 + 6.0 * wave(n, 2, r.random()))
    F[:, IX["jaw"]] = F[:, IX["head"]] @ about(X, np.maximum(J, 1.5 * np.pi / 180) if not hasattr(t, "bite") else np.radians(t.bite))
    return t

def halves(t):
    """The forearm takes half of the hand's twist."""
    F = t.F
    for s in "LR":
        E, H = F[:, IX["fore" + s]], F[:, IX["hand" + s]]
        r = np.swapaxes(E, 1, 2) @ H
        q = quat(r)
        tw = 2 * np.arctan2(q[:, 2], q[:, 0])
        tw = (tw + np.pi) % (2 * np.pi) - np.pi
        F[:, IX["fore" + s]] = E @ about(Y, tw * 0.45)
    return t

# ---------------------------------------------------------------- the set
def style(t, hunch=0.0, nod=0.0, tilt=0.0, turn=0.0, sway=0.0, loll=6.0, seed=0, claw=(24, 40)):
    """The back bent (degrees), the head hanging to a side and never held quite still."""
    n = len(t)
    r = np.random.default_rng(seed)
    t = lean(t, SPINE, X, hunch)
    if sway:
        t = lean(t, SPINE, Z, sway * wave(n, 1, r.random()))
    t = lean(t, HEAD, X, nod - hunch * 0.75 + loll * wave(n, 2, r.random()))
    t = lean(t, HEAD, Z, tilt + loll * wave(n, 1, r.random()))
    if turn:
        t = lean(t, HEAD, Y, turn)
    return halves(fingers(t, claw, seed=seed))

def quiet(n):
    F = np.tile(np.eye(3), (n, N, 1, 1))
    return Take(F, np.zeros((n, 3)))

def seam(t, m):
    """A take that ends as it began: its last m frames lean over to the first."""
    from scipy.spatial.transform import Rotation as R
    n = len(t) - m
    q = quat(t.F)
    w = np.arange(m) / m
    w = w * w * (3 - 2 * w)
    F = t.F[:n].copy()
    F[:m] = mat(slerp(q[n:], q[:m], w[:, None]))
    P = t.P[:n].copy()
    P[:m] = t.P[n:] + (t.P[:m] - t.P[n:]) * w[:, None]
    return Take(F, P)

def crawl(h):
    """What is left of one without legs: dragged along by its hands."""
    base = straight(load(h, "140_01", 0.3, 0.42))
    n = int(1.9 * FPS)
    t = Take(np.repeat(base.F[:1], n, 0), np.repeat(base.P[:1], n, 0))
    # face down along +z, the chest lifted
    ph = np.arange(n) / n
    flat = frame(np.array([0, 0, -1.0]), np.array([1.0, 0, 0])) # its -y (the feet) to the back, its front to the floor
    F = t.F
    for b in B.NAMES:
        F[:, IX[b]] = flat
    a = np.sin(2 * np.pi * ph)
    up = np.radians(-(26 + 7 * np.abs(a)))
    for k, b in enumerate(SPINE):
        q = about(X, up * (k + 1) / 3) @ about(Y, np.radians(8.0 * a) * (k + 1) / 3) @ about(Z, np.radians(9.0 * a) * (k + 1) / 3)
        F[:, IX[b]] = flat @ q
    for b in ("clavL", "clavR"):
        F[:, IX[b]] = F[:, IX["chest"]]
    for b, e in (("neck", -22), ("head", -48), ("jaw", -30)):
        F[:, IX[b]] = F[:, IX["chest"]] @ about(X, np.radians(e + 4 * a)) @ about(Z, np.radians(8 * a))
    t = Take(F, np.stack([0 * ph + 0.02 * a, 0 * ph + 0.115, 0 * ph], -1))
    for s, k in (("L", 1.0), ("R", -1.0)):
        c = np.cos(2 * np.pi * ph) * k # 1: the arm far ahead
        t = reach(t, s, 34 + 26 * c, 26 - 16 * c, 1.0, bend=62 - 50 * c, droop=-8 - 22 * c)
        for b, y0 in (("thigh", 9.0), ("calf", 5.0)):
            t.F[:, IX[b + s]] = flat @ about(Z, np.radians(k * y0 + 5 * a)) @ about(X, np.radians(4.0))
        for b in ("foot", "toe"):
            t.F[:, IX[b + s]] = flat @ about(X, np.radians(-62.0)) @ about(Z, np.radians(k * 18.0))
    # (each pull a jerk, then nothing)
    v = np.maximum(np.sin(4 * np.pi * ph), 0) ** 0.7
    z = np.cumsum(v) / v.sum() * 0.62
    t.P[:, 2] = z - z[0]
    return halves(fingers(t, (30, 48), seed=9)), 0.62

def grab(h, k, long=1.5):
    """Both hands thrown forward, the head after them: what a standing zombie does at arm's length."""
    s = straight(load(h, "140_01", 5.4, 6.7))
    n = int(long * FPS)
    t = Take(np.repeat(s.F[:1], n, 0), np.repeat(s.P[:1] * [0, 1, 0], n, 0))
    j = slerp(quat(s.F[np.minimum(np.arange(n), len(s) - 1)]), quat(t.F), 0.3)
    t.F = mat(j)
    go = ease(n, [(0, 0), (0.42, -0.35), (0.66, 1), (0.95, 0.9), (long, 0)])
    if k == 0: # both
        t = lean(t, SPINE, X, 8 + 24 * go)
        t = lean(t, HEAD, X, -18 - 22 * go)
        up = ease(n, [(0, 0), (0.42, 38), (0.66, 4), (1.0, -26), (long, -30)])
        a = ease(n, [(0, .15), (0.36, 1), (1.05, 1), (long, .15)])
        for sd, e in (("L", 0), ("R", 7)):
            t = reach(t, sd, up + e, 14 - 8 * go, a, bend=ease(n, [(0, 70), (.42, 74), (.66, 12), (1.0, 50), (long, 70)]), droop=ease(n, [(0, 40), (.42, -30), (.66, 10), (1.0, 60), (long, 40)]))
    else: # a claw from the side, the body behind it
        sg = 1.0 if k == 1 else -1.0
        t = lean(t, SPINE, X, 14 + 10 * go)
        t = lean(t, SPINE, Y, sg * ease(n, [(0, 0), (.4, 34), (.66, -30), (1.0, -26), (long, 0)]))
        t = lean(t, HEAD, X, -20)
        t = lean(t, HEAD, Y, -sg * ease(n, [(0, 0), (.4, 26), (.66, -20), (1.0, -18), (long, 0)]))
        one, two = ("L", "R") if k == 1 else ("R", "L")
        t = reach(t, one, ease(n, [(0, -40), (.4, 28), (.66, 6), (1.0, -28), (long, -40)]), ease(n, [(0, 20), (.4, 72), (.66, -8), (1.0, -28), (long, 10)]), ease(n, [(0, .1), (.3, 1), (1.0, 1), (long, .1)]),
            bend=ease(n, [(0, 60), (.4, 78), (.66, 14), (1.0, 48), (long, 60)]), droop=ease(n, [(0, 40), (.4, -32), (.62, 6), (1.0, 45), (long, 40)]))
        t = reach(t, two, -18, 26, 0.55 * np.abs(go), bend=60, droop=40)
    t.P[:, 2] += 0.13 * go
    t.P[:, 1] -= 0.03 * np.maximum(go, 0)
    t.bite = 8 + 26 * ease(n, [(0, 0), (.45, 1), (.72, 1), (1.0, .2), (long, 0)])
    return halves(fingers(t, (34, 46), seed=k))

def pull(h):
    """Planks torn off: both hands on them, thrown back again and again."""
    n = int(1.6 * FPS)
    s = straight(load(h, "140_01", 5.4, 6.7))
    t = Take(np.repeat(s.F[:1], n, 0), np.repeat(s.P[:1] * [0, 1, 0], n, 0))
    p = 2 * np.pi * np.arange(n) / n
    y = np.maximum(np.sin(p), -0.4)
    t = lean(t, SPINE, X, 14 - 20 * y)
    t = lean(t, SPINE, Y, 10 * np.sin(p + 1.0))
    t = lean(t, HEAD, X, -16 + 10 * y)
    for sd, e in (("L", 0.0), ("R", 0.7)):
        t = reach(t, sd, 14 + 12 * np.sin(p + e), 7, 1.0, bend=34 + 34 * np.sin(p + e), droop=-14)
    t.P[:, 2] -= 0.05 * y
    t.bite = 14 + 10 * np.sin(2 * p)
    return halves(fingers(t, (58, 70), seed=5))

def main(src, out):
    import h5py
    h = h5py.File(src)
    names, takes, info = [], [], []
    def put(name, t, loops=False, step=0.0, floor="feet"):
        names.append(name)
        takes.append(t)
        info.append([len(t), int(loops), step, {"feet": 0, "still": 1, "lie": 2}[floor]])
        print("%-10s %4d frames %5.2f s  %s" % (name, len(t), len(t) / FPS, "%.2f legs/s" % (step / (len(t) / FPS)) if step else ""))
    def walk(name, src, lo, hi, a=0.0, b=1e9, arms=None, floor="feet", flip=False, **st):
        t, step, g, at = loop(load(h, src, a, b), lo, hi)
        if arms:
            t = arms(t)
        t = style(t, **st)
        if flip:
            t = t.mirror()
        print("   gap %.2f" % g, at, end=" ")
        put(name, t, True, step, floor)
        return t
    out_front = lambda up, k, d=30: lambda t: reach(reach(t, "L", up + 5 * wave(len(t), 1), 6, k, 22, d), "R", up - 6 + 5 * wave(len(t), 1, .4), 9, k * .92, 26, d + 8)
    one = lambda sd, up, k: lambda t: reach(t, sd, up + 6 * wave(len(t), 1), 4, k, 20, 38)
    # ---- the ones that walk
    walk("mummy", "091_05", 1.6, 3.4, 2, 20, arms=out_front(2, 0.75), hunch=8, nod=4, tilt=7, seed=1)
    walk("drag", "091_25", 1.4, 3.4, 1, 24, hunch=12, nod=6, tilt=-14, seed=2)
    walk("dragR", "091_25", 1.4, 3.4, 1, 24, arms=one("L", -2, .8), hunch=14, nod=2, tilt=12, seed=3, flip=True)
    walk("limp", "091_16", 1.4, 3.4, 1, 14, arms=one("R", 4, .7), hunch=16, nod=8, tilt=10, seed=4)
    walk("hurt", "091_24", 1.4, 3.4, 1, 28, hunch=10, nod=10, tilt=-18, seed=5)
    walk("clumsy", "091_15", 1.4, 3.4, 1, 24, hunch=14, nod=12, tilt=8, seed=6)
    walk("slow", "091_14", 1.4, 3.6, 1, 22, hunch=16, nod=20, tilt=6, sway=5, seed=7)
    walk("sore", "091_21", 1.4, 3.6, 1, 30, arms=out_front(-14, .5, 45), hunch=8, nod=6, tilt=-9, seed=8)
    # ---- the ones that run
    walk("jog", "091_17", 0.8, 2.2, 1, 11, arms=out_front(-8, .45, 40), hunch=18, nod=2, tilt=8, seed=11)
    walk("run", "035_18", 0.55, 0.95, floor="still", arms=out_front(6, .35), hunch=12, nod=0, tilt=-6, loll=4, seed=12)
    walk("runB", "016_45", 0.5, 0.9, floor="still", hunch=16, nod=-4, tilt=9, loll=4, seed=13)
    # ---- over what is in the way
    t = style(straight(load(h, "127_26", 0.24, 1.35)), hunch=8, seed=14)
    put("leap", t, False, t.P[-1, 2] - t.P[0, 2], "still")
    # ---- at arm's length
    put("grab", grab(h, 0))
    put("clawL", grab(h, 1))
    put("clawR", grab(h, 2))
    put("planks", pull(h), True)
    # ---- standing about
    t = straight(load(h, "140_02", 4.7, 7.7))
    t = seam(t, 24)
    t.P[:, [0, 2]] *= 0.35
    put("stand", style(t, hunch=6, nod=16, tilt=10, sway=3, seed=21), True)
    t = straight(load(h, "139_04", 4.9, 7.3))
    t = seam(t, 20)
    t.P[:, [0, 2]] -= t.P[:1, [0, 2]]
    put("stare", style(t, hunch=4, nod=6, tilt=-12, seed=22), True)
    # ---- up from the floor
    for name, s, a, b in (("riseA", "140_01", 0.9, 5.3), ("riseB", "140_02", 1.2, 5.6), ("riseC", "140_08", 0.6, 5.2)):
        t = load(h, s, a, b)
        y = t.heading()[-1] if name != "riseC" else t.heading()[-1]
        t = t.turn(-y)
        t.P[:, [0, 2]] -= t.P[-1:, [0, 2]]
        put(name, style(t, loll=3, seed=23), False, 0, "lie")
    # ---- without legs
    t, step = crawl(h)
    put("crawl", t, True, step, "lie")
    t2 = crawl(h)[0]
    k = ease(len(t2), [(0, 0), (.5, 1), (.9, 1), (1.7, 0), (3, 0)])
    t2.P[:] = t2.P[:1] + np.array([0, 0.02, 0.1]) * k[:, None]
    t2 = lean(t2, SPINE, X, -14 * k)
    t2 = reach(t2, "R", 60 - 20 * k, 10, np.minimum(1, k * 1.3), bend=30, droop=10)
    put("crawlbite", halves(fingers(t2, (30, 48), seed=10)), False, 0, "lie")
    # ---- knocked back
    t = straight(load(h, "076_11", 0.5, 1.6)).turn(np.pi)
    t.P[:, [0, 2]] -= t.P[:1, [0, 2]]
    put("back", style(lean(t, SPINE, X, -16), nod=-18, loll=8, seed=30), False, t.P[-1, 2] - t.P[0, 2])
    F = np.concatenate([quat(t.F) for t in takes]).astype(np.float32)
    P = np.concatenate([t.P for t in takes]).astype(np.float32)
    np.savez_compressed(out, F=F, P=P, names=np.array(names), info=np.array(info, np.float64))
    print(len(F), "frames in all")

if __name__ == "__main__":
    main(*sys.argv[1:3])
