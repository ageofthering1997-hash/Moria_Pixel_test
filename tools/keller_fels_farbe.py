# Faerbt die Moria-Felstextur (osttor_fels.png) in die Steinfarbe von Leons Fensterbild
# (dunkelgrau / blaugrau, Mittel RGB 49/59/65) -> textures/markt/keller_fels.png (21.12.2026)
import sys
import numpy as np
from PIL import Image
src, ref, out = sys.argv[1], sys.argv[2], sys.argv[3]
r = np.array(Image.open(ref).convert("RGB")).astype(float)
stone = r[r.sum(2) < 600]                      # weisse Flaechen (Fensteroeffnungen) weglassen
mean, std = stone.mean(0), stone.std(0)
a = np.array(Image.open(src).convert("RGB")).astype(float)
lum = a @ np.array([0.299, 0.587, 0.114])
z = (lum - lum.mean()) / lum.std()
res = mean[None, None, :] + z[..., None] * std[None, None, :] * 0.7
Image.fromarray(np.clip(res, 0, 255).astype(np.uint8)).save(out)
print("Mittel", mean.round(1), "->", np.clip(res, 0, 255).reshape(-1, 3).mean(0).round(1))
