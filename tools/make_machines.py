#!/usr/bin/env python3
"""Builds the machines of the server hall, telecom room, battery room, plant hall and workshop, and the remote board in the radar room.
   python3 tools/make_machines.py [--fast] [--sound]   -> assets/machines/*.glb, assets/machines/atlas.png, systems/machines/places.gd   (--fast: no light bake; --sound: only the noises)
Same workshop as tools/make_plant.py. The rooms themselves (walls, floors, lamps, doors) are tools/make_floors.py. Switches and lamps are only placed here;
what they do is written beside them and runs on systems/machines/works.gd (TowerWorks). They also know: v = the new value, b = Building, st = Startup, room = SystemRoom."""
import re, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_plant_kit as kit
kit.ATLAS = kit.Atlas(4096, 4096); kit.OUT = os.path.join(kit.ROOT, "assets", "machines")
from make_plant_kit import *
import make_plant_gear as gear
from make_plant_gear import U, skin, louvre, heading, plinth, rack_box, blank, leds, patch, GEAR, INK
from make_plant_room import loom
import make_plant_room as proom
from make_plant_cab import dzus, legend, line, CREAM, DARK
import make_plant as mp

_take = kit.ATLAS.take
def take(w, h, draw, ppm):
    """Coarser than in the equipment room: these machines are bigger and carry far more signs."""
    a = w * h; return _take(w, h, draw, min(ppm, 3000 if a < .002 else 2500 if a < .008 else 2100 if a < .03 else 1500 if a < .08 else 1100))
kit.ATLAS.take = take
class Kit(Kit):
    """Racks on level 10 are dark grey instead of black: the hall would swallow them."""
    grey = False
    def emit(s, bm, mat, *a, **k): super().emit(bm, "paint_dark" if s.grey and mat == "paint_black" else mat, *a, **k)
FAST = "--fast" in sys.argv; L10, LB, L11 = 41.2, -36.0, 45.5
K0 = dict(tess=0); R = random.Random(21)
def P10(x, z, a=0): return T(x, L10, z) @ RY(a)
def PB(x, z, a=0): return T(x, LB, z) @ RY(a)

# ------------------------------------------------------------------ small shared shapes
def field(sc, x, y, z, w, h, title=None, mat="panel", tc="black", size=.0115):
    """A dark insert plate on a cabinet; switches stand on it. Returns the z of its front."""
    t = .010; sc.rbox((w, h, t), .006, mat, T(x, y, z + t / 2), .0014, tess=0)
    for sx in (-1, 1):
        for sy in (-1, 1): sc.screw(T(x + sx * (w / 2 - .010), y + sy * (h / 2 - .010), z + t), .0040, "steel", "cross")
    if title: sc.plate(title, T(x, y + h / 2 - .021, z + t), size, tc, screws=False)
    return z + t

def cabinet(sc, b, w, h, d, title, sub=None, mat=GEAR, y0=0.0, doors=1, foot=True, solid=True):
    """Free-standing steel cabinet. Returns the z of its front."""
    if solid: b.solid(-w / 2, y0, 0, w / 2, h, d)
    if foot and y0 == 0: plinth(sc, w, d)
    lo = .10 if foot and y0 == 0 else y0
    sc.boxa((-w / 2, lo, 0), (w / 2, h, d - .016), mat, .008); n = max(1, doors)
    for i in range(n): x0 = -w / 2 + w * i / n; skin(sc, x0, lo, x0 + w / n, h - .004, d, mat, ("l" if i < (n + 1) // 2 else "r") if doors else None, 2 if doors else 0)
    if title: heading(sc, T(0, h - .050, d), title, sub)
    return d

def note(sc, x, y, z, w, h, lines, title=None, color=(150, 26, 22), size=None):
    """A printed instruction on the cabinet: what to do, in the order one does it. The letters are as large as the paper allows."""
    if size is None: size = min(.0175, (w - .016) / (max(len(l) for l in lines) * .50), h / (len(lines) * 1.32 + (2.0 if title else .4)))
    def draw(p):
        p.fill((242, 240, 232)); t = 0
        if title: p.rect(0, 0, p.w, size * 1.9, color); p.text(p.w / 2, size * .95, title, size * .98, (246, 242, 234), "b", "mm"); t = size * 1.9
        s = (p.h - t) / (len(lines) + .35)
        for i, l in enumerate(lines): p.text(size * .9, t + s * (i + .68), l, min(size, s * .72), INK, "r", "lm")
    sc.print_(w, h, draw, T(x, y, z + .0006), "print_gloss", 4000)

def hand_pipe(sc, pts, r, mat, seg=20, flanges=(), n=6):
    sc.tube(smooth([tuple(p) for p in pts], n), r, mat, seg=seg, tess=.14)
    for a, d in flanges:
        with sc.at(T(*a) @ {"x": RZ(90), "y": T(), "z": RX(90)}[d]):
            sc.cyl(r * 1.55, .016, "metal_dark", None, 28, .003, **K0); sc.cyl(r * 1.55, .016, "metal_dark", T(0, .019, 0), 28, .003, **K0)
            for i in range(6): sc.cyl(r * .13, .056, "steel", RY(i * 60) @ T(r * 1.30, .0095, 0), 6, .001, **K0)

def pipe(sc, a, c, r, mat, seg=20): sc.rod(a, c, r, mat, seg, tess=.14)
def clamp(sc, m, r):
    """Pipe clamp to a wall behind: m = middle of the pipe, z towards the room, pipe along x."""
    with sc.at(m): sc.cyl(r + .006, .030, "zinc", RZ(90), 22, .002, **K0); sc.boxa((-.012, -.010, -.20), (.012, .010, -r), "zinc", .002, **K0)

def arrow(sc, m, w, text, col, ink=(240, 240, 236)):
    """Flow marker on a pipe: colour band with an arrow and what is inside."""
    def d(p): p.fill(col); h = p.h; p.poly([(p.w - h * 1.0, h * .16), (p.w - h * .22, h * .5), (p.w - h * 1.0, h * .84)], ink); p.text(h * .35, h / 2, text, h * .50, ink, "b", "lm")
    sc.print_(w, .040, d, m, "print", 2600)

def motor(sc, m, r=.13, l=.34, mat="paint_blue"):
    """Electric motor along x: finned body, terminal box, fan cowl at -x, shaft at +x."""
    with sc.at(m):
        sc.cyl(r, l, mat, RZ(90), 40, .006)
        for i in range(24):
            with sc.at(RX(i * 15)): sc.boxa((-l / 2 + .03, r - .004, -.0035), (l / 2 - .03, r + .016, .0035), mat, .002, **K0)
        sc.cyl(r + .018, .085, mat, T(-l / 2 - .03, 0, 0) @ RZ(90), 40, .016, **K0); sc.cyl(r + .010, .03, mat, T(l / 2 + .005, 0, 0) @ RZ(90), 40, .006, **K0)
        for i in range(12):
            with sc.at(T(-l / 2 - .0735, 0, 0) @ RX(i * 30)): sc.boxa((-.001, .03, -.007), (.001, r * .92, .007), "slot", 0, **K0)
        sc.rbox((.13, .085, .10), .010, mat, T(.02, r + .045, .02), .006, **K0); sc.gland(T(.02, r + .045, .070), .010); sc.cyl(.017, .10, "steel", T(l / 2 + .06, 0, 0) @ RZ(90), 18, .002, **K0)
        for x in (-.10, .10): sc.boxa((x - .025, -r - .045, -r * .95), (x + .025, -r + .03, r * .95), mat, .006, **K0)
        sc.print_(.07, .042, lambda p: (p.fill((198, 200, 200)), p.text(.004, .009, "MOTOR 4 kW", .0070, INK, "b", "lm"), p.text(.004, .021, "400 V  50 Hz", .0062, INK, "r", "lm"), p.text(.004, .032, "1450 rpm", .0062, INK, "r", "lm")), T(-.02, .02, r + .0168), "print", 3400)

def pump(sc, m, name, mat="paint_blue"):
    """Water pump on a concrete foot: motor, coupling guard, snail housing with flanges up and to the front."""
    with sc.at(m):
        sc.boxa((-.36, 0, -.20), (.36, .10, .20), "concrete", .012); sc.boxa((-.33, .10, -.17), (.33, .125, .17), "metal_dark", .004, **K0)
        motor(sc, T(-.12, .315, 0), .125, .30, mat)
        sc.rbox((.12, .20, .20), .03, "yellow", T(.115, .315, 0), .006, **K0); [sc.box((.08, .006, .002), "slot", T(.115, .28 + i * .018, .1005), 0, **K0) for i in range(5)]
        sc.cyl(.145, .10, mat, T(.235, .315, 0) @ RZ(90), 40, .022); sc.cyl(.085, .05, mat, T(.30, .315, 0) @ RZ(90), 30, .008, **K0); sc.cyl(.058, .24, mat, T(.235, .46, -.03), 26, .006, **K0)
        for y in (.575,): sc.cyl(.095, .022, mat, T(.235, y, -.03), 28, .004, **K0); [sc.hexbolt(T(.235 + .075 * math.cos(q), y + .011, -.03 + .075 * math.sin(q)) @ RX(-90), .008) for q in [i * math.pi / 3 for i in range(6)]]
        for i in range(8): q = i * math.pi / 4; sc.hexbolt(T(.286, .315 + .115 * math.cos(q), .115 * math.sin(q)) @ RY(90), .007)
        sc.plate(name, T(0, .060, .2005), .026, "white", screws=False, h=.045)

def wheel(sc, m, r=.075, mat="red", spokes=5):
    """Hand wheel lying on +y."""
    with sc.at(m):
        sc.tube([(r * math.cos(a), 0, r * math.sin(a)) for a in [2 * math.pi * i / 36 for i in range(36)]], r * .11, mat, seg=10, closed=True, **K0); sc.cyl(r * .20, .022, mat, None, 18, .004, **K0); sc.cyl(r * .10, .035, "steel", T(0, .006, 0), 6, .001, **K0)
        for i in range(spokes): q = 2 * math.pi * i / spokes; sc.rod((0, 0, 0), (r * math.cos(q), 0, r * math.sin(q)), r * .075, mat, 10, **K0)

def valve_body(sc, m, r, mat="metal_dark"):
    """Ball valve in a pipe along y: body, two flanges, square neck to the front where the lever of the game sits."""
    with sc.at(m):
        sc.cyl(r * 1.5, r * 2.6, mat, None, 28, r * .35, **K0)
        for sy in (-1, 1): sc.cyl(r * 1.85, .018, mat, T(0, sy * r * 1.55, 0), 28, .003, **K0); [sc.cyl(r * .16, .030, "steel", T(r * 1.6 * math.cos(q), sy * r * 1.55, r * 1.6 * math.sin(q)), 6, .001, **K0) for q in [i * math.pi / 3 for i in range(6)]]
        sc.cyl(r * .75, r * 1.2, mat, T(0, 0, r * 1.6) @ RX(90), 22, .004, **K0)

def gauge_stub(sc, x, y, z0, z): sc.cyl(.008, z - z0, "brass", T(x, y, (z0 + z) / 2) @ RX(90), 12, .001, **K0)

def bottle(sc, m, r, h, col, neck="brass", cap=True, band=None):
    """Gas bottle standing on its foot."""
    with sc.at(m):
        sc.lathe([(0, .004), (r * .82, 0), (r, .03), (r, h - r * 1.1), (r * .93, h - r * .62), (r * .70, h - r * .24), (r * .34, h - r * .04), (r * .27, h), (r * .27, h + .045), (0, h + .045)], col, None, 32, tess=.14)
        if band: sc.cyl(r + .0008, .10, band, T(0, h - r * 1.1 - .09, 0), 32, 0, caps=False, wear=0, **K0)
        sc.cyl(r * .20, .07, neck, T(0, h + .075, 0), 14, .003, **K0)
        if cap: wheel(sc, T(0, h + .118, 0), r * .42, "metal_dark", 4)

def drum(sc, m, r, w, mat, cable):
    with sc.at(m):
        for sx in (-1, 1): sc.cyl(r, .016, "oak", T(sx * w / 2, 0, 0) @ RZ(90), 36, .003, **K0)
        for i in range(7): sc.cyl(r * .72 + .004 * (i % 2), w / 7.4, cable, T(-w / 2 + w * (i + .5) / 7, 0, 0) @ RZ(90), 36, w / 26, wear=0, **K0)

def carton(sc, x0, y0, z0, w, h, d, text=None, a=0):
    with sc.at(T(x0, y0, z0) @ RY(a)):
        sc.boxa((-w / 2, 0, -d / 2), (w / 2, h, d / 2), "cardboard", .004, **K0); sc.boxa((-.024, h - .0004, -d / 2), (.024, h + .0008, d / 2 + .0008), "tape", 0, wear=0, **K0); sc.boxa((-.024, h - .06, d / 2), (.024, h, d / 2 + .0008), "tape", 0, wear=0, **K0)
        if text: sc.print_(min(w * .62, .22), .05, lambda p: (p.fill((232, 230, 222)), p.text(p.w / 2, p.h / 2, text, .018, INK, "b", "mm")), T(0, h * .42, d / 2 + .001), "print", 2400)

def shelf(sc, b, w, h, d, n, mat="metal_light", board="metal_dark"):
    """Steel shelf; returns the heights of its boards."""
    b.solid(-w / 2, 0, 0, w / 2, h, d); ys = [.10 + (h - .14) * i / (n - 1) for i in range(n)]
    for sx in (-1, 1):
        for z in (.02, d - .02):
            sc.boxa((sx * (w / 2 - .018) - .018, 0, z - .014), (sx * (w / 2 - .018) + .018, h, z + .014), mat, .002); [sc.box((.007, .016, .0012), "slot", T(sx * (w / 2 - .018), .08 + i * .075, z + .0145), 0, **K0) for i in range(int((h - .1) / .075)) if z > .1]
        sc.rod((sx * (w / 2 - .01), .12, .03), (sx * (w / 2 - .01), h - .1, d - .03), .005, mat, 8, **K0)
    for y in ys: sc.boxa((-w / 2 + .004, y - .028, .006), (w / 2 - .004, y, d - .006), board, .003)
    return ys


# ================================================================== level 10: server hall
Y = lambda u: .10 + u * U
class NoDoor:
    """The servers of make_plant_gear, but in a rack without a door and connected to TowerWorks."""
    def __init__(s, b): s.b = b
    def __getattr__(s, n): return getattr(s.b, n)
    @staticmethod
    def fix(t): return t if not isinstance(t, str) else t.replace("server_switch[", "b.server_switch[").replace("set_server(", "b.set_server(").replace("restart_server(", "b.restart_server(")
    def ctl(s, id, kind, at, label, opts, get, set_, hold=None, lit=None, behind=None, say=None, size=None): s.b.ctl(id, kind, at, label, opts, s.fix(get), s.fix(set_), s.fix(hold), s.fix(lit), None, s.fix(say), size)
    def lamp(s, id, kind, at, label, opts, get, tell=None, size=None, behind=None): s.b.lamp(id, kind, at, label, opts, s.fix(get), s.fix(tell), size)
    def thing(s, *a, **k): pass

def rack_name(sc, text, H, D): sc.print_(.30, .032, lambda p: (p.fill((26, 28, 31)), p.text(p.w / 2, p.h / 2, text, .023, (232, 228, 216), "b", "mm")), T(0, H - .0175, D + .0008), "print", 3400)

def rack_c(sc, b):
    W, D, H = .62, .90, 2.06; F = rack_box(sc, b, W, D, H, solid=False); rack_solid(b, -W / 2, W / 2); q = NoDoor(b); rack_name(sc, "RACK C", H, D)
    for i, (id, n, u0, u, st) in enumerate((("flow", "Flow computer", 24, 3, "plain"), ("display", "Display server", 18.5, 3, "drives"), ("camera", "Camera recorder", 13, 3, "drives"))): gear.server(sc, q, id, n, Y(u0), u, F, i, st, "rack_c"); b.slot[id] = i
    P = patch(sc, Y(32), F); patch(sc, Y(33.2), F); y = Y(29.5); h = 2 * U - .0014; sc.rbox((.447, h, .014), .003, "server_black", T(0, y + h / 2, F + .003), .0016, **K0)
    for i in range(24): x = -.200 + (i % 12) * .0262 + (i % 12 // 6) * .006; yy = y + h / 2 + (.013 if i < 12 else -.013); sc.box((.0165, .0135, .004), "metal_dark", T(x, yy, F + .0102), .0006, **K0)
    leds(sc, -.2045, y + h / 2 + .0235, F + .010, 12, .0267, 5, [0, 0, 1, 0]); leds(sc, -.1965, y + h / 2, F + .010, 12, .0267, 5, 0); gear.patch_cables(sc, P, y + h / 2, F, 31, 18)
    for u0, u, v in ((35, 6, False), (31.6, .4, False), (27.2, 2.2, True), (21.7, 2.3, True), (16.2, 2.2, True), (9, 3.9, True), (0, 3, False), (3, 6, True)): blank(sc, Y(u0), u, F, v)
    note(sc, 0, Y(38), F + .0015, .34, .085, ("A button: press = on or off, hold = start again.", "Smoke? Breaker of rack C off, on the wall behind."), "RACK C", (34, 74, 122))

def card_cage(sc, b, title, job, y0, F, idx):
    """Card cage of one job: two cards that can be pulled, the rest are fixed. The bad one shines red."""
    h = 9 * U - .002; ym = y0 + h / 2; sc.boxa((-.2413, y0, F - .002), (.2413, y0 + h, F + .002), "server_black", .001, **K0); sc.plate(title, T(-.10, y0 + h - .020, F + .002), .0135, "white", screws=False)
    sc.boxa((-.225, y0 + .012, F - .22), (.225, y0 + h - .040, F + .0005), "slot", 0, tess=0); [sc.boxa((-.225, y_ - .003, F - .002), (.225, y_ + .003, F + .006), "metal_light", .001, **K0) for y_ in (y0 + .014, y0 + h - .042)]; leds(sc, .05, y0 + h - .022, F + .002, 9, .0115, idx, [0, 0, 1])
    ch = h - .066; cy = y0 + .018 + ch / 2
    def plate_(x, w, mat): sc.rbox((w - .0014, ch, .006), .0015, mat, T(x, cy, F + .004), .0010, **K0); [sc.screw(T(x, cy + s * (ch / 2 - .010), F + .007), .0034, "steel", "cross") for s in (-1, 1)]
    for i in range(6):
        x = -.2115 + i * .0265 if i < 3 else .1585 + (i - 3) * .0265; plate_(x, .0265, "server_grey"); leds(sc, x, cy + ch * .30, F + .007, 3, 0, idx, [0, 0, 2], -.012); sc.box((.010, ch * .30, .003), "slot", T(x, cy - ch * .10, F + .0065), 0, **K0)
    for n, x in ((1, -.0705), (2, .0705)):
        id = "%s_%d" % (job, n); keep = sc.group; g = "%s-card_%s" % (keep.split("-")[0], id); sc.group = g; m = T(x, cy, F); b.frames[g] = sc.M() @ m; b.part("card_" + id, m, "card", {"card": id})
        with sc.at(m):
            w = .1385; sc.rbox((w, ch, .008), .002, "metal_light", T(0, 0, .005), .0014, **K0); sc.boxa((-w / 2 + .006, -ch / 2 + .006, -.20), (-w / 2 + .009, ch / 2 - .006, .001), "paint_green", 0, **K0); sc.boxa((w / 2 - .012, -ch / 2 + .010, -.16), (w / 2 - .009, ch / 2 - .010, .001), "paint_green", 0, **K0)
            for s in (-1, 1): sc.rbox((w * .62, .020, .014), .004, "marker_blue", T(0, s * (ch / 2 - .018), .015), .003, **K0); sc.cyl(.005, .012, "steel", T(-w / 2 + .012, s * (ch / 2 - .018), .012) @ RX(90), 12, .001, **K0)
            sc.box((w * .74, ch * .30, .0016), "perf_dark", T(0, -ch * .16, .0094), 0, uv="box", **K0)
            sc.print_(w * .80, .030, lambda p, n=n: (p.fill((236, 234, 224)), p.text(p.w / 2, p.h / 2, "%s %d" % (title.split()[0], n), .0165, INK, "b", "mm")), T(0, ch * .24, .0096), "print", 4200)
        sc.group = keep
        b.lamp("card_led_" + id, "led", (x, cy + ch * .115, F + .0092), "", {"size": .010}, 'cards.lamp("%s")' % id, tell='cards.words("%s")' % id, size=(.02, .02)); b.thing("slot_" + id, "card", (x, cy, F + .016), (.134, ch, .020), "Card %s %d" % (title.capitalize(), n), key=id)

def rack_solid(b, x0, x1, H=2.06, D=.90):
    """A rack to bump into. Its cards and buttons sit .10 behind the frame, so the solid box ends just behind them: the player's look has to reach them."""
    b.solid(x0, 0, 0, x1, H, D - .115); [b.solid(x, 0, 0, x + .016, H, D) for x in (x0, x1 - .016)]

def card_rack(name, cages, idx):
    def f(sc, b):
        W, D, H = .62, .90, 2.06; F = rack_box(sc, b, W, D, H, solid=False); rack_solid(b, -W / 2, W / 2); rack_name(sc, name, H, D)
        for i, (t, j) in enumerate(cages): card_cage(sc, b, t, j, Y((22, 11)[i]), F, idx + i)
        for u0, u, v in ((31, 1.4, False), (32.4, 5, True), (37.4, 3.6, False), (20, 2, True), (0, 3, False), (3, 8, True)): blank(sc, Y(u0), u, F, v)
        note(sc, 0, Y(39.2), F + .0015, .34, .085, ("Red lamp = this card is broken.", "Fetch a spare from the drawer, push it in here."), "CARDS", (34, 74, 122))
    return f

def filler(kind):
    """Racks of the airport's other computers: they only live. Three designs, set up many times."""
    def f(sc, b):
        W, D, H = .62, .90, 2.06; F = rack_box(sc, b, W, D, H, solid=False); r = random.Random(kind * 7 + 3); u = 1.0; idx = 8 + kind * 3
        rack_name(sc, ("AIRPORT NETWORK", "WEATHER MODEL", "ARCHIVE")[kind], H, D)
        while u < 39.5:
            left = 41 - u; n = min(left, r.choice(((1, 1, 2, 1), (2, 2, 1, 4), (4, 4, 3, 2))[kind])); y = Y(u); h = n * U - .0016; ym = y + h / 2; i = idx + r.randrange(3); t = r.random()
            if t < .16: blank(sc, y, n, F, n > 1)
            else:
                sc.boxa((-.2235, y, F - .30), (.2235, y + h, F), "metal_dark", 0, tess=.4); sc.rbox((.4470, h, .012), .003, "server_black" if r.random() < .8 else "server_grey", T(0, ym, F + .003), .0014, **K0)
                for sx in (-1, 1): sc.boxa((sx * .2413, y, F - .002), (sx * .2240, y + h, F + .0022), "metal_light", .0008, **K0)
                Z = F + .009
                if kind == 0 or n == 1:
                    for c in range(12): sc.box((.022, h * .52, .003), "slot", T(-.195 + c * .0265, ym - h * .06, Z), 0, **K0)
                    leds(sc, -.200, ym + h * .33, Z, 12, .0265, i, [0, 0, 1, 0]); leds(sc, .145, ym, Z, 5, .012, i, [0, 2, 0, 0, 1])
                elif kind == 1: sc.box((.36, h - .020, .0016), "perf_dark", T(-.03, ym, Z), 0, uv="box", **K0); leds(sc, .176, ym - h * .25, Z, max(2, int(n * 2)), 0, i, [0, 0, 2, 0], h * .5 / max(2, int(n * 2))); sc.cyl(.009, .004, "metal_light", T(.200, ym, Z + .001) @ RX(90), 18, .001, **K0)
                else:
                    for c in range(12): x = -.200 + c * .0350; sc.rbox((.0320, h * .86, .006), .0015, "metal_light" if (c + i) % 5 else "metal_dark", T(x, ym, Z), .001, **K0); sc.box((.020, h * .50, .002), "slot", T(x, ym - h * .05, Z + .003), 0, **K0); leds(sc, x, ym + h * .34, Z + .003, 1, 0, i, 0 if (c * 7 + i) % 6 else 2)
            u += n
        if kind != 1:                                    # cables down the sides
            cols = ["cable_blue", "cable_white", "cable_yellow", "cable_blue"]
            for c in range(16): x = r.choice((-1, 1)); y0, y1 = sorted((Y(r.uniform(4, 36)), Y(r.uniform(4, 36)))); xs = r.uniform(.05, .20); sc.tube(smooth([(x * xs, y1, F + .012), (x * (xs + .02), y1 - .02, F + .040), (x * .262, y1 - .07, F + .030 + r.uniform(0, .02)), (x * .264, y0 + .07, F + .030), (x * .24, y0, F + .012)], 5), .0028, r.choice(cols), seg=5, wear=0, **K0)
    return f

def hall_air(n):
    def f(sc, b):
        """Cooling unit of the hall: blows cold air under the raised floor."""
        W, H, D = 1.30, 1.98, .72; F = cabinet(sc, b, W, H, D, "COOLING UNIT %d" % n, "cold air for the racks", "paint_white", doors=2)
        louvre(sc, T(0, .52, D), 1.04, .62, 22, "paint_white"); z = field(sc, 0, 1.36, D, .62, .34, "WATER FROM THE BASEMENT")
        b.lamp("air%d_run" % n, "pilot", (-.235, 1.365, z), "Blows", {"color": "green"}, 'pick(water.power() and water.flow > 0.12, "green", pick(water.power(), "red blink", "off"))', tell="water.flow_words()")
        b.lamp("air%d_fresh" % n, "pilot", (-.165, 1.365, z), "Outside", {"color": "blue"}, "water.fresh", tell='pick(water.fresh, "Outside air is blown in instead of cooled air", "Dark: outside air is shut")')
        b.lamp("air%d_deg" % n, "gauge", (-.030, 1.345, z), "Water in", {"min": 0, "max": 30, "unit": "C", "marks": 4, "zones": [[4, 10, "green"], [18, 30, "red"]], "size": .120}, "water.supply", tell="water.supply_words()")
        b.lamp("air%d_back" % n, "gauge", (.115, 1.345, z), "Water out", {"min": 0, "max": 30, "unit": "C", "marks": 4, "size": .120}, "water.back_c", tell='"Warm water back to the basement: %d degrees" % roundi(water.back_c)')
        b.ctl("air%d_fresh_sw" % n, "toggle", (.240, 1.345, z), "Outside air", {"positions": ["Shut", "Open"], "what": "Outside air"}, "water.fresh", "water.set_fresh(v)")
        for i, (y, c) in enumerate(((1.62, "marker_blue"), (1.52, "red"))): pipe(sc, (W / 2 + .001, y, .20), (W / 2 + .10, y, .20), .030, c); sc.tube(smooth([(W / 2 + .08, y, .20), (W / 2 + .14, y, .20), (W / 2 + .14, y - .10, .20), (W / 2 + .14, .3, .20), (W / 2 + .14, -.05, .20)], 5), .030, c, seg=16, tess=.2)
        sc.boxa((-W / 2 + .06, H, .08), (W / 2 - .06, H + .10, D - .08), "zinc", .004); louvre(sc, T(0, H + .05, D - .08), W - .2, .08, 4, "zinc")
    return f

def spares(sc, b):
    """Drawer cabinet with spare cards beside the door, a laptop and a mug on it."""
    W, H, D = .92, .98, .55; b.solid(-W / 2, 0, 0, W / 2, H, D); sc.boxa((-W / 2, .05, 0), (W / 2, H - .03, D - .02), "paint_blue", .006); sc.boxa((-W / 2 + .02, 0, .03), (W / 2 - .02, .05, D - .06), "paint_dark", .003); sc.boxa((-W / 2 - .01, H - .03, 0), (W / 2 + .01, H, D + .005), "oak", .004)
    for i, t in enumerate(("FUSES, CLIPS", "CABLES", "CARDS")):
        y0 = .07 + i * .285; h = .27
        if t == "CARDS": continue
        sc.boxa((-W / 2 + .015, y0, D - .024), (W / 2 - .015, y0 + h, D - .002), "paint_blue", .004); sc.boxa((-.16, y0 + h - .075, D - .003), (.16, y0 + h - .055, D + .018), "metal_light", .006, **K0); sc.print_(.20, .036, lambda p, t=t: (p.fill((236, 234, 224)), p.text(p.w / 2, p.h / 2, t, .018, INK, "b", "mm")), T(0, y0 + h * .45, D - .0014), "print", 3000)
    keep = sc.group; g = "spares-drawer"; sc.group = g; y0 = .07 + 2 * .285; h = .27; m = T(0, y0, D); b.frames[g] = sc.M() @ m; b.part("card_drawer", m, "drawer", {"out": .34})
    with sc.at(m):
        sc.boxa((-W / 2 + .015, 0, -.024), (W / 2 - .015, h, -.002), "paint_blue", .004); sc.boxa((-.16, h - .075, -.003), (.16, h - .055, .018), "metal_light", .006, **K0); sc.plate("SPARE CARDS", T(0, h * .45, -.002), .022, "white", screws=False)
        sc.boxa((-W / 2 + .03, .01, -.46), (W / 2 - .03, .02, -.024), "metal_dark", 0, **K0); [sc.boxa((sx * (W / 2 - .034) - .004, .02, -.46), (sx * (W / 2 - .034) + .004, h - .05, -.024), "metal_dark", 0, **K0) for sx in (-1, 1)]; sc.boxa((-W / 2 + .04, .02, -.44), (W / 2 - .04, .06, -.04), "foam", .004, **K0)
        for i in range(4): x = -.30 + i * .20; sc.boxa((x - .069, .06, -.40), (x + .069, .075, -.07), "metal_light", .002, **K0); sc.boxa((x - .06, .075, -.38), (x + .06, .078, -.10), "paint_green", 0, **K0); [sc.box((.03, .010, .03), "slot", T(x - .03 + (j % 3) * .032, .083, -.32 + (j // 3) * .07), .002, **K0) for j in range(9)]
    sc.group = keep; b.thing("spare_card", "take", (0, y0 + h / 2, D + .012), (W - .04, h, .03), "Spare cards", key="card")
    with sc.at(T(-.22, H, .27) @ RY(10)): sc.boxa((-.16, 0, -.11), (.16, .016, .11), "metal_dark", .004, **K0); sc.boxa((-.155, .016, -.105), (.155, .017, .02), "slot", 0, **K0); sc.box((.32, .21, .008), "metal_dark", T(0, .118, -.135) @ RX(-14), .004, **K0); sc.box((.30, .185, .001), "lcd", T(0, .118, -.1305) @ RX(-14), 0, **K0)
    with sc.at(T(.30, H, .30)): sc.lathe([(0, .004), (.036, 0), (.040, .09), (.037, .09), (.034, .010), (0, .008)], "white_gloss", None, 30, wear=0, **K0); sc.lathe([(0, .074), (.0365, .074)], "coffee", None, 22, wear=0, **K0); sc.tube(smooth([(.039, .072, 0), (.062, .066, 0), (.060, .030, 0), (.038, .024, 0)], 5), .0045, "white_gloss", seg=8, wear=0, **K0)

def gas(sc, b):
    """Five red bottles that put out a fire in the hall, their common pipe, and the nozzle pipe up to the ceiling."""
    b.solid(-.86, 0, .02, .86, 1.75, .36)
    for i in range(5): x = -.62 + i * .31; bottle(sc, T(x, .02, .19), .115, 1.38, "red", band="yellow"); sc.tube(smooth([(x, 1.50, .19), (x, 1.58, .16), (x, 1.68, .12), (x, 1.76, .10)], 4), .011, "copper", seg=10, **K0)
    for y in (.42, 1.10): sc.boxa((-.82, y - .022, .055), (.82, y + .022, .070), "zinc", .003, **K0); [sc.tube([(-.62 + i * .31 + .119 * math.cos(q), y, .19 + .119 * math.sin(q)) for q in [math.pi * k_ / 14 for k_ in range(15)]], .006, "zinc", seg=6, **K0) for i in range(5)]
    pipe(sc, (-.75, 1.78, .10), (.80, 1.78, .10), .030, "red"); hand_pipe(sc, [(.74, 1.78, .10), (.88, 1.78, .10), (.88, 1.92, .10), (.88, 2.40, .10), (.88, 2.92, .10)], .030, "red", flanges=[((.88, 2.1, .10), "y")]); [clamp(sc, T(x, 1.78, .10), .030) for x in (-.6, 0, .6)]
    sc.rbox((1.40, .16, .010), .008, "red", T(0, 1.97, .012), .002, **K0); sc.print_(1.36, .13, lambda p: (p.fill((168, 28, 24)), p.text(p.w / 2, .042, "FIRE GAS FOR THE SERVER HALL", .044, (246, 242, 234), "b", "mm"), p.text(p.w / 2, .097, "Bell rings and the clock runs? Leave the room.", .032, (250, 214, 90), "r", "mm")), T(0, 1.97, .0176), "print", 1800)
    b.lamp("gas_bar", "gauge", (-.80, 1.60, .115), "", {"min": 0, "max": 60, "unit": "bar", "marks": 4, "zones": [[38, 60, "green"], [0, 25, "red"]], "size": .10, "plate": False}, 'pick(fire.gas == "empty" or fire.gas == "out", 2.0, 42.0)', tell="fire.gas_words()"); gauge_stub(sc, -.80, 1.60, .06, .115)

def fire_panel(sc, b):
    w, h, d = .74, .92, .15; b.solid(-w / 2, -h / 2, 0, w / 2, h / 2, d); sc.boxa((-w / 2, -h / 2, 0), (w / 2, h / 2, d - .014), "red", .006); skin(sc, -w / 2, -h / 2, w / 2, h / 2, d, "red", "l", 2); heading(sc, T(0, h / 2 - .040, d), "FIRE PANEL", None, .30); z = field(sc, 0, .225, d, .66, .27)
    for i, (id, n) in enumerate((("hall", "Server"), ("telecom", "Telecom"), ("battery", "Battery"), ("equipment", "Equip."), ("cab", "Cab"), ("plant", "Plant"), ("workshop", "Workshop"))): b.lamp("zone_" + id, "pilot", (-.258 + i * .0715, .265, z), n, {"color": "red"}, 'fire.zone_lamp("%s")' % id, tell='fire.zone_words("%s")' % id)
    legend(sc, 0, .345, z, "WHERE IT SMOKES", .0100); b.lamp("gas_lamp", "pilot", (.271, .265, z), "Gas", {"color": "green"}, "fire.gas_lamp()", tell="fire.gas_words()")
    b.ctl("fire_silence", "button", (-.19, .150, z), "Bells off", {"color": "yellow", "what": "Bells off", "action": "silence the bells"}, "", "fire.silence()", lit='fire.alarm != "" and not fire.silent'); b.ctl("fire_reset", "button", (.0, .150, z), "Reset", {"color": "blue", "what": "Fire panel reset", "action": "end the alarm once the air is clean"}, "", "fire.reset()", lit='fire.alarm != "" and fire.silent')
    b.ctl("dampers", "rotary", (.19, .142, z), "Air flaps", {"positions": ["Shut", "Auto", "Open"], "values": ["SHUT", "AUTO", "OPEN"], "what": "Air flaps of the server hall"}, "fire.dampers", "fire.set_dampers(v)")
    z = field(sc, 0, -.115, d, .66, .36, "GAS FOR THE SERVER HALL", tc="red"); sc.rbox((.170, .080, .003), .004, "slot", T(-.205, -.075, z + .0008), .001, **K0); b.lamp("gas_seconds", "seven", (-.205, -.075, z + .0024), "Seconds", {"digits": 2, "size": .046, "color": "red"}, 'pick(fire.gas == "count", fire.seconds(), 0)', tell="fire.gas_words()", size=(.16, .08)); legend(sc, -.205, -.135, z, "SECONDS UNTIL IT BLOWS", .0082)
    b.ctl("gas_hold", "button", (0, -.090, z), "Hold the gas", {"color": "yellow", "what": "Hold the gas", "action": "stop the clock for a while"}, "", "fire.hold()", lit='fire.gas == "count"'); b.ctl("gas_release", "mushroom", (.205, -.090, z), "Gas now", {"color": "red", "what": "Gas now", "action": "blow the gas in at once"}, "", "fire.release()")
    note(sc, 0, -.228, z, .60, .092, ("1  Rack C off. It is most often the cause.", "2  Bells off. Look whether the smoke goes away.", "3  Clean air? Press Reset, then rack C on."), "SMOKE")
    note(sc, 0, -.375, d, .56, .070, ("Gas used up? The fire brigade refills it before the next shift.",), None)

def hall_supply(sc, b):
    W, H, D = 1.00, 1.96, .34; cabinet(sc, b, W, H, D, "SUPPLY OF THE HALL", "always from the batteries", doors=2); z = field(sc, -.23, 1.42, D, .46, .42, "FROM THE CLEAN BOARD")
    b.lamp("hall_kw", "gauge", (-.335, 1.44, z), "Load", {"min": 0, "max": 20, "unit": "kW", "marks": 5, "zones": [[16, 20, "red"]], "size": .150}, "b.load_kw.UPS", tell='"The computers draw %.1f kW" % b.load_kw.UPS'); b.lamp("hall_min", "gauge", (-.130, 1.44, z), "Batteries", {"min": 0, "max": 100, "unit": "%", "marks": 5, "zones": [[0, 25, "red"]], "size": .150}, "b.ups_share() * 100.0", tell='"The batteries are %d percent full" % roundi(b.ups_share() * 100.0)')
    b.lamp("hall_on", "pilot", (-.335, 1.275, z), "Supply", {"color": "green"}, 'pick(b.board.UPS, "green", "red blink")'); b.lamp("hall_batt", "pilot", (-.235, 1.275, z), "On battery", {"color": "amber"}, 'pick(b.on_battery(), "amber blink", "off")')
    z = field(sc, .25, 1.42, D, .40, .42, "RACK C"); b.ctl("rack_c_breaker", "breaker_big", (.25, 1.435, z), "Rack C", {"what": "Breaker of rack C", "amps": 32}, 'b.breakers.get("rack_c", "on")', 'b.set_breaker("rack_c", str(v) == "on")'); note(sc, .25, 1.262, z, .32, .055, ("Flow, wall screens and cameras go dark.",), None)
    louvre(sc, T(-.24, .62, D), .38, .50, 16); louvre(sc, T(.24, .62, D), .38, .50, 16); sc.warning(T(0, 1.03, D + .001), .105, "400 volts inside")
    for i in range(5): x = -.36 + i * .18; sc.gland(T(x, H, .16) @ RX(-90), .018, "brass"); sc.tube([(x, H + .02, .16), (x, H + .5, .16), (x, 3.0, .16)], .015, ["cable_black", "cable_orange"][i % 2], seg=10, wear=0, tess=.3)


# ================================================================== level 10: telecom room
SITES = (("radar", "RADAR HEAD", 1), ("radio", "RADIO SITE", 1), ("ils", "LANDING BEAMS", 2), ("wx", "WEATHER MASTS", 2))
def patch_field(sc, b):
    W, H, D = 1.04, 2.04, .46; F = cabinet(sc, b, W, H, D - .02, "LIGHT CABLES", "one plug for every place outside", doors=0); f = F
    sc.boxa((-W / 2 + .03, .86, f - .002), (W / 2 - .03, H - .11, f + .004), "server_black", .002); z = f + .004
    for x, n, c, g in ((-.005, "NORTH WAY", "blue", 1), (.255, "SOUTH WAY", "green", 2)):
        sc.plate(n, T(x, H - .145, z), .0155, c, screws=False, w=.20); b.lamp("way_%d" % g, "pilot", (x, H - .205, z), "Light", {"color": "green"}, 'pick(fibre.good[%d], "green", "red blink")' % g, tell='pick(fibre.good[%d], "Light comes through the cable in the %s", "The cable in the %s is cut. Move its plugs to the other socket")' % (g, n.split()[0].lower(), n.split()[0].lower()))
    for i, (s, n, _) in enumerate(SITES):
        y = 1.63 - i * .185; sc.boxa((-W / 2 + .05, y + .088, z), (W / 2 - .05, y + .0895, z + .0006), "ivory", 0, wear=0, **K0) if i else None; sc.plate(n, T(-.335, y + .015, z), .0165, "white", screws=False, w=.27)
        for g, x in ((1, -.005), (2, .255)):
            sc.rbox((.090, .060, .008), .005, "metal_light", T(x, y, z + .004), .0015, **K0); sc.cyl(.015, .010, "brass", T(x, y, z + .010) @ RX(90), 20, .001, **K0); sc.cyl(.009, .002, "slot", T(x, y, z + .0158) @ RX(90), 16, 0, **K0); b.lamp("port_%s_%d" % (s, g), "led", (x + .074, y, z), "", {"size": .009}, 'fibre.lamp("%s", %d)' % (s, g), tell='fibre.words("%s")' % s, size=(.02, .02))
            gg = "%s-cable_%s_%d" % (sc.group, s, g); keep = sc.group; sc.group = gg; b.frames[gg] = b.frames[b.id]; b.part("cable_%s_%d" % (s, g), T(), "cable", {"site": s, "way": g})
            sc.cyl(.0125, .034, "marker_blue" if g == 1 else "green", T(x, y, z + .032) @ RX(90), 18, .002, **K0); sc.cyl(.009, .03, "rubber", T(x, y, z + .062) @ RX(90), 14, .003, r2=.005, **K0); xe = -.12 + i * .080
            sc.tube(smooth([(x, y, z + .070), (x, y - .006, z + .100), (x + .01, y - .06, z + .118), ((x + xe) / 2 + .02, y * .45 + .46, z + .105 - i * .006), (xe, .90, z + .050), (xe, .82, z + .012)], 9), .0052, "cable_yellow", seg=8, wear=0, **K0); sc.group = keep
        b.thing("plug_" + s, "plug", (.125, y, z + .06), (.42, .13, .09), n.capitalize(), key=s)
    for i in range(4): x = -.12 + i * .080; sc.gland(T(x, .835, z - .004), .011, "brass")
    skin(sc, -W / 2, .10, W / 2, .80, f, GEAR, "l", 2); note(sc, .0, .60, f, .52, .13, ("Red light = the cable outside is cut.", "Pull the plug, push it into the other socket.", "Radio link on the remote board helps until then."), "NO LIGHT?", (34, 74, 122), .0145); louvre(sc, T(0, .33, f), .60, .26, 9)
    for sx in (-1, 1): sc.boxa((sx * .40 - .09, H, .10), (sx * .40 + .09, H + .03, .30), "metal_dark", .003, **K0); [sc.tube(smooth([(sx * .40 - .05 + i * .033, H + .02, .20), (sx * .40 - .05 + i * .033, H + .3, .20), (sx * .40 - .05 + i * .030, 2.62, .22)], 4), .011, "cable_orange" if sx > 0 else "cable_blue", seg=8, wear=0, **K0) for i in range(4)]

def pair_block(sc, b, x, y, z, title, id, get, set_, n1, n2, names=("1", "2"), values=("1", "AUTO", "2")):
    """Two machines of which one works: a dial 1 / AUTO / 2 and for each a lamp and a Reset button."""
    legend(sc, x, y + .185, z, title, .0125); b.ctl(id, "rotary", (x, y + .100, z), "", {"positions": [names[0], "Auto", names[1]], "values": list(values), "what": title.capitalize()}, get, set_)
    for n, sx in ((1, -1), (2, 1)): b.lamp("%s_lamp%d" % (id, n), "pilot", (x + sx * .062, y + .002, z), "%s" % names[n - 1], {"color": "green"}, (n1 % n) , tell=(n2 % n)); 

def radar_cab(sc, b):
    W, H, D = 1.36, 2.04, .52; cabinet(sc, b, W, H, D, "RADAR", "the aerial on its mast, 2 km north", doors=3)
    cols = (-.445, 0, .445); names = (("AERIAL MOTOR", "motor", "motors", ("1", "2")), ("TRANSMITTER", "channel", "channels", ("A", "B")), ("DRY AIR", "dryer", "dryers", ("1", "2")))
    for x, (t, id, var, nm) in zip(cols, names):
        z = field(sc, x, 1.46, D, .42, .70, t, size=.0140); lab = {"motor": "Radar motor", "channel": "Radar channel", "dryer": "Air dryer"}[id]
        b.ctl("cab_" + id, "rotary", (x, 1.625, z), lab, {"positions": [nm[0], "Auto", nm[1]], "values": ["1", "AUTO", "2"], "what": lab}, "radar.%s.pick" % var, 'radar.pick("%s", v)' % id)
        for n, sx in ((1, -1), (2, 1)):
            b.lamp("%s_lamp%d" % (id, n), "pilot", (x + sx * .115, 1.475, z), nm[n - 1], {"color": "green"}, 'radar.unit_lamp("%s", %d)' % (id, n), tell='radar.unit_words("%s", %d)' % (id, n)); b.ctl("%s_reset%d" % (id, n), "button", (x + sx * .050, 1.470, z), "Reset", {"color": "amber", "what": "%s %s reset" % (lab, nm[n - 1]), "action": "start it again"}, "", 'radar.reset("%s", %d)' % (id, n), lit='not radar.%s.well[%d]' % (var, n))
        line(sc, x - .18, x + .18, 1.395, z)
    z = D + .010; x = cols[0]
    b.lamp("aerial_rpm", "gauge", (x - .095, 1.255, z), "Turns", {"min": 0, "max": 20, "unit": "rpm", "marks": 5, "zones": [[13, 17, "green"]], "size": .135}, "pick(st == null, 0.0, st.rpm)", tell='"The aerial turns %.0f times a minute, it should be 15" % pick(st == null, 0.0, st.rpm)')
    b.ctl("cab_heat", "rotary", (x + .095, 1.260, z), "Aerial heating", {"positions": ["Off", "Auto", "On"], "values": ["OFF", "AUTO", "ON"], "what": "Aerial heating"}, "radar.heat", "radar.set_heat(v)"); b.lamp("ice_lamp", "pilot", (x + .095, 1.160, z), "Ice", {"color": "blue"}, 'pick(radar.ice > 0.35, "red blink", pick(radar.ice > 0.05, "blue", "off"))', tell="radar.ice_words()")
    x = cols[1]; b.lamp("radar_power", "gauge", (x - .095, 1.255, z), "Sends", {"min": 0, "max": 40, "unit": "kV", "marks": 5, "zones": [[26, 32, "green"]], "size": .135}, "pick(st == null, 0.0, st.kv)", tell='"%d thousand volts" % roundi(pick(st == null, 0.0, st.kv))'); note(sc, x + .098, 1.250, z, .17, .150, ("The dial chooses", "which one works.", "Auto changes over", "by itself after", "three minutes."), "A OR B", (34, 74, 122), .0120)
    x = cols[2]; b.lamp("dry_air", "gauge", (x - .095, 1.255, z), "Dry air", {"min": 0, "max": .6, "unit": "bar", "marks": 4, "zones": [[.28, .42, "green"], [0, .12, "red"]], "size": .135}, "radar.air", tell="radar.air_words()"); b.ctl("air_bottle", "toggle", (x + .095, 1.262, z), "Air bottle", {"positions": ["Shut", "Open"], "what": "Air bottle"}, "radar.refill", "radar.set_refill(v)")
    for x in cols: louvre(sc, T(x, .55, D), .32, .46, 15)
    sc.warning(T(0, .93, D + .001), .10, "30 000 volts|when the aerial turns")
    # wave guide: a flat copper tube that leaves through the ceiling, and the air bottle beside the cabinet
    sc.boxa((.05, H, .20), (.13, 3.0, .245), "copper", .004, tess=.2); [sc.boxa((.035, y, .185), (.145, y + .018, .26), "brass", .003, **K0) for y in (H + .02, H + .46, H + .48)]
    sc.tube(smooth([(.445, H, .22), (.445, H + .12, .22), (.40, H + .26, .22), (.20, H + .30, .22), (.13, H + .30, .22)], 6), .009, "copper", seg=8, **K0)

def tx(sc, b):
    """Transmitters and receivers of the four desks in two racks."""
    k = K0; rack_solid(b, -.64, .64)
    for sx in (-1, 1):
        with sc.at(T(sx * .32, 0, 0)): rack_box(sc, b, .62, .90, 2.06, solid=False); rack_name(sc, ("TRANSMITTERS", "AERIALS")[sx > 0], 2.06, .90)
    F = .80; xl = -.32
    for i, (p, n, fq) in enumerate((("TWR", "TOWER", "118.300"), ("GND", "GROUND", "121.700"), ("DEL", "DELIVERY", "121.850"), ("APP", "APPROACH", "124.350"))):
        y0 = Y(31 - i * 8); h = 8 * U - .004; ym = y0 + h / 2; sc.rbox((.4826, h, .012), .003, "server_grey", T(xl, ym, F + .002), .002, **k); Z = F + .008
        for sx in (-1, 1): sc.tube(smooth([(xl + sx * .222, ym - .085, F), (xl + sx * .222, ym - .085, F + .040), (xl + sx * .222, ym + .085, F + .040), (xl + sx * .222, ym + .085, F)], 4), .0052, "metal_light", seg=10, **k)
        sc.plate(n, T(xl - .10, y0 + h - .030, Z), .0165, "black", screws=False); sc.plate(fq + " MHz", T(xl + .105, y0 + h - .030, Z), .0125, "white", screws=False)
        b.lamp("tx_watts_" + p, "gauge", (xl - .125, ym - .035, Z), "Watts", {"min": 0, "max": 60, "unit": "W", "marks": 4, "size": .120, "damping": .5}, 'radio.watts("%s")' % p, tell='radio.words("%s")' % p)
        b.lamp("tx_lamp_" + p, "pilot", (xl + .005, ym - .010, Z), "Sends", {"color": "green"}, 'radio.lamp("%s")' % p, tell='radio.words("%s")' % p)
        b.ctl("tx_key_" + p, "button", (xl + .115, ym - .025, Z), "Hold to stop", {"color": "red", "what": "%s transmitter" % n.capitalize(), "hold": 1.0, "hold_action": "switch it off and on"}, "", "false", hold='radio.stop_sending("%s")' % p, lit='radio.stuck["%s"]' % p)
        for j in range(6): sc.box((.150, .0035, .002), "slot", T(xl + .03, y0 + .016 + j * .0085, Z), 0, **k)
    with sc.at(T(xl, 0, 0)): blank(sc, Y(0), 7, F, True); blank(sc, Y(39), 2, F)
    with sc.at(T(.32, 0, 0)):
        z = field(sc, 0, 1.52, F + .002, .46, .60, "AERIALS", size=.0140); b.lamp("returned", "gauge", (-.115, 1.64, z), "Returned", {"min": 0, "max": 50, "unit": "%", "marks": 6, "zones": [[0, 12, "green"], [25, 50, "red"]], "size": .150}, "radio.returned()", tell='"%d percent of the power comes back from the aerial, up to 12 is good" % roundi(radio.returned())')
        b.ctl("tx_aerial", "rotary", (.110, 1.645, z), "Aerial", {"positions": ["Roof", "Mast"], "values": ["ROOF", "MAST"], "what": "Aerial"}, "radio.aerial()", 'pick(v == radio.aerial(), null, radio.other_aerial())')
        b.lamp("plug_wet", "pilot", (-.115, 1.455, z), "Water in it", {"color": "red"}, 'pick(radio.wet() != "", "red blink", "off")', tell='pick(radio.wet() == "", "The plugs of both aerials are dry", "Water in the plug of the aerial. Press Dry the plug")'); b.ctl("dry_plug", "button", (.110, 1.460, z), "Dry the plug", {"color": "blue", "what": "Dry the plug", "action": "blow warm air through it"}, "", "radio.blow()", lit='radio.wet() != ""')
        note(sc, 0, 1.305, z, .40, .115, ("Needle far up: power comes back.", "Turn to the other aerial, dry the plug."), "PILOTS DO NOT ANSWER?", (34, 74, 122), .0125)
        y1 = Y(14); hh = 8 * U; sc.boxa((-.2413, y1, F - .002), (.2413, y1 + hh, F + .002), "metal_light", .001, **k)
        for i in range(4): x = -.165 + i * .110; sc.cyl(.046, .06, "brushed", T(x, y1 + .215, F + .030) @ RX(90), 32, .004, **k); sc.cyl(.012, .02, "brass", T(x, y1 + .215, F + .068) @ RX(90), 6, .001, smooth=20, **k); sc.cyl(.0035, .05, "steel", T(x, y1 + .215, F + .088) @ RX(90), 10, .0006, **k); sc.cyl(.011, .022, "steel", T(x, y1 + .080, F + .012) @ RX(90), 18, .001, **k); sc.tube(smooth([(x, y1 + .080, F + .024), (x, y1 + .07, F + .07), (x + .02, y1 - .02, F + .08), (.17 + i * .012, y1 - .14, F + .04), (.17 + i * .012, y1 - .30, F + .02)], 6), .0062, "cable_black", seg=8, wear=0, **k)
        for u0, u, v in ((0, 3, False), (3, 10.8, True), (22.2, 1.4, False), (39, 2, False)): blank(sc, Y(u0), u, F, v)
    for i in range(4): sc.tube(smooth([(.14 + i * .10, 2.06, .30), (.14 + i * .10, 2.3, .30), (.14 + i * .10, 2.62, .34)], 4), .016, "cable_black", seg=10, wear=0, **k)

def doors_cab(sc, b):
    """Doors and cameras: a picture of the tower with a lamp at every door."""
    w, h, d = 1.16, 1.02, .16; b.solid(-w / 2, .90, 0, w / 2, .90 + h, d); sc.boxa((-w / 2, .90, 0), (w / 2, .90 + h, d - .014), GEAR, .006); skin(sc, -w / 2, .90, w / 2, .90 + h, d, GEAR, "l", 2); heading(sc, T(0, .90 + h - .045, d), "DOORS AND CAMERAS")
    z = field(sc, -.28, 1.38, d, .53, .80, "DOORS"); DOORS = (("roof", "Roof door"), ("hall", "Server hall"), ("telecom", "Telecom"), ("battery", "Battery"), ("entrance", "Entrance"), ("plant", "Plant hall"), ("workshop", "Workshop"))
    def tower(p):
        p.fill((34, 36, 40)); c = (118, 124, 130); x = p.w / 2; p.poly([(x - .085, .03), (x + .085, .03), (x + .072, .10), (x - .072, .10)], c); p.rect(x - .095, .10, x + .095, .115, c); p.rect(x - .058, .115, x + .058, .30, (78, 84, 90)); p.rect(x - .040, .30, x + .040, .52, (62, 66, 72)); p.rect(0, .52, p.w, .5215, (150, 154, 158)); p.rect(x - .095, .5215, x + .095, .64, (78, 84, 90))
        for y, t in ((.065, "12"), (.150, "11"), (.205, "10"), (.250, "9"), (.290, "8"), (.505, "G"), (.60, "B")): p.text(x, y, t, .0135, (235, 232, 220), "b", "mm")
    sc.print_(.20, .66, tower, T(-.44, 1.345, z + .0004), "print", 2600)
    for i, (id, n) in enumerate(DOORS):
        y = 1.655 - i * .096; b.lamp("door_%s" % id, "led", (-.315, y, z), "", {"size": .011}, 'doors.door_lamp("%s")' % id, tell='doors.door_words("%s")' % id, size=(.026, .026)); legend(sc, -.225, y, z, n, .0125, w=.13); b.ctl("lock_" + id, "button", (-.085, y, z), "", {"color": "white", "plate": False, "what": "%s" % n, "action": "shut and lock it"}, "", 'doors.lock("%s")' % id, lit='doors.open.has("%s")' % id)
    z = field(sc, .28, 1.38, d, .53, .80, "CAMERAS")
    for i, (id, n) in enumerate((("gates", "Gates"), ("terminal", "Terminal"), ("runway_n", "North runway"), ("runway_s", "South runway"), ("west_end", "West end"), ("east_end", "East end"), ("roof", "Tower roof"))):
        y = 1.655 - i * .096; b.lamp("cam_%s" % id, "led", (.075, y, z), "", {"size": .011}, 'doors.cam_lamp("%s")' % id, tell='doors.cam_words("%s")' % id, size=(.026, .026)); legend(sc, .215, y, z, n, .0135, w=.17); b.ctl("wash_" + id, "button", (.445, y, z), "", {"color": "blue", "plate": False, "what": "Camera %s" % n.lower(), "action": "wash its window and start it again"}, "", 'doors.wash("%s")' % id, lit='doors.camera("%s") != "ok"' % id)
    for x in (-.4, -.32, .32, .4): sc.gland(T(x, .90 + h, .08) @ RX(-90), .013); sc.tube([(x, .92 + h, .08), (x, 2.6, .08)], .011, "cable_grey", seg=8, wear=0, tess=.4)

ENDS = ("27R", "09L", "27L", "09R")
def weather_cab(sc, b):
    w, h, d = .98, 1.02, .16; b.solid(-w / 2, .90, 0, w / 2, .90 + h, d); sc.boxa((-w / 2, .90, 0), (w / 2, .90 + h, d - .014), GEAR, .006); skin(sc, -w / 2, .90, w / 2, .90 + h, d, GEAR, "r", 2); heading(sc, T(0, .90 + h - .045, d), "WEATHER SENSORS")
    z = field(sc, 0, 1.565, d, .90, .43, "WIND MASTS")
    for i, e in enumerate(ENDS):
        x = -.33 + i * .22; sc.plate(e, T(x, 1.700, z), .0200, "white", screws=False); b.lamp("mast_" + e, "pilot", (x - .042, 1.605, z), "Mast", {"color": "green"}, 'masts.mast_lamp("%s")' % e, tell='masts.mast_words("%s")' % e); b.ctl("free_" + e, "button", (x + .042, 1.600, z), "Free it", {"color": "blue", "what": "Mast %s" % e, "hold": 1.0, "hold_action": "heat it and shake it free"}, "", "false", hold='masts.free_mast("%s")' % e, lit='masts.stuck("%s")' % e)
    note(sc, 0, 1.430, z, .74, .085, ("Wind does not change any more? Ice or a bird sits on the mast. Hold its button.", "Until it turns again: \"Wind from\" on the station console, take another mast."), None)
    z = field(sc, 0, 1.125, d, .90, .39, "CLOUD METER"); b.lamp("cloud_lamp", "pilot", (-.33, 1.160, z), "Window", {"color": "green"}, "masts.cloud_lamp()", tell="masts.cloud_words()"); b.ctl("cloud_wash", "button", (-.20, 1.155, z), "Wash", {"color": "blue", "what": "Wash", "action": "wash the window of the cloud meter"}, "", "masts.wash()", lit="masts.dirty > 0.5")
    b.lamp("cloud_dirt", "gauge", (-.03, 1.130, z), "Dirt", {"min": 0, "max": 100, "unit": "%", "marks": 5, "zones": [[50, 100, "red"]], "size": .130}, "masts.dirty * 100.0", tell="masts.cloud_words()"); b.ctl("cloud_by_eye", "toggle", (.16, 1.150, z), "I look", {"positions": ["Meter", "By eye"], "what": "Height of the clouds"}, "masts.estimate", "masts.set_estimate(v)"); note(sc, .325, 1.140, z, .17, .13, ("No meter, no ATIS.", "Switch to By eye", "and look up."), None)
    for x in (-.3, -.1, .1, .3): sc.gland(T(x, .90 + h, .08) @ RX(-90), .013); sc.tube([(x, .92 + h, .08), (x, 2.6, .08)], .011, "cable_grey", seg=8, wear=0, tess=.4)

def tele_shelf(sc, b):
    ys = shelf(sc, b, 1.50, 1.96, .46, 4)
    for i, (x, c) in enumerate(((-.48, "cable_yellow"), (-.14, "cable_orange"), (.20, "cable_blue"))): drum(sc, T(x, ys[0] + .165, .23), .165, .22, "oak", c)
    carton(sc, .54, ys[0], .24, .30, .26, .34, "PLUGS"); carton(sc, -.46, ys[1], .23, .42, .24, .34, "LIGHT CABLE"); carton(sc, -.02, ys[1], .22, .32, .18, .30, "TOOLS", 6); carton(sc, .40, ys[2], .23, .40, .22, .34, "SPARE FANS", -4); carton(sc, .02, ys[3], .23, .46, .20, .34, "OLD RADIOS")
    with sc.at(T(.42, ys[1], .24)):                      # an old measuring set
        sc.boxa((-.18, .012, -.16), (.18, .25, .14), "paint_blue", .008); sc.rbox((.15, .12, .006), .012, "plastic_black", T(-.085, .155, .143), .002, **K0); sc.rbox((.13, .10, .002), .010, "lcd", T(-.085, .155, .147), .0006, **K0); [sc.cyl(.012, .016, "plastic_black", T(.03 + (i % 3) * .045, .19 - (i // 3) * .05, .148) @ RX(90), 18, .003, **K0) for i in range(6)]; sc.print_(.24, .020, lambda p: (p.fill((40, 60, 78)), p.text(.004, p.h / 2, "OSCILLOSCOPE", .012, (226, 226, 216), "b", "lm")), T(-.03, .052, .1408), "print", 2600)
    for i in range(3): bottle(sc, T(-.52 + i * .17, ys[2], .22), .060, .26, ["cable_grey", "yellow", "cable_grey"][i], cap=False)
    with sc.at(T(-.02, ys[2], .22) @ RY(20)): gear.coil(sc, T(0, .04, 0))


# ================================================================== level 10: battery room
def strings(sc, b):
    """Four strings of open cells on wooden racks behind a low rail, with a switch box over each."""
    W, D = 3.12, .62; b.solid(-W / 2, 0, 0, W / 2, 1.02, D); b.solid(-W / 2, 1.02, 0, W / 2, 2.0, .20); sc.boxa((-W / 2, 0, .02), (W / 2, .022, D), "plastic_grey", .004); sc.boxa((-W / 2, .022, D - .02), (W / 2, .05, D), "plastic_grey", .004, **K0)
    for i in range(5): x = -W / 2 + .03 + i * (W - .06) / 4; [sc.boxa((x - .028, .02, z - .028), (x + .028, .66 + (.30 if z < .3 else 0), z + .028), "oak", .004) for z in (.09, D - .08)]; sc.boxa((x - .024, .20, .10), (x + .024, .25, D - .09), "oak", .003, **K0); sc.boxa((x - .024, .60, .10), (x + .024, .65, D - .09), "oak", .003, **K0)
    for y in (.25, .65): sc.boxa((-W / 2 + .01, y, .07), (W / 2 - .01, y + .030, D - .06), "oak", .004, tess=.14)
    for s in range(4):
        cx = -W / 2 + .39 + s * .78; keep = sc.group
        for row, y in enumerate((.28, .68)):
            for c in range(6):
                x = cx - .300 + c * .120; first = row == 1 and c == 0; g = "strings-cells%d" % s; sc.group = g; b.frames[g] = b.frames[b.id]
                with sc.at(T(x, y, .33)):
                    sc.rbox((.106, .22, .25), .006, "cable_white", T(0, .11, 0), .004, wear=0, **K0); sc.boxa((-.0535, .012, -.120), (.0535, .148, .1262), "cable_grey", .002, wear=0, **K0); sc.rbox((.108, .024, .252), .006, "plastic_grey", T(0, .232, 0), .003, **K0)
                    for sz, col in ((-1, "red"), (1, "marker_blue")): sc.cyl(.0135, .022, "metal_light", T(0, .254, sz * .075), 16, .002, **K0); sc.cyl(.020, .007, col, T(0, .247, sz * .075), 18, .002, **K0)
                    sc.cyl(.012, .02, "yellow", T(.026, .250, 0), 14, .003, **K0)
                if c < 5: sz = 1 if c % 2 else -1; sc.boxa((x - .014, y + .262, .33 + sz * .075 - .011), (x + .134, y + .268, .33 + sz * .075 + .011), "copper", .001, **K0)
        sc.group = keep
        sc.tube(smooth([(cx - .30, .54, .405), (cx - .36, .60, .42), (cx - .36, .82, .42), (cx - .31, .945, .405)], 5), .011, "cable_red", seg=8, wear=0, **K0); [sc.tube(smooth([(cx + sx * .30, .95 if sx > 0 else .56, .255), (cx + sx * .33, 1.06, .20), (cx + sx * .12, 1.16, .12), (cx + sx * .06, 1.26, .12)], 6), .012, "cable_red" if sx > 0 else "cable_black", seg=8, wear=0, **K0) for sx in (-1, 1)]
        y0, y1 = 1.26, 1.96; sc.boxa((cx - .33, y0, 0), (cx + .33, y1, .16), GEAR, .006); skin(sc, cx - .33, y0, cx + .33, y1, .175, GEAR, "l", 2); heading(sc, T(cx, y1 - .044, .175), "STRING %d" % (s + 1), None, .26); z = field(sc, cx, 1.545, .175, .58, .50)
        b.lamp("string_v%d" % s, "gauge", (cx - .165, 1.665, z), "Volts", {"min": 0, "max": 16, "unit": "V", "marks": 5, "zones": [[11.4, 14, "green"], [0, 10, "red"]], "size": .150}, "power.string_volts(%d)" % s, tell="power.string_words(%d)" % s); b.lamp("string_l%d" % s, "pilot", (cx + .015, 1.690, z), "State", {"color": "green"}, "power.string_word(%d)" % s, tell="power.string_words(%d)" % s); b.ctl("string_t%d" % s, "button", (cx + .165, 1.685, z), "Test", {"color": "white", "what": "Test string %d" % (s + 1), "action": "load it for a few seconds"}, "", "power.test_string(%d)" % s)
        b.ctl("string_s%d" % s, "toggle_guard", (cx - .165, 1.435, z), "String %d" % (s + 1), {"color": "red", "positions": ["Off", "On"], "what": "Switch of string %d" % (s + 1)}, "power.strings[%d].on" % s, "power.set_string(%d, v)" % s); note(sc, cx + .095, 1.425, z, .30, .145, ("Weak? Switch it off,", "take a new one from the shelf,", "press on the old cells,", "switch it on."), "CHANGE IT", (34, 74, 122), .0128)
        b.thing("cells_%d" % s, "cells", (cx, .60, .60), (.72, .76, .16), "String %d" % (s + 1), key=str(s))
    for sx in (-1, 1): pipe(sc, (sx * (W / 2 - .02), .0, D + .02), (sx * (W / 2 - .02), .92, D + .02), .018, "yellow", 14)
    pipe(sc, (-W / 2 + .02, .92, D + .02), (W / 2 - .02, .92, D + .02), .018, "yellow", 14); sc.rbox((.62, .10, .004), .006, "yellow", T(0, .86, D + .040), .001, **K0); sc.print_(.60, .085, lambda p: (p.fill((236, 190, 32)), p.text(p.w / 2, p.h / 2, "ACID   no flames   wear glasses", .028, (24, 24, 26), "b", "mm")), T(0, .86, D + .0428), "print", 2200)
    sc.boxa((-W / 2 + .1, 2.30, .02), (W / 2 - .1, 2.36, .14), "zinc", .004); [sc.tube([(-W / 2 + .39 + s * .78, 1.96, .08), (-W / 2 + .39 + s * .78, 2.31, .08)], .022, "zinc", seg=12, **K0) for s in range(4)]

def battery_shelf(sc, b):
    ys = shelf(sc, b, 1.10, 1.30, .46, 3)
    for i, x in enumerate((-.34, 0, .34)):
        g = "battery_shelf-new%d" % i; keep = sc.group; sc.group = g; m = T(x, ys[1], .24); b.frames[g] = sc.M() @ m; b.part("new_battery%d" % i, m, "spare_battery", {"n": i})
        with sc.at(m): battery_box(sc)
        sc.group = keep
    b.thing("spare_battery", "take", (0, ys[1] + .15, .30), (1.02, .34, .36), "New batteries", key="battery"); sc.plate("NEW BATTERIES", T(0, ys[1] - .014, .462), .020, "white", screws=False, h=.026)
    carton(sc, -.30, ys[0], .23, .36, .22, .32, "CAPS"); [bottle(sc, T(.06 + i * .13, ys[0], .22), .052, .27, "plastic_white", "cable_blue", False) for i in range(3)]; sc.rbox((.20, .10, .18), .02, "yellow", T(.42, ys[0] + .05, .22), .008, **K0); carton(sc, .30, ys[2], .23, .32, .16, .30, "GLOVES", 5)
    with sc.at(T(-.26, ys[2], .24)): [sc.tube(smooth([(sx * .010, .03, .06), (sx * .04, .045, .07), (sx * .075, .035, .05), (sx * .06, .012, .06), (sx * .02, .012, .07)], 4, True), .0035, "plastic_black", seg=8, closed=True, **K0) for sx in (-1, 1)]

def battery_box(sc):
    """Two new cells with a carrying strap: also what the player holds."""
    sc.rbox((.25, .22, .25), .010, "plastic_black", T(0, .11, 0), .006, wear=0, **K0); sc.rbox((.255, .024, .255), .010, "cable_grey", T(0, .232, 0), .004, wear=0, **K0)
    for sx, c in ((-1, "red"), (1, "marker_blue")): sc.cyl(.0145, .024, "metal_light", T(sx * .075, .255, .06), 16, .002, **K0); sc.cyl(.024, .012, c, T(sx * .075, .249, .06), 18, .003, **K0)
    sc.tube(smooth([(-.10, .24, -.03), (-.09, .33, -.03), (0, .355, -.03), (.09, .33, -.03), (.10, .24, -.03)], 6), .010, "rubber", seg=8, wear=0, **K0); sc.print_(.18, .09, lambda p: (p.fill((222, 188, 40)), p.text(p.w / 2, .030, "HALDEN CELL", .020, (24, 24, 26), "b", "mm"), p.text(p.w / 2, .062, "12 V   200 Ah", .017, (24, 24, 26), "r", "mm")), T(0, .115, .1258), "print", 3000)

def held_card(sc, b):
    """What the player carries: a spare card in its frame. Origin in its middle."""
    sc.rbox((.138, .30, .008), .002, "metal_light", None, .0014, **K0); sc.boxa((-.063, -.14, -.20), (-.060, .14, -.004), "paint_green", 0, **K0); [sc.box((.010, .034, .030), "slot", T(-.055, -.10 + (j % 5) * .05, -.05 - (j // 5) * .06), .002, **K0) for j in range(10)]
    for s in (-1, 1): sc.rbox((.086, .020, .014), .004, "marker_blue", T(0, s * .132, .010), .003, **K0)
    sc.box((.10, .10, .0016), "perf_dark", T(0, -.05, .0044), 0, uv="box", **K0); sc.print_(.11, .030, lambda p: (p.fill((236, 234, 224)), p.text(p.w / 2, p.h / 2, "SPARE", .0165, INK, "b", "mm")), T(0, .072, .0046), "print", 4200)

def held_battery(sc, b): battery_box(sc)

def eyewash(sc, b):
    sc.rbox((.30, .30, .004), .02, "green", T(0, 1.72, .004), .001, **K0); sc.print_(.27, .27, lambda p: (p.fill((28, 110, 70)), p.dot(.092, .110, .034, (240, 244, 238)), p.dot(.178, .110, .034, (240, 244, 238)), p.dot(.092, .110, .014, (28, 110, 70)), p.dot(.178, .110, .014, (28, 110, 70)), [p.line([(x, .235), (x, .175)], (240, 244, 238), .008) for x in (.092, .178)]), T(0, 1.72, .0064), "print", 1800)
    sc.boxa((-.06, .86, 0), (.06, 1.10, .012), "metal_light", .004, **K0); sc.lathe([(0, 0), (.05, .005), (.13, .06), (.15, .10), (.145, .10), (.12, .065), (.045, .015), (0, .012)], "green", T(0, .93, .19), 32, **K0); sc.boxa((-.02, .94, 0), (.02, .97, .10), "metal_dark", .004, **K0)
    for sx in (-1, 1): sc.tube(smooth([(sx * .05, .98, .19), (sx * .05, 1.05, .19), (sx * .025, 1.075, .19)], 4), .010, "chrome", seg=10, **K0); sc.cyl(.018, .012, "yellow", T(sx * .022, 1.085, .19), 16, .003, **K0)
    pipe(sc, (0, 0, .05), (0, .92, .05), .018, "chrome", 14); sc.boxa((-.09, .985, .30), (.09, .992, .36), "metal_light", .002, **K0)


# ================================================================== basement: electricity
def transformer(sc, b):
    """The transformer behind its fence and the cabinet with the two lines from the town."""
    # cabinet on the right: lines
    b.solid(-1.25, 0, 0, .52, 2.0, 1.75); b.solid(.55, 0, .0, 1.25, 2.02, .60)
    with sc.at(T(.90, 0, 0)):
        W, H, D = .70, 2.02, .60; plinth(sc, W, D); sc.boxa((-W / 2, .10, 0), (W / 2, H, D - .016), GEAR, .008); skin(sc, -W / 2, .10, W / 2, H - .004, D, GEAR, "r", 2); heading(sc, T(0, H - .048, D), "TOWN LINES", None, .30); z = field(sc, 0, 1.51, D, .64, .82)
        for l, x in (("A", -.165), ("B", .165)):
            b.lamp("line_v" + l, "gauge", (x, 1.775, z), "Line " + l, {"min": 0, "max": 15, "unit": "kV", "marks": 4, "zones": [[9.5, 11.5, "green"]], "size": .145}, 'power.volts("%s")' % l, tell='"Line %s: %%.1f thousand volts" %% power.volts("%s")' % (l, l)); b.lamp("line_on" + l, "pilot", (x, 1.640, z), "In use", {"color": "green"}, 'pick(power.now == "%s", pick(power.fed(), "green", "red blink"), "off")' % l, tell='pick(power.now == "%s", "The tower takes its electricity from this line", "This line waits")' % l)
        b.ctl("line_pick", "rotary", (-.165, 1.490, z), "Town line", {"positions": ["A", "Auto", "B"], "values": ["A", "AUTO", "B"], "what": "Town line"}, "power.pick", "power.set_pick(v)"); b.ctl("line_free", "button", (.165, 1.495, z), "Free the|change-over", {"color": "amber", "what": "Change-over between the lines", "hold": 1.2, "hold_action": "free it"}, "", "false", hold="power.reset_change()", lit="power.stuck")
        line(sc, -.28, .28, 1.405, z); b.lamp("oil", "gauge", (-.165, 1.275, z), "Oil", {"min": 20, "max": 120, "unit": "C", "marks": 6, "zones": [[40, 80, "green"], [105, 120, "red"]], "size": .145}, "power.oil", tell='"The oil has %d degrees, it switches off at 105" % roundi(power.oil)'); b.lamp("fan_lamp", "pilot", (.055, 1.290, z), "Fan", {"color": "green"}, 'pick(not power.fed(), "off", pick(power.fan, "green", "red blink"))'); b.ctl("fan_reset", "button", (.165, 1.285, z), "Reset", {"color": "amber", "what": "Fan reset", "action": "start the fan again"}, "", "power.reset_fan()", lit="not power.fan or power.tripped")
        note(sc, 0, .92, D, .50, .13, ("One line is dead? Turn to the other one.", "Nothing changes? Hold the amber button.", "Oil hot: Reset, or let the generator work."), "WHAT TO DO", (34, 74, 122), .0145); louvre(sc, T(0, .46, D), .50, .46, 15)
    # transformer
    with sc.at(T(-.42, 0, .90)):
        for x in (-.42, .42): sc.boxa((x - .05, 0, -.42), (x + .05, .10, .42), "metal_dark", .006)
        sc.boxa((-.52, .10, -.34), (.52, 1.18, .34), "paint_green", .016); sc.boxa((-.57, 1.18, -.39), (.57, 1.215, .39), "paint_green", .006); [sc.hexbolt(T(-.53 + i * .132, 1.215, sz * .365) @ RX(-90), .010) for i in range(9) for sz in (-1, 1)]
        for sz in (-1, 1):                               # cooling fins
            for i in range(17): x = -.46 + i * .0575; sc.boxa((x - .006, .20, sz * .34 if sz > 0 else -.52), (x + .006, 1.10, .52 if sz > 0 else -.34), "paint_green", .003, tess=.2)
            for y in (.22, 1.08): sc.cyl(.030, .98, "paint_green", T(0, y, sz * .43) @ RZ(90), 18, .006, **K0)
        for i, x in enumerate((-.30, 0, .30)):           # porcelain
            sc.lathe([(.040, 0), (.060, .01), (.034, .03)] + [q for j in range(5) for q in ((.034, .04 + j * .045), (.062, .050 + j * .045), (.036, .062 + j * .045))] + [(.020, .28), (0, .28)], "book_red", T(x, 1.215, -.12), 26, **K0); sc.cyl(.012, .06, "copper", T(x, 1.52, -.12), 14, .002, **K0); sc.tube(smooth([(x, 1.54, -.12), (x, 1.80, -.16), (x, 2.4, -.40), (x, 2.9, -.62), (x, 3.38, -.68)], 6), .020, ["red", "yellow", "marker_blue"][i], seg=12, wear=0, tess=.3); sc.cyl(.026, .06, "rubber", T(x, 1.245, .17), 16, .004, **K0); sc.tube(smooth([(x, 1.27, .17), (x, 1.42, .17), (x * .4 + .30, 1.55, .20), (.74 + i * .05, 1.50, .02), (.86 + i * .04, 1.45, -.30)], 6), .024, "cable_black", seg=10, wear=0, tess=.3)
        sc.cyl(.13, .74, "paint_green", T(0, 1.63, -.36) @ RZ(90), 32, .02); [sc.boxa((x - .02, 1.21, -.40), (x + .02, 1.53, -.32), "paint_green", .003, **K0) for x in (-.28, .28)]; sc.cyl(.040, .012, "plastic_white", T(.377, 1.63, -.36) @ RZ(90), 24, .002, **K0)
        sc.print_(.26, .17, lambda p: (p.fill((198, 200, 200)), p.rect(.004, .004, p.w - .004, p.h - .004, None, (60, 62, 66), .0012), p.text(p.w / 2, .028, "TRANSFORMER T1", .020, INK, "b", "mm"), [p.text(.014, .058 + i * .024, a, .0150, INK, "r", "lm") for i, a in enumerate(("10 000 V  to  400 V", "250 kVA   50 Hz", "Oil 310 kg   built 1988", "Halden Electric"))]), T(-.02, .66, .5225), "print", 2400)
    sc.group = "transformer-fan"; mf = T(-.42, .60, 1.475); b.frames[sc.group] = sc.M() @ mf; b.part("t_fan", mf, "fan", {"axis": "z", "speed": 14.0, "on": "power.fan and power.fed()"})
    with sc.at(mf): sc.cyl(.035, .03, "metal_dark", RX(90), 20, .005, **K0); [sc.surf(lambda u, v, a=a: ((.03 + u * .13) * math.cos(a + (v - .5) * .7), (.03 + u * .13) * math.sin(a + (v - .5) * .7), (v - .5) * .035), 5, 4, "yellow", None, thick=.003, uv="box", tess=0, wear=0) for a in [i * 2 * math.pi / 5 for i in range(5)]]
    sc.group = "transformer"
    with sc.at(mf): sc.lathe([(.175, -.05), (.185, -.05), (.185, .05), (.175, .05)], "metal_dark", RX(90), 36, **K0); [sc.tube([(r * math.cos(a), r * math.sin(a), .045) for a in [2 * math.pi * j / 30 for j in range(30)]], .002, "steel", seg=5, closed=True, **K0) for r in (.05, .09, .13, .165)]; [sc.rod((.18 * math.cos(a), .18 * math.sin(a), .045), (-.18 * math.cos(a), -.18 * math.sin(a), .045), .0025, "steel", 6, **K0) for a in (.3, 1.35, 2.4)]
    # fence
    x0, x1, zf, hf = -1.24, .50, 1.72, 1.86; post = [(x0, zf), ((x0 + x1) / 2, zf), (x1, zf), (x0, .05), (x1, .65)]
    for x, z_ in post: sc.boxa((x - .02, 0, z_ - .02), (x + .02, hf, z_ + .02), "yellow", .004)
    def mesh(a, c):
        A, C = Vector(a), Vector(c); d = (C - A); n = int(d.length / .055)
        for y in (.06, hf - .02): sc.rod((A.x, y, A.z), (C.x, y, C.z), .013, "yellow", 8, **K0)
        for i in range(1, n): p = A + d * (i / n); sc.rod((p.x, .06, p.z), (p.x, hf - .02, p.z), .0022, "zinc", 4, wear=0, **K0)
        for j in range(1, int(hf / .11)): sc.rod((A.x, .06 + j * .11, A.z), (C.x, .06 + j * .11, C.z), .0022, "zinc", 4, wear=0, **K0)
    mesh((x0, 0, zf), ((x0 + x1) / 2, 0, zf)); mesh(((x0 + x1) / 2, 0, zf), (x1, 0, zf)); mesh((x0, 0, .05), (x0, 0, zf)); mesh((x1, 0, .65), (x1, 0, zf))
    sc.rbox((.34, .34, .006), .01, "yellow", T(-.81, 1.30, zf + .026), .001, **K0); sc.warning(T(-.81, 1.30, zf + .0298), .30, None); sc.plate("DANGER  10 000 VOLTS|do not climb over", T(.06, 1.36, zf + .024), .030, "red", screws=False)

GS = 1.40
def generator2(sc, b):
    """Generator 2: the same maker's bigger set. The drawing of the small one, 1.4 times as large."""
    m0 = b.frames["generator"].copy(); sc.push(S(GS)); proom.generator(sc, b); sc.pop()
    for g in ("generator", "generator-engine", "generator-fan"):
        if g in b.frames: l, q, _ = b.frames[g].decompose(); b.frames[g] = Matrix.Translation(l) @ q.to_matrix().to_4x4()
        else: b.frames[g] = m0.copy()
    b.frames["generator"] = m0; b.frames["generator-engine"] = m0; b.solid(-1.36, 0, -.62, 1.40, 1.85, .62)
    for x in (-1.0, 1.0): sc.boxa((x - .12, 0, -.66), (x + .12, .02, .66), "metal_dark", .003, **K0)

def gen2_panel(sc, b):
    W, H, D = .62, 1.72, .30; cabinet(sc, b, W, H, D, "GENERATOR 2", None); z = field(sc, 0, 1.36, D, .56, .52)
    b.lamp("g2_volts", "gauge", (-.140, 1.500, z), "Volts", {"min": 0, "max": 500, "unit": "V", "marks": 6, "zones": [[380, 420, "green"]], "size": .140}, "b.gen2_volts"); b.lamp("g2_temp", "gauge", (.140, 1.500, z), "Water", {"min": 0, "max": 120, "unit": "C", "marks": 5, "zones": [[70, 95, "green"], [105, 120, "red"]], "size": .140}, "b.gen2_temp")
    b.ctl("g2_mode", "rotary", (-.170, 1.295, z), "Generator 2", {"positions": ["Off", "Auto", "Run"], "values": ["OFF", "AUTO", "RUN"], "what": "The switch of generator 2"}, "b.gen2_mode", "b.set_gen2_mode(v)"); b.lamp("g2_run", "pilot", (-.010, 1.310, z), "Running", {"color": "green"}, 'house.gen2_word()', tell='pick(b.gen2 == 5, "It did not start. Press Reset, then Run", "Generator 2")'); b.ctl("g2_reset", "button", (.165, 1.300, z), "Reset", {"color": "amber", "what": "Generator 2 reset", "action": "clear a failed start"}, "", "b.reset_gen2()", lit="b.gen2 == 5")
    b.lamp("g2_fuel", "bar", (0, 1.170, z), "Fuel", {"segments": 14, "low": .25, "w": .34, "h": .024, "color": "green"}, "b.fuel2 / %s" % tank2(), tell='"%d litres in the tank under it" % roundi(b.fuel2)', size=(.38, .04)); note(sc, 0, .93, D, .46, .15, ("Auto: it waits until number 1 fails.", "It carries only half the tower:", "lights and window heating are dropped."), "THE SMALL HELPER", (34, 74, 122), .0148); louvre(sc, T(0, .46, D), .42, .46, 15)

def tank2():
    import re
    return re.search(r"const TANK2_L := ([\d.]+)", open(f"{ROOT}/systems/building.gd").read())[1]

def fuel(sc, b):
    """The big tank, two pumps and a valve towards each generator."""
    b.solid(-1.32, 0, .12, 1.32, 1.62, 1.38); b.solid(-1.45, 0, 1.38, 1.45, .16, 2.38); r = .60; cy, cz = .92, .75
    sc.boxa((-1.50, 0, .02), (1.50, .035, 2.42), "metal_dark", .004); [sc.boxa(a, c, "yellow", .004) for a, c in (((-1.50, .035, 2.39), (1.50, .15, 2.42)), ((-1.50, .035, .02), (-1.47, .15, 2.39)), ((1.47, .035, .02), (1.50, .15, 2.39)), ((-1.50, .035, .02), (1.50, .15, .05)))]
    sc.lathe([(0, -1.26), (r * .55, -1.235), (r * .88, -1.17), (r, -1.08), (r, 1.08), (r * .88, 1.17), (r * .55, 1.235), (0, 1.26)], "paint_white", T(0, cy, cz) @ RZ(90), 52, tess=.12); [sc.cyl(r + .006, .05, "metal_light", T(x, cy, cz) @ RZ(90), 52, .002, caps=False, tess=0) for x in (-.72, .72)]
    for x in (-.72, .72): sc.prism([(-.52, 0), (.52, 0), (.52, .10), (.36, .50), (-.36, .50), (-.52, .10)], .10, "metal_dark", T(x, .035, cz) @ RY(90), .006, **K0)
    sc.cyl(.17, .05, "paint_white", T(.30, cy + r + .015, cz), 32, .006, **K0); sc.cyl(.20, .02, "metal_light", T(.30, cy + r + .05, cz), 32, .003, **K0); [sc.hexbolt(T(.30 + .175 * math.cos(q), cy + r + .06, cz + .175 * math.sin(q)) @ RX(-90), .010) for q in [i * math.pi / 5 for i in range(10)]]; hand_pipe(sc, [(-.55, cy + r - .02, cz), (-.55, 2.2, cz), (-.55, 2.9, cz - .2), (-.55, 3.2, .10)], .035, "zinc")
    sc.print_(.72, .20, lambda p: (p.fill((220, 220, 212)), p.text(p.w / 2, .072, "DIESEL", .110, (150, 26, 22), "b", "mm"), p.text(p.w / 2, .160, "2000 litres for both generators", .034, INK, "r", "mm")), T(-.42, cy + .07, cz + r + .0015), "print", 1500)
    sc.boxa((1.02, .52, cz + .52), (1.10, 1.46, cz + .545), "metal_light", .003, **K0); sc.cyl(.013, .86, "glass", T(1.06, .99, cz + .565), 16, 0, caps=False, tess=0); b.spot("sight_glass", T(1.06, .56, cz + .565))      # sight glass, filled by the game
    pz = 1.72
    for n, x in ((1, -.98), (2, -.18)):
        with sc.at(T(x, .035, pz)): pump(sc, T(), "PUMP %d" % n, "paint_green")
        sc.tube(smooth([(x + .235, .62, pz - .03), (x + .235, .74, pz - .03), (x + .235, .80, pz + .02), (x + .235, .86, pz + .14), (x + .235, 1.30, pz + .20)], 5), .026, "copper", seg=14, tess=.2); sc.tube(smooth([(x + .32, .35, pz), (x + .42, .35, pz), (x + .44, .35, pz - .20), (x + .44, .42, cz + .45)], 5), .026, "copper", seg=14, tess=.2)
        valve_body(sc, T(x + .235, 1.02, pz + .20), .026, "brass"); b.ctl("fuel_valve%d" % n, "lever", (x + .235, 1.02, pz + .275), "Valve %d" % n, {"positions": ["Shut", "Open"], "what": "Valve to generator %d" % n, "color": "red"}, "power.valve[%d]" % n, "power.set_valve(%d, v)" % n)
        hand_pipe(sc, [(x + .235, 1.28, pz + .20), (x + .235, 1.9, pz + .20), (x + .235, 2.7, pz + .16), (x + .235, 3.0, pz - .1), (x + .10, 3.36, .9)], .026, "copper", 14); sc.plate("TO GENERATOR %d" % n, T(x + .235, 1.42, pz + .230), .018, "white", screws=False)
    with sc.at(T(.90, 0, 1.92)):                         # board on two posts
        for sx in (-1, 1): sc.boxa((sx * .30 - .02, .035, -.02), (sx * .30 + .02, 1.80, .02), "zinc", .003)
        b.solid(-.38, .95, -.02, .38, 1.80, .16); sc.boxa((-.38, .95, .02), (.38, 1.80, .145), GEAR, .006); d = .16; skin(sc, -.38, .95, .38, 1.80, d, GEAR, "r", 2); heading(sc, T(0, 1.755, d), "FUEL", None, .26); z = field(sc, 0, 1.44, d, .70, .50)
        b.lamp("store", "gauge", (-.215, 1.580, z), "Big tank", {"min": 0, "max": 2000, "unit": "L", "marks": 5, "zones": [[0, 400, "red"]], "size": .150}, "power.store", tell='"%d litres in the big tank" % roundi(power.store)'); b.lamp("day1", "gauge", (0, 1.580, z), "Generator 1", {"min": 0, "max": 180, "unit": "L", "marks": 4, "zones": [[0, 60, "red"], [120, 180, "green"]], "size": .150}, "b.fuel", tell='"%d litres at generator 1" % roundi(b.fuel)'); b.lamp("day2", "gauge", (.215, 1.580, z), "Generator 2", {"min": 0, "max": float(tank2()), "unit": "L", "marks": 4, "size": .150}, "b.fuel2", tell='"%d litres at generator 2" % roundi(b.fuel2)')
        b.ctl("fuel_pick", "rotary", (0, 1.330, z), "Fuel pump", {"positions": ["1", "Auto", "2"], "values": ["1", "AUTO", "2"], "what": "Fuel pump"}, "power.pumps.pick", 'power.set_pump(v)')
        for n, sx in ((1, -1), (2, 1)): b.lamp("fpump_lamp%d" % n, "pilot", (sx * .265, 1.335, z), "Pump %d" % n, {"color": "green"}, 'pick(not power.pumps.well[%d], "red blink", pick(power.pumps.now == %d, "green", "white"))' % (n, n), tell="power.pump_words()"); b.ctl("fpump_reset%d" % n, "button", (sx * .150, 1.330, z), "Reset", {"color": "amber", "what": "Fuel pump %d reset" % n, "action": "start it again"}, "", "power.reset_pump(%d)" % n, lit="not power.pumps.well[%d]" % n)
        note(sc, 0, 1.070, d, .62, .120, ("Tank of generator 1 falls while it stands still?", "Shut valve 1 and open it again, then Reset the pump."), "LEVEL FALLS", (34, 74, 122), .0145)


# ================================================================== basement: water
def chillers(sc, b):
    for n, x in ((1, -.73), (2, .73)):
        with sc.at(T(x, 0, 0)):
            W, H, D = 1.36, 1.92, 1.02; b.solid(x - W / 2, 0, 0, x + W / 2, H, D)
            plinth(sc, W, D); sc.boxa((-W / 2, .10, 0), (W / 2, H, D - .016), "paint_white", .010); skin(sc, -W / 2, .10, 0, 1.18, D, "paint_white", "l", 2); skin(sc, 0, .10, W / 2, 1.18, D, "paint_white", "r", 2); skin(sc, -W / 2, 1.18, W / 2, H - .004, D, "paint_white", None, 0); louvre(sc, T(-W / 4, .66, D), .46, .74, 24, "paint_white"); louvre(sc, T(W / 4, .66, D), .46, .74, 24, "paint_white")
            heading(sc, T(-.32, H - .070, D), "CHILLER %d" % n, None, .30); z = field(sc, .30, 1.545, D, .62, .60)
            b.lamp("chiller_run%d" % n, "pilot", (.100, 1.735, z), "Works", {"color": "green"}, 'water.unit_lamp("chiller", %d)' % n, tell='water.unit_words("chiller", %d)' % n); b.ctl("chiller_reset%d" % n, "button", (.215, 1.730, z), "Reset", {"color": "amber", "what": "Chiller %d reset" % n, "action": "start it again"}, "", 'water.reset("chiller", %d)' % n, lit="not water.chillers.well[%d]" % n)
            b.lamp("chiller_deg%d" % n, "gauge", (.445, 1.700, z), "Water out", {"min": 0, "max": 30, "unit": "C", "marks": 4, "zones": [[4, 10, "green"], [18, 30, "red"]], "size": .160}, "water.supply", tell="water.supply_words()")
            for i, (t, e) in enumerate((("Gas, low", "2.6"), ("Gas, high", "11.5"))): b.lamp("chiller_gas%d%d" % (n, i), "gauge", (.155 + i * .29, 1.430, z), t, {"min": 0, "max": (6, 20)[i], "unit": "bar", "marks": 4, "zones": [((1.8, 3.6, "green"), (9, 14, "green"))[i]], "size": .160}, 'pick(water.chilling() and water.chillers.now == %d, %s, %s)' % (n, e, ("4.2", "6.0")[i]))
            note(sc, -.34, 1.50, D, .52, .24, ("It cools the water for all computers.", "Red lamp: press Reset. Meanwhile turn", "the dial \"Chiller\" to the other one.", "Both off? Outside air helps."), "CHILLER %d" % n, (34, 74, 122), .0155)
            for sx in (-1, 1):                           # two fans in the roof
                sc.lathe([(.235, 0), (.27, 0), (.27, .09), (.25, .10), (.235, .09)], "metal_dark", T(sx * .33, H, D / 2), 40, **K0); [sc.tube([(sx * .33 + r * math.cos(a), H + .092, D / 2 + r * math.sin(a)) for a in [2 * math.pi * j / 36 for j in range(36)]], .0022, "steel", seg=5, closed=True, **K0) for r in (.06, .12, .18, .235)]
                [sc.rod((sx * .33 + .25 * math.cos(a), H + .092, D / 2 + .25 * math.sin(a)), (sx * .33 - .25 * math.cos(a), H + .092, D / 2 - .25 * math.sin(a)), .003, "steel", 6, **K0) for a in (0, math.pi / 3, 2 * math.pi / 3)]
        keep = sc.group
        for j, sx in enumerate((-1, 1)):
            mf = T(x + sx * .33, 1.965, .51); g = "chillers-fan%d%d" % (n, j); sc.group = g; b.frames[g] = sc.M() @ mf; b.part("chiller_fan%d%d" % (n, j), mf, "fan", {"axis": "y", "speed": 11.0, "on": "water.chilling() and water.chillers.now == %d" % n})
            with sc.at(mf): sc.cyl(.05, .05, "metal_dark", None, 20, .006, **K0); [sc.surf(lambda u, v, a=a: ((.04 + u * .18) * math.cos(a + (v - .5) * .75), (v - .5) * -.05, (.04 + u * .18) * math.sin(a + (v - .5) * .75)), 5, 4, "plastic_grey", None, thick=.003, uv="box", tess=0, wear=0) for a in [i * 2 * math.pi / 5 for i in range(5)]]
        sc.group = keep
        for i, c in ((0, "marker_blue"), (1, "red")): hand_pipe(sc, [(x - .45 + i * .20, 1.92, .22), (x - .45 + i * .20, 2.5, .22), (x - .45 + i * .20, 3.0 + i * .02, .20), (x - .45 + i * .20, 3.38, .09 + i * .02)], .042, c, 18, [((x - .45 + i * .20, 2.02, .22), "y")])

def water(sc, b):
    """The pipe wall: two pumps, filter with a way round it, air valve, filling valve and the two pipes up the tower. x runs to the south."""
    ZP = .30; k = K0; b.solid(-2.30, 0, 0, -.62, .85, .66); b.solid(-.62, 0, 0, 2.30, .85, .40); b.solid(-.62, .85, 0, 2.30, 2.05, .05)
    for n, x in ((1, -1.90), (2, -1.10)):
        with sc.at(T(x, 0, .38)): pump(sc, T(), "PUMP %d" % n)
        hand_pipe(sc, [(x + .235, .59, .35), (x + .235, .95, .35), (x + .235, 1.10, ZP), (x + .235, 1.55, ZP)], .050, "marker_blue", 20, [((x + .235, 1.20, ZP), "y")]); valve_body(sc, T(x + .235, .90, .35), .040); wheel(sc, T(x + .235, .90, .445) @ RX(90), .062, "marker_blue")
        hand_pipe(sc, [(x + .33, .315, .38), (x + .42, .315, .38), (x + .46, .315, .30), (x + .46, .20, .20)], .046, "marker_blue", 18)
        b.lamp("wpump_lamp%d" % n, "pilot", (x - .20, 1.16, .072), "Runs", {"color": "green"}, 'water.unit_lamp("pump", %d)' % n, tell='water.unit_words("pump", %d)' % n); b.ctl("wpump_reset%d" % n, "button", (x - .09, 1.155, .072), "Reset", {"color": "amber", "what": "Water pump %d reset" % n, "action": "start it again"}, "", 'water.reset("pump", %d)' % n, lit="not water.pumps.well[%d]" % n)
        sc.boxa((x - .28, 1.07, 0), (x + .01, 1.25, .062), GEAR, .005, **k); field(sc, x - .135, 1.16, .062, .27, .16); sc.tube([(x - .20, 1.07, .03), (x - .20, .60, .03), (x - .16, .55, .20)], .011, "zinc", seg=8, **k)
    pipe(sc, (-2.05, .20, .20), (1.05, .20, .20), .050, "marker_blue"); pipe(sc, (-1.72, 1.55, ZP), (-.62, 1.55, ZP), .055, "marker_blue"); [clamp(sc, T(x, 1.55, ZP), .055) for x in (-1.4, -.72)]; arrow(sc, T(-1.27, 1.55, ZP + .0565), .30, "COLD WATER", (30, 74, 126))
    # filter: in the pipe between x -.62 and .10, the way round it above
    fx = -.27; pipe(sc, (-.62, 1.55, ZP), (-.42, 1.55, ZP), .055, "marker_blue"); sc.cyl(.10, .24, "metal_light", T(fx, 1.55, ZP) @ RZ(90), 34, .012); sc.cyl(.075, .30, "metal_light", T(fx, 1.40, ZP), 30, .010, **k); sc.cyl(.105, .03, "metal_dark", T(fx, 1.245, ZP), 30, .004, **k); [sc.hexbolt(T(fx + .088 * math.cos(q), 1.230, ZP + .088 * math.sin(q)) @ RX(90), .008) for q in [i * math.pi / 3 for i in range(6)]]; pipe(sc, (-.12, 1.55, ZP), (.66, 1.55, ZP), .055, "marker_blue")
    sc.plate("FILTER", T(fx, 1.55, ZP + .102), .022, "white", screws=False); hand_pipe(sc, [(-.56, 1.55, ZP), (-.56, 1.70, ZP), (-.52, 1.84, ZP), (-.38, 1.86, ZP), (fx, 1.86, ZP)], .040, "marker_blue", 18); hand_pipe(sc, [(fx, 1.86, ZP), (-.16, 1.86, ZP), (-.02, 1.84, ZP), (.02, 1.70, ZP), (.02, 1.55, ZP)], .040, "marker_blue", 18)
    with sc.at(T(fx, 1.86, ZP) @ RZ(90)): valve_body(sc, T(), .036)
    b.ctl("water_bypass", "lever", (fx, 1.86, ZP + .10), "Way round|the filter", {"positions": ["Shut", "Open"], "what": "Way round the filter", "color": "blue"}, "water.bypass", "water.set_bypass(v)"); b.ctl("filter_wash", "button", (-.50, 1.245, .072), "Wash", {"color": "blue", "what": "Wash", "action": "wash the filter"}, "", "water.clean_filter()", lit="water.clog > 0.4"); sc.boxa((-.57, 1.16, 0), (-.43, 1.33, .062), GEAR, .005, **k); field(sc, -.50, 1.245, .062, .13, .155)
    b.lamp("filter_flow", "gauge", (.165, 1.765, .115), "Flow", {"min": 0, "max": 120, "unit": "%", "marks": 5, "zones": [[80, 120, "green"], [0, 40, "red"]], "size": .150}, "water.flow * 100.0", tell="water.flow_words()"); gauge_stub(sc, .165, 1.765, 0, .115)
    # the two pipes up the tower
    pipe(sc, (.66, 1.55, ZP), (1.10, 1.55, ZP), .055, "marker_blue")
    for l, x in (("A", .60), ("B", 1.02)):
        hand_pipe(sc, [(x, 1.55, ZP), (x, 1.75, ZP), (x, 2.4, ZP), (x, 3.0, ZP - .04), (x, 3.38, .20)], .048, "marker_blue", 20, [((x, 2.35, ZP), "y")]); valve_body(sc, T(x, 1.97, ZP), .044); b.ctl("branch_" + l, "lever", (x, 1.97, ZP + .118), "Pipe " + l, {"positions": ["Shut", "Open"], "what": "Pipe %s up the tower" % l, "color": "red"}, 'water.branch["%s"]' % l, 'water.set_branch("%s", v)' % l); b.spot("drip_" + l, T(x, 1.72, ZP + .05)); arrow(sc, T(x, 2.62, ZP + .030) @ RZ(90), .22, "PIPE " + l, (30, 74, 126))
        pipe(sc, (x + .14, 3.38, .09), (x + .14, .20, .09), .040, "red"); pipe(sc, (x + .14, .20, .09), (x + .14, .20, .20), .040, "red")
    # air valve on the top of the pipe, filling valve at the wall
    sc.cyl(.045, .16, "brass", T(.36, 1.70, ZP), 22, .012, **k); sc.cyl(.020, .10, "brass", T(.36, 1.60, ZP), 14, 0, **k); b.ctl("air_valve", "toggle", (.36, 1.40, .072), "Air valve", {"positions": ["Shut", "Open"], "what": "Air valve"}, "water.bleeding", "water.set_bleeding(v)"); b.lamp("bubbles", "pilot", (.27, 1.41, .072), "Bubbles", {"color": "amber"}, 'pick(water.air > 0.05, "amber blink", "off")', tell='pick(water.air > 0.05, "Air in the pump. Open the air valve until this lamp is dark", "No air in the water")'); sc.boxa((.215, 1.32, 0), (.425, 1.50, .062), GEAR, .005, **k); field(sc, .32, 1.41, .062, .20, .165); sc.tube(smooth([(.36, 1.78, ZP), (.36, 1.86, ZP - .04), (.33, 1.80, .10), (.31, 1.5, .05)], 6), .008, "copper", seg=8, **k); b.spot("hiss", T(.36, 1.80, ZP))
    hand_pipe(sc, [(.82, .20, .20), (.82, .45, .20), (.82, .70, ZP - .05), (.82, .95, ZP), (.82, 1.12, ZP), (.82, 1.25, .16), (.82, 1.30, .02)], .026, "zinc", 14); valve_body(sc, T(.82, .98, ZP), .026, "brass"); b.ctl("fill_valve", "lever", (.82, .98, ZP + .075), "Fill", {"positions": ["Shut", "Open"], "what": "Filling valve", "color": "green"}, "water.filling", "water.set_filling(v)"); sc.plate("FROM THE TOWN", T(.82, 1.34, .012), .015, "green", screws=False)
    # the board
    with sc.at(T(1.72, 0, .0)):
        w = .92; d = .19; sc.boxa((-w / 2, .92, 0), (w / 2, 2.02, d - .014), GEAR, .006); skin(sc, -w / 2, .92, w / 2, 2.02, d, GEAR, "l", 2); heading(sc, T(0, 1.975, d), "COOLING WATER", None, .36); z = field(sc, 0, 1.60, d, .86, .64)
        b.lamp("bar", "gauge", (-.29, 1.775, z), "Pressure", {"min": 0, "max": 3, "unit": "bar", "marks": 4, "zones": [[1.6, 2.4, "green"], [0, .7, "red"]], "size": .170}, "water.bar", tell="water.bar_words()"); b.lamp("w_supply", "gauge", (0, 1.775, z), "Up", {"min": 0, "max": 30, "unit": "C", "marks": 4, "zones": [[4, 10, "green"], [18, 30, "red"]], "size": .170}, "water.supply", tell="water.supply_words()"); b.lamp("w_back", "gauge", (.29, 1.775, z), "Back", {"min": 0, "max": 30, "unit": "C", "marks": 4, "size": .170}, "water.back_c", tell='"Water back from the computers: %d degrees" % roundi(water.back_c)')
        b.ctl("wpump_pick", "rotary", (-.27, 1.455, z), "Water pump", {"positions": ["1", "Auto", "2"], "values": ["1", "AUTO", "2"], "what": "Water pump"}, "water.pumps.pick", 'water.set_pick("pump", v)'); b.ctl("chiller_pick", "rotary", (0, 1.455, z), "Chiller", {"positions": ["1", "Auto", "2"], "values": ["1", "AUTO", "2"], "what": "Chiller"}, "water.chillers.pick", 'water.set_pick("chiller", v)'); b.ctl("fresh_sw", "toggle", (.27, 1.460, z), "Outside air", {"positions": ["Shut", "Open"], "what": "Outside air"}, "water.fresh", "water.set_fresh(v)")
        note(sc, 0, 1.105, d, .80, .29, ("Pressure falls, a pipe drips:   shut that pipe (A or B), Fill until 2 bar.", "Bubbles:   open the air valve until the lamp is dark.", "Flow falls:   open the way round the filter, Wash, shut it.", "Outside air helps while you work."), "WHAT TO DO", (34, 74, 122), .0165)
    b.spot("puddle", T(.75, .004, .95))

def fire_pump(sc, b):
    b.solid(-1.0, 0, .10, 1.0, 1.1, 1.0); k = K0
    sc.boxa((-.98, 0, .22), (.62, .12, .86), "concrete", .012); sc.boxa((-.94, .12, .26), (.58, .15, .82), "metal_dark", .005, **k); motor(sc, T(-.50, .44, .54), .20, .52, "red"); sc.rbox((.16, .28, .28), .04, "yellow", T(-.04, .44, .54), .006, **k)
    sc.cyl(.24, .16, "red", T(.18, .44, .54) @ RZ(90), 44, .030); sc.cyl(.13, .10, "red", T(.30, .44, .54) @ RZ(90), 32, .010, **k); [sc.hexbolt(T(.263, .44 + .20 * math.cos(q), .54 + .20 * math.sin(q)) @ RY(90), .010) for q in [i * math.pi / 5 for i in range(10)]]
    hand_pipe(sc, [(.18, .66, .52), (.18, .95, .52), (.18, 1.20, .40), (.18, 1.45, .22), (.18, 1.9, .20), (.18, 2.98, .20)], .058, "red", 24, [((.18, .74, .52), "y"), ((.18, 2.0, .20), "y")]); hand_pipe(sc, [(.34, .44, .54), (.52, .44, .54), (.74, .44, .50), (.80, .30, .40), (.80, .02, .40)], .064, "red", 24, [((.44, .44, .54), "x")])
    # the small one that keeps the pressure
    sc.boxa((.66, 0, .56), (.98, .10, .88), "concrete", .010); sc.cyl(.085, .24, "red", T(.82, .24, .72), 30, .014); sc.cyl(.075, .20, "metal_dark", T(.82, .46, .72), 28, .012, **k); [sc.boxa((.82 - .001, .36, .72 + .07), (.82 + .001, .56, .72 + .085), "metal_dark", 0, **k)]; sc.tube(smooth([(.82, .20, .64), (.82, .20, .50), (.70, .40, .30), (.40, 1.0, .20), (.24, 1.30, .20)], 6), .016, "red", seg=10, tess=.3); sc.plate("SMALL PUMP", T(.82, .05, .8805), .020, "white", screws=False, h=.030); sc.plate("FIRE PUMP", T(-.18, .06, .8605), .034, "white", screws=False, h=.056)
    with sc.at(T(-.62, 0, 0)):
        w = .72; d = .17; b.solid(-.98, 1.10, 0, -.26, 1.98, d); sc.boxa((-w / 2, 1.10, 0), (w / 2, 1.98, d - .014), "red", .006); skin(sc, -w / 2, 1.10, w / 2, 1.98, d, "red", "l", 2); heading(sc, T(0, 1.935, d), "FIRE WATER", None, .30); z = field(sc, 0, 1.655, d, .66, .46)
        b.lamp("hose_bar", "gauge", (-.19, 1.755, z), "Pressure", {"min": 0, "max": 12, "unit": "bar", "marks": 5, "zones": [[6, 9, "green"], [0, 4, "red"]], "size": .180}, "fire.bar", tell='"%.1f bar in the hoses, it should be 7" % fire.bar'); b.lamp("fire_run", "pilot", (.02, 1.785, z), "Runs", {"color": "green"}, 'pick(fire.pump_run > 0.0, "green", "off")'); b.lamp("small_run", "pilot", (.02, 1.655, z), "Small one", {"color": "green"}, 'pick(fire.pump_ok, "green", "red blink")'); b.ctl("fire_run_btn", "button", (.19, 1.775, z), "Fire pump", {"color": "green", "what": "Fire pump", "action": "let it run for a moment"}, "", "fire.run_pump()"); b.ctl("small_reset", "button", (.19, 1.640, z), "Reset", {"color": "amber", "what": "Small pump reset", "action": "start it again"}, "", "fire.reset_pump()", lit="not fire.pump_ok")
        note(sc, -.10, 1.510, z, .40, .085, ("Window \"Fire\" without bells:", "the small pump stands. Reset."), None); note(sc, 0, 1.250, d, .58, .16, ("The small pump keeps 7 bar in the hoses.", "In a fire the big one starts by itself.", "Test it once a shift: press the green button."), "FIRE WATER", (150, 26, 22), .0150)


# ================================================================== basement: workshop
def work_bench(sc, b):
    W, D, H = 2.60, .72, .92; b.solid(-W / 2, 0, 0, W / 2, H, D); k = K0
    sc.boxa((-W / 2, H - .055, 0), (W / 2, H, D), "oak", .008, tess=.10); sc.boxa((-W / 2 + .03, H - .12, .03), (W / 2 - .03, H - .055, D - .04), "metal_dark", .003)
    for x in (-W / 2 + .06, 0, W / 2 - .06):
        for z in (.07, D - .07): sc.boxa((x - .03, 0, z - .03), (x + .03, H - .06, z + .03), "metal_dark", .003)
    sc.boxa((-W / 2 + .06, .20, .06), (W / 2 - .06, .23, D - .08), "oak", .004, tess=.14)
    for sx in (-1, 1):
        sc.boxa((sx * .92 - .26, .26, .06), (sx * .92 + .26, H - .125, D - .06), "paint_blue", .005)
        for i in range(4): y0 = .27 + i * .130; sc.boxa((sx * .92 - .25, y0, D - .062), (sx * .92 + .25, y0 + .123, D - .042), "paint_blue", .003, **k); sc.boxa((sx * .92 - .10, y0 + .076, D - .044), (sx * .92 + .10, y0 + .098, D - .026), "metal_light", .005, **k)
    with sc.at(T(-.35, 1.50, 0)): sc.boxa((-.90, -.42, 0), (.90, .42, .016), "oak", .004, tess=.10); gear.tools(sc)
    with sc.at(T(.90, 1.50, 0)):                         # a pin board with the plan of the pipes
        sc.boxa((-.33, -.40, 0), (.33, .40, .012), "cardboard", .003, **k)
        def plan(p):
            p.fill((240, 240, 232)); p.text(p.w / 2, .026, "COOLING WATER", .020, INK, "b", "mm"); B, RD = (30, 74, 150), (170, 40, 34)
            for x, t in ((.06, "Pump 1"), (.17, "Pump 2"), (.30, "Filter"), (.43, "Chiller")): p.rrect(x - .042, .28, x + .042, .33, .005, None, INK, .0014); p.text(x, .305, t, .0125, INK, "r", "mm")
            p.line([(.06, .28), (.06, .20), (.17, .20), (.17, .28)], B, .003); p.line([(.17, .20), (.30, .20), (.30, .28)], B, .003); p.line([(.30, .20), (.30, .10), (.20, .10), (.20, .06)], B, .003); p.line([(.30, .10), (.40, .10), (.40, .06)], B, .003); p.line([(.43, .33), (.43, .40), (.06, .40), (.06, .33)], RD, .003); p.text(.20, .050, "Pipe A", .0125, B, "b", "mm"); p.text(.40, .050, "Pipe B", .0125, B, "b", "mm"); p.text(.25, .425, "warm water back", .0130, RD, "r", "mm"); p.hand(.20, .150, "2 bar!", .024, (150, 40, 34), .0014, 4)
        sc.print_(.50, .46, plan, T(-.02, .08, .0135) @ RZ(1.2), "print", 2200); sc.print_(.20, .14, lambda p: (p.fill((250, 226, 120)), p.hand(.014, .030, "Who has the", .022, (40, 46, 70), .0012, 7), p.hand(.014, .070, "big spanner?", .022, (40, 46, 70), .0012, 8)), T(.18, -.28, .0140) @ RZ(-4), "print", 2200); [sc.cyl(.007, .008, c, T(x, y, .018) @ RX(90), 12, .002, **k) for x, y, c in ((-.02, .30, "red"), (.18, -.225, "marker_blue"))]
    # vice, meter, fuses, a pump taken apart, lamp
    with sc.at(T(-1.02, H, .52)): sc.boxa((-.08, 0, -.09), (.08, .05, .10), "paint_blue", .010, **k); sc.boxa((-.07, .05, -.02), (.07, .13, .015), "paint_blue", .006, **k); sc.boxa((-.07, .05, .055), (.07, .13, .095), "paint_blue", .006, **k); sc.cyl(.012, .18, "steel", T(0, .045, .12) @ RX(90), 14, .002, **k); sc.cyl(.006, .17, "steel", T(0, .045, .205) @ RZ(90), 10, .001, **k)
    with sc.at(T(.42, H, .40) @ RY(-14)): gear.meter(sc)
    gear.fuses(sc, T(.76, H, .24) @ RY(8)); gear.coil(sc, T(-.62, .27, .34)); carton(sc, -.18, .23, .34, .36, .22, .36, "VALVES"); carton(sc, .26, .23, .34, .32, .30, .34, "FILTERS", 4)
    with sc.at(T(-.30, H, .36) @ RY(18)): sc.cyl(.105, .045, "paint_blue", T(0, .024, 0), 36, .010, **k); sc.cyl(.03, .08, "steel", T(0, .06, 0), 18, .003, **k); [sc.surf(lambda u, v, a=a: ((.03 + u * .065) * math.cos(a + u * .9), .046 + v * .022, (.03 + u * .065) * math.sin(a + u * .9)), 6, 2, "brass", None, thick=.003, uv="box", tess=0, wear=0) for a in [i * math.pi / 3 for i in range(6)]]; [sc.hexbolt(T(.17 + (i % 3) * .035, 0, -.05 + (i // 3) * .04) @ RX(-90), .009) for i in range(6)]
    with sc.at(T(1.12, H, .20)): sc.cyl(.055, .02, "metal_dark", T(0, .01, 0), 26, .005, **k); sc.rod((0, .02, 0), (-.06, .30, .02), .008, "metal_dark", 10, **k); sc.rod((-.06, .30, .02), (-.22, .42, .14), .008, "metal_dark", 10, **k); sc.lathe([(.022, .09), (.028, .08), (.075, 0), (.071, 0), (.022, .078)], "paint_green", T(-.245, .36, .165) @ RZ(18), 28, **k); sc.cyl(.045, .004, "lamp", T(-.245, .368, .165) @ RZ(18), 20, 0, wear=0, **k)

def parts_shelf(sc, b):
    """Spare cards and batteries for the whole tower, and everything else one never finds."""
    ys = shelf(sc, b, 2.20, 2.02, .52, 5); k = K0
    for i in range(4):
        x = -.86 + i * .17
        with sc.at(T(x, ys[2] + .155, .30) @ RY(4 - i * 2)): held_card(sc, b)
    b.thing("spare_card_b", "take", (-.60, ys[2] + .16, .34), (.72, .32, .36), "Spare cards", key="card"); sc.plate("SPARE CARDS", T(-.60, ys[2] - .014, .522), .020, "white", screws=False, h=.026)
    for x in (.18, .52, .86):
        with sc.at(T(x, ys[1], .28)): battery_box(sc)
    b.thing("spare_battery_b", "take", (.52, ys[1] + .17, .36), (1.02, .34, .40), "New batteries", key="battery"); sc.plate("NEW BATTERIES", T(.52, ys[1] - .014, .522), .020, "white", screws=False, h=.026)
    for x, y, w, h, t, a in ((-.80, 1, .40, .24, "PUMP SEALS", 3), (-.34, 1, .34, .28, "FUSES", -4), (.30, 2, .40, .26, "LAMPS 24 V", 2), (.80, 2, .42, .22, "HOSES", -3), (-.70, 3, .52, .24, "AIR FILTERS", 1), (.10, 3, .40, .20, "SCREWS M8", -2), (.72, 3, .46, .26, "WIPER BLADES", 4), (-.80, 0, .44, .30, "DIESEL FILTER", 0), (-.20, 4, .50, .18, "CHRISTMAS LIGHTS", 3), (.60, 4, .36, .16, "MANUALS", -5)): carton(sc, x, ys[y], .27, w, h, .38, t, a)
    drum(sc, T(-.18, ys[0] + .16, .26), .16, .26, "oak", "cable_black"); drum(sc, T(.22, ys[0] + .15, .26), .15, .24, "oak", "cable_red"); [bottle(sc, T(.58 + i * .20, ys[0], .26), .085, .30, ("yellow", "cable_grey", "red")[i], cap=False) for i in range(3)]

def stores(sc, b):
    """Lockers, a ladder on the wall, a hand truck and overalls on hooks."""
    b.solid(-1.35, 0, 0, .0, 1.90, .50); k = K0
    for i in range(3): x = -1.35 + i * .45; sc.boxa((x + .004, .08, 0), (x + .446, 1.88, .48), "paint_grey", .006); skin(sc, x, .08, x + .45, 1.88, .50, ("paint_blue", "paint_blue", "paint_green")[i], "l", 1); louvre(sc, T(x + .225, 1.60, .50), .20, .12, 5, ("paint_blue", "paint_blue", "paint_green")[i]); sc.plate(("INGA", "TOR", "GUEST")[i], T(x + .225, 1.40, .50), .022, "white", screws=False)
    sc.boxa((-1.34, 0, .04), (-.01, .08, .44), "paint_dark", .003); carton(sc, -.98, 1.88, .25, .44, .26, .34, "WINTER", 3)
    with sc.at(T(.62, 0, .10)):
        for sx in (-1, 1): sc.boxa((sx * .19 - .014, .02, -.02), (sx * .19 + .014, 2.55, .045), "alu", .003)
        [sc.cyl(.013, .38, "alu", T(0, .28 + i * .28, .012) @ RZ(90), 12, 0, **k) for i in range(8)]; [sc.boxa((sx * .19 - .02, 1.90, -.10), (sx * .19 + .02, 1.94, .05), "metal_dark", .003, **k) for sx in (-1, 1)]
    with sc.at(T(1.30, 0, .0)): sc.boxa((-.40, 1.70, 0), (.40, 1.78, .02), "oak", .004); [sc.tube(smooth([(x, 1.74, .02), (x, 1.73, .07), (x, 1.76, .09)], 3), .005, "steel", seg=8, **k) for x in (-.28, 0, .28)]; proom.vest(sc, T(-.28, 1.70, .07)); proom.helmet(sc, T(.28, 1.70, .10))


# ================================================================== radar room: the remote board
def remote(sc, b):
    """Everything in the cellar and on level 10 that one can switch from up here, in six groups."""
    W, H = 1.10, 1.20; d = .10; k = K0; b.solid(-W / 2, -H / 2, 0, W / 2, H / 2, d); sc.boxa((-W / 2, -H / 2, 0), (W / 2, H / 2, d - .008), "metal_dark", .008); sc.boxa((-W / 2 + .012, -H / 2 + .012, d - .010), (W / 2 - .012, H / 2 - .012, d), "panel", .004); heading(sc, T(-.30, H / 2 - .040, d), "REMOTE BOARD", None, .32); legend(sc, .18, H / 2 - .040, d, "quick help for the machines downstairs", .0140, font="r")
    [dzus(sc, T(sx * (W / 2 - .026), sy * (H / 2 - .026), d)) for sx in (-1, 1) for sy in (-1, 1)]
    G = [("ELECTRICITY", "lines transformer fuel_store strings"), ("COOLING", "chillers water"), ("NETWORK", "fibre cards"), ("RADAR", "radar_drive radar_tx"), ("FIRE AND DOORS", "smoke fire_pump doors cams"), ("RADIO AND WEATHER", "transmitters aerials masts cloud")]
    cw, ch = .510, .335; cell = lambda i: (-.265 + (i % 2) * .530, .350 - (i // 2) * .355)
    z = d + .010
    for i, (t, ids) in enumerate(G):
        x, y = cell(i); sc.rbox((cw, ch, .010), .006, "paint_dark", T(x, y, d + .005), .0014, **k); sc.plate(t, T(x - .07, y + ch / 2 - .024, z), .0125, "white", screws=False, w=.27); b.lamp("group%d" % i, "led", (x + cw / 2 - .040, y + ch / 2 - .024, z), "", {"size": .013}, 'light("%s")' % ids, tell='light_words("%s", "%s")' % (t.capitalize(), ids), size=(.03, .03))
    rot = lambda id, x, y, lab, pos, val, get, set_: b.ctl(id, "rotary", (x, y, z), lab, {"positions": pos, "values": val, "what": lab}, get, set_)
    btn = lambda id, x, y, lab, what, act, set_, lit, col="blue": b.ctl(id, "button", (x, y, z), lab, {"color": col, "what": what, "action": act}, "", set_, lit=lit)
    P3, V3 = ["1", "Auto", "2"], ["1", "AUTO", "2"]
    x, y = cell(0); rot("r_line", x - .178, y - .035, "Town line", ["A", "Auto", "B"], ["A", "AUTO", "B"], "power.pick", "power.set_pick(v)"); rot("r_fuel", x - .012, y - .035, "Fuel pump", P3, V3, "power.pumps.pick", "power.set_pump(v)"); btn("r_weak", x + .172, y - .030, "Weak battery|off", "Weak battery off", "take the bad string out of the batteries", "power.weak_off()", "power.weak() >= 0")
    x, y = cell(1); rot("r_wpump", x - .165, y - .035, "Water pump", P3, V3, "water.pumps.pick", 'water.set_pick("pump", v)'); rot("r_chiller", x, y - .035, "Chiller", P3, V3, "water.chillers.pick", 'water.set_pick("chiller", v)'); b.ctl("r_fresh", "toggle", (x + .165, y - .030, z), "Outside air", {"positions": ["Shut", "Open"], "what": "Outside air"}, "water.fresh", "water.set_fresh(v)")
    x, y = cell(2); b.ctl("r_link", "rotary", (x - .100, y - .035, z), "Radio link", {"positions": ["Off", "Auto", "Radar", "Radio", "Beams", "Wind"], "values": ["OFF", "AUTO", "radar", "radio", "ils", "wx"], "what": "Radio link"}, "fibre.backup", "fibre.set_backup(v)"); b.lamp("r_link_lamp", "pilot", (x + .045, y - .025, z), "Link", {"color": "green"}, 'fibre.carries != ""', tell='pick(fibre.carries == "", "The radio link waits", "The radio link carries: " + fibre.carrying())'); btn("r_ease", x + .165, y - .030, "Ease the load", "Ease the load", "the job with the bad card does only the necessary", "cards.ease_load()", "cards.bad().size() > 0")
    x, y = cell(3); rot("r_motor", x - .180, y - .035, "Radar motor", P3, V3, "radar.motors.pick", 'radar.pick("motor", v)'); rot("r_channel", x - .060, y - .035, "Radar channel", ["A", "Auto", "B"], V3, "radar.channels.pick", 'radar.pick("channel", v)'); rot("r_dryer", x + .060, y - .035, "Air dryer", P3, V3, "radar.dryers.pick", 'radar.pick("dryer", v)'); rot("r_heat", x + .180, y - .035, "Aerial heating", ["Off", "Auto", "On"], ["OFF", "AUTO", "ON"], "radar.heat", "radar.set_heat(v)")
    x, y = cell(4); btn("r_hold", x - .165, y - .030, "Hold the gas", "Hold the gas", "stop the clock for a while", "fire.hold()", 'fire.gas == "count"', "yellow"); btn("r_firepump", x, y - .030, "Fire pump", "Fire pump", "let it run until the hoses are full", "fire.run_pump()", "fire.bar < 5.5", "red"); btn("r_guard", x + .165, y - .030, "Send the guard", "Send the guard", "somebody shuts the open door", "doors.call_guard()", "doors.left_open().size() > 0")
    x, y = cell(5); b.lamp("r_returned", "gauge", (x - .150, y - .035, z), "Returned", {"min": 0, "max": 50, "unit": "%", "marks": 3, "zones": [[0, 12, "green"], [25, 50, "red"]], "size": .125}, "radio.returned()", tell='"%d percent of the radio power comes back. More than 25: turn the aerial switch on the station console" % roundi(radio.returned())'); b.ctl("r_clouds", "toggle", (x + .015, y - .030, z), "I look at|the clouds", {"positions": ["Meter", "By eye"], "what": "Height of the clouds"}, "masts.estimate", "masts.set_estimate(v)"); b.lamp("r_mast", "pilot", (x + .165, y - .025, z), "Wind masts", {"color": "green"}, 'pick(masts.any_stuck(), "red blink", "green")', tell='pick(masts.any_stuck(), "A wind mast stands still. Take another with Wind from on the station console", "All wind masts turn")')


# ------------------------------------------------------------------ where everything stands
DG = 7.24
PANELS = {   # id: (transform, level, drawing function)
    "rack_c": (P10(.93, -2.75), "10", rack_c), "rack_d": (P10(-.93, -2.75), "10", card_rack("RACK D", (("RADAR TRACKING", "radar"), ("FLIGHT DATA", "flight")), 3)), "rack_e": (P10(-1.55, -2.75), "10", card_rack("RACK E", (("VOICE SWITCH", "voice"), ("DISPLAY SERVER", "display")), 6)),
    "fill_a": (P10(1.55, -2.75), "10", filler(0)), "fill_b": (P10(-2.17, -2.75), "10", filler(1)), "fill_c": (P10(2.79, -2.75), "10", filler(2)),
    "hall_air1": (P10(-7.10, -1.55, 90), "10", hall_air(1)), "hall_air2": (P10(7.10, -1.55, -90), "10", hall_air(2)), "spares": (P10(1.22, 1.33, 180), "10", spares), "gas": (P10(-1.90, -7.16), "10", gas), "fire_panel": (T(.10, L10 + 1.42, -7.17), "10", fire_panel), "hall_supply": (P10(1.70, -7.16), "10", hall_supply),
    "patch_field": (P10(2.02, 1.49), "10", patch_field), "radar_cab": (P10(3.32, 1.49), "10", radar_cab), "tx": (P10(4.74, 1.49), "10", tx), "doors_cab": (P10(0, 0) @ face(135) @ T(-.86, 0, -DG + .06), "10", doors_cab), "weather_cab": (P10(0, 0) @ face(135) @ T(.50, 0, -DG + .06), "10", weather_cab), "tele_shelf": (P10(2.0, 7.17, 180), "10", tele_shelf),
    "strings": (P10(-.65, 7.17, 180), "10", strings), "battery_shelf": (P10(-2.22, 5.20, 90), "10", battery_shelf), "eyewash": (P10(.93, 4.95, -90), "10", eyewash), "held_card": (P10(0, -9), "10", held_card), "held_battery": (P10(1, -9), "10", held_battery),
    "transformer": (PB(-7.30, -6.62), "B", transformer), "generator": (PB(-2.35, -5.10), "B", generator2), "gen2_panel": (PB(-4.28, -4.20), "B", gen2_panel), "fuel": (PB(3.0, -6.42), "B", fuel), "chillers": (PB(7.05, -6.60), "B", chillers), "water": (PB(8.92, -3.05, -90), "B", water), "fire_pump": (PB(-8.92, -1.0, 90), "B", fire_pump),
    "work_bench": (PB(6.0, 6.92, 180), "B", work_bench), "parts_shelf": (PB(8.92, 3.70, -90), "B", parts_shelf), "stores": (PB(6.4, 1.10), "B", stores),
    "remote": (T(0, L11, 0) @ face(90) @ T(-2.36, 1.42, -6.962), "11", remote),
}
MANY = {   # more racks of the three designs: positions of row 1 and row 2
    "fill_a": [P10(x, z) for x, z in ((3.41, -2.75), (-2.79, -2.75), (-4.03, -2.75), (.93, -4.95), (2.79, -4.95), (-1.55, -4.95), (-3.41, -4.95))],
    "fill_b": [P10(x, z) for x, z in ((2.17, -2.75), (4.03, -2.75), (1.55, -4.95), (3.41, -4.95), (-.93, -4.95), (-2.79, -4.95))],
    "fill_c": [P10(x, z) for x, z in ((-3.41, -2.75), (2.17, -4.95), (-2.17, -4.95))]}

def lights():
    """The lamps of tools/make_floors.py, so that the machines are lit like the rooms around them."""
    g = []
    for x, z in [(x, -5.6) for x in (-1.9, 0, 1.9)] + [(x, z) for z in (-3.4, -1.2) for x in (-4.4, -1.5, 1.5, 4.4)] + [(3, 2.7), (5, 2.7), (3, 5), (-.6, 5), (-.6, 6.4)]: g.append({"kind": "area", "at": (x, L10 + 2.90, z), "size": (1.15, .16), "power": 46, "to": (0, -1, .0001)})
    for x, z in [(x, z) for z in (-5, -2.2) for x in (-7.2, -4, -.8, 2.6, 6)] + [(-6.6, .9), (-.8, 1.4), (1.4, 5.2), (-.8, 5.2), (5.4, .1)]: g.append({"kind": "area", "at": (x, LB + 3.52, z), "size": (1.20, .14), "power": 80, "to": (0, -1, .0001)})
    for x, z in ((4.6, 2.9), (7.4, 2.9), (4.6, 5.4), (7.4, 5.4)): g.append({"kind": "area", "at": (x, LB + 3.27, z), "size": (1.20, .14), "power": 64, "to": (0, -1, .0001)})
    return {"r": [], "g": g, "b": [{"kind": "point", "at": (0, L10 + 2.6, .4), "size": .1, "power": 30}, {"kind": "point", "at": (4, L10 + 2.6, 4), "size": .1, "power": 24}, {"kind": "point", "at": (-.6, L10 + 2.6, 5), "size": .1, "power": 18}, {"kind": "point", "at": (0, LB + 3.2, 0), "size": .1, "power": 50}, {"kind": "point", "at": (6, LB + 3.0, 4), "size": .1, "power": 34}]}

def shell(sc):
    """Plain walls, floors and ceilings, and boxes where the other racks stand: only for the light."""
    sc.group = "zz"
    def q(a, c, d, e, mat): sc.quads([[a, c, d, e]], mat, tess=.6)
    for y, up, mat in ((L10, True, "tile"), (L10 + 3.0, False, "soffit")):
        o = [(DG * math.cos(a) / math.cos(math.pi / 8), y, DG * math.sin(a) / math.cos(math.pi / 8)) for a in [math.pi / 8 + i * math.pi / 4 for i in range(8)]]; sc.quads([o[::-1] if up else o], mat, tess=.6)
        if up:
            for i in range(8): p, r = o[i], o[(i + 1) % 8]; q(p, r, (r[0], y + 3, r[2]), (p[0], y + 3, p[2]), "block")
    for a, c in (((-6.2, 1.4), (8, 1.4)), ((1.0, 1.4), (1.0, 7.2)), ((-7.2, 4.05), (1.0, 4.05)), ((-2.3, 4.05), (-2.3, 7.2))): sc.boxa((min(a[0], c[0]) - .02, L10, min(a[1], c[1]) - .02), (max(a[0], c[0]) + .02, L10 + 3, max(a[1], c[1]) + .02), "block", 0, tess=.8)
    x, z = 9.0, 7.0; h = 4.2; q((-x, LB, -z), (-x, LB, z), (x, LB, z), (x, LB, -z), "concrete"); q((-x, LB + h, -z), (x, LB + h, -z), (x, LB + h, z), (-x, LB + h, z), "concrete")
    for a, c in (((-x, -z), (x, -z)), ((x, -z), (x, z)), ((x, z), (-x, z)), ((-x, z), (-x, -z))): q((a[0], LB, a[1]), (c[0], LB, c[1]), (c[0], LB + h, c[1]), (a[0], LB + h, a[1]), "block")
    sc.boxa((2.96, LB, 1.0), (3.04, LB + h, 7.0), "block", 0, tess=.8); sc.boxa((3.0, LB, .96), (9.0, LB + h, 1.04), "block", 0, tess=.8)
    for ms in MANY.values():
        for m in ms: p = m.translation; sc.boxa((p.x - .30, L10, p.z + .02), (p.x + .30, L10 + 2.04, p.z + .86), "paint_black", 0, tess=.5)

def write_table(book):
    f = open(f"{ROOT}/systems/machines/places.gd", "w"); w = lambda *a: print(*a, file=f); g = mp.gd
    w("class_name MachinePlaces\nextends RefCounted\n## GENERATED by tools/make_machines.py, do not edit. Every switch, lamp and thing of the machine rooms and the remote board. Positions are relative to\n## Airport.TOWER_POS (tower coordinates); a transform is [origin, x axis, y axis, z axis]. level = the floor a panel stands on.")
    w("## get / set / hold / lit / tell are expressions run on TowerWorks (systems/machines/works.gd). They also know: v = the new value, b = Building, st = Startup, room = SystemRoom.")
    for name, d in (("PANELS", book.panels), ("CONTROLS", book.controls), ("LAMPS", book.lamps), ("THINGS", book.things), ("PARTS", book.parts)):
        w("\nconst %s := {" % name)
        for k, e in d.items():
            e = {a: v for a, v in e.items() if a not in ("m", "floor", "solo", "behind")}
            if name == "PANELS": e["level"] = PANELS[k][1]
            w("\t%s: %s," % (g(k), g(e)))
        w("}")
    w("\n## The same rack again: id of the panel -> transforms.\nconst MANY := {"); [w("\t%s: %s," % (g(k), g([mp.g12(m) for m in v]))) for k, v in MANY.items()]; w("}")
    w("\n## Marked places.\nconst SPOTS := {"); [w("\t%s: %s," % (g(k), g(m))) for k, m in book.spots.items()]; w("}")
    w("\n## Colliders: [size, transform, panel]\nconst BOXES := ["); [w("\t%s," % g(x)) for x in book.boxes]
    for r_ in (((-4.34, -2.75), (-.62, -1.85)), ((.62, -2.75), (4.34, -1.85)), ((-3.72, -4.95), (-.62, -4.05)), ((.62, -4.95), (3.72, -4.05))): w("\t%s," % g([[round(r_[1][0] - r_[0][0], 3), 2.06, .775], mp.g12(T((r_[0][0] + r_[1][0]) / 2, L10 + 1.03, (r_[0][1] + r_[1][1]) / 2 - .0625)), "racks"]))
    w("]"); f.close()

def old_light():
    """The baked light in the present places.gd, so that --table can write boxes and expressions anew without a bake."""
    return {(m[1]): [float(x) for x in m[2].split(",")] for m in re.finditer(r'^\t"(\w+)": \{.*"level": \[([^\]]+)\]', open(f"{ROOT}/systems/machines/places.gd").read(), re.M)}

def main():
    t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True); os.makedirs(kit.OUT, exist_ok=True); sc = Kit(); book = mp.Book()
    for id, (m, level, fn) in PANELS.items():
        sc.group = id; sc.grey = level == "10"; TESS[0] = .12 if level != "11" else .10; b = mp.Panel(book, sc, id, m, {"10": L10, "B": LB, "11": L11}[level], False); sc.push(m); fn(sc, b); sc.pop(); assert len(sc.stack) == 1, id
    if "--table" in sys.argv:
        old = old_light()
        for d in (book.controls, book.lamps):
            for k, e in d.items():
                if k in old: e["level"] = old[k]
        write_table(book); print("table only: %d controls, light kept for %d" % (len(book.controls), len(old))); return
    if not FAST: shell(sc)
    else: sc.group = "zz"; sc.box((.01, .01, .01), "panel", T(0, 0, 0), 0, tess=0)
    print("modelled in %.0f s: %d controls, %d lamps, %d things, %d parts" % (time.time() - t0, len(book.controls), len(book.lamps), len(book.things), len(book.parts)), flush=True)
    kit.ATLAS.pack(sc, f"{kit.OUT}/atlas.png"); obs = build_objects(sc); res = None; solo = {g for g, _ in sc.groups if g.split("-")[0] in ("remote", "held_card", "held_battery")}; print("triangles", tri_count(obs), flush=True)
    if not FAST:
        res = bake(obs, book.frames, lights(), int(os.environ.get("SAMPLES", "64")), mp.ALBEDO, solo); denoise(obs, res, {"paint_grey": .07, "paint_dark": .05, "paint_white": .08, "panel": .05, "concrete": .12, "oak": .06})
        for want, c in ((.20, 1), (.16, 2)):                    # one scale, so that the brightest surfaces are as bright as in the equipment room
            q = np.concatenate([res[o][:, c] for n, o in obs.items() if n.split("__")[0] not in solo and n.split("__")[1] not in mp.EMISSIVE and n.split("__")[0] != "zz"]); s = want / max(np.percentile(q, 88), 1e-6); print("scale", c, round(s, 4))
            for n, o in obs.items():
                if n.split("__")[0] not in solo: res[o][:, c] *= s
        for n, o in obs.items():                                # light that the many surfaces of a real room throw back once more
            if n.split("__")[0] not in solo: res[o][:, 1] += .034 if PANELS.get(n.split("__")[0].split("-")[0], (0, "B"))[1] == "10" else .012
        for n, o in obs.items():
            if n.split("__")[1] in mp.EMISSIVE: res[o][:] = np.maximum(res[o], .15)
        P, N, C = [], [], []
        for n, o in obs.items():
            g_, mt = n.split("__")
            if g_ in solo or g_ == "zz" or mt in mp.EMISSIVE + ("glass",): continue
            me = o.data; kk = len(me.loops); vi = np.empty(kk, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(kk * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
            P.append(np.stack([co[:, 0], co[:, 2], -co[:, 1]], 1)); N.append(np.stack([nn[:, 0], nn[:, 2], -nn[:, 1]], 1)); C.append(np.sqrt(np.clip(res[o], 0, 1)))
        own = mp.sampler(np.concatenate(P), np.concatenate(N), np.concatenate(C))
        for d in (book.controls, book.lamps):
            for kk, e in d.items():
                if PANELS[e["panel"]][1] == "11": continue
                l = own(e["m"]); l = l if l is not None else own(e["m"], .9); e["level"] = [round(float(x), 4) for x in (l if l is not None else (0, .5, .2))]
    finish(sc, obs, book.frames, res, list(PANELS)); write_table(book); print("done in %.0f s" % (time.time() - t0))

if __name__ == "__main__": main()
