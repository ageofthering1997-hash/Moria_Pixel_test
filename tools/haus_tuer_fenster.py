# Pixel-Texturen fuer Tuer und Fenster des Zwergen-Steinhauses (nach Leons Pixelbild, 20.12.2026)
#  haus_fenster.png : Rundbogenfenster mit Steinrahmen, warm leuchtendes Glas, dunkles Fensterkreuz (32x48)
#  haus_tuer.png    : Rundbogentuer aus Holzbohlen mit Eisenbaendern, Nieten, Ring, Steinrahmen (40x56)
import sys, numpy as np
from PIL import Image
out = sys.argv[1]
def arch_mask(w, h, r):
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    cx = w / 2.0
    inside = (yy >= r) | (((xx - cx) ** 2 + (yy - r) ** 2) <= r * r)
    return inside
def frame_and_inner(w, h, border):
    outer = arch_mask(w, h, w / 2.0)
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    cx = w / 2.0; r = w / 2.0 - border
    inner = ((yy >= w / 2.0) & (xx > border) & (xx < w - border) & (yy < h - border)) | (((xx - cx) ** 2 + (yy - w / 2.0) ** 2) <= r * r)
    inner &= yy < h - border
    return outer, inner
stone = [np.array(c, np.uint8) for c in ([38, 46, 58], [58, 70, 84], [80, 94, 110], [104, 118, 134])]
rng = np.random.default_rng(3)
# --- Fenster ---
W, H, B = 32, 48, 4
outer, inner = frame_and_inner(W, H, B)
img = np.zeros((H, W, 4), np.uint8)
yy, xx = np.mgrid[0:H, 0:W]
fr = outer & ~inner
img[fr, :3] = stone[2]; img[fr, 3] = 255
# Steinfugen im Rahmen
for y in range(0, H, 6):
    img[y, :, :3][fr[y]] = stone[1]
# Kontur
edge = outer & ~np.roll(outer, 1, 1) | outer & ~np.roll(outer, -1, 1) | outer & ~np.roll(outer, 1, 0) | outer & ~np.roll(outer, -1, 0)
img[edge, :3] = stone[0]
# Glas: warmes Licht, in der Mitte heller
d = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H * 0.55) / (H * 0.55)) ** 2)
g1 = np.array([255, 214, 120]); g2 = np.array([232, 140, 48]); g3 = np.array([170, 80, 30])
t = np.clip(d, 0, 1)[..., None]
glass = np.where(t < 0.5, g1 * (1 - t * 2) + g2 * (t * 2), g2 * (2 - t * 2) + g3 * (t * 2 - 1))
img[inner, :3] = glass[inner].astype(np.uint8); img[inner, 3] = 255
# Fensterkreuz + Sprossen
mull = np.zeros_like(inner)
mull[:, W // 2 - 1:W // 2 + 1] = True
mull[int(H * 0.52):int(H * 0.52) + 2, :] = True
mull[int(H * 0.78):int(H * 0.78) + 1, :] = True
mull &= inner
img[mull, :3] = [44, 30, 22]
# Fensterbank-Schatten unten
img[H - B:H, :, :3][outer[H - B:H]] = stone[1]
Image.fromarray(img).save(out + '/haus_fenster.png')
# --- Tuer ---
W, H, B = 40, 56, 4
outer, inner = frame_and_inner(W, H, B)
img = np.zeros((H, W, 4), np.uint8)
yy, xx = np.mgrid[0:H, 0:W]
fr = outer & ~inner
img[fr, :3] = stone[2]; img[fr, 3] = 255
for y in range(0, H, 7):
    img[y, :, :3][fr[y]] = stone[1]
edge = outer & ~np.roll(outer, 1, 1) | outer & ~np.roll(outer, -1, 1) | outer & ~np.roll(outer, 1, 0) | outer & ~np.roll(outer, -1, 0)
img[edge, :3] = stone[0]
wood = [np.array(c, np.uint8) for c in ([62, 36, 22], [92, 56, 32], [118, 74, 42], [140, 92, 54])]
pw = 5
for x in range(W):
    plank = (x - B) // pw
    base = 1 + (plank % 2)
    for y in range(H):
        if inner[y, x]:
            c = base + (1 if rng.random() < 0.12 else 0) - (1 if rng.random() < 0.08 else 0)
            img[y, x, :3] = wood[int(np.clip(c, 0, 3))]
            if (x - B) % pw == 0:
                img[y, x, :3] = wood[0]
img[inner, 3] = 255
# Mittelspalt (Doppeltuer)
img[:, W // 2, :3][inner[:, W // 2]] = [30, 18, 12]
# Eisenbaender mit Nieten
iron = np.array([52, 56, 62], np.uint8); iron_h = np.array([96, 102, 110], np.uint8)
for by in (int(H * 0.38), int(H * 0.62), int(H * 0.85)):
    for y in (by, by + 1):
        row = inner[y]
        img[y, row, :3] = iron
    for x in range(B + 2, W - B - 1, 4):
        if inner[by, x]:
            img[by, x, :3] = iron_h
# Ringgriffe
for cx in (W // 2 - 3, W // 2 + 3):
    cy = int(H * 0.55)
    for a in np.linspace(0, 2 * np.pi, 16, endpoint=False):
        x = int(round(cx + 1.6 * np.cos(a))); y = int(round(cy + 1.6 * np.sin(a)))
        img[y, x, :3] = [170, 140, 70]
# Bogen-Schlussstein
img[0:B + 1, W // 2 - 2:W // 2 + 2, :3][outer[0:B + 1, W // 2 - 2:W // 2 + 2]] = stone[3]
Image.fromarray(img).save(out + '/haus_tuer.png')
print('ok')
