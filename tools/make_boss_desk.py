"""The boss desk on the raised deck of the cab: a wide curved desk of dark oiled walnut and black metal with a slim screen wall in two rows, the plates for its real
switches, three telephones, the goose-neck of the microphone, lamp, chair and the few things that lie on it.
Writes assets/boss/boss_desk.glb, assets/boss/atlas.png and boss/desk_places.gd.   python3 tools/make_boss_desk.py [--samples=64 | --nobake]

Frame (metres): the origin is on the deck, straight below the head of whoever sits there. x right, y up, z back; that person looks along -z.
The desk has three straight faces, joined with mitres: L (turned 42 degrees), M, R. Inside a face x runs along it and z is the same as in the middle one, so one profile
serves all three. boss/desk_top.gd reads the places from boss/desk_places.gd: change them here, not there. BOSS_DESK.md 1.2 and 1.3 are the plan behind the numbers."""
import os, sys, math, random
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
from make_tower_lib import *
import make_tower_props as P
OUT = ROOT + "/assets/boss"; os.makedirs(OUT, exist_ok=True); R = random.Random(11); P.R = R

TURN = 42.0
FACE = {"L": RY(TURN) @ T(-.185, 0, -.075), "M": Matrix.Identity(4), "R": RY(-TURN) @ T(.185, 0, -.075)}
TOP = .694                                                        # the wood
FRONT = -.42                                                      # its front edge
WING = .53                                                        # half length of the side faces, outwards
PL = .003                                                         # thickness of the plates for the switches
MID = -.52                                                        # all plates stand on one line
C35, S35, C55, S55 = (f(math.radians(a)) for a in (35, 55) for f in (math.cos, math.sin))

# id: (face, x along it, y, z, tilt from flat, width, height)                          BOSS_DESK.md 1.2, in this frame
SCREENS = {
    "boss_people": ("L", -.180, .800, -.791, 35, .360, .270), "boss_gates": ("L", .186, .800, -.791, 35, .348, .270), "boss_incidents": ("M", 0, .800, -.791, 35, .740, .270),
    "boss_systems": ("R", -.150, .800, -.791, 35, .420, .270), "boss_phone": ("R", .216, .800, -.791, 35, .288, .270),
    "boss_sky": ("L", -.216, 1.009, -1.008, 55, .288, .210), "boss_camera": ("L", .150, 1.009, -1.008, 55, .420, .210), "boss_airport": ("M", 0, 1.009, -1.008, 55, .740, .210), "boss_next": ("R", 0, 1.009, -1.008, 55, .720, .210),
    "boss_bar_l": ("L", 0, 1.119, -1.087, 55, .720, .045), "boss_bar": ("M", 0, 1.119, -1.087, 55, .740, .045), "boss_bar_r": ("R", 0, 1.119, -1.087, 55, .720, .045)}
# the metal strips with the controls of the screens: y, z of the middle, tilt from flat, height; the lower ones are cut by the mitre
LOWER = (.7115, -.649, 15, .056); UPPER = (.9005, -.9255, 45, .050)
# plates on the wood: (face, x, z, width, depth)
PLATES = {"scenes": ("L", -.492, MID, .062, .150), "evacuate": ("L", -.165, MID, .096, .130), "mic": ("L", .095, MID, .335, .130),
          "runways": ("M", -.165, MID, .235, .130), "crash": ("M", .020, MID, .095, .130), "quiet": ("M", .115, MID, .075, .130), "fuel": ("M", .210, MID, .095, .130),
          "lights": ("R", -.135, MID, .255, .130)}
PHONES = {"phone_2": ("R", .095, -.518), "phone_1": ("R", .260, -.518), "red_line": ("R", .425, -.518)}; PHONE = (.150, .182, .012)
LAMP = ("L", -.455, -.800); LAMP_HEAD = (-.425, TOP + .300, -.575); MUG = ("L", -.462, -.690); BOOK = ("L", -.338, MID, .205, .140); NAME = ("R", .452, -.815); PAPER = ("R", .448, -.700)
CHAIR = (0, 0, .07)

def m_(z): return (.075 - (1 - math.cos(math.radians(TURN))) * z) / math.sin(math.radians(TURN))                 # half length of the middle face at the mitre
def s_(z): return -math.cos(math.radians(TURN)) * m_(z) - math.sin(math.radians(TURN)) * z + .185                       # how far a side face reaches towards the mitre
def on(face_, x, y, z): return FACE[face_] @ T(x, y, z)
def flat_on(face_, x, z, up=0.0): return FACE[face_] @ T(x, TOP + up, z)                                               # a thing on the wood: y up
def tilt(face_, x, y, z, deg): return FACE[face_] @ T(x, y, z) @ RX(-(90 - deg))                                        # a surface seen from the chair: local +z is its front
def glob(face_, x, z): v = FACE[face_] @ Vector((x, 0, z)); return (v.x, v.z)
def loc(face_, x, z): v = FACE[face_].inverted() @ Vector((x, 0, z)); return (v.x, v.z)

# ------------------------------------------------------------------ prints
ATL = {"log": (0, 0, 820, 560), "name": (0, 580, 820, 150), "sheet": (840, 0, 600, 430), "note": (840, 450, 420, 280), "mug": (1280, 450, 160, 160), "tag": (1280, 620, 160, 60)}; AW, AH = 1448, 740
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

def front_curve(step=8):
    """The front edge of the wood, from the left wing to the right one, in the frame of the desk."""
    pts = [glob("L", x, FRONT) for x in (-.47, -.36, -.22, -.08, .10)] + [glob("M", x, FRONT) for x in (-.13, 0, .13)] + [glob("R", x, FRONT) for x in (-.10, .08, .22, .36, .47)]
    return [(p[0], p[2]) for p in smooth([(x, 0, z) for x, z in pts], step)]

def arc(cx, cz, r, a0, a1, n=8): return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cz + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]

def pads(name): f, x, z, w, d = PLATES[name]; return f, x, z, w, d

# ------------------------------------------------------------------ the furniture
def desk(sc):
    TESS[0] = .05
    # ---- the wood: three boards with the grain along them, mitred; the wings reach past the screens and round off
    C = front_curve(); k1 = min(range(len(C)), key=lambda i: abs(loc("L", *C[i])[0] - s_(loc("L", *C[i])[1])) + (0 if C[i][0] < 0 else 9)); k2 = len(C) - 1 - k1; back = -.665; far = -.880; r = .055; th = .034
    wing = [(-WING + r - r * math.cos(math.radians(a)), FRONT - r + r * math.sin(math.radians(a))) for a in range(0, 91, 10)][::-1]     # front corner, from the front edge outwards
    wing_b = [(-WING + r - r * math.cos(math.radians(a)), far + r - r * math.sin(math.radians(a))) for a in range(0, 91, 10)]
    left = [loc("L", *p) for p in C[:k1 + 1]]; polyL = left[::-1] + wing + wing_b + [(-.36, far), (-.36, back), (s_(back), back)]
    for f, poly in (("L", polyL), ("R", [(-x, z) for x, z in polyL][::-1]), ("M", C[k1:k2 + 1][::-1] + [(-m_(back), back), (m_(back), back)])):
        ox, oz = {"L": (.3, .7), "M": (1.55, 1.9), "R": (2.6, 1.2)}[f]; pp = [(x + ox, -z + oz) for x, z in poly]
        if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pp, pp[1:] + pp[:1])) < 0: pp.reverse()
        sc.prism(pp, th, "walnut", FACE[f] @ T(-ox, TOP - th / 2, oz) @ RX(-90), .0022, 2, tess=.034)
    # leather along the edge where the wrists rest, a brass line behind it
    def off(d): 
        out = []
        for i, p in enumerate(C): a, b = C[max(i - 1, 0)], C[min(i + 1, len(C) - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); out.append((p[0] + t.y * d, p[1] - t.x * d))
        return out
    e = off(-.002); n = len(e)
    def roll(u, v):
        i = min(int(u * (n - 1) + .5), n - 1); a, b = e[max(i - 1, 0)], e[min(i + 1, n - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); w = 2 * math.pi * v; end = min(1.0, .35 + 6 * min(u, 1 - u) * 4); h = -.015 * math.cos(w) * end; y = .0165 * math.sin(w) * end
        return (e[i][0] + t.y * h, TOP - .0155 + y, e[i][1] - t.x * h)
    sc.surf(roll, n - 1, 14, "leather", smooth=80, tess=0, flip=True)
    for s in (-1, 1):                                             # two seams
        L = off(.0105 if s > 0 else -.0135); y = TOP - .0035 if s > 0 else TOP - .0035
        for i in range(2, n - 3, 1):
            a, b = Vector((L[i][0], y, L[i][1])), Vector((L[i + 1][0], y, L[i + 1][1])); cnt = max(1, int((b - a).length / .0075))
            for q in range(cnt): p0 = a + (b - a) * ((q + .18) / cnt); p1 = a + (b - a) * ((q + .82) / cnt); sc.rod(p0, p1, .00055, "thread", 5, tess=0)
    I0, I1 = off(.0205), off(.0222); sc.surf(lambda u, v: ((I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][0], TOP + .00025, (I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][1]), n - 1, 1, "brass", tess=0)
    # ---- the screen wall: one black metal body bent round the chair
    glass = lambda y, z, t: (z - .005 * math.sin(math.radians(t)), y - .005 * math.cos(math.radians(t)))
    low0, low1 = glass(.7226, -.6804, 35), glass(.8774, -.9016, 35); up0, up1 = glass(.923, -.9478, 55), glass(1.1400, -1.1017, 55); q = .7071
    faceline = [(-.6225, TOP - .004), (-.6225, .7030), (-.6255, .7050), (-.6775, .7125), low0, low1, (-.9085, .8785), (-.9465, .9165), up0, up1]
    cap = [(-1.1035, 1.1445), (-1.1100, 1.1480), (-1.1180, 1.1465), (-1.1225, 1.1400)]; rear = [(-1.1200, 1.1000), (-1.0550, .9000), (-.9850, .6900), (-.9700, .6560), (-.6500, .6560), (-.6500, TOP - .036)]
    sweep(sc, faceline + cap + rear, "black_metal", tess=.045)
    # the lower lip glows: a thin opal line washes over the wood
    sweep(sc, [(-.6218, TOP + .0012), (-.6218, TOP + .0068)], "opal", tess=.05)
    # air slots in the back, and a brass line under the cap
    for f, half in (("L", .30), ("M", .30), ("R", .30)):
        for row in range(4):
            y = .800 + row * .013; z = -1.055 - (y - .9) * .333 - .0012
            for i in range(9): sc.box((.045, .0035, .0016), "shadow", FACE[f] @ T(-half + .075 * i, y, z), 0, tess=0)
    sweep(sc, [(-1.1232, 1.1345), (-1.1216, 1.1322)], "brass", tess=0)
    # bezels
    for i, (f, x, y, z, t, w, h) in SCREENS.items(): frame(sc, w, h, .0056, .010, "bezel", tilt(f, x, y, z, t), .004, .0028, .0014, False, tess=.06)
    # speakers in the corners between the faces: round holes in a small plate; the technicians speak from here
    for s in (-1, 1):
        z0, y0 = -1.0130, 1.0025; a = Vector((s * m_(z0), y0, z0)); m = T(*a) @ RY(-s * TURN / 2) @ RX(-35) @ T(0, 0, -.0205)
        sc.rbox((.060, .132, .004), .012, "bezel", m, .0012, tess=0)
        for r_ in range(13):
            for c_ in range(5): sc.cyl(.0021, .0008, "shadow", m @ T((c_ - 2 + (r_ % 2) * .5 - .25) * .0095, (r_ - 6) * .0090, .0022) @ RX(90), 8, tess=0)
    # ---- walnut cheeks at both ends carry it all, down to the deck
    out = [(-.6120, TOP - .034), (-.6150, .7110), (-.6240, .7145), (-.6730, .7260), (-.8930, .8890), (-.9420, .9360), (-1.0930, 1.1510), (-1.1080, 1.1580), (-1.1240, 1.1560), (-1.1320, 1.1420), (-1.1300, 1.0980), (-1.0660, .8980), (-1.0050, .6900), (-.9700, .30), (-.9550, .0), (-.6550, .0), (-.6400, .20), (-.6200, .56)]
    for f, x in (("L", -.3835), ("R", .3835)): sc.prism([(-z, y) for z, y in out], .020, "walnut", FACE[f] @ T(x, 0, 0) @ RY(90), .003, 2, tess=.05); [sc.cyl(.0045, .0016, "brass", FACE[f] @ T(x + (.0104 if x > 0 else -.0104), y, z) @ RZ(90), 16, .0004, tess=0) for z, y in ((-.70, .74), (-1.09, 1.10), (-1.00, .74))]
    for s in (-1, 1):                                             # and two black blades at the mitres
        a = Vector((s * m_(-.80), 0, -.80)); m = T(a.x, 0, a.z) @ RY(-s * TURN / 2); sc.prism([(-.15, .0), (.15, .0), (.18, .655), (-.17, .655)], .022, "black_metal", m @ RY(90), .003, tess=.06); sc.boxa((-.030, 0, -.165), (.030, .010, .165), "brass", .002) if False else sc.box((.050, .008, .34), "brass", m @ T(0, .004, 0), .002, tess=0)
    # ---- a rail under the wood, slats of the same walnut between the legs, light on the deck from below
    for z0, z1, y0, y1 in ((-.560, -.600, .628, .660),): sweep(sc, [(z0, y1), (z0, y0), (z1, y0), (z1, y1)], "black_metal", (-.500, .500), True, tess=.08)
    sweep(sc, [(-.6560, .6545), (-.6680, .6545)][::-1], "opal", tess=.05)
    zb = -.930
    for f, a, b in (("L", -.365, s_(zb) - .025), ("M", -m_(zb) + .025, m_(zb) - .025), ("R", -s_(zb) + .025, .365)):
        n_ = int((b - a) / .040)
        for i in range(n_): slat(sc, (.560, .026, .016), "walnut", FACE[f] @ T(a + (b - a) * (i + .5) / n_, .350, zb) @ RZ(90), .002, tess=.09)
        for y in (.095, .605): sc.box((b - a, .018, .010), "black_metal", FACE[f] @ T((a + b) / 2, y, zb - .013), .002, tess=.15)
    # ---- cables in order: a tray under the screens, five lines side by side with ties, down one leg into the floor box
    tr = -.790; sweep(sc, [(tr + .055, .632), (tr + .055, .600), (tr - .055, .600), (tr - .055, .632)][::-1], "black_metal", (-.360, .360), inset=.012, tess=.15); sweep(sc, [(tr + .054, .632), (tr + .054, .601), (tr - .054, .601), (tr - .054, .632)], "black_metal", (-.360, .360), inset=.012, tess=.15)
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
    f, x, z, w, d = PLATES[name]; m = flat_on(f, x, z); sc.rbox((w, d, PL), .005, "console", m @ T(0, PL / 2, 0) @ RX(-90), .0008, tess=.04)
    for a in (-1, 1):
        for b in (-1, 1): screw(sc, m @ T(a * (w / 2 - .0065), PL, b * (d / 2 - .0065)))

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
    f, x, z = PHONES[name]; red = name == "red_line"; w, d, h = PHONE; body = "phone_red" if red else "phone_black"
    with sc.at(flat_on(f, x, z)):
        sc.rbox((w, d, h), .010, body, T(0, h / 2, 0) @ RX(-90), .0030, 3, tess=.04); hx = 0.0 if red else -.045
        for s in (-1, 1):                                         # two cups that hold the ends of the handset
            sc.rbox((.058, .040, .010), .010, body, T(hx, h + .0045, s * .076) @ RX(-90), .003, 3, tess=0)
            for a in (-1, 1): sc.rbox((.004, .030, .019), .0018, body, T(hx + a * .0275, h + .0110, s * .076) @ RX(-90), .0016, tess=0)
        sc.box((.020, .0030, .050), "shadow", T(hx, h + .0008, 0), .001, tess=0)
        # its cord: a neat coil beside it
        cx = .040 if red else -.0085; pts = []
        for i in range(30 * 9 + 1): a = i / 9 * 2 * math.pi; pts.append((cx + .0046 * math.cos(a), h + .0058 + .0046 * math.sin(a), -.058 + .116 * i / 270))
        sc.tube([(hx + .010, h + .010, .086), (cx - .006, h + .006, .080), (cx, h + .006, .066)] + pts[::-1] + [(cx, h + .003, -.066), (cx, h - .002, -.074)], .00125, body, seg=5, tess=0)
        if not red:
            sc.rbox((.068, .037, .003), .003, "bezel", T(.0365, h + .0008, -.058) @ RX(-90), .0009, tess=0); sc.box((.0615, .0006, .0305), "shadow", T(.0365, h + .0024, -.058), 0, tess=0)
        for a in (-1, 1): screw(sc, T(a * (w / 2 - .007), h, d / 2 - .007)) if red else None

def mic(sc):
    f, x, z, w, d = PLATES["mic"]
    with sc.at(flat_on(f, x - w / 2 + .030, z - .030, PL)):
        sc.lathe([(0, 0), (.0175, 0), (.0175, .004), (.0150, .007), (.0085, .010), (.0062, .022), (0, .022)][1:], "steel", None, 28, tess=0)
        pts = smooth([(0, .018, 0), (0, .060, .002), (.004, .105, .012), (.012, .135, .042), (.020, .138, .078)], 14); sc.tube(pts, .0036, "black_metal", seg=10, tess=0)
        for i in range(2, len(pts) - 2):                          # the rings of the goose-neck
            a, b = Vector(pts[i]), Vector(pts[i + 1]); u = (b - a).normalized(); sc.rod(a - u * .0011, a + u * .0011, .0044, "black_metal", 12, .0004, tess=0)
        a, b = Vector(pts[-2]), Vector(pts[-1]); u = (b - a).normalized(); q_ = Vector((0, 1, 0)).rotation_difference(u).to_matrix().to_4x4()
        with sc.at(Matrix.Translation(b) @ q_): sc.lathe([(.0042, 0), (.0070, .004), (.0078, .008), (.0078, .012)], "steel", None, 24, tess=0); sc.lathe([(.0078, .012), (.0108, .016), (.0122, .026), (.0118, .038), (.0085, .046), (0, .0485)], "foam", None, 24, tess=0, smooth=80)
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
    """Flaps over the three buttons that must not be pressed by accident. Origin on the hinge at the back; closed they reach 84 mm towards the user."""
    keep = sc.group
    for grp, mat in (("lid_yellow", "lid_yellow"), ("lid_red", "lid_red"), ("lid_black", "lid_black")):
        sc.group = grp; W, D, H, t = .080, .084, .044, .0028
        for s in (-1, 1): sc.prism([(0, .0010), (D, .0010), (D, H - .010), (D - .010, H), (.006, H), (0, H - .006)], t, mat, T(s * (W / 2 - t / 2), 0, 0) @ RY(-90), .0008, tess=0)
        sc.box((W, H - .012, t), mat, T(0, (H - .010) / 2 + .001, D - t / 2), .0008, tess=0); sc.box((W, .010, t), mat, T(0, H - .006, t / 2), .0008, tess=0)
        for z0, z1 in ((.004, .013), (D - .021, D - .009)): sc.boxa((-W / 2, H - t, z0), (W / 2, H, z1), mat, .0008, tess=0)
        sc.box((W - .004, .0016, D - .020), "clear_glass", T(0, H - .0016, D / 2), 0, tess=0); sc.box((.030, .003, .010), mat, T(0, .010, D + .004), .0010, tess=0)
        for s in (-1, 1): sc.rod((s * .034, .0042, -.002), (s * .022, .0042, -.002), .0036, "steel", 14, .0006, tess=0)
    sc.group = keep

def chair(sc):
    """High chair of tan leather in a walnut shell, with a ring for the feet."""
    keep = sc.group; sc.group = "chair"; SEAT = .575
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
    def back(u, v): x = (u - .5) * (.47 - .05 * v ** 2); return (x, .62 * v - .02, .030 - .055 * (2 * u - 1) ** 2 + .035 * math.sin(v * 2.6) - .02)
    with sc.at(lean):
        sc.surf(back, 22, 22, "walnut", None, .011, tess=0, smooth=70)
        for y, h in ((.085, .150), (.235, .150), (.385, .150)): P.pillow(sc, T(0, y, -.012 + .02 * math.sin(y * 4)), .425, h + .012, .070, "leather")
        P.pillow(sc, T(0, .540, .000) @ RX(-6), .310, .130, .078, "leather")
    for s in (-1, 1):
        sc.tube(smooth([(s * .235, SEAT - .045, .10), (s * .292, SEAT - .02, .09), (s * .300, SEAT + .10, .06), (s * .300, SEAT + .205, .02), (s * .298, SEAT + .214, -.10)], 8), .0095, "alu", seg=12, tess=0); sc.rbox((.052, .265, .024), .020, "leather", T(s * .298, SEAT + .226, -.015) @ RX(-90), .009, 3, tess=0)
    sc.group = keep

OUT_ = {}
# ------------------------------------------------------------------ light, export
ALBEDO = {"walnut": .11, "black_metal": .05, "bezel": .05, "console": .05, "leather": .22, "leather_dark": .06, "opal": .7, "lamp_opal": .7, "brass": .45, "steel": .5, "alu": .5, "paper": .75, "print": .5, "aux_floor": .20, "shadow": .02, "phone_black": .05}
AIM = {"r": .150, "g": .118}                                     # what a table top in the middle of the deck gets in the light of the tower (assets/tower/tower.glb): the two bakes must agree

def lights():
    out = {"r": [], "g": [], "b": []}; at = lambda x, y, z: (x + .11, y - .54, z + 2.20)                                     # from the frame of the cab
    for i in range(8): a = math.radians(45 * i); out["r"].append(dict(kind="area", at=at(7.1 * math.sin(a), 2.05, -7.1 * math.cos(a)), size=(5.4, 2.0), power=220, to=(-math.sin(a), -.10, math.cos(a))))
    out["g"] = [dict(kind="area", at=at(0, 3.0, .3), size=(2.3, 1.3), power=60, to=(0, -1, 0)), dict(kind="area", at=at(0, 3.25, 0), size=(9, 9), power=120, to=(0, -1, 0))]
    for f, a, b in (("L", -.37, .33), ("M", -.345, .345), ("R", -.33, .37)):
        n = 3
        for i in range(n): x = a + (b - a) * (i + .5) / n; p = FACE[f] @ Vector((x, TOP + .0045, -.6200)); d = FACE[f].to_3x3() @ Vector((0, -.25, 1)); out["b"].append(dict(kind="area", at=tuple(p), size=((b - a) / n, .006), power=.34, to=tuple(d)))
        for i in range(n): x = a + (b - a) * (i + .5) / n; p = FACE[f] @ Vector((x, .6530, -.662)); out["b"].append(dict(kind="area", at=tuple(p), size=((b - a) / n, .012), power=.85, to=(0, -1, 0)))
    return out

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True); atlas(); sc = Scene(); sc.group = "desk"; samples = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--samples=")), 64)
    desk(sc); TESS[0] = .05; [plate(sc, n) for n in PLATES]; [phone(sc, n) for n in PHONES]; mic(sc); lamp(sc); things(sc); handset(sc, "phone_black", "handset"); handset(sc, "phone_red", "handset_red"); lids(sc); chair(sc)
    sc.group = "aux"; sc.box((8, .02, 7), "aux_floor", T(0, -.01, 1.2), 0, tess=.4)
    obs = build_objects(sc); print("triangles", {g: sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items() if n.startswith(g + "__")) for g in sorted({n.split("__")[0] for n in obs})}, flush=True)
    import make_plant_kit as K
    solo = {"handset", "handset_red", "lid_yellow", "lid_red", "lid_black", "chair"}
    if "--nobake" in sys.argv: res = {o: np.tile(np.array([.15, .12, .05], np.float32), (len(o.data.loops), 1)) for o in obs.values()}
    else:
        res = K.bake(obs, {}, lights(), samples, ALBEDO, solo); K.denoise(obs, res, {"walnut": .04, "black_metal": .05, "console": .04, "leather": .03})
        o = obs["desk__walnut"]; me = o.data; vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(len(me.loops) * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
        top = (nn[:, 2] > .95) & (abs(co[:, 2] - TOP) < .002) & (abs(co[:, 0]) < .3) & (co[:, 1] < .60); print("on the wood before", res[o][top].mean(0).round(4), "after the lamp", res[o][top][:, 2].max().round(3))
        k = np.array([AIM["r"] / max(res[o][top][:, 0].mean(), 1e-6), AIM["g"] / max(res[o][top][:, 1].mean(), 1e-6), .16 / max(res[o][top][:, 2].mean(), 1e-6)], np.float32); print("scaled by", k.round(3))
        for n, q in obs.items():
            if n.split("__")[0] not in solo: res[q] = res[q] * k
    for n, o in obs.items():
        a = np.ones((len(o.data.loops), 4), np.float32); a[:, :3] = np.sqrt(np.clip(res[o], 0, 1)); at = o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); at.data.foreach_set("color", a.ravel()); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0; o.hide_render = False
    for ob in list(bpy.data.objects):
        if ob.type != "MESH" or ob.name.startswith("aux__") or ob not in obs.values(): bpy.data.objects.remove(ob)
    bpy.ops.export_scene.gltf(filepath=OUT + "/boss_desk.glb", export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    # ---- the places, for the game
    x12 = lambda m: "[" + ", ".join(repr(round(float(v), 4) + 0.0) for v in (*m.translation, m[0][0], m[1][0], m[2][0], m[0][1], m[1][1], m[2][1], m[0][2], m[1][2], m[2][2])) + "]"
    with open(ROOT + "/boss/desk_places.gd", "w") as F:
        F.write("class_name BossDeskPlaces\nextends RefCounted\n## GENERATED by tools/make_boss_desk.py, do not edit. Frame of the desk: the origin is on the deck below the head of whoever sits there, x right, y up, z back.\n## A place is [origin, x axis, y axis, z axis] as 12 numbers; +z of a place is its front, for things on the wood that is up.\n\n")
        F.write("const TOP := %s\nconst SCREENS := {\n" % TOP + "".join('\t"%s": %s,\n' % (i, x12(tilt(f, x, y, z, t))) for i, (f, x, y, z, t, w, h) in SCREENS.items()) + "}\n## strips under the screens: place, width, height\nconst STRIPS := {\n")
        for i, (f, x, y, z, t, w, h) in SCREENS.items():
            if i.startswith("boss_bar"): continue
            low = y < .9; sy, sz, st, sh = LOWER if low else UPPER; a, b = x - w / 2, x + w / 2; e = sz + sh / 2 * math.cos(math.radians(st)); lim = (s_(e) if f != "M" else m_(e)) - .003
            if low and f in "LM": b = min(b, lim)
            if low and f in "RM": a = max(a, -lim)
            F.write('\t"%s": [%s, %.4f, %.4f],\n' % (i, x12(tilt(f, (a + b) / 2, sy, sz, st)), b - a, sh))
        lay = lambda f, x, z, up=0.0, turn=0.0: x12(FACE[f] @ T(x, TOP + up, z) @ RY(turn) @ RX(-90))
        F.write("}\n## plates on the wood: place of the middle of the surface, width, depth. y of the place runs away from the user\nconst PLATES := {\n" + "".join('\t"%s": [%s, %.4f, %.4f],\n' % (n, lay(f, x, z, PL), w, d) for n, (f, x, z, w, d) in PLATES.items()) + "}\nconst PHONES := {\n" + "".join('\t"%s": %s,\n' % (n, lay(f, x, z, PHONE[2])) for n, (f, x, z) in PHONES.items()) + "}\n")
        f, x, z = LAMP; F.write('const THINGS := {"lamp": %s, "lamp_head": %s, "book": %s, "mug": %s, "chair": %s, "mic": %s}\n' % (lay(f, x, z), x12(FACE[f] @ T(*LAMP_HEAD)), lay(*BOOK[:3]), lay(*MUG), x12(T(*CHAIR)), OUT_["mic_ring"]))
        F.write("## boxes for feet and chairs: size, middle, turn in degrees\nconst BOXES := [%s]\n" % ", ".join("[[%.3f, .72, .25], [%.4f, .36, %.4f], %s]" % ((.76, *(lambda v: (v.x, v.z))(FACE[f] @ Vector((0, 0, -.82))), {"L": TURN, "M": 0.0, "R": -TURN}[f])) for f in "LMR"))
        F.write("\nstatic func at(a: Array) -> Transform3D: return Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))\n")
    print("kB", os.path.getsize(OUT + "/boss_desk.glb") // 1024)

if __name__ == "__main__": main()
