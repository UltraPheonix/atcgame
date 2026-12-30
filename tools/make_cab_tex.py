"""Prints and engravings of the cab: the bearings on the window sill with the runways and taxiways in the direction in which they really lie, the ring in the floor,
clock faces, plates and notices. The bearings are worked out from core/airport.gd.   python3 tools/make_cab_tex.py     -> assets/tower/atlas_cab.png
RECT3 (name -> x, y, w, h in pixels) is what tools/make_cab.py asks for."""
import math, os, re
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
W, H = 4096, 2048
T225 = math.tan(math.radians(22.5))
ALL8 = [0, 45, 90, 135, 180, 225, 270, 315]
SILL_D0, SILL_D1, SILL_PX = 7.10, 7.335, 660.0          # the engraved top lies between these distances from the middle; pixels per metre
RING_D0, RING_D1, RING_PX = 5.00, 5.07, 900.0
SH, RH = 160, 63
RECT3 = {}
for i, f in enumerate(ALL8): RECT3["sill%d" % f] = (0, i * (SH + 2), int(2 * SILL_D1 * T225 * SILL_PX), SH); RECT3["ring%d" % f] = (0, 8 * (SH + 2) + i * (RH + 2), int(2 * RING_D1 * T225 * RING_PX), RH)
Y = 8 * (SH + 2) + 2
for i, n in enumerate(("clock_local", "clock_utc")): RECT3[n] = (3880, Y + i * 216, 212, 212)
Y2 = Y + 8 * (RH + 2) + 4
for n, x, w, h in (("fire", 0, 300, 200), ("exits", 304, 420, 200), ("kitchen", 728, 200, 200), ("lock1", 932, 150, 48), ("lock2", 932, 150, 48), ("hut", 1090, 420, 200), ("map", 1514, 400, 200), ("safety", 1918, 150, 200), ("rota", 2072, 280, 200), ("menu", 2356, 140, 200), ("post1", 2500, 150, 200), ("post2", 2654, 150, 200), ("keys", 2808, 300, 60)): RECT3[n] = (x, Y2, w, h)
RECT3["lock2"] = (932, Y2 + 52, 150, 48); RECT3["lock3"] = (932, Y2 + 104, 150, 48)

def world():
    s = open(ROOT + "/core/airport.gd").read(); num = r"(-?[\d.]+)"
    tx, tz = (float(v) for v in re.search(r"TOWER_POS := Vector3\(" + num + r", " + num + r", " + num, s).group(1, 3)); at = {}
    def add(kind, n, x, z): at[(kind, n)] = math.degrees(math.atan2(x - tx, -(z - tz))) % 360
    for n, x, z in re.findall(r'"(\d\d[LR])": \{.*?"thr": Vector3\(' + num + r", " + num.replace("(", "(?:") + r", " + num + r"\)", s): add("rwy", n, float(x), float(z))
    par = {n: float(z) for n, z in re.findall(r'"([ABCK])": \[' + num, re.search(r"const PARALLELS.*", s).group(0))}
    pair = {n: float(z) for n, z in re.findall(r'"(\d\d[LR]/\d\d[LR])": \{"z": ' + num, s)}
    for n, rx, p in re.findall(r'"([AC]\d)": \{"rx": ' + num + r'.*?"pair": "([^"]+)"', s): add("exit", n, float(rx), pair[p])
    for n, x in re.findall(r'"([A-Z])": ' + num, re.search(r"const CONNECTORS.*", s).group(0)): add("taxi", n, float(x), (par["B"] + par["A"]) / 2)
    for n, x in re.findall(r'"([A-Z])": ' + num, re.search(r"const CROSSINGS.*", s).group(0)): add("taxi", n, float(x), (par["A"] + par["C"]) / 2)
    for n, e, nn in re.findall(r'"([A-Z]{5})": Vector2\(' + num + r", " + num + r"\)", s): at[("fix", n)] = math.degrees(math.atan2(float(e), float(nn))) % 360
    for n, x, z in (("GATES 1-13", -300, 50), ("GATES 14-21", 440, 50), ("REMOTE 31-38", 916, 40), ("CARGO", -1180, 52), ("LIGHT AIRCRAFT", 1278, 0)): add("place", n, x, z)
    return at

def draw():
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    import numpy as np
    rng = np.random.default_rng(4); im = Image.new("RGB", (W, H), (60, 61, 62)); d = ImageDraw.Draw(im)
    B = lambda s: ImageFont.truetype(ROOT + "/assets/fonts/B612-Bold.ttf", s); N = lambda s: ImageFont.truetype(ROOT + "/assets/fonts/B612-Regular.ttf", s)
    def brushed(r, base, amp):
        x, y, w, h = r; a = rng.normal(0, 1, (h, w)); k = np.ones(61) / 61; a = np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 1, a) * 7.8 * amp; q = np.clip(np.array(base)[None, None] + a[..., None], 0, 255).astype(np.uint8); im.paste(Image.fromarray(q), (x, y))
    IV, BR, DIM = (232, 226, 210), (226, 178, 96), (168, 166, 158); at = world()
    # ---- the window sill
    for f in ALL8:
        x0, y0, w, h = r = RECT3["sill%d" % f]; brushed(r, (54, 56, 58), 5); dm = (SILL_D0 + SILL_D1) / 2; half = w / 2
        px = lambda deg: x0 + half + dm * math.tan(math.radians((deg - f + 180) % 360 - 180)) * SILL_PX
        d.line((x0, y0 + 5, x0 + w, y0 + 5), IV, 2); d.line((x0, y0 + h - 8, x0 + w, y0 + h - 8), BR, 3)
        for k in range(-23, 24):
            q = px(f + k); deg = (f + k) % 360; L = 34 if deg % 10 == 0 else 23 if deg % 5 == 0 else 13
            if x0 + 4 < q < x0 + w - 4: d.line((q, y0 + 6, q, y0 + 6 + L), IV, 3 if deg % 10 == 0 else 2)
            if deg % 10 == 0 and x0 + 40 < q < x0 + w - 40: d.text((q + 8, y0 + 24), "%03d" % (deg or 360), font=B(25), fill=IV, anchor="ls" if False else "lm")
        rows = [[], []]; todo = sorted((k for k in at if abs((at[k] - f + 180) % 360 - 180) < 22.5), key=lambda k: ("rwy", "taxi", "exit", "place", "fix").index(k[0]))
        for kind, n in todo:
            if kind in ("exit", "taxi") and any(abs((at[(kind, n)] - v + 180) % 360 - 180) < 1.1 for (k2, _), v in at.items() if k2 == "rwy"): continue
            fo, c = {"rwy": (B(44), BR), "taxi": (B(32), IV), "exit": (B(32), IV), "place": (B(23), DIM), "fix": (N(23), DIM)}[kind]; t = ("RWY " if kind == "rwy" else "") + n; tw = d.textlength(t, font=fo); q = min(max(px(at[(kind, n)]), x0 + tw / 2 + 12), x0 + w - tw / 2 - 12)
            for i, row in enumerate(rows):
                if all(q + tw / 2 + 12 < a or q - tw / 2 - 12 > b for a, b in row):
                    row.append((q - tw / 2, q + tw / 2)); yy = y0 + (80, 122)[i]; z = px(at[(kind, n)]); d.text((q, yy), t, font=fo, fill=c, anchor="mm")
                    d.polygon([(z - 7, y0 + 57), (z + 7, y0 + 57), (z, y0 + 44)], fill=c)
                    if i: d.line((z, y0 + 57, z, y0 + 98), c, 2) if all(not (a < z < b) for a, b in rows[0]) else None
                    break
    # ---- the ring in the floor
    for f in ALL8:
        x0, y0, w, h = r = RECT3["ring%d" % f]; brushed(r, (176, 168, 150), 10); dm = (RING_D0 + RING_D1) / 2; INK = (38, 36, 34)
        for k in range(-23, 24):
            q = x0 + w / 2 + dm * math.tan(math.radians(k)) * RING_PX; deg = (f + k) % 360
            if not x0 + 3 < q < x0 + w - 3: continue
            L = 26 if deg % 10 == 0 else 18 if deg % 5 == 0 else 9; d.line((q, y0 + h, q, y0 + h - L), INK, 5 if deg % 10 == 0 else 3); d.line((q, y0, q, y0 + L // 2), INK, 5 if deg % 10 == 0 else 3)
            if deg % 10 == 0 and x0 + 60 < q < x0 + w - 60: d.text((q + 12, y0 + 32), {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}.get(deg, "%02d" % (deg // 10)), font=B(36), fill=INK, anchor="lm")
    # ---- clocks
    for n, t in (("clock_local", "LOCAL"), ("clock_utc", "UTC")):
        x, y, w, h = RECT3[n]; cx, cy = x + w / 2, y + h / 2; d.rectangle((x, y, x + w - 1, y + h - 1), (238, 235, 226))
        for i in range(60):
            a = math.radians(6 * i); r0, r1 = (82, 98) if i % 5 == 0 else (92, 98); d.line((cx + r0 * math.sin(a), cy - r0 * math.cos(a), cx + r1 * math.sin(a), cy - r1 * math.cos(a)), (28, 30, 32), 5 if i % 5 == 0 else 2)
        for i in range(1, 13): a = math.radians(30 * i); d.text((cx + 67 * math.sin(a), cy - 67 * math.cos(a)), str(i if n == "clock_local" else i), font=B(20), fill=(28, 30, 32), anchor="mm")
        d.text((cx, cy + 32), t, font=B(17), fill=(150, 44, 30) if t == "UTC" else (30, 74, 92), anchor="mm")
    # ---- plates and notices
    def sheet(n, bg, lines, frame=None):
        x, y, w, h = RECT3[n]; d.rectangle((x, y, x + w - 1, y + h - 1), bg)
        if frame: d.rectangle((x + 5, y + 5, x + w - 6, y + h - 6), outline=frame, width=3)
        for tx, ty, t, fo, c, a in lines: d.text((x + tx, y + ty), t, font=fo, fill=c, anchor=a)
    WH, BK, RED, GR, PT = (246, 244, 238), (34, 36, 38), (184, 28, 24), (20, 110, 70), (24, 84, 100)
    sheet("fire", RED, [(150, 46, "FIRE POINT", B(40), WH, "mm"), (150, 100, "Lift, bell, stairs", N(26), WH, "mm"), (150, 134, "Never the lift", B(26), WH, "mm"), (150, 170, "Emergency 2222", N(26), WH, "mm")], WH)
    sheet("exits", GR, [(210, 60, "TOWER CAB", B(48), WH, "mm"), (210, 120, "Floor 12   91 steps up", N(30), WH, "mm"), (210, 162, "80 metres above the apron", N(26), WH, "mm")], WH)
    sheet("kitchen", (240, 226, 190), [(100, 26, "KITCHEN", B(22), RED, "mm")] + [(14, 58 + i * 27, t, N(17), BK, "lm") for i, t in enumerate(("1 Wash your own cup", "2 Last one makes new", "3 No soup near desks", "4 Friday: cake", "5 The cactus drinks too"))])
    for n, t in (("lock1", "MORNING"), ("lock2", "EVENING"), ("lock3", "NIGHT")): sheet(n, (232, 230, 222), [(75, 24, t, B(22), BK, "mm")])
    sheet("hut", (236, 224, 196), [(210, 40, "Halden Bay 1948", B(30), (90, 60, 36), "mm"), (210, 176, "The first tower was a hut", N(22), (90, 60, 36), "mm")]); x, y, w, h = RECT3["hut"]; d.rectangle((x + 90, y + 62, x + 330, y + 156), (196, 180, 146)); d.polygon([(x + 140, y + 104), (x + 280, y + 104), (x + 268, y + 84), (x + 152, y + 84)], (110, 84, 60)); d.rectangle((x + 152, y + 104, x + 268, y + 140), (140, 112, 80)); d.rectangle((x + 166, y + 112, x + 196, y + 128), (60, 60, 56)); d.line((x + 300, y + 146, x + 300, y + 72), (70, 60, 50), 3); d.polygon([(x + 300, y + 74), (x + 322, y + 80), (x + 300, y + 88)], (170, 60, 40)); d.line((x + 90, y + 142, x + 330, y + 142), (90, 80, 60), 3)
    x, y, w, h = RECT3["map"]; d.rectangle((x, y, x + w - 1, y + h - 1), (214, 226, 222)); k = lambda X, Z: (x + w / 2 + X * .102, y + 40 + (Z + 900) * .13)
    d.rectangle((*k(-1850, -900), *k(1850, 180)), (190, 208, 172))
    for X0, X1, Z in ((-1700, 1700, -400), (-1400, 1600, -800)): d.line((*k(X0, Z), *k(X1, Z)), (62, 64, 68), 8); d.line((*k(X0, Z), *k(X1, Z)), (240, 240, 240), 1)
    for X0, X1, Z in ((-1660, 1660, -220), (-1200, 1200, -145), (-1500, 1560, -600)): d.line((*k(X0, Z), *k(X1, Z)), (140, 142, 146), 3)
    for X in (-1660, -1300, -700, -100, 100, 700, 1300, 1660): d.line((*k(X, -400), *k(X, -220)), (140, 142, 146), 3)
    d.rectangle((*k(-625, 62), *k(635, 150)), (150, 120, 90)); d.text((x + 12, y + 20), "HALDEN BAY INTERNATIONAL  KHDB", font=B(17), fill=BK, anchor="lm")
    sheet("safety", (246, 214, 60), [(75, 40, "!", B(62), BK, "mm"), (75, 98, "LASER", B(24), BK, "mm"), (75, 128, "Look away,", N(19), BK, "mm"), (75, 152, "report it", N(19), BK, "mm")], BK)
    sheet("rota", WH, [(140, 24, "WHO WORKS", B(22), PT, "mm")] + [(16, 58 + i * 28, t, N(18), BK, "lm") for i, t in enumerate(("Mon  Early  A", "Tue  Early  B", "Wed  Late   A", "Thu  Late   C", "Fri  Night  B"))]); x, y, w, h = RECT3["rota"]; [d.rectangle((x + 150 + 22 * j, y + 48 + 28 * i, x + 168 + 22 * j, y + 66 + 28 * i), ((90, 150, 170), (226, 178, 96), (180, 190, 190))[(i + j) % 3]) for i in range(5) for j in range(5)]
    sheet("menu", (52, 60, 58), [(70, 26, "TODAY", B(22), (240, 236, 220), "mm")] + [(70, 62 + i * 30, t, N(18), (240, 236, 220), "mm") for i, t in enumerate(("Pea soup", "Fish pie", "Rice, beans", "Apple cake"))])
    sheet("post1", PT, [(75, 150, "LISTEN", B(28), WH, "mm"), (75, 178, "then speak", N(18), WH, "mm")]); x, y, w, h = RECT3["post1"]; [d.arc((x + 75 - q, y + 74 - q, x + 75 + q, y + 74 + q), -50, 50, WH, 5) for q in (18, 32, 46)]
    sheet("post2", (222, 122, 62), [(75, 150, "BIRDS", B(28), WH, "mm"), (75, 178, "tell Ground", N(18), WH, "mm")]); x, y, w, h = RECT3["post2"]; [d.line([(x + a - 22, y + b - 12), (x + a - 8, y + b - 18), (x + a, y + b), (x + a + 8, y + b - 18), (x + a + 22, y + b - 12)], WH, 5) for a, b in ((50, 60), (96, 44), (84, 92))]
    sheet("keys", (40, 42, 44), [(150, 30, "KEYS   RADIOS   TORCHES", B(20), IV, "mm")])
    im.save(ROOT + "/assets/tower/atlas_cab.png"); return im

if __name__ == "__main__":
    draw(); a = world(); print({"%s %s" % k: round(v, 1) for k, v in sorted(a.items(), key=lambda q: q[1])}); print(max(y + h for _, y, _, h in RECT3.values()), "of", H)
