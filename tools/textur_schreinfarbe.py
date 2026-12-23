# Faerbt Leons Steintexturen in die Farbe vom Schrein-Bild um (dunkles Blaugrau):
# Helligkeit/Struktur bleibt, Farbton und mittlere Helligkeit wie der Stein im Schrein (RGB ~65/79/90).
import sys, cv2, numpy as np
SHRINE = np.array([65.4, 79.0, 89.9])                 # RGB
L_T = SHRINE @ np.array([0.30, 0.59, 0.11])
TINT = SHRINE / L_T
for src, out in zip(sys.argv[1::2], sys.argv[2::2]):
    a = cv2.imread(src)[..., ::-1].astype(np.float32)
    L = a @ np.array([0.30, 0.59, 0.11], np.float32)
    L = (L - L.mean()) * 1.05 + L_T                    # gleiche mittlere Helligkeit, Kontrast fast wie vorher
    rgb = np.clip(L[..., None] * TINT[None, None, :], 0, 255)
    cv2.imwrite(out, rgb[..., ::-1].astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])
    print(out, rgb.reshape(-1, 3).mean(0).round(1))
