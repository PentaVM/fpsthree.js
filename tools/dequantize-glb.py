"""Turns a GLB's quantized vertex attributes (KHR_mesh_quantization) into plain
floats, which is what Godot's importer reads. Nothing is lost: a normalized
integer becomes the number it stood for.
Usage: python3 tools/dequantize-glb.py file.glb [...]"""
import json, struct, sys
import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
for p in sys.argv[1:]:
    b = open(p, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    if "KHR_mesh_quantization" not in j.get("extensionsUsed", []):
        continue
    binc = bytearray(b[20 + n + 8:])
    done = {}
    for m in j["meshes"]:
        for pr in m["primitives"]:
            for k, ai in pr["attributes"].items():
                if not k.startswith(("POSITION", "NORMAL", "TEXCOORD", "TANGENT", "COLOR")):
                    continue
                a = j["accessors"][ai]
                if a["componentType"] == 5126 or ai in done:
                    continue
                done[ai] = 1
                bv = j["bufferViews"][a["bufferView"]]
                t, c = CT[a["componentType"]], N[a["type"]]
                off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
                stride = bv.get("byteStride", 0) or np.dtype(t).itemsize * c
                raw = np.frombuffer(bytes(binc), dtype=np.uint8)
                idx = off + np.arange(a["count"])[:, None] * stride + np.arange(np.dtype(t).itemsize * c)[None]
                v = np.frombuffer(raw[idx].tobytes(), dtype=t).reshape(a["count"], c).astype(np.float32)
                if a.get("normalized"):
                    mx = np.iinfo(t).max
                    v = np.maximum(v / mx, -1.0)
                if k == "NORMAL":
                    v = v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)
                v = v.astype(np.float32)
                while len(binc) % 4:
                    binc.append(0)
                j["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": v.nbytes, "target": 34962})
                binc += v.tobytes()
                a.update(bufferView=len(j["bufferViews"]) - 1, componentType=5126, byteOffset=0)
                a.pop("normalized", None)
                if "min" in a:
                    a["min"], a["max"] = v.min(0).tolist(), v.max(0).tolist()
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in j:
            j[key] = [x for x in j[key] if x != "KHR_mesh_quantization"]
            if not j[key]:
                del j[key]
    while len(binc) % 4:
        binc.append(0)
    j["buffers"][0]["byteLength"] = len(binc)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(binc)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binc), 0x004E4942) + bytes(binc)
    open(p, "wb").write(out)
    print(p, len(b), "->", len(out))
