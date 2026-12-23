"""Where each gun takes its accessories: python tools/mounts.py  (numpy, scipy)

Splits what comes off a gun (its own optic, its folding sights) into nodes of their own in
assets/guns/<id>.glb, measures the surfaces the accessories stand on and writes data/mounts.json.
Millimetres here, metres there. Runs again over its own result without harm.
"""
import json, os, struct, sys
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
GUNS = os.path.join(ROOT, "assets", "guns")
T = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
C = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

# top: the stretch a sight may stand on [ahead, back], where it stands by itself, and the rail to
#      lay there (part, middle) where the gun has none
# off: what comes off, by primitive: connected pieces, or a test on a triangle's corners
# iron: where a pair of folding sights goes when nothing of the gun's own is left to aim with
# under: the grip's place; side: the light's, by its middle (z, y)
GUN = {
    "ar15": dict(own="scope", move=(-50, 20), top=(-430, 40, -55), iron=(-440, 45), under=-300, side=(-440, 0), muzzle=None),
    "ak47": dict(own="iron", top=(-45, 25, -10), rail=("rail_l", -10), under=-270, side=(-425, -3), muzzle=("supp", 1.1)),
    "m4a1": dict(own="iron", top=(-110, 40, -20), rail=("rail_x", -32), under=-265, side=(-452, 2), muzzle=("supp", 1.0),
                 off={"irons": {1: lambda t: (t[:, :, 1].max(1) > 78) & (t[:, :, 2].min(1) > -136) & (t[:, :, 2].max(1) < 68) | (t[:, :, 0].max(1) < -17.5) & (t[:, :, 1].min(1) > 48)}}),
    "l119a2": dict(own="iron", top=(-318, 12, -25), under=-245, side=(-325, 0), muzzle=("supp", 1.0), true=True),
    "urgi": dict(own="iron", top=(-395, 12, -25), under=-300, side=(-392, 0), muzzle=("supp", 1.0), true=True, bore=-0.0016),
    "ak105": dict(own="iron", top=(-385, 10, -45), under=-290, side=(-380, 0), muzzle=("supp", 1.0), true=True, bore=0.0035),
    "scarl": dict(own="iron", top=(-290, 60, 5), under=-265, side=(-412, 0), muzzle=("supp", 1.0), off={"irons": {2: [8, 18, 22, 25, 29, 30, 31, 34]}}),
    "m14": dict(own="iron", bare=True, top=(-95, -25, -50), rail=("rail_l", -60), under=-330, side=(-475, 0), muzzle=("supp", 1.1)),
    "m1014": dict(own="iron", top=(-128, -38, -45), under=-300, side=(-470, -40), muzzle=("supp_s", 1.0)),
    "rifle1": dict(own="dot", move=(-28, 45), top=(-90, -20, -55), iron=(-290, -15), side=(-235, 25), muzzle=("supp", 1.1),
                   off={"optic": {3: [5, 6, 7, 9, 10, 11, 25, 26, 30, 45, 68, 69, 71, 76, 77, 78], 4: [63]}}),
    "rem31": dict(own="iron", top=(-128, -52, -60), rail=("rail_l", -90), under=-400, side=(-620, 0), muzzle=("supp_s", 1.0)),
    "m16a2": dict(own="iron", top=(-80, 0, -30), rail=("rail_l", -45), under=-290, side=(-500, 0), muzzle=("supp", 1.0)),
    "g36c": dict(own="iron", top=(-63, 13, -20), rail=("rail_l", -25), under=-235, side=(-310, 5), muzzle=("supp", 1.0)),
    "g36k": dict(own="scope", top=(-48, 28, 0), rail=("rail_l", -10), iron=(-56, 40), under=-310, side=(-365, -5), muzzle=("supp", 1.0),
                 off={"optic": {3: [0, 5]}}),
    "l85a2": dict(own="iron", top=(82, 158, 84), rail=("rail_l", 120), under=-165, side=(-205, -5), muzzle=("supp", 1.0),
                  off={"irons": {2: [3, 4, 5, 10]}}),
    "aug": dict(own="scope", top=(-43, 33, 30), rail=("rail_l", -5), iron=(-52, 45), side=(-235, 0), muzzle=("supp", 1.0),
                off={"optic": {2: [8], 3: [7, 10, 15, 16, 17, 18, 19]}}),
    "sig556": dict(own="iron", top=(-430, -10, -10), under=-330, side=(-420, -10), muzzle=("supp", 1.0)),
    "r870": dict(own="iron", top=(-113, -37, -60), rail=("rail_l", -75), under=-300, side=(-480, 3), muzzle=("supp_s", 1.0)),
    "maverick": dict(own="iron", top=(-118, -42, -50), rail=("rail_l", -80), under=-360, side=(-520, -27), muzzle=("supp_s", 0.9)),
    "svd": dict(own="scope", top=(-48, 28, -20), rail=("rail_l", -10), iron=(-56, 38), under=-330, side=(-460, 10), muzzle=("supp", 1.1)),
    "sr25": dict(own="scope", move=(-40, 25), top=(-440, 15, -20), iron=(-430, 30), under=-320, side=(-420, 0), muzzle=("supp", 1.1)),
    "m82": dict(own="scope", move=(-60, 40), top=(-520, -10, -20), iron=(-520, -6), under=-330, side=(-520, 0),
                off={"optic": {1: [1, 2, 7, 8, 9, 10, 11, 12, 16, 17, 20, 21, 28, 189, 190, 191, 192, 193, 194]}}),
    "uzi": dict(own="iron", top=(37, 113, 52), rail=("rail_l", 75), under=-115, side=(-150, -5), muzzle=("supp", 1.0)),
    "mp5": dict(own="iron", top=(-73, 3, -20), rail=("rail_l", -35), under=-235, side=(-262, 0), muzzle=("supp", 1.0)),
    "ump45": dict(own="iron", top=(-55, 13, 0), under=-235, side=(-265, 0), muzzle=("supp", 1.1)),
    "vector": dict(own="iron", top=(-240, 40, -40), under=-225, side=(-225, 10), muzzle=("supp", 1.1),
                   off={"irons": {1: [19, 20, 27, 28, 32, 37, 38, 41, 93, 97, 99, 153]}}),
    "evo": dict(own="iron", top=(-180, 70, -20), under=-240, side=(-262, 0), muzzle=("supp", 1.0),
                off={"irons": {1: [5, 11, 12, 43, 44]}}),
    "g18": dict(own="iron", slide=25, unit=-75, muzzle=("supp_p", 1.0)),
    "m9": dict(own="iron", slide=18, unit=-88, muzzle=("supp_p", 1.0)),
    "deagle": dict(own="iron", slide=22, unit=-100, muzzle=("supp_p", 1.15)),
    "b93r": dict(own="iron", slide=12, muzzle=("supp_p", 1.0)),
    "tti": dict(own="iron", slide=22, unit=-70, muzzle=("supp_p", 1.0)),
    "p2011": dict(own="iron", slide=22, unit=-70, muzzle=("supp_p", 1.0)),
}


def quat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


class Glb:
    def __init__(self, id):
        self.path = os.path.join(GUNS, id + ".glb")
        b = open(self.path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        self.g = json.loads(b[20 : 20 + n])
        m = struct.unpack("<I", b[20 + n : 24 + n])[0]
        self.b = bytearray(b[28 + n : 28 + n + m])
        self.walk()

    def acc(self, i):
        a = self.g["accessors"][i]
        v = self.g["bufferViews"][a["bufferView"]]
        c, t = C[a["type"]], T[a["componentType"]]
        s = np.dtype(t).itemsize
        return np.ndarray((a["count"], c), t, bytes(self.b), v.get("byteOffset", 0) + a.get("byteOffset", 0), (v.get("byteStride") or s * c, s)).copy()

    def walk(self):
        self.prims, self.at = [], {}

        def go(i, M, path):
            nd = self.g["nodes"][i]
            L = np.eye(4)
            if "matrix" in nd:
                L = np.array(nd["matrix"]).reshape(4, 4).T
            else:
                L[:3, :3] = quat(nd.get("rotation", [0, 0, 0, 1])) * np.array(nd.get("scale", [1, 1, 1]))
                L[:3, 3] = nd.get("translation", [0, 0, 0])
            W = M @ L
            path = path + [nd.get("name", "")]
            if nd.get("name"):
                self.at[nd["name"]] = W[:3, 3] * 1000
            if "mesh" in nd:
                for p in self.g["meshes"][nd["mesh"]]["primitives"]:
                    v = self.acc(p["attributes"]["POSITION"]).astype(float)
                    f = (self.acc(p["indices"])[:, 0].astype(int) if "indices" in p else np.arange(len(v))).reshape(-1, 3)
                    self.prims.append(dict(path=path, node=i, p=p, f=f, t=((v @ W[:3, :3].T + W[:3, 3]) * 1000)[f]))
            for c in nd.get("children", []):
                go(c, W, path)

        self.root = self.g["scenes"][self.g.get("scene", 0)]["nodes"][0]
        go(self.root, np.eye(4), [])

    def put(self, data, kind, comp, target, **more):
        while len(self.b) % 4:
            self.b.append(0)
        g = self.g
        g["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": data.nbytes, "target": target})
        self.b += data.tobytes()
        g["accessors"].append({"bufferView": len(g["bufferViews"]) - 1, "componentType": comp, "count": len(data), "type": kind, **more})
        return len(g["accessors"]) - 1

    def split(self, name, which):
        """The triangles picked from each primitive become the node `name`, under the gun's root."""
        g = self.g
        kids = []
        for i, pick in which.items():
            q = self.prims[i]
            m = pick(q["t"]) if callable(pick) else np.isin(pieces(q["t"]), pick)
            p, f = q["p"], q["f"]
            used, new = np.unique(f[m], return_inverse=True)
            attrs = {}
            for k, a in p["attributes"].items():
                d = self.acc(a)[used]
                src = g["accessors"][a]
                more = {"min": d.min(0).tolist(), "max": d.max(0).tolist()} if k == "POSITION" else {}
                if src.get("normalized"):
                    more["normalized"] = True
                attrs[k] = self.put(d, src["type"], src["componentType"], 34962, **more)
            g["meshes"].append({"name": name, "primitives": [{**p, "attributes": attrs, "indices": self.put(new.reshape(-1).astype("<u4"), "SCALAR", 5125, 34963)}]})
            p["indices"] = self.put(f[~m].reshape(-1).astype("<u4"), "SCALAR", 5125, 34963)
            nd = {k: v for k, v in g["nodes"][q["node"]].items() if k in ("matrix", "rotation", "translation", "scale")}
            g["nodes"].append({**nd, "name": "%s_%d" % (name, i), "mesh": len(g["meshes"]) - 1})
            kids.append(len(g["nodes"]) - 1)
            print("  ", name, "from primitive", i, int(m.sum()), "of", len(m), "triangles")
        g["nodes"].append({"name": name, "children": kids})
        g["nodes"][self.root].setdefault("children", []).append(len(g["nodes"]) - 1)

    def save(self):
        while len(self.b) % 4:
            self.b.append(0)
        self.g["buffers"][0]["byteLength"] = len(self.b)
        j = json.dumps(self.g, separators=(",", ":")).encode()
        j += b" " * (-len(j) % 4)
        with open(self.path, "wb") as o:
            o.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(self.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(self.b), b"BIN\0") + self.b)


def pieces(t):
    v = np.round(t.reshape(-1, 3) / 1000, 4)
    u, inv = np.unique(v, axis=0, return_inverse=True)
    e = inv.ravel().reshape(-1, 3)
    r, c = np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 2]]
    _, l = connected_components(sp.coo_matrix((np.ones(len(r)), (r, c)), shape=(len(u),) * 2), directed=False)
    return l[e[:, 0]]


def ray(t, o, axis):
    """How far along an axis the mesh is first met coming from beyond it: the greatest coordinate."""
    a, b = [i for i in range(3) if i != axis]
    p = t[:, :, [a, b]] - np.array([o[a], o[b]])
    d = lambda i, j: p[:, i, 0] * p[:, j, 1] - p[:, i, 1] * p[:, j, 0]
    w = np.stack([d(1, 2), d(2, 0), d(0, 1)], 1)
    s = w.sum(1)
    ok = (np.abs(s) > 1e-9) & ((w >= 0).all(1) | (w <= 0).all(1))
    return ((w[ok] / s[ok, None]) * t[ok][:, :, axis]).sum(1)


def highest(t, z, xs=(-4, 0, 4)):
    h = [ray(t, (x, 0, z), 1) for x in xs]
    h = [q.max() for q in h if len(q)]
    return max(h) if h else np.nan


def line(t, z0, z1):
    """The surface between two places as a straight line: its height in the middle (touching at its highest), its slope."""
    z = np.arange(z0, z1 + 0.1, 3.0)
    y = np.array([highest(t, q) for q in z])
    z, y = z[~np.isnan(y)], y[~np.isnan(y)]
    top = y > np.median(y) - 4 # (slots and screws are no slope)
    k = np.polyfit(z[top], y[top], 1)[0]
    c = (z0 + z1) / 2
    return float((y - k * (z - c)).max()), float(k)


W = json.load(open(os.path.join(ROOT, "data", "weapons.json")))["weapons"]
out = {}
only = sys.argv[1:]
for id, d in GUN.items():
    if only and id not in only:
        continue
    G = Glb(id)
    if d.get("off") and not any(n in G.at for n in d["off"]):
        print(id)
        for n, w in d["off"].items():
            G.split(n, w)
        G.save()
        G = Glb(id)
    away = {"mag", "optic", "irons", "scope", "sights", "round", "suppressor"}
    mats = [m.get("name", "") for m in G.g["materials"]]
    holo = lambda q: mats[q["p"].get("material", 0)] in ("Sight_Low", "Glass_Low")
    still = np.concatenate([q["t"] for q in G.prims if not away & set(q["path"]) and "slide" not in q["path"] and not holo(q)])
    slide = [q["t"] for q in G.prims if "slide" in q["path"]]
    o = {"own": d["own"]}
    if "top" in d:
        a, b, at = d["top"]
        if "rail" in d:
            part, c = d["rail"]
            half = {"rail_s": 28, "rail_l": 58, "rail_x": 98}[part]
            # laid level: 7 mm over the highest place, its 16 mm deep body closing what falls away
            z = np.arange(c - half, c + half + 0.1, 3.0)
            h = np.array([highest(still, q) for q in z])
            h = h[h > np.nanmedian(h) - 6]
            y, k = float(max(np.nanmin(h) + 7.4, min(np.nanmax(h) + 7.4, np.nanmin(h) + 15))), 0.0
            print("  ", id, "rail over", round(np.nanmin(h), 1), round(np.nanmax(h), 1))
            o["rail"] = {"part": part, "z": c / 1000}
        else:
            y, k = line(still, a - 20, b + 20)
            c = (a - 20 + b + 20) / 2
        o["top"] = {"z": [a / 1000, b / 1000], "at": at / 1000, "y": round((y + k * (at - c)) / 1000, 5), "slope": round(k, 5)}
        if "iron" in d:
            ends = []
            for q in d["iron"]:
                y = o["top"]["y"] * 1000 if "rail" in d else line(still, q - 13, q + 13)[0]
                ends.append([q / 1000, round(y / 1000, 5)])
            o["iron"] = ends
    if "slide" in d:
        h = [highest(np.concatenate(slide), q) for q in np.arange(d["slide"] - 21, d["slide"] + 22, 3.0)]
        o["micro"] = {"z": d["slide"] / 1000, "y": round(float(np.nanmedian(h)) / 1000, 5)} # (set level)
    if "under" in d:
        pump = id in ("rem31", "r870", "maverick")
        m = np.concatenate(slide) if pump else still
        low = [-(ray(m * [1, -1, 1], (x, 0, d["under"] + dz), 1).max()) for x in (-3, 0, 3) for dz in (-14, 0, 14) if len(ray(m, (x, 0, d["under"] + dz), 1))]
        o["under"] = {"z": d["under"] / 1000, "y": round(min(low) / 1000, 5), "pump": pump}
    if "unit" in d:
        m = still if id != "deagle" else np.concatenate([still] + slide)
        low = [-(ray(m * [1, -1, 1], (x, 0, d["unit"] + dz), 1).max()) for x in (-3, 3) for dz in (-15, 0, 15) if len(ray(m, (x, 0, d["unit"] + dz), 1))]
        o["unit"] = {"z": d["unit"] / 1000, "y": round(min(low) / 1000, 5)}
    if "side" in d:
        z, y = d["side"]
        m = still if not slide or id not in ("rem31", "r870", "maverick") else np.concatenate([still] + slide)
        far = [ray(m, (0, y + dy, z + dz), 0) for dy in (-6, 0, 6) for dz in (-10, 0, 10)]
        o["side"] = {"z": z / 1000, "y": y / 1000, "x": round(max(q.max() for q in far if len(q)) / 1000, 5)}
    if d.get("bare"):
        o["bare"] = True
    if d.get("move"):
        o["move"] = [v / 1000 for v in d["move"]]
    if d.get("muzzle"):
        # the bore, through the middle of the barrel's end
        part, size = d["muzzle"]
        w = W[id]
        s, cz = w["scale"], w["def"].get("carryZ", 0)
        e = (w["P"]["muzzle"][2] - cz) * 1000 / s
        everything = np.concatenate([q["t"] for q in G.prims if not {"optic", "scope", "sights"} & set(q["path"])])
        z, y = [], []
        for q in np.arange(e + 3, e + (24 if part == "supp_p" else 80), 3.0):
            for x in (-1.5, 1.5):
                h = ray(everything, (x, 0, q), 1)
                h = h[np.abs(h) < (17 if part == "supp_p" else 13)]
                if len(h) > 1 and h.max() > 1 and h.min() < -1:
                    z.append(q)
                    y.append((h.max() + h.min()) / 2)
        z, y = np.array(z), np.array(y)
        k, c = (0.0, 0.0) if len(z) < 8 or part == "supp_p" else np.polyfit(z, y, 1)
        if abs(k) < 0.008 or abs(k) > 0.09 or d.get("true"):
            k = 0.0
        k = float(np.clip(k, -0.025, 0.025)) # (some barrels are modelled drooping: half way between them and level)
        long, r = {"supp": (150, 19), "supp_p": (128, 16.5), "supp_s": (190, 25)}[part]
        o["muzzle"] = {"part": part, "size": size, "z": round((e - (20 if id in ("m1014", "maverick") else 0)) / 1000, 5), "y": d.get("bore", 0.0), "slope": round(float(k), 5), "long": long * size / 1000}
        # does it stand before the gun's own iron sights?
        if o["own"] == "iron":
            a = w["aim"]
            tilt = np.tan(a["pitch"])
            eye = (-a["pos"][1] * 1000 / s, (-a["pos"][2] - cz) * 1000 / s)
            far = e - long * size
            o["muzzle"]["blocks"] = bool(eye[0] - tilt * (eye[1] - far) * 1.0 < r * size + float(k) * (far - e) + 1.5)
        print("  ", id, "bore", len(z), "slope", round(float(k), 4), "at", np.round(np.median(y), 1) if len(y) else None, "blocks", o["muzzle"].get("blocks"))
    out[id] = o
    print(id, json.dumps({k: v for k, v in o.items() if k != "own"}))
D = os.path.join(ROOT, "data", "mounts.json")
if only: # python tools/mounts.py <id ...>: those alone, the rest as it was
    out = {**json.load(open(D)), **out}
json.dump(out, open(D, "w"), separators=(",", ":"))
