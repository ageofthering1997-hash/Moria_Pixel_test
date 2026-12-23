# Macht aus Leons SpriteCook-Felsbild eine saubere, nahtlos kachelbare Fels-Textur:
# sauberen Ausschnitt nehmen, ausgebrannte weisse Flecken (Generierungsfehler) auffuellen,
# Helligkeit ausgleichen, Raender per versetzter Kopie mit unregelmaessiger Maske nahtlos machen.
import sys, numpy as np, cv2
src, out = sys.argv[1], sys.argv[2]
X0, Y0, S = int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
img = cv2.imread(src, cv2.IMREAD_UNCHANGED)
g = cv2.cvtColor(img[:, :, :3], cv2.COLOR_BGR2GRAY)
c = g[Y0:Y0 + S, X0:X0 + S].copy()
# grosse, fast weisse Flaechen = Fehler -> auffuellen (kleine Schneeflecken bleiben)
m = (c > 238).astype(np.uint8)
n, lab, st, _ = cv2.connectedComponentsWithStats(m, 8)
bad = np.zeros_like(m)
for i in range(1, n):
    if st[i, cv2.CC_STAT_AREA] > 120:
        bad[lab == i] = 1
bad = cv2.dilate(bad, np.ones((7, 7), np.uint8))
c = cv2.inpaint(c, bad * 255, 9, cv2.INPAINT_TELEA)
print('aufgefuellt:', int(bad.sum()), 'Pixel')
# grossflaechige Helligkeit ausgleichen (sonst sieht man das Kachelmuster)
f = c.astype(np.float32)
low = cv2.GaussianBlur(f, (0, 0), S / 6)
f = f - low + low.mean()
f = (f - f.mean()) / (f.std() + 1e-6) * 42 + 128
# nahtlos: Mitte = Original, Raender = um S/2 verschobene Kopie, Uebergang unregelmaessig
r = np.roll(np.roll(f, S // 2, 0), S // 2, 1)
yy, xx = np.mgrid[0:S, 0:S] / S
d = np.minimum.reduce([xx, 1 - xx, yy, 1 - yy])            # Abstand zum Rand
rng = np.random.default_rng(5)
nz = cv2.GaussianBlur(rng.random((S, S)).astype(np.float32), (0, 0), S / 25)
nz = (nz - nz.min()) / (nz.max() - nz.min())
w = np.clip((d + (nz - 0.5) * 0.12 - 0.12) / 0.10, 0, 1)
t = f * w + r * (1 - w)
t = np.clip(t, 0, 255).astype(np.uint8)
t = cv2.resize(t, (512, 512), interpolation=cv2.INTER_AREA)
cv2.imwrite(out, t)
# Kontrolle: 2x2 gekachelt
cv2.imwrite(out.replace('.png', '_2x2_kontrolle.png'), np.tile(t, (2, 2)))
