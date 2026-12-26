"""The airfield desk: body, telephone cradle and handset, wind dials, the drum with the fire cover number, the cover of the fuel stop, the laminated card and
the small things people leave on a desk. Writes assets/field_desk/*.glb and atlas.png.   python3 field/desk/make_desk.py   (needs Blender as a module, like tools/make_plant.py)

Frame of the desk (metres): origin on the floor below the middle of the front edge, x to the right of whoever stands at it, y up, z towards that person.
Places on the slope are (u to the right, v up the slope). They have to match the table at the top of field/desk/desk.gd."""
import os, sys, math, random
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "..", "..", "tools"))
import make_plant_kit as K
from make_plant_kit import *
from make_plant_cab import dzus

K.ATLAS = Atlas(2048, 2048); K.OUT = os.path.join(HERE, "..", "..", "assets", "field_desk"); os.makedirs(K.OUT, exist_ok=True)
L = 2.36; YL = .685; LEDGE = .14; SL = 26.0; SLEN = .60; BACK = .735
S_, C_ = math.sin(math.radians(SL)), math.cos(math.radians(SL))
def slope(u, v, up=0.0): return T(u, YL + v * S_, -(LEDGE + v * C_)) @ RX(-(90 - SL)) @ T(0, 0, up)
def ledge(u, d, up=0.0, turn=0.0): return T(u, YL + up, -d) @ RX(-90) @ RZ(turn)           # a thing lying flat on the ledge, d from the front edge
# ---- places, the same as in desk.gd
PHONE = (-.925, .300); SCREEN = (-.268, .302); PANEL = (.680, .300)
DIALS = [(-.405, .140), (.105, .140), (-.405, -.140), (.105, -.140)]          # 09L 27R 09R 27L, on the panel
DRUM = (.400, -.165); STOP = (.262, -.172)
CREAM = (226, 224, 214); DARK = (30, 32, 35); INK = (34, 36, 42); GREY = (150, 152, 150); AMBER = (240, 190, 60)
CODES = [("6", "DRY", "nothing on it", (70, 168, 104)), ("5", "GOOD", "wet, frost, thin snow", (62, 152, 146)), ("4", "GOOD TO|MEDIUM", "hard, cold snow", (150, 156, 52)), ("3", "MEDIUM", "snow, slippery|when wet", (222, 160, 40)),
         ("2", "MEDIUM|TO POOR", "standing water,|deep slush", (224, 116, 40)), ("1", "POOR", "ice", (206, 62, 48)), ("0", "NOTHING|HOLDS", "wet ice: close it", (150, 24, 48))]
R = random.Random(11)

def insert(sc, w, h, z=.012, mat="panel"):
    sc.rbox((w + .008, h + .008, .005), .007, "rubber", T(0, 0, .0025), .001, tess=0, wear=0); sc.rbox((w, h, z - .002), .006, mat, T(0, 0, (z + .002) / 2), .0022, tess=.10)
    for sx in (-1, 1):
        for sy in (-1, 1): dzus(sc, T(sx * (w / 2 - .012), sy * (h / 2 - .012), z))
    return z
def legend(sc, x, y, z, t, size=.0085, c=CREAM, w=None, font="b", align="mm"):
    w_ = w or K.ATLAS.width(t, font, size) + .004; sc.print_(w_, size * 1.5, lambda p: (p.fill(DARK), p.text(p.w / 2 if align == "mm" else .002, p.h / 2, t, size, c, font, align)), T(x + (0 if align == "mm" else w_ / 2), y, z + .0004), "engrave", 5000)

def body(sc):
    sc.group = "desk"
    # the carcass: a dark metal box with a toe space, stiffening ribs and a grille where the screen breathes
    side = [(0, .10), (0, YL - .035), (LEDGE, YL - .035), (LEDGE + SLEN * C_, YL + SLEN * S_ - .035), (BACK, YL + SLEN * S_ - .035), (BACK, .10)]
    sc.prism([(-a, b) for a, b in reversed(side)][::-1], L - .10, "paint_dark", RY(90) @ S(-1, 1, 1) if False else Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (1, 0, 0, -.055), (0, 0, 0, 1))), .004, tess=.10)
    sc.box((L - .20, .10, BACK - .20), "paint_black", T(0, .05, -.44), .003, tess=.12)
    for i in range(3):
        x = (-1 + i) * (L - .14) / 3; sc.rbox(((L - .14) / 3 - .018, .44, .012), .012, "panel", T(x, .385, -.052), .003, tess=.09)
        for sx in (-1, 1):
            for sy in (-1, 1): dzus(sc, T(x + sx * ((L - .14) / 6 - .030), .385 + sy * .195, -.046))
    for i in range(11): sc.rbox((.30, .007, .004), .0034, "slot", T(-(L - .14) / 3, .245 + i * .017, -.0465), .001, tess=0)
    sc.tube([(-L / 2 + .09, .165, .035), (L / 2 - .09, .165, .035)], .017, "brass", seg=16, tess=.12)               # the foot rail, polished by shoes in the middle
    for x in (-L / 2 + .13, -.38, .38, L / 2 - .13): sc.rod((x, .165, -.055), (x, .165, .035), .010, "metal_dark", 12, .002, tess=0); sc.cyl(.021, .030, "metal_dark", T(x, .165, .035) @ RZ(90), 16, .003, tess=0)
    # the top: oak edge, ledge, slope, end cheeks
    sc.rbox((L - .036, .046, .034), .015, "oak", T(0, YL - .016, -.002), .008, 3, tess=.10)
    sc.box((L - .070, .030, LEDGE - .012), "paint_grey" if False else "plastic_grey", T(0, YL - .015, -LEDGE / 2 - .006), .002, tess=.08)
    with sc.at(slope(0, SLEN / 2)): sc.box((L - .070, SLEN, .030), "paint_dark", T(0, 0, -.015), .003, tess=.08)
    ch = [(.016, YL - .055), (.016, YL + .006), (LEDGE - .006, YL + .018), (LEDGE + SLEN * C_, YL + SLEN * S_ + .018), (BACK, YL + SLEN * S_ + .018), (BACK, .02), (.10, .02), (.06, YL - .12)]
    for sx in (-1, 1): sc.prism([(-a, b) for a, b in ch], .034, "oak", Matrix(((0, 0, 1, sx * (L / 2 - .018)), (0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 0, 1))), .007, 3, tess=.10)
    sc.rbox((L - .070, .040, .016), .005, "oak", T(0, YL + SLEN * S_ + .004, -(BACK - .010)), .004, tess=.10)
    with sc.at(T(0, YL + SLEN * S_ - .002, -(LEDGE + SLEN * C_ + .028))): sc.box((L - .070, .012, .062), "paint_dark", None, .003, tess=.1)
    # a frame for the screen
    with sc.at(slope(*SCREEN)):
        frame(sc, .800, .500, .034, .040, "plastic_black", T(0, 0, .012), .014, .012, .004, back=True, tess=.08); legend_plate(sc, 0, -.2665, .0245)
    # rubber mat on the floor
    sc.rbox((L - .30, .56, .006), .03, "mat", T(0, .003, .34) @ RX(-90), .002, tess=.09)
    sc.plate("AIRFIELD", T((L - .14) / 3, .545, -.0455), .030, "black", w=.24, h=.052)

def legend_plate(sc, x, y, z): sc.print_(.10, .011, lambda p: (p.fill((26, 27, 30)), p.text(p.w / 2, p.h / 2, "HALDEN AIRFIELD", .0072, (120, 124, 126), "b", "mm")), T(x, y, z), "engrave", 4200)

def phone(sc):
    sc.group = "desk"; sc.push(slope(*PHONE)); W, H = .400, .540; z = insert(sc, W, H)
    sc.plate("HOTLINE", T(-.128, H / 2 - .026, z), .0110, "black")
    # cradle: a shallow bay with two cups; the handset lies along the slope
    with sc.at(T(-.128, .060, z)):
        sc.rbox((.092, .252, .012), .018, "plastic_black", T(0, 0, .006), .004, tess=0)
        for s in (-1, 1): sc.lathe([(.031, .0), (.031, .010), (.028, .0125), (.025, .009), (.024, .002), (0, .002)], "plastic_black", T(0, s * .088, .012) @ RX(90), 28, tess=0)
        sc.rbox((.020, .034, .010), .004, "chrome", T(0, .040, .016), .002, tess=0)                                            # the hook
    # curly cord from the handset to a socket in the panel
    pts = []; n = 26 * 12; p0, p1 = Vector((-.128, -.070, z + .012)), Vector((-.150, -.225, z + .008))
    for i in range(n + 1):
        t = i / n; a = t * 26 * math.tau; c = p0.lerp(p1, t) + Vector((.026 * math.sin(t * math.pi), 0, 0)); pts.append(tuple(c + Vector((math.cos(a) * .0062, 0, math.sin(a) * .0062 + .0010))))
    sc.tube(pts, .0017, "rubber", seg=5, tess=0); sc.rbox((.020, .016, .012), .004, "plastic_black", T(-.150, -.232, z + .005), .002, tess=0)
    # rim of the little screen
    frame(sc, .240, .180, .012, .020, "plastic_black", T(.062, .164, z + .004), .008, .008, .003, back=True, tess=0)
    def index(p):
        p.fill((236, 232, 216)); p.rect(.002, .002, p.w - .002, p.h - .002, None, (120, 116, 104), .0005)
        for i, t in enumerate(("Blinking: they ring you.", "Glowing: news, no hurry.", "Dark: press it and you ring them.")): p.dot(.012, .0115 + i * .0142, .0032, ((236, 170, 40), (246, 214, 140), (120, 116, 104))[i]); p.text(.020, .0115 + i * .0142, t, .0088, INK, "r", "lm")
    sc.print_(.250, .050, index, T(.062, -.222, z + .0006), "print", 3600)
    sc.pop()

def handset(sc):
    """Lies along y, the ear up, the cups towards the cradle (-z). Origin in its middle."""
    sc.group = "handset"; m = RZ(90)
    with sc.at(m):
        sc.tube(smooth([(-.082, .0, .014), (-.052, 0, .030), (0, 0, .036), (.052, 0, .030), (.082, 0, .014)], 6), [.0125 + .0035 * abs(i - 12) / 12 for i in range(25)], "plastic_black", seg=16, tess=0)
        for s in (-1, 1): sc.lathe([(0, -.012), (.018, -.012), (.0255, -.007), (.0265, .001), (.022, .013), (.014, .022), (0, .026)], "plastic_black", T(s * .088, 0, .004) @ RY(-9 * s) @ RX(90), 28, tess=0); [sc.cyl(.0016, .0008, "slot", T(s * .088 + math.cos(a) * .010, math.sin(a) * .010, -.0082) @ RX(90), 6, tess=0) for a in [i * math.tau / 7 for i in range(7)]]
    sc.print_(.012, .070, lambda p: (p.fill((236, 230, 204)), p.im.paste(p.im.rotate(0), (0, 0))), T(0, 0, .0500), "print", 3000) if False else None

def dial_face(name):
    def draw(p):
        c = p.w / 2; p.fill((22, 23, 26)); p.dot(c, c, .0475, (238, 235, 222)); p.dot(c, c, .0475, None, (60, 60, 60), .0006)
        for a in range(0, 360, 10):
            r = math.radians(a); k = .0445; l = .0085 if a % 30 == 0 else .0045; p.line([(c + math.sin(r) * k, c - math.cos(r) * k), (c + math.sin(r) * (k - l), c - math.cos(r) * (k - l))], INK, .0011 if a % 30 == 0 else .0006)
        for a, t in ((0, "36"), (90, "9"), (180, "18"), (270, "27")): r = math.radians(a); p.text(c + math.sin(r) * .0292, c - math.cos(r) * .0292, t, .0095, INK, "b", "mm")
        for a in (30, 60, 120, 150, 210, 240, 300, 330): r = math.radians(a); p.text(c + math.sin(r) * .0300, c - math.cos(r) * .0300, str(a // 10), .0062, (90, 92, 96), "r", "mm")
        h = 270 if name.startswith("27") else 90; r = math.radians(h)                    # the runway itself, as a grey stripe through the dial
        p.line([(c - math.sin(r) * .021, c + math.cos(r) * .021), (c + math.sin(r) * .021, c - math.cos(r) * .021)], (196, 194, 182), .0075); p.line([(c - .019, c), (c + .019, c)], (240, 238, 228), .0008)
    return draw

def panel(sc):
    sc.group = "desk"; sc.push(slope(*PANEL)); W, H = .955, .570; z = insert(sc, W, H)
    # two runways engraved across the left two thirds, west on the left
    for k, (w, e) in enumerate((("09L", "27R"), ("09R", "27L"))):
        y = .140 - k * .280
        def strip(p, w=w, e=e):
            p.fill(DARK); y0, y1 = p.h / 2 - .030, p.h / 2 + .030; p.rect(.045, y0, p.w - .045, y1, (58, 62, 67)); p.line([(.045, y0), (p.w - .045, y0)], (206, 204, 192), .0008); p.line([(.045, y1), (p.w - .045, y1)], (206, 204, 192), .0008)
            for x in [.110 + i * .024 for i in range(18)]: p.line([(x, p.h / 2), (x + .013, p.h / 2)], (214, 212, 200), .0014)
        sc.print_(.610, .070, strip, T(-.150, y, z + .0003), "engrave", 4000); legend(sc, -.150, y + .116, z, "RUNWAY %s / %s" % (w, e), .0105)
        for j, n in ((0, w), (1, e)):
            x = (-.405, .105)[j]
            with sc.at(T(x, y, z)):
                sc.lathe([(.0580, 0), (.0580, .010), (.0560, .0145), (.0520, .0150), (.0500, .0115), (.0495, .0040), (0, .0040)], "metal_dark", RX(90), 48, tess=0); sc.print_(.0960, .0960, dial_face(n), T(0, 0, .0044), "print_gloss", 4600)
                for a in (45, 135, 225, 315): sc.screw(T(math.cos(math.radians(a)) * .066, math.sin(math.radians(a)) * .066, 0), .0030, "steel")
            legend(sc, x, y + .072, z, n, .0120)
    sc.box((.0012, H - .07, .0004), "ivory", T(.186, 0, z + .0002), 0, tess=0, wear=0)
    for y in (.075, -.078): sc.box((.255, .0010, .0004), "ivory", T(.326, y, z + .0002), 0, tess=0, wear=0)
    legend(sc, .326, H / 2 - .022, z, "FOG", .0105); legend(sc, .326, .060, z, "ELECTRICITY", .0105); legend(sc, .262, -.094, z, "FUEL", .0105); legend(sc, .400, -.094, z, "FIRE COVER", .0105)
    # hazard border round the fuel stop
    sx, sy = STOP
    sc.print_(.128, .128, lambda p: (p.fill((226, 176, 30)), [p.poly([(x, 0), (x + .010, 0), (x + .010 - p.h, p.h), (x - p.h, p.h)], (24, 24, 26)) for x in [i * .020 for i in range(14)]], p.rect(.009, .009, p.w - .009, p.h - .009, (118, 24, 20))), T(sx, sy, z + .0005), "print", 3800)
    legend(sc, sx, sy - .078, z, "stops every pump", .0080, GREY, None, "r")
    # window of the drum
    dx, dy = DRUM; sc.rbox((.084, .100, .010), .006, "metal_dark", T(dx, dy, z + .005), .003, tess=0) if False else None; frame(sc, .056, .074, .014, .016, "metal_dark", T(dx, dy, z + .006), .006, .006, .0025, back=False, tess=0)
    sc.box((.060, .078, .004), "slot", T(dx, dy, z - .002), 0, tess=0, wear=0); legend(sc, dx, dy - .064, z, "category", .0080, GREY, None, "r")
    # notes by other hands
    sc.print_(.112, .046, lambda p: (p.fill((240, 224, 128)), p.hand(.006, .007, "27L sensor sticks", .0092, (40, 50, 110), .0009, 3), p.hand(.006, .021, "when it freezes.", .0092, (40, 50, 110), .0009, 5), p.hand(.006, .034, "Use 27R!", .0092, (160, 40, 34), .0010, 7)), T(-.150, -.262, z + .0010) @ RZ(2.2), "print", 3600, .004)
    sc.pop()

def needle(sc):
    """Points to where the wind comes from (up = 360). Turns round z."""
    sc.group = "needle"; sc.prism([(-.0016, -.026), (.0016, -.026), (.0013, .034), (0, .040), (-.0013, .034)], .0012, "red", T(0, 0, .0010), .0003, tess=0, wear=0); sc.prism([(-.0042, -.027), (.0042, -.027), (.0030, -.013), (-.0030, -.013)], .0012, "red", T(0, 0, .0010), .0003, tess=0, wear=0); sc.cyl(.0052, .0036, "plastic_black", T(0, 0, .0016) @ RX(90), 20, .0010, tess=0)

def drum(sc):
    """A wheel with the four numbers fire cover can have; its axle lies along x. Number k faces the window after k quarter turns."""
    sc.group = "drum"; r = .034; sc.cyl(r, .052, "ivory", RZ(90), 64, .001, tess=0)
    for k, (t, c) in enumerate((("9", (28, 92, 62)), ("7", (190, 120, 20)), ("5", (176, 44, 34)), ("0", (120, 16, 30)))):
        with sc.at(RX(90 * k)):
            bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); w, a, n = .046, math.radians(38), 10; q = K.ATLAS.take(w, 2 * a * r, lambda p, t=t, c=c: (p.fill((234, 230, 216)), p.text(p.w / 2, p.h / 2, t, .046, c, "b", "mm")), 4200)
            g = [[bm.verts.new((sx * w / 2, math.sin(-a + 2 * a * i / n) * (r + .0004), math.cos(-a + 2 * a * i / n) * (r + .0004))) for i in range(n + 1)] for sx in (-1, 1)]
            for i in range(n):
                f = bm.faces.new([g[0][i], g[1][i], g[1][i + 1], g[0][i + 1]])
                for l, (u, v) in zip(f.loops, ((0, i), (1, i), (1, i + 1), (0, i + 1))): l[lay].uv = (q[0] + (q[2] - q[0]) * u, 1 - v / n)
            sc.emit(bm, "print", None, uv="keep", tess=0)

def cover(sc):
    """Clear flap over the fuel stop with a red frame; the hinge is its origin, it hangs down along -y."""
    sc.group = "cover"; w, h, d = .104, .104, .058
    sc.cyl(.0045, w - .010, "steel", RZ(90), 14, .001, tess=0); sc.box((w, .008, .008), "red", T(0, -.006, .002), .002, tess=0)
    for sx in (-1, 1): sc.box((.006, h - .006, .008), "red", T(sx * (w / 2 - .003), -h / 2 - .003, d - .004), .002, tess=0); sc.box((.006, .008, d), "red", T(sx * (w / 2 - .003), -.006, d / 2), .002, tess=0)
    sc.box((w, .010, .010), "red", T(0, -h, d - .004), .002, tess=0); sc.rbox((.034, .012, .010), .003, "red", T(0, -h - .005, d + .001), .002, tess=0)
    sc.box((w - .010, h - .008, .0022), "glass", T(0, -h / 2 - .002, d - .003), .0005, tess=0); sc.box((w - .010, .0022, d - .010), "glass", T(0, -.004, d / 2), .0005, tess=0)
    for sx in (-1, 1): sc.box((.0022, h - .012, d - .012), "glass", T(sx * (w / 2 - .004), -h / 2, d / 2 - .002), .0005, tess=0)
    sc.box((w - .010, .0022, d - .014), "glass", T(0, -h + .002, d / 2 - .002), .0005, tess=0)

def things(sc):
    sc.group = "desk"
    # the laminated card with the condition codes: one look, seven steps, from dry to never
    def card(p):
        p.fill((246, 244, 236)); p.rrect(.0015, .0015, p.w - .0015, p.h - .0015, .004, None, (170, 166, 150), .0006); p.text(.010, .0110, "HOW SLIPPERY IS THE RUNWAY?", .0082, INK, "b", "lm"); p.text(p.w - .010, .0110, "condition codes", .0068, (110, 110, 108), "r", "rm")
        n = 7; w = (p.w - .016) / n
        for i, (c, t, s, col) in enumerate(CODES):
            x = .008 + i * w; p.rrect(x + .001, .0195, x + w - .001, .0545, .003, col); p.text(x + w / 2, .0372, c, .031, (252, 250, 242), "b", "mm")
            tl = t.split("|"); [p.text(x + w / 2, .0610 + j * .0078, q, .0066, INK, "b", "mm") for j, q in enumerate(tl)]
            sl = s.split("|") if "|" in s else [s]; sl = [q for a in sl for q in split(a, w - .002, .0058)]; [p.text(x + w / 2, .0775 + j * .0068, q, .0058, (84, 84, 84), "r", "mm") for j, q in enumerate(sl)]
        p.poly([(.012, .1010), (p.w - .012, .0985), (p.w - .012, .1035)], (196, 60, 48)); p.text(.010, .1085, "stops well", .0062, (84, 84, 84), "r", "lm"); p.text(p.w - .010, .1085, "slides on", .0062, (84, 84, 84), "r", "rm")
    with sc.at(ledge(-.235, .066, .0010, -1.6)): sc.rbox((.396, .118, .0012), .005, "plastic_white", T(0, 0, .0006), .0004, 1, tess=0, wear=0); sc.print_(.392, .114, card, T(0, 0, .0014), "print_gloss", 5200)
    # mug, its ring, pencil, notepad with a count of gulls, a toy snow plough
    ring = lambda p: (p.fill((141, 143, 140)), p.dot(p.w / 2, p.h / 2, .036, None, (108, 92, 74), .0022), p.dot(p.w / 2 + .0006, p.h / 2, .0342, None, (124, 112, 98), .0008))
    mm = ledge(1.075, .070)
    with sc.at(T(1.070, YL + .0008, -.066) @ RY(35)):
        prof = [(0, .003), (.030, .003), (.034, .001), (.037, .006), (.0395, .03), (.040, .086), (.0385, .0885), (.037, .086), (.0365, .03), (.030, .012), (0, .011)]
        sc.lathe(prof, "ivory", None, 36, tess=0, wear=0); sc.tube(smooth([(.038, .072, 0), (.058, .074, 0), (.066, .052, 0), (.057, .027, 0), (.038, .021, 0)], 6), .0048, "ivory", seg=10, tess=0); sc.lathe([(.0368, .066), (0, .066)], "rust", None, 28, tess=0); sc.lathe([(.0402, .050), (.0403, .062)], "marker_blue", None, 36, tess=0)
    with sc.at(ledge(.905, .070, .0006, 3.0)):
        def pad(p):
            p.fill((250, 247, 232)); [p.line([(.004, .020 + i * .0092), (p.w - .004, .020 + i * .0092)], (190, 204, 216), .0004) for i in range(8)]; p.line([(.018, 0), (.018, p.h)], (222, 150, 140), .0005)
            p.hand(.022, .006, "gulls today", .0098, (36, 48, 104), .0008, 2)
            for g in range(3):
                for i in range(4 if g < 2 else 3): p.line([(.024 + g * .026 + i * .0042, .028 + R.uniform(0, .001)), (.0235 + g * .026 + i * .0042, .040)], (36, 48, 104), .0009)
                if g < 2: p.line([(.021 + g * .026, .0385), (.041 + g * .026, .0295)], (36, 48, 104), .0009)
            p.hand(.022, .050, "geese: 1 (angry)", .0098, (36, 48, 104), .0008, 9); p.hand(.022, .070, "ask Ops for new bulbs", .0090, (36, 48, 104), .0008, 12)
        sc.box((.108, .112, .005), "paper", T(0, 0, .0025), .0006, 1, tess=0, wear=0); sc.print_(.106, .110, pad, T(0, 0, .0053), "print", 3600)
        sc.rod((-.020, -.060, .010), (.076, -.022, .010), .0036, "yellow", 6, tess=0); sc.rod((.076, -.022, .010), (.086, -.0180, .010), .0036, "oak", 6, r2=.0006, tess=0); sc.rod((-.020, -.060, .010), (-.028, -.0632, .010), .0038, "copper", 10, tess=0)
    with sc.at(T(-.560, YL, -.068) @ RY(-24)):            # the toy: an orange snow plough somebody's child has lent
        for x in (-.024, .016):
            for zz in (-1, 1): sc.cyl(.0088, .0075, "rubber", T(x, .0088, zz * .0135) @ RX(90), 18, .0015, tess=0); sc.cyl(.0040, .0082, "yellow", T(x, .0088, zz * .0135) @ RX(90), 12, .0006, tess=0)
        sc.box((.070, .009, .021), "paint_black", T(-.002, .0135, 0), .002, tess=0); sc.rbox((.027, .024, .028), .004, "hazard" if False else "yellow", T(.020, .028, 0), .003, tess=0); sc.box((.0012, .010, .022), "slot", T(.0338, .032, 0), .0003, tess=0); [sc.box((.014, .009, .0008), "slot", T(.021, .032, zz * .0142), .0003, tess=0) for zz in (-1, 1)]
        sc.prism([(-.022, 0), (.020, 0), (.022, .018), (-.024, .018)], .027, "red", T(-.015, .019, 0), .002, tess=0); sc.cyl(.0035, .004, "yellow", T(.018, .0425, 0), 12, .0008, tess=0)
        sc.surf(lambda u, v: (.048 + .008 * (2 * v - 1) ** 2 + .010 * (u - .5), .003 + .020 * v, -.026 + .052 * u), 10, 6, "yellow", None, .0012, tess=0); sc.rod((.036, .012, 0), (.048, .012, 0), .0022, "steel", 8, tess=0)
    # tape on the front of the phone panel
    with sc.at(slope(-.925, .012, .0008)): sc.print_(.250, .017, lambda p: (p.fill((232, 226, 204)), p.hand(.008, .0036, "say the RUNWAY twice!", .0100, (40, 46, 60), .0009, 21)), RZ(-.7), "print", 3600)

def split(t, w, size):
    out, cur = [], ""
    for q in t.split(" "):
        c = (cur + " " + q).strip()
        if cur and K.ATLAS.width(c, "r", size) > w: out.append(cur); cur = q
        else: cur = c
    return out + [cur]

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True); TESS[0] = .10; sc = Kit()
    body(sc); phone(sc); handset(sc); panel(sc); needle(sc); drum(sc); cover(sc); things(sc)
    sc.group = "dummy"; sc.box((.01, .01, .01), "slot", T(0, -9, 0), 0, tess=0)
    K.ATLAS.pack(sc, K.OUT + "/atlas.png"); obs = build_objects(sc); print("triangles", tri_count(obs), flush=True); res = None
    if "--fast" not in sys.argv:
        dim = [{"kind": "point", "at": (0, -8, 0), "size": .1, "power": 1.0}]; ALB = {"paint_dark": .05, "panel": .03, "plastic_black": .02, "oak": .3, "plastic_grey": .3, "print": .5, "engrave": .05, "ivory": .7, "metal_dark": .05}
        res = bake(obs, {}, {"r": dim, "g": dim, "b": dim}, int(os.environ.get("SAMPLES", "48")), ALB, {"desk", "handset", "needle", "drum", "cover"}); denoise(obs, res, {"paint_dark": .06, "plastic_grey": .06, "panel": .05, "oak": .05, "mat": .06})
    finish(sc, obs, {}, res, ["desk", "handset", "needle", "drum", "cover"])
if __name__ == "__main__": main()
