#!/usr/bin/env python3
"""Erzeugt die Zwergen-Saeule (models/saeule.obj) und ihre Pixel-Steintextur
(textures/saeule_stein_hd_grau.png) fuer das Godot-Projekt.

Aufruf (im Projektordner):  python3 tools/make_saeule.py
Nur numpy und Pillow noetig. Hoehe etc. oben bei den Einstellungen aendern.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

# --- Einstellungen ----------------------------------------------------------
HEIGHT = 26.0        # Gesamthoehe in Metern (muss zu PILLAR_HEIGHT in main.gd passen)
WIDTH_SCALE = 1.5    # macht die Saeule dicker (1.0 = schlank wie die Foto-Vorlage)
SEED = 7
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# ---------------------------------------------------------------------------

TRIS = []  # Liste von (a, b, c) mit je (x, y, z)


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def tri_normal(a, b, c):
    return cross(sub(b, a), sub(c, a))


def add_tri(a, b, c, outward_ref):
    """Fuegt ein Dreieck so ein, dass seine Normale von outward_ref weg zeigt.
    outward_ref ist ein Richtungsvektor, in den die Normale zeigen soll."""
    n = tri_normal(a, b, c)
    if math.sqrt(dot(n, n)) < 1e-9:
        return
    if dot(n, outward_ref) < 0:
        b, c = c, b
    TRIS.append((a, b, c))


def chamfered_square(half, ch):
    h = half
    return [(-h + ch, -h), (h - ch, -h), (h, -h + ch), (h, h - ch),
            (h - ch, h), (-h + ch, h), (-h, h - ch), (-h, -h + ch)]


def loft(y0, poly0, y1, poly1):
    """Koerper zwischen zwei Querschnitten (gleiche Punktzahl): Prisma oder Kegelstumpf."""
    n = len(poly0)
    pcx = sum(p[0] for p in poly0) / n
    pcz = sum(p[1] for p in poly0) / n
    for j in range(n):
        k = (j + 1) % n
        a = (poly0[j][0], y0, poly0[j][1])
        b = (poly0[k][0], y0, poly0[k][1])
        c = (poly1[k][0], y1, poly1[k][1])
        d = (poly1[j][0], y1, poly1[j][1])
        cx = (a[0] + b[0] + c[0] + d[0]) / 4.0
        cz = (a[2] + b[2] + c[2] + d[2]) / 4.0
        ref = (cx - pcx, 0.0, cz - pcz)
        add_tri(a, b, c, ref)
        add_tri(a, c, d, ref)
    # Deckel unten (-Y) und oben (+Y)
    for k in range(1, n - 1):
        add_tri((poly0[0][0], y0, poly0[0][1]), (poly0[k][0], y0, poly0[k][1]),
                (poly0[k + 1][0], y0, poly0[k + 1][1]), (0, -1, 0))
        add_tri((poly1[0][0], y1, poly1[0][1]), (poly1[k][0], y1, poly1[k][1]),
                (poly1[k + 1][0], y1, poly1[k + 1][1]), (0, 1, 0))


# Die vier breiten Seiten der Saeule: Normale n, Tangente u
FACES = [((1, 0, 0), (0, 0, 1)), ((0, 0, 1), (-1, 0, 0)),
         ((-1, 0, 0), (0, 0, -1)), ((0, 0, -1), (1, 0, 0))]


def face_prism(poly2d, face, surf, cy, depth, overlap=0.04):
    """Flaches Relief auf einer breiten Seite. poly2d = konvexe Form in (u, v),
    surf = Abstand der Wandflaeche von der Achse, cy = Hoehe der Formmitte."""
    n, u = FACES[face]

    def pos(p, w):
        return (n[0] * w + u[0] * p[0], cy + p[1], n[2] * w + u[2] * p[0])

    w0, w1 = surf - overlap, surf + depth
    m = len(poly2d)
    cen = (sum(p[0] for p in poly2d) / m, sum(p[1] for p in poly2d) / m)
    cen3 = pos(cen, (w0 + w1) / 2)
    for j in range(m):
        k = (j + 1) % m
        a, b = pos(poly2d[j], w0), pos(poly2d[k], w0)
        c, d = pos(poly2d[k], w1), pos(poly2d[j], w1)
        qc = tuple((a[i] + b[i] + c[i] + d[i]) / 4.0 for i in range(3))
        ref = sub(qc, cen3)
        add_tri(a, b, c, ref)
        add_tri(a, c, d, ref)
    for k in range(1, m - 1):
        add_tri(pos(poly2d[0], w1), pos(poly2d[k], w1), pos(poly2d[k + 1], w1), n)


def hexagon(wu, hv, tip):
    return [(0, hv / 2), (wu / 2, hv / 2 - tip), (wu / 2, -hv / 2 + tip),
            (0, -hv / 2), (-wu / 2, -hv / 2 + tip), (-wu / 2, hv / 2 - tip)]


def strip(cx, cy, length, thick, angle):
    ca, sa = math.cos(angle), math.sin(angle)
    pts = [(-length / 2, -thick / 2), (length / 2, -thick / 2),
           (length / 2, thick / 2), (-length / 2, thick / 2)]
    return [(cx + p[0] * ca - p[1] * sa, cy + p[0] * sa + p[1] * ca) for p in pts]


def chevron(face, surf, cy, run, rise, thick, depth):
    """Pfeilspitze nach oben (^): zwei Streifen, die sich oben treffen."""
    length = math.hypot(run, rise) + thick * 0.6
    ang = math.atan2(rise, run)
    # linker Arm geht von der Spitze (0, +rise/2) nach links unten, rechter nach rechts unten
    face_prism(strip(-run / 2, cy, length, thick, ang), face, surf, 0.0, depth)
    face_prism(strip(run / 2, cy, length, thick, -ang), face, surf, 0.0, depth)


def build():
    H = HEIGHT
    # Hoehen-Aufteilung
    a_h, b_h, c_h = 0.5, 1.7, 0.8          # Sockel: Stufe, gerade Stufe, Verjuengung
    col_h, fl_h, pl_h = 0.35, 1.6, 0.6     # Kragen, Kapitell, Deckplatte
    y = 0.0
    # Sockel A
    loft(y, chamfered_square(1.9, 0.8), y + a_h, chamfered_square(1.9, 0.8))
    y += a_h
    # Sockel B (gerade, traegt die Pfeile)
    yb0 = y
    loft(y, chamfered_square(1.6, 0.7), y + b_h, chamfered_square(1.6, 0.7))
    y += b_h
    # Verjuengung zum Schaft
    loft(y, chamfered_square(1.6, 0.7), y + c_h, chamfered_square(1.1, 0.5))
    y += c_h
    ys0 = y
    ys1 = H - (col_h + fl_h + pl_h)
    # Schaft
    loft(ys0, chamfered_square(1.1, 0.5), ys1, chamfered_square(1.1, 0.5))
    y = ys1
    # Kragenring
    loft(y, chamfered_square(1.3, 0.55), y + col_h, chamfered_square(1.3, 0.55))
    y += col_h
    # Kapitell (weitet sich nach oben)
    loft(y, chamfered_square(1.3, 0.55), y + fl_h, chamfered_square(2.0, 0.8))
    y += fl_h
    # Deckplatte
    loft(y, chamfered_square(2.1, 0.5), y + pl_h, chamfered_square(2.1, 0.5))
    ytop = y + pl_h

    # --- Reliefs auf den vier breiten Seiten ---
    for f in range(4):
        # Pfeile (Chevrons) am Sockel
        for cy in (yb0 + 0.55, yb0 + 1.15):
            chevron(f, 1.6, cy, 0.55, 0.45, 0.14, 0.07)
        # Laenglicher Sechseck-Rahmen am Schaft (zwei Stufen)
        mid = (ys0 + ys1) / 2.0
        L = (ys1 - ys0) - 4.5
        face_prism(hexagon(0.82, L, 0.5), f, 1.1, mid, 0.05)
        face_prism(hexagon(0.52, L - 1.2, 0.35), f, 1.1 + 0.05, mid, 0.05)
        # Pfeil knapp unter dem Kragen
        chevron(f, 1.1, ys1 - 1.35, 0.42, 0.34, 0.12, 0.07)
        # Zahnreihe an der Deckplatte
        for i in range(-2, 3):
            face_prism([(i * 0.6 - 0.16, -0.18), (i * 0.6 + 0.16, -0.18),
                        (i * 0.6 + 0.16, 0.18), (i * 0.6 - 0.16, 0.18)],
                       f, 2.1, ytop - pl_h / 2.0, 0.09)
    return ytop


def write_obj(path, xz_scale=1.0, uv_fn=None):
    lines = ["# Zwergen-Saeule, erzeugt von tools/make_saeule.py", "o saeule"]
    vi = 0
    vs, ns, fs, ts = [], [], [], []
    for a, b, c in TRIS:
        sa = (a[0] * xz_scale, a[1], a[2] * xz_scale)
        sb = (b[0] * xz_scale, b[1], b[2] * xz_scale)
        sc = (c[0] * xz_scale, c[1], c[2] * xz_scale)
        n = tri_normal(sa, sb, sc)
        ln = math.sqrt(dot(n, n))
        n = (n[0] / ln, n[1] / ln, n[2] / ln)
        ni = len(ns) + 1
        ns.append("vn %.5f %.5f %.5f" % n)
        base = len(vs) + 1
        for p in (a, b, c):
            vs.append("v %.5f %.5f %.5f" % (p[0] * xz_scale, p[1], p[2] * xz_scale))
        if uv_fn:
            for p in (a, b, c):
                ts.append("vt %.5f %.5f" % uv_fn(p))
            fs.append("f %d/%d/%d %d/%d/%d %d/%d/%d" % (base, base, ni, base + 1, base + 1, ni,
                                                       base + 2, base + 2, ni))
        else:
            fs.append("f %d//%d %d//%d %d//%d" % (base, ni, base + 1, ni, base + 2, ni))
    with open(path, "w") as f:
        f.write("\n".join(lines + vs + ts + ns + fs) + "\n")


def seamless_noise(size, beta, rng):
    """Nahtloses Rauschen ueber FFT (periodisch, also kachelbar)."""
    white = rng.standard_normal((size, size))
    fx = np.fft.fftfreq(size)[:, None]
    fy = np.fft.fftfreq(size)[None, :]
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    spec = np.fft.fft2(white) / (f ** beta)
    spec[0, 0] = 0
    out = np.real(np.fft.ifft2(spec))
    out = (out - out.min()) / (out.max() - out.min())
    return out


def make_texture(path, art=128, scale=4):
    """Dunkelgraue HD Pixel-Steintextur, nahtlos, 128x128 Kunstpixel, 8x vergroessert."""
    rng = np.random.default_rng(SEED)
    base = 0.6 * seamless_noise(art, 1.6, rng) + 0.4 * seamless_noise(art, 0.9, rng)
    fine = seamless_noise(art, 0.2, rng)
    v = 0.78 * base + 0.22 * fine
    palette = np.array([(64, 68, 71), (66, 70, 73), (85, 88, 93), (90, 93, 98), (120, 123, 128)])
    idx = np.clip((v * len(palette)).astype(int), 0, len(palette) - 1)
    # Bayer-Raster fuer weiche, aber pixelige Uebergaenge
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.5
    bt = np.tile(bayer, (art // 4, art // 4))
    idx = np.clip(((v + bt * 0.12) * len(palette)).astype(int), 0, len(palette) - 1)
    img = palette[idx].astype(np.uint8)
    # Risse: zufaellige Wege, die an den Raendern umbrechen
    for _ in range(14):
        x, yv = rng.integers(0, art, 2)
        dx, dy = rng.choice([-1, 0, 1]), rng.choice([-1, 0, 1])
        if dx == 0 and dy == 0:
            dx = 1
        for _ in range(rng.integers(18, 55)):
            img[yv % art, x % art] = (28, 29, 31)
            if rng.random() < 0.35:
                dx = int(np.clip(dx + rng.choice([-1, 0, 1]), -1, 1))
            if rng.random() < 0.35:
                dy = int(np.clip(dy + rng.choice([-1, 0, 1]), -1, 1))
            if dx == 0 and dy == 0:
                dx = 1
            x += dx
            yv += dy
    # helle Kanten-Splitter und vereinzelte Staubpunkte
    for _ in range(60):
        px, py = rng.integers(0, art, 2)
        img[py, px] = (139, 144, 148)
    for _ in range(45):
        px, py = rng.integers(0, art, 2)
        img[py, px] = (62, 66, 69)
    big = np.kron(img, np.ones((scale, scale, 1), dtype=np.uint8))
    Image.fromarray(big, "RGB").save(path)


# --- Wand-Modul -------------------------------------------------------------
WALL_W = 10.0   # Breite eines Segments (muss zu WALL_W in main.gd passen)
WALL_H = 30.0   # Hoehe
WALL_T = 2.0    # Dicke; Vorderseite (Halle) liegt bei z = 0, Wand reicht nach -z


def box(x0, x1, y0, y1, z0, z1):
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    P = lambda x, y, z: (x, y, z)
    faces = [
        ((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), (0, 0, 1)),
        ((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (0, 0, -1)),
        ((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (-1, 0, 0)),
        ((x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0), (1, 0, 0)),
        ((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1), (0, 1, 0)),
        ((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (0, -1, 0)),
    ]
    for a, b, c, d, nrm in faces:
        add_tri(a, b, c, nrm)
        add_tri(a, c, d, nrm)


def prism_xy(poly, z0, z1):
    """Prisma aus einem 2D-Polygon (x,y), von z0 nach z1 (z1 > z0 = zur Halle hin)."""
    n = len(poly)
    pcx = sum(p[0] for p in poly) / n
    pcy = sum(p[1] for p in poly) / n
    for j in range(n):
        k = (j + 1) % n
        a, b = (poly[j][0], poly[j][1], z0), (poly[k][0], poly[k][1], z0)
        c, d = (poly[k][0], poly[k][1], z1), (poly[j][0], poly[j][1], z1)
        ref = ((a[0] + b[0]) / 2 - pcx, (a[1] + b[1]) / 2 - pcy, 0.0)
        add_tri(a, b, c, ref)
        add_tri(a, c, d, ref)
    for k in range(1, n - 1):
        add_tri((poly[0][0], poly[0][1], z1), (poly[k][0], poly[k][1], z1),
                (poly[k + 1][0], poly[k + 1][1], z1), (0, 0, 1))


def hexa(cx, cy, w, h, tip):
    """Langgezogenes Sechseck (Spitzen oben/unten)."""
    return [(cx - w / 2, cy - h / 2 + tip), (cx, cy - h / 2), (cx + w / 2, cy - h / 2 + tip),
            (cx + w / 2, cy + h / 2 - tip), (cx, cy + h / 2), (cx - w / 2, cy + h / 2 - tip)]


def diamond(cx, cy, w, h):
    return [(cx - w / 2, cy), (cx, cy - h / 2), (cx + w / 2, cy), (cx, cy + h / 2)]


def build_wall():
    """Felswand als Hoehenfeld: raue Oberflaeche, Muster sind ins Gestein eingemeisselt."""
    from PIL import ImageDraw
    W, H, T = WALL_W, WALL_H, WALL_T
    nx, ny = 70, 210
    dx, dy = W / nx, H / ny
    rng = np.random.default_rng(SEED + 5)

    # Rauer Fels: in x periodisch (Segmente schliessen nahtlos aneinander)
    n1 = np.tile(seamless_noise(nx, 1.7, rng), (ny // nx, 1))
    n2 = np.tile(seamless_noise(nx, 1.0, rng), (ny // nx, 1))
    rock = (0.65 * n1 + 0.35 * n2)             # Form [ny, nx], 0..1
    rock = rock - rock.mean()
    rock = rock / (np.abs(rock).max() + 1e-9)  # -1..1

    # Masken der Meissel-Muster (Pixel = Gitterpunkt)
    def mask_of(shapes_fn):
        im = Image.new("L", (nx + 1, ny + 1), 0)
        d = ImageDraw.Draw(im)
        shapes_fn(d, lambda pts: [((x + W / 2) / dx, (H - y) / dy) for x, y in pts])
        m = np.array(im, dtype=float) / 255.0
        return m[::-1, :]                       # Zeile j = Hoehe y = j*dy

    def groove(d, T_):
        d.polygon(T_(hexa(0, 12.6, 6.8, 18.4, 2.2)), fill=255)
        d.polygon(T_(hexa(0, 12.6, 5.2, 15.8, 1.7)), fill=0)

    def inner(d, T_):
        d.polygon(T_(diamond(0, 12.6, 2.6, 4.4)), fill=255)
        d.polygon(T_(diamond(0, 12.6, 1.5, 2.6)), fill=0)
        for k in (-1, 1):
            d.polygon(T_(diamond(0, 12.6 + k * 5.0, 1.2, 2.0)), fill=255)

    def friezes(d, T_):
        for i in range(-2, 3):
            d.polygon(T_(diamond(i * 1.7, 25.0, 1.4, 2.2)), fill=255)
        # durchlaufende Meisselbaender (volle Breite, nahtlos)
        for y0 in (22.6, 27.4):
            d.rectangle([0, (H - y0 - 0.15) / dy, nx, (H - y0 + 0.15) / dy], fill=255)
        for i in range(-2, 3):
            d.polygon(T_(
                [(i * 1.9 - 0.8, 2.6), (i * 1.9 + 0.8, 2.6), (i * 1.9, 3.8)]), fill=255)

    m_groove = mask_of(groove)
    m_inner = mask_of(inner)
    m_fr = mask_of(friezes)
    mask = np.clip(np.maximum.reduce([m_groove, m_inner, m_fr]), 0, 1)
    mask[:, 0] = 0
    mask[:, -1] = 0
    depth = 0.30 * m_groove + 0.30 * m_inner + 0.30 * m_fr
    depth = np.minimum(depth, 0.42)
    # leichte Abschraegung der Meisselkanten (1x weichzeichnen)
    def blur(a):
        o = a.copy()
        o[1:-1, 1:-1] = (a[1:-1, 1:-1] * 4 + a[:-2, 1:-1] + a[2:, 1:-1]
                         + a[1:-1, :-2] + a[1:-1, 2:]) / 8.0
        return o
    depth = blur(depth)
    mask = blur(mask)

    # Hoehenfeld (z nach vorn, max +0.30)
    ys = np.arange(ny + 1)
    bulge = 0.18 * np.clip(1.0 - (ys * dy) / 3.0, 0, 1)[:, None]  # unten dicker, wie Felsfuss
    rr = np.zeros((ny + 1, nx + 1))
    rr[:ny, :nx] = rock
    rr[:, nx] = rr[:, 0]
    rr[ny, :] = rr[ny - 1, :]
    hgt = -depth                                  # glatte Wand (z = 0), Gravuren vertieft
    hgt[:, 0] = hgt[:, nx]
    X = -W / 2 + np.arange(nx + 1) * dx
    Y = ys * dy

    def P(j, i):
        return (X[i], Y[j], hgt[j, i])

    for j in range(ny):
        for i in range(nx):
            a, b, c, d = P(j, i), P(j, i + 1), P(j + 1, i + 1), P(j + 1, i)
            add_tri(a, b, c, (0, 0, 1))
            add_tri(a, c, d, (0, 0, 1))
    back = -T
    # Seiten, oben, unten und Rueckwand
    for i in range(nx):
        a, b = P(0, i), P(0, i + 1)
        add_tri(a, b, (b[0], b[1], back), (0, -1, 0))
        add_tri(a, (b[0], b[1], back), (a[0], a[1], back), (0, -1, 0))
        a, b = P(ny, i), P(ny, i + 1)
        add_tri(a, b, (b[0], b[1], back), (0, 1, 0))
        add_tri(a, (b[0], b[1], back), (a[0], a[1], back), (0, 1, 0))
    for j in range(ny):
        for ii, nrm in ((0, (-1, 0, 0)), (nx, (1, 0, 0))):
            a, b = P(j, ii), P(j + 1, ii)
            add_tri(a, b, (b[0], b[1], back), nrm)
            add_tri(a, (b[0], b[1], back), (a[0], a[1], back), nrm)
    box(-W / 2, W / 2, 0, H, back - 0.001, back)
    return H


def make_wall_texture(path, art=256, scale=4):
    """Grauer Fels: Schichten (Strata), Risse, Splitter. Nahtlos, 256 Kunstpixel x4."""
    rng = np.random.default_rng(SEED + 11)
    base = 0.55 * seamless_noise(art, 1.8, rng) + 0.45 * seamless_noise(art, 1.0, rng)
    fine = seamless_noise(art, 0.2, rng)
    yy = np.arange(art)[:, None] / art
    strata = 0.5 + 0.5 * np.sin(2 * np.pi * (6 * yy + 1.3 * seamless_noise(art, 2.0, rng)))
    v = 0.62 * base + 0.18 * fine + 0.20 * strata
    v = (v - v.min()) / (v.max() - v.min())
    palette = np.array([(50, 52, 57), (62, 64, 70), (76, 78, 84), (90, 92, 99), (104, 106, 113)])
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.5
    bt = np.tile(bayer, (art // 4, art // 4))
    idx = np.clip(((v + bt * 0.12) * len(palette)).astype(int), 0, len(palette) - 1)
    img = palette[idx].astype(np.uint8)
    for _ in range(30):
        x, yv = rng.integers(0, art, 2)
        dx, dy = rng.choice([-1, 0, 1]), rng.choice([-1, 0, 1])
        if dx == 0 and dy == 0:
            dy = 1
        for _ in range(rng.integers(15, 60)):
            img[yv % art, x % art] = (36, 37, 41)
            if rng.random() < 0.3:
                dx = int(np.clip(dx + rng.choice([-1, 0, 1]), -1, 1))
            if rng.random() < 0.3:
                dy = int(np.clip(dy + rng.choice([-1, 0, 1]), -1, 1))
            if dx == 0 and dy == 0:
                dy = 1
            x += dx
            yv += dy
    for _ in range(160):
        px, py = rng.integers(0, art, 2)
        img[py, px] = (118, 120, 128)
    big = np.kron(img, np.ones((scale, scale, 1), dtype=np.uint8))
    Image.fromarray(big, "RGB").save(path)


def build_rock_wall(tex_path):
    """Felswand aus senkrechten, kantigen Saeulen (wie Basaltfels). Hoehenfeld + passende Textur.
    Segment 10 x 30 m, links/rechts nahtlos. Textur 1:1 auf das Segment gelegt (UV im OBJ)."""
    W, H, T = WALL_W, WALL_H, WALL_T
    RX, RY = 256, 768                       # Feinraster (Textur und Hoehe)
    rng = np.random.default_rng(SEED + 21)

    def pnoise(beta, xstretch=1.0):
        """Periodisches Rauschen (RY x RX), 1/f^beta; xstretch<1 streckt Formen waagerecht."""
        white = rng.standard_normal((RY, RX))
        fy = np.fft.fftfreq(RY)[:, None] * (RY / RX)
        fx = np.fft.fftfreq(RX)[None, :] * xstretch
        f = np.sqrt(fx * fx + fy * fy)
        f[0, 0] = 1.0
        sp = np.fft.fft2(white) / (f ** beta)
        sp[0, 0] = 0
        o = np.real(np.fft.ifft2(sp))
        return (o - o.mean()) / (o.std() + 1e-9)

    sig = lambda x: 1.0 / (1.0 + np.exp(-x))
    # Grosse Felsplatten: wenige, grosse Voronoi-Zellen, jede eine leicht geneigte Ebene
    pts = []
    ncol = 3
    for c in range(ncol):
        y = -rng.uniform(0, 3.0)
        while y < H + 3:
            ln = rng.uniform(3.0, 6.5)
            cx = (c + 0.5) * W / ncol + rng.uniform(-0.8, 0.8)
            pts.append((cx, y + ln / 2.0))
            y += ln
    pts = np.array(pts)
    allp = np.vstack([pts + (dx, 0.0) for dx in (-W, 0.0, W)])
    np_ = len(pts)
    off = np.tile(rng.uniform(-0.18, 0.18, np_), 3)
    tl = np.tile(rng.uniform(-0.12, 0.12, (np_, 2)), (3, 1))
    xs = (np.arange(RX) + 0.5) / RX * W
    ys = (np.arange(RY) + 0.5) / RY * H
    h = np.zeros((RY, RX))
    warp_x = 0.55 * pnoise(2.0)      # Kanten unregelmaessig / zackig
    warp_y = 0.55 * pnoise(2.0)
    for r0 in range(0, RY, 48):
        yy_ = ys[r0:r0 + 48][:, None, None]
        dxx = (xs[None, :] + warp_x[r0:r0 + 48])[..., None] - allp[None, None, :, 0]
        dyy = ((H - ys[r0:r0 + 48])[:, None] + warp_y[r0:r0 + 48])[..., None] - allp[None, None, :, 1]
        d2 = dxx ** 2 + (dyy / 1.5) ** 2
        order = np.argsort(d2, axis=2)[:, :, :2]
        i1, i2 = order[..., 0], order[..., 1]
        f1 = np.sqrt(np.take_along_axis(d2, i1[..., None], 2))[..., 0]
        f2 = np.sqrt(np.take_along_axis(d2, i2[..., None], 2))[..., 0]
        de = f2 - f1
        ddx = xs[None, :] - allp[i1, 0]
        ddy = (H - ys[r0:r0 + 48][:, None]) - allp[i1, 1]
        hh = off[i1] + tl[i1, 0] * ddx + tl[i1, 1] * ddy
        hh -= 0.07 * np.clip(1.0 - de / 0.35, 0, 1) ** 2      # scharfer Knick zwischen Platten
        h[r0:r0 + 48] = hh
    big = h.copy()
    # Gesteinsmaserung: scharfe Grate mittlerer Groesse + feines Korn
    r1 = 1.0 - np.abs(pnoise(1.9, 0.8) * 0.6)
    r2 = 1.0 - np.abs(pnoise(1.5, 0.8) * 0.6)
    h += 0.06 * r1 + 0.03 * r2
    h += 0.010 * pnoise(1.6)

    # wenige lange Risse
    crack = np.zeros((RY, RX))
    for _ in range(5):
        x = float(rng.integers(0, RX))
        y = float(rng.integers(0, RY))
        ang = math.pi / 2 + rng.uniform(-0.25, 0.25)
        for _ in range(int(rng.integers(200, 520))):
            ang += rng.normal(0, 0.07)
            x += math.cos(ang) * 1.0
            y += math.sin(ang) * 1.0
            xi, yi = int(x) % RX, int(y)
            if not (0 <= yi < RY):
                break
            crack[yi, xi] = 1.0
            if rng.random() < 0.25:
                crack[yi, (xi + 1) % RX] = 1.0
    # Risse verbreitern/weichzeichnen
    ck = crack.copy()
    for sh_ in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        ck = np.maximum(ck, 0.5 * np.roll(np.roll(crack, sh_[0], 0), sh_[1], 1))
    h -= 0.16 * ck
    h = h - h.max() + 0.30                  # hoechster Punkt = +0.30 m vor der Wandebene

    # --- Textur: Licht aus links oben, dunkle Risse ---
    px = W / RX
    hy, hx = np.gradient(h, px)
    nrm = np.sqrt(hx ** 2 + hy ** 2 + 1.0)
    L = np.array([-0.55, 0.55, 0.65]); L /= np.linalg.norm(L)
    sh = (hx * L[0] * -1 + hy * L[1] + L[2]) / nrm
    sh0 = L[2]
    grain = pnoise(0.8)
    v = (0.52 + np.clip(2.6 * (sh - sh0), -0.26, 0.26)
         - 0.28 * ck + 0.03 * grain + 0.10 * (r1 - r1.mean()))
    v = np.clip(v, 0, 1)
    palette = np.array([(34, 36, 41), (46, 48, 54), (58, 60, 67), (70, 72, 79),
                        (84, 86, 94), (98, 100, 108), (114, 116, 125)])
    idx = np.clip((v * len(palette)).astype(int), 0, len(palette) - 1)
    img = palette[idx].astype(np.uint8)
    big_img = np.kron(img, np.ones((4, 4, 1), dtype=np.uint8))
    Image.fromarray(big_img, "RGB").save(tex_path)

    # --- Mesh ---
    nx, ny = 96, 288
    dx_, dy_ = W / nx, H / ny
    cols = (np.arange(nx + 1) * RX // nx) % RX
    rows = np.clip(((1.0 - np.arange(ny + 1) / ny) * (RY - 1)).round().astype(int), 0, RY - 1)
    hg = h[rows][:, cols]
    hg[:, nx] = hg[:, 0]
    X = -W / 2 + np.arange(nx + 1) * dx_
    Y = np.arange(ny + 1) * dy_

    def P(j, i):
        return (X[i], Y[j], hg[j, i])

    for j in range(ny):
        for i in range(nx):
            a, b, c, d = P(j, i), P(j, i + 1), P(j + 1, i + 1), P(j + 1, i)
            add_tri(a, b, c, (0, 0, 1))
            add_tri(a, c, d, (0, 0, 1))
    back = -T
    for i in range(nx):
        for jj, nrm_ in ((0, (0, -1, 0)), (ny, (0, 1, 0))):
            a, b = P(jj, i), P(jj, i + 1)
            add_tri(a, b, (b[0], b[1], back), nrm_)
            add_tri(a, (b[0], b[1], back), (a[0], a[1], back), nrm_)
    for j in range(ny):
        for ii, nrm_ in ((0, (-1, 0, 0)), (nx, (1, 0, 0))):
            a, b = P(j, ii), P(j + 1, ii)
            add_tri(a, b, (b[0], b[1], back), nrm_)
            add_tri(a, (b[0], b[1], back), (a[0], a[1], back), nrm_)
    # Rueckwand (unsichtbar, schliesst den Koerper)
    add_tri((-W / 2, 0, back), (W / 2, 0, back), (W / 2, H, back), (0, 0, -1))
    add_tri((-W / 2, 0, back), (W / 2, H, back), (-W / 2, H, back), (0, 0, -1))
    return H


if __name__ == "__main__":
    os.makedirs(os.path.join(OUT_DIR, "models"), exist_ok=True)
    os.makedirs(os.path.join(OUT_DIR, "textures"), exist_ok=True)
    top = build()
    write_obj(os.path.join(OUT_DIR, "models", "saeule.obj"), WIDTH_SCALE)
    make_texture(os.path.join(OUT_DIR, "textures", "saeule_stein_hd_grau.png"), art=128, scale=8)
    print("Saeule fertig: %d Dreiecke, Hoehe %.2f m" % (len(TRIS), top))
    if "--wand" not in sys.argv:
        raise SystemExit(0)   # alte prozedurale Wand nur mit: python3 tools/make_saeule.py --wand
    TRIS.clear()
    build_rock_wall(os.path.join(OUT_DIR, "textures", "wand_stein.png"))
    write_obj(os.path.join(OUT_DIR, "models", "wand.obj"), 1.0,
              uv_fn=lambda p: ((p[0] + WALL_W / 2) / WALL_W, p[1] / WALL_H))
    print("Wand fertig: %d Dreiecke, %.0f x %.0f m" % (len(TRIS), WALL_W, WALL_H))
