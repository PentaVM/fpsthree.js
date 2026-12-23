"""People out of MakeHuman's own assets (all of them CC0): a body shaped by its targets, dressed, bound to
the crowd's bones. Units: metres, y up, facing +z, the ground at 0.

M is MakeHuman's data folder (the opt/makehuman/data of any 1.3 package)."""
import json, os, functools
import numpy as np

BONES = [("hip", None, "root"), ("sp1", "hip", "spine04"), ("sp2", "sp1", "spine03"), ("chest", "sp2", "spine02"),
    ("neck", "chest", "neck01"), ("head", "neck", "head"), ("jaw", "head", "jaw")]
for s in "LR":
    BONES += [("clav" + s, "chest", "clavicle." + s), ("arm" + s, "clav" + s, "upperarm01." + s), ("fore" + s, "arm" + s, "lowerarm01." + s),
        ("hand" + s, "fore" + s, "wrist." + s), ("fing" + s, "hand" + s, "finger3-1." + s), ("tip" + s, "fing" + s, "finger3-2." + s), ("thumb" + s, "hand" + s, "finger1-2." + s)]
for s in "LR":
    BONES += [("thigh" + s, "hip", "upperleg01." + s), ("calf" + s, "thigh" + s, "lowerleg01." + s), ("foot" + s, "calf" + s, "foot." + s), ("toe" + s, "foot" + s, "toe1-1." + s)]
NAMES = [b[0] for b in BONES]
IX = {n: i for i, n in enumerate(NAMES)}
PARENT = [IX[b[1]] if b[1] else -1 for b in BONES]

# which of MakeHuman's 139 bones goes with which of these: the nearest of its parents named here
_KEY = {b[2]: b[0] for b in BONES}
_KEY.update({"spine05": "hip", "spine01": "chest", "neck01": "neck", "neck02": "neck", "neck03": "neck"})
for s in "LR":
    _KEY.update({"finger%d-1.%s" % (k, s): "fing" + s for k in (2, 3, 4, 5)})
    _KEY.update({"finger%d-%d.%s" % (k, j, s): "tip" + s for k in (2, 3, 4, 5) for j in (2, 3)})
    _KEY.update({"finger1-1." + s: "hand" + s, "finger1-2." + s: "thumb" + s, "toe1-1." + s: "toe" + s, "shoulder01." + s: "clav" + s, "breast." + s: "chest", "pelvis." + s: "hip"})
    _KEY.update({"toe%d-1.%s" % (k, s): "toe" + s for k in (2, 3, 4, 5)})

# where a limb comes off: [bone it is cut on, how far along it, the cut's own number, the number of the cut above it]
CUTS = [("neck", 0.55, "head", 1, 0), ("armL", 0.42, "foreL", 2, 0), ("foreL", 0.4, "handL", 3, 2), ("armR", 0.42, "foreR", 4, 0), ("foreR", 0.4, "handR", 5, 4),
    ("thighL", 0.5, "calfL", 6, 0), ("calfL", 0.38, "footL", 7, 6), ("thighR", 0.5, "calfR", 8, 0), ("calfR", 0.38, "footR", 9, 8)]

class Data:
    def __init__(self, folder):
        self.at = folder
        z = np.load(folder + "/3dobjs/base.npz")
        self.rest = z["coord"].astype(np.float64)
        self.faces = z["fvert"].astype(int)
        self.uv = z["texco"].astype(np.float64)
        self.fuv = z["fuvs"].astype(int)
        self.group = z["group"].astype(int)
        w = json.load(open(folder + "/rigs/default_weights.mhw"))["weights"]
        sk = json.load(open(folder + "/rigs/default.mhskel"))
        self.joints = sk["joints"]
        self.bone_of = {}
        for b in sk["bones"]:
            k = b
            while k and k not in _KEY:
                k = sk["bones"][k]["parent"]
            self.bone_of[b] = _KEY[k] if k else "hip"
        self.head_of = {b: v["head"] for b, v in sk["bones"].items()}
        self.tail_of = {b: v["tail"] for b, v in sk["bones"].items()}
        W = np.zeros((len(self.rest), len(NAMES)))
        for b, l in w.items():
            for v, x in l:
                W[int(v), IX[self.bone_of[b]]] += x
        W[W.sum(1) == 0, 0] = 1.0
        self.W = W / W.sum(1, keepdims=True)

    @functools.lru_cache(maxsize=400)
    def target(self, name):
        i, d = [], []
        for l in open(self.at + "/targets/" + name + ".target", errors="ignore"):
            if l[0] in "#\n":
                continue
            a = l.split()
            i.append(int(a[0])); d.append([float(x) for x in a[1:4]])
        return np.array(i, int), np.array(d, float).reshape(-1, 3)

    def shape(self, who):
        """who: gender, age ("young"/"old" or a share of old), muscle and weight (-1..1), height (-1..1), race, face {target: how much}"""
        v = self.rest.copy()
        def add(n, k):
            if k > 1e-4 and os.path.exists(self.at + "/targets/" + n + ".target"):
                i, d = self.target(n)
                v[i] += d * k
        def two(x, lo, mid, hi):
            return [(lo, -x), (mid, 1 + x)] if x < 0 else [(mid, 1 - x), (hi, x)]
        g = who["gender"]
        for age, ka in (("young", 1 - who["old"]), ("old", who["old"])):
            for r, kr in who["race"].items():
                add("macrodetails/%s-%s-%s" % (r, g, age), ka * kr)
            for m, km in two(who["muscle"], "minmuscle", "averagemuscle", "maxmuscle"):
                for w, kw in two(who["weight"], "minweight", "averageweight", "maxweight"):
                    k = ka * km * kw
                    add("macrodetails/universal-%s-%s-%s-%s" % (g, age, m, w), k)
                    h = who.get("height", 0.0)
                    add("macrodetails/height/%s-%s-%s-%s-%s" % (g, age, m, w, "maxheight" if h > 0 else "minheight"), k * abs(h))
                    p = who.get("fair", 0.0)
                    add("macrodetails/proportions/%s-%s-%s-%s-%s" % (g, age, m, w, "idealproportions" if p > 0 else "uncommonproportions"), k * abs(p))
        for n, k in who.get("face", {}).items():
            add(n, k)
        return v

def fit(D, path, human):
    """A garment on a body: {pos, faces, uv, fuv, W, hides}."""
    refs, cut = [], []
    scale = [None] * 3
    obj = None
    mode = ""
    for l in open(path, errors="ignore"):
        a = l.split()
        if not a or a[0][0] == "#":
            continue
        if a[0] in ("x_scale", "y_scale", "z_scale"):
            scale["xyz".index(a[0][0])] = (int(a[1]), int(a[2]), float(a[3]))
        elif a[0] == "obj_file":
            obj = os.path.join(os.path.dirname(path), a[1])
        elif a[0] == "verts":
            mode = "verts"
        elif a[0] == "delete_verts":
            mode = "cut"
        elif mode == "verts" and (a[0].lstrip("-").isdigit()):
            refs.append([float(x) for x in a] if len(a) >= 9 else [int(a[0])] * 3 + [1, 0, 0, 0, 0, 0])
        elif mode == "cut" and a[0].isdigit():
            k = 0
            while k < len(a):
                if k + 2 < len(a) and a[k + 1] == "-":
                    cut += range(int(a[k]), int(a[k + 2]) + 1); k += 3
                else:
                    cut.append(int(a[k])); k += 1
    r = np.array(refs)
    ix, w, o = r[:, :3].astype(int), r[:, 3:6], r[:, 6:9]
    s = np.array([abs(human[c[0]][k] - human[c[1]][k]) / c[2] if c else 1.0 for k, c in enumerate(scale)])
    pos = sum(human[ix[:, k]] * w[:, k, None] for k in range(3)) + o * s
    W = np.clip(sum(D.W[ix[:, k]] * w[:, k, None] for k in range(3)), 0, None)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    f, fu, uv = [], [], []
    for l in open(obj, errors="ignore"):
        a = l.split()
        if not a:
            continue
        if a[0] == "vt":
            uv.append([float(a[1]), float(a[2])])
        elif a[0] == "f":
            t = [x.split("/") for x in a[1:]]
            q = [int(x[0]) - 1 for x in t]; u = [int(x[1]) - 1 for x in t]
            if len(q) == 3:
                q.append(q[0]); u.append(u[0])
            f.append(q); fu.append(u)
    return {"pos": pos, "faces": np.array(f), "uv": np.array(uv), "fuv": np.array(fu), "W": W, "hides": np.array(cut, int)}

def tris(faces, fuv):
    """Quads (a triangle repeats its first corner) as triangles."""
    q = faces[:, 3] != faces[:, 0]
    t = np.concatenate([faces[:, :3], faces[q][:, [0, 2, 3]]])
    u = np.concatenate([fuv[:, :3], fuv[q][:, [0, 2, 3]]])
    return t, u

def normals(pos, t):
    n = np.zeros_like(pos)
    c = np.cross(pos[t[:, 1]] - pos[t[:, 0]], pos[t[:, 2]] - pos[t[:, 0]])
    for k in range(3):
        np.add.at(n, t[:, k], c)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)

def bones(D, human):
    """Each bone's head, and where it ends."""
    j = lambda n: human[D.joints[n]].mean(0)
    h = np.array([j(D.head_of[b[2]]) for b in BONES])
    end = {}
    for n, _p, b in BONES:
        end[n] = j(D.tail_of[b])
    end["head"] = j(D.tail_of["head"])
    return h, end

def frames(h, end):
    """Each bone's frame at rest: -y along it, x its hinge (as moves.py has them)."""
    def f(down, x):
        y = -down / np.linalg.norm(down)
        x = x - y * (x @ y)
        x /= np.linalg.norm(x)
        return np.stack([x, y, np.cross(x, y)], -1)
    T = np.tile(np.eye(3), (len(NAMES), 1, 1))
    at = lambda n: h[IX[n]]
    for s, k in (("L", 1.0), ("R", -1.0)):
        up, fo = at("fore" + s) - at("arm" + s), at("hand" + s) - at("fore" + s)
        fold = fo - up * (fo @ up) / (up @ up)
        x = np.cross(-up, -fold)
        T[IX["arm" + s]] = f(up, x)
        T[IX["fore" + s]] = f(fo, T[IX["arm" + s]][:, 0])
        thumb = at("thumb" + s) - at("hand" + s)
        ha = at("fing" + s) - at("hand" + s)
        hx = -k * (thumb - ha * (thumb @ ha) / (ha @ ha))
        T[IX["hand" + s]] = f(ha, hx)
        T[IX["fing" + s]] = f(at("tip" + s) - at("fing" + s), hx)
        T[IX["tip" + s]] = f(end["tip" + s] - at("tip" + s), hx)
        T[IX["thumb" + s]] = f(end["thumb" + s] - at("thumb" + s), hx)
        toe = (at("toe" + s) - at("foot" + s)) * [1, 0, 1]
        side = np.cross([0, 1.0, 0], toe)
        T[IX["foot" + s]] = f(toe, side)
        T[IX["toe" + s]] = f(toe, side)
        half = side / np.linalg.norm(side) + [1.0, 0, 0]
        T[IX["thigh" + s]] = f(at("calf" + s) - at("thigh" + s), half)
        T[IX["calf" + s]] = f(at("foot" + s) - at("calf" + s), half)
    return T

def pose(h, T, F, P, sole):
    """The bones' turns and places on this body (frames, bones, 3x3 and 3) for a take's frames; `sole`: points of the
    feet at rest {bone: [points]} that shall not go under the floor."""
    n = len(F)
    W = F @ np.swapaxes(T, 1, 2)
    leg = np.linalg.norm(h[IX["calfL"]] - h[IX["thighL"]]) + np.linalg.norm(h[IX["footL"]] - h[IX["calfL"]])
    mid = (h[IX["thighL"]] + h[IX["thighR"]]) / 2 - h[0]
    p = np.zeros((n, len(NAMES), 3))
    p[:, 0] = P * leg - np.einsum("tij,j->ti", W[:, 0], mid)
    for i in range(1, len(NAMES)):
        a = PARENT[i]
        p[:, i] = p[:, a] + np.einsum("tij,j->ti", W[:, a], h[i] - h[a])
    return W, p, leg

def lowest(h, W, p, sole):
    lo = np.full(len(W), 1e9)
    for b, pts in sole.items():
        q = np.einsum("tij,kj->tki", W[:, b], pts - h[b])[:, :, 1] + p[:, b, 1, None]
        lo = np.minimum(lo, q.min(1))
    return lo

def skin(h, W, p):
    """What takes a point at rest to its place: (frames, bones, 3, 4)."""
    t = p - np.einsum("tbij,bj->tbi", W, h)
    return np.concatenate([W, t[..., None]], -1)
