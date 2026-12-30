"""Photographed materials (Poly Haven and ambientCG, both CC0, see CREDITS.md) made ready for the game: assets/photo/<name>_a.webp and <name>_n.webp.
Run: python3 -I tools/make_photo.py FOLDER [name ...]    FOLDER holds the originals, which stay out of git: FOLDER/raw/<source>/<map>_<res>.jpg (Poly Haven), FOLDER/acg/<source>_<res>-JPG/*.jpg (ambientCG).
What happens to a photo:
  - blotches wider than a part of the tile are levelled, otherwise the eye finds the same blotch again in every copy
  - brightness, contrast and colour are set by numbers, so the light in the game decides how a thing looks and not the light on the day of the photo
  - normals are straightened (no tilt over the whole tile) and set to a measured strength
Ground (kind "ground"): rgb = colour divided by its own mean, stored so that the mean is GREY; a = height 0..1. The shaders multiply it onto their own colours (world/photo.gdshaderinc).
Rooms (kind "room"): rgb = colour with the mean of the map it replaces, a = roughness, as tower/surf.gdshaderinc wants it. Tiles cover SIZE metres."""
import os, sys, glob
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); OUT = os.path.join(ROOT, "assets", "photo")
GREY = 0.2159            # 128 in sRGB: bright enough for a stone or a straw four times lighter than the ground around it
# name: source, metres of one tile, pixels, kind, then what to do:
#   level  waves longer than this part of the tile are flattened (0 = leave), keep  how much of them stays
#   spread relative brightness contrast (rms), 0 = as photographed;  chroma  how much of the photo's own colour differences stays
#   mean   linear rgb of the result (rooms), rough (mean, rms), slope  rms of the normal map, turn  quarter turns, crop  part of the photo (x0, y0, x1, y1), made to tile again
R = {
    # ---- ground
    "turf": dict(src="Grass004", size=1.4, px=2048, kind="ground", level=.25, keep=.35, spread=.42, chroma=.85, slope=.42),
    "straw": dict(src="sparse_grass", size=2.0, px=1024, kind="ground", level=.3, keep=.4, spread=.45, chroma=.7, slope=.35),
    "meadow": dict(src="rocky_terrain_02", size=90.0, px=2048, kind="ground", level=.2, keep=.35, spread=.26, chroma=.55, top=2.4, stones=True, normal=False),
    "verge": dict(src="aerial_grass_rock", size=15.0, px=1024, kind="ground", level=.3, keep=.5, spread=.34, chroma=.55, normal=False),
    "apron": dict(src="brushed_concrete_2", size=2.5, px=2048, kind="ground", level=.3, keep=.55, spread=.13, chroma=.5, slope=.085),
    "stain": dict(src="concrete_floor_damaged_01", size=5.0, px=1024, kind="ground", level=0, spread=.17, chroma=.35, normal=False),
    "tar": dict(src="asphalt_04", size=4.04, px=2048, kind="ground", level=.3, keep=.4, spread=.20, chroma=.3, slope=.22),
    "tar_dark": dict(src="asphalt_pit_lane", size=2.0, px=2048, kind="ground", level=.3, keep=.4, spread=.30, chroma=.25, slope=.30),
    "tar_old": dict(src="asphalt_02", size=3.0, px=1024, kind="ground", level=.3, keep=.4, spread=.30, chroma=.25, slope=.30),
    "tar_air": dict(src="aerial_asphalt_01", size=30.0, px=2048, kind="ground", level=.3, keep=.6, spread=.17, chroma=.25, normal=False),
    "gravel": dict(src="gravel_floor_02", size=2.0, px=1024, kind="ground", level=.3, keep=.3, spread=.34, chroma=.8, slope=.45),
    # ---- buildings outside
    "felt_roof": dict(src="bitumen", size=19.0, px=1024, kind="ground", level=0, spread=.16, chroma=.4, slope=.05),
    "zinc": dict(src="CorrugatedSteel005", size=2.4, px=1024, kind="ground", level=.6, keep=.7, spread=.10, chroma=.4, normal=False),
    "cast": dict(src="concrete_wall_008", size=2.71, px=1024, kind="ground", level=.4, keep=.6, spread=.13, chroma=.4, slope=.10),
    "bark": dict(src="bark_brown_02", size=1.0, px=1024, kind="ground", level=.35, keep=.4, spread=.42, chroma=.4, slope=.45),
    # ---- rooms
    "oak": dict(src="oak_veneer_01", size=1.83, px=2048, kind="room", turn=1, level=.45, keep=.6, spread=.17, chroma=1.0, mean=(.449, .275, .136), rough=(.45, .045), slope=.035),
    "walnut": dict(src="walnut_veneer_02", size=1.0, px=1024, kind="room", level=.5, keep=.6, spread=.26, chroma=1.0, mean=(.215, .118, .066), rough=(.42, .05), slope=.04),
    "loop": dict(src="dirty_carpet", size=.6, px=2048, kind="room", level=.2, keep=.25, spread=.40, chroma=.10, mean=(.376, .370, .360), rough=(.93, .03), slope=.36),
    "render": dict(src="painted_plaster_wall", size=2.0, px=1024, kind="room", level=.3, keep=.5, spread=.045, chroma=.3, mean=(.842, .840, .831), rough=(.83, .045), slope=.055),
    "nappa": dict(src="leather_white", size=.3, px=1024, kind="room", level=.2, keep=.3, spread=.12, chroma=.2, mean=(.641, .641, .641), rough=(.50, .06), slope=.11),
    "saddle": dict(src="fabric_leather_02", size=.27, px=1024, kind="room", crop=(.42, .10, .96, .64), level=.4, keep=.6, spread=.11, chroma=.25, mean=(.641, .641, .641), rough=(.47, .07), slope=.10),
    "tweed": dict(src="poly_wool_herringbone", size=.27, px=1024, kind="room", level=.25, keep=.3, spread=.27, chroma=.5, mean=(.512, .512, .512), rough=(.91, .03), slope=.17),
    "wool": dict(src="caban", size=.27, px=1024, kind="room", level=.25, keep=.4, spread=.17, chroma=.25, mean=(.485, .482, .476), rough=(.94, .02), slope=.12),
    "rubber": dict(src="Rubber004", size=.75, px=1024, kind="room", level=.25, keep=.4, spread=.11, chroma=.25, mean=(.71, .71, .71), rough=(.80, .05), slope=.07),
    "brushed": dict(src="Metal009", size=.45, px=1024, kind="room", level=.5, keep=.7, spread=.05, chroma=.3, mean=(.845, .849, .856), rough=(.33, .05), slope=.02),
    "coated": dict(src="painted_concrete_02", size=4.0, px=1024, kind="room", level=.5, keep=.7, spread=.055, chroma=.4, mean=(.701, .701, .692), rough=(.29, .06), slope=.02),
    "tread": dict(src="metal_plate", size=.5, px=1024, kind="room", level=.4, keep=.4, spread=.22, chroma=.25, mean=(.353, .353, .353), rough=(.58, .09), slope=.28),
    "galva": dict(src="CorrugatedSteel005", size=2.4, px=1024, kind="room", level=.6, keep=.7, spread=.07, chroma=.3, mean=(.784, .784, .784), rough=(.50, .07), slope=.012),
}
IMPORT = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/photo/%s"\n\n[params]\n\ncompress/mode=2\ncompress/normal_map=%d\nmipmaps/generate=true\ndetect_3d/compress_to=0\n'

def lin(a): return np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4).astype(np.float32)
def srgb(a): a = np.clip(a, 0, 1); return np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055)
def lum(a): return a @ np.array([.2126, .7152, .0722], np.float32)

def soft(a, s):
    """Gaussian blur in pixels, wrapped round the edges."""
    n, m = a.shape[:2]; fv = np.fft.fftfreq(n)[:, None]; fu = np.fft.rfftfreq(m)[None, :]; g = np.exp(-2 * (np.pi * s) ** 2 * (fu * fu + fv * fv)).astype(np.float32)
    if a.ndim == 2: return np.fft.irfft2(np.fft.rfft2(a) * g, s=(n, m)).astype(np.float32)
    return np.stack([soft(a[..., i], s) for i in range(a.shape[2])], -1)

def find(base, src, kind):
    names = {"color": ("diff", "Color"), "normal": ("nor_gl", "NormalGL"), "rough": ("rough", "Roughness"), "height": ("disp", "Displacement"), "ao": ("ao", "AmbientOcclusion")}[kind]
    hit = glob.glob(os.path.join(base, "raw", src, names[0] + "_*.jpg")) + glob.glob(os.path.join(base, "acg", src + "_*-JPG", "*_%s.jpg" % names[1]))
    return max(hit, key=os.path.getsize) if hit else None

def read(path, px, d, grey=False):
    im = Image.open(path); im = im.convert("L" if grey else "RGB") if im.mode not in ("I;16", "I") else im
    if im.mode != "L" and grey: im = Image.fromarray((np.asarray(im, np.float32) / 256).astype(np.uint8))
    w, h = im.size
    if "crop" in d: c = d["crop"]; im = im.crop((int(c[0] * w), int(c[1] * h), int(c[2] * w), int(c[3] * h)))
    a = np.asarray(im.resize((px, px), Image.LANCZOS), np.float32) / 255
    if "crop" in d: a = seamless(a)
    return np.rot90(a, d.get("turn", 0)).copy()

def seamless(a):
    """A piece cut out of a photo tiles again: its edges are crossfaded with a copy shifted by half."""
    n = a.shape[0]; x = np.abs(np.linspace(-1, 1, n, dtype=np.float32)); w = np.clip((np.maximum(x[:, None], x[None, :]) - .62) / .30, 0, 1); w = w * w * (3 - 2 * w)
    if a.ndim == 3: w = w[..., None]
    b = np.roll(a, (n // 2, n // 2), (0, 1)); k = np.sqrt((1 - w) ** 2 + w ** 2); m = a.mean((0, 1)); return m + ((a - m) * (1 - w) + (b - m) * w) / k

def no_stones(c):
    """The meadow was photographed among rocks: they are covered with grass from elsewhere in the same picture."""
    blue = c[..., 2] / np.maximum(c[..., 1], 1e-3); g = np.percentile(blue, 35); m = ((blue > g * 2.0) | (c[..., 0] > c[..., 1] * 1.12)).astype(np.float32); m = np.clip(soft(m, 3) * 4, 0, 1); m = np.clip(soft(m, 3) * 2.0, 0, 1); print("   stones cover %.2f, blue to green %.3f" % (m.mean(), g))
    acc = c * (1 - m)[..., None]; w = 1 - m; n = c.shape[0]; rng = np.random.default_rng(3)
    for _ in range(24):
        s = tuple(rng.integers(n // 9, n, 2)); k = np.roll(1 - m, s, (0, 1)) * np.clip(1 - w, 0, 1); acc += np.roll(c, s, (0, 1)) * k[..., None]; w = w + k
        if w.min() > .97: break
    return acc / np.maximum(w, 1e-3)[..., None]

def build(name, base):
    d = R[name]; px = d["px"]; src = d["src"]; c = lin(read(find(base, src, "color"), px, d)); ao = find(base, src, "ao")
    if d.get("stones"): c = no_stones(c)
    if d["level"] > 0:
        s = d["level"] * px / 2.6; lo = soft(c, s); c = c * ((c.mean((0, 1)) / np.maximum(lo, 1e-3)) ** (1 - d["keep"]))
    L = lum(c); m = c.mean((0, 1)); tone = c / np.maximum(m, 1e-4); t = lum(c) / L.mean()                    # tone: each colour against its own mean
    tone = t[..., None] * (1 + (tone / np.maximum(t, 1e-3)[..., None] - 1) * d["chroma"])
    if d["spread"] > 0: tone = np.maximum(tone, .02) ** float(np.clip(d["spread"] / max(t.std(), 1e-4), .25, 2.6))
    if "top" in d: tone = np.minimum(tone, d["top"])
    tone /= tone.mean((0, 1)); mean = np.array(d.get("mean", (GREY,) * 3), np.float32); col = np.clip(tone * mean, 0, 1); col *= mean / col.mean((0, 1))
    if d["kind"] == "ground":
        hp = find(base, src, "height"); h = read(hp, px, d, True) if hp else L; h = h - soft(h, px * .2); a, b = np.percentile(h, [1, 99]); al = np.clip((h - a) / max(b - a, 1e-4), 0, 1)
    else:
        r = read(find(base, src, "rough"), px, d, True); r = r - soft(r, px * .3) * .6; r = (r - r.mean()) / max(r.std(), 1e-4); al = np.clip(d["rough"][0] + np.clip(r, -3, 3) * d["rough"][1], .05, 1)
    save(name + "_a", np.concatenate([srgb(col), al[..., None]], -1), 0); out = "%-9s %5.2f m %4d px  mean %s spread %.3f alpha %.2f+-%.2f" % (name, d["size"], px, col.mean((0, 1)).round(3), lum(col).std() / lum(col).mean(), al.mean(), al.std())
    if d.get("normal", True):
        n = read(find(base, src, "normal"), px, d) * 2 - 1; q = n[..., :2] / np.maximum(n[..., 2:3], .15)
        if d.get("turn", 0) % 4 == 1: q = np.stack([-q[..., 1], q[..., 0]], -1)
        q -= soft(q, px * .12); was = float(np.sqrt((q ** 2).sum(-1).mean())); q *= d["slope"] / max(was, 1e-5); q = q / np.sqrt(1 + (q ** 2).sum(-1, keepdims=True)); save(name + "_n", np.concatenate([q * .5 + .5, np.ones(q.shape[:2] + (1,), np.float32)], -1), 1); out += "  slope %.3f (photo %.3f)" % (d["slope"], was)
    print(out, flush=True)

def pick(base, src):
    """The single leaves of a leaf sheet: colour, opacity and normals, cut out."""
    from scipy import ndimage as nd
    f = lambda k: glob.glob(os.path.join(base, "acg", src + "_2K-JPG", "*_%s.jpg" % k))[0]
    c = Image.open(f("Color")).convert("RGB"); o = Image.open(f("Opacity")).convert("L"); n = Image.open(f("NormalGL")).convert("RGB"); lab, _ = nd.label(np.asarray(o) > 128); out = []
    for b in nd.find_objects(lab):
        if b[0].stop - b[0].start < 300: continue
        box = (b[1].start - 4, b[0].start - 4, b[1].stop + 4, b[0].stop + 4); out.append((c.crop(box), o.crop(box), n.crop(box)))
    return out

def leaves(base):
    """Sixteen decimetres of branch end four times over, hung with photographed leaves: the cards of the near trees (airfield/leaf_tree.gdshader)."""
    from PIL import ImageDraw, ImageEnhance, ImageFilter
    kinds = [pick(base, "LeafSet009"), pick(base, "LeafSet010")]; rng = np.random.default_rng(12); N = 1024; sheet = Image.new("RGBA", (2 * N, 2 * N))
    for cell in range(4):
        im = Image.new("RGBA", (N, N)); d = ImageDraw.Draw(im); set_ = kinds[cell // 2]; ends = []
        def twig(x, y, a, w, steps, sub):
            for k in range(steps):
                nx, ny = x + np.cos(a) * 30, y + np.sin(a) * 30
                if np.hypot(nx - N / 2, ny - N / 2) > N * .47: break
                d.line((x, y, nx, ny), fill=(74, 58, 40, 255), width=max(2, int(w))); a += rng.uniform(-.3, .3); w *= .90; x, y = nx, ny
                if sub and k > 0 and rng.random() < .75: twig(x, y, a + rng.choice([-1, 1]) * rng.uniform(.5, 1.1), w * .6, rng.integers(2, 6), False)
                if not sub or k > 1: ends.extend((x, y, a + rng.uniform(-1.2, 1.2)) for _ in range(2 + (not sub)))
        for b in range(8): twig(N / 2, N / 2, b * 2.4 + rng.uniform(-.3, .3), 9.0, 15, True)       # twigs spread from the middle
        rng.shuffle(ends); m = len(ends)
        for i, (x, y, a) in enumerate(ends):
            c, o, _ = set_[rng.integers(len(set_))]; h = rng.uniform(52, 84); w = h * c.width / c.height * rng.uniform(.7, 1.0); deep = i / m      # the last ones hang in front
            leaf = ImageEnhance.Brightness(c.resize((int(w), int(h)), Image.LANCZOS)).enhance(.36 + .72 * deep + rng.uniform(-.12, .12)); leaf.putalpha(o.resize((int(w), int(h)), Image.LANCZOS))
            leaf = leaf.rotate(-np.degrees(a) - 90 + 180 * (rng.random() < .15), expand=True, resample=Image.BICUBIC); at = (int(np.clip(x + np.cos(a) * h * .4 - leaf.width / 2, 0, N - leaf.width)), int(np.clip(y + np.sin(a) * h * .4 - leaf.height / 2, 0, N - leaf.height)))
            dark = Image.new("RGBA", leaf.size, (14, 22, 6, 0)); dark.putalpha(leaf.getchannel("A").filter(ImageFilter.GaussianBlur(4)).point(lambda v: int(v * .5))); keep = im.getchannel("A"); im.alpha_composite(dark, (min(at[0] + 3, N - leaf.width), min(at[1] + 5, N - leaf.height))); im.putalpha(keep); im.alpha_composite(leaf, at)
        sheet.paste(im, ((cell % 2) * N, (cell // 2) * N))
    a = np.asarray(sheet.resize((1024, 1024), Image.LANCZOS), np.float32) / 255; k = a[..., 3:4]; fill = soft(a[..., :3] * k, 6) / np.maximum(soft(k[..., 0], 6)[..., None], 1e-3)       # colour runs on under the clear parts, or the edges would turn black far away
    save("leaves_a", np.concatenate([a[..., :3] * k + fill * (1 - k), k], -1), 0); print("leaves     cards covered %.2f" % (k > .4).mean())

def houseplant(base):
    """One leaf of the sheet pulled out to a full rectangle, stalk at u = 0: the models of the indoor plants bring the outline (tools/make_interior.py leafy)."""
    c, o, n = min(pick(base, "LeafSet009"), key=lambda q: (np.asarray(q[1].resize((64, 64)), np.float32)[14:50, 16:48] < 200).sum() + .05 * np.asarray(q[0].convert("L").resize((64, 64)), np.float32)[14:50, 16:48].std()); W, H = 1024, 512; A = np.asarray(o.rotate(-90, expand=True).resize((W, H), Image.LANCZOS), np.float32) / 255; out = []
    from scipy import ndimage as nd
    on = A > .5; top = np.array([np.argmax(on[:, x]) if on[:, x].any() else H // 2 for x in range(W)], np.float32); bot = np.array([H - np.argmax(on[::-1, x]) if on[:, x].any() else H // 2 for x in range(W)], np.float32)
    top = nd.gaussian_filter1d(top, 8) + 22; bot = nd.gaussian_filter1d(bot, 8) - 22; x0, x1 = 70, W - 90; X = np.linspace(x0, x1, W)[None, :].repeat(H, 0); t = np.linspace(0, 1, H)[:, None]; Y = np.interp(X[0], np.arange(W), top)[None, :] * (1 - t) + np.interp(X[0], np.arange(W), bot)[None, :] * t
    for im in (c, n):
        a = np.asarray(im.rotate(-90, expand=True).resize((W, H), Image.LANCZOS), np.float32) / 255; out.append(np.stack([nd.map_coordinates(a[..., i], [Y, X], order=1, mode="nearest") for i in range(3)], -1))
    L = lin(out[0]); m = np.median(L, (0, 1)); k = lum(L)[..., None] / lum(m); L = np.where((k < .35) | (k > 1.8), m, L); L = L * .7 + soft(L, 2) * .3; t = lum(L) / lum(L).mean(); L = L / L.mean((0, 1)); L = t[..., None] * (1 + (L / np.maximum(t, 1e-3)[..., None] - 1) * .7); col = np.clip(L * np.array([.054, .125, .030]), 0, 1); q = out[1][..., :2] * 2 - 1; q = np.stack([q[..., 1], -q[..., 0]], -1); q -= q.mean((0, 1)); q *= .12 / np.sqrt((q ** 2).sum(-1).mean())
    save("houseleaf_a", np.concatenate([srgb(col), np.clip(.40 + (t[..., None] - 1) * .25, .2, .7)], -1), 0); save("houseleaf_n", np.concatenate([q * .5 + .5, np.ones((H, W, 1))], -1), 1); print("houseleaf")

def save(file, a, normal):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), "RGBA" if a.shape[2] == 4 else "RGB"); p = os.path.join(OUT, file + ".webp")
    if normal: im.save(p, lossless=True, quality=60, method=3)
    else: im.save(p, quality=93, alpha_quality=88, method=4, exact=True)
    if not os.path.exists(p + ".import"): open(p + ".import", "w").write(IMPORT % (file + ".webp", 1 if normal else 2))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in (sys.argv[2:] or list(R) + ["leaves", "houseleaf"]): {"leaves": leaves, "houseleaf": houseplant}[name](sys.argv[1]) if name in ("leaves", "houseleaf") else build(name, sys.argv[1])
