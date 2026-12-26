"""Procedural textures for the control tower: tiling surface maps (rgb = colour, a = roughness; plus normal maps) and a print atlas
(whiteboard, charts, notes, labels). Run: python3 tools/make_tower_tex.py   -> assets/tower/*.png
tools/make_tower.py imports RECT from here for the atlas coordinates."""
import math, os, random, re, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage as nd

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "tower")
A = 2048
# name -> x, y, w, h in atlas pixels
RECT = {
    "whiteboard": (0, 0, 1040, 600), "diagram": (0, 610, 1200, 800), "photo": (0, 1420, 780, 520), "roster": (1050, 0, 400, 283),
    "wake": (1050, 290, 283, 312), "freqs": (1460, 0, 283, 400), "notam": (1750, 0, 283, 400), "lightgun": (1340, 410, 340, 260),
    "doodle": (1690, 410, 340, 250), "stick_y": (1210, 700, 120, 120), "stick_p": (1340, 700, 120, 120), "stick_b": (1470, 700, 120, 120), "stick_g": (1600, 700, 120, 120),
    "calendar": (1730, 680, 300, 420), "n_TWR": (1210, 830, 250, 60), "n_GND": (1210, 900, 250, 60), "n_DEL": (1210, 970, 250, 60), "n_APP": (1210, 1040, 250, 60), "n_SPR": (1210, 1110, 250, 60),
    "exit": (1470, 830, 240, 120), "crash": (1470, 960, 240, 70), "ext": (1470, 1040, 110, 160), "doorsign": (1590, 1040, 130, 180), "keys": (1210, 1230, 560, 200),
    "mug": (1780, 1110, 160, 160), "strip": (1210, 1180, 250, 40), "paper": (790, 1420, 283, 400), "pad": (1080, 1440, 283, 400), "book1": (1780, 1280, 60, 300), "book2": (1845, 1280, 50, 300), "book3": (1900, 1280, 70, 300), "book4": (1975, 1280, 45, 300),
    "keypad": (1370, 1440, 160, 200), "fridge_note": (1540, 1440, 220, 160), "extsign": (1370, 1650, 120, 180), "white": (1970, 1130, 20, 20), "wx": (1540, 1610, 270, 380), "tag": (790, 1830, 200, 60), "radar_label": (1000, 1850, 340, 60), "poster": (1822, 1590, 210, 300),
}
SS = 2


def f(name, s):
    p = {"b": ROOT + "/assets/fonts/B612-Bold.ttf", "r": ROOT + "/assets/fonts/B612-Regular.ttf", "m": ROOT + "/assets/fonts/B612Mono-Regular.ttf", "mb": ROOT + "/assets/fonts/B612Mono-Bold.ttf"}[name]
    return ImageFont.truetype(p, int(s * SS))


# ---- single-stroke block letters, so the whiteboard looks written by a person
G = {"A": "00 26 40|12 32", "B": "00 06 26 35 34 23 03|23 42 41 30 00", "C": "45 36 16 05 01 10 30 41", "D": "00 06 26 44 42 20 00", "E": "46 06 00 40|03 33", "F": "46 06 00|03 33",
     "G": "45 36 16 05 01 10 30 41 43 23", "H": "06 00|46 40|03 43", "I": "26 20", "J": "46 41 30 10 01", "K": "06 00|46 02|13 40", "L": "06 00 40", "M": "00 06 23 46 40", "N": "00 06 40 46",
     "O": "16 05 01 10 30 41 45 36 16", "P": "00 06 36 45 44 33 03", "Q": "16 05 01 10 30 41 45 36 16|22 40", "R": "00 06 36 45 44 33 03|23 40", "S": "45 36 16 05 04 13 33 42 41 30 10 01", "T": "06 46|26 20",
     "U": "06 01 10 30 41 46", "V": "06 20 46", "W": "06 10 23 30 46", "X": "06 40|46 00", "Y": "06 23 46|23 20", "Z": "06 46 00 40", "0": "16 05 01 10 30 41 45 36 16", "1": "15 26 20", "2": "05 16 36 45 44 00 40",
     "3": "05 16 36 45 44 33 13|33 42 41 30 10 01", "4": "30 36 02 42", "5": "46 06 03 33 42 41 30 10 01", "6": "36 16 04 01 10 30 41 42 33 03", "7": "06 46 10", "8": "13 04 05 16 36 45 44 33 13 02 01 10 30 41 42 33",
     "9": "43 13 04 05 16 36 45 42 30 10", ".": "20 21", ",": "21 10", ":": "21 22|24 25", "/": "00 46", "-": "13 33", "+": "13 33|21 25", "(": "36 24 22 30", ")": "16 24 22 10", "?": "05 16 36 45 44 22|20 21",
     "'": "26 25", "!": "26 22|20 21", "=": "12 32|14 34", ">": "15 43 11", "*": "11 35|31 15|25 21", "&": "40 05 16 25 02 11 20 42", "#": "10 16|30 36|02 42|04 44"}


def write(d, x, y, text, size, col, w=3.0, rnd=None, slant=0.12):
    """Handwritten text with its top left at x, y (atlas pixels)."""
    rnd = rnd or random.Random(hash(text) & 0xffff); u = size / 6.0; cx = x
    for ch in text.upper():
        if ch == " ": cx += u * 3.6; continue
        if ch not in G: continue
        narrow = ch in "I1.,:'!"; j = lambda a: rnd.uniform(-a, a); dy = j(u * 0.35); sc = 1 + j(0.07)
        for st in G[ch].split("|"):
            P = []
            for t in st.split():
                gx, gy = int(t[0]) - (1 if narrow else 0), int(t[1])
                P.append((cx + (gx * u * sc) + gy * u * slant + j(u * 0.13), y + dy + (6 - gy) * u * sc + j(u * 0.13)))
            Q = []
            for i in range(len(P) - 1):   # soften corners
                a, b, c, e = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
                for k in range(6):
                    s = k / 6; Q.append(tuple(0.5 * (2 * b[m] + (c[m] - a[m]) * s * 0.75 + (3 * (c[m] - b[m]) * 2 - (c[m] - a[m]) * 0.75 * 2 - (e[m] - b[m]) * 0.75) * s * s + (-(c[m] - b[m]) * 4 + ((c[m] - a[m]) + (e[m] - b[m])) * 0.75) * s ** 3) for m in (0, 1)))
            Q.append(P[-1])
            d.line([(a * SS, b * SS) for a, b in Q], fill=col, width=int(w * SS), joint="curve")
            for a, b in (Q[0], Q[-1]): d.ellipse([a * SS - w * SS / 2, b * SS - w * SS / 2, a * SS + w * SS / 2, b * SS + w * SS / 2], fill=col)
        cx += u * (2.6 if narrow else 5.6) + j(u * 0.3)
    return cx


def airport():
    """Reads the layout straight from core/airport.gd so that the diagram on the wall is always right."""
    t = open(ROOT + "/core/airport.gd").read(); d = {}
    d["par"] = {m[0]: tuple(float(v) for v in m[1:]) for m in re.findall(r'"([ABKC])": \[(-?[\d.]+), (-?[\d.]+), (-?[\d.]+)\]', t)}
    d["con"] = {a: float(b) for a, b in re.findall(r'"(\w)": (-?[\d.]+)[,}]', re.search(r"const CONNECTORS := (.*)", t)[1])}
    d["cross"] = {a: float(b) for a, b in re.findall(r'"(\w)": (-?[\d.]+)[,}]', re.search(r"const CROSSINGS := (.*)", t)[1])}
    d["exits"] = {m[0]: (float(m[1]), float(m[2]), m[3], m[4]) for m in re.findall(r'"(\w\d)": \{"rx": (-?[\d.]+), "tx": (-?[\d.]+), "pair": "([^"]+)", "par": "(\w)"', t)}
    return d


def atlas():
    im = Image.new("RGB", (A * SS, A * SS), (200, 200, 196)); d = ImageDraw.Draw(im); R = random.Random(4)
    def rect(n, col, pad=0): x, y, w, h = RECT[n]; d.rectangle([(x - pad) * SS, (y - pad) * SS, (x + w + pad) * SS - 1, (y + h + pad) * SS - 1], fill=col); return x, y, w, h
    def txt(x, y, s, font, size, col=(25, 28, 32), anchor="la"): d.text((x * SS, y * SS), s, font=f(font, size), fill=col, anchor=anchor)
    def line(x0, y0, x1, y1, col, w=1.0): d.line([x0 * SS, y0 * SS, x1 * SS, y1 * SS], fill=col, width=max(1, int(w * SS)))
    def box(x0, y0, x1, y1, fill=None, outline=None, w=1.0): d.rectangle([x0 * SS, y0 * SS, x1 * SS, y1 * SS], fill=fill, outline=outline, width=max(1, int(w * SS)))
    # whiteboard
    x, y, w, h = rect("whiteboard", (236, 239, 240), 4)
    for i in range(26):   # wiped smears
        a, b = x + R.uniform(20, w - 200), y + R.uniform(20, h - 40); line(a, b, a + R.uniform(60, 200), b + R.uniform(-12, 12), (226, 230, 233), R.uniform(8, 22))
    blk, blu, red, grn = (32, 36, 44), (30, 70, 150), (184, 40, 36), (28, 112, 66)
    write(d, 34, 26, "EARLY SHIFT", 40, blk, 5); line(34, 78, 330, 80, blk, 3)
    write(d, 640, 34, "WX: SEA FOG AFTER 21", 21, blu, 3.2)
    for i, (s, c) in enumerate([("- PAPI 09R UNIT 3 DIM. ELEC CALLED 0610", blk), ("- TWY L EDGE LTS N SIDE U/S - USE M", blk), ("- BIRDS NEAR A6, OPS SWEEP EVERY 2 H", red), ("- NTC FLOW 2 MIN IN TRAIL VIA EMBER", blk), ("- GA CIRCUITS OK UNTIL FIRST BANK", blk)]):
        write(d, 40, 108 + i * 54, s, 25, c, 3.4)
    write(d, 40, 392, "BREAKS: JO 0900 SAM 0945 ANA 1030", 22, grn, 3.3)
    write(d, 40, 448, "WHO TOOK THE GOOD BINOCULARS??", 24, blu, 3.4); write(d, 480, 494, "NOT ME - T", 20, red, 3)
    write(d, 40, 540, "COFFEE FUND: PAY UP!", 22, red, 3.2)
    ox, oy = 752, 392   # little sketch of the runway flow
    for k, n in ((0, "27R ARR"), (56, "27L DEP")):
        line(ox, oy + 40 + k, ox + 220, oy + 38 + k, blk, 4); write(d, ox + 50, oy + 12 + k, n, 15, blk, 2.4)
        line(ox + 236, oy + 40 + k, ox + 256, oy + 40 + k, blu, 3); line(ox + 236, oy + 40 + k, ox + 244, oy + 33 + k, blu, 3); line(ox + 236, oy + 40 + k, ox + 244, oy + 47 + k, blu, 3)
    write(d, ox + 10, oy + 130, "XING: 2 MAX AT P", 18, red, 2.8)
    # airport diagram
    x, y, w, h = rect("diagram", (244, 243, 236), 4); ap = airport(); sc = w * 0.86 / 3700.0; cx, cy = x + w * 0.5, y + 470
    def P(px, pz): return cx + px * sc, cy + (pz + 330) * sc
    def pav(x0, z0, x1, z1, wd, col):
        a, b = P(x0, z0), P(x1, z1); line(a[0], a[1], b[0], b[1], col, wd)
    tc = (176, 178, 176)
    for n, (z, x0, x1) in ap["par"].items(): pav(x0, z, x1, z, 7, tc)
    for n, v in ap["con"].items(): pav(v, -220, v, -70, 6, tc)
    for n, v in ap["cross"].items(): pav(v, -600, v, -220, 6, tc)
    for n, (rx, tx, pr, pa) in ap["exits"].items(): pav(rx, -400 if pr[1] == "9" and pr[2] == "R" else -800, tx, ap["par"][pa][0], 6, tc)
    a, b = P(-1380, -70), P(1380, 60); box(a[0], a[1], b[0], b[1], (208, 208, 203))
    a, b = P(-625, 62), P(635, 150); box(a[0], a[1], b[0], b[1], (70, 74, 78))
    a = P(0, 95); d.ellipse([(a[0] - 7) * SS, (a[1] - 7) * SS, (a[0] + 7) * SS, (a[1] + 7) * SS], fill=(190, 40, 30)); txt(a[0], a[1] + 34, "TOWER", "b", 14, (190, 40, 30), "mm")
    for z, x0, x1, l, r, ln in ((-400, -1700, 1700, "09R", "27L", "11155 x 148"), (-800, -1400, 1600, "09L", "27R", "9843 x 148")):
        pav(x0, z, x1, z, 13, (28, 30, 34)); q = P(x0, z); txt(q[0] - 8, q[1], l, "b", 20, anchor="rm"); q = P(x1, z); txt(q[0] + 8, q[1], r, "b", 20, anchor="lm"); q = P((x0 + x1) / 2, z); txt(q[0], q[1] - 20, ln, "r", 13, anchor="mm")
    for n, (z, x0, x1) in ap["par"].items():
        for px in (-850, 850): q = P(px, z); box(q[0] - 9, q[1] - 9, q[0] + 9, q[1] + 9, (250, 214, 60), (40, 40, 40)); txt(q[0], q[1], n, "b", 13, anchor="mm")
    for n, v in list(ap["con"].items()) + list(ap["cross"].items()): q = P(v, -180 if n in ap["con"] else -500); txt(q[0] + 6, q[1], n, "b", 13, anchor="lm")
    for n, (rx, tx, pr, pa) in ap["exits"].items(): zr = -400 if pr == "09R/27L" else -800; q = P((rx + tx) / 2 + 40, (zr + ap["par"][pa][0]) / 2); txt(q[0], q[1], n, "r", 11, anchor="lm")
    txt(x + 34, y + 26, "AIRPORT DIAGRAM", "b", 27); txt(x + 34, y + 62, "HALDEN BAY INTL (HDB)   KHDB", "r", 17); txt(x + w - 34, y + 28, "NOT FOR NAVIGATION", "r", 13, (150, 40, 30), "ra")
    for i, s in enumerate(["ATIS 127.250", "HALDEN TOWER 118.300", "GND CON 121.700", "CLNC DEL 121.850", "APP CON 124.350"]): txt(x + w - 34, y + 56 + i * 19, s, "m", 13, anchor="ra")
    txt(x + 34, y + h - 62, "FIELD ELEV 20    VAR 0", "m", 14); txt(x + 34, y + h - 40, "CAUTION: BE ALERT TO RUNWAY CROSSING CLEARANCES. READBACK OF ALL HOLD SHORT INSTRUCTIONS IS REQUIRED.", "r", 13)
    q = (x + w - 90, y + h - 110); line(q[0], q[1] + 50, q[0], q[1], (25, 28, 32), 3); d.polygon([(q[0] * SS, (q[1] - 22) * SS), ((q[0] - 8) * SS, q[1] * SS), ((q[0] + 8) * SS, q[1] * SS)], fill=(25, 28, 32)); txt(q[0], q[1] - 34, "N", "b", 18, anchor="mm")
    box(x + 12, y + 12, x + w - 12, y + h - 12, None, (25, 28, 32), 2)
    # paper sheets
    def sheet(n, title, rows, hand=(), col=(246, 245, 240), size=11.5, head=(36, 60, 88)):
        x, y, w, h = rect(n, col, 3); box(x, y, x + w, y + 34, head); txt(x + 12, y + 8, title, "b", 15, (240, 242, 244))
        for i, s in enumerate(rows):
            yy = y + 46 + i * (size + 7.5)
            if i % 2 == 0: box(x + 8, yy - 3, x + w - 8, yy + size + 4, (234, 235, 231))
            if isinstance(s, str): txt(x + 12, yy, s, "m", size)
            else:
                for k, v in enumerate(s): txt(x + 12 + k * (w - 20) / len(s), yy, v, "m", size)
        for hx, hy, s, sz, c in hand: write(d, x + hx, y + hy, s, sz, c, sz * 0.12)
    sheet("roster", "POSITION ROSTER  WK 26", [("", "DEL", "GND", "TWR", "APP"), ("0600", "JO", "SAM", "ANA", "TED"), ("0800", "SAM", "ANA", "JO", "KIM"), ("1000", "ANA", "JO", "SAM", "TED"), ("1200", "LEE", "MAY", "RAJ", "KIM"), ("1400", "MAY", "RAJ", "LEE", "OLE"), ("1600", "RAJ", "LEE", "MAY", "KIM"), ("1800", "FIN", "PIA", "GUS", "OLE"), ("2000", "PIA", "GUS", "FIN", "TED")], [(230, 252, "SWAP W/ KIM? -T", 13, blu)])
    sheet("wake", "WAKE SEPARATION", [("LEAD", "TRAIL", "NM"), ("HEAVY", "HEAVY", "4"), ("HEAVY", "MEDIUM", "5"), ("HEAVY", "LIGHT", "6"), ("MEDIUM", "LIGHT", "4"), ("OTHER", "", "3"), ("", "", ""), "ON FINAL <10NM  2.5", "DEP BEHIND HEAVY 2MIN", "INTERSECTION DEP 3MIN", "", "RADAR 3 NM / 1000 FT"], [(20, 276, "HEAVY = 2 MIN. ALWAYS!", 13, red)])
    sheet("freqs", "FREQUENCIES", [("ATIS", "127.250"), ("DEL", "121.850"), ("GND", "121.700"), ("TWR", "118.300"), ("APP", "124.350"), ("CTR", "132.600"), ("GUARD", "121.500"), ("", ""), ("RESCUE", "EXT 911"), ("OPS", "EXT 204"), ("ELEC", "EXT 231"), ("MET", "EXT 260"), ("GATES", "EXT 118")], [(20, 330, "ELEC NIGHTS: 239", 15, blu)])
    sheet("notam", "NOTAM  KHDB", ["TWY L N OF 27L EDGE", " LTS U/S", "", "CRANE 1.2NM SE 210FT", " LGTD", "", "ILS 09L GP CHECK", " TUE 0100-0400", "", "STAND 34 CLSD WIP", "", "BIRD ACT SHORELINE", " DAWN AND DUSK"], [], (243, 240, 226))
    sheet("paper", "SHIFT LOG", ["0548 TWR OPEN", "0552 LTG CHECK OK", "0610 PAPI 09R DIM", "0618 ELEC ADVISED", "0641 RWY INSP DONE", "0702 FIRST DEP MBA120", "0715 BIRDS A6 OPS ADV", "0733 VIS 6 KM HAZE"], [(18, 230, "0750 ELEC ON SITE", 13, blk), (18, 256, "0811 GO-AROUND 27R", 13, blk), (18, 280, " (DEER!)", 13, blk)])
    x, y, w, h = rect("pad", (247, 242, 200), 3)
    for i in range(17): line(x + 6, y + 40 + i * 21, x + w - 6, y + 40 + i * 21, (170, 190, 208), 1)
    line(x + 38, y + 4, x + 38, y + h - 4, (214, 130, 124), 1.2)
    for i, s in enumerate(["MBA214 27L A1", "NTC157 AFTER HVY", "ALB88 RTN GATE 9", "WIND 280/12", "", "CALL MUM", "MILK"]): write(d, x + 48, y + 26 + i * 42, s, 15, blu if i < 4 else blk, 2)
    x, y, w, h = rect("lightgun", (248, 248, 244), 3); txt(x + 12, y + 8, "LIGHT GUN SIGNALS", "b", 15); txt(x + 130, y + 32, "GROUND", "b", 10); txt(x + 235, y + 32, "IN FLIGHT", "b", 10)
    for i, (n, c, a, b) in enumerate([("STEADY GREEN", (30, 160, 80), "Cleared takeoff", "Cleared to land"), ("FLASH GREEN", (30, 160, 80), "Cleared to taxi", "Return to land"), ("STEADY RED", (200, 40, 36), "Stop", "Give way, circle"), ("FLASH RED", (200, 40, 36), "Clear the runway", "Do not land"), ("FLASH WHITE", (250, 250, 250), "Return to start", "-"), ("RED / GREEN", (220, 150, 30), "Use caution", "Use caution")]):
        yy = y + 50 + i * 33; box(x + 10, yy, x + 32, yy + 22, c, (60, 60, 60)); txt(x + 40, yy + 5, n, "b", 10.5); txt(x + 130, yy + 5, a, "r", 10.5); txt(x + 235, yy + 5, b, "r", 10.5)
    # a child's drawing of the tower
    x, y, w, h = rect("doodle", (250, 250, 246), 3)
    for i in range(38): line(x + 6, y + 214 + R.uniform(0, 26), x + w - 6, y + 214 + R.uniform(0, 26), (96, 176, 84), 2.5)
    d.ellipse([(x + 270) * SS, (y + 14) * SS, (x + 322) * SS, (y + 66) * SS], fill=(248, 206, 62))
    for i in range(9): a = i * 0.7; line(x + 296 + 32 * math.cos(a), y + 40 + 32 * math.sin(a), x + 296 + 46 * math.cos(a), y + 40 + 46 * math.sin(a), (248, 196, 52), 4)
    for a, b, c, e in ((60, 214, 66, 90), (96, 214, 90, 90), (40, 90, 118, 88), (40, 90, 52, 52), (118, 88, 106, 52), (50, 52, 108, 50)): line(x + a, y + b, x + c, y + e, (60, 66, 90), 4)
    d.polygon([((x + a) * SS, (y + b) * SS) for a, b in ((150, 120), (240, 96), (262, 104), (252, 116), (160, 138))], fill=(220, 74, 62)); line(x + 200, y + 116, x + 176, y + 160, (220, 74, 62), 8); line(x + 154, y + 122, x + 140, y + 96, (220, 74, 62), 7)
    write(d, x + 130, y + 182, "MUMMYS TOWER", 17, (70, 80, 170), 3.4)
    for n, c, L in (("stick_y", (250, 228, 110), ["RWY SWAP", "CALL OPS", "FIRST"]), ("stick_p", (246, 160, 176), ["HEADSET 3", "CRACKLES"]), ("stick_b", (150, 204, 236), ["LUNCH?", "12:30"]), ("stick_g", (176, 222, 140), ["GATE 12", "= HEAVY", "ONLY"])):
        x, y, w, h = rect(n, c, 2)
        for i, s in enumerate(L): write(d, x + 10, y + 16 + i * 30, s, 15, blk, 2.1)
    # calendar
    x, y, w, h = rect("calendar", (246, 246, 242), 3); box(x, y, x + w, y + 170, (74, 126, 160))
    for i in range(170): line(x, y + i, x + w, y + i, tuple(int(a + (b - a) * i / 170) for a, b in zip((62, 104, 150), (244, 186, 132))), 1.2)
    d.polygon([((x + a) * SS, (y + b) * SS) for a, b in ((0, 170), (0, 120), (60, 92), (120, 118), (190, 80), (250, 112), (300, 96), (300, 170))], fill=(44, 62, 82)); txt(x + 14, y + 180, "JUNE", "b", 24)
    for i in range(30): c, r = (i + 2) % 7, (i + 2) // 7; txt(x + 32 + c * 40, y + 230 + r * 36, str(i + 1), "r", 15, (180, 40, 36) if c > 4 else (40, 44, 50), "mm")
    for i in range(18): c, r = (i + 2) % 7, (i + 2) // 7; line(x + 20 + c * 40, y + 238 + r * 36, x + 44 + c * 40, y + 222 + r * 36, (60, 80, 150), 1.6)
    for n, s in (("n_TWR", "TOWER"), ("n_GND", "GROUND"), ("n_DEL", "DELIVERY"), ("n_APP", "APPROACH"), ("n_SPR", "SUPERVISOR")): x, y, w, h = rect(n, (24, 30, 36), 3); txt(x + w / 2, y + h / 2, s, "b", 26, (226, 230, 230), "mm")
    x, y, w, h = rect("exit", (20, 124, 72), 3); txt(x + w / 2 + 24, y + h / 2, "EXIT", "b", 50, (236, 255, 240), "mm")
    d.ellipse([(x + 34) * SS, (y + 26) * SS, (x + 48) * SS, (y + 40) * SS], fill=(236, 255, 240))
    for a, b, c, e in ((42, 42, 36, 66), (36, 66, 50, 78), (50, 78, 44, 96), (36, 66, 26, 88), (40, 48, 58, 56), (40, 48, 24, 58)): line(x + a, y + b, x + c, y + e, (236, 255, 240), 6)
    x, y, w, h = rect("crash", (178, 28, 26), 3); txt(x + w / 2, y + 24, "CRASH PHONE", "b", 24, (255, 246, 240), "mm"); txt(x + w / 2, y + 50, "EMERGENCY USE ONLY", "r", 13, (255, 226, 220), "mm")
    for n in ("ext", "extsign"):
        x, y, w, h = rect(n, (244, 240, 232) if n == "ext" else (190, 32, 28), 2); c = (178, 28, 26) if n == "ext" else (250, 246, 240)
        txt(x + w / 2, y + 22, "FIRE", "b", 20, c, "mm"); txt(x + w / 2, y + 44, "CO2 5 KG" if n == "ext" else "EXTINGUISHER", "b", 12 if n != "ext" else 14, c, "mm")
        for i in range(5): line(x + 12, y + 66 + i * 14, x + w - 12, y + 66 + i * 14, c, 2)
    x, y, w, h = rect("doorsign", (250, 206, 40), 2); txt(x + w / 2, y + 30, "CATWALK", "b", 20, (20, 20, 20), "mm"); d.polygon([((x + a) * SS, (y + b) * SS) for a, b in ((65, 50), (96, 104), (34, 104))], fill=(20, 20, 20)); txt(x + w / 2, y + 86, "!", "b", 34, (250, 206, 40), "mm"); txt(x + w / 2, y + 126, "HOLD THE DOOR", "b", 13, (20, 20, 20), "mm"); txt(x + w / 2, y + 146, "IN HIGH WIND", "b", 13, (20, 20, 20), "mm")
    # keyboard legends
    x, y, w, h = rect("keys", (26, 28, 31), 2)
    rows = [list("`1234567890-="), list("QWERTYUIOP[]\\"), list("ASDFGHJKL;'"), list("ZXCVBNM,./")]
    for r, row in enumerate(rows):
        for i, c in enumerate(row): X = x + 8 + (i + [0, 0.5, 0.75, 1.25][r]) * 36; Y = y + 6 + r * 38; box(X, Y, X + 33, Y + 34, (40, 43, 47)); txt(X + 9, Y + 8, c, "r", 13, (206, 210, 212))
    box(x + 150, y + 158, x + 370, y + 192, (40, 43, 47))
    for i in range(4): box(x + 500, y + 6 + i * 38, x + 552, y + 40 + i * 38, (58, 62, 68))
    x, y, w, h = rect("mug", (230, 228, 220), 2); txt(x + w / 2, y + 54, "HDB", "b", 44, (24, 70, 110), "mm"); txt(x + w / 2, y + 98, "TOWER CREW", "b", 15, (24, 70, 110), "mm")
    x, y, w, h = rect("strip", (238, 244, 238), 2); txt(x + 8, y + 5, "MBA214", "mb", 13); txt(x + 8, y + 21, "B789/H", "m", 11); txt(x + 90, y + 5, "27L", "mb", 13); txt(x + 90, y + 21, "4512", "m", 11); txt(x + 150, y + 5, "SALTY2", "m", 11); write(d, x + 206, y + 8, "A1", 14, blk, 2)
    for v in (82, 142, 200): line(x + v, y, x + v, y + h, (60, 60, 60), 1)
    for n, c, s in (("book1", (32, 62, 104), "ORDER 7110"), ("book2", (150, 38, 34), "EMERGENCY"), ("book3", (52, 96, 72), "LOCAL PROCEDURES"), ("book4", (210, 176, 70), "WX")):
        x, y, w, h = rect(n, c, 2); t = Image.new("RGB", (h * SS, w * SS), c); ImageDraw.Draw(t).text((h * SS // 2, w * SS // 2), s, font=f("b", 19), fill=(240, 238, 230), anchor="mm"); im.paste(t.rotate(90, expand=True), (x * SS, y * SS))
    x, y, w, h = rect("keypad", (58, 62, 66), 2)
    for i, c in enumerate("123456789*0#"): X = x + 12 + (i % 3) * 47; Y = y + 10 + (i // 3) * 46; box(X, Y, X + 42, Y + 40, (206, 208, 206)); txt(X + 21, Y + 20, c, "b", 20, anchor="mm")
    x, y, w, h = rect("fridge_note", (252, 250, 240), 2); write(d, x + 12, y + 16, "FISH IN THE", 20, red, 3); write(d, x + 12, y + 50, "MICROWAVE =", 20, red, 3); write(d, x + 12, y + 84, "NIGHT SHIFT", 20, red, 3); write(d, x + 12, y + 124, "- THE MGMT", 14, blk, 2)
    rect("white", (240, 240, 236), 4)
    x, y, w, h = rect("wx", (246, 247, 247), 3); txt(x + 10, y + 8, "SURFACE WIND  JUN", "b", 13); c = (x + w / 2, y + 170)
    for r in (30, 60, 90, 110): d.ellipse([(c[0] - r) * SS, (c[1] - r) * SS, (c[0] + r) * SS, (c[1] + r) * SS], outline=(170, 176, 180), width=SS)
    for i in range(16): a = i * math.pi / 8; r = 25 + 82 * (0.5 + 0.5 * math.cos(a - math.radians(275))) ** 3 + 22 * (0.5 + 0.5 * math.cos(a - math.radians(80))) ** 4; q = [(c[0] + r * math.sin(a + o), c[1] - r * math.cos(a + o)) for o in (-0.13, 0.13)]; d.polygon([(c[0] * SS, c[1] * SS)] + [(u * SS, v * SS) for u, v in q], fill=(74, 130, 172))
    for s, a, b in (("N", 0, -122), ("E", 122, 0), ("S", 0, 122), ("W", -122, 0)): txt(c[0] + a, c[1] + b, s, "b", 13, anchor="mm")
    for i, s in enumerate(["PREVAILING 270-290", "MEAN 9 KT  GUST 24 KT", "FOG DAYS 4"]): txt(x + 14, y + 306 + i * 20, s, "m", 12)
    x, y, w, h = rect("tag", (236, 236, 230), 2); txt(x + w / 2, y + h / 2, "INSP 04/26", "b", 20, anchor="mm")
    x, y, w, h = rect("radar_label", (24, 30, 36), 2); txt(x + w / 2, y + h / 2, "HALDEN APPROACH", "b", 24, (226, 230, 230), "mm")
    x, y, w, h = rect("poster", (226, 214, 190), 2); box(x + 10, y + 10, x + w - 10, y + 214, (232, 140, 78)); d.ellipse([(x + 60) * SS, (y + 60) * SS, (x + 150) * SS, (y + 150) * SS], fill=(248, 206, 120)); d.polygon([((x + a) * SS, (y + b) * SS) for a, b in ((10, 214), (10, 176), (70, 150), (130, 180), (200, 140), (200, 214))], fill=(36, 70, 92))
    d.polygon([((x + a) * SS, (y + b) * SS) for a, b in ((40, 110), (160, 78), (178, 82), (170, 92), (120, 108), (104, 146), (92, 146), (94, 114), (52, 124))], fill=(38, 44, 58)); txt(x + w / 2, y + 238, "HALDEN BAY", "b", 24, (36, 60, 80), "mm"); txt(x + w / 2, y + 266, "BY AIR", "b", 18, (196, 90, 50), "mm")
    im = im.resize((A, A), Image.LANCZOS)
    im.paste(photo(780, 520), (0, 1420))
    im.save(OUT + "/atlas.png")


def photo(w, h):
    """Framed print: an old twin over the bay at sunset."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); v = yy / h; hz = 0.62
    top, mid, low = np.array([58, 76, 118.]), np.array([228, 150, 104.]), np.array([252, 214, 150.])
    t = np.clip(v / hz, 0, 1)[..., None]; sky = np.where(t < 0.6, top + (mid - top) * (t / 0.6) ** 1.4, mid + (low - mid) * (t - 0.6) / 0.4)
    rng = np.random.default_rng(3); n = fbm(max(w, h), 5, rng)[:h, :w]; n2 = nd.zoom(n, (0.35, 1))[:h, :]; n2 = np.pad(n2, ((0, h - n2.shape[0]), (0, 0)), mode="reflect"); cl = np.clip((n2 - 0.52) * 4, 0, 1)[..., None] * np.clip(1 - v / hz, 0, 1)[..., None]; sky = sky * (1 - cl * 0.5) + np.array([250, 188, 150.]) * cl * 0.5
    sx, sy = w * 0.68, h * 0.52; r = np.hypot(xx - sx, yy - sy); sky += np.exp(-(r / 90) ** 1.2)[..., None] * np.array([90, 70, 30.]); sky[r < 17] = [255, 244, 214]
    sea = np.array([70, 74, 98.]) + np.exp(-np.abs(xx - sx) / (20 + (v - hz) * 260))[..., None] * np.array([170, 120, 60.]) * (0.45 + 0.9 * (nd.zoom(rng.random((h, w // 26 + 1)), (1, 26), order=1)[:h, :w] > 0.5))[..., None]
    im = np.where((v > hz)[..., None], sea, sky)
    ridge = hz - 0.035 - 0.05 * np.interp(np.arange(w), np.linspace(0, w, 14), rng.random(14)) - 0.012 * fbm(1024, 6, rng)[7, :w]
    m = (v < hz) & (v > ridge[None, :]); im[m] = im[m] * 0.25 + np.array([62, 58, 84.]) * 0.75
    p = Image.fromarray(np.clip(im, 0, 255).astype(np.uint8)); s = Image.new("L", (w * 4, h * 4), 0); d = ImageDraw.Draw(s)
    k = lambda pts: d.polygon([((230 + x * 1.0) * 4, (170 - y * 1.0 + x * -0.05) * 4) for x, y in pts], fill=255)
    k([(-100, 6), (-92, 12), (-60, 16), (20, 17), (70, 14), (96, 10), (104, 3), (96, -5), (60, -9), (-40, -6), (-96, 2)]); k([(-104, 8), (-86, 8), (-72, 14), (-92, 40), (-104, 42), (-108, 30)]); k([(-10, 0), (40, 0), (12, -34), (-6, -36)]); k([(20, -14), (56, -10), (64, -16), (60, -24), (24, -24)]); d.ellipse([(230 + 63) * 4, (170 + 2) * 4, (230 + 69) * 4, (170 + 36) * 4], fill=150); k([(-116, 12), (-84, 10), (-84, 14), (-112, 17)])
    p.paste(Image.new("RGB", (w, h), (30, 28, 42)), (0, 0), s.resize((w, h), Image.LANCZOS))
    a = np.asarray(p.filter(ImageFilter.GaussianBlur(0.7))).astype(np.float32); a += rng.normal(0, 5, a.shape[:2])[..., None]; a *= (1 - 0.35 * (np.hypot((xx - w / 2) / w, (yy - h / 2) / h) * 1.3) ** 2)[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


# ------------------------------------------------------------------ tiling surfaces
def fbm(n, octs, rng, base=4, fall=0.5):
    """Periodic value noise 0..1."""
    out = np.zeros((n, n), np.float32); amp = 1.0; tot = 0; k = base
    for _ in range(octs):
        if k > n: break
        g = rng.random((k, k)); g = np.pad(g, 3, mode="wrap"); z = nd.zoom(g, n / k, order=3)[int(3 * n / k):int(3 * n / k) + n, int(3 * n / k):int(3 * n / k) + n]
        out += z.astype(np.float32) * amp; tot += amp; amp *= fall; k *= 2
    return np.clip(out / tot, 0, 1)


def blur(a, s): return nd.gaussian_filter(a, s, mode="wrap")


def save(name, col, rough, height, strength):
    """col HxW or HxWx3 0..1 (sRGB), rough 0..1, height in pixels-ish units."""
    if col.ndim == 2: col = np.repeat(col[..., None], 3, 2)
    Image.fromarray((np.clip(np.dstack([col, rough]), 0, 1) * 255).astype(np.uint8), "RGBA").save(f"{OUT}/{name}_a.png")
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength; dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(dx)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(f"{OUT}/{name}_n.png")


def surfaces():
    rng = np.random.default_rng(11); n = 1024; yy, xx = np.mgrid[0:n, 0:n]
    # carpet tiles: 1 texture = 1 m, four 0.5 m tiles laid quarter-turn, tufted loops
    lo = rng.random((n, n)); tuft = blur(lo, 1.6); tuft = (tuft - tuft.min()) / np.ptp(tuft); rib = 0.5 + 0.5 * np.sin(xx * 2 * np.pi / 16); ribv = 0.5 + 0.5 * np.sin(yy * 2 * np.pi / 16); q = ((xx < 512) ^ (yy < 512)); r = np.where(q, rib, ribv)
    seam = np.minimum(np.minimum(xx % 512, 511 - xx % 512), np.minimum(yy % 512, 511 - yy % 512)); sm = np.clip(seam / 3.0, 0, 1)
    fleck = blur((rng.random((n, n)) > 0.985).astype(float), 1.4) * 4; big = fbm(n, 5, rng); h = tuft * 0.8 + r * 0.45
    c = (0.62 + 0.3 * (h - 0.6) + 0.16 * (big - 0.5) + np.where(q, 0.03, -0.03)) * (0.72 + 0.28 * sm); col = np.dstack([c + fleck * 0.10, c + fleck * 0.08, c + fleck * 0.02])
    save("carpet", col, 0.93 + 0 * c, h * (0.4 + 0.6 * sm), 2.6)
    # acoustic ceiling: 1.2 m, 2 x 2 tiles, T grid, fissures and pinholes
    pin = (rng.random((n, n)) > 0.9965).astype(float); pin = np.clip(blur(pin, 1.5) * 9, 0, 1); fis = np.clip((fbm(n, 6, rng, 24, 0.7) - 0.66) * 9, 0, 1); seam = np.minimum(np.minimum(xx % 512, 511 - xx % 512), np.minimum(yy % 512, 511 - yy % 512)); grid = (seam < 9).astype(float); rev = ((seam >= 9) & (seam < 14)).astype(float)
    c = 0.80 - pin * 0.42 - fis * 0.14 - rev * 0.4 + grid * 0.10 + 0.05 * (fbm(n, 6, rng) - 0.5); save("ceiling", np.where(grid > 0, 0.86, c), np.where(grid > 0, 0.45, 0.95), blur(-pin * 1.6 - fis * 0.8 - rev * 3 + grid * 1.2, 0.7), 1.6)
    n = 512; yy, xx = np.mgrid[0:n, 0:n]
    # woven fabric: 1 texture = 8 cm
    p = 2 * np.pi / 32; w1 = np.abs(np.sin(xx * p)) ** 0.6; w2 = np.abs(np.sin(yy * p)) ** 0.6; ov = (np.sin(xx * p) * np.sin(yy * p) > 0); h = np.where(ov, w1 * (0.6 + 0.4 * np.abs(np.cos(yy * p))), w2 * (0.6 + 0.4 * np.abs(np.cos(xx * p)))); h = blur(h + 0.16 * rng.random((n, n)), 0.8)
    save("fabric", 0.45 + 0.5 * h + 0.10 * (fbm(n, 5, rng) - 0.5), 0.92 + 0 * h, h, 2.4)
    # brushed metal, streaks along U
    s = nd.gaussian_filter1d(rng.random((n, n)), 60, axis=1, mode="wrap"); s = (s - s.mean()) / s.std(); save("brushed", np.clip(0.86 + s * 0.022, 0, 1), np.clip(0.34 + s * 0.05, 0, 1), s, 0.10)
    # powder coat / moulded plastic: fine orange peel
    h = blur(rng.random((n, n)), 2.4); h = (h - h.mean()) / h.std(); sc = fbm(n, 5, rng); save("coat", 0.90 + 0.05 * (sc - 0.5), np.clip(0.52 + 0.16 * (sc - 0.5) + h * 0.01, 0, 1), h, 0.16)
    # laminate desk: faint speckle, handled smoother patches
    sp = blur(rng.random((n, n)), 0.9); sp = (sp - sp.mean()) / sp.std(); w = fbm(n, 6, rng, 3); save("laminate", 0.80 + sp * 0.022 + 0.05 * (w - 0.5), np.clip(0.46 + 0.30 * (w - 0.5), 0, 1), sp, 0.05)
    # rubber stud / anti-slip tread
    st = np.exp(-(((xx % 64) - 32.0) ** 2 + ((yy % 64) - 32.0) ** 2) / 150.0); save("rubber", 0.7 + 0.12 * st + 0.1 * (fbm(n, 6, rng) - 0.5), 0.78 - 0.18 * st, blur(np.clip(st * 1.6, 0, 1), 1), 2.0)
    n = 1024; yy, xx = np.mgrid[0:n, 0:n]
    # exterior concrete: 1 texture = 4 m, board joints every metre, tie holes, streaks
    big = fbm(n, 8, rng, 3, 0.62); streak = nd.gaussian_filter1d(fbm(n, 7, rng, 16, 0.7), 40, axis=0, mode="wrap"); j = np.minimum(yy % 256, 255 - yy % 256); jv = np.minimum(xx % 512, 511 - xx % 512); jn = np.minimum(j, jv); ho = np.exp(-(((xx % 256) - 128.0) ** 2 + ((yy % 256) - 128.0) ** 2) / 16.0); pit = np.clip(blur((rng.random((n, n)) > 0.9985).astype(float), 1.0) * 5, 0, 1)
    c = 0.70 + 0.14 * (big - 0.5) + 0.22 * (streak - streak.mean()) - 0.18 * np.exp(-jn / 1.6) - 0.35 * ho - 0.14 * pit; save("concrete", np.dstack([c * 1.0, c * 0.985, c * 0.955]), 0.86 + 0 * c, blur(-np.exp(-jn / 1.8) * 2.4 - ho * 2.5 - pit * 1.2 + big * 1.2, 0.7), 1.5)
    # oak veneer: 1 texture = 1 m, grain along U
    y = yy / n + 0.035 * nd.gaussian_filter1d(fbm(n, 4, rng, 3), 60, axis=1, mode="wrap"); g = np.zeros((n, n)); 
    for k, a in ((7, 0.5), (19, 0.35), (53, 0.25), (131, 0.2)): g += a * np.sin(2 * np.pi * (k * y + rng.random()))
    fine = nd.gaussian_filter1d(rng.random((n, n)), 26, axis=1, mode="wrap"); fine = (fine - fine.mean()) / fine.std(); pore = np.clip(fine - 1.7, 0, 1); t = np.clip(0.5 + g * 0.22 + fine * 0.10, 0, 1)[..., None]
    col = np.array([0.56, 0.40, 0.26]) * (1 - t) + np.array([0.75, 0.58, 0.40]) * t - pore[..., None] * 0.22; save("oak", col, np.clip(0.48 + 0.1 * pore, 0, 1), -pore + 0.2 * g, 0.6)
    # diamond plate for the catwalk: 1 texture = 0.4 m
    n = 512; yy, xx = np.mgrid[0:n, 0:n]; h = np.zeros((n, n))
    for i in range(8):
        for k in range(8):
            cx, cy = i * 64 + 32, k * 64 + 32; dx = (xx - cx + n / 2) % n - n / 2; dy = (yy - cy + n / 2) % n - n / 2; a = math.pi / 4 * (1 if (i + k) % 2 else -1); u = dx * math.cos(a) + dy * math.sin(a); v = -dx * math.sin(a) + dy * math.cos(a); h = np.maximum(h, np.clip(1.15 - (np.abs(u / 26) ** 2 + np.abs(v / 7.5) ** 2), 0, 1))
    g = fbm(n, 6, rng); save("plate", 0.62 + 0.14 * h + 0.18 * (g - 0.5), np.clip(0.62 - 0.2 * h + 0.2 * (g - 0.5), 0, 1), blur(np.clip(h * 2, 0, 1), 1.0), 1.8)
    # leaf: 1 texture = one leaf (u across, v along)
    u = (xx / n - 0.5) * 2; v = yy / n; vein = np.abs(np.sin((v * 13 - np.abs(u) * 2.2) * np.pi)) ** 0.25; mid = np.clip(np.abs(u) * 14, 0, 1); lum = (0.55 + 0.35 * vein) * (0.7 + 0.3 * mid) * (0.9 + 0.2 * fbm(n, 5, rng)); band = 0.75 + 0.35 * np.clip(np.sin(v * 46 + 2 * fbm(n, 4, rng) * 5), -1, 1) * 0.5
    save("leaf", np.dstack([lum * 0.40 * band, lum * 0.66 * band, lum * 0.32 * band]), 0.42 + 0 * lum, blur(vein * 1.5 + mid * 2, 1.2), 1.2)


def imports():
    """Import settings: GPU-compressed with mipmaps, normal maps flagged. (Godot fills in the rest.)"""
    for fn in sorted(os.listdir(OUT)):
        if not fn.endswith(".png"): continue
        p = OUT + "/" + fn + ".import"; t = open(p).read() if os.path.exists(p) else '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=false\ndetect_3d/compress_to=1\n'
        for k, v in {"compress/mode": 2, "compress/high_quality": "true" if fn.startswith("atlas") else "false", "compress/normal_map": 1 if fn.endswith("_n.png") else 2, "mipmaps/generate": "true", "detect_3d/compress_to": 0}.items(): t = re.sub(r"(?m)^" + re.escape(k) + "=.*$", f"{k}={v}", t)
        open(p, "w").write(t)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    if len(sys.argv) < 2 or sys.argv[1] == "atlas": atlas()
    if len(sys.argv) < 2 or sys.argv[1] == "surf": surfaces()
    imports()
