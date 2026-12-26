"""The corners of a model that are the same in everything made one (python3 tools/weld.py <model.glb>): not a triangle, a
normal or a place changes, and the card works each of them out once and not three times."""
import json, struct, sys
import numpy as np
at = sys.argv[1]
b = open(at, 'rb').read()
n = struct.unpack_from('<I', b, 12)[0]
d = json.loads(b[20:20 + n])
data = b[20 + n + 8:]
KIND = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}
MANY = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
def read(i):
    a = d['accessors'][i]; v = d['bufferViews'][a['bufferView']]
    t = np.dtype(KIND[a['componentType']]); w = MANY[a['type']]; s = v.get('byteStride') or t.itemsize * w
    o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    raw = np.frombuffer(data, 'u1', count=s * (a['count'] - 1) + t.itemsize * w, offset=o)
    return np.lib.stride_tricks.as_strided(raw, (a['count'], t.itemsize * w), (s, 1)).copy().view(t).reshape(a['count'], w)
assert not set(d.get('extensionsRequired', [])) - {'EXT_texture_webp'}, d['extensionsRequired']
new = {}; was = now = 0
for m in d['meshes']:
    for p in m['primitives']:
        assert p.get('mode', 4) == 4 and not p.get('targets')
        keys = sorted(p['attributes'])
        arr = {k: read(p['attributes'][k]) for k in keys}
        c = len(arr[keys[0]])
        ix = read(p['indices']).ravel().astype('i8') if 'indices' in p else np.arange(c)
        rows = np.concatenate([arr[k].view('u1').reshape(c, -1) for k in keys], 1)
        _, first, inv = np.unique(rows, axis=0, return_index=True, return_inverse=True)
        order = np.argsort(first); rank = np.empty_like(order); rank[order] = np.arange(len(order))
        was += c; now += len(first)
        p['_new'] = (rank[inv.ravel()][ix], {k: arr[k][first[order]] for k in keys})
print(was, 'corners,', now, 'left')
keep = {}  # (what is no mesh's: pictures, bones)
used = set()
for m in d['meshes']:
    for p in m['primitives']:
        used |= {d['accessors'][i]['bufferView'] for i in list(p['attributes'].values()) + ([p['indices']] if 'indices' in p else [])}
out = bytearray(); views = []; accs = []
def view(raw, target=None):
    while len(out) % 4: out.append(0)
    v = {'buffer': 0, 'byteOffset': len(out), 'byteLength': len(raw)}
    if target: v['target'] = target
    out.extend(raw); views.append(v); return len(views) - 1
amap = {}
def other(i):  # an accessor or view kept as it is
    if i not in keep:
        v = d['bufferViews'][i]; o = v.get('byteOffset', 0)
        keep[i] = view(data[o:o + v['byteLength']])
        if 'byteStride' in v: views[keep[i]]['byteStride'] = v['byteStride']
    return keep[i]
for im in d.get('images', []):
    if 'bufferView' in im: im['bufferView'] = other(im['bufferView'])
def acc(i):
    if i not in amap:
        a = dict(d['accessors'][i]); a['bufferView'] = other(a['bufferView']); accs.append(a); amap[i] = len(accs) - 1
    return amap[i]
for s in d.get('skins', []):
    if 'inverseBindMatrices' in s: s['inverseBindMatrices'] = acc(s['inverseBindMatrices'])
for an in d.get('animations', []):
    for s in an['samplers']: s['input'] = acc(s['input']); s['output'] = acc(s['output'])
for m in d['meshes']:
    for p in m['primitives']:
        ix, arr = p.pop('_new')
        for k, v in arr.items():
            a = dict(d['accessors'][p['attributes'][k]]); a.pop('byteOffset', None)
            a['bufferView'] = view(v.tobytes(), 34962); a['count'] = len(v)
            accs.append(a); p['attributes'][k] = len(accs) - 1
        big = len(next(iter(arr.values()))) > 65535
        accs.append({'bufferView': view(ix.astype('<u4' if big else '<u2').tobytes(), 34963), 'componentType': 5125 if big else 5123, 'count': len(ix), 'type': 'SCALAR'})
        p['indices'] = len(accs) - 1
d['accessors'] = accs; d['bufferViews'] = views
while len(out) % 4: out.append(0)
d['buffers'] = [{'byteLength': len(out)}]
j = json.dumps(d, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4)
open(at, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(out)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(out), b'BIN\0') + bytes(out))
print(len(b), '->', 28 + len(j) + len(out))
