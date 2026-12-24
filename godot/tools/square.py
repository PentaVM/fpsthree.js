"""python3 tools/square.py some.glb ...

Makes the tangents of a model square to its normals, in place: Blender leaves them a hair off, and the engine's small
form of a mesh then turns some faces the wrong way (tools/square.gd says why)."""
import json, struct, sys
import numpy as np


def square(path):
    b = bytearray(open(path, "rb").read())
    n, = struct.unpack_from("<I", b, 12)
    j = json.loads(bytes(b[20 : 20 + n]))
    done = set()

    def of(i, w):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        assert a["componentType"] == 5126 and v.get("byteStride", 4 * w) == 4 * w, "another form"
        return np.frombuffer(b, "<f4", a["count"] * w, 28 + n + v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)

    for m in j["meshes"]:
        for p in m["primitives"]:
            a = p["attributes"]
            if "TANGENT" not in a or a["TANGENT"] in done:
                continue
            done.add(a["TANGENT"])
            N, T = of(a["NORMAL"], 3).astype(float), of(a["TANGENT"], 4)
            N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
            t = T[:, :3] - N * np.einsum("ij,ij->i", N, T[:, :3])[:, None]
            l = np.linalg.norm(t, axis=1)
            lost = l <= 1e-4  # (along the normal itself: any that is square will do)
            t[lost] = np.cross(N[lost], np.where(abs(N[lost][:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))
            T[:, :3] = t / np.linalg.norm(t, axis=1)[:, None]
            of(a["NORMAL"], 3)[:] = N
    open(path, "wb").write(b)
    return len(done)


if __name__ == "__main__":
    for f in sys.argv[1:]:
        print(f, square(f), "meshes")
