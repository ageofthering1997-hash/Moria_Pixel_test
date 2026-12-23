# Aus Leons SpriteCook-Bildern (20.12.2026): Fensterrahmen (aus der Wand-Kachel ausgeschnitten),
# Fensterglas (bernsteinfarben mit Eisensprossen) dahinter eingesetzt -> haus_fenster_sc.png;
# zweite Tuer-Kachel: mittlere Doppeltuer freigestellt -> haus_tuer_sc2.png
import sys, numpy as np, cv2
FR, PA, DO, OUT = sys.argv[1:5]
def load(p): return cv2.imread(p).astype(np.float32)
def white(img, thr=232): return img.min(2) > thr
# --- Rahmen: Ausschnitt + Form-Maske (Bogen oben, Pfeiler + Bank unten) ---
f = load(FR)[335:690, 380:650]
h, w = f.shape[:2]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
# Form des Rahmens genau nachgezeichnet (sonst schauen Wandsteine raus, Leon 20.12.2026):
# Bogen (aussen r 114), Schlussstein, Kapitelle, Saeulen, Saeulenfuesse, Bank, Laibung innen
def rect(x0, x1, y0, y1): return (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)
cx, cy, r = 135.0, 138.0, 114.0
shape = ((((xx - cx) ** 2 + (yy - cy) ** 2) <= r * r) & (yy <= cy + 2))
shape |= rect(95, 172, 8, 75)                                  # Schlussstein
shape |= rect(12, 63, 126, 168) | rect(202, 257, 126, 168)      # Kapitelle
shape |= rect(21, 55, 165, 282) | rect(210, 246, 165, 282)      # Saeulen
shape |= rect(15, 61, 274, 308) | rect(204, 252, 274, 308)      # Saeulenfuesse
shape |= rect(10, 262, 300, 347)                               # Fensterbank
shape |= rect(53, 212, 128, 305)                               # Laibung + Oeffnung
# Rand ringsum 4 px wegnehmen: dort lagen noch schmale Streifen Wand/Fuge (Leon 20.12.2026, 2. Hinweis)
shape = cv2.erode(shape.astype(np.uint8), np.ones((9, 9), np.uint8)).astype(bool)
opening = white(f) & shape
# Oeffnung etwas aufweiten (weisse Kanten weg)
opening = cv2.dilate(opening.astype(np.uint8), np.ones((5, 5), np.uint8)).astype(bool) & shape
ys, xs = np.nonzero(opening)
ox0, ox1, oy0, oy1 = xs.min(), xs.max(), ys.min(), ys.max()
# --- Glas: freistellen und in die Oeffnung skalieren ---
p = load(PA)[375:635, 405:615]
pm = ~white(p, 225)
pys, pxs = np.nonzero(pm)
p = p[pys.min():pys.max() + 1, pxs.min():pxs.max() + 1]; pm = pm[pys.min():pys.max() + 1, pxs.min():pxs.max() + 1]
tw, th = (ox1 - ox0 + 1) + 16, (oy1 - oy0 + 1) + 14
p = cv2.resize(p, (tw, th), interpolation=cv2.INTER_AREA)
pm = cv2.resize(pm.astype(np.uint8), (tw, th), interpolation=cv2.INTER_NEAREST).astype(bool)
canvas = np.zeros((h, w, 4), np.float32)
px0, py0 = ox0 - 8, oy0 - 4
sub = canvas[py0:py0 + th, px0:px0 + tw]
sub[..., :3][pm] = p[pm]; sub[..., 3][pm] = 255
# Luecken zwischen Glas-Bogen und Oeffnung dunkel fuellen (Laibung innen), sonst sieht man die Hauswand
gapm = opening & (canvas[..., 3] < 1)
canvas[gapm, :3] = [34, 30, 28]; canvas[gapm, 3] = 255
front = shape & ~opening
# Steinrahmen in Farbe/Helligkeit der Hauswand (stein_bloecke_gross.jpg), Leon 20.12.2026
if len(sys.argv) > 5:
    wl = cv2.imread(sys.argv[5]).astype(np.float32)
    lw = wl @ np.array([0.114, 0.587, 0.299], np.float32)
    lf = f @ np.array([0.114, 0.587, 0.299], np.float32)
    tint = wl.reshape(-1, 3).mean(0) / lw.mean()
    mf, sf = lf[front].mean(), lf[front].std()
    L = (lf - mf) / (sf + 1e-6) * lw.std() * 1.1 + lw.mean() * 0.85   # etwas dunkler: das Fensterlicht hellt den Rahmen im Spiel auf
    f = np.clip(L[..., None] * tint[None, None, :], 0, 255)
canvas[front, :3] = f[front]; canvas[front, 3] = 255
out = cv2.resize(canvas, (192, int(round(192 * h / w))), interpolation=cv2.INTER_AREA)
out[..., 3] = np.where(out[..., 3] > 127, 255, 0)
cv2.imwrite(OUT + '/haus_fenster_sc.png', np.clip(out, 0, 255).astype(np.uint8))
print('Fenster', out.shape)
# --- Tuer 2 (mittlere Doppeltuer; Nachbartueren beruehren sie seitlich -> Form-Maske Rundbogen) ---
d = load(DO)
full = ~white(d, 228)
cols = full[500:660, 380:640].mean(0)           # Spalten mit Tuer im unteren Teil
# Kanten: Tuer liegt zwischen den beiden weissen Luecken links/rechts bei y ~ 330-340 (oberhalb der Nachbarn)
row = full[400, 380:640]
xs = np.nonzero(row)[0] + 380
x0d = 410; x1d = 613
ys = np.nonzero(full[:, (x0d + x1d) // 2])[0]
y0d = int(ys[(ys > 330) & (ys < 360)].min()); y1d = 681
d = d[y0d:y1d, x0d:x1d]
hh, ww = d.shape[:2]
yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32) + 0.5
rr = ww / 2.0
dm = ((yy >= rr) | (((xx - rr) ** 2 + (yy - rr) ** 2) <= rr * rr)) & ~white(d, 228)
dm = cv2.morphologyEx(dm.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8)).astype(bool)
rgba = np.dstack([d, dm.astype(np.float32) * 255])
rgba = cv2.resize(rgba, (256, int(round(256 * hh / ww))), interpolation=cv2.INTER_AREA)
rgba[..., 3] = np.where(rgba[..., 3] > 127, 255, 0)
cv2.imwrite(OUT + '/haus_tuer_sc2.png', np.clip(rgba, 0, 255).astype(np.uint8))
print('Tuer2', rgba.shape, y0d)
