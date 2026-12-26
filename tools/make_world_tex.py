#!/usr/bin/env python3
"""Tileable textures for sky, sea and ground detail -> assets/world/*.png (+ .import settings). Usage: python3 tools/make_world_tex.py [names]"""
import os, sys
import numpy as np
from scipy import ndimage as ndi
from scipy.spatial import cKDTree
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "world"); os.makedirs(OUT, exist_ok=True)

def write_import(name, vram=True, mip=True, volume=None, normal=False):
    """Minimal .import with our settings; Godot fills in the rest on first import."""
    p = os.path.join(OUT, name + ".import")
    if os.path.exists(p): return
    if volume: s = '[remap]\n\nimporter="3d_texture"\ntype="CompressedTexture3D"\n\n[deps]\n\nsource_file="res://assets/world/%s"\n\n[params]\n\ncompress/mode=0\nmipmaps/generate=false\nslices/horizontal=%d\nslices/vertical=%d\n' % (name, volume[0], volume[1])
    else: s = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/world/%s"\n\n[params]\n\ncompress/mode=%d\ncompress/normal_map=%d\nmipmaps/generate=%s\ndetect_3d/compress_to=0\n' % (name, 2 if vram else 0, 1 if normal else 2, "true" if mip else "false")
    open(p, "w").write(s)

def norm01(a, lo=1, hi=99):
    p, q = np.percentile(a, [lo, hi]); return np.clip((a - p) / (q - p), 0, 1)
def u8(a): return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)

def spec(n, seed, f):
    """Tileable gaussian field with radial spectrum f(k) (k in cycles per tile)."""
    r = np.random.default_rng(seed); k = np.fft.fftfreq(n) * n; kx, ky = np.meshgrid(k, k); K = np.hypot(kx, ky); K[0, 0] = 1
    A = f(K, kx, ky); A[0, 0] = 0
    return np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * A).real
def band(n, seed, k0, k1, beta=1.0):
    a = spec(n, seed, lambda K, x, y: np.where((K >= k0) & (K <= k1), K ** -beta, 0) ); return a / a.std()

def detail():
    n = 1024
    fine = band(n, 1, 20, 400, 0.6); clump = band(n, 2, 4, 40, 1.0); macro = band(n, 3, 1, 9, 1.0)
    pts = np.random.default_rng(4).random((900, 2)); g = (np.stack(np.meshgrid(np.arange(n), np.arange(n)), -1).reshape(-1, 2) + 0.5) / n
    d, _ = cKDTree(pts, boxsize=1).query(g, 2); d = d.reshape(n, n, 2)
    crack = np.clip((d[..., 1] - d[..., 0]) * 40, 0, 1)
    rock = np.zeros((n, n)); a = 1.0
    for i, k in enumerate((3, 6, 12, 24, 48, 96)): rock += a * (1 - np.abs(band(n, 10 + i, k, k * 2, 0.5)) * 0.9); a *= 0.55
    r = norm01(fine + 0.35 * clump); gch = norm01(clump + 0.8 * macro); b = norm01(rock) * (0.75 + 0.25 * crack); al = norm01(band(n, 30, 1, 4, 0.6))
    Image.fromarray(np.stack([u8(r), u8(gch), u8(b), u8(al)], -1), "RGBA").save(os.path.join(OUT, "detail.png")); write_import("detail.png")

def waves():
    """Wind sea normals from a directional spectrum. R,G = slopes x,z around 0.5; B = height."""
    n = 512; tile = 90.0
    def sp(K, kx, ky):
        k = K * 2 * np.pi / tile; L = 2 * np.pi / 14.0                    # peak wavelength about 14 m
        cosw = kx / np.maximum(K, 1e-6)
        ph = np.exp(-0.7 * (L / k) ** 2) / k ** 4 * (0.25 + cosw ** 2) * np.exp(-(k * 0.10) ** 2)
        return np.sqrt(ph)
    r = np.random.default_rng(9)
    k = np.fft.fftfreq(n) * n; kx, ky = np.meshgrid(k, k); K = np.hypot(kx, ky); K[0, 0] = 1
    A = sp(K, kx, ky); A[0, 0] = 0
    s = np.fft.fft2(r.standard_normal((n, n))) * A; w = 2 * np.pi / tile
    h = np.fft.ifft2(s).real; sx = np.fft.ifft2(s * 1j * kx * w).real; sz = np.fft.ifft2(s * 1j * ky * w).real
    q = np.sqrt((sx ** 2 + sz ** 2).mean()); print("slope rms before norm", q)
    f = lambda a: u8(a / q * 0.16 + 0.5)                                  # 0.16 per rms slope
    Image.fromarray(np.stack([f(sx), f(sz), u8(h / h.std() * 0.16 + 0.5)], -1), "RGB").save(os.path.join(OUT, "waves.png")); write_import("waves.png", vram=False)

def perlin3(n, per, seed):
    r = np.random.default_rng(seed); g = r.standard_normal((per, per, per, 3)); g /= np.linalg.norm(g, axis=-1, keepdims=True); g = g.astype(np.float32)
    c = (np.arange(n) + 0.5) / n * per; i = np.floor(c).astype(int); f = (c - i).astype(np.float32); u = f ** 3 * (f * (f * 6 - 15) + 10)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for d in (0, 1):
                gg = g[np.ix_((i + a) % per, (i + b) % per, (i + d) % per)]
                dot = gg[..., 0] * (f - a)[:, None, None] + gg[..., 1] * (f - b)[None, :, None] + gg[..., 2] * (f - d)[None, None, :]
                w = (u if a else 1 - u)[:, None, None] * (u if b else 1 - u)[None, :, None] * (u if d else 1 - u)[None, None, :]
                out = out + dot * w
    return out
def worley3(n, per, seed):
    r = np.random.default_rng(seed); g = np.stack(np.meshgrid(*[np.arange(per)] * 3, indexing="ij"), -1).reshape(-1, 3)
    p = (g + r.random((per ** 3, 3))) / per; c = (np.arange(n) + 0.5) / n
    q = np.stack(np.meshgrid(c, c, c, indexing="ij"), -1).reshape(-1, 3)
    d, _ = cKDTree(p, boxsize=1).query(q, 1, workers=2); return np.clip(1 - d.reshape(n, n, n) * per * 0.95, 0, 1).astype(np.float32)

def clouds3d():
    """128^3 volume as a 16x8 atlas. R = billowing shapes (perlin carved by worley), G = cauliflower detail, B = wisps."""
    n = 128
    pf = sum(perlin3(n, p, 20 + p) * a for p, a in ((3, 1.0), (6, 0.55), (12, 0.30), (24, 0.15))); pf = norm01(pf, 0.5, 99.5)
    w1 = worley3(n, 5, 1) * 0.55 + worley3(n, 11, 2) * 0.30 + worley3(n, 23, 3) * 0.15; w1 = norm01(w1, 0.5, 99.5)
    base = norm01(pf * 0.45 + w1 * 0.75, 0.5, 99.5)
    w2 = worley3(n, 7, 4) * 0.50 + worley3(n, 15, 5) * 0.30 + worley3(n, 31, 6) * 0.20; w2 = norm01(w2, 0.5, 99.5)
    wisp = norm01(sum(np.abs(perlin3(n, p, 50 + p)) * a for p, a in ((6, 1.0), (12, 0.5), (24, 0.25), (48, 0.12))), 0.5, 99.5)
    at = np.zeros((8 * n, 16 * n, 3), np.uint8)
    for i in range(n): at[(i // 16) * n:(i // 16 + 1) * n, (i % 16) * n:(i % 16 + 1) * n] = np.stack([u8(base[i]), u8(w2[i]), u8(wisp[i])], -1)
    Image.fromarray(at, "RGB").save(os.path.join(OUT, "cloud3d.png")); write_import("cloud3d.png", volume=(16, 8))

def cumulus():
    """2048 tile of 26 km. R,G = big clouds: height of the top above the flat base (0..1), rank (the cover at which the cloud is born); B,A = the same for small ones.
    Every cloud is a heap of spheres on spheres on a flat base, the way rising bubbles of warm air build it: round billows, steep flanks, no cones."""
    n = 2048; size = 26000.0; px = size / n; rg = np.random.default_rng(77)
    def points(count, gap, tries=60000):
        pts = []
        for _ in range(tries):
            q = rg.random(2) * size
            if all(np.hypot(*(np.abs(q - p) - size * (np.abs(q - p) > size / 2))) > gap for p in pts): pts.append(q)
            if len(pts) >= count: break
        return pts
    def stamp(H, x, z, y, r):
        i0, i1 = int((x - r) / px), int((x + r) / px) + 1; j0, j1 = int((z - r) / px), int((z + r) / px) + 1
        ii = np.arange(i0, i1 + 1); jj = np.arange(j0, j1 + 1); dx = ii * px - x; dz = jj * px - z
        d2 = dx[None, :] ** 2 + dz[:, None] ** 2; h = np.where(d2 < r * r, y + np.sqrt(np.maximum(r * r - d2, 0)), 0)
        ix = np.ix_(jj % n, ii % n); H[ix] = np.maximum(H[ix], h)
    def cloud(H, c, R, squash):
        lobes = int(rg.integers(3, 6)) if R > 380 else int(rg.integers(2, 4)); a0 = rg.random() * 6.28; st = rg.uniform(1.0, 1.6)
        for k in range(lobes):     # a few domes side by side, the middle one highest
            u = 0 if k == 0 else rg.uniform(0.45, 0.95) * R; a = rg.random() * 6.28; ox, oz = np.cos(a) * u * st, np.sin(a) * u / st
            x = c[0] + ox * np.cos(a0) - oz * np.sin(a0); z = c[1] + ox * np.sin(a0) + oz * np.cos(a0); r0 = R * (rg.uniform(0.62, 0.80) if k == 0 else rg.uniform(0.34, 0.62)); y0 = r0 * rg.uniform(-0.05, 0.35) * squash
            stamp(H, x, z, y0, r0)
            for _ in range(26):     # billows on the dome
                th = rg.random() * 6.28; ph = np.arccos(rg.uniform(0.02, 1.0)); r1 = r0 * rg.uniform(0.24, 0.42); q = r0 * 0.88
                x1, y1, z1 = x + q * np.sin(ph) * np.cos(th), y0 + q * np.cos(ph) * squash, z + q * np.sin(ph) * np.sin(th); stamp(H, x1, z1, y1, r1)
                if r1 < 45: continue
                for _ in range(9):      # and buds on the billows
                    t2 = rg.random() * 6.28; p2 = np.arccos(rg.uniform(0.0, 1.0)); r2 = r1 * rg.uniform(0.26, 0.46); q2 = r1 * 0.90
                    stamp(H, x1 + q2 * np.sin(p2) * np.cos(t2), z1 + q2 * np.sin(p2) * np.sin(t2), y1 + q2 * np.cos(p2), r2)
    out = []
    for count, gap, lo, hi, share in ((110, 1900, 430, 1050, 1.0), (430, 900, 110, 330, 1.0)):
        pts = points(count, gap); H = np.zeros((n, n)); own = np.full((n, n), -1); m = len(pts); rank = rg.permutation(m) / m
        for i, c in enumerate(pts):
            h = np.zeros((n, n)); cloud(h, c, lo * (hi / lo) ** rg.random() ** 1.4, rg.uniform(0.8, 1.25)); w = h > H; H[w] = h[w]; own[w] = i
        idx = ndi.distance_transform_edt(np.pad(own, 64, mode="wrap") < 0, return_distances=False, return_indices=True); wide = np.pad(own, 64, mode="wrap")[tuple(idx)][64:-64, 64:-64]
        print("  clouds", m, "area %.2f" % (H > 0).mean(), "top %.0f m" % H.max()); out += [H, rank[wide]]
    im = np.stack([u8(out[0] / 1900.0), u8(out[1]), u8(out[2] / 700.0), u8(out[3])], -1)
    Image.fromarray(im, "RGBA").save(os.path.join(OUT, "cumulus.png")); write_import("cumulus.png", vram=False)

def cloudmap():
    """1024 tile. R = cumulus cells, G = stratus breakup / large patches, B = cirrus streaks, A = altocumulus ripples."""
    n = 1024
    big = band(n, 40, 1, 6, 0.8); mid = band(n, 41, 5, 28, 0.9); sm = band(n, 42, 20, 90, 0.9)
    cu = norm01(0.8 * big + 1.0 * mid + 0.35 * sm)
    st = norm01(big + 0.5 * band(n, 43, 3, 40, 1.2))
    s = spec(n, 44, lambda K, x, y: np.where(K < 260, 1, 0) * (K + 2) ** -0.9 * np.exp(-((x) / 5.0) ** 2 / (1 + (y / 12.0) ** 2) * 1.0))
    yy, xx = np.mgrid[0:n, 0:n].astype(float); wx, wy = band(n, 45, 1, 5, 1.0) * 38, band(n, 46, 1, 5, 1.0) * 38
    ci = ndi.map_coordinates(s, [yy + wy, xx + wx], order=1, mode="wrap"); ci = norm01(ci / ci.std() + 0.9 * band(n, 47, 1, 5, 0.6), 20, 99.7)
    ac = norm01(np.sin((xx / n * 46 + band(n, 48, 1, 10, 1.0) * 0.55) * 2 * np.pi) * 0.6 + band(n, 49, 24, 90, 0.4) * 0.9)
    Image.fromarray(np.stack([u8(cu), u8(st), u8(ci), u8(ac)], -1), "RGBA").save(os.path.join(OUT, "cloudmap.png")); write_import("cloudmap.png", vram=False)

def moon():
    n = 256; y, x = np.mgrid[0:n, 0:n]; u = (x + 0.5) / n * 2 - 1; v = (y + 0.5) / n * 2 - 1; r2 = u * u + v * v
    m = norm01(band(n, 60, 1, 5, 1.0)[:n, :n]); a = 0.62 + 0.30 * (1 - ndi.gaussian_filter((m > 0.62).astype(float), 5)) + 0.05 * band(n, 61, 8, 60, 0.6)
    rg = np.random.default_rng(3)
    for i in range(140):
        cx, cy = rg.uniform(-0.9, 0.9, 2); R = 0.012 + 0.07 * rg.random() ** 4; d = np.hypot(u - cx, v - cy) / R
        a += 0.10 * np.exp(-((d - 1) / 0.25) ** 2) - 0.07 * (d < 0.9) + (0.12 * np.exp(-d / 4) if R > 0.05 else 0)
    a = np.clip(a * np.sqrt(np.clip(1 - r2 * 0.35, 0, 1)), 0, 1); al = np.clip((1 - np.sqrt(r2)) * n / 2.5, 0, 1)
    Image.fromarray(np.stack([u8(a), u8(a * 0.985), u8(a * 0.95), u8(al)], -1), "RGBA").save(os.path.join(OUT, "moon.png")); write_import("moon.png", vram=False)

if __name__ == "__main__":
    for f in (sys.argv[1:] or ["detail", "waves", "clouds3d", "cumulus", "cloudmap", "moon"]): globals()[f](); print(f)
