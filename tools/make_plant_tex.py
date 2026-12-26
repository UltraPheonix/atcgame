"""Tiling surface maps for the equipment room: colour in rgb, roughness in alpha, plus normal maps. -> assets/plant/*.png
   python3 tools/make_plant_tex.py     (metres per repeat are in systems/room/materials.gd)"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, "..", "assets", "plant"); TMP = tempfile.mkdtemp(prefix="plant_tex_"); os.makedirs(OUT, exist_ok=True)
R = np.random.default_rng(11)


def noise(n, scale, seed, octaves=4, gain=.5):
    """Tiling noise 0..1."""
    r = np.random.default_rng(seed); o = np.zeros((n, n)); a = 1.0
    for k in range(octaves):
        s = max(1, int(scale * 2 ** k)); g = r.random((s, s)); g = np.pad(g, 3, mode="wrap"); z = nd.zoom(g, n / s, order=3, mode="nearest", grid_mode=True); p = int(round(3 * n / s)); o += a * z[p:p + n, p:p + n]; a *= gain
    o -= o.min(); return o / o.max()
def blur(a, s): return nd.gaussian_filter(a, s, mode="wrap")
def normal(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k; n = np.stack([-gx, gy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); return Image.fromarray(((n * .5 + .5) * 255).round().astype(np.uint8))
def save(name, rgb, rough, h=None, k=4.0):
    a = np.dstack([np.clip(rgb, 0, 1), np.clip(rough, 0, 1)]); Image.fromarray((a * 255).round().astype(np.uint8), "RGBA").save(f"{TMP}/{name}_a.png", compress_level=1)
    if h is not None: normal(h, k).save(f"{TMP}/{name}_n.png", compress_level=1)
def grey(v): return np.repeat(v[..., None], 3, -1)


def tile(n=1024):
    """Two by two raised-floor tiles of 0.6 m: speckled hard laminate, dark plastic edge, each with its own tone. 1.2 m per repeat."""
    y, x = np.mgrid[0:n, 0:n]; c = n // 2; tx, ty = x // c, y // c; fx, fy = (x % c) / c, (y % c) / c
    tone = np.array([[.985, .955], [.965, 1.0]])[ty, tx]; col = np.ones((n, n)) * .60 * tone
    sp = R.random((n, n)); s1 = blur((sp > .990).astype(float), .9); s2 = blur((R.random((n, n)) > .992).astype(float), 1.1)
    col = col - s1 * 1.5 * .34 + s2 * 1.4 * .22; col += (noise(n, 5, 1) - .5) * .05
    scuff = np.clip(noise(n, 9, 7, 5, .7) - .62, 0, 1) * .5                                      # dull trodden patches
    streak = np.zeros((n, n))
    for i in range(34):                                                                         # heel marks and trolley lines
        x0, y0 = R.random(2) * n; a = R.normal(.0, .5) + (np.pi / 2 if R.random() < .4 else 0); L = R.uniform(20, 130); t = np.linspace(0, 1, 260); xs = (x0 + np.cos(a) * L * t + 6 * np.sin(t * 3)).astype(int) % n; ys = (y0 + np.sin(a) * L * t).astype(int) % n; streak[ys, xs] = R.uniform(.3, 1)
    streak = blur(streak, 1.1) * 1.6
    d = np.minimum.reduce([fx, 1 - fx, fy, 1 - fy]) * .6; edge = np.clip((.0055 - d) / .001, 0, 1); gap = np.clip((.0014 - d) / .0006, 0, 1)
    col = col * (1 - edge * .72) - gap * .1 - streak * .10 - scuff * .10
    h = -gap * 1.0 - edge * .12 + (noise(n, 60, 3) - .5) * .015
    rough = .42 + scuff * .5 + edge * .25 + (noise(n, 14, 5) - .5) * .10 + s1 * .05
    save("tile", np.stack([col * 1.0, col * .99, col * .965], -1), rough, h, 6.0)


def perf(n=512):
    """One perforated floor tile / vent: rows of round holes. 0.15 m per repeat."""
    y, x = np.mgrid[0:n, 0:n] / n; k = 12
    def holes(ox, oy): u = ((x * k + ox) % 1) - .5; v = ((y * k + oy) % 1) - .5; return np.hypot(u, v)
    d = np.minimum(holes(0, 0), holes(.5, .5)); o = np.clip((.235 - d) / .035, 0, 1); rim = np.clip(1 - np.abs(d - .27) / .05, 0, 1)
    col = .62 * (1 - o * .97) + rim * .05; save("perf", grey(col), .5 + o * .5, -blur(o, 1.5) * 1.0, 7.0)


def block(n=1024):
    """Painted concrete blocks, 390 x 190 mm plus joint. 1.6 x 1.6 m per repeat: 4 x 8 blocks, half bond."""
    y, x = np.mgrid[0:n, 0:n] / n; row = np.floor(y * 8).astype(int); fx = (x * 4 + (row % 2) * .5) % 1; fy = (y * 8) % 1; bx = np.floor(x * 4 + (row % 2) * .5).astype(int) % 4
    d = np.minimum(np.minimum(fx, 1 - fx) * .4, np.minimum(fy, 1 - fy) * .2); j = np.clip((.0068 - d) / .0045, 0, 1); j = blur(j, 1.6)
    pore = noise(n, 90, 21, 3, .75); pit = blur((pore > .80).astype(float), .8); grain = noise(n, 160, 22, 2)
    tone = 1 + (np.random.default_rng(5).random((8, 4))[row, bx] - .5) * .035
    col = .80 * tone - j * .045 - pit * .07 + (noise(n, 4, 23) - .5) * .04
    h = -j * .55 - pit * .16 + (grain - .5) * .10 + (noise(n, 26, 24) - .5) * .06
    save("block", np.stack([col, col * .992, col * .965], -1), .62 + pit * .2 + j * .12, h, 8.0)


def soffit(n=1024):
    """Painted concrete ceiling with faint board marks. 2.4 m per repeat."""
    y, x = np.mgrid[0:n, 0:n] / n; b = np.floor(y * 16).astype(int); f = (y * 16) % 1; j = np.clip((.05 - np.minimum(f, 1 - f)) / .05, 0, 1); lev = np.random.default_rng(8).random(16)[b]
    hole = np.zeros((n, n)); r = np.random.default_rng(9)
    for i in range(420): hole[r.integers(n), r.integers(n)] = r.uniform(3, 14)
    hole = np.clip(blur(hole, 1.3) * 3, 0, 1); g = noise(n, 40, 31, 4, .6)
    col = .74 + (lev - .5) * .03 - j * .03 + (noise(n, 3, 33) - .5) * .05 - hole * .16 + (g - .5) * .03; save("soffit", np.stack([col, col * .995, col * .975], -1), np.ones((n, n)) * .85, lev * .10 + j * .10 + (g - .5) * .10 - hole * .4, 6.0)


def rib(n=256):
    """Ribbed rubber mat, ribs along x. 0.06 m per repeat: 10 ribs."""
    y, x = np.mgrid[0:n, 0:n] / n; w = np.abs(((y * 10) % 1) - .5) * 2; h = np.clip((w - .25) / .35, 0, 1); dust = noise(n, 8, 41); col = .30 + h * .10 + (1 - h) * dust * .22; save("rib", grey(col), .7 + (1 - h) * .2, h, 5.0)


def foil(n=512):
    """Crumpled aluminium heat wrap for the exhaust. 0.35 m per repeat."""
    a = np.abs(noise(n, 7, 51, 5, .62) - .5) * 2; b = np.abs(noise(n, 11, 52, 4, .6) - .5) * 2; h = np.minimum(a, b * 1.1); h = h ** .7; y = np.mgrid[0:n, 0:n][0] / n; seam = np.clip((.02 - np.abs(((y * 4) % 1) - .5)) / .02, 0, 1)
    save("foil", grey(.74 + h * .14 - seam * .2), .30 + (1 - h) * .22, h - seam * .5, 14.0)


def foam(n=512):
    """Pyramid sound foam, 0.2 m per repeat: 4 x 4."""
    y, x = np.mgrid[0:n, 0:n] / n; u = np.abs(((x * 4) % 1) - .5) * 2; v = np.abs(((y * 4) % 1) - .5) * 2; h = 1 - np.maximum(u, v); save("foam", grey(.20 + h * .30 + (noise(n, 90, 61, 2) - .5) * .10), np.ones((n, n)), h, 26.0)


def wear(n=512):
    """r = where the paint chips first, g = finger smudges, b = dust."""
    a = noise(n, 26, 71, 4, .7); a = np.argsort(np.argsort(a.ravel())).reshape(n, n) / n ** 2; b = noise(n, 6, 72, 5, .55); c = noise(n, 40, 73, 3, .7)
    Image.fromarray((np.stack([a, b, c], -1) * 255).round().astype(np.uint8)).save(f"{OUT}/wear.png", optimize=True)


# ------------------------------------------------------------------ one picture with all layers under each other, read by Godot as a texture array
ARRAY = '[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://assets/plant/%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=1\nslices/vertical=%d\n'
FLAT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/plant/%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=%s\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/normal_map=2\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nroughness/mode=0\nroughness/src_normal=""\nprocess/fix_alpha_border=false\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=false\nprocess/hdr_as_srgb=false\nprocess/hdr_clamp_exposure=false\nprocess/size_limit=0\ndetect_3d/compress_to=0\n'

def strips(n=1024):
    import re
    s = open(os.path.join(HERE, "..", "systems", "room", "materials.gd")).read(); names = re.findall(r'"(\w+)"', re.search(r"const LAYERS := \[(.*?)\]", s).group(1)); A, N = [], []
    for k in names:
        d = TMP if os.path.exists(f"{TMP}/{k}_a.png") else os.path.join(HERE, "..", "assets", "tower"); A.append(np.array(Image.open(f"{d}/{k}_a.png").convert("RGBA").resize((n, n), Image.LANCZOS)))
        q = np.array(Image.open(f"{d}/{k}_n.png").convert("RGB").resize((n, n), Image.LANCZOS)); z = np.zeros((n, n, 4), np.uint8); z[..., 1] = q[..., 1]; z[..., 3] = q[..., 0]; N.append(z)      # x in alpha, y in green: survives the compression best
    for f, l in (("layers_a.png", A), ("layers_n.png", N)): Image.fromarray(np.concatenate(l), "RGBA").save(f"{OUT}/{f}", compress_level=5); open(f"{OUT}/{f}.import", "w").write(ARRAY % (f, len(names)))
    for f in ("wear.png", "atlas.png"): open(f"{OUT}/{f}.import", "w").write(FLAT % (f, "true" if f == "atlas.png" else "false"))

if __name__ == "__main__":
    for fn in (tile, perf, block, soffit, rib, foil, foam, wear): fn()
    strips(); print({f: os.path.getsize(f"{OUT}/{f}") // 1024 for f in os.listdir(OUT) if f.endswith(".png")})
