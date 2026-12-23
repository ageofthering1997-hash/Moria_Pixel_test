# Laeufer fuer die Markthalle: aus Leons SpriteCook-Bild die Runen/Rauten in der Mitte entfernen
# (Mitte ganz blau, nur Stoff), goldene Raender bleiben unveraendert.
import sys, cv2, numpy as np
src, out = sys.argv[1], sys.argv[2]
a = cv2.imread(src).astype(np.float32)
H, W, _ = a.shape
X0, X1 = 158, 862                       # Mitte zwischen den Goldraendern
c = a[:, X0:X1].copy()
B, G, R = c[..., 0], c[..., 1], c[..., 2]
gold = ((R - B) > -38).astype(np.uint8)
gold = cv2.dilate(gold, np.ones((7, 7), np.uint8))
fill = c.copy(); todo = gold.astype(bool)
for dy, dx in [(32, 32), (32, 0), (0, 32), (-32, -32), (16, 48), (48, 16), (-16, 40), (40, -16), (24, 8), (8, 24)]:
    if not todo.any():
        break
    sh = np.roll(np.roll(c, dy, 0), dx, 1)
    shg = np.roll(np.roll(gold, dy, 0), dx, 1).astype(bool)
    use = todo & ~shg
    fill[use] = sh[use]
    todo &= ~use
print('nicht gefuellt:', int(todo.sum()))
if todo.any():
    fill = cv2.inpaint(np.clip(fill, 0, 255).astype(np.uint8), todo.astype(np.uint8) * 255, 5, cv2.INPAINT_TELEA).astype(np.float32)
# Rest-Goldschimmer weg: in der Mitte Farbe Richtung Stoffblau ziehen, wo noch Gelb ist
B, G, R = fill[..., 0], fill[..., 1], fill[..., 2]
yel = np.clip(((R - B) + 50) / 30.0, 0, 1)[..., None]
med = np.median(fill.reshape(-1, 3)[~gold.reshape(-1).astype(bool)], 0)
fill = fill * (1 - yel) + (med + (fill - fill.mean((0, 1)))*0.3) * yel
a[:, X0:X1] = fill
cv2.imwrite(out, np.clip(a, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])
