"""Signs, posters and labels of the new floors: assets/floors/print.png. Called by tools/make_floors.py --tex; RECT3 says where each print lies (pixels)."""
import math, os, random
SIZE3 = (4096, 2048)
_L = [("directory", 400, 640), ("lift_dir", 230, 470), ("quick", 420, 560), ("menu", 340, 470), ("phon", 420, 620), ("wb", 1000, 600),
      ("poster_a", 440, 620), ("poster_b", 440, 620), ("poster_c", 440, 620), ("poster_d", 440, 620), ("clouds", 700, 460), ("map", 900, 620), ("football", 760, 420), ("dart", 300, 300),
      ("lv_8", 420, 190), ("lv_9", 420, 190), ("lv_10", 420, 190), ("lv_B", 420, 190), ("lv_11", 420, 190),
      ("up_9", 360, 110), ("up_10", 360, 110), ("up_11", 360, 110), ("up_12", 360, 110), ("up_8", 360, 110), ("down_8", 360, 110), ("down_9", 360, 110), ("down_10", 360, 110), ("down_B", 360, 110), ("stairs", 300, 86), ("carplate", 300, 100),
      *[("n_" + k, 520, 84) for k in ("monitoring", "briefing", "archive", "break", "training", "lockers", "server", "telecom", "battery", "plant", "workshop", "lift", "phone_net", "phone_pow", "phone_cam", "phone_air")],
      *[("tape%d" % i, 240, 80) for i in range(6)], *[("name%d" % i, 150, 52) for i in range(8)], ("volt", 200, 200), ("book_row", 520, 200)]
NAMES = {"monitoring": "MONITORING CENTRE", "briefing": "BRIEFING ROOM", "archive": "RECORDING ARCHIVE", "break": "BREAK ROOM", "training": "TRAINING ROOM", "lockers": "LOCKERS", "server": "SERVER HALL", "telecom": "TELEPHONE ROOM", "battery": "BATTERY ROOM",
         "plant": "PLANT HALL", "workshop": "WORKSHOP", "lift": "LIFT", "phone_net": "COMPUTERS AND NETWORK", "phone_pow": "POWER AND BUILDING", "phone_cam": "CAMERAS AND DOORS", "phone_air": "AIRFIELD AND WEATHER", "office": "THE OFFICE", "bedroom": "BEDROOM", "bath": "BATHROOM"}
FLOORS = [("Roof", "Aerials and radar", ""), ("12", "Control room", "Stairs from level 11"), ("11", "Radar room", "Equipment room"), ("10", "Server hall", "Telephone and battery rooms"), ("9", "Monitoring centre", "Briefing room, archive"), ("8", "Break room", "Training room, lockers"), ("7", "Office", "Bedroom, bathroom"), ("B", "Plant hall", "Workshop")]

_LATER = [("s_water", 420, 90), ("s_return", 420, 90), ("s_fire", 420, 90), ("s_keep", 420, 90), ("s_ears", 150, 180), ("s_flame", 150, 180), ("s_spare", 300, 130), ("s_esd", 300, 90)]
# level 7 came last: its prints lie where the sheet was still empty. island, oldroom, isle: photographs of the small island airport (tools/floors_photos.dat)
_SEVEN = {"island": (3536, 0, 556, 372), "deed": (3536, 382, 556, 254), "isle": (3808, 652, 284, 190), "plan7": (3808, 852, 284, 392), "n_office": (2506, 1765, 520, 84), "n_bedroom": (3034, 1765, 520, 84), "n_bath": (3562, 1765, 520, 84),
          "lv_7": (2646, 1857, 420, 188), "up_7": (3074, 1857, 340, 104), "down_7": (3422, 1857, 340, 104), "oldroom": (3770, 1857, 278, 188), "drawer0": (3074, 1971, 160, 50), "drawer1": (3242, 1971, 160, 50), "drawer2": (3410, 1971, 160, 50), "drawer3": (3578, 1971, 160, 50)}


def _place():
    out = {}; x = y = row = 0
    for n, w, h in sorted(_L, key=lambda q: (-q[2], -q[1], q[0])):
        if x + w > SIZE3[0]: x = 0; y += row + 8; row = 0
        out[n] = (x, y, w, h); x += w + 8; row = max(row, h)
    x, y = 0, y + row + 8                              # later signs in a row of their own, so that the older ones keep their place
    for n, w, h in _LATER: out[n] = (x, y, w, h); x += w + 8
    assert x <= SIZE3[0] and y + max(h for _, _, h in _LATER) <= SIZE3[1], (x, y)
    for n, (x, y, w, h) in _SEVEN.items():
        assert x + w <= SIZE3[0] and y + h <= SIZE3[1] and not any(x < a + c and a < x + w and y < b + e and b < y + h for a, b, c, e in out.values()), n
        out[n] = (x, y, w, h)
    return out
RECT3 = _place()


def draw_atlas(root, path):
    from PIL import Image, ImageDraw, ImageFont, ImageFilter
    S = 2; W, H = SIZE3; im = Image.new("RGB", (W * S, H * S), (236, 230, 218)); d = ImageDraw.Draw(im); R = random.Random(11)
    INK, PAPER, BRASS, PETROL, RUST, CREAM, NIGHT = (40, 38, 36), (243, 238, 226), (203, 164, 96), (28, 74, 84), (184, 84, 48), (250, 244, 230), (20, 28, 44)
    fonts = {}
    def F(n, s):
        k = (n, int(s * S))
        if k not in fonts: fonts[k] = ImageFont.truetype(root + "/assets/fonts/" + {"b": "B612-Bold.ttf", "r": "B612-Regular.ttf", "m": "B612Mono-Regular.ttf"}[n], k[1])
        return fonts[k]
    def fit(s, n, size, w):
        while F(n, size).getlength(s) > w * S and size > 6: size -= .5
        return size
    def txt(x, y, s, n, size, col=INK, a="la", w=None): d.text((x * S, y * S), s, font=F(n, fit(s, n, size, w) if w else size), fill=col, anchor=a)
    def box(x0, y0, x1, y1, f=None, o=None, w=1.0, r=0): (d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], r * S, fill=f, outline=o, width=int(w * S)) if r else d.rectangle([x0 * S, y0 * S, x1 * S, y1 * S], fill=f, outline=o, width=int(w * S)))
    def line(p, c, w=1.0): d.line([(a * S, b * S) for a, b in p], fill=c, width=max(1, int(w * S)), joint="curve")
    def poly(p, c): d.polygon([(a * S, b * S) for a, b in p], fill=c)
    def disc(x, y, r, c, o=None, w=1.0): d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=c, outline=o, width=int(w * S))
    def bg(n, c): x, y, w, h = RECT3[n]; box(x - 3, y - 3, x + w + 3, y + h + 3, c); return x, y, w, h
    def grad(x, y, w, h, stops):
        for i in range(int(h * S)):
            t = i / (h * S); j = next(k for k in range(1, len(stops)) if t <= stops[k][0] or k == len(stops) - 1); (t0, a), (t1, b) = stops[j - 1], stops[j]; q = min(1, max(0, (t - t0) / (t1 - t0)))
            d.line([(x * S, y * S + i), ((x + w) * S - 1, y * S + i)], fill=tuple(int(a[k] + (b[k] - a[k]) * q) for k in range(3)))
    def plane(cx, cy, s, a, c):
        """Airliner from above, nose towards angle a (0 = up)."""
        P = [(0, -50), (4, -44), (5, -14), (46, 14), (46, 20), (5, 8), (4, 34), (18, 45), (18, 49), (0, 45)]; P = P + [(-x, y) for x, y in reversed(P)]; ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        poly([(cx + (x * ca - y * sa) * s, cy + (x * sa + y * ca) * s) for x, y in P], c)
    # ---- building directory and lift list
    x, y, w, h = bg("directory", (34, 32, 31)); txt(x + 28, y + 26, "HALDEN BAY TOWER", "b", 24, BRASS); line([(x + 28, y + 62), (x + w - 28, y + 62)], BRASS, 1.4)
    for i, (k, a, b) in enumerate(FLOORS): yy = y + 78 + i * 69; txt(x + 28, yy + 2, k, "b", 32 if len(k) < 3 else 20, CREAM); txt(x + 112, yy, a, "b", 20, CREAM); txt(x + 112, yy + 26, b, "r", 15, (176, 168, 156)); line([(x + 28, yy + 56), (x + w - 28, yy + 56)], (70, 66, 62), .8)
    x, y, w, h = bg("lift_dir", (196, 197, 196))
    for i, (k, a, b) in enumerate(FLOORS[1:]): yy = y + 12 + i * 65; txt(x + 16, yy, k, "b", 30); txt(x + 66, yy + 2, a, "b", 14.5, w=156); txt(x + 66, yy + 22, b, "r", 11.5, (84, 82, 80), w=156)
    # ---- level signs, stairs, room names
    for k, a, b in FLOORS[1:]:
        if k == "12": continue
        x, y, w, h = bg("lv_" + k, (34, 32, 31)); txt(x + 26, y + h / 2, k, "b", 118 if len(k) == 1 else 100, CREAM, "lm"); t = x + (128 if len(k) == 1 else 178); line([(t, y + 34), (t, y + h - 34)], BRASS, 2); txt(t + 20, y + 62, a, "b", 24, CREAM, "lm", w - (t - x) - 32); [txt(t + 20, y + 96 + j * 27, q.strip().capitalize(), "r", 17, (190, 182, 168), "lm", w - (t - x) - 32) for j, q in enumerate(b.split(","))]
    for n in RECT3:
        if n.startswith(("up_", "down_")):
            up = n[0] == "u"; k = n.split("_")[1]; x, y, w, h = bg(n, (24, 96, 62)); cx = x + 54; cy = y + h / 2; s = -1 if up else 1
            line([(cx - 26, cy - s * 20), (cx - 26, cy - s * 6), (cx - 9, cy - s * 6), (cx - 9, cy + s * 8), (cx + 8, cy + s * 8), (cx + 8, cy + s * 22), (cx + 26, cy + s * 22)], CREAM, 4.5)
            txt(x + 104, y + 36, "UP TO" if up else "DOWN TO", "r", 19, (206, 228, 214), "lm"); txt(x + 104, y + 72, "LEVEL " + k if k != "B" else "BASEMENT", "b", 34, CREAM, "lm")
    x, y, w, h = bg("stairs", (24, 96, 62)); txt(x + w / 2, y + h / 2, "STAIRS", "b", 42, CREAM, "mm")
    x, y, w, h = bg("carplate", (196, 197, 196)); txt(x + w / 2, y + 34, "8 PERSONS   630 kg", "b", 24, INK, "mm"); txt(x + w / 2, y + 68, "Last inspected in June by R. Moen", "r", 13, (80, 78, 76), "mm")
    for k, t in NAMES.items():
        x, y, w, h = bg("n_" + k, (34, 32, 31)); txt(x + w / 2, y + h / 2, t, "b", 42, CREAM if not k.startswith("phone") else BRASS, "mm", w - 40)
    # ---- posters
    x, y, w, h = RECT3["poster_a"]; grad(x, y, w, h, [(0, (38, 54, 88)), (.34, (206, 110, 84)), (.55, (250, 190, 112)), (.56, (70, 62, 62)), (1, (30, 30, 36))]); disc(x + w * .5, y + h * .50, 74, (255, 226, 160)); box(x, y + h * .555, x + w, y + h, None); poly([(x, y + h * .555), (x + w, y + h * .555), (x + w, y + h), (x, y + h)], (44, 40, 44))
    for k, hh in ((0, 24), (1, 15)): poly([(x, y + h * .555)] + [(x + w * i / 12, y + h * .555 - hh * (0.35 + .65 * abs(math.sin(i * 1.7 + k * 2)))) for i in range(13)] + [(x + w, y + h * .555)], ((92, 60, 68), (60, 46, 54))[k])
    hy = y + h * .56; poly([(x + w * .5 - 7, hy), (x + w * .5 + 7, hy), (x + w * .86, y + h), (x + w * .14, y + h)], (24, 24, 30))
    for i in range(9): t0 = (i / 9) ** 2.1; t1 = ((i + .5) / 9) ** 2.1; a, b = hy + (y + h - hy) * t0, hy + (y + h - hy) * t1; poly([(x + w * .5 - .6 - 6 * t0, a), (x + w * .5 + .6 + 6 * t0, a), (x + w * .5 + .6 + 6 * t1, b), (x + w * .5 - .6 - 6 * t1, b)], (238, 226, 200))
    for i in range(12): t = ((i + .4) / 12) ** 2.1; yy = hy + (y + h - hy) * t; [disc(x + w * .5 + s * (9 + (w * .37 - 9) * t), yy, .9 + 3.6 * t, (255, 224, 150)) for s in (-1, 1)]
    cx, cy = x + w * .5, y + h * .33; poly([(cx - 104, cy - 6), (cx - 8, cy + 8), (cx + 8, cy + 8), (cx + 104, cy - 6), (cx + 8, cy + 14), (cx - 8, cy + 14)], (34, 30, 44)); disc(cx, cy + 4, 13, (34, 30, 44)); poly([(cx - 2.4, cy - 8), (cx + 2.4, cy - 8), (cx + 1.6, cy - 40), (cx - 1.6, cy - 40)], (34, 30, 44)); poly([(cx - 34, cy - 12), (cx + 34, cy - 12), (cx + 5, cy - 6), (cx - 5, cy - 6)], (34, 30, 44)); [disc(cx + s * 38, cy + 12, 6.5, (34, 30, 44)) for s in (-1, 1)]; [disc(cx + s * 16, cy + 9, 3.4, (255, 250, 226)) for s in (-1, 1)]
    txt(x + w / 2, y + 46, "HALDEN BAY", "b", 44, CREAM, "mm"); txt(x + w / 2, y + 84, "WHERE THE SEA MEETS THE SKY", "r", 14.5, (240, 214, 190), "mm")
    x, y, w, h = RECT3["poster_b"]; grad(x, y, w, h, [(0, (10, 16, 34)), (.7, (30, 52, 82)), (1, (52, 80, 104))])
    for i in range(150): r_ = R.choice([.5, .7, .7, 1.1]); disc(x + R.uniform(6, w - 6), y + R.uniform(6, h * .62), r_, (220, 226, 236))
    disc(x + w * .76, y + h * .20, 38, (246, 240, 220)); disc(x + w * .76 - 15, y + h * .20 - 8, 34, (13, 21, 42)); poly([(x, y + h)] + [(x + w * i / 16, y + h * (.80 - .05 * abs(math.sin(i * .9)))) for i in range(17)] + [(x + w, y + h)], (14, 22, 34)); tx = x + w * .40; ty = y + h * .42
    poly([(tx - 21, y + h), (tx - 17, ty + 40), (tx + 17, ty + 40), (tx + 21, y + h)], (20, 30, 44)); poly([(tx - 17, ty + 44), (tx - 56, ty + 18), (tx + 56, ty + 18), (tx + 17, ty + 44)], (26, 38, 54)); poly([(tx - 54, ty + 18), (tx - 66, ty - 20), (tx + 66, ty - 20), (tx + 54, ty + 18)], (255, 206, 128)); [line([(tx + k * 27, ty + 18), (tx + k * 32, ty - 20)], (26, 38, 54), 3) for k in (-1, 0, 1)]; poly([(tx - 72, ty - 20), (tx - 66, ty - 32), (tx + 66, ty - 32), (tx + 72, ty - 20)], (20, 30, 44)); line([(tx, ty - 32), (tx, ty - 76)], (20, 30, 44), 3); disc(tx, ty - 78, 4, (240, 60, 40)); disc(tx - 14, ty + 6, 5, (30, 30, 40)); poly([(tx - 22, ty + 18), (tx - 20, ty + 10), (tx - 8, ty + 10), (tx - 6, ty + 18)], (30, 30, 40))
    for i in range(26): disc(x + R.uniform(10, w - 10), y + h * R.uniform(.86, .985), R.uniform(1, 2.2), R.choice([(255, 206, 128), (120, 200, 255), (255, 240, 210)]))
    txt(x + 26, y + 40, "THE NIGHT", "b", 40, CREAM); txt(x + 26, y + 86, "SHIFT", "b", 40, CREAM); txt(x + w - 26, y + h - 30, "Somebody is always awake", "r", 15, (196, 210, 222), "rm")
    x, y, w, h = RECT3["poster_c"]; box(x, y, x + w, y + h, (42, 104, 116)); C = [(x + w * (.42 + .16 * math.sin(i * .55) + .07 * math.sin(i * 1.6)), y + h * i / 40) for i in range(41)]
    for k, c in ((34, (70, 140, 146)), (18, (126, 180, 174)), (7, (236, 222, 186)), (0, (122, 148, 96))): poly([(a - k, b) for a, b in C] + [(x + w, y + h), (x + w, y)], c)
    for i in range(26): a, b = x + w * R.uniform(.62, .97), y + h * R.uniform(.03, .94); s = R.uniform(16, 40); q = R.uniform(0, 1.5); poly([(max(x, min(x + w, a + s * u * math.cos(q) - s * .6 * v * math.sin(q))), max(y, min(y + h, b + s * u * math.sin(q) + s * .6 * v * math.cos(q)))) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))], R.choice([(142, 160, 98), (178, 166, 102), (104, 132, 88), (190, 180, 128)]))
    plane(x + w * .47, y + h * .56, 1.75, 38, (30, 60, 66)); plane(x + w * .40, y + h * .47, 1.75, 38, (246, 244, 238)); box(x, y + h - 92, x + w, y + h, CREAM); txt(x + 26, y + h - 58, "THE COAST", "b", 36, PETROL, "lm"); txt(x + 26, y + h - 24, "from three thousand feet", "r", 17, (90, 110, 110), "lm")
    x, y, w, h = RECT3["poster_d"]; box(x, y, x + w, y + h, (226, 208, 170)); disc(x + w * .5, y + h * .40, 150, (206, 104, 62)); [box(x, y + h * .40 + 10 + i * 22, x + w, y + h * .40 + 13 + i * 22 + i * 1.8, (226, 208, 170)) for i in range(7)]; poly([(x, y + h * .66), (x + w * .3, y + h * .62), (x + w * .7, y + h * .67), (x + w, y + h * .63), (x + w, y + h), (x, y + h)], (62, 84, 74)); poly([(x, y + h * .76), (x + w, y + h * .72), (x + w, y + h), (x, y + h)], (44, 60, 56))
    bx, by = x + w * .20, y + h * .66; box(bx - 34, by - 34, bx + 34, by + 14, (240, 228, 200)); poly([(bx - 42, by - 34), (bx, by - 60), (bx + 42, by - 34)], (120, 52, 36)); box(bx - 22, by - 24, bx + 22, by - 4, (62, 84, 96)); line([(bx + 34, by - 60), (bx + 34, by - 98)], (60, 50, 40), 2); poly([(bx + 34, by - 98), (bx + 74, by - 92), (bx + 34, by - 82)], RUST)
    cx, cy = x + w * .56, y + h * .33; poly([(cx - 96, cy + 4), (cx - 70, cy - 12), (cx + 52, cy - 16), (cx + 76, cy - 2), (cx + 52, cy + 12), (cx - 60, cy + 12)], (246, 238, 216)); poly([(cx - 92, cy + 2), (cx - 104, cy - 34), (cx - 84, cy - 34), (cx - 62, cy - 6)], (120, 52, 36)); poly([(cx - 22, cy - 18), (cx + 30, cy - 18), (cx + 26, cy - 25), (cx - 18, cy - 25)], (120, 52, 36)); [line([(cx + 78, cy - 34 * s), (cx + 78, cy + 2)], (60, 50, 40), 3) for s in (-1, 1)]; [disc(cx - 40 + i * 17, cy - 5, 4, (62, 84, 96)) for i in range(6)]; [disc(cx + q, cy + 24, 8, (50, 46, 42)) for q in (-10, 34)]
    txt(x + w / 2, y + h - 104, "1962", "b", 74, CREAM, "mm"); txt(x + w / 2, y + h - 46, "ONE HUT. ONE RADIO. ONE RUNWAY.", "b", 17, (226, 208, 170), "mm")
    # ---- cards to read
    x, y, w, h = bg("quick", PAPER); box(x, y, x + w, y + 62, PETROL); txt(x + 24, y + 31, "SOMETHING IS RED?", "b", 26, CREAM, "lm")
    for i, (a, b) in enumerate((("Read the list.", "The top line costs you the most."), ("Look at the camera.", "It shows the room."), ("Ring the desk.", "Tell them before it bites."), ("Go there.", "Lift if there is power, stairs if not."), ("Fix it, then test it.", "Green means really fixed."))): yy = y + 104 + i * 92; disc(x + 48, yy + 14, 23, RUST); txt(x + 48, yy + 14, str(i + 1), "b", 25, CREAM, "mm"); txt(x + 88, yy - 2, a, "b", 21); txt(x + 88, yy + 26, b, "r", 15.5, (96, 90, 82), w=w - 104)
    x, y, w, h = bg("menu", (36, 40, 38)); txt(x + w / 2, y + 40, "TODAY", "b", 30, CREAM, "mm")
    for i, (a, b) in enumerate((("Coffee", "black, strong, free"), ("Soup", "fish, from noon"), ("Waffles", "Fridays only"), ("Football", "Tower 7, Fire 5"))): yy = y + 92 + i * 88; txt(x + 28, yy, a, "b", 25, (236, 200, 130)); txt(x + 28, yy + 34, b, "r", 17, (214, 212, 204))
    x, y, w, h = bg("phon", PAPER); txt(x + w / 2, y + 36, "SAY IT LIKE THIS", "b", 27, RUST, "mm"); A = "Alfa Bravo Charlie Delta Echo Foxtrot Golf Hotel India Juliett Kilo Lima Mike November Oscar Papa Quebec Romeo Sierra Tango Uniform Victor Whiskey X-ray Yankee Zulu".split()
    for i, a in enumerate(A): cx = x + 28 + (i // 13) * 194; yy = y + 74 + (i % 13) * 37; txt(cx, yy, a[0], "b", 26, PETROL); txt(cx + 40, yy + 4, a, "r", 20)
    txt(x + w / 2, y + h - 34, "3 is tree.  5 is fife.  9 is niner.", "b", 17, RUST, "mm")
    x, y, w, h = bg("wb", (246, 247, 246)); B, Rr, G = (32, 62, 140), (190, 44, 36), (24, 110, 66); cx, cy = x + 420, y + 300
    line([(cx - 250, cy + 150), (cx + 250, cy + 150)], INK, 9); line([(cx - 250, cy + 150), (cx + 250, cy + 150)], (246, 247, 246), 5); line([(cx + 250, cy + 142), (cx + 330, cy + 128), (cx + 372, cy + 60), (cx + 372, cy - 60), (cx + 330, cy - 130), (cx + 230, cy - 146), (cx - 230, cy - 146), (cx - 322, cy - 126), (cx - 360, cy - 50), (cx - 360, cy + 60), (cx - 322, cy + 126), (cx - 256, cy + 142)], B, 3.2)
    for px, py, a in ((cx + 120, cy - 146, 270), (cx - 360, cy + 14, 180), (cx - 292, cy + 137, 110)): plane(px, py, .42, a, Rr)
    for px, py, t in ((cx - 60, cy - 184, "downwind"), (cx - 392, cy - 156, "base"), (cx + 292, cy + 176, "climb out"), (cx - 300, cy + 176, "final")): txt(px, py, t, "r", 25, B)
    txt(x + 34, y + 26, "The circuit: who is next?", "b", 32, INK); [txt(x + 830, y + 120 + i * 74, t, "r", 21, c, w=160) for i, (t, c) in enumerate((("1  Find a gap", G), ("2  Say who", G), ("3  Say where", G), ("4  Listen!", Rr), ("5  Look again", Rr)))]; line([(x + 806, y + 100), (x + 806, y + 500)], (160, 164, 166), 2)
    x, y, w, h = bg("clouds", PAPER); txt(x + 26, y + 18, "CLOUDS, AND WHAT THEY MEAN", "b", 23, PETROL)
    for i, (n, t, c0) in enumerate((("CIRRUS", "Fine now, change by tomorrow", 0), ("CUMULUS", "Bumps below, sun above", 1), ("STRATUS", "Low lid: planes on instruments", 2), ("CUMULONIMBUS", "Storm. Send nobody through.", 3))):
        cx = x + 26 + (i % 2) * 330; cy = y + 66 + (i // 2) * 194; box(cx, cy, cx + 312, cy + 130, None); grad(cx, cy, 312, 130, [(0, (86, 142, 186)), (1, (176, 208, 222))] if i != 3 else [(0, (70, 92, 116)), (1, (150, 164, 172))])
        if i == 0: [line([(cx + 20 + k * 40 + t_ * 90, cy + 34 + (k % 3) * 24 - 14 * math.sin(t_ * 2.2)) for t_ in (0, .3, .6, .9)], (238, 244, 248), 2.6) for k in range(5)]
        elif i == 2: [box(cx, cy + 40 + k * 13, cx + 312, cy + 52 + k * 13, (224 - k * 8, 228 - k * 8, 230 - k * 8)) for k in range(4)]
        else:
            for k in range(26): a = R.uniform(-1, 1); top = (1 - abs(a)) ** .6 * (48 if i == 1 else 96); r_ = R.uniform(12, 24); disc(cx + 156 + a * (78 if i == 1 else 60), cy + 108 - R.uniform(0, top) , r_ if cy + 108 - top > cy else r_, (250, 250, 248) if i == 1 else (228, 230, 232))
            box(cx, cy + 118, cx + 312, cy + 130, (176, 208, 222) if i == 1 else (120, 136, 146))
            if i == 3: poly([(cx + 60, cy + 6), (cx + 252, cy + 6), (cx + 214, cy + 32), (cx + 96, cy + 32)], (232, 234, 236)); line([(cx + 156, cy + 96), (cx + 146, cy + 110), (cx + 158, cy + 110), (cx + 148, cy + 128)], (255, 226, 120), 3)
        txt(cx, cy + 136, n, "b", 17); txt(cx, cy + 158, t, "r", 13.5, (96, 90, 82))
    x, y, w, h = bg("map", (214, 222, 206)); C = [(x + w * (.20 + .06 * math.sin(i * .7) + .03 * math.sin(i * 1.9)), y + h * i / 30) for i in range(31)]; poly([(x, y)] + C + [(x, y + h)], (150, 186, 196)); line(C, (236, 226, 196), 5)
    for k in range(9): cx, cy = x + w * .86, y + h * .10; line([(max(x, min(x + w, cx + (34 + k * 26) * math.cos(q / 20 * math.tau) * (1.2 + .1 * math.sin(q)))), max(y, min(y + h, cy + (24 + k * 21) * math.sin(q / 20 * math.tau)))) for q in range(21)], (178, 178, 150), 1.4)
    for a, b, n1, n2 in ((.35, .34, "27R", "09L"), (.30, .52, "27L", "09R")): yy = y + h * b; line([(x + w * a, yy), (x + w * (a + .50), yy)], (60, 60, 62), 13); line([(x + w * a + 10, yy), (x + w * (a + .50) - 10, yy)], CREAM, 1.2); txt(x + w * a - 10, yy, n2, "b", 15, INK, "rm"); txt(x + w * (a + .5) + 10, yy, n1, "b", 15, INK, "lm")
    for q in (.36, .47, .58, .70, .80): line([(x + w * q, y + h * .34), (x + w * q, y + h * .60)], (120, 120, 118), 4)
    line([(x + w * .36, y + h * .60), (x + w * .80, y + h * .60)], (120, 120, 118), 4); box(x + w * .40, y + h * .74, x + w * .66, y + h * .82, (178, 110, 70)); [box(x + w * (.42 + .05 * i), y + h * .71, x + w * (.43 + .05 * i), y + h * .74, (178, 110, 70)) for i in range(5)]; disc(x + w * .64, y + h * .645, 8, RUST, CREAM, 2); txt(x + w * .64 + 16, y + h * .645, "You are here", "b", 16, RUST, "lm"); txt(x + 26, y + 24, "HALDEN BAY AIRPORT", "b", 26, INK); txt(x + 26, y + 58, "and the land around it", "r", 16, (80, 90, 84)); txt(x + w * .07, y + h * .55, "HALDEN BAY", "r", 17, (70, 120, 136), "mm")
    # ---- games, labels
    x, y, w, h = bg("football", (42, 112, 66)); [box(x + i * w / 10, y, x + (i + 1) * w / 10, y + h, (38, 104, 60) if i % 2 else (46, 118, 70)) for i in range(10)]; box(x + 8, y + 8, x + w - 8, y + h - 8, None, CREAM, 3); line([(x + w / 2, y + 8), (x + w / 2, y + h - 8)], CREAM, 3); disc(x + w / 2, y + h / 2, 58, None, CREAM, 3); disc(x + w / 2, y + h / 2, 5, CREAM); [box(min(q, q + s * 96), y + h / 2 - 104, max(q, q + s * 96), y + h / 2 + 104, None, CREAM, 3) for q, s in ((x + 8, 1), (x + w - 8, -1))]
    x, y, w, h = bg("dart", (28, 27, 26)); cx, cy = x + 150, y + 150; num = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
    for r0, cs in ((112, ((196, 44, 34), (28, 120, 70))), (104, ((24, 23, 22), (236, 222, 188))), (68, ((196, 44, 34), (28, 120, 70))), (60, ((24, 23, 22), (236, 222, 188)))):
        for i in range(20): d.pieslice([(cx - r0) * S, (cy - r0) * S, (cx + r0) * S, (cy + r0) * S], -99 + i * 18, -81 + i * 18, fill=cs[i % 2])
    disc(cx, cy, 10, (28, 120, 70)); disc(cx, cy, 5, (196, 44, 34)); [txt(cx + 128 * math.sin(i * math.pi / 10), cy - 128 * math.cos(i * math.pi / 10), str(n), "b", 17, CREAM, "mm") for i, n in enumerate(num)]
    for i, t in enumerate(("TOWER 1", "GROUND", "APPROACH", "PHONES", "RADAR", "CAMERAS")): x, y, w, h = bg("tape%d" % i, CREAM); box(x, y, x + 16, y + h, [RUST, PETROL, BRASS, (90, 110, 70), (70, 70, 110), (120, 60, 90)][i]); txt(x + 28, y + 26, t, "b", 20, INK, "lm"); txt(x + 28, y + 56, "last 30 days", "r", 15, (110, 104, 96), "lm")
    for i, t in enumerate(("INGRID", "PETTER", "AMINA", "LARS", "YOU", "SOFIE", "DEV", "MARTA")): x, y, w, h = bg("name%d" % i, CREAM); txt(x + w / 2, y + h / 2, t, "b", 24, RUST if t == "YOU" else INK, "mm")
    x, y, w, h = bg("volt", (246, 200, 40)); poly([(x + 100, y + 18), (x + 188, y + 176), (x + 12, y + 176)], INK); poly([(x + 100, y + 40), (x + 170, y + 166), (x + 30, y + 166)], (246, 200, 40)); poly([(x + 108, y + 62), (x + 80, y + 116), (x + 99, y + 116), (x + 88, y + 156), (x + 122, y + 98), (x + 102, y + 98)], INK)
    x, y, w, h = bg("book_row", (30, 26, 24)); cx = x + 4
    while cx < x + w - 16:
        bw = R.uniform(14, 34); bh = R.uniform(.72, .97) * h; c = R.choice([(120, 52, 36), (40, 74, 84), (196, 176, 136), (70, 84, 60), (44, 44, 60), (170, 120, 60), (226, 216, 196)]); bw = min(bw, x + w - 4 - cx); box(cx, y + h - bh, cx + bw - 1, y + h, c); box(cx + 2, y + h - bh + 12, cx + bw - 3, y + h - bh + 16, tuple(min(255, q + 60) for q in c)); box(cx + bw * .3, y + h - bh + 34, cx + bw * .6, y + h - 30, tuple(int(q * .72) for q in c)); cx += bw
    # ---- plant hall and telecom room: pipe tags, safety signs, labels
    for k, t, c in (("s_water", "CHILLED WATER", (34, 84, 150)), ("s_return", "WATER RETURN", (30, 104, 66)), ("s_fire", "FIRE WATER", (176, 32, 26))):
        x, y, w, h = bg(k, c); txt(x + 24, y + h / 2, t, "b", 36, CREAM, "lm", 290); poly([(x + w - 92, y + 34), (x + w - 52, y + 34), (x + w - 52, y + 18), (x + w - 16, y + 45), (x + w - 52, y + 72), (x + w - 52, y + 56), (x + w - 92, y + 56)], CREAM)
    x, y, w, h = bg("s_keep", (236, 178, 40)); txt(x + w / 2, y + h / 2, "KEEP CLEAR", "b", 48, INK, "mm")
    x, y, w, h = bg("s_ears", CREAM); cx, cy = x + 75, y + 70; disc(cx, cy, 60, (28, 84, 160)); disc(cx, cy + 2, 25, CREAM); d.arc([(cx - 34) * S, (cy - 38) * S, (cx + 34) * S, (cy + 30) * S], 180, 360, fill=CREAM, width=int(6 * S)); [box(cx + q * 32 - 9, cy - 12, cx + q * 32 + 9, cy + 18, CREAM, (28, 84, 160), 2, 5) for q in (-1, 1)]; txt(cx, y + 146, "WEAR EAR", "b", 16, INK, "mm"); txt(cx, y + 165, "PROTECTION", "b", 16, INK, "mm")
    x, y, w, h = bg("s_flame", CREAM); cx, cy = x + 75, y + 70; poly([(cx - 4, cy + 34), (cx - 24, cy + 14), (cx - 18, cy - 8), (cx - 6, cy + 2), (cx + 2, cy - 36), (cx + 22, cy - 4), (cx + 22, cy + 18), (cx + 8, cy + 34)], INK); disc(cx, cy, 56, None, (196, 36, 30), 11); line([(cx - 40, cy - 40), (cx + 40, cy + 40)], (196, 36, 30), 11); txt(cx, y + 146, "NO OPEN", "b", 16, INK, "mm"); txt(cx, y + 165, "FLAMES", "b", 16, INK, "mm")
    x, y, w, h = bg("s_spare", PAPER); box(x, y, x + w, y + 40, PETROL); txt(x + 16, y + 20, "SPARE MOTOR", "b", 24, CREAM, "lm"); txt(x + 16, y + 66, "for the cooling pumps", "r", 19, INK, "lm"); txt(x + 16, y + 98, "Turned by hand in June", "r", 16, (110, 104, 96), "lm")
    x, y, w, h = bg("s_esd", (246, 200, 40)); txt(x + w / 2, y + 32, "TEST BENCH", "b", 30, INK, "mm"); txt(x + w / 2, y + 66, "Wear the wrist strap", "r", 20, INK, "mm")
    # ---- level 7: what hangs in the office of somebody who began with one small tower
    ph = Image.open(root + "/tools/floors_photos.dat").convert("RGB")
    for n, at in (("island", (0, 0, 1120, 748)), ("oldroom", (0, 756, 556, 1136)), ("isle", (564, 756, 1120, 1118))): x, y, w, h = bg(n, INK); q = ph.crop(at); im.paste(q.resize((w * S, h * S), Image.LANCZOS), (x * S, y * S))
    x, y, w, h = bg("deed", (246, 238, 214)); box(x + 10, y + 10, x + w - 10, y + h - 10, None, (150, 112, 58), 2.4); box(x + 16, y + 16, x + w - 16, y + h - 16, None, (150, 112, 58), 1)
    txt(x + w / 2, y + 42, "HALDEN COUNTY", "b", 19, (120, 84, 40), "mm"); txt(x + w / 2, y + 78, "PERMISSION TO RUN AN AIRPORT", "b", 29, INK, "mm"); txt(x + w / 2, y + 118, "One runway. One tower. One desk.", "r", 21, (70, 64, 56), "mm"); txt(x + w / 2, y + 146, "Given to somebody who stayed until the last plane was down.", "r", 15, (96, 88, 76), "mm")
    line([(x + 60, y + 214), (x + 226, y + 214)], INK, 1); line([(x + 74 + i * 6, y + 204 - 13 * math.sin(i * 1.15) * (1 - i / 30)) for i in range(23)], (30, 46, 110), 2.4); txt(x + 60, y + 219, "for the county", "r", 11.5, (96, 88, 76))
    disc(x + w - 104, y + 196, 34, (178, 44, 34)); disc(x + w - 104, y + 196, 27, None, (222, 120, 96), 1.6); txt(x + w - 104, y + 196, "H", "b", 27, (240, 190, 168), "mm"); txt(x + w / 2 + 8, y + 212, "Day 1", "b", 18, (30, 46, 110), "mm")
    x, y, w, h = bg("plan7", (250, 246, 232)); [line([(x + 14, y + 74 + i * 33), (x + w - 14, y + 74 + i * 33)], (176, 200, 214), 1) for i in range(10)]; txt(x + 20, y + 28, "THE PLAN", "b", 27, (30, 46, 110))
    for i, (t, ok) in enumerate((("One small tower", 1), ("A real runway", 1), ("Rent engines", 1), ("Hire good people", 1), ("The BIG tower", 1), ("An office with a bed", 1), ("More gates", 0), ("A second tower?", 0), ("Sleep in on Sunday", 0))):
        yy = y + 82 + i * 33; box(x + 20, yy + 2, x + 38, yy + 20, None, (30, 46, 110), 1.8); line([(x + 22, yy + 10), (x + 28, yy + 18), (x + 42, yy - 4)], (196, 44, 36), 3.2) if ok else None; txt(x + 50, yy + 11, t, "r", 18.5, (30, 46, 110), "lm", w - 62)
    for i, t in enumerate(("AIRLINES", "PEOPLE", "MACHINES", "OLD DAYS")): x, y, w, h = bg("drawer%d" % i, CREAM); txt(x + w / 2, y + h / 2, t, "b", 22, INK, "mm", w - 14)
    im = im.resize((W, H), Image.LANCZOS); os.makedirs(os.path.dirname(path), exist_ok=True); im.save(path, optimize=True)


if __name__ == "__main__":
    r = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); draw_atlas(r, r + "/assets/floors/print.png")
