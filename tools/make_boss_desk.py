"""The boss desk on the raised deck of the cab: a wide curved desk of dark oiled walnut, one bent wall of glass in two rows round the chair, and in front of it a single low
ledge of black metal: keyboard and trackpad in the middle, real equipment left and right (runway keys, runway lights, alarms, camera stick, generators) and the three telephones.
Everything one says, plans or decides happens on the glass; only what is a real switch in a real tower is a switch here.
Writes assets/boss/boss_desk.glb, assets/boss/atlas.png and boss/desk_places.gd.   python3 tools/make_boss_desk.py [--samples=64 | --nobake]

Frame (metres): the origin is on the deck, straight below the head of whoever sits there. x right, y up, z back; that person looks along -z.
The desk has three straight faces, joined with mitres: L (turned 42 degrees), M, R. Inside a face x runs along it and z is the same as in the middle one, so one profile
serves all three. On the console a place is (x along the face, v up the slope from its front edge). boss/desk_top.gd and boss/console.gd read the places from
boss/desk_places.gd: change them here, not there.

What has to stay visible: from the eye (EYE above the deck) the near edge of runway 27L lies 10.0 degrees below the horizon; nothing of the desk may reach higher."""
import os, sys, math, random
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
from make_tower_lib import *
import make_tower_props as P
OUT = ROOT + "/assets/boss"; os.makedirs(OUT, exist_ok=True); R = random.Random(11); P.R = R

TURN = 42.0
OFFX, OFFZ = .240, .118                                         # how far the side faces stand out: OFFZ makes the bend wider
FACE = {"L": RY(TURN) @ T(-OFFX, 0, -OFFZ), "M": Matrix.Identity(4), "R": RY(-TURN) @ T(OFFX, 0, -OFFZ)}
TOP = .694                                                        # the wood
EYE = 1.41                                                        # the head of whoever sits there; the chair is a high one with a ring for the feet
LOOK = 25.0                                                       # and he looks so many degrees down: console, screens and the runways above them are in one picture
FRONT = -.335                                                     # the front edge of the wood
WING = .69                                                        # half length of the side faces, outwards
PL = .003                                                         # thickness of the plates for the switches
K = 1.04                                                          # the screens stand a little further away than in the plan, so they are a little larger: the type looks the same
C35, S35, C55, S55 = (f(math.radians(a)) for a in (35, 55) for f in (math.cos, math.sin))

# ---- the console: one sloped panel, front edge at CZ, CY, CD deep, 12 degrees steep
CZ, CY, CD, SLOPE = -.405, .704, .195, 12.0; CC, CS = math.cos(math.radians(SLOPE)), math.sin(math.radians(SLOPE)); CEND = .4905
def slope(v): return (CZ - v * CC, CY + v * CS)                    # z, y of a place on it
# plates: (face, x of the middle, v of the middle, width, depth), one row. Middle: keyboard and trackpad, the crash alarm beside them. Left what belongs to the field, right power and telephones
V, D = .0975, .165
GROUPS = {"evacuate": ("L", -.386, V, .096, D), "fuel": ("L", -.286, V, .090, D), "cameras": ("L", -.149, V, .170, D), "lights": ("L", .003, V, .120, D), "runways": ("L", .160, V, .180, D),
          "crash": ("M", -.2450, V, .092, D), "keyboard": ("M", 0, V, .330, D), "trackpad": ("M", .2450, V, .138, D),
          "power": ("R", -.160, V, .180, D), "room": ("R", .000, V, .130, D), "phone_2": ("R", .1530, V, .146, D), "phone_1": ("R", .3040, V, .146, D), "red_line": ("R", .4300, V, .096, D)}
# in the two corners where the faces meet there is room for one round thing each: the microphone and the brightness of the desk. (side, v)
CORNERS = {"mic_neck": (-1, .118), "bright": (1, .080)}

# id: (face, x along it, y, z, tilt from flat, width, height). Two rows of glass that close up to one wall, and a thin line of figures along its upper edge. In pixels, PX m each
PX = .000468; LOW, UPP, BAR = 770, 467, 100; ENDX = .4585                                     # ENDX: the wall ends here, on both sides
ROWS = {"low": {"L": (("boss_people", 640), ("boss_gates", 960)), "M": (("boss_incidents", 1644),), "R": (("boss_phone", 800), ("boss_systems", 800))},
        "up": {"L": (("boss_sky", 760), ("boss_camera", 1120)), "M": (("boss_airport", 2120),), "R": (("boss_next", 1908),)},
        "bar": {"L": (("boss_bar_l", 1908),), "M": (("boss_bar", 2120),), "R": (("boss_bar_r", 1908),)}}
RES = {}
def rows():
    z1, y1 = slope(CD); b = (z1 - .0178, y1 + .0132); out = {}
    def line(h, t, gap, t2):
        nonlocal b; c, s_ = math.cos(math.radians(t)), math.sin(math.radians(t)); top = (b[0] - h * c, b[1] + h * s_); mid = ((b[0] + top[0]) / 2, (b[1] + top[1]) / 2); a = math.radians((t + t2) / 2); b = (top[0] - gap * math.cos(a), top[1] + gap * math.sin(a)); return mid, top
    for row, h, t, gap, t2 in (("low", LOW, 35, .014, 55), ("up", UPP, 55, .0125, 55), ("bar", BAR, 55, 0, 55)):
        (z, y), top = line(h * PX, t, gap, t2); LINE[row] = ((z + h * PX / 2 * math.cos(math.radians(t)), y - h * PX / 2 * math.sin(math.radians(t))), top)
        for f, ids in ROWS[row].items():
            w = sum(i[1] for i in ids) * PX + .0125 * (len(ids) - 1); x = {"L": -ENDX + .018, "M": -w / 2, "R": ENDX - .018 - w}[f]
            for i, px in ids: out[i] = (f, round(x + px * PX / 2, 4), round(y, 4), round(z, 4), t, round(px * PX, 5), round(h * PX, 5)); RES[i] = (px, h); x += px * PX + .0125
    return out
LINE = {}
SCREENS = rows()
PHONES = ("phone_2", "phone_1", "red_line"); PHONE = (.146, .176, .010); LAMP = ("L", -.632, -.735); LAMP_HEAD = (-.560, TOP + .300, -.545); MUG = ("L", -.545, -.690); BOOK = ("L", -.592, -.480, .176, .121); NAME = ("R", .590, -.735); PAPER = ("R", .590, -.560)
CHAIR = (0, 0, .07)

def m_(z): return (OFFZ - (1 - math.cos(math.radians(TURN))) * z) / math.sin(math.radians(TURN))                 # half length of the middle face at the mitre
def s_(z): return -math.cos(math.radians(TURN)) * m_(z) - math.sin(math.radians(TURN)) * z + OFFX                       # how far a side face reaches towards the mitre
def on(face_, x, y, z): return FACE[face_] @ T(x, y, z)
def con(face_, x, v, up=0.0): z, y = slope(v); return FACE[face_] @ T(x, y, z) @ RX(SLOPE) @ T(0, up, 0)                 # a thing on the console: y straight out of the metal
def corner(side, v, up=0.0): z, y = slope(v); return T(side * m_(z), y, z) @ RY(-side * TURN / 2) @ RX(SLOPE * 1.07) @ T(0, up, 0)
def flat_on(face_, x, z, up=0.0): return FACE[face_] @ T(x, TOP + up, z)                                               # a thing on the wood: y up
def tilt(face_, x, y, z, deg): return FACE[face_] @ T(x, y, z) @ RX(-(90 - deg))                                        # a surface seen from the chair: local +z is its front
def glob(face_, x, z): v = FACE[face_] @ Vector((x, 0, z)); return (v.x, v.z)
def loc(face_, x, z): v = FACE[face_].inverted() @ Vector((x, 0, z)); return (v.x, v.z)

# ------------------------------------------------------------------ prints
def _keys():
    """(x, y, width, name) of every key, in steps of one key"""
    out = [(i * 15 / 14, 0, 15 / 14, t) for i, t in enumerate(["esc"] + ["F%d" % n for n in range(1, 13)] + [""])]
    for y, x, row in ((1, 0, "` 1 2 3 4 5 6 7 8 9 0 - = delete:2"), (2, 0, "tab:1.5 Q W E R T Y U I O P [ ] \\:1.5"), (3, 0, "caps:1.75 A S D F G H J K L ; ' return:2.25"), (4, 0, "shift:2.25 Z X C V B N M , . / shift:2.75"), (5, 0, "fn ctrl opt:1.25 cmd:1.25 _:5 cmd:1.25 opt:1.25 < v >")):
        for q in row.split(" "): t, _, w = q.partition(":"); w = float(w or 1); out.append((x, y, w, "" if t == "_" else t)); x += w
    return out
KEYS = _keys()
ATL = {"log": (0, 0, 820, 560), "name": (0, 580, 820, 150), "sheet": (840, 0, 600, 430), "note": (840, 450, 420, 280), "mug": (1280, 450, 160, 160), "tag": (1280, 620, 160, 60), "keys": (0, 760, 1400, 560)}; AW, AH = 1448, 1330
def uv(n): x, y, w, h = ATL[n]; return (x / AW, y / AH, (x + w) / AW, (y + h) / AH)
def atlas():
    from PIL import Image, ImageDraw, ImageFont
    from make_tower_tex import write
    S_ = 2; im = Image.new("RGB", (AW * S_, AH * S_), (40, 24, 16)); d = ImageDraw.Draw(im)
    F = lambda s, b=True: ImageFont.truetype(ROOT + "/assets/fonts/" + ("B612-Bold.ttf" if b else "B612-Regular.ttf"), int(s * S_))
    def txt(x, y, s, size, col, a="mm", b=True): d.text((x * S_, y * S_), s, font=F(size, b), fill=col, anchor=a)
    def box(n, col, grow=0): x, y, w, h = ATL[n]; d.rectangle([(x - grow) * S_, (y - grow) * S_, (x + w + grow) * S_, (y + h + grow) * S_], fill=col); return x, y, w, h
    x, y, w, h = box("log", (43, 27, 19), 6); gold = (196, 158, 92)
    d.rounded_rectangle([(x + 34) * S_, (y + 34) * S_, (x + w - 34) * S_, (y + h - 34) * S_], 14 * S_, outline=gold, width=3 * S_); d.rounded_rectangle([(x + 46) * S_, (y + 46) * S_, (x + w - 46) * S_, (y + h - 46) * S_], 9 * S_, outline=gold, width=1 * S_)
    txt(x + w / 2, y + 225, "LOGBOOK", 78, gold); txt(x + w / 2, y + 300, "Halden Tower", 34, gold, b=False); d.line([(x + 290) * S_, (y + 350) * S_, (x + w - 290) * S_, (y + 350) * S_], fill=gold, width=2 * S_); txt(x + w / 2, y + 392, "Shift boss", 30, gold, b=False)
    x, y, w, h = box("name", (188, 150, 86), 6); dark = (38, 28, 16); d.rectangle([(x + 9) * S_, (y + 9) * S_, (x + w - 9) * S_, (y + h - 9) * S_], outline=(120, 90, 44), width=2 * S_); txt(x + w / 2, y + h / 2 - 2, "SHIFT BOSS", 74, dark)
    x, y, w, h = box("sheet", (232, 229, 220), 4); ink = (40, 42, 46); txt(x + 28, y + 40, "Weather for tonight", 27, ink, "lm"); d.line([(x + 28) * S_, (y + 66) * S_, (x + w - 28) * S_, (y + 66) * S_], fill=ink, width=2 * S_)
    for i, (a, b_) in enumerate((("16", "Dry, wind from the west"), ("18", "First showers"), ("19", "Thunder near the field"), ("21", "Cloud goes up, wet runways"), ("23", "Mist over the harbour"))): txt(x + 28, y + 104 + i * 43, a, 24, (150, 60, 40), "lm"); txt(x + 92, y + 104 + i * 43, b_, 23, ink, "lm", False); d.line([(x + 28) * S_, (y + 126 + i * 43) * S_, (x + w - 28) * S_, (y + 126 + i * 43) * S_], fill=(196, 192, 182), width=S_)
    pen_ = (24, 50, 128); write(d, (x + 330) * S_, (y + 330) * S_, "drains first!", 34 * S_, pen_, 3.2 * S_, random.Random(3)); d.arc([(x + 82) * S_, (y + 168) * S_, (x + 412) * S_, (y + 212) * S_], 0, 360, fill=pen_, width=3 * S_)
    x, y, w, h = box("note", (238, 214, 116), 4); rn = random.Random(8)
    for i, t in enumerate(("Coffee for the", "technicians after", "the storm")): write(d, (x + 30) * S_, (y + 56 + i * 66) * S_, t, 40 * S_, (40, 38, 60), 3.6 * S_, rn)
    x, y, w, h = box("mug", (24, 44, 62)); txt(x + w / 2, y + h / 2, "11", 84, (226, 222, 210)); box("tag", (226, 222, 210))
    x, y, w, h = box("keys", (30, 31, 34), 4); u = w / 15.0
    for kx, ky, kw, t in KEYS:
        if t: txt(x + (kx + kw / 2) * u, y + (ky + .5) * u, t, 19 if len(t) > 1 else 30, (214, 216, 218), "mm", False)
    im.resize((AW, AH), Image.LANCZOS).save(OUT + "/atlas.png")
def decal(sc, name, w, m, mat="print"): x, y, pw, ph = ATL[name]; sc.decal(w, w * ph / pw, uv(name), mat, m)

# ------------------------------------------------------------------ shapes
def slat(sc, size, mat, m, bevel=.002, **k):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); o = Vector((R.uniform(0, 3), R.uniform(0, 3), R.uniform(0, 3)))
    for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2, affect='EDGES', clamp_overlap=True)
    for v in bm.verts: v.co += o
    sc.emit(bm, mat, m @ Matrix.Translation(-o), **k)

def sweep(sc, prof, mat, ends=(-.374, .374), closed=False, inset=0.0, only="LMR", **k):
    """A profile [(z, y), ...] drawn along the three faces and mitred at the corners. The surface faces the side on the left of the way the profile runs, seen from the right end."""
    n = len(prof)
    for f in only:
        bm = bmesh.new(); A = []; B = []
        for z, y in prof:
            a = {"L": ends[0], "M": -m_(z) + inset, "R": -s_(z) + inset}[f]; b = {"L": s_(z) - inset, "M": m_(z) - inset, "R": ends[1]}[f]; A.append(bm.verts.new((a, y, z))); B.append(bm.verts.new((b, y, z)))
        for i in range(n if closed else n - 1): j = (i + 1) % n; bm.faces.new([A[i], B[i], B[j], A[j]])
        sc.emit(bm, mat, FACE[f], smooth=30.0, **k)

def front_curve(cut=.185, step=.022):
    """The front edge of the wood, from the left wing to the right one, in the frame of the desk: straight in front of every face, with a wide round where the faces meet."""
    k = m_(FRONT); q = s_(FRONT); out = []
    def line(a, b): n = max(1, int(math.dist(a, b) / step)); out.extend((a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n))
    def bend(a, c, b, n=16): out.extend(((1 - t) ** 2 * a[0] + 2 * t * (1 - t) * c[0] + t * t * b[0], (1 - t) ** 2 * a[1] + 2 * t * (1 - t) * c[1] + t * t * b[1]) for t in (i / n for i in range(n)))
    P_ = [glob("L", -WING + .055, FRONT), glob("L", q - cut, FRONT), glob("L", q, FRONT), glob("M", -k + cut, FRONT), glob("M", k - cut, FRONT), glob("R", -q, FRONT), glob("R", -q + cut, FRONT), glob("R", WING - .055, FRONT)]
    line(P_[0], P_[1]); bend(P_[1], P_[2], P_[3]); line(P_[3], P_[4]); bend(P_[4], P_[5], P_[6]); line(P_[6], P_[7]); out.append(P_[7]); return out

def arc(cx, cz, r, a0, a1, n=8): return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cz + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]

# ------------------------------------------------------------------ the furniture
def desk(sc):
    TESS[0] = .05
    # ---- the wood: three boards with the grain along them, mitred; the wings reach past the screens and round off
    C = front_curve(); k1 = min(range(len(C)), key=lambda i: abs(loc("L", *C[i])[0] - s_(loc("L", *C[i])[1])) + (0 if C[i][0] < 0 else 9)); k2 = len(C) - 1 - k1; back = -.665; far = -.800; r = .055; th = .034
    wing = [(-WING + r - r * math.cos(math.radians(a)), FRONT - r + r * math.sin(math.radians(a))) for a in range(0, 91, 10)][::-1]     # front corner, from the front edge outwards
    wing_b = [(-WING + r - r * math.cos(math.radians(a)), far + r - r * math.sin(math.radians(a))) for a in range(0, 91, 10)]
    left = [loc("L", *p) for p in C[:k1 + 1]]; polyL = left[::-1] + wing + wing_b + [(-ENDX + .03, far), (-ENDX + .03, back), (s_(back), back)]
    for f, poly in (("L", polyL), ("R", [(-x, z) for x, z in polyL][::-1]), ("M", C[k1:k2 + 1][::-1] + [(-m_(back), back), (m_(back), back)])):
        ox, oz = {"L": (.3, .7), "M": (1.55, 1.9), "R": (2.6, 1.2)}[f]; pp = [(x + ox, -z + oz) for x, z in poly]
        if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pp, pp[1:] + pp[:1])) < 0: pp.reverse()
        sc.prism(pp, th, "walnut", FACE[f] @ T(-ox, TOP - th / 2, oz) @ RX(-90), .0022, 2, tess=.034)
    # leather along the edge where the wrists rest, a brass line behind it
    def off(d): 
        out = []
        for i, p in enumerate(C): a, b = C[max(i - 1, 0)], C[min(i + 1, len(C) - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); out.append((p[0] + t.y * d, p[1] - t.x * d))
        return out
    e = off(.018); n = len(e)
    def roll(u, v):                                               # a padded rest, 6 cm wide, flat on top and drawn down over the edge
        i = min(int(u * (n - 1) + .5), n - 1); a, b = e[max(i - 1, 0)], e[min(i + 1, n - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); w = 2 * math.pi * v; end = min(1.0, .30 + 24 * min(u, 1 - u)); q = lambda c, p: math.copysign(abs(c) ** p, c)
        h = -.0300 * q(math.cos(w), .62) * end; y = .0170 * q(math.sin(w), .70) * end; return (e[i][0] + t.y * h, TOP - .0090 + y, e[i][1] - t.x * h)
    sc.surf(roll, n - 1, 26, "leather", smooth=80, tess=0, flip=True)
    for d, y in ((-.0050, TOP + .0066), (.0405, TOP + .0068)):    # two seams along it
        L = off(d)
        for i in range(2, n - 3, 1):
            a, b = Vector((L[i][0], y, L[i][1])), Vector((L[i + 1][0], y, L[i + 1][1])); cnt = max(1, int((b - a).length / .0075))
            for q in range(cnt): p0 = a + (b - a) * ((q + .18) / cnt); p1 = a + (b - a) * ((q + .82) / cnt); sc.rod(p0, p1, .00055, "thread", 5, tess=0)
    I0, I1 = off(.0560), off(.0580); sc.surf(lambda u, v: ((I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][0], TOP + .00025, (I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][1]), n - 1, 1, "brass", tess=0)
    # ---- the console: a black metal housing set into the wood, bent like the screens; the plates of the groups lie on it (console_plates)
    (z0, y0), (z1, y1) = slope(0), slope(CD); sweep(sc, [(z0, TOP - .001), (z0, y0 - .0022), (z0 - .0008, y0 - .0005), slope(.0028), slope(CD - .002), (z1, y1 - .001), (z1, TOP - .001)], "black_metal", (-CEND, CEND), tess=.045)
    for s in (-1, 1): sc.prism([(-z, y) for z, y in ((CZ + .006, TOP - .001), (CZ + .006, CY + .0045), (CZ + .002, CY + .0070), (z1 - .004, y1 + .0072), (z1 - .008, y1 + .0040), (z1 - .008, TOP - .001))], .0150, "walnut", FACE["L" if s < 0 else "R"] @ T(s * (CEND + .0075), 0, 0) @ RY(90), .0020, 2, tess=.05)
    # ---- the screen wall: one black metal body bent round the chair
    q = lambda p, t, d=.0055: (p[0] - d * math.sin(math.radians(t)), p[1] - d * math.cos(math.radians(t))); E = LINE["bar"][1]; e_ = lambda dz, dy: (E[0] + dz, E[1] + dy); ends = (-ENDX, ENDX)
    low0, low1, up1 = q(LINE["low"][0], 35), q((LINE["low"][1][0] - .0057, LINE["low"][1][1] + .0040), 35), q(e_(-.0057, .0081), 55)
    faceline = [(z1 - .0007, y1 - .001), (z1 - .0007, y1 + .0066), (z1 - .0029, y1 + .0086), low0, low1, up1]
    cap = [e_(-.0083, .0097), e_(-.0143, .0102), e_(-.0203, .0077), e_(-.0233, .0027)]; rear = [e_(-.0203, -.0453), (-1.0550, .9300), (-.9850, .7000), (-.9700, .6560), (-.6500, .6560), (-.6500, TOP - .036)]
    sweep(sc, faceline + cap + rear, "black_metal", ends, tess=.045)
    # the foot of the wall glows: a thin opal line washes over the ledge from behind
    sweep(sc, [(z1 - .0003, y1 + .0014), (z1 - .0003, y1 + .0052)], "opal", ends, tess=.05)
    # a slim lip along the top of the wall with a light under it: it shines down on the keys and never into the eyes; it ends above the glass of the bars and below the view of the runway
    sweep(sc, [e_(.0011, .0153), e_(.0019, .0145), e_(.0019, .0059), e_(.0013, .0053), e_(-.0103, .0053), e_(-.0143, .0097), e_(-.0123, .0153)], "bezel", ends, True, tess=.05); sweep(sc, [e_(-.0083, .0050), e_(.0001, .0050)], "opal", ends, tess=.05)
    # air slots in the back, and a brass line under the cap
    for f, half in (("L", .30), ("M", .30), ("R", .30)):
        for row in range(4):
            y = .830 + row * .013; z = -1.055 - (y - .93) * .333 - .0012
            for i in range(9): sc.box((.045, .0035, .0016), "shadow", FACE[f] @ T(-half + .075 * i, y, z), 0, tess=0)
    sweep(sc, [e_(-.0237, -.0008), e_(-.0229, -.0031)], "brass", ends, tess=0)
    # bezels
    for i, (f, x, y, z, t, w, h) in SCREENS.items(): frame(sc, w, h, .0056, .010, "bezel", tilt(f, x, y, z, t), .004, .0028, .0014, False, tess=.06)
    # speakers in the corners between the faces: round holes in a small plate; the technicians speak from here
    for s in (-1, 1):
        z0, y0 = -1.0060, 1.0830; a = Vector((s * m_(z0), y0, z0)); m = T(*a) @ RY(-s * TURN / 2) @ RX(-35) @ T(0, 0, .0095)
        sc.rbox((.060, .132, .004), .012, "bezel", m, .0012, tess=0)
        for r_ in range(13):
            for c_ in range(5): sc.cyl(.0021, .0008, "shadow", m @ T((c_ - 2 + (r_ % 2) * .5 - .25) * .0095, (r_ - 6) * .0090, .0022) @ RX(90), 8, tess=0)
    # ---- walnut cheeks at both ends carry it all, down to the deck
    l1 = LINE["low"][1]; out = [(z1 + .040, TOP - .034), (z1 + .003, y1 + .004), (z1 - .005, y1 + .016), (l1[0] - .0045, l1[1] + .015), e_(-.0033, .0187), e_(-.0133, .0222), e_(-.0263, .0197), e_(-.0333, .0077), e_(-.0303, -.0403), (-1.0650, .9300), (-.9970, .7000), (-.9550, .30), (-.9400, .0), (-.6100, .0), (-.5950, .20), (-.5950, .56)]
    for f, x in (("L", -ENDX - .010), ("R", ENDX + .010)): sc.prism([(-z, y) for z, y in out], .020, "walnut", FACE[f] @ T(x, 0, 0) @ RY(90), .003, 2, tess=.05); [sc.cyl(.0045, .0016, "brass", FACE[f] @ T(x + (.0104 if x > 0 else -.0104), y, z) @ RZ(90), 16, .0004, tess=0) for z, y in ((-.66, .79), (E[0] + .016, E[1] - .040), (-.99, .79))]
    for f, x in (("L", -.6560), ("R", .6560)):                    # the ends of the wings stand on a slab of the same wood
        sc.prism([(-z, y) for z, y in ((-.400, TOP - .034), (-.780, TOP - .034), (-.745, .010), (-.455, .010))], .026, "walnut", FACE[f] @ T(x, 0, 0) @ RY(90), .003, 2, tess=.05); sc.box((.034, .010, .310), "brass", FACE[f] @ T(x, .005, -.600), .002, tess=0)
    for s in (-1, 1):                                             # and two black blades at the mitres
        a = Vector((s * m_(-.80), 0, -.80)); m = T(a.x, 0, a.z) @ RY(-s * TURN / 2); sc.prism([(-.15, .0), (.15, .0), (.18, .655), (-.17, .655)], .022, "black_metal", m @ RY(90), .003, tess=.06); sc.boxa((-.030, 0, -.165), (.030, .010, .165), "brass", .002) if False else sc.box((.050, .008, .34), "brass", m @ T(0, .004, 0), .002, tess=0)
    # ---- a rail under the wood, slats of the same walnut between the legs, light on the deck from below
    for z2, z3, y2, y3 in ((-.500, -.540, .628, .660),): sweep(sc, [(z2, y3), (z2, y2), (z3, y2), (z3, y3)], "black_metal", (-.640, .640), True, tess=.08)
    sweep(sc, [(-.6560, .6545), (-.6680, .6545)][::-1], "opal", tess=.05)
    zb = -.885
    for f, a, b in (("L", -ENDX + .03, s_(zb) - .025), ("M", -m_(zb) + .025, m_(zb) - .025), ("R", -s_(zb) + .025, ENDX - .03)):
        n_ = int((b - a) / .040)
        for i in range(n_): slat(sc, (.560, .026, .016), "walnut", FACE[f] @ T(a + (b - a) * (i + .5) / n_, .350, zb) @ RZ(90), .002, tess=.09)
        for y in (.095, .605): sc.box((b - a, .018, .010), "black_metal", FACE[f] @ T((a + b) / 2, y, zb - .013), .002, tess=.15)
    # ---- cables in order: a tray under the screens, five lines side by side with ties, down one leg into the floor box
    tr = -.760; sweep(sc, [(tr + .055, .632), (tr + .055, .600), (tr - .055, .600), (tr - .055, .632)][::-1], "black_metal", (-.360, .360), inset=.012, tess=.15); sweep(sc, [(tr + .054, .632), (tr + .054, .601), (tr - .054, .601), (tr - .054, .632)], "black_metal", (-.360, .360), inset=.012, tess=.15)
    cols = ("cable_black", "cable_blue", "cable_black", "cable_amber", "cable_black")
    for i, mat in enumerate(cols):
        z = tr + (i - 2) * .013; pts = [on("L", -.33, .608, z).translation, on("L", 0, .608, z).translation, on("L", .30, .608, z).translation, on("M", -.30, .608, z).translation, on("M", 0, .608, z).translation, on("M", .30, .608, z).translation]
        a = Vector((m_(-.80), 0, -.80)); down = T(a.x, 0, a.z) @ RY(-TURN / 2); w = (i - 2) * .013
        pts += [down @ Vector((-.030, .600, w)), down @ Vector((-.022, .52, w)), down @ Vector((-.022, .30, w)), down @ Vector((-.022, .06, w)), down @ Vector((-.050, .018, w * 1.2)), down @ Vector((-.080, .008, w * 1.2))]; sc.tube(smooth([tuple(p) for p in pts], 6), .0042, mat, seg=8, tess=0)
    for f, xs in (("L", (-.24, -.08, .08, .24)), ("M", (-.32, -.16, 0, .16, .32))):
        for x in xs: sc.box((.010, .0115, .066), "cable_tie", on(f, x, .608, tr), .003, tess=0)
    a = Vector((m_(-.80), 0, -.80)); down = T(a.x, 0, a.z) @ RY(-TURN / 2)
    for y in (.50, .38, .26, .14): sc.box((.0115, .010, .066), "cable_tie", down @ T(-.022, y, 0), .003, tess=0)
    sc.rbox((.150, .110, .008), .012, "steel", down @ T(-.105, .004, 0) @ RX(-90), .002, tess=0); sc.rbox((.110, .070, .002), .006, "black_metal", down @ T(-.105, .0090, 0) @ RX(-90), .0006, tess=0)

# ------------------------------------------------------------------ what stands on the wood
def screw(sc, m): sc.lathe([(0, .0011), (.0009, .0011), (.0012, .0014), (.0021, .0013), (.0025, .0006), (.0025, 0)][::-1], "steel", m, 12, tess=0); sc.box((.0032, .0004, .0006), "shadow", m @ T(0, .00145, 0) @ RY(R.uniform(0, 180)), 0, tess=0)

def plate(sc, name):
    """One group of controls: its own plate of dark metal on the black housing, held by four screws. The lettering and the controls come from boss/console.gd."""
    f, x, v, w, d = GROUPS[name]; m = con(f, x, v); sc.rbox((w, d, PL + .001), .0042, "console", m @ T(0, (PL - .001) / 2, 0) @ RX(-90), .0009, 3, tess=.035)
    for a in (-1, 1):
        for b in (-1, 1): screw(sc, m @ T(a * (w / 2 - .0058), PL, b * (d / 2 - .0058)))

def keyboard(sc):
    """A flat black keyboard let into the ledge, white letters on every key; y straight out of the metal."""
    f, x, v, _, _ = GROUPS["keyboard"]; u = .0196; w, d = 15 * u, 6 * u; ax, ay, aw, ah = ATL["keys"]; k = aw / 15.0; g = .0011
    with sc.at(con(f, x, v, PL)):
        sc.rbox((w + .014, d + .014, .0066), .007, "knob_black", T(0, .0033, 0) @ RX(-90), .0020, 3, tess=.05); sc.box((w + .002, .0010, d + .002), "shadow", T(0, .0066, 0), 0, tess=0)
        for kx, ky, kw, t in KEYS:
            cx, cz = (kx + kw / 2) * u - w / 2, (ky + .5) * u - d / 2; hw, hd = kw * u / 2 - g, u / 2 - g; bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); q = [(-1, 1), (1, 1), (1, -1), (-1, -1)]; b_ = .0009
            lo = [bm.verts.new((cx + a * hw, .0068, cz + b * hd)) for a, b in q]; hi = [bm.verts.new((cx + a * (hw - b_), .0092, cz + b * (hd - b_))) for a, b in q]; top = bm.faces.new(hi)
            for l, (a, b) in zip(top.loops, q): l[lay].uv = ((ax + (kx + kw * (.5 + a * .44)) * k) / AW, (ay + (ky + .5 + b * .44) * k) / AH)
            for i in range(4):
                side = bm.faces.new([lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]])
                for l in side.loops: l[lay].uv = ((ax + kx * k + 3) / AW, (ay + ky * k + 3) / AH)
            sc.emit(bm, "print", uv="keep", tess=0, smooth=10)
def trackpad(sc):
    f, x, v, _, _ = GROUPS["trackpad"]
    with sc.at(con(f, x, v, PL)): sc.rbox((.118, .100, .0060), .008, "knob_black", T(0, .0030, 0) @ RX(-90), .0018, 3, tess=0); sc.rbox((.110, .092, .0010), .006, "console", T(0, .0063, 0) @ RX(-90), .0004, 3, tess=0)

def knob60(sc):
    """The heavy knob that walks through the incidents: 60 mm of turned black metal, a fine grip, a steel ring, a hollow for the finger and one white line. y is its axis."""
    keep = sc.group; sc.group = "knob60"; r = .0300; n = 72; star = []
    for i in range(n):
        for o, q in ((0, r - .0012), (.18, r - .0011), (.34, r), (.66, r), (.82, r - .0011)): a = 2 * math.pi * (i + o) / n; star.append((q * math.cos(a), q * math.sin(a)))
    sc.lathe([(r + .0014, 0), (r + .0014, .0016), (r + .0006, .0026), (r - .0010, .0028)], "knob_base", None, 72, tess=0); sc.lathe([(r - .0010, .0026), (r - .0010, .0046)], "steel", None, 72, tess=0)
    sc.prism(star, .0150, "knob_black", T(0, .0121, 0) @ RX(-90), 0, tess=0)
    sc.lathe([(r - .0011, .0190), (r - .0009, .0196), (r - .0009, .0212), (r - .0016, .0222), (r - .0034, .0230)], "steel", None, 72, tess=0, smooth=30)
    sc.lathe([(r - .0034, .0230), (r - .0044, .0232), (.0212, .0228), (.0200, .0222), (.0120, .0216), (0, .0214)], "knob_black", None, 72, tess=0, smooth=50)
    sc.box((.0022, .0007, .0088), "white_line", T(0, .02335, -.0238), .0002, tess=0); sc.lathe([(.0052, .0195), (.0050, .0212), (0, .0209)][1:], "knob_base", T(0, .0012, -.0135), 24, tess=0) if False else None
    sc.group = keep

def stick(sc):
    """The joystick of the cameras. The ring stands on the console ("stick_base"), dome, shaft and handle tilt round the origin ("stick")."""
    keep = sc.group; sc.group = "stick_base"
    sc.lathe([(.0285, 0), (.0285, .0022), (.0276, .0034), (.0236, .0040), (.0226, .0034), (.0222, 0)], "knob_black", None, 56, tess=0, smooth=30)
    for k in range(4): a = math.radians(45 + 90 * k); sc.lathe([(0, .0044), (.0010, .0044), (.0018, .0040), (.0018, .0034)][::-1], "steel", T(.0256 * math.cos(a), 0, .0256 * math.sin(a)), 10, tess=0)
    for k in range(4):                                            # four small arrows of white paint round it
        a = 90 * k; sc.prism([(-.0022, 0), (.0022, 0), (0, .0030)], .0004, "white_line", RY(a) @ T(0, .0003, -.0310) @ RX(-90), 0, tess=0)
    sc.group = "stick"; R_ = .0215
    dome = [(R_ * math.cos(math.radians(a)), R_ * math.sin(math.radians(a)) - .0075) for a in range(8, 74, 6)]; fold = [(r_ + (.0006 if i % 2 else 0), y) for i, (r_, y) in enumerate(dome)]; sc.lathe(fold, "rubber_soft", None, 56, tess=0, smooth=50)
    sc.lathe([(.0064, .0125), (.0060, .0150), (.0056, .0230), (.0066, .0262)], "steel", None, 32, tess=0)
    n = 28; star = []
    for i in range(n):
        for o, q in ((0, .0122), (.25, .0128), (.75, .0128)): a = 2 * math.pi * (i + o) / n; star.append((q * math.cos(a), q * math.sin(a)))
    sc.lathe([(.0066, .0260), (.0112, .0282), (.0122, .0296)], "knob_black", None, 40, tess=0); sc.prism(star, .0190, "knob_black", T(0, .0390, 0) @ RX(-90), 0, tess=0); sc.lathe([(.0122, .0484), (.0124, .0500), (.0112, .0530), (.0085, .0545), (.0070, .0546), (.0068, .0536)], "knob_black", None, 40, tess=0, smooth=50)
    sc.lathe([(.0064, .0532), (.0062, .0556), (.0046, .0566), (0, .0568)], "stick_red", None, 28, tess=0, smooth=50); sc.group = keep

def handset(sc, mat, grp):
    """Lies along z, 19 cm long, ear at -z. y = 0 is what it rests on."""
    keep = sc.group; sc.group = grp; L = .190; ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(min(1, max(0, (x - a) / (b - a))))
    def f(u, v):
        t = 2 * v - 1; at = abs(t); g = max(0.0, 1 - max(0.0, (at - .90) / .10) ** 2.4) ** .5; lift = .0155 * (1 - ss(.46, .72, at)); top = .0400 - .0075 * at * at; hw = (.0165 + .0072 * ss(.42, .74, at)) * (.30 + .70 * g); lo, hi = lift, top; c, hh = (lo + hi) / 2, (hi - lo) / 2 * (.25 + .75 * g); a = 2 * math.pi * u; e = .55
        cs, sn = math.cos(a), math.sin(a); return (hw * math.copysign(abs(cs) ** e, cs), c + hh * math.copysign(abs(sn) ** e, sn), t * L / 2 * (1 if g > 0 else 1))
    sc.surf(f, 28, 44, mat, closed_u=True, smooth=60, tess=0)
    for z in (-1, 1): sc.cyl(.0150, .0014, "shadow", T(0, -.0002, z * .078), 24, .0004, tess=0); [sc.cyl(.0012, .0008, "steel", T(.0085 * math.cos(k * 1.047), -.0010, z * .078 + .0085 * math.sin(k * 1.047)), 8, tess=0) for k in range(6)]
    sc.group = keep

def phone(sc, name):
    f, x, v, w, _ = GROUPS[name]; red = name == "red_line"; d, h = PHONE[1:]; body = "phone_red" if red else "phone_black"
    with sc.at(con(f, x, v)):
        sc.rbox((w, d, h), .008, body, T(0, h / 2, 0) @ RX(-90), .0030, 3, tess=.04); hx = -.013 if red else -.042
        for s in (-1, 1):                                         # two cups that hold the ends of the handset
            sc.rbox((.058, .040, .010), .010, body, T(hx, h + .0045, s * .076) @ RX(-90), .003, 3, tess=0)
            for a in (-1, 1): sc.rbox((.004, .030, .019), .0018, body, T(hx + a * .0275, h + .0110, s * .076) @ RX(-90), .0016, tess=0)
        sc.box((.020, .0030, .050), "shadow", T(hx, h + .0008, 0), .001, tess=0)
        # its cord: a neat coil beside it
        cx = .0335 if red else -.0055; pts = []; turns = 26 if red else 30           # the red one has its lamp and its name in front, so its cord hangs at the back
        for i in range(turns * 9 + 1): a = i / 9 * 2 * math.pi; pts.append((cx + .0046 * math.cos(a), h + .0058 + .0046 * math.sin(a), -.058 + .116 * i / 270 if not red else .042 - .100 * i / (turns * 9)))
        sc.tube(([(hx + .010, h + .010, .086), (cx - .006, h + .006, .080), (cx, h + .006, .066)] + pts[::-1] + [(cx, h + .003, -.066), (cx, h - .002, -.074)]) if not red else ([(hx + .010, h + .010, -.086), (cx - .006, h + .006, -.080), (cx, h + .006, -.066)] + pts[::-1] + [(cx, h + .003, .048), (cx, h - .002, .052)]), .00125, body, seg=5, tess=0)
        if not red:
            sc.rbox((.066, .037, .003), .003, "bezel", T(.0365, h + .0008, -.056) @ RX(-90), .0009, tess=0); sc.box((.0600, .0006, .0305), "shadow", T(.0365, h + .0024, -.056), 0, tess=0)
        for a in (-1, 1): screw(sc, T(a * (w / 2 - .0065), h, d / 2 - .0065)); screw(sc, T(a * (w / 2 - .0065), h, -d / 2 + .0065))

def mic(sc):
    side, v = CORNERS["mic_neck"]
    with sc.at(corner(side, v) @ RY(-6)):
        sc.lathe([(.0215, 0), (.0215, .0030), (.0200, .0048), (.0105, .0060), (.0085, .0080), (.0064, .0190), (.0052, .0200)], "knob_black", None, 40, tess=0, smooth=40); sc.lathe([(.0066, .0100), (.0071, .0106), (.0068, .0124), (.0063, .0128)], "steel", None, 28, tess=0)
        for k in range(3): a = math.radians(120 * k + 30); sc.lathe([(0, .0056), (.0012, .0056), (.0020, .0052), (.0020, .0040)][::-1], "steel", T(.0162 * math.cos(a), 0, .0162 * math.sin(a)), 10, tess=0)
        pts = smooth([(0, .018, 0), (0, .048, -.004), (.001, .082, .001), (.003, .101, .022), (.005, .101, .050)], 14); sc.tube(pts, .0034, "black_metal", seg=10, tess=0)
        for i in range(1, len(pts) - 1):                          # the rings of the goose-neck
            a, b = Vector(pts[i]), Vector(pts[i + 1]); u = (b - a).normalized(); sc.rod(a - u * .0010, a + u * .0010, .0042, "black_metal", 12, .0004, tess=0)
        a, b = Vector(pts[-2]), Vector(pts[-1]); u = (b - a).normalized(); q_ = Vector((0, 1, 0)).rotation_difference(u).to_matrix().to_4x4()
        with sc.at(Matrix.Translation(b) @ q_): sc.lathe([(.0042, 0), (.0066, .003), (.0074, .006), (.0074, .010)], "steel", None, 24, tess=0); sc.lathe([(.0074, .010), (.0102, .013), (.0114, .021), (.0110, .031), (.0080, .038), (0, .0400)], "foam", None, 24, tess=0, smooth=80)
        OUT_["mic_ring"] = [round(c, 4) for c in (sc.M() @ (Matrix.Translation(b) @ q_)).translation]

def lamp(sc):
    f, x, z = LAMP; hx, hy, hz = LAMP_HEAD
    with sc.at(FACE[f]):
        sc.lathe([(0, 0), (.0480, 0), (.0490, .003), (.0470, .010), (.0400, .013), (.0095, .0150), (.0085, .020), (0, .020)][1:], "black_metal", T(x, TOP, z), 40, tess=0); sc.cyl(.0088, .006, "brass", T(x, TOP + .022, z), 24, .001, tess=0)
        elbow = Vector((x - .012, TOP + .235, z - .030)); sc.rod((x, TOP + .02, z), elbow, .0055, "black_metal", 16, tess=0); head = Vector((hx, hy, hz)); sc.rod(elbow, head + Vector((-.004, .008, -.075)), .0050, "black_metal", 16, tess=0)
        for p in (elbow, head + Vector((-.004, .008, -.075))): sc.rod(p + Vector((-.012, 0, 0)), p + Vector((.012, 0, 0)), .0085, "brass", 18, .0012, tess=0)
        d_ = (head - (head + Vector((-.004, .008, -.075)))).normalized(); m = Matrix.Translation(head) @ Vector((0, 0, 1)).rotation_difference(d_).to_matrix().to_4x4(); sc.rbox((.034, .011, .190), .005, "black_metal", m, .002, tess=0); sc.box((.022, .0012, .165), "lamp_opal", m @ T(0, -.0058, .004), 0, tess=0)

def things(sc):
    f, x, z = MUG
    with sc.at(flat_on(f, x, z)): sc.cyl(.048, .003, "leather", T(0, .0015, 0), 40, .001, tess=0); P.mug(sc, T(0, .003, 0), "mug_blue", 215); sc.surf(lambda u, v: (.0407 * math.sin(math.radians(35 + 66 * (u - .5))), .030 + .046 * v, .0407 * math.cos(math.radians(35 + 66 * (u - .5)))), 8, 1, "mug_blue", None, tess=0) if False else None
    f, x, z, w, d = BOOK
    with sc.at(flat_on(f, x, z) @ RY(2.5)):                       # the logbook: a leather cover, cream pages, a ribbon
        for y in (.0012, .0168): sc.rbox((w, d, .0024), .004, "leather_dark", T(0, y, 0) @ RX(-90), .0008, tess=.05)
        sc.box((w - .008, .0135, d - .008), "paper", T(.001, .0090, 0), .0006, tess=0); sc.box((.006, .0180, d), "leather_dark", T(-w / 2 + .001, .0090, 0), .0025, tess=0); decal(sc, "log", w - .010, T(.002, .01815, 0) @ RX(-90)); sc.box((.005, .0006, .030), "phone_red", T(.050, .0098, d / 2 + .010) @ RX(9), 0, tess=0)
    f, x, z = NAME
    with sc.at(flat_on(f, x, z) @ RY(8)): sc.prism([(.000, 0), (.034, 0), (.026, .036), (.012, .036)], .136, "walnut", T(0, 0, .016) @ RY(90), .002, tess=0); decal(sc, "name", .124, T(0, .0187, -.0002) @ RX(-13) @ T(0, 0, .0002)) if False else sc.decal(.124, .0227, uv("name"), "print_brass", T(0, .0180, .0002) @ RX(-12.5) @ T(0, 0, .0009))
    f, x, z = PAPER
    with sc.at(flat_on(f, x, z)):
        for i, (n_, w, t, a, b) in enumerate((("sheet", .128, 6, .004, -.010), ("note", .066, -9, -.014, .034))): q = ATL[n_]; sc.box((w, .0003, w * q[3] / q[2]), "paper", T(a, .0003 + i * .0008, b) @ RY(t), 0, tess=0); decal(sc, n_, w, T(a, .00056 + i * .0008, b) @ RY(t) @ RX(-90))
        P.pen(sc, T(.030, .0012, .046) @ RY(24), "phone_black")

def lids(sc):
    """Flaps over the three buttons that must not be pressed by accident. Origin on the hinge at the back; closed they reach 62 mm towards the user."""
    keep = sc.group
    for grp, mat in (("lid_yellow", "lid_yellow"), ("lid_red", "lid_red"), ("lid_black", "lid_black")):
        sc.group = grp; W, D, H, t = .064, .062, .0435, .0026
        for s in (-1, 1): sc.prism([(0, .0010), (D, .0010), (D, H - .010), (D - .010, H), (.006, H), (0, H - .006)], t, mat, T(s * (W / 2 - t / 2), 0, 0) @ RY(-90), .0008, tess=0)
        sc.box((W, H - .012, t), mat, T(0, (H - .010) / 2 + .001, D - t / 2), .0008, tess=0); sc.box((W, .010, t), mat, T(0, H - .006, t / 2), .0008, tess=0)
        for z0, z1 in ((.004, .013), (D - .021, D - .009)): sc.boxa((-W / 2, H - t, z0), (W / 2, H, z1), mat, .0008, tess=0)
        sc.box((W - .004, .0016, D - .020), "clear_glass", T(0, H - .0016, D / 2), 0, tess=0); sc.box((.026, .003, .009), mat, T(0, .010, D + .0035), .0010, tess=0)
        for s in (-1, 1): sc.rod((s * .027, .0040, -.002), (s * .017, .0040, -.002), .0032, "steel", 14, .0006, tess=0)
    sc.group = keep

def chair(sc):
    """High chair of tan leather in a walnut shell, with a ring for the feet."""
    keep = sc.group; sc.group = "chair"; SEAT = .625
    for k in range(5):
        a = math.radians(72 * k + 18); d = Vector((math.cos(a), 0, math.sin(a))); beam(sc, d * .03 + Vector((0, .125, 0)), d * .315 + Vector((0, .082, 0)), .036, .024, "alu", bevel=.007, tess=0); c = d * .315; sc.cyl(.010, .030, "steel", T(c.x, .068, c.z), 12, tess=0); m = T(c.x, .029, c.z) @ RY(-72 * k - 18 + 40 * (k % 3))
        for s in (-1, 1): sc.cyl(.029, .017, "rubber", m @ T(0, 0, s * .0135) @ RX(90), 22, .005, tess=0)
        sc.box((.050, .020, .042), "phone_black", m @ T(0, .024, 0), .008, tess=0)
    sc.lathe([(.055, .100), (.058, .112), (.050, .140), (.034, .150), (.030, .300), (.030, .302), (.022, .304), (.022, SEAT - .10)], "alu", None, 32, tess=0)
    ring = [(.215 * math.cos(i / 40 * 2 * math.pi), .245, .215 * math.sin(i / 40 * 2 * math.pi)) for i in range(40)]; sc.tube(ring, .0095, "steel", seg=12, closed=True, tess=0); sc.lathe([(.031, .232), (.036, .234), (.036, .256), (.031, .258)], "steel", None, 28, tess=0)
    for k in range(4): a = math.radians(90 * k + 45); sc.rod((.033 * math.cos(a), .245, .033 * math.sin(a)), (.210 * math.cos(a), .245, .210 * math.sin(a)), .0065, "steel", 10, tess=0)
    sc.rbox((.20, .24, .035), .02, "black_metal", T(0, SEAT - .085, .01) @ RX(-90), .006, tess=0)
    def shell(u, v):      # seat: curves up at the sides and drops at the front edge
        x = (u - .5) * .50; z = (v - .5) * .48; return (x, SEAT - .052 + .030 * abs(2 * u - 1) ** 3 - .030 * max(0, v - .75) ** 2 * 16 * .5 + .012 * max(0, .3 - v), z)
    sc.surf(shell, 22, 18, "walnut", None, .011, tess=0, smooth=70)
    P.pillow(sc, T(0, SEAT - .012, .002) @ RX(-90), .485, .470, .088, "leather")
    for i in range(3): sc.box((.002, .001, .30), "thread", T((i - 1) * .11, SEAT + .0315 - abs(i - 1) * .0022, .01), 0, tess=0)
    lean = T(0, SEAT + .02, .225) @ RX(11)
    def back(u, v): x = (u - .5) * (.47 - .05 * v ** 2); return (x, .62 * v - .02, .052 - .030 * (2 * u - 1) ** 2 + .035 * math.sin(v * 2.6) - .02)
    with sc.at(lean):
        sc.surf(back, 22, 22, "walnut", None, .011, tess=0, smooth=70)
        for y, h in ((.085, .150), (.235, .150), (.385, .150)): P.pillow(sc, T(0, y, -.018 + .020 * math.sin(y * 4)), .405, h + .012, .066, "leather")
        P.pillow(sc, T(0, .540, -.006) @ RX(-6), .310, .130, .070, "leather")
    for s in (-1, 1):
        sc.tube(smooth([(s * .235, SEAT - .045, .10), (s * .292, SEAT - .02, .09), (s * .300, SEAT + .10, .06), (s * .300, SEAT + .205, .02), (s * .298, SEAT + .214, -.10)], 8), .0095, "alu", seg=12, tess=0); sc.rbox((.052, .265, .024), .020, "leather", T(s * .298, SEAT + .226, -.015) @ RX(-90), .009, 3, tess=0)
    sc.group = keep

OUT_ = {}
# ------------------------------------------------------------------ light, export
ALBEDO = {"walnut": .11, "black_metal": .05, "bezel": .05, "console": .05, "console_warm": .09, "leather": .22, "leather_dark": .06, "opal": .7, "lamp_opal": .7, "brass": .45, "steel": .5, "alu": .5, "paper": .75, "print": .5, "aux_floor": .20, "shadow": .02, "phone_black": .05, "knob_black": .05, "knob_base": .03}
AIM = {"r": .150, "g": .118, "b": .30}                                     # what a table top in the middle of the deck gets in the light of the tower (assets/tower/tower.glb): the two bakes must agree

def lights():
    out = {"r": [], "g": [], "b": []}; at = lambda x, y, z: (x + .11, y - .54, z + 2.20)                                     # from the frame of the cab
    for i in range(8): a = math.radians(45 * i); out["r"].append(dict(kind="area", at=at(7.1 * math.sin(a), 2.05, -7.1 * math.cos(a)), size=(5.4, 2.0), power=220, to=(-math.sin(a), -.10, math.cos(a))))
    out["g"] = [dict(kind="area", at=at(0, 3.0, .3), size=(2.3, 1.3), power=60, to=(0, -1, 0)), dict(kind="area", at=at(0, 3.25, 0), size=(9, 9), power=120, to=(0, -1, 0))]
    E = LINE["bar"][1]
    for f, a, b, a2, b2 in (("L", -.44, .30, -.44, .44), ("M", -.36, .36, -.50, .50), ("R", -.30, .44, -.44, .44)):
        n = 3
        for i in range(n): x = a + (b - a) * (i + .5) / n; p = FACE[f] @ Vector((x, slope(CD)[1] + .0060, slope(CD)[0] + .0027)); d = FACE[f].to_3x3() @ Vector((0, -.30, 1)); out["b"].append(dict(kind="area", at=tuple(p), size=((b - a) / n, .006), power=.34, to=tuple(d)))
        for i in range(n): x = a + (b - a) * (i + .5) / n; x = a2 + (b2 - a2) * (i + .5) / n; p = FACE[f] @ Vector((x, E[1] + .0042, E[0] - .0033)); d = FACE[f].to_3x3() @ Vector((0, -.70, .71)); out["b"].append(dict(kind="area", at=tuple(p), size=((b2 - a2) / n, .006), power=3.6, to=tuple(d)))
        for i in range(n): x = a + (b - a) * (i + .5) / n; p = FACE[f] @ Vector((x, .6530, -.662)); out["b"].append(dict(kind="area", at=tuple(p), size=((b - a) / n, .012), power=.85, to=(0, -1, 0)))
    return out

def flat(obs, names):
    """(object, corners in the frame of the desk, which of them lie on a face that looks up) for the metal the controls stand on"""
    for n in names:
        o = obs[n]; me = o.data; vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); nn = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nn)
        yield o, co.reshape(-1, 3)[vi], nn.reshape(-1, 3)[:, 2] > .95

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True); atlas(); sc = Scene(); sc.group = "desk"; samples = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--samples=")), 64)
    desk(sc); TESS[0] = .05; [plate(sc, n) for n in GROUPS if n not in PHONES]; [phone(sc, n) for n in PHONES]; keyboard(sc); trackpad(sc); mic(sc); stick(sc); lamp(sc); things(sc); handset(sc, "phone_black", "handset"); handset(sc, "phone_red", "handset_red"); lids(sc); chair(sc)
    sc.group = "aux"; sc.box((8, .02, 7), "aux_floor", T(0, -.01, 1.2), 0, tess=.4)
    obs = build_objects(sc); print("triangles", {g: sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items() if n.startswith(g + "__")) for g in sorted({n.split("__")[0] for n in obs})}, flush=True)
    import make_plant_kit as K
    solo = {"handset", "handset_red", "lid_yellow", "lid_red", "lid_black", "chair", "stick", "stick_base"}
    if "--nobake" in sys.argv: res = {o: np.tile(np.array([.15, .12, .05], np.float32), (len(o.data.loops), 1)) for o in obs.values()}
    else:
        res = K.bake(obs, {}, lights(), samples, ALBEDO, solo); K.denoise(obs, res, {"walnut": .04, "black_metal": .05, "console": .04, "leather": .03})
        # the open metal in front of the chair is the measure: daylight and room light as on a table there, and the strip behind the console as bright as a good desk lamp
        mid = np.concatenate([res[o][up_ & (abs(co[:, 0]) < .4)] for o, co, up_ in flat(obs, ("desk__console",))]); print("on the console before", mid.mean(0).round(4))
        k = np.array([AIM[c] / max(mid[:, i].mean(), 1e-6) for i, c in enumerate("rgb")], np.float32); print("scaled by", k.round(3))
        for n, q in obs.items():
            if n.split("__")[0] not in solo: res[q] = res[q] * k
    for n, o in obs.items():
        a = np.ones((len(o.data.loops), 4), np.float32); a[:, :3] = np.sqrt(np.clip(res[o], 0, 1)); at = o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); at.data.foreach_set("color", a.ravel()); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0; o.hide_render = False
    levels = {}; metal = [(res[o][u], co[u]) for o, co, u in flat(obs, ("desk__console",))]
    for n, (f, x, v, w, d) in GROUPS.items():                                 # the light that lies on each group, for the controls that stand there
        c = con(f, x, v, PL).translation; c = np.array([c.x, -c.z, c.y]); q = np.concatenate([r[np.linalg.norm(co - c, axis=1) < max(w, d) * .55] for r, co in metal])
        q = q[q.sum(1) >= np.median(q.sum(1))] if len(q) else q; levels[n] = np.clip(q.mean(0) if len(q) else np.array([AIM[i] for i in "rgb"]), 0, 1)
    for ob in list(bpy.data.objects):
        if ob.type != "MESH" or ob.name.startswith("aux__") or ob not in obs.values(): bpy.data.objects.remove(ob)
    bpy.ops.export_scene.gltf(filepath=OUT + "/boss_desk.glb", export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    # ---- the places, for the game
    x12 = lambda m: "[" + ", ".join(repr(round(float(v), 4) + 0.0) for v in (*m.translation, m[0][0], m[1][0], m[2][0], m[0][1], m[1][1], m[2][1], m[0][2], m[1][2], m[2][2])) + "]"
    with open(ROOT + "/boss/desk_places.gd", "w") as F:
        F.write("class_name BossDeskPlaces\nextends RefCounted\n## GENERATED by tools/make_boss_desk.py, do not edit. Frame of the desk: the origin is on the deck below the head of whoever sits there, x right, y up, z back.\n## A place is [origin, x axis, y axis, z axis] as 12 numbers; +z of a place is its front, for things on the wood that is up.\n\n")
        F.write("const TOP := %s\nconst EYE := %s                     ## the head of whoever sits there, above the deck\nconst LOOK := %s                    ## and how many degrees down he looks\n" % (TOP, EYE, LOOK))
        up = lambda m: x12(m @ RX(-90))
        F.write("const SCREENS := {\n" + "".join('\t"%s": %s,\n' % (i, x12(tilt(f, x, y, z, t))) for i, (f, x, y, z, t, w, h) in SCREENS.items()) + "}\n## how large the glass is, m (core/panel_registry.gd must say the same)\nconst SIZES := {" + ", ".join('"%s": [%s, %s]' % (i, q[5], q[6]) for i, q in SCREENS.items()) + "}\n")
        F.write("## how many pixels it has\nconst RES := {" + ", ".join('"%s": Vector2i(%d, %d)' % (i, *q) for i, q in RES.items()) + "}\n")
        F.write("## the ledge under everything, for clicks that end on the metal: [size, place] for each face\nconst LEDGE := [" + ", ".join("[Vector3(%.4f, %.4f, .012), %s]" % (w, CD - .004, up(con(f, x, CD / 2, -.0085))) for f, x, w in (("L", (-CEND + s_(CZ)) / 2, CEND + s_(CZ)), ("M", 0, 2 * m_(CZ)), ("R", (CEND - s_(CZ)) / 2, CEND + s_(CZ)))) + "]\n")
        F.write("## plates of the groups on the console: the middle of the surface, width, depth. y of the place runs up the slope, away from the user, z comes out of the metal\nconst GROUPS := {\n" + "".join('\t"%s": [%s, %.4f, %.4f],\n' % (n, up(con(f, x, v, PL)), w, d) for n, (f, x, v, w, d) in GROUPS.items() if n not in PHONES) + "}\nconst PHONES := {\n" + "".join('\t"%s": %s,\n' % (n, up(con(*GROUPS[n][:3], PHONE[2]))) for n in PHONES) + "}\nconst CORNERS := {" + ", ".join('"%s": %s' % (n, up(corner(*q))) for n, q in CORNERS.items()) + "}\n")
        F.write("## the light that reaches them (day, room, desk lamp), measured in the bake\nconst LEVELS := {" + ", ".join('"%s": [%.3f, %.3f, %.3f]' % (n, *v) for n, v in levels.items()) + "}\n")
        lay = lambda f, x, z, up=0.0, turn=0.0: x12(FACE[f] @ T(x, TOP + up, z) @ RY(turn) @ RX(-90))
        f, x, z = LAMP; F.write('const THINGS := {"lamp": %s, "lamp_head": %s, "book": %s, "mug": %s, "chair": %s, "mic": %s}\n' % (lay(f, x, z), x12(FACE[f] @ T(*LAMP_HEAD)), lay(*BOOK[:3]), lay(*MUG), x12(T(*CHAIR)), OUT_["mic_ring"]))
        F.write("## boxes for feet and chairs: size, middle, turn in degrees\nconst BOXES := [%s]\n" % ", ".join("[[%.3f, .72, .25], [%.4f, .36, %.4f], %s]" % ((.80, *(lambda v: (v.x, v.z))(FACE[f] @ Vector((0, 0, -.835))), {"L": TURN, "M": 0.0, "R": -TURN}[f])) for f in "LMR"))
        F.write("\nstatic func at(a: Array) -> Transform3D: return Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))\n")
    import make_lean; make_lean.main(["desks"], False)      # a light mesh for its shadow
    print("kB", os.path.getsize(OUT + "/boss_desk.glb") // 1024)

if __name__ == "__main__": main()
