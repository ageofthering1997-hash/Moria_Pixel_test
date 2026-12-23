# Baut models/berge/matterhorn.glb aus Leons swisstopo-STL (Matterhorn_DEM_LOD2.stl).
# Quelle: Gelaendemodell Matterhorn: (c) swisstopo
#
# Regeln (Leon, 20.12.2026):
#  - Die STL ist die massgebliche Geometrie. Massstab 1:1 (Meter), keine Ueberhoehung,
#    keine globale Glaettung. Nur verschoben und gedreht.
#  - Jeder Originalpunkt (25-m-Raster) bleibt exakt erhalten. Dazwischen werden Punkte
#    eingefuegt (Spline durch die Originalpunkte), nur diese bekommen ein paar Meter
#    Unebenheit, damit keine geraden Kanten / glatten Dreiecke entstehen.
#  - Die Original-STL wird nur gelesen, nie veraendert.
# Version 2 (20.12.2026): Die Zwergenfestung liegt IM Berg. Die Hallen liegen unter der
#  Flanke, das Tor sitzt in einer Felswand am Fuss des Bergs (z = 71,48), die Bruecke
#  fuehrt hinein. Vor dieser Linie (Schlucht, Schneegebiet, Tal) wird das Gelaende
#  abgeschnitten; die Schnittflaeche ist eine eigene Felswand (Mesh Matterhorn_Wand) mit
#  Loch fuer den Torgang. Ausserhalb des 4x4-km-Ausschnitts laeuft ein Fuss aus
#  (Mesh Matterhorn_Fuss), damit man keine Schnittkante sieht.
import struct, json, sys, numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter

STL = sys.argv[1]
OUT = sys.argv[2]
SUB = 3                         # 25 m -> 8,33 m
AZ_VIEW = 100.0                 # Himmelsrichtung (ab Nord), aus der man auf den Berg schaut (etwa wie vom Gornergrat)
SUMMIT_XZ = (0.0, -1200.0)      # Gipfel im Spiel: gerade ueber dem Tor, 1,27 km dahinter
BASE_Y = -540.0                 # tiefster Punkt des Originals
APRON = 1500.0                  # Breite des Fusses
APRON_CELLS = 40
FLOOR_Y = -350.0
FACE_Z = 71.48                  # Bergwand (= cliff_z im Spiel, OUT_GATE_Z - 8.3)
HOLE = (-2.14, 2.14, -0.5, 8.95)  # Loch fuer den Torgang (Aussenkante des Torbogens): x0, x1, y0, y1
ARCH_KNEE = (2.14, 6.0)         # Torbogen: senkrecht bis y 6,0, dann schraeg ...
ARCH_TOP = 0.7                  # ... bis x +-0,7 auf y 8,95 (Spitze flach)
WALL_BOTTOM = -160.0
HALLS = (-80.0, 80.0, -262.0, 72.0)   # Grundflaeche der Hallen (mit Rand) zum Pruefen

# ---------- STL lesen (nur lesen) ----------
b = open(STL, 'rb').read()
n = struct.unpack('<I', b[80:84])[0]
a = np.frombuffer(b[84:84 + n * 50], dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')]))
v = a['v'].reshape(-1, 3).astype(np.float64)
top = v[v[:, 2] > v[:, 2].min() + 1.0]          # Sockel (Druckplatte) weglassen
x0, y0 = top[:, 0].min(), top[:, 1].min()
ix = np.round((top[:, 0] - x0) / 25.0).astype(int)
iy = np.round((top[:, 1] - y0) / 25.0).astype(int)
NG = ix.max() + 1
G = np.full((NG, NG), np.nan)
G[iy, ix] = top[:, 2]
miss = np.argwhere(np.isnan(G))
for i, j in miss:                                   # (1 Randpunkt ohne Oberflaechenpunkt)
    G[i, j] = np.nanmean(G[max(i - 1, 0):i + 2, max(j - 1, 0):j + 2])
pk = np.unravel_index(np.argmax(G), G.shape)
OFF = BASE_Y - G.min()
print('Raster', G.shape, 'fehlend', len(miss), 'Gipfel', G.max(), 'tiefster', G.min())

# ---------- Koordinaten ----------
# Ost/Nord relativ zum Gipfel; Godot: Ost = +X, Nord = -Z, dann um Y drehen,
# so dass die Richtung AZ_VIEW auf +Z zeigt (echte Drehung, keine Spiegelung).
az = np.deg2rad(AZ_VIEW)
dd = np.array([np.sin(az), -np.cos(az)])
th = np.arctan2(dd[0], dd[1])
c, s = np.cos(-th), np.sin(-th)
def to_game(e, nn):
    X, Z = e, -nn
    return c * X + s * Z + SUMMIT_XZ[0], -s * X + c * Z + SUMMIT_XZ[1]
def to_grid(gx, gz):            # Spiel -> (U = Spalte, V = Zeile)
    X = gx - SUMMIT_XZ[0]; Z = gz - SUMMIT_XZ[1]
    xo = c * X - s * Z; zo = s * X + c * Z
    return pk[1] + xo / 25.0, pk[0] + (-zo) / 25.0

# ---------- Rauschen ----------
def vnoise(x, z, sc, seed):
    rng = np.random.default_rng(seed); g = rng.random((512, 512))
    X = x / sc + 3000.0; Z = z / sc + 3000.0
    i = np.floor(X).astype(int); j = np.floor(Z).astype(int); fx = X - i; fz = Z - j
    fx = fx * fx * (3 - 2 * fx); fz = fz * fz * (3 - 2 * fz)
    A = g[i % 512, j % 512]; B = g[(i + 1) % 512, j % 512]; C = g[i % 512, (j + 1) % 512]; D = g[(i + 1) % 512, (j + 1) % 512]
    return (A * (1 - fx) + B * fx) * (1 - fz) + (C * (1 - fx) + D * fx) * fz
def fbm(x, z, sc, seed, octs=4):
    t = 0.0; amp = 1.0; tot = 0.0
    for o in range(octs):
        t = t + (vnoise(x, z, sc, seed + o) - 0.5) * amp; tot += amp; amp *= 0.5; sc *= 0.5
    return t / tot * 2.0

gy_, gx_ = np.gradient(G, 25.0)
SLOPE = np.hypot(gx_, gy_)
LEVELS = [0, 2, 5, 10, 18]
GS = [gaussian_filter(G, sg, mode='nearest') if sg else G for sg in LEVELS]

def height(U, V):
    """Gelaendehoehe (Spiel-y) an Rasterposition U,V: innen Original + Unebenheit, aussen Fuss."""
    E = (U - pk[1]) * 25.0; Nn = (V - pk[0]) * 25.0
    inside = (U >= -1e-9) & (U <= NG - 1 + 1e-9) & (V >= -1e-9) & (V <= NG - 1 + 1e-9)
    cu = np.clip(U, 0, NG - 1); cv = np.clip(V, 0, NG - 1)
    Hin = map_coordinates(G, [cv, cu], order=3, mode='nearest')
    sl = map_coordinates(SLOPE, [cv, cu], order=1, mode='nearest')
    node = (np.abs(U - np.round(U)) < 1e-6) & (np.abs(V - np.round(V)) < 1e-6)
    amp = 1.6 + 2.6 * np.clip(sl, 0, 1.6) / 1.6          # 1,6 m (flach) .. 4,2 m (Wand)
    Yin = Hin + np.where(node, 0.0, fbm(E, Nn, 22.0, 11, 4) * amp) + OFF
    # Fuss
    du = np.maximum(np.maximum(-U, U - (NG - 1)), 0); dv = np.maximum(np.maximum(-V, V - (NG - 1)), 0)
    dist = np.hypot(du, dv) * 25.0
    reach = APRON * (0.6 + 0.38 * np.clip(fbm(E, Nn, 900.0, 25, 3) * 0.5 + 0.5, 0, 1))
    t = np.clip(dist / reach, 0, 1)
    wu = U + fbm(E, Nn, 500.0, 21, 3) * 14.0 * t
    wv = V + fbm(E, Nn, 500.0, 22, 3) * 14.0 * t
    au = np.clip(wu, 0, NG - 1); av = np.clip(wv, 0, NG - 1)
    lv = t * (len(LEVELS) - 1)
    he = np.zeros_like(U)
    for k in range(len(LEVELS)):
        w = np.clip(1 - np.abs(lv - k), 0, 1)
        he = he + w * map_coordinates(GS[k], [av, au], order=1, mode='nearest')
    he = he + OFF
    fall = 1 - t ** 1.6
    ya = FLOOR_Y + (he - FLOOR_Y) * fall
    ridge = 1 - np.abs(fbm(E, Nn, 420.0, 31, 4))
    ya = ya + (ridge - 0.55) * 220.0 * np.sin(np.pi * t) * (1 - t) + fbm(E, Nn, 40.0, 41, 3) * 5.0 * (1 - t)
    return np.where(inside, Yin, ya), inside

# ---------- Schnittlinie vor dem Berg (Felswand mit Tor) ----------
def cut_z(x):
    """z der Felswand an Stelle x. Am Tor genau FACE_Z, sonst leicht unregelmaessig,
    weiter aussen biegt sie nach hinten weg (keine lange gerade Wand)."""
    x = np.asarray(x, float)
    wob = fbm(x, 0.0 * x + 7.0, 60.0, 61, 3) * 7.0 + fbm(x, 0.0 * x + 3.0, 15.0, 62, 2) * 2.0
    wob = wob * np.clip((np.abs(x) - 9.0) / 25.0, 0, 1)
    back = np.maximum(np.abs(x) - 150.0, 0)
    return FACE_Z + wob - 0.004 * back ** 1.6 - (fbm(x, 0.0 * x + 11.0, 300.0, 63, 2) * 60.0) * np.clip(back / 200.0, 0, 1)

# ---------- Gitter ----------
fine = np.arange(0, (NG - 1) * SUB + 1) / SUB
outer = (np.arange(1, APRON_CELLS + 1) / APRON_CELLS) ** 1.35 * (APRON / 25.0)
u = np.concatenate([-outer[::-1], fine, (NG - 1) + outer])
U, V = np.meshgrid(u, u)
GX, GZ = to_game((U - pk[1]) * 25.0, (V - pk[0]) * 25.0)
Y, inside = height(U, V)
beyond = (GZ - cut_z(GX)) > 0             # liegt vor der Wand (wird abgeschnitten)
# Punkte vor der Wand auf die Wandlinie schieben (nur in z), Hoehe dort neu bestimmen
pz = cut_z(GX)
pu, pv = to_grid(GX, pz)
Yp, insp = height(pu, pv)
PX = GX.copy(); PZ = np.where(beyond, pz, GZ); PY = np.where(beyond, Yp, Y)
INS = np.where(beyond, insp, inside)

# Pruefungen
fu = SUB * np.arange(NG) + APRON_CELLS
orig_keep = ~beyond[np.ix_(fu, fu)]
chk = (Y[np.ix_(fu, fu)] - OFF - G)[orig_keep]
print('Originalpunkte behalten:', int(orig_keep.sum()), 'von', NG * NG, '- max Abweichung (m):', float(np.abs(chk).max()))
fxs, fzs = np.meshgrid(np.linspace(HALLS[0], HALLS[1], 33), np.linspace(HALLS[2], HALLS[3], 80))
hh, _ = height(*to_grid(fxs, fzs))
print('ueber den Hallen: min Gelaende y =', round(float(hh.min()), 1))
print('Gipfel y', round(float(PY.max()), 1))

# ---------- Normalen + Dreiecke ----------
P = np.stack([PX, PY, PZ], -1)
H, W = U.shape
def normals(P):
    dx = np.zeros_like(P); dz = np.zeros_like(P)
    dx[:, 1:-1] = P[:, 2:] - P[:, :-2]; dx[:, 0] = P[:, 1] - P[:, 0]; dx[:, -1] = P[:, -1] - P[:, -2]
    dz[1:-1] = P[2:] - P[:-2]; dz[0] = P[1] - P[0]; dz[-1] = P[-1] - P[-2]
    nrm = np.cross(dz, dx)
    nrm *= np.sign(nrm[..., 1:2] + 1e-9)
    ln = np.linalg.norm(nrm, axis=-1, keepdims=True)
    return nrm / np.maximum(ln, 1e-9)
Nm = normals(P)
allb = beyond[:-1, :-1] & beyond[1:, :-1] & beyond[:-1, 1:] & beyond[1:, 1:]
cell_in = INS[:-1, :-1] & INS[1:, 1:] & INS[:-1, 1:] & INS[1:, :-1]
parts = []
def tris(mask):
    ii, jj = np.nonzero(mask)
    a0 = ii * W + jj; a1 = a0 + 1; a2 = a0 + W; a3 = a2 + 1
    return np.stack([a0, a2, a1, a1, a2, a3], -1).reshape(-1)
def add_part(name, pos, nrm, idx):
    used = np.unique(idx); remap = np.full(len(pos), -1, np.int64); remap[used] = np.arange(len(used))
    parts.append((name, pos[used].astype(np.float32), nrm[used].astype(np.float32), remap[idx].astype(np.uint32)))
    print(name, len(used), 'Punkte', len(idx) // 3, 'Dreiecke')
add_part('Matterhorn', P.reshape(-1, 3), Nm.reshape(-1, 3), tris(cell_in & ~allb))
add_part('Matterhorn_Fuss', P.reshape(-1, 3), Nm.reshape(-1, 3), tris(~cell_in & ~allb))

# ---------- Felswand an der Schnittlinie ----------
xs_far = np.concatenate([np.arange(-4200.0, -40.0, 5.0), np.arange(-40.0, -12.0, 2.0),
                         np.arange(-12.0, 12.001, 0.71), np.arange(14.0, 40.0, 2.0), np.arange(40.0, 4200.0, 5.0)])
xs_far = np.unique(np.concatenate([xs_far, [HOLE[0], HOLE[1], -ARCH_TOP, ARCH_TOP]]))
czs = cut_z(xs_far)
eu, ev = to_grid(xs_far, czs)
ey, eins = height(eu, ev)
ok = ey > WALL_BOTTOM + 3.0
xs = xs_far[ok]; czs = czs[ok]; ey = ey[ok]
ys = np.unique(np.concatenate([np.arange(WALL_BOTTOM, -30.0, 10.0), np.arange(-30.0, 0.0, 3.0), [-0.5, 0.0],
                               np.arange(0.0, 14.0, 1.0), [ARCH_KNEE[1], HOLE[3]], np.arange(14.0, 60.0, 4.0), np.arange(60.0, ey.max() + 10.0, 10.0)]))
NX, NY = len(xs), len(ys)
dcz = np.gradient(czs, xs)
nx_ = -dcz / np.sqrt(1 + dcz ** 2); nz_ = 1 / np.sqrt(1 + dcz ** 2)     # Normale der Linie (nach vorne)
XX = np.repeat(xs[None, :], NY, 0); YY = np.minimum(np.repeat(ys[:, None], NX, 1), ey[None, :])
top_d = ey[None, :] - YY
disp = fbm(XX, YY, 18.0, 71, 4) * 3.5 + fbm(XX, YY, 70.0, 72, 2) * 7.0
disp = disp * np.clip(top_d / 12.0, 0, 1)                                # oben genau an der Gelaendekante
portal = np.clip((np.maximum(np.abs(XX) - 3.2, 0) + np.maximum(YY - 7.5, 0)) / 16.0, 0, 1)
portal = portal * portal * (3 - 2 * portal)
disp = disp * portal                                                     # am Tor flach
# am Tor nur nach vorne ausbeulen (dahinter liegen die Fuellfelsen um den Gang, bis z 70,3)
near = np.clip((45.0 - np.abs(XX)) / 15.0, 0, 1) * np.clip((48.0 - YY) / 12.0, 0, 1)
disp = disp * (1 - 0.4 * near) + 6.5 * near * portal
talus = np.clip((np.abs(XX + 30.0) - 140.0) / 80.0, 0, 1) * np.maximum(ey[None, :] - YY, 0) * 0.28 * np.clip((40.0 - YY) / 60.0, 0, 1)
off = disp + talus
WP = np.stack([XX + nx_[None, :] * off, YY, czs[None, :] + nz_[None, :] * off], -1)
ii, jj = np.meshgrid(np.arange(NY - 1), np.arange(NX - 1), indexing='ij')
cx_ = (xs[jj] + xs[jj + 1]) / 2; cy_ = (ys[ii] + ys[ii + 1]) / 2
hole = (cx_ > HOLE[0]) & (cx_ < HOLE[1]) & (cy_ > HOLE[2]) & (cy_ < HOLE[3])
gap = (xs[jj + 1] - xs[jj]) > 40.0
degen = (YY[ii, jj] >= ey[jj] - 1e-6) & (YY[ii, jj + 1] >= ey[jj + 1] - 1e-6)
m = ~hole & ~gap & ~degen
a0 = ii * NX + jj; a1 = a0 + 1; a2 = a0 + NX; a3 = a2 + 1
widx = np.stack([a0, a1, a2, a1, a3, a2], -1)[m].reshape(-1)
# Ecken ueber den Schraegen des Torbogens mit je einem Dreieck schliessen
def vid(x, y):
    i = int(np.argmin(np.abs(ys - y))); j = int(np.argmin(np.abs(xs - x)))
    assert abs(ys[i] - y) < 1e-6 and abs(xs[j] - x) < 1e-6, (x, y)
    return i * NX + j
corner = [vid(HOLE[0], ARCH_KNEE[1]), vid(HOLE[0], HOLE[3]), vid(-ARCH_TOP, HOLE[3]),
          vid(HOLE[1], ARCH_KNEE[1]), vid(ARCH_TOP, HOLE[3]), vid(HOLE[1], HOLE[3])]
widx = np.concatenate([widx, np.array(corner, dtype=widx.dtype)])
dxw = np.zeros_like(WP); dyw = np.zeros_like(WP)
dxw[:, 1:-1] = WP[:, 2:] - WP[:, :-2]; dxw[:, 0] = WP[:, 1] - WP[:, 0]; dxw[:, -1] = WP[:, -1] - WP[:, -2]
dyw[1:-1] = WP[2:] - WP[:-2]; dyw[0] = WP[1] - WP[0]; dyw[-1] = WP[-1] - WP[-2]
wn = np.cross(dxw, dyw)
wn = wn * np.sign((wn[..., 0] * nx_[None, :] + wn[..., 2] * nz_[None, :]) + 1e-9)[..., None]
wn = wn / np.maximum(np.linalg.norm(wn, axis=-1, keepdims=True), 1e-9)
Wf = WP.reshape(-1, 3)
p0 = Wf[widx[0::3]]; p1 = Wf[widx[1::3]]; p2 = Wf[widx[2::3]]
fn = np.cross(p1 - p0, p2 - p0)
if np.mean(np.sum(fn * wn.reshape(-1, 3)[widx[0::3]], -1) < 0) > 0.5:
    widx = widx.reshape(-1, 3)[:, [0, 2, 1]].reshape(-1)
add_part('Matterhorn_Wand', Wf, wn.reshape(-1, 3), widx)
gy0, _ = height(*to_grid(np.array([0.0]), np.array([FACE_Z - 0.01])))
print('Wand am Tor: Oberkante y', round(float(gy0[0]), 1))

# ---------- GLB schreiben ----------
bin_ = bytearray(); views = []; accs = []; meshes = []; nodes = []
def add(arr, target, comp, typ, mn=None, mx=None):
    while len(bin_) % 4: bin_.append(0)
    off_ = len(bin_); bin_.extend(arr.tobytes())
    views.append({'buffer': 0, 'byteOffset': off_, 'byteLength': arr.nbytes, 'target': target})
    acc = {'bufferView': len(views) - 1, 'componentType': comp, 'count': int(arr.shape[0]), 'type': typ}
    if mn is not None: acc['min'] = mn; acc['max'] = mx
    accs.append(acc); return len(accs) - 1
for k, (name, pos, nrm, idx) in enumerate(parts):
    ap = add(pos, 34962, 5126, 'VEC3', pos.min(0).tolist(), pos.max(0).tolist())
    an = add(nrm, 34962, 5126, 'VEC3')
    ai = add(idx, 34963, 5125, 'SCALAR')
    meshes.append({'name': name, 'primitives': [{'attributes': {'POSITION': ap, 'NORMAL': an}, 'indices': ai, 'material': 0}]})
    nodes.append({'name': name, 'mesh': k})
while len(bin_) % 4: bin_.append(0)
gl = {'asset': {'version': '2.0', 'generator': 'matterhorn_glb.py v2', 'copyright': 'Gelaendemodell Matterhorn: (c) swisstopo'},
      'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
      'materials': [{'name': 'Matterhorn_Fels', 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [0.5, 0.5, 0.55, 1], 'metallicFactor': 0, 'roughnessFactor': 0.9}}],
      'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(bin_)}]}
js = json.dumps(gl, separators=(',', ':')).encode()
while len(js) % 4: js += b' '
with open(OUT, 'wb') as f:
    f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bin_)))
    f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
    f.write(struct.pack('<II', len(bin_), 0x004E4942)); f.write(bin_)
print('GLB', OUT, round(len(bin_) / 1e6, 2), 'MB')
