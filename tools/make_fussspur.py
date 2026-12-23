# Erzeugt Pixel-Fussabdruecke fuer den Schnee: textures/fussspur_l.png / _r.png (Farbe+Alpha) und _n.png (Normal-Map)
# Abdruck 10x16 Pixel (ca. 0,19 x 0,30 m), Spitze oben. Innen festgetretener Schnee mit Stiefelprofil, aussen ein heller Rand.
import numpy as np, sys, os
from PIL import Image
out = sys.argv[1] if len(sys.argv) > 1 else '.'
W, H = 12, 18                       # mit 1 px Rand rundum
rows = {  # Zeile: (von, bis) Spalten des Abdrucks (innerhalb 12 Spalten)
    1: (4, 8), 2: (3, 9), 3: (2, 10), 4: (2, 10), 5: (2, 10), 6: (2, 10), 7: (2, 10), 8: (3, 10), 9: (3, 9),
    10: (4, 9), 11: (4, 9), 12: (3, 9), 13: (3, 9), 14: (3, 9), 15: (3, 9), 16: (4, 8)}
m = np.zeros((H, W), bool)
for r, (a, b) in rows.items():
    m[r, a:b] = True
h = np.zeros((H, W))
h[m] = -1.0
edge = m & ~(np.roll(m, 1, 0) & np.roll(m, -1, 0) & np.roll(m, 1, 1) & np.roll(m, -1, 1))
h[edge] = -0.6
rim = ~m & (np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1))
h[rim] = 0.35
tread = m & ~edge & np.isin(np.arange(H)[:, None].repeat(W, 1), [3, 6, 13])
h[tread] = -1.25
col = np.zeros((H, W, 4), np.uint8)
col[m] = (152, 166, 205, 235)
col[edge] = (132, 146, 190, 235)
col[tread] = (118, 132, 180, 240)
col[rim] = (246, 249, 255, 150)
# Normal-Map aus der Hoehe (Mulde)
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
n = np.stack([-gx * 0.9, gy * 0.9, np.ones_like(h)], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
nm = ((n * 0.5 + 0.5) * 255).astype(np.uint8)
na = np.dstack([nm, np.where(m | rim, 255, 0).astype(np.uint8)])
for side, flip in (('r', False), ('l', True)):
    c, nn = col, na.copy()
    if flip:
        c = c[:, ::-1]
        nn = nn[:, ::-1].copy()
        nn[..., 0] = 255 - nn[..., 0]
    Image.fromarray(c, 'RGBA').save(os.path.join(out, f'fussspur_{side}.png'))
    Image.fromarray(nn, 'RGBA').save(os.path.join(out, f'fussspur_{side}_n.png'))
