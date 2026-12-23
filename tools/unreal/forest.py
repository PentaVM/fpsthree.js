"""What the forest house asks of maps.py beyond the hospital: levels in parts, a landscape, plants by the
thousand (as instances, each with the light of its place), doors on hinges, and its own masters' materials."""
import collections, glob, json, math, os, re, struct
import numpy as np
import maps as M
from level import Level, P, last, ours

HOUSE = (np.array([-106.0, 4.0, -26.0]), np.array([-70.0, 20.0, 12.0]))  # where the air is worked out by the metre
PLANTS = {"Foliage_Material_Kiwi", "MA_Summer", "MA_Grass", "MA_GroundPlants", "MM_MasterORM", "M_Foliage_Material", "M_Barks"}
LIKE = {"SM_Cinder_Block_02": "SM_Cinder_Block_01", "SM_Cinder_Block_06": "SM_Cinder_Block_01"}  # (the game's own, that the pak only names)
# what the pak only names, by the colour it would have: linear, roughness, metal
FLAT = [("Door_Comp", (0.32, 0.30, 0.27), 0.38, 1.0), ("Glass", (0.5, 0.55, 0.55), 0.1, 0.0), ("wood|chair|crate|skirt|lath|plank|chest|ply", (0.16, 0.10, 0.06), 0.8, 0.0), ("concrete|brick|cinder|plaster|InnerWall|Debris|Broken|Wall|Dorms", (0.27, 0.26, 0.24), 0.95, 0.0),
    ("metal|trashcan|barrel|van_under|wheel|tools|shopping|bed_frame|Fence", (0.20, 0.20, 0.20), 0.55, 0.7), ("van|bike", (0.55, 0.52, 0.42), 0.4, 0.0), ("plasticred", (0.4, 0.03, 0.02), 0.4, 0.0), ("black", (0.01, 0.01, 0.01), 0.3, 0.0), ("tarp", (0.05, 0.10, 0.16), 0.6, 0.0), ("", (0.22, 0.20, 0.17), 0.85, 0.0)]


_of = M.made_of
M.made_of = lambda n: "earth" if re.search("DirtRoad|Mossy|Rock_Face|Rocks?_|Roots|Embank|Mound|Forest_", n or "") else _of(n)


def material(name, m, px):
    t, v, n, s, root, refs = m["tex"], m["vec"], m["num"], m["sw"], m["root"], m["refs"]
    cut = m["over"].get("BlendMode") == "BLEND_Masked"
    own = lambda *k: next((t[x] for x in k if t.get(x)), None)
    ref = lambda r: next((x for x in refs if x and re.search(r, x)), None)
    one = [1.0, 1.0, 1.0, 1.0]

    def plain(b, nr, o, how="orm", **more):
        soft = cut and more.pop("soft", False)
        d = {"kind": "layers", "b": px.want(b, "ba" if cut else "b"), "n": px.want(nr, "n"), "o": px.want(o, how), "cut": cut, "two": bool(m["over"].get("TwoSided")), "orm": [1.0, 1.0, 1.0, 1.0]}
        if soft:
            d["cloth"] = True
        d.update(more)
        return d

    def lit(d):  # (what is switched on)
        how = n.get("Emissive Intensity", 5.0 if (name or "").lower().endswith("_on") else 0.0)
        if own("Emissive") and how > 1.0 and "off" not in (name or "").lower():
            d["e"], d["glow"] = px.want(own("Emissive"), "b"), how
        return d

    if root is None:
        for r, c, ro, me in FLAT:
            if re.search(r, name or "", re.I):
                return {"kind": "flat", "color": list(c), "rough": ro, "metal": me}
    if "Invisible" in root:
        return {"kind": "none"}
    if "Water" in root:
        return {"kind": "flat", "color": [0.012, 0.016, 0.013], "rough": 0.07, "metal": 0.0}
    if root == "MM_Black":
        return {"kind": "flat", "color": [0.0, 0.0, 0.0], "rough": 1.0, "metal": 0.0}
    if root in ("M_Basic", "M_Basic_Two_Colors", "M_Foliage", "M_Translucent"):
        two = root == "M_Basic_Two_Colors"
        d = plain(own("BaseColorTexture"), own("Normal"), own("MaskMap"), "hdrp4" if two else "hdrp", soft=root != "M_Basic")
        d["orm"][1] = n.get("Roughness Adjustment", 1.0)
        d["tint"] = v.get("BaseColor A" if two else "BaseColor", one)
        if two:
            d["tint2"], d["pair"] = v.get("BaseColor B", one), True
        return lit(d)
    if root in ("M_Basic_Material", "M_Blend_Material", "M_Foliage_Material"):
        d = plain(own("BaseColorTexture", "BaseColor Texture"), own("Normal"), own("AO_R_MT"), soft=root == "M_Foliage_Material")
        d["tint"] = v.get("BaseColor Tint", v.get("BaseColor", one))
        return lit(d)
    if root == "MS_DefaultMaterial_Kiwi":
        return plain(own("Albedo"), own("Normal"), own("Mask"))
    if root in ("Foliage_Material_Kiwi",):
        return plain(own("Albedo"), own("Normal"), None, soft=True)
    if root == "MM_MasterORM":
        return plain(own("Color"), own("Normal"), own("ORM"), soft=True)
    if root == "MA_Summer":
        if "leaf" in name:
            return plain(None, "Leaf_N", "Leaf_AOSM", "aosh", soft=True) | {"b": px.want("Leaf_A_02", "ba", "Leaf_O")}
        k = "Branch" if "branch" in name else "Bark"
        d = {"kind": "layers", "b": px.want("Branch_A" if k == "Branch" else "Bark_A_", "b"), "n": px.want(k + "_N", "n"), "o": px.want(k + "_AOSH", "aosh"), "cut": False, "two": False, "orm": list(one)}
        d["tint"] = [n.get("Branch Brightness", 1.0)] * 3 + [1.0] if k == "Branch" else one
        return d
    if root in ("MA_Grass", "MA_GroundPlants"):
        d = plain(None, ref("_N|Normal"), None, soft=True)
        d["b"] = px.want(ref("Albedo|_A$"), "ba", ref("Opacity|_O$"))
        d["tint"] = v.get("Tint", one)
        return d
    if root == "M_Barks":
        return {"kind": "layers", "b": px.want("TX_Bark_D", "b"), "n": px.want("TX_Bark_N", "n"), "o": None, "cut": False, "two": True, "orm": [1.0, 0.9, 0.0, 1.0], "moss": {"b": px.want("TX_Moss_D", "b"), "n": px.want("TX_Moss_N", "n"), "tile": 2.0, "by_uv": True, "from": 0.35, "to": 0.95}}
    if root in ("M_Curb", "MM_Road", "M_VertexBlend"):
        b, nr, o, h = {"M_Curb": ("curb_a_BC", "curb_a_N", "curb_a_M", "rma"), "MM_Road": ("Bitmap2Material_3_Base_Color", "Bitmap2Material_3_Normal", "Bitmap2Material_3_RHAo", "rha"), "M_VertexBlend": (own("D2"), own("N2"), own("M2"), "orm")}[root]
        d = plain(b, nr, o, h)
        up = {"M_Curb": (0.55, 1.0), "MM_Road": (0.0, 0.0), "M_VertexBlend": (0.25, 0.75)}[root]
        d["moss"] = {"b": px.want(own("D1") or "Albedo_2K_tjmnaerdy", "ba", own("Height") or "tjmnaerdy_2K_Displacement"), "n": px.want(own("N1") or "Normal_2K_tjmnaerdy", "n"), "tile": 0.5, "from": up[0], "to": up[1], "painted": root == "MM_Road"}
        return d
    if root in ("MM_PBR_Color", "MM_PBR_Color_Masked"):
        d = plain(own("Albedo") or ref("_BC"), own("Normals") or ref("_N$"), own("Masks (RMA)") or ref("_M$"), "rma")
        d["tint"] = v.get("Color", one)
        return d
    if root in ("m_Prop_Dealer_Boiler_Vats3", "Mi_Prop_Dealer_Boiler_Vats", "MI_Prop_Hotel_Metal_Stud"):
        return plain(ref("BaseColor"), ref("Normal"), ref("Roughness"))
    if root in ("M_Glass", "M_Glass_Material"):
        return {"kind": "glass", "color": v.get("BaseColor", [0.4, 0.42, 0.42, 1]), "alpha": 0.16, "rough": 0.06, "dirt": px.want(own("BaseColorTexture"), "ba"), "grime": True}
    if root in ("M_Decal", "M_Decal_Color"):
        return {"kind": "alpha", "b": px.want(own("BaseColorTexture"), "ba"), "n": px.want(own("Normal"), "n"), "o": px.want(own("MaskMap"), "hdrp"), "tint": v.get("BaseColor", one)}
    if root == "M_treeline":
        p = v.get("Power", one)[0]
        return plain(None, "treeline_Normal", None, soft=True) | {"b": px.want("treeline_BC", "ba", "treeline_Mask"), "tint": [p, p, p, 1.0]}
    if root == "M_Blend":
        g = lambda k, d: n.get(k, d)
        return {"kind": "blend", "b": px.want(own("BaseColor Texture"), "b"), "n": px.want(own("Normal"), "n"), "o": px.want(own("MaskMap"), "hdrp4"), "bB": px.want(own("Worn BaseColor Texture"), "b"), "nB": px.want(own("Worn Normal"), "n"), "oB": px.want(own("Worn MaskMap"), "hdrp"), "mask": px.want(own("MultiMask Texture"), "m"),
            "tint": v.get("BaseColor Tint", one), "tint2": v.get("BaseColor B Tint", one) if s.get("Two Colors Blend") else v.get("BaseColor Tint", one), "tintB": v.get("Worn Color Tint", one), "dirt_c": v.get("Dirt Color", [0.02, 0.02, 0.01, 1]), "orm": [g("AO Intensity", 1.0), g("Roughness Adjustment", 1.0), 1.0, 1.0],
            "grunge": [g("Grunge Offset", 0.5), g("Grunge Contrast", 1.0), 1.0 if s.get("Use Grunge") else 0.0, -1.0 if s.get("Invert Grunge") else 1.0], "tri1": [g("Triplanar 1 Offset", 0.5), g("Triplanar 1 Contrast", 1.0), g("Triplanar 1 Tile", 1.0) if s.get("Use Triplanar 1") else 0.0, -1.0 if s.get("Invert Triplanar 1") else 1.0],
            "high": [g("HeightMask Offset", 0.5), g("HeightMask Contrast", 1.0), 1.0 if s.get("Limit Grunge & Triplanar 1 with Height") else 0.0, -1.0 if s.get("Invert HeightMask") else 1.0], "tri2": [g("Triplanar 2 Offset", 0.5), g("Triplanar 2 Contrast", 1.0), g("Triplanar 2 Tile", 1.0) if s.get("Use Triplanar 2") else 0.0, -1.0 if s.get("Invert Triplanar 2") else 1.0],
            "paint": [g("VP Mask Offset", 0.5), g("VP Mask Contrast", 1.0), g("VP Mask Tile", 1.0) if s.get("Use VertexPaint") else 0.0, g("VP Width", 0.0)], "soil": [g("Dirt Offset", 0.5), g("Dirt Contrast", 1.0), g("Dirt Tile", 1.0) if s.get("Use Dirt") else 0.0, 1.0 if s.get("Limit Dirt with Height") else 0.0], "soilh": [g("Dirt HeightMask Offset", 0.5), g("Dirt HeightMask Contrast", 1.0), 0.0, 0.0]}
    print("  (no words for", name, root, ")")
    return {"kind": "flat", "color": [0.25, 0.24, 0.22], "rough": 0.9, "metal": 0.0}


def ground(m, px):
    t = m["tex"]
    d = {"kind": "land"}
    for k in range(4):
        d["b%d" % k] = px.want(t["Albedo_L%d" % k], "ba", t["HeightMap_L%d" % k])
        d["n%d" % k] = px.want(t["NormalMap_L%d" % k], "n")
    return d


class Pages(M.Light):
    """The baked light of only the pieces drawn with it, laid together in pages of one size."""

    W, H = 2048, 1024

    def __init__(self, built, folder):
        super().__init__(built, folder)
        self.blocks, self.free, self.pages, self.small = {}, collections.defaultdict(list), [], []
        self.sh, self.dark = {}, {}
        for p in glob.glob(folder.replace("/light/", "/shadow/") + "/*.raw"):
            n = os.path.basename(p).split(".")
            w, h = map(int, n[4].split("x"))
            self.dark[n[1]] = np.fromfile(p, np.uint8).reshape(h, w)

    def block(self, w, h):
        """A free w x h of some page (powers of two, w = 2h)."""
        if self.free[w]:
            return self.free[w].pop()
        if w >= self.W:
            self.pages.append([len(self.pages), np.zeros((self.H, self.W, 3), np.float32), np.full((self.H, self.W, 3), 0.5, np.float32), np.zeros((self.H, self.W), np.uint8)])
            return (len(self.pages) - 1, 0, 0)
        p, x, y = self.block(w * 2, h * 2)
        self.free[w] += [(p, x + w, y + h), (p, x, y + h), (p, x + w, y)]
        return (p, x, y)

    def tiny(self, at):
        """A few texels for a piece no light was baked for: they take that of the air where it stands."""
        p, x, y = self.block(8, 4)
        self.small.append((p, x, y, at))
        return (p, 0.0, 0.0, (x + 4) / self.W, (y + 2) / self.H)

    def fill(self, light):
        if self.small:
            rgb, lean = light(np.array([q[3] for q in self.small]))
            for (p, x, y, _), c, l in zip(self.small, rgb, lean):
                self.pages[p][1][y : y + 4, x : x + 8] = c / 0.282
                self.pages[p][2][y : y + 4, x : x + 8] = np.clip(l * 0.282 / 1.2 + 0.5, 0, 1)

    def moon(self, guid, lm, r, w, h, shift):
        """How far from its shadow's edge each of those texels is (what the light build left for the moon)."""
        s = (self.m.get(guid) or {}).get("ShadowMap")
        if not s or not s.get("Texture"):
            return 0
        from scipy.ndimage import map_coordinates

        t = self.dark[s["Texture"]["ObjectName"].split(":")[1].strip("'")]
        c, d, a, b = lm["CoordinateScale"], lm["CoordinateBias"], s["CoordinateScale"], s["CoordinateBias"]
        b = {"X": shift[0], "Y": shift[1]} if shift is not None else b
        u = (np.arange(r[0], r[2]) + 0.5 - d["X"] * w) / (c["X"] * w) * a["X"] + b["X"]
        v = (np.arange(r[1], r[3]) + 0.5 - d["Y"] * h) / (c["Y"] * h) * a["Y"] + b["Y"]
        g = np.meshgrid(v * t.shape[0] - 0.5, u * t.shape[1] - 0.5, indexing="ij")
        return map_coordinates(t.astype(np.float32), g, order=1, mode="nearest")

    def put(self, guid, shift=None, shift2=None):
        guid = (guid or "").replace("-", "").upper()
        k = (guid, tuple(shift) if shift is not None else None)
        if k in self.done:
            return self.done[k]
        o = None
        b = self.m.get(guid)
        lm = b and b.get("LightMap")
        if lm and lm.get("Textures") and lm["Textures"][0]:
            if shift is not None:
                lm = {**lm, "CoordinateBias": {"X": shift[0], "Y": shift[1]}}
            n = lm["Textures"][0]["ObjectName"].split(":")[1].strip("'")
            t = self.maps.get(n)
            h, w = t.shape[0] // 2, t.shape[1]
            if n not in self.blocks:
                self.blocks[n] = (self.block(w, h), np.zeros((h, w), bool))
            (p, x, y), used = self.blocks[n]
            rgb, lean, r, _, _ = M.li.chart(t, lm)
            ys, xs = slice(r[1], r[3]), slice(r[0], r[2])
            free = ~used[ys, xs]
            free[1:-1, 1:-1] = True
            Y, X = slice(r[1] + y, r[3] + y), slice(r[0] + x, r[2] + x)
            self.pages[p][1][Y, X][free] = rgb[free]
            self.pages[p][2][Y, X][free] = (np.clip(lean[..., [2, 1, 0]] / 1.2 + 0.5, 0, 1))[free]
            k3 = self.moon(guid, lm, r, w, h, shift2)
            if not np.isscalar(k3):
                self.pages[p][3][Y, X][free] = (k3 + 0.5).astype(np.uint8)[free]
            used[ys, xs] = True
            c, d = lm["CoordinateScale"], lm["CoordinateBias"]
            o = (p, c["X"] * w / self.W, c["Y"] * h / self.H, (d["X"] * w + x) / self.W, (d["Y"] * h + y) / self.H)
        self.done[k] = o
        return o

    @property
    def sheets(self):
        return self.pages


def axis(lo, hi, a, b, fine, wide):
    """Places along one way: close together from a to b, far apart beyond."""
    out = [a - k * wide for k in range(int(math.ceil((a - lo) / wide)), 0, -1)] + list(np.linspace(a, b, int(round((b - a) / fine)) + 1)) + [b + k * wide for k in range(1, int(math.ceil((hi - b) / wide)) + 1)]
    return np.array(out)


class Forest(M.Build):
    def __init__(self, ext, id):
        super().__init__(ext, id)
        self.herd = collections.defaultdict(list)
        self.doors = []
        self.box = [np.full(3, 9e9), np.full(3, -9e9)]
        self.sub = [Level(p, self.L.lib) for p in sorted(glob.glob(os.path.join(self.e, "levels", "*.json"))) if not re.search("Dawn|Audio|missionSelector|Forest_House.json", p)]

    def mat(self, n):
        if n not in self.desc:
            self.desc[n] = ground(self.mats.get("MI_Landscape_AtmoHouse"), self.px) if n == "LAND" else material(n, self.mats.get(n), self.px)
        return self.desc[n]

    def plant(self, m, mats):
        return any(self.mats.get(x)["root"] in PLANTS for x in mats if x) and len(m.i) > 0

    def run(self):
        self.level(self.L, self.c["paint"])
        for l in self.sub:
            if "Night" in l.file:
                self.level(l, "paint/" + l.file)
        self.land()
        self.lamps()
        main = self.L
        for l in self.sub:
            self.L = l
            self.lamps()
        self.L = main

    def level(self, L, paints):
        for i, e, q, n, xs in L.meshes():
            a = L.actor(e)
            ap = (a or {}).get("Properties") or {}
            if ap.get("bHidden") or q.get("bHiddenInGame") or q.get("bVisible") is False or n in self.c["skip"]:
                continue
            m = self.get(LIKE.get(n, n))
            if m is None:
                self.miss[n] += len(xs)
                continue
            ov = [last(o) for o in q.get("OverrideMaterials") or []]
            mats = [ov[k] if k < len(ov) and ov[k] else b for k, b in enumerate(m.h["mats"])]
            if a and "Door" in a["Type"] and e["Name"].startswith("DoorChunk"):
                self.leaf(a["Name"], m, xs[0], mats)
                continue
            hit = (q.get("BodyInstance") or {}).get("CollisionProfileName") != "NoCollision" and "NoCollision" not in (q.get("BodyInstance") or {}).get("CollisionEnabled", "")
            if self.plant(m, mats):
                for x in xs:
                    self.herd[(LIKE.get(n, n), tuple(mats), math.floor(x[0, 3] / 12), math.floor(x[2, 3] / 12), bool(q.get("CastShadow", True)))].append(x)
                    if hit and self.mats.get(mats[0])["root"] in ("M_Barks", "MA_Summer") and m.hi[1] > 2.0:
                        self.trunk(m, x)
                continue
            p = os.path.join(self.e, paints, "%d.col" % i)
            paint = np.fromfile(p, np.uint8).reshape(-1, 4) if os.path.exists(p) else None
            if paint is not None and len(paint) != len(m.v):
                paint = None
            g = (e.get("LODData") or [{}])[0].get("MapBuildDataId")
            each = (self.light.m.get((g or "").replace("-", "").upper()) or {}).get("PerInstanceLightmapData") or []
            for k, x in enumerate(xs):
                b = each[k] if k < len(each) else None
                l = self.light.put(g, *[(b[n]["X"], b[n]["Y"]) for n in ("LightmapUVBias", "ShadowmapUVBias")]) if b else self.light.put(g)
                self.piece(m, x, mats, paint, l or self.light.tiny((m.lo + m.hi) / 2 @ x[:3, :3].T + x[:3, 3]), q.get("CastShadow", True), i)
                if hit:
                    self.solids(m, x, mats)

    def trunk(self, m, x):
        """A tree is stopped at by its trunk: an eight-sided post as thick as it is at breast height."""
        s = np.linalg.norm(x[:3, 1])
        v = m.v[(m.v[:, 1] * s > 0.6) & (m.v[:, 1] * s < 1.8)]
        if len(v) < 3:
            return
        c = np.median(v[:, [0, 2]], 0)
        r = min(float(np.percentile(np.linalg.norm(v[:, [0, 2]] - c, axis=1), 40)), 0.45)
        a = np.arange(8) * math.pi / 4
        k = np.concatenate([np.stack([c[0] + np.cos(a) * r, a * 0 + h / s, c[1] + np.sin(a) * r], 1) for h in (-0.5, 5.0)])
        h = k @ x[:3, :3].T + x[:3, 3]
        self.hulls.append(h)
        from scipy.spatial import ConvexHull

        self.fine.append((h, ConvexHull(h).simplices, False, "wood"))

    def leaf(self, who, m, x, mats):
        d = next((d for d in self.doors if d["who"] == who), None)
        if d is None:
            d = {"who": who, "x": x, "parts": collections.defaultdict(list), "lo": np.full(3, 9e9), "hi": np.full(3, -9e9)}
            self.doors.append(d)
        y = np.linalg.inv(d["x"]) @ x
        v = m.v @ y[:3, :3].T + y[:3, 3]
        d["lo"], d["hi"] = np.minimum(d["lo"], v.min(0)), np.maximum(d["hi"], v.max(0))
        col = m.c if m.c is not None else np.full((len(v), 4), 255, np.uint8)
        for q in m.h["sections"]:
            f = m.i[q["i"] // 3 : q["i"] // 3 + q["n"]]
            if not len(f) or self.mat(mats[q["m"]])["kind"] == "none":
                continue
            u, inv = np.unique(f, return_inverse=True)
            z = np.zeros((len(u), 3))
            z[:, 2] = -1
            d["parts"][mats[q["m"]]].append((v[u], (m.n @ y[:3, :3].T)[u], np.column_stack([(m.t @ y[:3, :3].T)[u], m.s[u]]), m.uv[0][u], z, m.uv[0][u], col[u], inv.reshape(-1, 3)))

    def land(self):
        """The landscape: a mesh of its heights, what lies on it as its corners' colours."""
        F = os.path.join(self.e, "land", "Forest_House")
        raw = {}
        for p in glob.glob(F + "/*.raw"):
            n = os.path.basename(p).split(".")
            w, h = map(int, n[4].split("x"))
            raw[n[1]] = np.fromfile(p, np.uint8).reshape(h, w, 4)[..., [2, 1, 0, 3]].astype(np.float32)
        for i, e in enumerate(self.L.d):
            if e["Type"] != "LandscapeComponent":
                continue
            q = e["Properties"]
            root = next(x for x in self.L.d if x["Type"] == "Landscape")["Properties"]["RootComponent"]
            r = self.L.d[int(root["ObjectPath"].rpartition(".")[2])]["Properties"]
            o, s = np.array([r["RelativeLocation"][k] for k in "XYZ"]), np.array([r["RelativeScale3D"][k] for k in "XYZ"])
            N = q["ComponentSizeQuads"] + 1
            H = raw[last(q["HeightmapTexture"])]
            x0, y0 = int(round(q["HeightmapScaleBias"]["Z"] * H.shape[1])), int(round(q["HeightmapScaleBias"]["W"] * H.shape[0]))
            c = H[y0 : y0 + N, x0 : x0 + N]
            z = (c[..., 0] * 256 + c[..., 1] - 32768) / 128
            bx, by = q.get("SectionBaseX", 0), q.get("SectionBaseY", 0)
            gx, gy = np.meshgrid(np.arange(N), np.arange(N))
            v = np.stack([gx + bx, gy + by, z], -1) * s + o
            nx, ny = c[..., 2] / 127.5 - 1, c[..., 3] / 127.5 - 1
            nr = np.stack([nx, np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1)), ny], -1)
            W, hole = np.zeros((N, N, 4)), np.zeros((N, N), bool)
            for a in q["WeightmapLayerAllocations"]:
                T = raw[last(q["WeightmapTextures"][a["WeightmapTextureIndex"]])]
                bz, bw = int(round(q["WeightmapScaleBias"]["Z"] * T.shape[1] - 0.5)), int(round(q["WeightmapScaleBias"]["W"] * T.shape[0] - 0.5))
                w = T[bw : bw + N, bz : bz + N, a["WeightmapTextureChannel"]]
                n = a["LayerInfo"]["ObjectName"] if a["LayerInfo"] else ""
                if "DataLayer" in n:
                    hole = w > 127
                else:
                    W[..., int(re.search(r"Layer(\d)", n)[1])] = w
            W = (W / np.maximum(W.sum(-1), 1)[..., None] * 255 + 0.5).astype(np.uint8)
            idx = np.arange(N * N).reshape(N, N)
            keep = ~(hole[:-1, :-1] | hole[1:, :-1] | hole[:-1, 1:] | hole[1:, 1:])
            a, b, d, f = idx[:-1, :-1][keep], idx[:-1, 1:][keep], idx[1:, :-1][keep], idx[1:, 1:][keep]
            tri = np.concatenate([np.stack([a, b, f], 1), np.stack([a, f, d], 1)])
            V = (v.reshape(-1, 3) / 100.0)[:, [0, 2, 1]]
            g = np.cross(V[tri[0, 1]] - V[tri[0, 0]], V[tri[0, 2]] - V[tri[0, 0]])
            if g[1] > 0:
                tri = tri[:, [0, 2, 1]]
            lm = self.light.put(q.get("MapBuildDataId"))
            l2 = np.column_stack([((gx.ravel() + 0.5) / N) * lm[1] + lm[3], ((gy.ravel() + 0.5) / N) * lm[2] + lm[4], np.full(N * N, lm[0])]) if lm else np.column_stack([np.zeros((N * N, 2)), np.full(N * N, -1.0)])
            uv = V[:, [0, 2]] / 2.5
            tan = np.tile([1.0, 0.0, 0.0, -1.0], (N * N, 1))
            self.mat("LAND")
            self.box = [np.minimum(self.box[0], V.min(0)), np.maximum(self.box[1], V.max(0))]
            self.chunks[(self.cell(V.mean(0)), "LAND", False)].append((V, nr.reshape(-1, 3), tan, uv, l2, uv, W.reshape(-1, 4), tri))
            self.fine.append((V, tri, True, "earth"))

    def moon(self):
        """What the moon sends (of irradiance) and where it is."""
        q = next(e["Properties"] for l in [self.L] + self.sub for e in l.d if e["Type"] == "DirectionalLightComponent")
        c = np.array([q["LightColor"][k] for k in "RGB"]) / 255.0
        r = q["RelativeRotation"]
        p, y = math.radians(r["Pitch"]), math.radians(r["Yaw"])
        return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4) * q["Intensity"], -np.array([math.cos(p) * math.cos(y), math.sin(p), math.cos(p) * math.sin(y)])

    def light_of(self, at, ax, sh):
        """The air's light at places: its middle (rgb) and which way it leans."""
        from scipy.interpolate import RegularGridInterpolator as R

        n = [len(a) for a in ax]
        z = sh.reshape(*n, 9, 3)
        at = np.stack([np.clip(at[:, k], ax[k][0], ax[k][-1]) for k in range(3)], 1)
        c = R(ax, z[..., :4, :])(at)
        rgb = np.maximum(c[:, 0], 0) * 0.282095
        lum = np.array([0.2126, 0.7152, 0.0722])
        l = np.maximum(c[:, 0] @ lum, 1e-9)[:, None] * 0.282095
        return rgb, np.clip((2 / 3 * 0.488603) * np.stack([c[:, 3] @ lum, c[:, 1] @ lum, c[:, 2] @ lum], 1) / l, -2, 2)

    def axes(self, lo, hi):
        a, b = HOUSE
        lo, hi = self.box[0] - [0, 2, 0], self.box[1] + [0, 14, 0]  # (past the land there is only what is looked at)
        return [axis(lo[0], hi[0], a[0], b[0], 1.0, 4.0), axis(lo[1], min(hi[1], 30.0), a[1], b[1], 1.0, 4.0), axis(lo[2], hi[2], a[2], b[2], 1.0, 4.0)]

    def extra(self, put, ax, sh):
        """The plants and the doors."""
        key, meshes, herds, n, tri = {}, [], [], 0, 0
        for (name, mats, cx, cz, shadow), xs in sorted(self.herd.items(), key=lambda k: str(k[0])):
            if (name, mats) not in key:
                m = self.get(name)
                secs = []
                for q in m.h["sections"]:
                    f = m.i[q["i"] // 3 : q["i"] // 3 + q["n"]]
                    if not len(f) or self.mat(mats[q["m"]])["kind"] == "none":
                        continue
                    u, inv = np.unique(f, return_inverse=True)
                    col = m.c[u] if m.c is not None else np.full((len(u), 4), 255, np.uint8)
                    z = np.zeros((len(u), 3))
                    z[:, 2] = -1
                    w = lambda a, t="<f4": put(np.asarray(a).astype(t))
                    secs.append({"mat": mats[q["m"]], "nv": len(u), "ni": inv.size, "v": w(m.v[u]), "n": w(m.n[u]), "t": w(np.column_stack([m.t[u], m.s[u]])), "uv": w(m.uv[0][u]), "uv2": w(z), "uv3": w(m.uv[0][u]), "c": w(col, "u1"), "i": w(inv, "<u4")})
                key[(name, mats)] = len(meshes)
                meshes.append({"name": name, "secs": secs, "high": float(m.hi[1])})
            k = key[(name, mats)]
            X = np.array(xs)
            low = X[:, :3, 3] + [0, 0.4, 0]
            high = max(min(meshes[k]["high"], 6.0) * 0.8, 0.5)
            up = X[:, :3, 3] + X[:, :3, 1] * high
            a, la = self.light_of(low, ax, sh)
            b, lb = self.light_of(up, ax, sh)
            la = (la + lb) / 2
            more = np.clip(b.sum(1) / np.maximum(a.sum(1), 1e-6), 0, 8)
            herds.append({"mesh": k, "n": len(xs), "shadow": shadow, "x": put(X[:, :3, :].astype("<f4")), "a": put(np.column_stack([a, la[:, 0]]).astype("<f4")), "b": put(np.column_stack([more, la[:, 1:], high * np.linalg.norm(X[:, :3, 1], axis=1)]).astype("<f4"))})
            n += len(xs)
            tri += len(xs) * sum(s["ni"] for s in meshes[k]["secs"]) // 3
        doors = []
        for d in self.doors:
            secs = []
            for mat, parts in d["parts"].items():
                o, ix = 0, []
                for p in parts:
                    ix.append(p[7] + o)
                    o += len(p[0])
                cat = lambda j, t="<f4": put(np.concatenate([p[j] for p in parts]).astype(t))
                I = np.concatenate(ix).astype("<u4")
                secs.append({"mat": mat, "nv": o, "ni": I.size, "v": cat(0), "n": cat(1), "t": cat(2), "uv": cat(3), "uv2": cat(4), "uv3": cat(5), "c": cat(6, "u1"), "i": put(I)})
            doors.append({"name": d["who"], "x": d["x"][:3, :].tolist(), "lo": d["lo"].tolist(), "hi": d["hi"].tolist(), "secs": secs})
        print(len(meshes), "plants", n, "times,", tri, "triangles in", len(herds), "herds;", len(doors), "doors", [np.round(d["hi"] - d["lo"], 2).tolist() for d in self.doors][:3])
        e, to = self.moon()
        return {"moon": {"color": e.tolist(), "to": to.tolist()}, "meshes": meshes, "herds": herds, "doors": doors}
