"""Strips three.js userData ("extras") out of a GLB written by GLTFExporter.
The game's objects carry big userData (whole geometry caches) that the
exporter copies into the JSON chunk: 40 MB of it for a 4 MB rifle.
Usage: python3 tools/strip-glb-extras.py file.glb [...]"""
import json, struct, sys

def strip(o):
    if isinstance(o, dict):
        o.pop("extras", None)
        for v in o.values():
            strip(v)
    elif isinstance(o, list):
        for v in o:
            strip(v)

for p in sys.argv[1:]:
    b = open(p, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    strip(j)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    rest = b[20 + n:]
    out = struct.pack("<III", 0x46546C67, 2, 20 + len(js) + len(rest)) + struct.pack("<II", len(js), 0x4E4F534A) + js + rest
    open(p, "wb").write(out)
    print(p, len(b), "->", len(out))
