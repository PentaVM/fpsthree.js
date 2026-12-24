"""An Unreal level as this game's bake tool (godot/tools/bake_map.gd) takes it: all that stands still in
one mesh for each cell and material, what repeats as instances, its baked light repacked, its solids, lights
and places to stand. Reads what tools/unreal/uex left under `ext`.
  python3 maps.py <ext> <hospital|forest>"""
import collections, glob, json, math, os, re, struct, sys
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from level import Level, P, last, ours
import light as li

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "..", "godot")

CONF = {
    "hospital": dict(ext="psych", level="json/psych_hospital.json", lib=None, mats="json", paint="paint/psych_hospital", built="built/psych_hospital_BuiltData.json", light="light/psych_hospital_BuiltData", bsp="bsp/psych_hospital.json", cell=(9.0, 4.6, 9.0), y0=-3.6,
        skip={"Skybox"}, true=r"Wall|Window|Corridor", drop=[(-60, -1.5)], nolight=set()),
    "forest": dict(ext="forest", level="levels/Forest_House.json", lib="bp", mats="mat", paint="paint/Forest_House", built="built/Forest_House_Night_BuiltData.json", light="light/Forest_House_Night_BuiltData", bsp="-", cell=(12.0, 8.0, 12.0), y0=2.0,
        skip={"SM_SkySphere"}, true=r"Wall|Window|Door|Frame|Stair|Roof|Floor|road|Curb|Porch|Arch|Rock|Embank|Mound|Roots", drop=[], nolight=set()),
}


# ---------------------------------------------------------------- meshes
class Mesh:
    """One mesh as it lies in the pak, turned to our axes (metres)."""

    def __init__(self, path):
        b = open(path, "rb").read()
        n = struct.unpack("<i", b[:4])[0]
        self.h = h = json.loads(b[4 : 4 + n])
        o = 4 + n
        nv, nu = h["nv"], h["nu"]

        def take(count, w, t="<f4"):
            nonlocal o
            a = np.frombuffer(b, t, count * w, o).reshape(count, w)
            o += a.nbytes
            return a

        self.v = take(nv, 3)[:, [0, 2, 1]] / 100.0
        nn = take(nv, 4)
        self.n = nn[:, [0, 2, 1]]
        self.s = np.where(nn[:, 3] < 0, -1.0, 1.0).astype(np.float32)
        self.t = take(nv, 4)[:, [0, 2, 1]]
        self.uv = [take(nv, 2) for _ in range(nu)]
        self.c = take(nv, 4, np.uint8) if h["col"] else None
        self.i = take(h["ni"], 1, "<u4").reshape(-1, 3)
        # the turn of its faces: ours are drawn when they run clockwise
        f = self.i
        if len(f):
            g = np.cross(self.v[f[:, 1]] - self.v[f[:, 0]], self.v[f[:, 2]] - self.v[f[:, 0]])
            if (np.einsum("ij,ij->i", g, self.n[f[:, 0]])).sum() > 0:
                self.i = f[:, [0, 2, 1]]
        self.lo, self.hi = (self.v.min(0), self.v.max(0)) if nv else (np.zeros(3), np.zeros(3))


def shape(kind):
    """The engine's own cube and plane, which no pak holds: a hundred units a side."""
    m = Mesh.__new__(Mesh)
    q = [((0, 1, 0), (1, 0, 0), (0, 0, 1))] if kind == "Plane" else [((0, 1, 0), (1, 0, 0), (0, 0, 1)), ((0, -1, 0), (1, 0, 0), (0, 0, -1)), ((1, 0, 0), (0, 0, 1), (0, -1, 0)), ((-1, 0, 0), (0, 0, -1), (0, -1, 0)), ((0, 0, 1), (-1, 0, 0), (0, -1, 0)), ((0, 0, -1), (1, 0, 0), (0, -1, 0))]
    v, n, t, s, uv, f = [], [], [], [], [], []
    for N, T, B in q:
        N, T, B = (np.array(x, np.float32) for x in (N, T, B))
        o = len(v)
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append((N * (0 if kind == "Plane" else 1) + T * a + B * b) / 2)
            n.append(N), t.append(T), uv.append(((a + 1) / 2, (b + 1) / 2))
            s.append(1.0 if np.cross(N, T) @ B < 0 else -1.0)
        r = [[o, o + 1, o + 2], [o, o + 2, o + 3]]
        g = np.cross(v[o + 1] - v[o], v[o + 2] - v[o])
        f += r if g @ N < 0 else [[a, c, b] for a, b, c in r]
    m.v, m.n, m.t, m.s = np.array(v, np.float32), np.array(n, np.float32), np.array(t, np.float32), np.array(s, np.float32)
    m.uv, m.c, m.i = [np.array(uv, np.float32)] * 2, None, np.array(f, np.uint32)
    m.lo, m.hi = m.v.min(0), m.v.max(0)
    m.h = {"sections": [{"m": 0, "i": 0, "n": len(m.i), "s": True, "c": True}], "mats": ["BasicShapeMaterial"], "nv": len(m.v), "body": None}
    m.solid = [m.v.astype(float)] if kind == "Cube" else []
    return m


# ---------------------------------------------------------------- materials
def lib(folder):
    return {os.path.basename(f)[:-5]: json.load(open(f)) for f in glob.glob(folder + "/*.json")}


class Mats:
    """A material's settings over its parents'."""

    def __init__(self, d):
        self.d, self.c = d, {}

    def get(self, m):
        if m in self.c:
            return self.c[m]
        o = {"root": None, "tex": {}, "vec": {}, "num": {}, "sw": {}, "over": {}, "refs": []}
        n, seen = m, 0
        while n in self.d and seen < 10:
            e = next((x for x in self.d[n] if x["Type"] in ("MaterialInstanceConstant", "Material")), None)
            if not e:
                break
            seen += 1
            o["root"] = n
            q = e.get("Properties") or {}
            for t in q.get("TextureParameterValues") or []:
                if t["ParameterValue"]:
                    o["tex"].setdefault(t["ParameterInfo"]["Name"], last(t["ParameterValue"]))
            for t in q.get("VectorParameterValues") or []:
                o["vec"].setdefault(t["ParameterInfo"]["Name"], [t["ParameterValue"][k] for k in "RGBA"])
            for t in q.get("ScalarParameterValues") or []:
                o["num"].setdefault(t["ParameterInfo"]["Name"], t["ParameterValue"])
            for s in (q.get("StaticParameters") or {}).get("StaticSwitchParameters") or (q.get("StaticParametersRuntime") or {}).get("StaticSwitchParameters") or []:
                o["sw"].setdefault(s["ParameterInfo"]["Name"], s["Value"])
            for k, v in (q.get("BasePropertyOverrides") or {}).items():
                o["over"].setdefault(k, v)
            if e["Type"] == "Material":
                # what it falls back to, as the cook left it
                x = e.get("CachedExpressionData") or {}
                o["refs"] = [last(r) if r else None for r in x.get("ReferencedTextures") or []]
                names = lambda k: [r["Name"] for r in (x.get("RuntimeEntries" + k) or {}).get("ParameterInfoSet") or []]
                for k, r in zip(names("[3]"), x.get("TextureValues") or []):
                    o["tex"].setdefault(k, r["AssetPathName"].split(".")[-1])
                for k, r in zip(names("[1]"), x.get("VectorValues") or []):
                    o["vec"].setdefault(k, [r[c] for c in "RGBA"])
                for k, r in zip(names(""), x.get("ScalarValues") or []):
                    o["num"].setdefault(k, r)
                for k in ("BlendMode", "TwoSided"):
                    if k in q:
                        o["over"].setdefault(k, q[k])
                break
            if not q.get("Parent"):
                break
            n = last(q["Parent"])
        self.c[m] = o
        return o


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="%s"

[params]

compress/mode=4
compress/uastc_level=0
compress/rdo_quality_loss=%s
compress/normal_map=%d
mipmaps/generate=true
roughness/mode=0
process/fix_alpha_border=false
detect_3d/compress_to=0
"""


def picture(job):
    dst, res, kind, src, extra = job
    if not os.path.exists(dst) or (kind in ("ba", "hdrp4") and Image.open(dst).mode != "RGBA"):
        im = Image.open(src)
        a = np.asarray(im.convert("RGBA")).copy()
        if kind == "n":
            a[..., 1] = 255 - a[..., 1]
            a[..., 2] = 255
            a = a[..., :3]
        elif kind == "orm":  # (height in its alpha, if there is any)
            if a[..., 3].min() >= 250:
                a = a[..., :3]
        elif kind in ("hdrp", "hdrp4"):  # (metal, occlusion, a mask, smoothness)
            a = np.stack([a[..., 1], 255 - a[..., 3], a[..., 0], a[..., 2]][: 4 if kind == "hdrp4" else 3], -1)
        elif kind == "aosh":
            a = np.stack([a[..., 0], 255 - a[..., 1], a[..., 0] * 0, a[..., 2]], -1)
        elif kind == "rma":
            a = np.stack([a[..., 2], a[..., 0], a[..., 1]], -1)
        elif kind == "rha":
            a = np.stack([a[..., 2], a[..., 0], a[..., 0] * 0, a[..., 1]], -1)
        elif kind == "m":
            pass
        elif kind == "ba":
            if extra:
                m = Image.open(extra).convert("RGBA").resize((a.shape[1], a.shape[0]), Image.LANCZOS)
                a[..., 3] = np.asarray(m)[..., 0]
        else:
            a = a[..., :3]
        Image.fromarray(a).save(dst, "WEBP", lossless=True, quality=60, method=3, exact=True)
    if not os.path.exists(dst + ".import"):
        with open(dst + ".import", "w") as o:
            o.write(IMPORT % (res, "0.0", 1 if kind == "n" else 2))
    return os.path.getsize(dst)


class Pictures:
    def __init__(self, id, folder):
        self.id, self.jobs, self.lost = id, {}, set()
        self.f = {os.path.basename(p)[:-4]: p for p in glob.glob(folder + "/**/*.png", recursive=True)}
        self.to = os.path.join(GAME, "maps", id, "tex")
        os.makedirs(self.to, exist_ok=True)

    def want(self, name, kind, extra=None):
        if not name or name not in self.f:
            if name:
                self.lost.add(name)
            return None
        if extra and extra not in self.f:
            self.lost.add(extra)
        out = name.lower() + ("_a" if extra else "") + ".webp"
        res = "res://maps/%s/tex/%s" % (self.id, out)
        if out in self.jobs and self.jobs[out][2] in ("ba", "hdrp4"):  # (someone else wants its fourth)
            return res
        self.jobs[out] = (os.path.join(self.to, out), res, kind, self.f[name], self.f.get(extra) if extra else None)
        return res

    def write(self):
        with ProcessPoolExecutor(4) as ex:
            z = list(ex.map(picture, self.jobs.values()))
        print(len(z), "pictures", round(sum(z) / 1e6, 1), "MB")


def hospital_mat(name, m, px):
    """The hospital's masters: what they say, for shaders/map_layers.gdshader and the plain ones."""
    t, v, n, s, root = m["tex"], m["vec"], m["num"], m["sw"], m["root"]
    masked = m["over"].get("BlendMode") == "BLEND_Masked"
    if root == "M_EnvironmentMaster":
        o = {"kind": "layers", "b": px.want(t.get("Base_RGB"), "ba" if masked else "b", t.get("Base_Opacity") if masked else None), "n": px.want(t.get("Base_Normal"), "n"), "o": px.want(t.get("Base_AORMH"), "orm"),
            "cut": masked, "adj": v.get("Base_Color Adjustments", [1, 1, 1, 1]), "tint": v.get("Base_Color Tint", [1, 1, 1, 1]), "orm": v.get("Base_Material Adjustments", [1, 1, 1, 1])}
        if s.get("bEnableUV3PaintMask"):
            o["mask"] = px.want(t.get("Base_PaintMask"), "b")
            o["tint2"] = v.get("Base_Color Tint 02", [1, 1, 1, 1])
        if s.get("bEnableMaterialB(R)") and t.get("MaterialB_RGB"):
            for k, l in (("B", "B"), ("C", "C")):
                if t.get("Material%s_RGB" % k):
                    o["b" + l], o["n" + l], o["o" + l] = px.want(t["Material%s_RGB" % k], "b"), px.want(t["Material%s_Normal" % k], "n"), px.want(t["Material%s_AORMH" % k], "orm")
                    o["blend" + l] = v.get("Material%s_Blend Controls" % k, [0.75, 15, 1, 0])
                    o["orm" + l] = v.get("Material%s_Material Adjustments" % k, [1, 1, 1, 1])
        if s.get("bEnableDirt(B)"):
            o["dirt"] = {"color": v.get("Dirt Color", [0.6, 0.55, 0.48, 1]), "border": v.get("Dirt Border Color", [0.24, 0.2, 0.14, 1]), "tile": n.get("Dirt Tiling", 1.0), "soft": n.get("Dirt Transition Softness", 0.4), "opacity": n.get("Dirt Opacity", 0.7), "rough": n.get("Dirt Roughness Multiplier", 1.5)}
        if s.get("bEnableWetness"):
            o["wet"] = {"rough": n.get("Water Roughness", 0.0), "opacity": n.get("WaterOpacity", 0.5), "color": v.get("Wetness - Water Color", [0.85, 0.85, 0.85, 0])}
        return o
    if root == "M_ReflectionVectorEmissive":
        return {"kind": "layers", "b": px.want(t.get("BaseColor"), "b"), "n": px.want(t.get("Normal"), "n"), "o": px.want(t.get("ORMH"), "orm"), "e": px.want(t.get("EmissiveMap"), "b"), "glow": n.get("Emissive Intensity", 1.0), "glow_tint": v.get("EmissiveColor", [1, 1, 1, 1]), "glow_two": v.get("EmissiveColor02", [0, 0, 0, 0])}
    if root == "M_Unique_AlphaBlend":
        return {"kind": "alpha", "b": px.want(t.get("BaseColor"), "ba", t.get("T_Opacity")), "n": px.want(t.get("Normal"), "n"), "o": px.want(t.get("ORMH"), "orm"), "tint": v.get("Color", [1, 1, 1, 1])}
    if root == "M_FlickeringEmissive":
        return {"kind": "glow", "color": v.get("Emissive_Color", [1, 1, 1, 1]), "glow": n.get("Emissive_Intensity", 1.0), "flicker": s.get("UseFlickering?", True)}
    if root == "M_Ceiling_BlackLevel":
        return {"kind": "none"}
    if root and "Glass" in root:
        return {"kind": "glass", "color": v.get("Color", v.get("Glass Color", [0.6, 0.65, 0.66, 1])), "alpha": n.get("Opacity", n.get("Glass Opacity", 0.3)), "rough": n.get("Roughness", n.get("Glass Roughness", 0.05)), "crack": px.want(t.get("Crack_Mask"), "b"), "crack_n": px.want(t.get("Crack_Normal"), "n"), "dirt": px.want(t.get("DirtMask"), "b")}
    return {"kind": "plain", "color": [0.4, 0.4, 0.4, 1]}


# ---------------------------------------------------------------- the level
def shapes(q):
    """A mesh's simple solids, ours: boxes and hulls (points)."""
    g = ((q or {}).get("Properties") or {}).get("AggGeom") or {}
    out = []
    from level import quat, rot, vec

    for b in g.get("BoxElems") or []:
        r, c = rot(b.get("Rotation") or {}), vec(b.get("Center"))
        s = np.array([b["X"], b["Y"], b["Z"]]) / 2
        k = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]) * s
        out.append((k @ r.T + c) @ P.T / 100.0)
    for b in g.get("SphereElems") or []:
        c, r = vec(b.get("Center")), b["Radius"]
        d = np.array([[x, y, z] for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if (x, y, z) != (0, 0, 0)], float)
        out.append((d / np.linalg.norm(d, axis=1)[:, None] * r + c) @ P.T / 100.0)
    for b in g.get("SphylElems") or []:
        r, c = rot(b.get("Rotation") or {}), vec(b.get("Center"))
        a = np.arange(8) * math.pi / 4
        ring = np.stack([np.cos(a), np.sin(a), a * 0], 1)
        k = np.concatenate([ring * b["Radius"] * 0.95 + [0, 0, z] for z in (-b["Length"] / 2, b["Length"] / 2)] + [[[0, 0, z]] for z in (-b["Length"] / 2 - b["Radius"], b["Length"] / 2 + b["Radius"])])
        out.append((k @ r.T + c) @ P.T / 100.0)
    for b in g.get("ConvexElems") or []:
        k = np.array([[p["X"], p["Y"], p["Z"]] for p in b.get("VertexData") or []], float)
        if len(k) >= 4:
            t = b.get("Transform") or {}
            if t:
                k = (k * vec(t.get("Scale3D"), 1.0)) @ quat(t["Rotation"]).T + vec(t.get("Translation"))
            out.append(k @ P.T / 100.0)
    return out


def skin(m):
    """What a round finds of a mesh, by material: its triangles, those that add less than half a centimetre left out."""
    import meshoptimizer as mo

    out = []
    for q in m.h["sections"]:
        f = m.i[q["i"] // 3 : q["i"] // 3 + q["n"]].astype(np.uint32)
        if not q["c"] or not len(f):
            continue
        u, inv = np.unique((m.v[f.reshape(-1)] * 1e5).round().astype(np.int64), axis=0, return_inverse=True)
        v = (u / 1e5).astype(np.float32)
        i = np.ascontiguousarray(inv.reshape(-1).astype(np.uint32))
        if len(f) >= 40:
            size = max(float((v.max(0) - v.min(0)).max()), 1e-3)
            o = np.zeros_like(i)
            n = mo.simplify(o, i, np.ascontiguousarray(v), target_index_count=36, target_error=min(0.005 / size, 0.05))
            i = o[:n]
        out.append((q["m"], v, i.reshape(-1, 3)))
    return out


METAL = re.compile("metal|radiator|airco|_door|cart|wheelchair|needle|tools|steel|iron|vending|electric|captor|stove|fridge|car_|vehicle|gutter|pipe", re.I)
WOOD = re.compile("wood|flake|board|plank|trunk|bark|log|crate|cabinet|table|chair|furnit|door|frame|tree|spruce|roof", re.I)
SOFT = re.compile("teddy|cloth|fabric|sofa|bed|pillow|leather|carpet|paper|curtain|plastic|rubber|bottle|dispenser", re.I)


def made_of(name):
    """What a round finds it to be, by its material's name."""
    n = name or ""
    return "glass" if "glass" in n.lower() else "metal" if METAL.search(n) else "wood" if WOOD.search(n) else "plastic" if SOFT.search(n) else "ground"


def rgbe(a):
    """Colours as Godot's FORMAT_RGBE9995."""
    a = np.clip(a, 0, 65408.0).astype(np.float64)
    m = a.max(-1)
    e = np.where(m > 1e-12, np.floor(np.log2(np.maximum(m, 1e-12))), -16)
    e = np.maximum(-16, e) + 1 + 15
    d = np.exp2(e - 15 - 9)
    big = np.floor(m / d + 0.5) == 512
    d = np.where(big, d * 2, d)
    e = np.where(big, e + 1, e)
    q = np.minimum(np.floor(a / d[..., None] + 0.5), 511).astype(np.uint32)
    return q[..., 0] | (q[..., 1] << 9) | (q[..., 2] << 18) | (e.astype(np.uint32) << 27)


class Light:
    """The lightmaps used, as layers of one size: rgb and the lean (ours: x, y, z; its constant is .282)."""

    def __init__(self, built, folder):
        d = json.load(open(built))
        self.reg = next(e for e in d if e["Type"] == "MapBuildDataRegistry")
        self.m = self.reg["MeshBuildData"]
        self.maps = li.Maps(folder)
        self.layers, self.done = {}, {}

    @property
    def sheets(self):
        return sorted(self.layers.values(), key=lambda l: l[0])

    def fill(self, light):
        pass

    def put(self, guid):
        """Layer, scale and bias for a piece's light uv, or None."""
        guid = (guid or "").replace("-", "").upper()
        if guid in self.done:
            return self.done[guid]
        o = None
        b = self.m.get(guid)
        lm = b and b.get("LightMap")
        if lm and lm.get("Textures") and lm["Textures"][0]:
            n = lm["Textures"][0]["ObjectName"].split(":")[1].strip("'")
            t = self.maps.get(n)
            rgb, lean, r, _, _ = li.chart(t, lm)
            H, W = t.shape[0] // 2, t.shape[1]
            if n not in self.layers:
                self.layers[n] = [len(self.layers), np.zeros((H, W, 3), np.float32), np.full((H, W, 3), 0.5, np.float32), np.zeros((H, W), bool)]
            L = self.layers[n]
            ys, xs = slice(r[1], r[3]), slice(r[0], r[2])
            free = ~L[3][ys, xs]
            free[1:-1, 1:-1] = True
            L[1][ys, xs][free] = rgb[free]
            L[2][ys, xs][free] = (np.clip(lean[..., [2, 1, 0]] / 1.2 + 0.5, 0, 1))[free]
            L[3][ys, xs] = True
            o = (L[0], lm["CoordinateScale"]["X"], lm["CoordinateScale"]["Y"], lm["CoordinateBias"]["X"], lm["CoordinateBias"]["Y"])
        self.done[guid] = o
        return o


def air(built, ax, moon=None):
    """The volumetric lightmap as spherical harmonics (ours, radiance) at the corners of a grid, whose
    places along each way are ax; with the moon (its light, where it is) as far as it gets there."""
    import base64

    r = next(e for e in json.load(open(built)) if e["Type"] == "MapBuildDataRegistry")["LevelPrecomputedVolumetricLightmapBuildData"]
    V = r[0] if isinstance(r, list) else (r if "Bounds" in r else list(r.values())[0])
    vec = lambda k: np.array([k["X"], k["Y"], k["Z"]], float)
    mn, mx = vec(V["Bounds"]["Min"]), vec(V["Bounds"]["Max"])
    D, B = vec(V["IndirectionTextureDimensions"]).astype(int), vec(V["BrickDataDimensions"]).astype(int)
    raw = lambda t: np.frombuffer(base64.b64decode(t["Data"]), np.uint8)
    ind = raw(V["IndirectionTexture"])[: D.prod() * 4].reshape(D[2], D[1], D[0], 4)
    b = V["BrickData"]
    c = raw(b["AmbientVector"])[: B.prod() * 4].view("<u4").reshape(B[2], B[1], B[0])

    def f11(x, m):
        e, q = x >> m, x & ((1 << m) - 1)
        return np.where(e == 0, q / (1 << m) * 2.0**-14, np.exp2(e.astype(float) - 15) * (1 + q / (1 << m)))

    amb = np.stack([f11(c & 2047, 6), f11((c >> 11) & 2047, 6), f11(c >> 22, 5)], -1)
    sh = [raw(t)[: B.prod() * 4].reshape(B[2], B[1], B[0], 4) / 255.0 * 2 - 1 for t in b["SHCoefficients"]]
    k = 0.282095
    d0 = np.array([0.488603, 0.488603, 0.488603, 1.092548]) / k
    d1 = np.array([1.092548, 4 * 0.315392, 1.092548, 2 * 0.546274]) / k
    full = np.zeros(amb.shape[:3] + (9, 3))
    full[..., 0, :] = amb
    for ch in range(3):
        full[..., 1:5, ch] = sh[ch * 2] * d0 * amb[..., ch : ch + 1]
        full[..., 5:9, ch] = sh[ch * 2 + 1] * d1 * amb[..., ch : ch + 1]
    g = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
    w = g[:, [0, 2, 1]] * 100.0
    t = np.clip((w - mn) / (mx - mn), 0, 0.99) * D
    i = ind[t[:, 2].astype(int), t[:, 1].astype(int), t[:, 0].astype(int)].astype(float)
    q = i[:, :3] * (V["BrickSize"] + 1) + np.modf(t / np.maximum(i[:, 3:], 1))[0] * V["BrickSize"]
    from scipy.ndimage import map_coordinates

    o = np.stack([[map_coordinates(full[..., j, ch], q[:, [2, 1, 0]].T, order=1, mode="nearest") for ch in range(3)] for j in range(9)])
    o = o.transpose(2, 0, 1)
    # its axes to ours (their z is our y)
    z = o.copy()
    z[:, 1], z[:, 2], z[:, 4], z[:, 7] = o[:, 2], o[:, 1], o[:, 7], o[:, 4]
    z[:, 6] = -0.5 * o[:, 6] - 0.8660254 * o[:, 8]
    z[:, 8] = -0.8660254 * o[:, 6] + 0.5 * o[:, 8]
    if moon:
        seen = raw(b["DirectionalLightShadowing"])[: B.prod()].reshape(B[2], B[1], B[0]) / 255.0
        seen = map_coordinates(seen, q[:, [2, 1, 0]].T, order=1, mode="nearest")
        x, y, w = moon[1]
        Y = [0.282095, 0.488603 * y, 0.488603 * w, 0.488603 * x, 1.092548 * x * y, 1.092548 * y * w, 0.315392 * (3 * w * w - 1), 1.092548 * x * w, 0.546274 * (x * x - y * y)]
        z += seen[:, None, None] * np.array(Y)[None, :, None] * np.array(moon[0])[None, None, :]
    return z.astype(np.float32)


class Build:
    def __init__(self, ext, id):
        self.id, self.c = id, CONF[id]
        self.e = os.path.join(ext, self.c["ext"])
        self.L = Level(os.path.join(self.e, self.c["level"]), lib(os.path.join(self.e, self.c["lib"])) if self.c["lib"] else None)
        self.mats = Mats(lib(os.path.join(self.e, self.c["mats"])))
        self.px = Pictures(id, os.path.join(self.e, "tex"))
        self.light = self.lights_of()(os.path.join(self.e, self.c["built"]), os.path.join(self.e, self.c["light"]))
        self.files = {os.path.basename(f)[:-4]: f for f in glob.glob(os.path.join(self.e, "msh", "*.msh"))}
        self.mesh, self.desc = {}, {}
        self.chunks = collections.defaultdict(list)
        self.hulls, self.fine, self.miss = [], [], collections.Counter()
        self.lights = []

    def lights_of(self):
        if self.id != "forest":
            return Light
        import forest

        return forest.Pages

    def get(self, n):
        if n not in self.mesh:
            self.mesh[n] = Mesh(self.files[n]) if n in self.files else (shape(n) if n in ("Cube", "Plane") else None)
            if self.mesh[n]:
                if n in self.files:
                    b = self.mesh[n].h.get("body") or {}
                    # (some say themselves that their own faces are what stops one; and a corner's one box fills the room)
                    own = (b.get("Properties") or {}).get("CollisionTraceFlag") == "CTF_UseComplexAsSimple" or re.search(self.c["true"], n)
                    self.mesh[n].solid = [] if own else shapes(b)
                self.mesh[n].skin = skin(self.mesh[n])
        return self.mesh[n]

    def mat(self, n):
        if n not in self.desc:
            self.desc[n] = {"hospital": hospital_mat}[self.id](n, self.mats.get(n), self.px)
        return self.desc[n]

    def cell(self, p):
        c = self.c["cell"]
        return (math.floor(p[0] / c[0]), math.floor((p[1] - self.c["y0"]) / c[1]), math.floor(p[2] / c[2]))

    def piece(self, m, x, mats, paint, lm, shadow, k):
        """One mesh at one place, into its cell."""
        R = x[:3, :3]
        det = np.linalg.det(R)
        v = m.v @ R.T + x[:3, 3]
        it = np.linalg.inv(R) if abs(det) > 1e-12 else np.eye(3)
        n = m.n @ it
        n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
        t = m.t @ R.T
        t /= np.maximum(np.linalg.norm(t, axis=1), 1e-9)[:, None]
        s = m.s * (1.0 if det > 0 else -1.0)
        at = self.cell((v.min(0) + v.max(0)) / 2)
        lc = m.h.get("lmc", -1)
        if lc < 0:
            lc = 1 if len(m.uv) > 1 else 0
        lc = min(lc, len(m.uv) - 1)
        if lm:
            l2 = np.column_stack([m.uv[lc][:, 0] * lm[1] + lm[3], m.uv[lc][:, 1] * lm[2] + lm[4], np.full(len(v), lm[0])])
        else:
            l2 = np.column_stack([np.zeros((len(v), 2)), np.full(len(v), -1.0)])
        uv = m.uv[0] if m.uv else np.zeros((len(v), 2))
        uv3 = m.uv[2] if len(m.uv) > 2 else uv
        col = paint if paint is not None else (m.c if m.c is not None else np.full((len(v), 4), 255, np.uint8))
        for q in m.h["sections"]:
            name = mats[q["m"]] if q["m"] < len(mats) else None
            d = self.mat(name)
            if d["kind"] == "none" or q["n"] == 0:
                continue
            f = m.i[q["i"] // 3 : q["i"] // 3 + q["n"]]
            if det < 0:
                f = f[:, [0, 2, 1]]
            u, inv = np.unique(f, return_inverse=True)
            self.chunks[(at, name, bool(shadow and q["s"]))].append((v[u], n[u], np.column_stack([t[u], s[u]]), uv[u], l2[u], uv3[u], col[u], inv.reshape(-1, 3)))
        return v

    def solids(self, m, x, mats):
        R, T = x[:3, :3], x[:3, 3]
        low = m.solid and np.ptp(m.solid[0] @ R.T, axis=0)[1] < 0.13 and np.ptp(m.solid[0] @ R.T, axis=0).max() < 1.6 and len(m.solid) == 1
        if not low:  # (litter on the floor is stepped over)
            for h in m.solid:
                self.hulls.append(h @ R.T + T)
        for k, v, f in m.skin:
            self.fine.append((v @ R.T + T, f, not m.solid, made_of(mats[k] if k < len(mats) else None)))

    def run(self):
        L, c = self.L, self.c
        for i, e, q, n, xs in L.meshes():
            a = L.actor(e)
            ap = (a or {}).get("Properties") or {}
            if ap.get("bHidden") or q.get("bHiddenInGame") or q.get("bVisible") is False or n in c["skip"]:
                continue
            m = self.get(n)
            if m is None:
                self.miss[n] += len(xs)
                continue
            ov = [last(o) for o in q.get("OverrideMaterials") or []]
            mats = [ov[k] if k < len(ov) and ov[k] else b for k, b in enumerate(m.h["mats"])]
            p = os.path.join(self.e, c["paint"], "%d.col" % i)
            paint = np.fromfile(p, np.uint8).reshape(-1, 4) if os.path.exists(p) else None
            if paint is not None and len(paint) != len(m.v):
                paint = None
            lod = (e.get("LODData") or [{}])[0]
            lm = self.light.put(lod.get("MapBuildDataId"))
            prof = (q.get("BodyInstance") or {}).get("CollisionProfileName")
            how = (q.get("BodyInstance") or {}).get("CollisionEnabled", "")
            for x in xs:
                if any(x[1, 3] > lo and x[1, 3] < hi for lo, hi in []):
                    continue
                v = self.piece(m, x, mats, paint, lm, q.get("CastShadow", True), i)
                if prof != "NoCollision" and "NoCollision" not in how:
                    self.solids(m, x, mats)
        self.brushes()
        self.lamps()

    def brushes(self):
        p = os.path.join(self.e, self.c["bsp"])
        if not os.path.exists(p):
            return
        for e in json.load(open(p)):
            if not e["mat"] or e["mat"] == "WorldGridMaterial":
                name = "MI_Concrete"
            else:
                name = e["mat"]
            lm = self.light.put(e["build"])
            by = collections.defaultdict(list)
            for f in e["faces"]:
                w = np.array(f["v"])
                nr = P @ np.array(f["n"])
                v = w[:, [0, 2, 1]] / 100.0
                tr = np.array([[0, k, k + 1] for k in range(1, len(v) - 1)])
                g = np.cross(v[tr[:, 1]] - v[tr[:, 0]], v[tr[:, 2]] - v[tr[:, 0]]).sum(0)
                if g @ nr > 0:
                    tr = tr[:, [0, 2, 1]]
                # which way its picture runs
                A = np.linalg.lstsq(np.column_stack([v - v[0]]), w[:, 3] - w[0, 3], rcond=None)[0]
                B = np.linalg.lstsq(np.column_stack([v - v[0]]), w[:, 4] - w[0, 4], rcond=None)[0]
                t = A - nr * (A @ nr)
                t = t / max(np.linalg.norm(t), 1e-9)
                s = 1.0 if np.cross(nr, t) @ B < 0 else -1.0
                l2 = np.column_stack([w[:, 5] * lm[1] + lm[3], w[:, 6] * lm[2] + lm[4], np.full(len(v), lm[0])]) if lm else np.column_stack([w[:, 5:7] * 0, np.full(len(v), -1.0)])
                k = len(v)
                self.chunks[(self.cell(v.mean(0)), name, True)].append((v, np.tile(nr, (k, 1)), np.tile(np.append(t, s), (k, 1)), w[:, 3:5], l2, w[:, 3:5], np.full((k, 4), 255, np.uint8), tr))
                self.fine.append((v, tr, True, made_of(name)))

    def lamps(self):
        for i, e in enumerate(self.L.d):
            k = {"RectLightComponent": "rect", "PointLightComponent": "point", "SpotLightComponent": "spot", "DirectionalLightComponent": "sun"}.get(e["Type"])
            if not k:
                continue
            q = self.L.props(e)
            if q.get("bAffectsWorld") is False or q.get("bVisible") is False or q.get("bHiddenInGame"):
                continue
            x = ours(self.L.world(i))
            f = P @ self.L.world(i)[:3, 0]
            up = P @ self.L.world(i)[:3, 2]
            col = q.get("LightColor") or {"R": 255, "G": 255, "B": 255}
            self.lights.append({"kind": k, "at": x[:3, 3].round(4).tolist(), "to": (f / np.linalg.norm(f)).round(5).tolist(), "up": (up / np.linalg.norm(up)).round(5).tolist(), "color": [col["R"], col["G"], col["B"]], "kelvin": q.get("Temperature", 6500.0) if q.get("bUseTemperature") else 0, "power": q.get("Intensity", 8.0 if k != "sun" else 3.14),
                "units": q.get("IntensityUnits", "ELightUnits::Unitless").split("::")[1], "reach": q.get("AttenuationRadius", 1000.0) / 100.0, "size": [q.get("SourceWidth", 64.0) / 100.0, q.get("SourceHeight", 64.0) / 100.0], "cone": [q.get("InnerConeAngle", 0.0), q.get("OuterConeAngle", 44.0)], "shadows": q.get("CastShadows", True),
                "mobility": q.get("Mobility", "EComponentMobility::Stationary").split("::")[1], "falloff": q.get("bUseInverseSquaredFalloff", True)})
            l = self.lights[-1]  # (in candela, as the engine reads each unit)
            if l["falloff"] and k != "sun":
                l["power"] *= {"Unitless": 0.0016, "Lumens": 1 / (4 * math.pi) if k == "point" else 1 / math.pi if k == "rect" else 1 / (2 * math.pi * (1 - math.cos(math.radians(l["cone"][1]))))}.get(l["units"], 1.0)

    def places(self):
        o = collections.defaultdict(list)
        for i, e in enumerate(self.L.d):
            if e["Type"] in ("PlayerStart", "AISpawn") or "AISpawn" in e["Type"]:
                r = (e.get("Properties") or {}).get("RootComponent")
                if r:
                    w = self.L.world(int(r["ObjectPath"].rpartition(".")[2]))
                    f = P @ w[:3, 0]
                    o["start" if e["Type"] == "PlayerStart" else "foes"].append((P @ w[:3, 3] / 100.0).round(3).tolist() + [round(math.atan2(-f[0], -f[2]), 4)])
            elif e["Type"] in ("SphereReflectionCapture", "BoxReflectionCapture"):
                r = (e.get("Properties") or {}).get("RootComponent")
                if r:
                    k = int(r["ObjectPath"].rpartition(".")[2])
                    w = self.L.world(k)
                    q = self.L.props(self.L.d[k])
                    o["mirrors"].append({"at": (P @ w[:3, 3] / 100.0).round(3).tolist(), "r": q.get("InfluenceRadius", 3000.0) / 100.0, "size": (np.abs(P @ (w[:3, :3] @ np.ones(3)))).round(3).tolist() if e["Type"][0] == "B" else None, "power": q.get("Brightness", 1.0)})
        return o

    def axes(self, lo, hi):
        """Where the light of the air is worked out: every metre."""
        return [np.linspace(lo[a], hi[a], max(int(math.ceil(hi[a] - lo[a])), 1) + 1) for a in range(3)]

    def extra(self, put, ax, sh):
        return {}

    def moon(self):
        return None

    def write(self):
        to = os.path.join(self.e, "out")
        os.makedirs(to, exist_ok=True)
        b = bytearray()

        def put(a):
            o = len(b)
            b.extend(np.ascontiguousarray(a).tobytes())
            while len(b) % 4:
                b.append(0)
            return o

        out = []
        tri = 0
        for (cell, mat, shadow), parts in sorted(self.chunks.items(), key=lambda k: (k[0][0], str(k[0][1]), k[0][2])):
            o = 0
            ix = []
            for p in parts:
                ix.append(p[7] + o)
                o += len(p[0])
            cat = lambda j, t: np.concatenate([p[j] for p in parts]).astype(t)
            I = np.concatenate(ix).astype("<u4")
            tri += len(I)
            out.append({"cell": list(cell), "mat": mat, "shadow": shadow, "nv": o, "ni": I.size, "v": put(cat(0, "<f4")), "n": put(cat(1, "<f4")), "t": put(cat(2, "<f4")), "uv": put(cat(3, "<f4")), "uv2": put(cat(4, "<f4")), "uv3": put(cat(5, "<f4")), "c": put(cat(6, "u1")), "i": put(I)})
        from scipy.spatial import ConvexHull

        hulls, ways = [], []
        for h in self.hulls:
            h = np.unique(h.round(4), axis=0)
            if len(h) >= 4 and (h.max(0) - h.min(0)).max() > 0.03:
                hulls.append([put(h.astype("<f4")), len(h)])
                try:
                    c = ConvexHull(h, qhull_options="QJ")
                except Exception:
                    continue
                f = c.simplices.copy()
                g = np.cross(h[f[:, 1]] - h[f[:, 0]], h[f[:, 2]] - h[f[:, 0]])
                back = np.einsum("ij,ij->i", g, c.equations[:, :3]) > 0
                f[back] = f[back][:, [0, 2, 1]]
                ways.append(h[f].reshape(-1, 3))
        fine = collections.defaultdict(list)
        for v, f, only, of in self.fine:
            if len(f):
                fine[self.cell((v.min(0) + v.max(0)) / 2) + (only, of)].append(v[f].reshape(-1, 3))
        for v, f, only, of in self.fine:
            if only and len(f):
                ways.append(v[f].reshape(-1, 3))
        ways = np.concatenate(ways).astype("<f4")
        ways = [put(ways), len(ways)]
        fz = []
        for k, l in sorted(fine.items()):
            a = np.concatenate(l).astype("<f4")
            fz.append({"cell": list(k[:3]), "only": k[3], "of": k[4], "at": put(a), "n": len(a)})
        lo = np.min([np.min([p[0].min(0) for p in c], 0) for c in self.chunks.values()], 0)
        hi = np.max([np.max([p[0].max(0) for p in c], 0) for c in self.chunks.values()], 0)
        ax = self.axes(lo, hi)
        sh = air(os.path.join(self.e, self.c["built"]), ax, self.moon())
        an = {"ax": [a.tolist() for a in ax], "sh": put(sh)}
        self.light.fill(lambda at: self.light_of(at, ax, sh))
        lay = self.light.sheets
        lt = {"n": len(lay)}
        if lay:
            lt.update({"w": lay[0][1].shape[1], "h": lay[0][1].shape[0], "rgb": [put(rgbe(l[1]).astype("<u4")) for l in lay], "lean": [put(np.concatenate([(l[2] * 255 + 0.5).astype("u1"), (l[3][..., None] if len(l) > 3 else np.full(l[2].shape[:2] + (1,), 255, "u1"))], -1)) for l in lay]})
        j = {"id": self.id, "air": an, "mats": self.desc, "chunks": out, "hulls": hulls, "ways": ways, "fine": fz, "light": lt, "lights": self.lights, **self.places(), **self.extra(put, ax, sh)}
        self.px.write()  # (by now everything has been asked for)
        json.dump(j, open(os.path.join(to, "map.json"), "w"), separators=(",", ":"))
        open(os.path.join(to, "map.bin"), "wb").write(b)
        print(len(out), "chunks", tri, "triangles", len(hulls), "hulls", len(fz), "fine", lt["n"], "light layers", len(self.lights), "lights", round(len(b) / 1e6, 1), "MB; missing", self.miss.most_common(12))
        print("bounds", lo.round(2), hi.round(2), "materials", len(self.desc), collections.Counter(d["kind"] for d in self.desc.values()))
        if self.px.lost:
            print("no picture of", sorted(self.px.lost))


if __name__ == "__main__":
    sys.modules["maps"] = sys.modules["__main__"]
    if sys.argv[2] == "forest":
        import forest

        B = forest.Forest(sys.argv[1], sys.argv[2])
    else:
        B = Build(sys.argv[1], sys.argv[2])
    B.run()
    B.write()
