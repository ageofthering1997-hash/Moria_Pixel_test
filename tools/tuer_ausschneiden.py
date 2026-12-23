# Schneidet aus Leons SpriteCook-Bild (viele versetzte Tueren) die mittlere Tuer aus,
# ergaenzt die unteren Ecken (dort lagen die Nachbartueren davor) mit dem Stueck 165 px weiter oben
# (Bohlen/Rahmen laufen senkrecht durch) und speichert sie mit Rundbogen-Alpha.
import sys, numpy as np, cv2
a = cv2.imread(sys.argv[1]).astype(np.float32)
out = sys.argv[2]
X0, Y0, X1, Y1 = 350, 282, 676, 733           # mittlere Tuer im Original
CX, R = 513.0, 163.0                          # Bogenmitte x, Radius (Bogen oben)
yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]].astype(np.float32)
def neighbor(cx):                              # Nachbartuer der Reihe darunter (davor)
    cy = 702.0
    return (((xx - cx) ** 2 + (yy - cy) ** 2) <= (R + 16) ** 2) | ((yy >= cy) & (np.abs(xx - cx) <= R + 16))
cover = neighbor(257.0) | neighbor(769.0)
fill = a.copy()
SH = 165
for _ in range(2):
    src = np.roll(fill, SH, 0)
    m = cover & (yy >= Y0) & (yy < Y1) & (xx >= X0) & (xx < X1)
    fill[m] = src[m]
    cover = cover & np.roll(cover, SH, 0)      # was jetzt noch aus verdecktem Bereich kam, nochmal
d = fill[Y0:Y1, X0:X1]
h, w = d.shape[:2]
y2, x2 = np.mgrid[0:h, 0:w].astype(np.float32) + 0.5
cy = R
alpha = ((y2 >= cy) | (((x2 - w / 2) ** 2 + (y2 - cy) ** 2) <= (w / 2) ** 2)).astype(np.uint8) * 255
rgba = np.dstack([np.clip(d, 0, 255).astype(np.uint8), alpha])
rgba = cv2.resize(rgba, (256, int(round(256 * h / w))), interpolation=cv2.INTER_AREA)
rgba[..., 3] = np.where(rgba[..., 3] > 127, 255, 0).astype(np.uint8)
cv2.imwrite(out, rgba)
print(out, rgba.shape)
