# Baut aus Leons Wolkenbildern (weisse Wolken vor Schachbrett-Hintergrund) einen Wolken-Atlas fuer den Himmel.
# Schachbrett wird exakt herausgerechnet: Wolke = (Bild - Hintergrund) / (1 - Hintergrund).
# Aufruf: python3 wolken_atlas.py bild1.jpg:72:44 bild2.jpg:72:44 ... ausgabe_ordner
import sys, json
import numpy as np
from PIL import Image
from scipy import ndimage
Image.MAX_IMAGE_PIXELS = None
args = sys.argv[1:-1]
out = sys.argv[-1]
cuts = []
for a in args:
    f, nx, ny = a.rsplit(':', 2)
    nx, ny = int(nx), int(ny)
    im = np.asarray(Image.open(f).convert('L')).astype(np.float32) / 255.0
    H, W = im.shape
    px, py = W / nx, H / ny
    yy, xx = np.mgrid[0:H, 0:W]
    par = ((np.floor((xx + 0.5) / px) + np.floor((yy + 0.5) / py)) % 2).astype(np.uint8)
    reg = (slice(0, int(py * 3)), slice(0, int(px * 6)))
    v0 = np.median(im[reg][par[reg] == 0]); v1 = np.median(im[reg][par[reg] == 1])
    bg = np.where(par == 0, v0, v1)
    c = np.clip((im - bg) / (1 - bg), 0, 1)
    # Rest-Schachbrett in halbdurchsichtigen, grauen Wolken: Anteil, der mit dem Kaestchenmuster mitschwingt, abziehen
    sg = np.where(par == 0, 1.0, -1.0).astype(np.float32)
    cs = ndimage.zoom(c, 0.25, order=1); sgs = ndimage.zoom(sg, 0.25, order=0)
    e = cs - ndimage.uniform_filter(cs, size=int(px / 4) + 1)
    g = ndimage.uniform_filter(e * sgs, size=int(px / 2)) / np.maximum(ndimage.uniform_filter(sgs * sgs, size=int(px / 2)), 1e-3)
    c = np.clip(cs - g * sgs, 0, 1)
    c[c < 0.015] = 0
    m = ndimage.binary_dilation(c > 0.04, iterations=6)
    lab, n = ndimage.label(m)
    for i, sl in enumerate(ndimage.find_objects(lab)):
        h = sl[0].stop - sl[0].start; w = sl[1].stop - sl[1].start
        if h * w < 40000 or w > 6 * h:      # Fetzen und Reste (Randlinien) weglassen
            continue
        y0 = max(sl[0].start - 4, 0); x0 = max(sl[1].start - 4, 0)
        sub = c[y0:sl[0].stop + 4, x0:sl[1].stop + 4] * (lab[y0:sl[0].stop + 4, x0:sl[1].stop + 4] == i + 1)
        cuts.append(sub)
# Atlas packen (Regal-Verfahren), 2048 x 2048
AW = 2048
rects = []
atlas = np.zeros((AW, AW), np.float32)
x = y = rowh = 0
for s in cuts:
    sc = min(1.0, 900.0 / s.shape[1], 420.0 / s.shape[0])
    t = np.asarray(Image.fromarray((s * 255).astype(np.uint8)).resize((int(s.shape[1] * sc), int(s.shape[0] * sc)), Image.LANCZOS)).astype(np.float32) / 255
    h, w = t.shape
    if x + w + 8 > AW:
        x = 0; y += rowh + 8; rowh = 0
    atlas[y:y + h, x:x + w] = t
    rects.append([x / AW, y / AW, w / AW, h / AW])
    x += w + 8; rowh = max(rowh, h)
H = y + rowh
H2 = 1 << int(np.ceil(np.log2(H)))
atlas = atlas[:H2]
rects = [[r[0], r[1] * AW / H2, r[2], r[3] * AW / H2] for r in rects]
Image.fromarray((atlas * 255).astype(np.uint8)).save(out + '/wolken_atlas.png')
json.dump({'size': [AW, H2], 'rects': rects}, open(out + '/wolken_atlas.json', 'w'), indent=1)
print(len(rects), 'Wolken, Atlas', AW, 'x', H2)
for r in rects: print([round(v, 4) for v in r], 'Seitenverhaeltnis', round(r[2] * AW / (r[3] * H2), 2))
