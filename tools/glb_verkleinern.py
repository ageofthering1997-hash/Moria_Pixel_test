# Verkleinert eine GLB (z. B. Sketchfab-Berge) fuer das Spiel:
#  - Tangenten weglassen (Godot rechnet sie beim Import selbst aus)
#  - Indizes als 16 Bit, wenn ein Teilnetz weniger als 65536 Punkte hat
#  - Texturen hoechstens TEXMAX gross, ohne Transparenz als JPG
#  - auf mehrere Dateien aufteilen (SPLIT), damit jede unter 25 MB bleibt
# Aufruf: python3 glb_verkleinern.py eingabe.glb ausgabe_basis TEXMAX SPLIT
import sys, json, struct, io
import numpy as np
from PIL import Image
src, dst, texmax, split = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
f = open(src, 'rb').read()
L = struct.unpack('<I', f[12:16])[0]
j = json.loads(f[20:20 + L])
blob = f[20 + L + 8:]
CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
def read_acc(i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
    off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    n = NC[a['type']]; dt = CT[a['componentType']]
    stride = v.get('byteStride', 0)
    if stride and stride != n * np.dtype(dt).itemsize:
        raw = np.frombuffer(blob, np.uint8, a['count'] * stride, off).reshape(a['count'], stride)
        return raw[:, :n * np.dtype(dt).itemsize].copy().view(dt).reshape(a['count'], n)
    return np.frombuffer(blob, dt, a['count'] * n, off).reshape(a['count'], n).copy()
def img_bytes(k):
    v = j['bufferViews'][j['images'][k]['bufferView']]
    return blob[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
# Bilder einmal umwandeln
imgs = []
for k in range(len(j.get('images', []))):
    im = Image.open(io.BytesIO(img_bytes(k)))
    alpha = im.mode in ('RGBA', 'LA') or 'transparency' in im.info
    if alpha:
        im = im.convert('RGBA')
        if im.getextrema()[3][0] == 255:
            alpha = False
    im = im.convert('RGBA' if alpha else 'RGB')
    if max(im.size) > texmax:
        s = texmax / max(im.size)
        im = im.resize((max(1, int(im.size[0] * s)), max(1, int(im.size[1] * s))), Image.LANCZOS)
    out = io.BytesIO()
    if alpha:
        im.save(out, 'PNG', compress_level=6); imgs.append((out.getvalue(), 'image/png'))
    else:
        im.save(out, 'JPEG', quality=90); imgs.append((out.getvalue(), 'image/jpeg'))
# Teilnetz-Knoten finden (mit Gesamt-Transform bis zur Wurzel)
def mat4(n):
    if 'matrix' in n: return np.array(n['matrix'], np.float64).reshape(4, 4).T
    m = np.eye(4)
    if 'scale' in n: m = np.diag(list(n['scale']) + [1.0]) @ m
    if 'rotation' in n:
        x, y, z, w = n['rotation']
        r = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])
        R = np.eye(4); R[:3, :3] = r; m = R @ m
    if 'translation' in n:
        T = np.eye(4); T[:3, 3] = n['translation']; m = T @ m
    return m
items = []
def walk(i, parent):
    n = j['nodes'][i]; m = parent @ mat4(n)
    if 'mesh' in n: items.append((n['mesh'], m))
    for c in n.get('children', []): walk(c, m)
for r in j['scenes'][j.get('scene', 0)]['nodes']: walk(r, np.eye(4))
groups = [items[g::split] for g in range(split)]
for gi, grp in enumerate(groups):
    bin_ = bytearray(); views = []; accs = []
    def add_view(data, target=None):
        while len(bin_) % 4: bin_.append(0)
        views.append({'buffer': 0, 'byteOffset': len(bin_), 'byteLength': len(data), **({'target': target} if target else {})})
        bin_.extend(data); return len(views) - 1
    def add_acc(arr, ctype, typ, target, minmax=False):
        vi = add_view(arr.tobytes(), target)
        a = {'bufferView': vi, 'componentType': ctype, 'count': int(arr.shape[0]), 'type': typ}
        if minmax: a['min'] = arr.min(0).tolist(); a['max'] = arr.max(0).tolist()
        accs.append(a); return len(accs) - 1
    meshes = []; nodes = []; used_mats = set()
    for mi, m in grp:
        prims = []
        for p in j['meshes'][mi]['primitives']:
            attrs = {}
            pos = read_acc(p['attributes']['POSITION']).astype(np.float32)
            attrs['POSITION'] = add_acc(pos, 5126, 'VEC3', 34962, True)
            if 'NORMAL' in p['attributes']:
                attrs['NORMAL'] = add_acc(read_acc(p['attributes']['NORMAL']).astype(np.float32), 5126, 'VEC3', 34962)
            if 'TEXCOORD_0' in p['attributes']:
                attrs['TEXCOORD_0'] = add_acc(read_acc(p['attributes']['TEXCOORD_0']).astype(np.float32), 5126, 'VEC2', 34962)
            np_ = {'attributes': attrs}
            if 'indices' in p:
                idx = read_acc(p["indices"]).reshape(-1)
                idx = idx[:len(idx) // 3 * 3]          # kaputte Restindizes (nicht durch 3 teilbar) weglassen
                if pos.shape[0] < 65536:
                    np_['indices'] = add_acc(idx.astype(np.uint16).reshape(-1, 1), 5123, 'SCALAR', 34963)
                else:
                    np_['indices'] = add_acc(idx.astype(np.uint32).reshape(-1, 1), 5125, 'SCALAR', 34963)
            if 'material' in p:
                np_['material'] = p['material']; used_mats.add(p['material'])
            prims.append(np_)
        meshes.append({'primitives': prims})
        nodes.append({'mesh': len(meshes) - 1, 'matrix': m.T.reshape(-1).tolist()})
    images = []
    for data, mime in imgs:
        vi = add_view(data); images.append({'bufferView': vi, 'mimeType': mime})
    out = {'asset': {'version': '2.0', 'generator': 'glb_verkleinern.py'}, 'scene': 0,
           'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
           'materials': j.get('materials', []), 'textures': j.get('textures', []), 'samplers': j.get('samplers', []),
           'images': images, 'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(bin_)}]}
    for k in ('materials', 'textures', 'samplers', 'images'):
        if not out[k]: del out[k]
    js = json.dumps(out, separators=(',', ':')).encode()
    while len(js) % 4: js += b' '
    while len(bin_) % 4: bin_.append(0)
    total = 12 + 8 + len(js) + 8 + len(bin_)
    name = dst + ('' if split == 1 else '_%d' % (gi + 1)) + '.glb'
    open(name, 'wb').write(struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(bin_), 0x004E4942) + bytes(bin_))
    print(name, total)
