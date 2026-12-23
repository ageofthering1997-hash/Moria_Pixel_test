# Pixel-Texturen und Waffen-Sprites fuer die Marktstaende (16 Pixel pro Meter, harte Pixel)
import numpy as np, os, sys
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else 'tex'
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(3)
def save(a, name): Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name))
def jitter(base, n, s): return np.array(base, float) + rng.normal(0, s, (n, 3))

# Holzplanken (waagrecht), 32x32 = 2 m
def planks(base, dark, name):
    a = np.zeros((32, 32, 3))
    for r in range(8):
        tone = np.array(base, float) * rng.uniform(0.85, 1.12)
        for x in range(32):
            for y in range(4):
                g = 1.0 + 0.07 * np.sin(x * 0.7 + r * 2.1 + y * 1.3) + rng.normal(0, 0.04)
                a[r * 4 + y, x] = tone * g
        a[r * 4 + 3, :] = dark                       # Fuge
        off = rng.integers(0, 32)
        a[r * 4:r * 4 + 3, off] = np.array(dark) * 1.15   # Stoss
        if rng.random() < 0.5:
            kx = rng.integers(2, 30); a[r * 4 + 1, kx] = np.array(dark) * 1.2   # Ast
    save(a, name)
planks((122, 82, 52), (58, 36, 24), 'holz_planken.png')
planks((92, 62, 42), (42, 26, 18), 'holz_dunkel.png')
planks((150, 108, 70), (78, 52, 34), 'holz_hell.png')
# Balken (senkrechte Maserung), 16x32
a = np.zeros((32, 16, 3))
for x in range(16):
    t = (96, 64, 40) if x % 5 else (70, 46, 30)
    for y in range(32):
        a[y, x] = np.array(t, float) * (1 + 0.06 * np.sin(y * 0.5 + x) + rng.normal(0, 0.035))
a[:, 0] = (52, 34, 22); a[:, 15] = (52, 34, 22)
save(a, 'holz_balken.png')
# Steinziegel, 32x32 = 2 m (Ziegel 8x4 Pixel = 0,5 x 0,25 m)
a = np.zeros((32, 32, 3)) + np.array((52, 54, 62))
for r in range(8):
    off = 4 if r % 2 else 0
    for c in range(-1, 5):
        tone = np.array((112, 114, 124), float) * rng.uniform(0.82, 1.12) + rng.normal(0, 4, 3)
        for y in range(3):
            for x in range(7):
                X = (c * 8 + off + x) % 32
                v = tone * (1 + rng.normal(0, 0.05))
                if y == 0: v = v * 1.12
                a[r * 4 + y, X] = v
save(a, 'stein_ziegel.png')
# Dachschindeln (Schiefer), 32x32
a = np.zeros((32, 32, 3)) + np.array((34, 36, 46))
for r in range(8):
    off = 3 if r % 2 else 0
    for c in range(-1, 6):
        tone = np.array((70, 74, 92), float) * rng.uniform(0.8, 1.15)
        for y in range(3):
            for x in range(5):
                X = (c * 6 + off + x) % 32
                a[r * 4 + y, X] = tone * (1.0 - 0.1 * y)
save(a, 'dach_schiefer.png')
planks((112, 74, 46), (50, 32, 22), 'dach_holz.png')
# Markisen-Streifen (16x16 = 1 m, 2 Streifen), leichte Stoff-Schattierung
for name, c1, c2 in [('rot', (176, 44, 40), (232, 214, 176)), ('blau', (40, 70, 150), (214, 180, 80)),
                     ('gruen', (40, 110, 70), (226, 214, 170)), ('lila', (104, 50, 130), (222, 206, 172)),
                     ('braun', (120, 76, 40), (210, 186, 140))]:
    a = np.zeros((16, 16, 3))
    for x in range(16):
        col = np.array(c1 if (x // 8) % 2 == 0 else c2, float)
        for y in range(16):
            a[y, x] = col * (1 - 0.08 * ((x % 8) in (0, 7))) * (1 + rng.normal(0, 0.025))
    save(a, f'markise_{name}.png')
# Metall (Amboss, Beschlaege), 16x16
a = jitter((70, 72, 80), 256, 5).reshape(16, 16, 3); save(a, 'metall_dunkel.png')
# Glut (Esse), 16x16
a = np.zeros((16, 16, 3))
for y in range(16):
    for x in range(16):
        v = rng.random()
        a[y, x] = (255, 200, 80) if v > 0.8 else ((240, 110, 30) if v > 0.4 else (150, 40, 20))
save(a, 'glut.png')

# ---- Waffen und Werkzeug als Sprites (durchsichtig, dunkler Umriss) ----
STEEL = [(80, 86, 98), (140, 148, 160), (196, 204, 214), (236, 240, 246)]
WOOD = [(70, 44, 26), (110, 72, 42), (146, 100, 60)]
GOLD = [(140, 100, 30), (210, 160, 50), (250, 214, 110)]
def canvas(w, h): return np.zeros((h, w, 4), np.uint8)
def px(a, x, y, c):
    if 0 <= y < a.shape[0] and 0 <= x < a.shape[1]: a[y, x] = (*c, 255)
def outline(a):
    m = a[..., 3] > 0
    o = np.zeros_like(m)
    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        o |= np.roll(np.roll(m, dy, 0), dx, 1)
    o &= ~m
    a[o] = (24, 20, 22, 255)
    return a
def vline(a, x, y0, y1, cols):
    for y in range(y0, y1):
        for i, c in enumerate(cols): px(a, x + i, y, c)
def sword():
    a = canvas(14, 46)
    for y in range(2, 32):
        w = 1 if y < 5 else 2
        for x in range(7 - w, 7 + w): px(a, x, y, STEEL[2] if x == 6 else STEEL[1])
        px(a, 6, y, STEEL[3])
    for x in range(1, 13): px(a, x, 32, GOLD[1]); px(a, x, 33, GOLD[0])
    vline(a, 6, 34, 41, [WOOD[1], WOOD[0]])
    for y in range(41, 44):
        for x in range(5, 9): px(a, x, y, GOLD[2] if y == 41 else GOLD[1])
    return outline(a)
def axe(double=False):
    a = canvas(26, 50)
    vline(a, 12, 4, 48, [WOOD[2], WOOD[1]])
    for y in range(4, 20):
        d = int(8 * np.sin(np.pi * (y - 4) / 16)) + 2
        for x in range(14, 14 + d): px(a, x, y, STEEL[1] if x < 13 + d else STEEL[3])
        if double:
            for x in range(12 - d, 12): px(a, x, y, STEEL[1] if x > 12 - d else STEEL[3])
    for y in range(6, 18): px(a, 14, y, STEEL[0])
    return outline(a)
def hammer():
    a = canvas(22, 46)
    vline(a, 10, 10, 44, [WOOD[2], WOOD[1]])
    for y in range(2, 11):
        for x in range(3, 19): px(a, x, y, STEEL[2] if y < 4 else (STEEL[1] if y < 9 else STEEL[0]))
    for x in range(3, 19): px(a, x, 6, GOLD[1])
    return outline(a)
def spear():
    a = canvas(10, 64)
    vline(a, 4, 12, 63, [WOOD[2], WOOD[1]])
    for y in range(1, 13):
        w = min(y, 13 - y) // 2 + 1
        for x in range(5 - w, 5 + w): px(a, x, y, STEEL[3] if x == 4 else STEEL[1])
    for x in range(3, 7): px(a, x, 13, GOLD[1])
    return outline(a)
def mace():
    a = canvas(18, 42)
    vline(a, 8, 12, 41, [WOOD[1], WOOD[0]])
    for y in range(2, 13):
        for x in range(3, 15):
            if (x - 8.5) ** 2 + (y - 7) ** 2 < 26: px(a, x, y, STEEL[2] if x < 8 and y < 7 else STEEL[1])
    for (x, y) in ((8, 0), (9, 0), (1, 7), (16, 7), (8, 14), (9, 14), (3, 2), (14, 2)): px(a, x, y, STEEL[3])
    return outline(a)
def shield():
    a = canvas(30, 30)
    for y in range(30):
        for x in range(30):
            r = ((x - 14.5) ** 2 + (y - 14.5) ** 2) ** 0.5
            if r < 13.5: px(a, x, y, STEEL[1] if r > 11.5 else (WOOD[2] if (x // 5) % 2 else WOOD[1]))
            if r < 3.2: px(a, x, y, STEEL[2] if r > 1.6 else STEEL[3])
    return outline(a)
def tongs():
    a = canvas(12, 36)
    for y in range(2, 34):
        o = 1 if y < 12 else max(0, (y - 12) // 6)
        px(a, 5 - o, y, STEEL[0]); px(a, 6 + o, y, STEEL[1])
    return outline(a)
for n, f in [('schwert', sword), ('axt', axe), ('doppelaxt', lambda: axe(True)), ('hammer', hammer),
             ('speer', spear), ('streitkolben', mace), ('schild', shield), ('zange', tongs)]:
    Image.fromarray(f()).save(os.path.join(OUT, f'waffe_{n}.png'))
print('ok')
