#!/usr/bin/env python3
"""Generates the land around Halden Bay: heights, colour maps, masks, the view-adapted terrain mesh and all scattered instances.
Usage: python3 tools/make_world.py [stage ...]     stages: height colour mesh range scatter (default: all)
Raw arrays go to tools/cache/world/ (not shipped); world/bake_world.gd turns them into .res files. Textures go to assets/world/*.png.
World axes: x east, z SOUTH, metres, tower at the origin. Everything is deterministic.
"""
import os, sys, json, time
import numpy as np
from scipy import ndimage as ndi
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "tools", "cache", "world")
OUT = os.path.join(ROOT, "assets", "world")
os.makedirs(CACHE, exist_ok=True); os.makedirs(OUT, exist_ok=True)
F = np.float32
SEA = -6.1
FAR_HALF, NEAR_HALF = 32000.0, 6000.0
FAR_N, NEAR_N = 2048, 2048          # height rasters
T0 = time.time()
def log(*a): print("[%6.1fs]" % (time.time() - T0), *a, flush=True)

def save_png(im, path):
    """Atomic: other tools may be importing the folder."""
    t = path + ".tmp"; im.save(t, "PNG"); os.replace(t, path)

# ------------------------------------------------------------------ noise
_rng = np.random.default_rng(1234)
_perm = np.tile(_rng.permutation(256), 3).astype(np.int32)
_ang = np.linspace(0, 2 * np.pi, 256, endpoint=False)
_gx, _gy = np.cos(_ang).astype(F), np.sin(_ang).astype(F)

def gnoise(x, y, seed=0):
    x = np.asarray(x, F) + F(seed * 17.31); y = np.asarray(y, F) - F(seed * 9.77)
    xf, yf = np.floor(x), np.floor(y)
    xi, yi = xf.astype(np.int32) & 255, yf.astype(np.int32) & 255
    x, y = x - xf, y - yf
    u, v = x * x * x * (x * (x * 6 - 15) + 10), y * y * y * (y * (y * 6 - 15) + 10)
    def g(ox, oy):
        h = _perm[_perm[xi + ox] + yi + oy + seed % 200] & 255
        return _gx[h] * (x - ox) + _gy[h] * (y - oy)
    a, b, c, d = g(0, 0), g(1, 0), g(0, 1), g(1, 1)
    return ((a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v) * F(1.55)

def fbm(x, y, scale, octaves=4, seed=0, gain=0.5, lac=2.03):
    f, a, s, n = 1.0 / scale, 1.0, 0.0, 0.0
    for o in range(octaves):
        s = s + gnoise(x * F(f), y * F(f), seed + o * 7) * F(a); n += a; a *= gain; f *= lac
    return s / F(n)

def ridged(x, y, scale, octaves=5, seed=0, gain=0.5):
    f, a, s, n, w = 1.0 / scale, 1.0, 0.0, 0.0, 1.0
    for o in range(octaves):
        r = 1.0 - np.abs(gnoise(x * F(f), y * F(f), seed + o * 5)); r = r * r * w
        s = s + r * F(a); n += a; w = np.clip(r * 1.6, 0, 1); a *= gain; f *= 2.07
    return s / F(n)

def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def lerp(a, b, t): return a + (b - a) * t
def hash01(*k):
    h = np.zeros(np.shape(k[0]), np.uint32) + np.uint32(2166136261)
    for v in k:
        h = (h ^ np.asarray(v).astype(np.int64).astype(np.uint32)) * np.uint32(16777619); h ^= h >> np.uint32(13); h = h * np.uint32(2654435761); h ^= h >> np.uint32(16)
    return (h & np.uint32(0xFFFFFF)).astype(F) / F(0x1000000)

def grid(half, n):
    c = (np.arange(n, dtype=F) + 0.5) / n * 2 * half - half
    return np.meshgrid(c, c)      # x varies along columns, z along rows (row 0 = north)

def sample(img, half, x, z, order=1):
    n = img.shape[0]
    return ndi.map_coordinates(img, [(np.asarray(z) + half) / (2 * half) * n - 0.5, (np.asarray(x) + half) / (2 * half) * n - 0.5], order=order, mode="nearest").astype(F)

# ------------------------------------------------------------------ plan (metres)
SOUTH_LAND = [(-9500, -5250), (-8600, -5000), (-7600, -4600), (-6500, -3700), (-5400, -2650), (-4400, -2150), (-3550, -1980), (-3000, -1760), (-2600, -1520), (-2100, -1450), (-400, -1440), (900, -1455), (2250, -1450), (2400, -1395), (2450, -1290),
    (2450, 760), (2500, 1000), (2660, 1350), (2880, 1690), (3080, 1700), (4320, 1700), (4320, 2060), (3420, 2060), (3420, 2260), (4640, 2260), (4640, 2640), (5000, 2700), (5450, 2960), (6100, 3300), (7200, 3520), (8400, 4180), (9600, 4300), (11000, 3720), (12200, 4200), (12800, 5600),
    (12000, 7600), (12800, 10000), (12000, 14000), (13500, 19000), (12500, 25000), (14000, 36000), (-36000, 36000), (-36000, -7100), (-26000, -5650), (-22000, -6450), (-19000, -5450), (-16000, -6250), (-13500, -5300), (-11500, -6000)]
NORTH_LAND = [(-36000, -7250), (-26000, -5850), (-22000, -6680), (-19000, -5720), (-16000, -6560), (-13500, -5680), (-11500, -6500), (-9500, -6150), (-8200, -6400), (-6500, -5950), (-5200, -5080), (-4300, -4560), (-3700, -4360), (-3100, -4520), (-2600, -4900), (-1400, -5850), (0, -6600), (1500, -6480), (2700, -5920), (3700, -6300), (4900, -7100), (6200, -7000), (7400, -6120), (8300, -5900), (8900, -6600),
    (8600, -8200), (9600, -9900), (11500, -11200), (12500, -13500), (15500, -15500), (16500, -19500), (20000, -23000), (21000, -36000), (-36000, -36000)]
# islands: x, z, half length, half width, angle deg, height
ISLANDS = [(4250, -3950, 560, 260, -20, 44), (3350, -2650, 120, 75, 30, 13), (850, -4250, 520, 150, 8, 24), (-1500, -3650, 130, 70, -15, 9), (8300, -2750, 620, 330, 25, 66), (10900, 1150, 480, 260, -10, 48), (5600, -5100, 200, 110, 40, 20), (3650, -2850, 45, 26, 0, 5), (6900, -4100, 260, 140, 70, 30), (-600, -5200, 210, 90, 25, 16), (13500, -4200, 900, 420, 15, 92)]
LIGHTHOUSE = (3350.0, -2650.0)
BRIDGE = [(-3480.0, -1960.0), (-3700.0, -4370.0)]
CITY = (4500.0, 3500.0)
# x, z, radius, density weight
SUBURBS = [(-700, 2500, 1300, 0.9), (1500, 2100, 900, 0.8), (-3900, 2300, 900, 0.75), (2900, 4600, 1500, 0.95), (6800, 4600, 1300, 0.8), (4400, 6000, 1500, 0.75), (-4500, -5300, 480, 0.7), (1900, -7050, 420, 0.6), (-7000, 900, 430, 0.6), (-8900, 4300, 520, 0.6), (-2600, 5600, 480, 0.6), (900, 6700, 560, 0.6), (-5600, 7900, 420, 0.55), (-11800, -3600, 520, 0.55), (10200, 5600, 700, 0.6), (-13500, 2500, 500, 0.5), (3500, 10200, 600, 0.55), (-600, -7300, 300, 0.5), (-1500, 10800, 500, 0.5)]
HIGHWAY = [(-2600, 33000), (-1200, 20000), (-900, 14500), (-1700, 10000), (-1500, 7600), (-2300, 5000), (-2750, 3600), (-2900, 2300), (-3060, 900), (-3180, -500), (-3380, -1500), (-3480, -1960), (-3700, -4370), (-3900, -5200), (-3500, -6300), (-2200, -7400), (-600, -8000), (2200, -8300), (5200, -8700), (7800, -9800)]
ROADS = [ # width, points
    (22, [(-2900, 2300), (-2200, 1500), (-1500, 1120), (-600, 960), (400, 930), (1400, 1050), (2200, 1500), (2700, 2050), (3000, 2600), (3600, 3000), (4400, 3350), (5400, 3700), (6900, 4100), (9000, 4900), (11400, 6200)]),
    (22, [(560, 935), (440, 900), (420, 820), (420, 730), (420, 648)]), (9, [(-1500, 1120), (-1250, 1010), (-900, 965), (-600, 960)]),
    (10, [(-3060, 900), (-4600, 700), (-7000, 900), (-9800, 1500), (-13500, 2500), (-20000, 2900)]), (10, [(-2300, 5000), (-600, 4300), (1200, 4100), (2900, 4600), (4400, 6000), (3500, 10200), (4600, 16000)]),
    (9, [(-2900, 2300), (-3900, 2350), (-6000, 3300), (-8900, 4300), (-12500, 5600), (-18000, 6200)]), (9, [(-1500, 7600), (-3400, 7700), (-5600, 7900), (-9000, 9200)]), (9, [(-1500, 7600), (900, 6700), (4400, 6000)]),
    (9, [(-4600, 700), (-4900, -900), (-5600, -1900)]), (8, [(-3900, -5200), (-6200, -6300), (-9000, -7000), (-13000, -7200)]), (8, [(-2200, -7400), (0, -7000), (1900, -6950), (4600, -7500)]), (14, [(2700, 2050), (3300, 1950), (4250, 1900)]), (12, [(3000, 2600), (3400, 2420), (4550, 2420)]),
]
TURBINES = [(-6200, 11600), (-5500, 11950), (-4800, 12150), (-4100, 12200), (-3300, 12500), (-7000, 11300), (-7700, 10900), (-2500, 12700)]

def seg_dist(x, z, pts, width_out=False):
    """distance to a polyline"""
    d = np.full(np.shape(x), 1e9, F)
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):
        vx, vz = bx - ax, bz - az
        t = np.clip(((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz), 0, 1)
        d = np.minimum(d, np.hypot(x - ax - t * vx, z - az - t * vz))
    return d

def smooth_line(pts, step=40.0):
    """Catmull-Rom through points, resampled evenly."""
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(p) - 2):
        n = max(2, int(np.hypot(*(p[i + 1] - p[i])) / 15))
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t ** 2 + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    q = np.vstack(out + [p[-2][None]]); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(q, axis=0).T))])
    m = max(2, int(s[-1] / step)); u = np.linspace(0, s[-1], m)
    return np.stack([np.interp(u, s, q[:, 0]), np.interp(u, s, q[:, 1])], 1)

HWY = None
def highway():
    global HWY
    if HWY is None:
        # straight across the bridge, smooth elsewhere
        i = HIGHWAY.index((-3480, -1960))
        a = smooth_line(HIGHWAY[:i + 1]); b = np.array(BRIDGE); c = smooth_line(HIGHWAY[i + 1:])
        n = int(np.hypot(*(b[1] - b[0])) / 40); br = b[0] + (b[1] - b[0]) * np.linspace(0, 1, n)[:, None]
        HWY = np.vstack([a, br[1:-1], c])
    return HWY

def rect_dist(x, z, x0, x1, z0, z1):
    dx = np.maximum(np.maximum(x0 - x, x - x1), 0); dz = np.maximum(np.maximum(z0 - z, z - z1), 0)
    return np.hypot(dx, dz)
def airport_dist(x, z): return rect_dist(x, z, -2350, 2350, -1300, 650)

# ------------------------------------------------------------------ shoreline distance (positive inland)
_sd = {}
def _shore_raster(half, n):
    im = Image.new("L", (n, n), 0); d = ImageDraw.Draw(im)
    for poly in (SOUTH_LAND, NORTH_LAND): d.polygon([((x + half) / (2 * half) * n, (z + half) / (2 * half) * n) for x, z in poly], fill=255)
    m = np.asarray(im) > 127; px = 2 * half / n
    return ((ndi.distance_transform_edt(m) - ndi.distance_transform_edt(~m)) * px).astype(F)

def shore(x, z):
    if not _sd:
        _sd["far"] = ndi.gaussian_filter(_shore_raster(34000.0, 4096), 2.0); _sd["near"] = ndi.gaussian_filter(_shore_raster(6600.0, 4096), 0.8); log("shore rasters")
    x = np.asarray(x, F); z = np.asarray(z, F)
    s = sample(_sd["far"], 34000.0, x, z)
    w = sstep(6500, 6000, np.maximum(np.abs(x), np.abs(z)))
    s = lerp(s, sample(_sd["near"], 6600.0, x, z), w)
    # natural coast gets coves and points; the airport seawall and the harbour stay straight
    keep = np.minimum(sstep(60, 900, airport_dist(x, z)), sstep(200, 1100, rect_dist(x, z, 2450, 5100, 900, 2800)))
    keep = np.minimum(keep, sstep(100, 500, seg_dist(x, z, BRIDGE)))
    keep = keep * lerp(1.0, 0.12, sstep(-8200, -10500, x) * sstep(2600, 1300, np.abs(z + 6100)))      # the river keeps its banks
    amp = keep * (90 + 330 * sstep(5500, 14000, np.hypot(x, z)))
    s = s + (fbm(x, z, 1300, 6, 3, 0.55) * 2.0 + 0.10) * amp
    for i, (ix, iz, a, b, ang, h) in enumerate(ISLANDS):
        c, sn = np.cos(np.radians(ang)), np.sin(np.radians(ang)); dx, dz = x - ix, z - iz
        near = (np.abs(dx) < a * 2.2) & (np.abs(dz) < a * 2.2)
        if not near.any(): continue
        u, v = (dx * c + dz * sn) / a, (-dx * sn + dz * c) / b
        r = np.hypot(u, v) + fbm(x, z, max(a * 0.7, 60), 4, 40 + i, 0.55) * 0.55
        s = np.where(near, np.maximum(s, (1.0 - r) * b), s)
    return s.astype(F)

# ------------------------------------------------------------------ heights
def mountain_mask(x, z):
    # One high mountain in the north west where nobody flies low, and lower hills beside it: the downwind and the base leg for 09L pass over those.
    # The least heights in sim/nav.gd belong to this land (tests/fixed_traffic_test.gd, _land, compares them).
    d = seg_dist(x, z, [(-18500, -31500), (-14600, -27300)]); e = seg_dist(x, z, [(-32500, -8500), (-26500, -16500), (-19500, -24000), (-14500, -28000)])
    return np.exp(-(d / 2700.0) ** 1.45), np.exp(-(e / 5200.0) ** 2)

def height_raw(x, z, sd, detail=7):
    """Height above the airport surface before mountain erosion."""
    da = airport_dist(x, z); r = np.hypot(x, z)
    north = sstep(-3000, -5200, z + 0.12 * x) * 1.0
    land = 1.5 + 5.0 * sstep(0, 900, sd)
    # rolling farmland to the south and west, tilted towards the tower so the patchwork reads
    roll = fbm(x, z, 3400, detail, 11, 0.45)
    amp = 6 + 26 * sstep(900, 5000, da) + 46 * sstep(5000, 13000, da)
    far_rise = 62 * sstep(1200, 7500, da) + 90 * sstep(7000, 16000, da)
    ridge_s = np.exp(-((z - 15500 - 1500 * gnoise(x / 6000, z / 6000, 5)) / 3300) ** 2) * 230 * sstep(16000, 2000, np.abs(x + 3000)) 
    ridge_sw = np.exp(-(seg_dist(x, z, [(-22000, 14000), (-15500, 8500), (-15000, 3500)]) / 2600) ** 2) * 190
    south = land + (roll * 0.9 + 0.35) * amp + far_rise + (ridge_s + ridge_sw) * (0.75 + 0.6 * ridged(x, z, 3800, detail - 1, 21))
    # wooded hills beyond the bay
    hs = sstep(0, 3600, sd)
    hills = 6 + hs * (95 + 330 * ridged(x + 900 * gnoise(x / 4000, z / 4000, 8), z, 5200, detail, 31) + 90 * fbm(x, z, 1500, detail - 1, 33)) + 60 * sstep(0, 700, sd) * (fbm(x, z, 900, 4, 35) * 0.5 + 0.4)
    h = lerp(south, hills, north)
    # headlands by the bridge and at the bay mouth stand up a little
    h = h + 26 * np.exp(-(np.hypot(x - 8000, z + 6400) / 700) ** 2) * sstep(0, 160, sd)
    m, mf = mountain_mask(x, z)
    peaks = ridged(x + 1800 * gnoise(x / 7000, z / 7000, 61), z + 1800 * gnoise(x / 7000, z / 7000, 62), 9500, detail + 1, 63, 0.52)
    h = h + mf * 330 * sstep(0, 2500, sd) * (0.6 + fbm(x, z, 5000, 4, 64)) + m * (1350 + 900 * peaks)
    # under the least heights of nav.gd: 2,500 and 3,000 feet, and 7,500 round the mountain
    top = 600 + 130 * sstep(-14900, -17500, x) + np.minimum(1.1 * np.maximum(np.minimum(-11200 - x, -25100 - z), 0), 1420)
    h = np.where(z < -5000, -np.logaddexp(-h / 22.0, -top / 22.0) * 22.0, h)
    # obstacle surfaces: approach and departure paths stay low to the west
    lat = np.abs(z + 600); back = np.maximum(-2350 - x, 0)
    lim = 3.0 + 0.011 * back + np.maximum(lat - 650 - 0.13 * back, 0) * 0.16 + 900 * sstep(7000, 13500, back)
    w = (x < -2350)
    h = np.where(w, -np.logaddexp(-h / 6.0, -lim / 6.0) * 6.0, h)
    return h.astype(F)

def finish_height(x, z, h, sd):
    """Shore profile, islands, quays, the flat airport."""
    # beach / bluff at the coast
    r = np.hypot(x, z)
    bluff = sstep(0.1, 0.6, fbm(x, z, 2600, 2, 71) + 0.55 * sstep(-3500, -6000, z))
    ramp = lerp(sstep(6, 230, sd), sstep(2, 60, sd), bluff)
    beach = SEA + np.clip(sd, 0, 26) * 0.075 + 1.2 * sstep(20, 60, sd)
    y = lerp(np.minimum(beach, h), h, ramp)
    for i, (ix, iz, a, b, ang, ih) in enumerate(ISLANDS):
        near = np.hypot(x - ix, z - iz) < a * 1.9
        if near.any():
            t = np.clip(sd / b, 0, 1); top = SEA + ih * (1 - (1 - t) ** 2.2) * (0.85 + 0.5 * fbm(x, z, 170, 4, 80 + i)) + 0.6
            y = np.where(near & (sd > 0), np.maximum(top, SEA + 0.1), y)
    # harbour platform: flat quays just above the water
    hb = rect_dist(x, z, 2900, 4700, 1690, 2700)
    quay = (hb < 1) & (z < 2700)
    y = np.where(quay & (sd > 0), -2.6, y)
    y = np.where(quay, lerp(y, -2.6, 1.0) * (sd > 0) + (sd <= 0) * y, y)
    y = lerp(y, np.minimum(y, -2.2 + 0.012 * np.hypot(x - 4500, z - 2700)), sstep(700, 100, hb) * (sd > 0))
    # sea bed
    bed = SEA - 0.5 - 0.045 * np.clip(-sd, 0, 200) - 0.010 * np.clip(-sd - 200, 0, 3500)
    y = np.where(sd <= 0, np.where(quay | (hb < 60), SEA - 9.0, bed), y)
    # airport: exact plane, then a grassy verge and a rock seawall on the bay sides
    da = airport_dist(x, z)
    seaside = (z < -1300) | (x > 2350)
    wall = lerp(F(-0.06), F(-9.0), sstep(0, 1, np.clip((48 - sd) / 60, 0, 1)))
    k = sstep(260, 90, da)
    y = np.where(seaside & (da < 420), lerp(y, np.where(sd > 48, -0.06, wall), sstep(420, 200, da)), y)
    y = np.where(~seaside, lerp(y, -0.06, sstep(520, 62, da)), y)
    y = np.where(da <= 62, -0.06, y)
    return y.astype(F)

def erode(h, px, iters=220, rain=0.012):
    """Pipe-model hydraulic erosion plus talus slippage: carves believable gullies and fans."""
    h = h.astype(np.float64).copy(); n, m = h.shape
    w = np.zeros_like(h); s = np.zeros_like(h); fL = np.zeros_like(h); fR = np.zeros_like(h); fT = np.zeros_like(h); fB = np.zeros_like(h)
    dt, g, A = 0.035 * px / 1.0, 9.81, 1.0
    H = h / px; Kc, Ks, Kd, Ke = 0.42, 0.24, 0.16, 0.030; dt = 0.06
    rng = np.random.default_rng(5)
    for it in range(iters):
        w += dt * rain * rng.random(h.shape) * 2
        L = H + w
        def out(f, sh, ax): return np.maximum(0, f * 0.985 + dt * g * (L - np.roll(L, sh, ax)))
        fL, fR, fT, fB = out(fL, 1, 1), out(fR, -1, 1), out(fT, 1, 0), out(fB, -1, 0)
        fL[:, 0] = 0; fR[:, -1] = 0; fT[0] = 0; fB[-1] = 0
        tot = (fL + fR + fT + fB) * dt; k = np.minimum(1, w / np.maximum(tot, 1e-9)); fL *= k; fR *= k; fT *= k; fB *= k
        inL, inR, inT, inB = np.roll(fR, 1, 1), np.roll(fL, -1, 1), np.roll(fB, 1, 0), np.roll(fT, -1, 0)
        w2 = np.maximum(0, w + dt * (inL + inR + inT + inB - fL - fR - fT - fB)); wm = np.maximum((w + w2) / 2, 1e-4)
        vx = np.clip((inL - fL + fR - inR) / 2 / wm, -6, 6); vy = np.clip((inT - fT + fB - inB) / 2 / wm, -6, 6); w = w2
        gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / 2; gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / 2
        slope = np.sqrt(gx * gx + gy * gy); sp = np.hypot(vx, vy)
        C = Kc * np.clip(slope / np.sqrt(1 + slope * slope), 0.04, 1) * sp * np.minimum(1, w * 12)
        d = np.where(C > s, Ks * (C - s), Kd * (C - s)) * dt
        d = np.clip(d, -0.02, 0.02); H -= d; s = np.maximum(0, s + d)
        yy, xx = np.mgrid[0:n, 0:m]
        s = ndi.map_coordinates(s, [yy - vy * dt, xx - vx * dt], order=1, mode="nearest")
        w *= 1 - Ke * dt * 4
        if it % 4 == 0: # talus
            for ax in (0, 1):
                df = np.roll(H, -1, ax) - H; mv = np.sign(df) * np.maximum(np.abs(df) - 0.95, 0) * 0.25
                if ax == 0: mv[-1] = 0
                else: mv[:, -1] = 0
                H += mv; H -= np.roll(mv, 1, ax)
    return (H * px).astype(F)

def stage_height():
    log("height: far"); xf, zf = grid(FAR_HALF, FAR_N); sdf = shore(xf, zf); hf = height_raw(xf, zf, sdf)
    n = FAR_N // 2 + 160                           # north-west quadrant holds the mountains
    q = hf[:n, :n]; m, mf = mountain_mask(xf[:n, :n], zf[:n, :n])
    log("eroding", q.shape, q.max()); e = erode(q, 2 * FAR_HALF / FAR_N); log("eroded", e.max())
    rough = ridged(xf[:n, :n], zf[:n, :n], 420, 3, 91) * 46 * m
    edge = np.minimum(1, np.minimum(sstep(n - 1, n - 140, np.arange(n))[None, :], sstep(n - 1, n - 140, np.arange(n))[:, None]))
    w = np.clip(mf * 1.8, 0, 1) * edge
    hf[:n, :n] = lerp(q, e + rough - 20 * m, w)
    hf = finish_height(xf, zf, hf, sdf)
    log("height: near"); xn, zn = grid(NEAR_HALF, NEAR_N); sdn = shore(xn, zn); hn = finish_height(xn, zn, height_raw(xn, zn, sdn, 8), sdn)
    np.savez(os.path.join(CACHE, "height.npz"), hf=hf, hn=hn, sdf=sdf, sdn=sdn)
    log("far max", hf.max(), "flat ok", np.abs(hn[(np.abs(xn) < 2350) & (zn > -1300) & (zn < 650)] + 0.06).max())
    # hillshade previews
    for nme, h, px in (("far", hf, 2 * FAR_HALF / FAR_N), ("near", hn, 2 * NEAR_HALF / NEAR_N)):
        gz, gx = np.gradient(h, px); nz = 1 / np.sqrt(1 + gx ** 2 + gz ** 2); sh = np.clip((gx * 0.5 + gz * 0.5 + 0.7) * nz, 0, 1)
        im = np.stack([sh * 255] * 3, -1); im[h < SEA] = (60, 90, 130); Image.fromarray(im.astype(np.uint8)).resize((1024, 1024)).save(os.path.join(CACHE, "prev_%s.png" % nme))

_H = {}
def height(x, z):
    if not _H: _H.update({k: v for k, v in np.load(os.path.join(CACHE, "height.npz")).items()})
    w = sstep(5950, 5500, np.maximum(np.abs(x), np.abs(z)))
    h = lerp(sample(_H["hf"], FAR_HALF, x, z), sample(_H["hn"], NEAR_HALF, x, z), w)
    return np.where(airport_dist(x, z) <= 55, F(-0.06), h)
def drop(x, z):
    """Earth curvature, baked into every distant thing so the sea has a true horizon."""
    d = np.maximum(np.hypot(x, z) - 2500.0, 0); return d * d / (2 * 6371000.0)

exec(open(os.path.join(ROOT, "tools", "make_world_parts.py")).read())

if __name__ == "__main__":
    st = sys.argv[1:] or ["height", "colour", "mesh", "range", "scatter"]
    for s in st: log("== " + s); globals()["stage_" + s]()
    log("done")
