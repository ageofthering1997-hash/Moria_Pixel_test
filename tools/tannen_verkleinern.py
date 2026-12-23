# Verkleinert die 4096er-Texturen im Tannen-Paket auf 2048 (fuer schnelleres Laden/Importieren, Datei < 25 MB).
# Bilder ohne Transparenz (Rinde, Normal-Maps, Rauheit) werden als JPG gespeichert (glTF erlaubt das).
# Aufruf: python3 tannen_verkleinern.py eingabe.glb ausgabe.glb
import sys, json, struct, io
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
f = open(src, 'rb').read()
L = struct.unpack('<I', f[12:16])[0]
j = json.loads(f[20:20 + L])
binoff = 20 + L + 8
binlen = struct.unpack('<I', f[20 + L:24 + L])[0]
blob = f[binoff:binoff + binlen]
bv = j['bufferViews']
img_views = {im['bufferView']: k for k, im in enumerate(j['images'])}
new = bytearray()
for i, v in enumerate(bv):
    data = blob[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
    if i in img_views:
        im = Image.open(io.BytesIO(data))
        has_alpha = im.mode in ('RGBA', 'LA') or 'transparency' in im.info
        if has_alpha:
            im = im.convert('RGBA')
            if im.getextrema()[3][0] == 255:
                has_alpha = False
        im = im.convert('RGBA' if has_alpha else 'RGB')
        if max(im.size) > 2048:
            im = im.resize((im.size[0] // 2, im.size[1] // 2), Image.LANCZOS)
        out = io.BytesIO()
        if has_alpha:
            im.save(out, 'PNG', compress_level=6)
            j['images'][img_views[i]]['mimeType'] = 'image/png'
        else:
            im.save(out, 'JPEG', quality=92)
            j['images'][img_views[i]]['mimeType'] = 'image/jpeg'
        data = out.getvalue()
    while len(new) % 4:
        new += b'\0'
    v['byteOffset'] = len(new)
    v['byteLength'] = len(data)
    new += data
while len(new) % 4:
    new += b'\0'
j['buffers'][0]['byteLength'] = len(new)
js = json.dumps(j, separators=(',', ':')).encode()
while len(js) % 4:
    js += b' '
total = 12 + 8 + len(js) + 8 + len(new)
out = struct.pack('<III', 0x46546C67, 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(new), 0x004E4942) + bytes(new)
open(dst, 'wb').write(out)
print(len(f), '->', len(out))
