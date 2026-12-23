# Erzeugt die Pixel-Schneetextur textures/schnee.png (64x64, kachelbar, wenige helle Toene + Glitzerpunkte)
import numpy as np, sys
from PIL import Image
rng = np.random.default_rng(7)
N = 64
def tile_noise(cell):
    g = rng.random((N // cell, N // cell))
    y, x = np.mgrid[0:N, 0:N] / cell
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    m = N // cell
    a, b = g[y0 % m, x0 % m], g[y0 % m, (x0 + 1) % m]
    c, d = g[(y0 + 1) % m, x0 % m], g[(y0 + 1) % m, (x0 + 1) % m]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy
n = 0.55 * tile_noise(16) + 0.3 * tile_noise(8) + 0.15 * rng.random((N, N))
pal = np.array([(203, 213, 232), (219, 228, 243), (233, 239, 250), (244, 248, 255)], np.uint8)
q = np.digitize(n, np.quantile(n, [0.12, 0.38, 0.8]))
img = pal[q]
sp = rng.random((N, N)) > 0.988
img[sp] = (255, 255, 255)
Image.fromarray(img, 'RGB').save(sys.argv[1] if len(sys.argv) > 1 else 'schnee.png')
