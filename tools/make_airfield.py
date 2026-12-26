#!/usr/bin/env python3
"""Generates assets/airfield/: glyphs.png (signed-distance glyph atlas), airfield/af_glyphs.gd (its layout) and noise.png (tileable pavement noise).
Usage: python3 tools/make_airfield.py            Deterministic; needs numpy, scipy, PIL and the Inter font (OFL)."""
import json, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "airfield")
FONT = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"
SS = 8          # supersampling of glyph masks
SPREAD = 10.0   # texels of distance encoded on each side of the outline
W, H = 2048, 1024

atlas = np.zeros((H, W), np.uint8)
layout = {}

def sdf(mask_hi, w, h):
    inside = ndi.distance_transform_edt(mask_hi)
    outside = ndi.distance_transform_edt(~mask_hi)
    d = (inside - outside) / SS
    d = d.reshape(h, SS, w, SS).mean(axis=(1, 3))
    return np.clip(d / SPREAD * 127.0 + 128.0, 0, 255).astype(np.uint8)

# --- FAA runway numerals (AC 150/5340-1): 20 ft wide, 60 ft high, 5 ft uprights, 10 ft bars.
# Drawn at half height with a 5 ft stroke all round, then stretched, which gives exactly that proportion.
def runway_glyph(ch, cw, chh, pad):
    k = 24                                             # pixels per foot
    gw, gh = 20 * k, 30 * k
    im = Image.new("L", (gw, gh), 0); d = ImageDraw.Draw(im); s = 5 * k
    def poly(*p): d.polygon([(x * k, y * k) for x, y in p], fill=255)
    def rect(x0, y0, x1, y1): d.rectangle([x0 * k, y0 * k, x1 * k - 1, y1 * k - 1], fill=255)
    def arc(x0, y0, x1, y1, a0, a1): d.arc([x0 * k, y0 * k, x1 * k - 1, y1 * k - 1], a0, a1, fill=255, width=s)
    if ch == "0":
        arc(0, 0, 20, 20, 180, 360); arc(0, 10, 20, 30, 0, 180); rect(0, 10, 5, 20); rect(15, 10, 20, 20)
    elif ch == "1":
        rect(8.5, 0, 13.5, 30); poly((8.6, 0), (8.6, 7), (3.5, 10), (3.5, 5))
    elif ch == "2":
        arc(0, 0, 20, 18, 180, 360); arc(0, 0, 20, 18, 0, 38); rect(0, 8.4, 5, 10)
        poly((18.6, 13.4), (13.0, 11.2), (0, 25.2), (0, 30), (4.6, 30)); rect(0, 25, 20, 30)
    elif ch == "3":
        arc(1, 0, 19, 16.5, 190, 360); arc(1, 0, 19, 16.5, 0, 90); arc(0, 11.5, 20, 30, 270, 360); arc(0, 11.5, 20, 30, 0, 172); rect(7, 11.5, 11, 16.5)
    elif ch == "4":
        rect(12, 0, 17, 30); rect(0, 18.5, 20, 23.5); poly((12.2, 0), (0, 18.6), (0, 21), (5.2, 19), (12.2, 8.2))
    elif ch == "5":
        rect(0, 0, 19, 5); rect(0, 0, 5, 16); arc(0, 10.5, 20, 30, 225, 360); arc(0, 10.5, 20, 30, 0, 170)
    elif ch in "69":
        arc(0, 0, 20, 20, 180, 340); rect(0, 10, 5, 20); arc(0, 11, 20, 30, 0, 360)
        if ch == "9": im = im.rotate(180)
    elif ch == "7":
        rect(0, 0, 20, 5); poly((14.6, 4.5), (20, 4.5), (20, 5.6), (9, 30), (3.4, 30))
    elif ch == "8":
        arc(1.2, 0, 18.8, 16.5, 0, 360); arc(0, 11.5, 20, 30, 0, 360)
    elif ch == "L":
        rect(0, 0, 5, 30); rect(0, 25, 19, 30)
    elif ch == "R":
        rect(0, 0, 5, 30); rect(0, 0, 11, 5); rect(0, 12, 11, 17); arc(2, 0, 20, 17, 270, 360); arc(2, 0, 20, 17, 0, 90); poly((7.5, 16.5), (13, 16.5), (20, 30), (14.4, 30))
    elif ch == "C":
        arc(0, 0, 20, 20, 180, 345); arc(0, 10, 20, 30, 15, 180); rect(0, 10, 5, 20)
    iw, ih = (cw - 2 * pad) * SS, (chh - 2 * pad) * SS
    hi = Image.new("L", (cw * SS, chh * SS), 0); hi.paste(im.resize((iw, ih), Image.LANCZOS), (pad * SS, pad * SS))
    return np.array(hi) > 127

def place(key, mask, x, y, w, h, meta):
    atlas[y:y + h, x:x + w] = sdf(mask, w, h)
    layout[key] = {"u": x / W, "v": y / H, "w": w / W, "h": h / H, **meta}

x = 0; pad = 12
for ch in "0123456789LRC":
    cw, chh = 24 * 4 + 2 * pad, 72 * 4 + 2 * pad
    place("rwy_" + ch, runway_glyph(ch, cw, chh, pad), x, 0, cw, chh, {"px": pad / (cw - 2 * pad), "py": pad / (chh - 2 * pad), "adv": 1.0})
    x += cw
y0 = 72 * 4 + 2 * pad
# --- sign legends: Inter Bold, cap height normalised to 1
CAP = 88; pad = 12; row = CAP + 2 * pad + 8; x = 0; y = y0
font = ImageFont.truetype(FONT, 1000); capbox = font.getbbox("H", anchor="ls"); size = int(round(1000 * CAP * SS / -capbox[1]))
font = ImageFont.truetype(FONT, size)
for ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-./&":
    bb = font.getbbox(ch, anchor="ls"); adv = font.getlength(ch) / SS
    gw = int(math.ceil((bb[2] - bb[0]) / SS)); w = gw + 2 * pad; h = row
    if x + w > W: x = 0; y += row
    hi = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(hi).text((pad * SS - bb[0], (pad + CAP) * SS), ch, font=font, fill=255, anchor="ls")
    place(ch, np.array(hi) > 127, x, y, w, h, {"gw": w / CAP, "gh": h / CAP, "ox": (bb[0] / SS - pad) / CAP, "oy": -(h - pad - CAP) / CAP, "adv": adv / CAP})
    x += w
def arrow(ang):
    n = (CAP + 2 * pad) * SS; hi = Image.new("L", (n, row * SS), 0); d = ImageDraw.Draw(hi); c = n / 2; r = CAP * SS / 2
    pts = [(-1, -.17), (.12, -.17), (-.22, -.62), (.16, -.86), (1.0, 0), (.16, .86), (-.22, .62), (.12, .17), (-1, .17)]
    a = math.radians(ang); d.polygon([(c + r * (px * math.cos(a) + py * math.sin(a)), c - r * (px * math.sin(a) - py * math.cos(a))) for px, py in pts], fill=255)
    return np.array(hi) > 127
for name, ang in [(">", 0), ("^", 90), ("<", 180), ("}", 45), ("{", 135), (")", 22), ("(", 158), ("]", -45), ("[", 225)]:
    w = CAP + 2 * pad
    if x + w > W: x = 0; y += row
    place(name, arrow(ang), x, y, w, row, {"gw": w / CAP, "gh": row / CAP, "ox": -pad / CAP + .04, "oy": -(row - pad - CAP) / CAP, "adv": 1.08}); x += w
print("atlas used height", y + row, "of", H)
Image.fromarray(atlas, "L").save(os.path.join(OUT, "glyphs.png"), optimize=True)
rnd = {k: {a: round(b, 5) for a, b in v.items()} for k, v in layout.items()}
with open(os.path.join(OUT, "..", "..", "airfield", "af_glyphs.gd"), "w") as f:
    f.write("class_name AfGlyphs\nextends RefCounted\n## Generated by tools/make_airfield.py: where each glyph sits in assets/airfield/glyphs.png. Do not edit.\nconst G := {\n")
    for k in sorted(rnd): f.write("\t%s: %s,\n" % (json.dumps(k), json.dumps(rnd[k])))
    f.write("}\n")

# --- tileable noise
N = 1024; rng = np.random.default_rng(11)
fy = np.fft.fftfreq(N)[:, None] * N; fx = np.fft.rfftfreq(N)[None, :] * N; f = np.hypot(fx, fy); f[0, 0] = 1
def band(beta, lo, hi):
    spec = np.fft.rfft2(rng.standard_normal((N, N))) * f ** -beta * (f >= lo) * np.exp(-(f / hi) ** 2)
    n = np.fft.irfft2(spec, (N, N)); return n / n.std()
def u8(n, k=0.22): return np.clip((0.5 + n * k) * 255, 0, 255).astype(np.uint8)
R = u8(band(1.55, 2, 300))
blot = band(1.0, 6, 60); G = u8(np.tanh(blot * 1.6) * 1.2)
B = u8(band(0.25, 40, 420), 0.2)
# wandering cracks sealed with tar: random walks, wrapped
hi = Image.new("L", (N * 3, N * 3), 0); d = ImageDraw.Draw(hi)
for i in range(40):
    p = rng.uniform(N, 2 * N, 2); a = rng.uniform(0, 2 * math.pi) if i % 3 else (0 if i % 2 else math.pi / 2)
    pts = [tuple(p)]
    for _ in range(int(rng.uniform(15, 70))):
        a += rng.normal(0, .09); p = p + 7 * np.array([math.cos(a), math.sin(a)]); pts.append(tuple(p))
    for ox in (-N, 0, N):
        for oy in (-N, 0, N): d.line([(q[0] + ox, q[1] + oy) for q in pts], fill=255, width=int(rng.integers(2, 5)))
A = np.array(hi.crop((N, N, 2 * N, 2 * N))).astype(float); A = ndi.gaussian_filter(A, .8, mode="wrap")
Image.fromarray(np.dstack([R, G, B, np.clip(A, 0, 255).astype(np.uint8)]), "RGBA").save(os.path.join(OUT, "noise.png"))
print("ok", os.listdir(OUT))
