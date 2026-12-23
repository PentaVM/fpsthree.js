"""Guns out of an Unreal package into the game's own form (assets/guns/<id>.glb + assets/guns/tex):

    python tools/unreal/guns.py <folder tools/unreal/uex exported to> [id ...]

Weapon space, as every other gun's: metres, the bore on the z axis, the muzzle toward -z, +y up,
+x the ejection side, the trigger at z 0. Each triangle goes to the part its bone moves (bolt,
trigger, charging handle...), so nothing is cut by hand. Unreal's x/z/y become -x/y/-z here.
"""
import io, json, os, struct, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb import Glb

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "assets", "guns")
TEX = os.path.join(ROOT, "tex")
Image.MAX_IMAGE_PIXELS = None


def find(folder, name):
    for d, _, fs in os.walk(folder):
        if name in fs:
            return os.path.join(d, name)
    raise SystemExit("not there: %s in %s" % (name, folder))


class Out:
    """A glb whose pictures are files beside it, shared by whoever uses them."""

    def __init__(self, name):
        self.g = {"asset": {"version": "2.0", "generator": "tools/unreal"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"name": name}], "meshes": [], "materials": [], "textures": [], "images": [], "samplers": [{"magFilter": 9729, "minFilter": 9987}], "accessors": [], "bufferViews": [], "buffers": [{}]}
        self.b = bytearray()
        self.mats = {}

    def node(self, name, at=(0, 0, 0), parent=0, **more):
        self.g["nodes"].append({"name": name, "translation": [float(v) for v in at], **more})
        self.g["nodes"][parent].setdefault("children", []).append(len(self.g["nodes"]) - 1)
        return len(self.g["nodes"]) - 1

    def put(self, a, kind, comp, target):
        while len(self.b) % 4:
            self.b.append(0)
        self.g["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": a.nbytes, "target": target})
        self.b += a.tobytes()
        o = {"bufferView": len(self.g["bufferViews"]) - 1, "componentType": comp, "count": len(a), "type": kind}
        if kind == "VEC3":
            o.update(min=a.min(0).tolist(), max=a.max(0).tolist())
        self.g["accessors"].append(o)
        return len(self.g["accessors"]) - 1

    def tex(self, file):
        g = self.g
        for i, im in enumerate(g["images"]):
            if im["uri"] == file:
                return {"index": i}
        g["images"].append({"uri": file})
        g["textures"].append({"sampler": 0, "source": len(g["images"]) - 1})
        return {"index": len(g["textures"]) - 1}

    def mat(self, name, maps, **more):
        if name not in self.mats:
            m = {"name": name, "pbrMetallicRoughness": {}}
            p = m["pbrMetallicRoughness"]
            if maps.get("b"):
                p["baseColorTexture"] = self.tex(maps["b"])
            if maps.get("orm"):
                p["metallicRoughnessTexture"] = self.tex(maps["orm"])
                m["occlusionTexture"] = self.tex(maps["orm"])
            if maps.get("n"):
                m["normalTexture"] = self.tex(maps["n"])
            if maps.get("e"):
                m["emissiveTexture"] = self.tex(maps["e"])
                m["emissiveFactor"] = [1, 1, 1]
            p.update(more.pop("pbr", {}))
            m.update(more)
            self.g["materials"].append(m)
            self.mats[name] = len(self.g["materials"]) - 1
        return self.mats[name]

    def prim(self, v, n, uv, f, mat):
        """Only the vertices its triangles use."""
        used, new = np.unique(f, return_inverse=True)
        at = {"POSITION": self.put(v[used].astype("<f4"), "VEC3", 5126, 34962), "NORMAL": self.put(n[used].astype("<f4"), "VEC3", 5126, 34962), "TEXCOORD_0": self.put(uv[used].astype("<f4"), "VEC2", 5126, 34962)}
        return {"attributes": at, "indices": self.put(new.reshape(-1).astype("<u4"), "SCALAR", 5125, 34963), "material": mat}

    def mesh(self, node, prims):
        self.g["meshes"].append({"name": self.g["nodes"][node]["name"], "primitives": prims})
        self.g["nodes"][node]["mesh"] = len(self.g["meshes"]) - 1

    def save(self, path):
        while len(self.b) % 4:
            self.b.append(0)
        self.g["buffers"][0]["byteLength"] = len(self.b)
        g = {k: v for k, v in self.g.items() if v or k in ("scene",)}
        j = json.dumps(g, separators=(",", ":")).encode()
        j += b" " * (-len(j) % 4)
        with open(path, "wb") as o:
            o.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(self.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(self.b), b"BIN\0") + self.b)


# ---------------------------------------------------------------- pictures
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=%d
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/normal_map=%d
mipmaps/generate=true
roughness/mode=0
process/fix_alpha_border=false
detect_3d/compress_to=0
"""


def picture(job):
    """What came (png) as the game keeps it: lossless; a relief's green turned to glTF's hand."""
    src, dst, kind, res, fine = job
    if not os.path.exists(dst):
        im = Image.open(src)
        if kind == "n":
            a = np.asarray(im.convert("RGB")).copy()
            a[..., 1] = 255 - a[..., 1]
            a[..., 2] = 255
            im = Image.fromarray(a)
        elif kind == "ba":
            im = im.convert("RGBA")
        else:
            im = im.convert("RGB")
        im.save(dst, "WEBP", lossless=True, quality=60, method=3, exact=True)
    if not os.path.exists(dst + ".import"):  # (Godot fills it in; written anew, it would compress it all again)
      with open(dst + ".import", "w") as o:
        # (Basis: one file for the computer and the telephone, as good as BC7 here (54 dB) and half its size;
        # the guns' own reliefs stay as BC5 and EAC, which keep three to seven decibels more of them)
        o.write(IMPORT % (res, 2 if kind == "n" and fine else 4, 1 if kind == "n" else 2))
    return os.path.basename(dst), os.path.getsize(dst)


JOBS = {}


def want(src, out, kind, folder=TEX, res="res://assets/guns/tex/", fine=True):
    JOBS[os.path.join(folder, out)] = (src, os.path.join(folder, out), kind, res + out, fine)
    return "tex/" + out


def run_pictures():
    os.makedirs(TEX, exist_ok=True)
    with ProcessPoolExecutor(4) as ex:
        t = 0
        for n, s in ex.map(picture, JOBS.values()):
            t += s
    print(len(JOBS), "pictures", round(t / 1e6, 1), "MB")


# ---------------------------------------------------------------- the guns
class Gun:
    def __init__(self, path, bore, trig):
        self.G = Glb(path)
        self.o = np.array([0.0, bore, trig])
        self.bones = {n: self.at(self.G.W[i][:3, 3]) for n, i in self.G.names.items()}
        self.tris = []  # (material, bone, v, n, uv, f)
        for i, q, sk in self.G.prims:
            a = q["attributes"]
            v, n, uv = self.at(self.G.acc(a["POSITION"])), self.G.acc(a["NORMAL"]) * [-1, 1, -1], self.G.acc(a["TEXCOORD_0"])
            f = self.G.acc(q["indices"]).reshape(-1, 3).astype(int)
            m = self.G.g["materials"][q["material"]]["name"]
            if sk is None:
                self.tris.append((m, "", v, n, uv, f))
                continue
            j, w = self.G.acc(a["JOINTS_0"]), self.G.acc(a["WEIGHTS_0"])
            b = j[np.arange(len(j)), w.argmax(1)]
            names = [self.G.g["nodes"][k].get("name") for k in self.G.g["skins"][sk]["joints"]]
            fb = b[f[:, 0]]
            for k in np.unique(fb):
                self.tris.append((m, names[k], v, n, uv, f[fb == k]))

    def at(self, p):
        return (np.asarray(p, float) - self.o) * [-1, 1, -1]


def islands(v, f):
    """The connected pieces of a mesh, by where its corners are."""
    import scipy.sparse as sp
    from scipy.sparse.csgraph import connected_components
    u, inv = np.unique(np.round(v[f.reshape(-1)], 5), axis=0, return_inverse=True)
    e = inv.reshape(-1, 3)
    r, c = np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 2]]
    return connected_components(sp.coo_matrix((np.ones(len(r)), (r, c)), shape=(len(u),) * 2), directed=False)[1][e[:, 0]]


def take(parts, G, mat, box, to):
    """The loose pieces of a material that lie within a box, to a part of their own."""
    lo, hi = np.array(box[0]), np.array(box[1])
    out = []
    for m, v, n, uv, f in parts["body"]:
        if m == mat:
            l = islands(v, f)
            k = [i for i in range(l.max() + 1) if (v[f[l == i]].reshape(-1, 3).min(0) > lo).all() and (v[f[l == i]].reshape(-1, 3).max(0) < hi).all()]
            on = np.isin(l, k)
            if on.any():
                parts.setdefault(to, []).append((m, v, n, uv, f[on]))
                f = f[~on]
        if len(f):
            out.append((m, v, n, uv, f))
    parts["body"] = out


def raise_sights(parts, hinges, reach=0.0075):
    """Folding sights kept down: every piece past the hinge turns up about it, a quarter turn."""
    new = []
    for m, v, n, uv, f in parts["irons"]:
        if m not in hinges:
            new.append((m, v, n, uv, f))
            continue
        y, z = hinges[m]
        l = islands(v, f)
        for i in range(l.max() + 1):
            fi = f[l == i]
            if v[fi].reshape(-1, 3)[:, 2].max() < z + reach:
                new.append((m, v, n, uv, fi))
                continue
            d = v - [0, y, z]
            new.append((m, np.c_[d[:, 0], d[:, 2], -d[:, 1]] + [0, y, z], np.c_[n[:, 0], n[:, 2], -n[:, 1]], uv, fi))
    # (one mesh again for each material)
    by = {}
    for m, v, n, uv, f in new:
        by.setdefault(m, []).append((v, n, uv, f))
    parts["irons"] = []
    for m, q in by.items():
        o = np.cumsum([0] + [len(v) for v, *_ in q])
        parts["irons"].append((m, *(np.concatenate([x[i] for x in q]) for i in range(3)), np.concatenate([x[3] + o[i] for i, x in enumerate(q)])))


def solver(id, d, parts, folder):
    """The same gun, bare, for the web version's grip solver (template/.../viewmodel.js): body, magazine, bolt."""
    O = Out("gun")
    P = {k: v for k, v in d["points"].items()}
    P.update(d["hold"])
    P["rear"], P["front"] = d["sights"]
    O.g["nodes"][0]["extras"] = {"id": id, "points": P, "pivots": {}}
    O.g["materials"] = [{"name": "bare"}]
    for name, take_ in {"body": [k for k in parts if k not in ("mag", "rounds", "slide")], "mag": ["mag"], "slide": ["slide"]}.items():
        ps = [p for k in take_ if k in parts for p in parts[k]]
        O.mesh(O.node(name), [O.prim(v, n, uv, f, 0) for _, v, n, uv, f in ps])
    O.save(os.path.join(folder, id + ".glb"))


def build(id, d, src):
    base = os.path.join(src, d["from"])
    G = Gun(find(base, d["mesh"]), d["bore"], d["trig"])
    O = Out(id)
    parts = {}
    drop, move, by_mat = d.get("drop", []), d.get("move", {}), d.get("by_mat", {})
    for m, bone, v, n, uv, f in G.tris:
        if m in drop:
            continue
        part = by_mat.get(m) or move.get(bone, "body")
        parts.setdefault(part, []).append((m, v, n, uv, f))
    for name, (file, bone, folder) in d.get("extra", {}).items():
        X = Gun(find(os.path.join(src, folder), file), 0, 0)
        for m, _, v, n, uv, f in X.tris:
            parts.setdefault(name, []).append((m, v + G.bones[bone], n, uv, f))
    d["points"] = {k: (G.bones[q] if isinstance(q, str) else np.array(q, float)).tolist() for k, q in d["points"].items()}
    if d.get("tweak"):
        d["tweak"](parts, G)
    if SOLVER:
        solver(id, d, parts, SOLVER)
    nodes = {"body": 0}
    for part, ps in sorted(parts.items(), key=lambda q: q[0] == "rounds"):
        P = np.concatenate([v[np.unique(f)] for _, v, _, _, f in ps])
        c = np.zeros(3)
        if part in d["pivot"]:
            q = d["pivot"][part]
            c = G.bones[q] if isinstance(q, str) else np.array(q, float)
        elif part == "mag":
            c = (P.min(0) + P.max(0)) / 2
        up = np.zeros(3)
        if part == "rounds":  # (in the magazine: they go with it)
            up = c = home
        elif part == "mag":
            home = c
        i = nodes[part] = O.node(part, c - up, nodes["mag"] if part == "rounds" else 0)
        O.mesh(i, [O.prim(v - c, n, uv, f, O.mat(m, d["maps"](m), **d.get("mat", {}).get(m, {}))) for m, v, n, uv, f in ps])
        print("  %-8s %6d triangles  %s .. %s" % (part, sum(len(f) for *_, f in ps), np.round(P.min(0), 3), np.round(P.max(0), 3)))
    for n, q in d["points"].items():
        O.node(n, q)
    for n in ("sights",):
        O.node(n)
    os.makedirs(ROOT, exist_ok=True)
    O.save(os.path.join(ROOT, id + ".glb"))
    print(id, "bones", {k: np.round(v, 4).tolist() for k, v in G.bones.items() if k.startswith("tag") and "mag_0" not in k})
    return G, parts


def ue_maps(src, folder, mats, short):
    """Textures by what the material's own instance says (json from uex)."""
    base = os.path.join(src, folder)
    cache = {}

    def maps(m):
        if m in cache:
            return cache[m]
        j = os.path.join(base, "json", m + ".json")
        if not os.path.exists(j):  # (the base game's own material: not in the package)
            return cache.setdefault(m, {})
        d = json.load(open(j))
        o = {}
        for e in d:
            for t in e.get("Properties", {}).get("TextureParameterValues", []):
                k = {"B": "b", "N": "n", "ORM": "orm"}.get(t["ParameterInfo"]["Name"])
                if k and t["ParameterValue"]:
                    n = t["ParameterValue"]["ObjectName"].split("'")[1]
                    o[k] = want(find(base, n + ".png"), "%s_%s.webp" % (short(m), k), k)
        cache[m] = o
        return o

    return maps


def ak_maps(src):
    base = os.path.join(src, "ak105", "a")
    all_ = {}
    for d, _, fs in os.walk(base):
        for f in fs:
            if f.endswith(".png"):
                all_[f[:-4].lower()] = os.path.join(d, f)

    def maps(m):
        o = {}
        for k, ends in {"b": ["_basecolor", "_b", "_d"], "n": ["_normal", "_n", "_directx_normal"], "orm": ["_occlusionroughnessmetallic", "_orm"]}.items():
            for e in ends:
                for c in AK_NAMES.get(m, [m]):
                    if k not in o and c.lower() + e in all_:
                        o[k] = want(all_[c.lower() + e], "sag_%s_%s.webp" % (m.lower().replace("-", "_").replace(" ", "_"), k), k)
        return o

    return maps


AK_NAMES = {"AK_ECH": ["AK_ECH"]}

if __name__ == "__main__":
    src = sys.argv[1]
    only = [a for a in sys.argv[2:] if not a.startswith("--")]
    SOLVER = next((a[9:] for a in sys.argv if a.startswith("--solver=")), None)
    AR = {"tag_bolt": "slide", "tag_charginghandle": "charge", "tag_trigger": "trigger", "tag_dustcover": "dust"}
    # the L119's three finishes: the black one is the model's own, the others are pictures put in its place (scripts/mounts.gd)
    if not only or "l119a2" in only:
        for c in ("Green", "Tan"):
            for f, n in {"L119A2_MAIN": "main", "MagpulCTRStock": "stock", "Paracord": "cord"}.items():
                for k, e in {"b": "BaseColor", "n": "Normal", "orm": "ORM"}.items():
                    a = find(os.path.join(src, "l119_" + c), "%s_%s.png" % (f, e))
                    same = [q for q in ("Black", "Green")[: 1 + (c == "Tan")] if open(find(os.path.join(src, "l119_" + q), "%s_%s.png" % (f, e)), "rb").read() == open(a, "rb").read()]
                    if not same:
                        want(a, "l119_%s_%s_%s.webp" % (n, c.lower(), k), k)
    names = {"MI_L119A2_MAIN": "l119_main", "MI_L119A2_CTR": "l119_stock", "MI_Paracord": "l119_cord", "MI_MagpulPMAG": "pmag"}
    U = "1Weapon_1P_MASTER"
    I = lambda n: U + "_Inst" * n + "_URGI"
    urgi = {U + "_URGI_Inst": "charge", I(2): "barrel", I(3): "gasblock", I(4): "handguard", I(5): "muzzle", I(6): "grip", I(7): "receiver", I(8): "front", I(9): "rear", I(10): "tube", I(11): "stock", I(12): "lower", I(13): "bolt", I(14): "rails"}
    GUNS = {
        "l119a2": {
            "from": "l119_Black", "mesh": "SK_WP_Rifle_M4_Rails.glb", "bore": 0.0305, "trig": 0.0022, "move": AR,
            "by_mat": {"MI_Weapon_1P_ARWC": "irons"}, "extra": {"mag": ("SM_Rif_M4A1_new_mag_static.glb", "tag_mag_01", "l119_Black")},
            "pivot": {"trigger": [0, -0.049, 0]}, "points": {"muzzle": [0, 0, -0.4215], "eject": "tag_brass"},
            # (its stock slides off the tube for another: scripts/mounts.gd)
            "tweak": lambda p, G: [take(p, G, "MI_L119A2_MAIN", ([-0.004, -0.08, -0.015], [0.004, -0.04, 0.006]), "trigger"), take(p, G, "MI_L119A2_CTR", ([-1, -1, 0.09], [1, 1, 1]), "stock"), take(p, G, "MI_Paracord", ([-1, -1, 0.2], [1, 1, 1]), "stock")],
            "hold": {"grip": [0, -0.105, 0.073], "support": [0, -0.027, -0.205], "butt": [0, -0.02, 0.277]}, "sights": [[0, 0.0619, 0.03], [0, 0.0617, -0.336]],
            "maps": ue_maps(src, "l119_Black", None, lambda m: names[m]),
            "mat": {"MI_Weapon_1P_ARWC": {"pbr": {"baseColorFactor": [0.022, 0.022, 0.024, 1], "metallicFactor": 0.55, "roughnessFactor": 0.5}}},
        },
        "urgi": {
            "from": "urgi", "mesh": "SK_Rif_SR16.glb", "bore": 0.0296, "trig": 0.0022, "move": AR, "drop": ["Weapon_1P_M4A1_INST", "Weapon_1P_M4A1_CARRYHANDLE_INST"],
            "by_mat": {I(5): "brake", I(8): "irons", I(9): "irons", I(11): "stock"}, "extra": {"mag": ("SM_Rif_M4A1_new_mag_static.glb", "tag_mag_01", "l119_Black")},
            "pivot": {"dust": "tag_dustcover", "trigger": "tag_trigger"}, "points": {"muzzle": [0, -0.0016, -0.5415], "eject": "tag_brass"},
            "tweak": lambda p, G: raise_sights(p, {I(8): (0.0361, -0.4222), I(9): (0.0361, 0.0317)}),
            "hold": {"grip": [0, -0.105, 0.072], "support": [0, -0.024, -0.225], "butt": [0, -0.02, 0.276]}, "sights": [[0, 0.0625, 0.028], [0, 0.0632, -0.424]],
            "maps": (lambda a, b: lambda m: b(m) if m == "MI_MagpulPMAG" else a(m))(ue_maps(src, "urgi", None, lambda m: "urgi_" + urgi[m]), ue_maps(src, "l119_Black", None, lambda m: names[m])),
        },
        "p2011": {
            "from": "g2011", "mesh": "SK_Pistol_M45A1CQBP.glb", "bore": 0.0189, "trig": -0.0032,
            "move": {"tag_slide": "slide", "tag_trigger": "trigger", "tag_hammer": "hammer"},
            "extra": {"mag": ("SM_Pis_M45A1_Mag_Static.glb", "tag_mag_01", "g2011"), "rounds": ("SM_Pis_M45A1_Bullets_JHP.glb", "tag_mag_01_bullets", "g2011")},
            "pivot": {"trigger": "tag_trigger", "hammer": "tag_hammer"}, "points": {"muzzle": [0, 0, -0.1285], "eject": "tag_brass"},
            "hold": {"grip": [0, -0.067, 0.057]}, "sights": [[0, 0.0155, 0.07], [0, 0.0155, -0.115]],
            "maps": ue_maps(src, "g2011", None, lambda m: {"Main": "p2011_main", "Mag": "p2011_mag", "Bullet": "p2011_round"}[m]),
        },
        "ak105": {
            "from": "ak105/a", "mesh": "SAG_MK3_AK105.glb", "bore": 0.0133, "trig": 0.0021,
            "move": {"tag_bolt": "slide", "tag_trigger": "trigger", "tag_stock": "stock", "tag_barrel_2": "brake"},
            "extra": {"mag": ("SAG_AK105_Mag.glb", "tag_mag_01", "ak105/a"), "rounds": ("SAG_AK105_Ammo.glb", "tag_mag_01_bullets", "ak105/a")},
            "by_mat": {"MK3_Chassis_Rear_Sight": "irons"}, "tweak": lambda p, G: take(p, G, "AK105", ([-0.014, -0.14, 0.012], [0.014, -0.03, 0.09]), "handle"),
            "pivot": {"trigger": "tag_trigger", "stock": "tag_stock", "brake": "tag_barrel_2"}, "points": {"muzzle": [0, 0.0035, -0.4915], "eject": "tag_brass"},
            "hold": {"grip": [0, -0.095, 0.061], "support": [0, -0.02, -0.205], "butt": [0, -0.03, 0.327]}, "sights": [[0, 0.0513, 0.04], [0, 0.0511, -0.4163]],
            "maps": ak_maps(src),
        },
    }
    for id, d in GUNS.items():
        if not only or id in only:
            print("==", id)
            build(id, d, src)
    run_pictures()
