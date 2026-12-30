"""Surfaces of everything inside the tower that can be touched, at true scale: rgb = colour, a = roughness, plus a normal map from a height in metres.
Run: python3 tools/make_tower_surf.py [name ...]   -> assets/tower/<name>_a.png, <name>_n.png, use.png
Every map tiles. SIZE says how many metres one copy covers (along u, along v); tower/tower_materials.gd reads the same numbers from its own table.
Colours are kept near white and tinted in the game, except wood, which brings its own."""
import math, os, re, sys, time
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "tower")
SIZE = {"desk": (.5, .5), "powder": (.1, .1), "hairline": (.25, .25), "abs": (.08, .08), "gum": (.1, .1), "tuft": (.5, .5), "weave": (.064, .064), "felt": (.15, .15), "timber": (2.0, .5), "timber_end": (.2, .2),
        "roller": (1.0, 1.0), "tiles": (1.2, 1.2), "epoxy": (1.0, 1.0), "hide": (.1, .1), "paper": (.2, .2)}


# ------------------------------------------------------------------ noise that tiles
def freq(n):
    f = np.fft.fftfreq(n) * n
    return f[:, None], np.fft.rfftfreq(n)[None, :] * n          # cycles per texture along v, along u

def norm(a): a = a - a.mean(); return (a / a.std()).astype(np.float32)

def soft(a, su, sv=None):
    """Gaussian blur in pixels, wrapped round the edges."""
    n = a.shape[0]; fv, fu = freq(n); sv = su if sv is None else sv
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (math.pi / n) ** 2 * ((fu * su) ** 2 + (fv * sv) ** 2)), s=a.shape).astype(np.float32)

def grit(n, rng, su, sv=None): return norm(soft(rng.standard_normal((n, n)), su, sv))

def band(n, rng, lo, hi, stretch=1.0):
    """Noise whose waves are between 1/hi and 1/lo of the texture long; stretch > 1 draws it out along u."""
    fv, fu = freq(n); r = np.hypot(fu * stretch, fv); w = np.exp(-(r / hi) ** 2) * (1 - np.exp(-(r / lo) ** 2))
    return norm(np.fft.irfft2(np.fft.rfft2(rng.standard_normal((n, n))) * w, s=(n, n)))

def cloud(n, rng, lo=1.0, slope=1.6, stretch=1.0):
    """Blotches of every size, the large ones strongest."""
    fv, fu = freq(n); r = np.hypot(fu * stretch, fv); w = np.where(r >= lo, 1 / np.maximum(r, lo) ** slope, 0)
    return norm(np.fft.irfft2(np.fft.rfft2(rng.standard_normal((n, n))) * w, s=(n, n)))

def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def cells(n, count, rng, relax=1):
    """Distance to the nearest and to the second nearest of `count` scattered points, and which point it is. Unit: typical spacing."""
    p = rng.random((count, 2)); g = (np.mgrid[0:n, 0:n].reshape(2, -1).T + .5) / n
    for _ in range(relax):      # push the points apart a little, skins and mouldings are more even than chance
        t = cKDTree(p, boxsize=1.0); d, i = t.query(p, k=5); v = p[:, None] - p[i[:, 1:]]; v -= np.round(v); p = (p + .16 * v.mean(1)) % 1.0
    d, i = cKDTree(p, boxsize=1.0).query(g, k=2, workers=2); s = math.sqrt(count)
    return (d[:, 0] * s).reshape(n, n).astype(np.float32), (d[:, 1] * s).reshape(n, n).astype(np.float32), i[:, 0].reshape(n, n)

def strokes(n, rng, count, length, width, bend=.15, angle=None, spread=.0, points=7):
    """Hairs, scratches, fibres: drawn as chains of soft dots, wrapped round the edges. length and width in pixels. Returns coverage 0..1 (max of all)."""
    out = np.zeros((n, n), np.float32); L = np.asarray(length(rng, count) if callable(length) else np.full(count, length)); W = np.asarray(width(rng, count) if callable(width) else np.full(count, width))
    a = rng.uniform(0, 2 * math.pi, count) if angle is None else angle + rng.normal(0, spread, count); k = rng.normal(0, bend, count); x = rng.uniform(0, n, count); y = rng.uniform(0, n, count); tone = rng.uniform(.35, 1.0, count)
    m = int(L.max()) + 1
    for s in range(m):
        on = s < L
        if not on.any(): break
        t = s / np.maximum(L, 1); fade = np.minimum(1, np.minimum(t, 1 - t) * 8 + .1) * tone; an = a + k * (t - .5) * 2
        x = (x + np.cos(an)) % n; y = (y + np.sin(an)) % n; ix = np.floor(x).astype(int); iy = np.floor(y).astype(int); r = int(math.ceil(W.max()))
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                px, py = ix + dx, iy + dy; d = np.hypot(px + .5 - x, py + .5 - y); c = np.clip(W - d + .5, 0, 1) * fade * on; ok = c > 0
                if ok.any(): np.maximum.at(out, (py[ok] % n, px[ok] % n), c[ok])
    return out


# ------------------------------------------------------------------ writing
def save(name, col, rough, height, relief=1.0):
    """col: sRGB 0..1 (one or three channels), rough 0..1, height in metres above the surface. relief: helps very small bumps to survive."""
    n = height.shape[0]; su, sv = SIZE[name]; rng = np.random.default_rng(1)
    if np.ndim(col) == 2: col = np.repeat(col[..., None], 3, 2)
    rough = np.broadcast_to(np.asarray(rough, np.float32), (n, n)); a = np.clip(np.dstack([col, rough]), 0, 1) * 255
    Image.fromarray(np.floor(a + .5).astype(np.uint8), "RGBA").save(f"{OUT}/{name}_a.png", optimize=True)
    du = su / n; dv = sv / n; dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * du) * relief; dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * dv) * relief
    v = np.dstack([-dx, dy, np.ones_like(dx)]); v /= np.linalg.norm(v, axis=2, keepdims=True); q = v * .5 + .5
    Image.fromarray(np.floor(q * 255 + rng.random(q.shape[:2])[..., None] * .98 + .01).clip(0, 255).astype(np.uint8), "RGB").save(f"{OUT}/{name}_n.png", optimize=True)
    lin = np.where(col <= .04045, col / 12.92, ((col + .055) / 1.055) ** 2.4).reshape(-1, 3).mean(0); print(f"{name}: mean sRGB {np.asarray(col).reshape(-1, 3).mean(0).round(3)} linear {lin.round(3)} rough {rough.mean():.2f} ({rough.min():.2f}..{rough.max():.2f}) slope {np.degrees(np.arctan(np.sqrt((dx ** 2 + dy ** 2).mean()))):.1f} deg", flush=True)

def tone(base, *add): return np.clip(np.asarray(base, np.float32)[None, None, :] + sum(a[..., None] * np.asarray(c, np.float32)[None, None, :] for a, c in add), 0, 1)


# ------------------------------------------------------------------ the surfaces
def desk(rng):
    """Furniture linoleum: matt, dense, a calm marbling drawn out by the rollers, flecks of cork and chalk below a millimetre."""
    n = 2048; big = cloud(n, rng, 2, 1.25, 1.5); mid = band(n, rng, 40, 170, 2.2); fine = grit(n, rng, 1.1)
    chalk = step(2.55, 3.5, grit(n, rng, 1.5)); cork = step(2.35, 3.4, grit(n, rng, 1.9)); pit = step(2.3, 3.2, grit(n, rng, 1.2))
    c = tone((.80, .80, .795), (big, (.009, .010, .011)), (mid, (.013, .013, .012)), (fine, (.008, .008, .008)), (chalk, (.13, .125, .11)), (cork, (-.13, -.145, -.16)), (pit, (-.05, -.05, -.05)))
    save("desk", c, .53 + .018 * mid + .03 * pit + .012 * fine - .03 * chalk, 4e-6 * grit(n, rng, 2.6) + 9e-6 * band(n, rng, 30, 110) - 1.4e-5 * pit)

def powder(rng):
    """Fine-texture powder coat: hard little grains of a third of a millimetre on a slow orange peel."""
    n = 1024; g = grit(n, rng, 1.7); g = np.sign(g) * np.abs(g) ** .8; grain = step(-.2, 1.9, g); peel = band(n, rng, 18, 46); low = np.clip(-g, 0, 3)
    save("powder", .905 + .016 * grain - .014 * low + .006 * cloud(n, rng, 2, 1.2), np.clip(.50 + .05 * low - .05 * grain + .015 * peel, 0, 1), 3.2e-5 * grain + 1.2e-5 * peel)

def hairline(rng):
    """Brushed metal: scratches of all lengths along u over anodising that is not quite even."""
    n = 2048; a = grit(n, rng, 420, .45); b = grit(n, rng, 120, .7); c = grit(n, rng, 36, .5); d = band(n, rng, 2, 14, 9.0); deep = step(2.5, 4.0, grit(n, rng, 90, .55)); s = .5 * a + .4 * b + .35 * c
    save("hairline", tone((.93, .932, .935), (s, (.013, .013, .013)), (d, (.006, .006, .007)), (deep, (-.07, -.07, -.065))), .335 + .030 * s + .012 * d + .10 * deep, 6.5e-7 * s - 2.2e-6 * deep)

def plastic(rng):
    """Moulded ABS: the eroded grain every keyboard and telephone has, shallow islands with soft valleys."""
    n = 1024; f1, f2, i = cells(n, 21000, rng, 2); h1 = step(.06, .52, f2 - f1); f1, f2, j = cells(n, 7000, rng, 1); h2 = step(.02, .6, f2 - f1); lift = rng.random(21000)[i]; h = soft(h1 * (.6 + .4 * lift) * .75 + h2 * .45, .8)
    save("abs", .905 + .022 * (h - .6) + .004 * grit(n, rng, 1.0), .56 - .10 * (h - .5) + .012 * grit(n, rng, 1.2), 4.5e-5 * h)

def gum(rng):
    """Rubber: dead matt, tiny pits, a trace of dust in them."""
    n = 1024; g = grit(n, rng, 1.6); pit = step(1.6, 2.8, grit(n, rng, 1.8)); dust = np.clip(cloud(n, rng, 2, 1.1), -2, 3); save("gum", tone((.86, .86, .86), (g, (.012, .012, .012)), (pit, (.05, .05, .045)), (dust, (.022, .021, .018))), .80 + .03 * pit + .015 * dust, 7e-6 * g - 2.4e-5 * pit + 5e-6 * band(n, rng, 10, 40))

def carpet(rng):
    """One carpet tile of 50 cm: 200 rows of loops, the yarn runs along u. Every loop is a twisted strand of three heathered yarns whose colour holds for a hand's width."""
    n = 2048; rows = 200; per = 150; v, u = np.mgrid[0:n, 0:n].astype(np.float32); wob = .16 * band(n, rng, 3, 14, .5); t = v / n * rows + wob; r = np.floor(t).astype(int) % rows; t = t - np.floor(t) - .5
    ph = rng.random(rows)[r]; s = u / n * per + ph + .22 * (grit(n, rng, 9, 1.0) * .5); k = np.floor(s).astype(int) % per; s = s - np.floor(s) - .5
    hi = rng.normal(0, 1, (rows, per)).astype(np.float32)[r, k]; off = .10 * rng.normal(0, 1, (rows, per)).astype(np.float32)[r, k]; q = np.clip(1 - (2 * (t + off) * .98) ** 2, 0, 1) ** .55; arch = np.clip(1 - (2 * s * .96) ** 2, 0, 1) ** .45
    twist = .5 + .5 * np.sin(2 * math.pi * (s * 2.4 + t * 1.5 + hi * .3)); hair = grit(n, rng, 2.6, .55); h = q * (.30 + .70 * arch) * (1 + .10 * hi) + .07 * twist * q + .035 * hair
    # colour along the yarn: three heathers, each row starts somewhere else
    along = np.stack([np.interp((np.arange(per * 4) / 4.0) % per, np.linspace(0, per, 23), np.append(w[:-1], w[0])) for w in rng.normal(0, 1, (rows, 23))]).astype(np.float32); y = along[r, (((u / n * per + ph) * 4).astype(int)) % (per * 4)]
    blue = step(1.25, 1.75, y + .3 * twist); sand = step(1.15, 1.7, -y + .3 * twist); deep = (1 - np.clip(h, 0, 1)) ** 1.5; fuzz = strokes(n, rng, 9000, lambda g, c: g.uniform(8, 26, c), .55, .9)
    c = tone((.70, .695, .685), (hi, (.022, .022, .022)), (y, (.012, .012, .012)), (blue, (-.075, -.025, .055)), (sand, (.085, .055, .005)), (deep, (-.30, -.30, -.295)), (twist * q, (.03, .03, .03)), (hair, (.018, .018, .018)), (fuzz, (.07, .068, .062)))
    save("tuft", c, .95 - .04 * np.clip(h, 0, 1), 6.5e-4 * soft(h, .9) + 4e-5 * fuzz, .85)

def weave(rng):
    """Chair cloth: a crepe weave of thick two-tone yarns, 64 to the texture, with stray fibres."""
    n = 1024; m = 64; v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n * m; u = u + .055 * band(n, rng, 3, 20); v = v + .055 * band(n, rng, 3, 20)
    i = np.floor(u).astype(int) % m; j = np.floor(v).astype(int) % m; a = u - np.floor(u) - .5; b = v - np.floor(v) - .5
    base = np.array([[(x + 5 * y) % 8 in (0, 1, 2, 4) for x in range(8)] for y in range(8)]); plan = np.tile(base, (8, 8)) ^ (rng.random((m, m)) > .93); over = plan[j, i]
    ww = 1 + .16 * rng.normal(0, 1, m)[i]; wv = 1 + .16 * rng.normal(0, 1, m)[j]; warp = np.clip(1 - (2 * a / 1.02 / np.clip(ww, .7, 1.2)) ** 2, 0, 1) ** .5; weft = np.clip(1 - (2 * b / 1.02 / np.clip(wv, .7, 1.2)) ** 2, 0, 1) ** .5
    bw = .55 + .45 * np.cos(math.pi * b) ; bv = .55 + .45 * np.cos(math.pi * a); h = np.where(over, warp * bw, weft * bv); s = np.where(over, b * 2.6 + a * 1.7, a * 2.6 + b * 1.7) + np.where(over, rng.random(m)[i], rng.random(m)[j]); ply = .5 + .5 * np.sin(2 * math.pi * s)
    fib = grit(n, rng, .8); tn = np.where(over, rng.normal(0, 1, m)[i], rng.normal(0, 1, m)[j]); slow = band(n, rng, 2, 9); fuzz = strokes(n, rng, 2600, lambda g, c: g.uniform(14, 60, c), .5, 1.2); h = h * (.86 + .14 * ply)
    c = tone((.70, .70, .70), ((h - .55), (.34, .34, .345)), (np.where(over, 1.0, -1.0), (.030, .029, .026)), (tn, (.026, .026, .026)), (ply * h, (.05, .05, .05)), (fib, (.014, .014, .014)), (slow, (.012, .012, .012)), (fuzz, (.10, .098, .092)))
    save("weave", c, .90 + .03 * (1 - h), 1.5e-4 * soft(h, 1.1) + 1.4e-5 * fuzz, .8)

def felt(rng):
    """Needled felt: pressed fibres in every direction, some lighter, some darker."""
    n = 1024; ln = lambda g, c: g.uniform(40, 190, c); a = strokes(n, rng, 7000, ln, .62, .8); b = strokes(n, rng, 5200, ln, .62, .8); d = strokes(n, rng, 2400, ln, .8, .8); low = band(n, rng, 4, 22); g = grit(n, rng, 1.1)
    save("felt", tone((.70, .70, .70), (a, (.13, .13, .13)), (b, (-.13, -.13, -.13)), (d, (.09, .08, .06)), (low, (.016, .016, .016)), (g, (.018, .018, .018))), .95 - .02 * a, 3.0e-5 * soft(a + d - .5 * b, .8) + 2.2e-5 * low + 8e-6 * g)

def _rings(n, rng, phase, jitter):
    """Turns a phase (1 per year) into: place inside the year 0..1, and how wide that year was."""
    k = np.floor(phase).astype(int); lo = k.min() - 2; m = k.max() - lo + 4; edge = np.arange(m) + jitter * rng.uniform(-1, 1, m); i = k - lo; e0 = edge[i]; e1 = edge[i + 1]; p = phase - lo
    below = p < e0; above = p >= e1; i = i - below + above; e0 = edge[i]; e1 = edge[i + 1]; return np.clip((p - e0) / (e1 - e0), 0, 1).astype(np.float32), (e1 - e0).astype(np.float32), i

def timber(rng):
    """Plain-sawn oak, 2 m along the grain (u) by 0.5 m: the surface cuts through nested years, so there are flames where it runs along them and
    straight lines where it crosses them. Early wood is full of open pores, short dark dashes that always follow the grain."""
    n = 2048; v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n; tau = 2 * math.pi
    # the depth of the cut: two flames across the half metre, slowly wandering along the board
    w = sum(a * np.sin(tau * (k * u + q)) for a, k, q in ((.050, 1, .13), (.022, 2, .52), (.010, 4, .81))); vv = v + .018 * np.sin(tau * (u + .3)) + .006 * np.sin(tau * (3 * u + .7))
    depth = np.cos(tau * vv + .5) * (1 + .22 * np.cos(tau * (vv + .2))) + .30 * np.sin(tau * (2 * vv + .15)) + 1.5 * w + .020 * band(n, rng, 2, 9, 5.0) + .0035 * band(n, rng, 12, 60, 14.0)
    p, wide, year = _rings(n, rng, depth * 26 + 200, .34); early = 1 - step(.22, .50, p); late = step(.55, .98, p); dens = rng.uniform(.75, 1.25, year.max() + 2)[year]
    pores = grit(n, rng, 5.0, .62); long = grit(n, rng, 11.0, .60); pore = step(1.9, 2.8, pores + 1.05 * early * dens - .30) * (.5 + .5 * early); pore = np.maximum(pore, .8 * step(2.1, 2.9, long + .95 * early * dens - .35))
    fibre = grit(n, rng, 44, .8); silk = grit(n, rng, 150, 2.4); slow = cloud(n, rng, 1, 1.3, 5.0); ray = step(2.05, 2.9, grit(n, rng, 7.0, 1.9)) * step(.15, .5, np.abs(np.sin(tau * vv + .5)))
    c = tone((.735, .600, .445), (early, (-.048, -.055, -.058)), (late, (-.045, -.055, -.060)), (pore, (-.200, -.205, -.190)), (fibre, (.014, .014, .013)), (silk, (.013, .012, .010)), (slow, (.013, .009, .004)), (ray, (.035, .034, .028)))
    save("timber", c, .43 + .22 * pore + .03 * early - .05 * ray + .012 * fibre, 5e-6 * fibre - 4.2e-5 * soft(pore, .5) - 1.0e-5 * early + 8e-6 * soft(late, 1.0))

def timber_end(rng):
    """The sawn end of an oak board: years as shallow arcs, a ring of round pores in each, pale rays across them."""
    n = 1024; v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n; tau = 2 * math.pi; bow = .16 * np.cos(tau * u) + .03 * np.sin(tau * (2 * u + .2)); phase = (v + bow) * 44 + .10 * band(n, rng, 2, 14)
    k = np.floor(phase); f = phase - k; f = np.clip(f, 0, 1); early = 1 - step(.18, .42, f); late = step(.6, .98, f); dot = step(1.15, 1.9, grit(n, rng, 1.25) + .75 * early - .25) * (.35 + .65 * early)
    slope = -.16 * tau * np.sin(tau * u); x = u + .5 * slope * 0 ; th = np.arctan(.16 * tau * np.sin(tau * u)); lane = x * 60 + 3.0 * v * np.sin(th) * 0 + .5 * band(n, rng, 2, 6); ray = np.exp(-((lane - np.round(lane)) / .055) ** 2) * step(-.4, .6, band(n, rng, 2, 40, .25))
    c = tone((.585, .450, .315), (early, (-.075, -.080, -.075)), (late, (-.045, -.050, -.050)), (dot, (-.20, -.19, -.16)), (ray, (.075, .070, .058)), (cloud(n, rng, 2, 1.3), (.022, .018, .012)), (grit(n, rng, .9), (.016, .015, .013)))
    save("timber_end", c, .60 + .16 * dot, -3.5e-5 * soft(dot, .6) + 5e-6 * grit(n, rng, 1.0))

def roller(rng):
    """Painted plaster: the soft stipple a nap roller leaves, overlapping lanes, here and there a filled spot."""
    n = 2048; a = band(n, rng, 150, 330); b = band(n, rng, 60, 130); nap = step(-.4, 2.0, a + .45 * b); lane = np.convolve(np.r_[np.zeros(3)], [1])[:1]; v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n; lap = np.exp(-((((u * 5 + .03 * band(n, rng, 1, 6)) % 1) - .5) / .045) ** 2)
    filled = step(1.2, 2.2, band(n, rng, 3, 9)); h = 6.0e-5 * nap * (1 - .7 * filled) + 2.0e-5 * lap * (.4 + .6 * nap) + 9e-5 * cloud(n, rng, 1, 1.7)
    save("roller", tone((.925, .924, .920), (nap, (.012, .012, .012)), (cloud(n, rng, 1, 1.4), (.005, .005, .006)), (lap, (.004, .004, .004)), (grit(n, rng, 1.0), (.004, .004, .004))), .86 - .05 * nap + .02 * filled, h)

def tiles(rng):
    """Mineral ceiling tiles, 60 cm, two by two, in a white steel grid: sand-fine face, needle holes, a dark shadow gap at the edge of each tile."""
    n = 2048; px = 1.2 / n; v, u = np.mgrid[0:n, 0:n]; half = n // 2; e = np.minimum(np.minimum(u % half, half - 1 - u % half), np.minimum(v % half, half - 1 - v % half)) * px; bar = 1 - step(.0112, .0121, e); gap = step(.0112, .0120, e) * (1 - step(.0160, .0176, e)); lip = step(.0112, .0122, e) * (1 - step(.0200, .0220, e))
    hole = step(3.0, 3.7, grit(n, rng, 1.25) + .35); worm = step(2.35, 3.2, grit(n, rng, 5.0, 1.0)) * step(.0, .8, grit(n, rng, 60)); sand = grit(n, rng, .9); one = rng.normal(0, 1, (2, 2))[v // half, u // half]; face = 1 - bar
    c = .880 + .010 * sand * face - .40 * np.maximum(hole, .8 * worm) * face + .008 * one * face + .006 * cloud(n, rng, 1, 1.4) - .42 * gap; c = np.where(bar > .5, .905, c)
    save("tiles", tone((0, 0, 0), (c, (1.0, .997, .985))), np.where(bar > .5, .42, .93), 6e-5 * sand * face - 5e-4 * np.maximum(hole, worm) * face - 2.2e-3 * lip * face, .7)

def epoxy(rng):
    """Poured floor: glossy, long lazy waves, a pinch of quartz under the surface, fine scuffs from years of wheels."""
    n = 2048; a = step(2.9, 3.6, grit(n, rng, 1.0)); b = step(2.9, 3.6, grit(n, rng, 1.1)); scuff = strokes(n, rng, 900, lambda g, c: g.uniform(40, 420, c), .55, .5); haze = cloud(n, rng, 2, 1.3)
    save("epoxy", tone((.855, .855, .85), (a, (.09, .09, .085)), (b, (-.16, -.16, -.15)), (haze, (.009, .009, .009)), (scuff, (.03, .03, .03))), np.clip(.27 + .035 * haze + .16 * scuff, .1, 1), 4.0e-5 * band(n, rng, 14, 44) + 1.6e-4 * band(n, rng, 3, 9) - 1.5e-6 * scuff)

def hide(rng):
    """Leather: pebbles of a millimetre with folds between them, and longer creases."""
    n = 1024; f1, f2, i = cells(n, 7600, rng, 1); f3, f4, _ = cells(n, 900, rng, 1); h = step(.0, .42, f2 - f1) * (.75 + .25 * rng.random(7600)[i]); fold = 1 - step(.0, .16, f4 - f3); fine = grit(n, rng, 1.4); h = soft(h - .55 * fold, .9)
    save("hide", .84 + .10 * (h - .5) + .008 * fine, .50 - .10 * (h - .5) + .01 * fine, 5.5e-5 * h + 2.5e-6 * fine)

def paper(rng):
    n = 1024; f = strokes(n, rng, 5000, lambda g, c: g.uniform(10, 40, c), .6, .8); g = grit(n, rng, 1.0); save("paper", .945 + .010 * f + .006 * g + .004 * cloud(n, rng, 2, 1.2), .88 - .02 * f, 4e-6 * f + 2.5e-6 * g)

def use(rng):
    """What people leave behind, for every material: r = broad unevenness, g = smears of hands and cloths, b = hair scratches, a = dust and specks. One copy is 1.3 m."""
    n = 1024; r = np.clip(.5 + .17 * cloud(n, rng, 1.0, 1.5), 0, 1); v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n
    arcs = np.zeros((n, n), np.float32)
    for _ in range(26):      # a cloth goes to and fro in bows
        cx, cy = rng.random(2); R = rng.uniform(.10, .42); dx = (u - cx + .5) % 1 - .5; dy = (v - cy + .5) % 1 - .5; d = np.hypot(dx, dy * rng.uniform(.7, 1.3)); an = np.arctan2(dy, dx) - rng.uniform(-3, 3); an = (an + math.pi) % (2 * math.pi) - math.pi
        lane = np.exp(-((d - R) / .040) ** 2) * np.exp(-(an / rng.uniform(.5, 1.1)) ** 2) * step(.47, .36, np.abs(dx)) * step(.47, .36, np.abs(dy)); arcs = np.maximum(arcs, lane * np.interp(d.ravel(), np.linspace(0, .8, 260), step(-.9, 1.6, rng.normal(0, 1, 260))).reshape(n, n) * rng.uniform(.4, 1))
    palm = step(.7, 2.2, band(n, rng, 7, 22)) * (.6 + .4 * step(-.6, .8, grit(n, rng, 1.2))); g = np.clip(.75 * arcs + .7 * palm, 0, 1)
    b = np.maximum(strokes(n, rng, 420, lambda q, c: q.uniform(12, 200, c), .4, .07), .6 * strokes(n, rng, 500, lambda q, c: q.uniform(6, 30, c), .4, .2)); a = np.clip(step(3.4, 4.0, grit(n, rng, .8)) + .8 * strokes(n, rng, 120, lambda q, c: q.uniform(5, 16, c), .5, 1.6), 0, 1)
    Image.fromarray((np.dstack([r, g, b, a]).clip(0, 1) * 255).astype(np.uint8), "RGBA").save(OUT + "/use.png", optimize=True); print("use", [round(float(x.mean()), 3) for x in (r, g, b, a)], flush=True)


ALL = {"desk": desk, "powder": powder, "hairline": hairline, "abs": plastic, "gum": gum, "tuft": carpet, "weave": weave, "felt": felt, "timber": timber, "timber_end": timber_end, "roller": roller, "tiles": tiles, "epoxy": epoxy, "hide": hide, "paper": paper, "use": use}

def imports():
    """Graphics-card formats with mipmaps. Far away the bumps of the normal map become roughness, otherwise grained plastic would turn shiny with distance."""
    for name in ALL:
        for end in (("",) if name == "use" else ("_a", "_n")):
            p = f"{OUT}/{name}{end}.png.import"; keep = {}
            if not os.path.exists(f"{OUT}/{name}{end}.png"): continue
            t = open(p).read() if os.path.exists(p) else '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=false\nroughness/mode=0\nroughness/src_normal=""\ndetect_3d/compress_to=1\n'
            keep = {"compress/mode": 0 if name == "use" else 2, "compress/high_quality": "false", "compress/normal_map": 1 if end == "_n" else 2, "mipmaps/generate": "true", "detect_3d/compress_to": 0, "roughness/mode": 5 if end == "_a" else 0, "roughness/src_normal": f'"res://assets/tower/{name}_n.png"' if end == "_a" else '""'}
            for k, v in keep.items(): t = re.sub(r"(?m)^" + re.escape(k) + "=.*$", lambda _: f"{k}={v}", t)
            open(p, "w").write(t)

def main(names):
    os.makedirs(OUT, exist_ok=True)
    for i, name in enumerate(ALL):
        if names and name not in names: continue
        t = time.time(); ALL[name](np.random.default_rng(100 + i)); print(f"   {time.time() - t:.1f} s", flush=True)
    imports()

if __name__ == "__main__": main(sys.argv[1:])
