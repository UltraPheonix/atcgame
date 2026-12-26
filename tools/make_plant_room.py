"""The shell of the equipment room, its cable trays and lamps, and the generator behind its window. See tools/make_plant.py.
Coordinates here: metres from Airport.TOWER_POS in x and z, y from the equipment room floor (45.5)."""
from make_plant_kit import *

FLOOR = 45.5
ZN, ZV, ZS = 4.165, 2.915, 6.93          # partition face, vestibule wall face, south wall
XG, XP = -2.04, 2.95                     # face of the generator wall, end of the partition
CEIL = 3.07
DOOR = (3.97, 4.93, 2.12)                # opening in the radar room wall: x0, x1, height
GWIN = (4.95, 6.25, .95, 1.93)           # window onto the generator: z0, z1, y0, y1
DIAG = 9.80                              # x + z on the south-east wall
R = random.Random(5)
WARM_WALL, DADO, BAND = "block", "block_low", "skirt"


def flat(sc, pts, mat, up=True, tess=None):
    """Horizontal polygon through (x, z) points at height pts[..][2] or 0."""
    bm = bmesh.new(); vs = [bm.verts.new((p[0], p[2] if len(p) > 2 else 0, p[1])) for p in pts]; f = bm.faces.new(vs); f.normal_update()
    if (f.normal.y > 0) != up: f.normal_flip()
    sc.emit(bm, mat, tess=tess)

def wall(sc, a, b, y0, y1, mat, holes=(), tess=None, uoff=0.0):
    """Vertical wall from a to b (x, z), front on the right hand when walking from a to b. holes: (s0, s1, y0, y1) along the wall."""
    a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1])); L = (b - a).length; d = (b - a) / L; n = Vector((-d.z, 0, d.x))
    xs = sorted({0.0, L, *[h[0] for h in holes], *[h[1] for h in holes]}); ys = sorted({y0, y1, *[min(max(v, y0), y1) for h in holes for v in h[2:]]})
    m = Matrix((d, Vector((0, 1, 0)), n)).transposed().to_4x4(); m.translation = a
    bm = bmesh.new()
    for x0_, x1_ in zip(xs, xs[1:]):
        for q0, q1 in zip(ys, ys[1:]):
            if any(h[0] - 1e-4 <= x0_ and x1_ <= h[1] + 1e-4 and h[2] - 1e-4 <= q0 and q1 <= h[3] + 1e-4 for h in holes): continue
            bm.faces.new([bm.verts.new(v) for v in ((x0_, q0, 0), (x1_, q0, 0), (x1_, q1, 0), (x0_, q1, 0))])
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    sc.emit(bm, mat, m, tess=tess); return m

def painted(sc, a, b, holes=(), dado=1.12):
    m = wall(sc, a, b, dado, CEIL, WARM_WALL, holes); wall(sc, a, b, .10, dado, DADO, holes); L = (Vector(b) - Vector(a)).length
    # dark painted band at the floor and a thin line between the two colours
    cut = [h for h in holes if h[2] < .05]; run = [0.0] + [v for h in cut for v in h[:2]] + [L]
    for s0, s1 in zip(run[::2], run[1::2]): sc.box((s1 - s0, .10, .012), BAND, m @ T((s0 + s1) / 2, .05, .004), .003, wear=.6)
    cut = [h for h in holes if h[2] < dado < h[3]]; run = [0.0] + [v for h in cut for v in h[:2]] + [L]
    for s0, s1 in zip(run[::2], run[1::2]): sc.box((s1 - s0, .014, .0016), BAND, m @ T((s0 + s1) / 2, dado, .0002), 0, wear=0)
    return m


def shell(sc, book):
    sc.group = "room"; TESS[0] = .11
    # ---- floors: raised tiles in the room, bare concrete under the generator
    flat(sc, [(XG, ZN, .012), (XG, ZS, .012), (DIAG - ZS, ZS, .012), (DIAG - ZV, ZV, .012), (XP, ZV, .012), (XP, ZN, .012)], "tile")
    flat(sc, [(DOOR[0], ZV + .001, .012), (DOOR[1], ZV + .001, .012), (DOOR[1], 2.82, .012), (DOOR[0], 2.82, .012)], "tile")
    flat(sc, [(-4.5, ZN, .004), (-4.5, 5.3, .004), (-2.87, ZS, .004), (XG - .12, ZS, .004), (XG - .12, ZN, .004)], "concrete")
    for i in range(3):                                          # cold air comes up in front of the racks
        x = -.90 + i * .6; sc.box((.584, .004, .584), "tile_perf", T(x, .0145, 5.70), .001, tess=0, wear=.3)
    with sc.at(T(-.2, .012, 4.96)):                             # rubber mat in front of the switchboard: the rule at every real one
        sc.box((1.86, .006, .66), "mat", T(0, .003, 0), .002, tess=.2, wear=0)
        for sz in (-1, 1): sc.box((1.86, .0066, .035), "yellow", T(0, .0033, sz * .312), .002, tess=.2, wear=.8)
        sc.print_(.34, .035, lambda p: (p.fill((40, 42, 44)), p.text(p.w / 2, p.h / 2, "INSULATING MAT  1 kV", .014, (210, 205, 190), "b", "mm")), T(-.62, .0063, .265) @ RX(-90), "print", 2500)
    # ---- walls
    painted(sc, (XG, ZN), (XP, ZN))                                                                                                                     # behind the switchboards (partition to the radar room)
    painted(sc, (XP, ZN), (XP, ZV))                                                                                                                     # end wall under the stair
    dm = painted(sc, (XP, ZV), (DIAG - ZV, ZV), [(DOOR[0] - XP, DOOR[1] - XP, 0, DOOR[2])])
    painted(sc, (DIAG - ZV, ZV), (DIAG - ZS, ZS)); painted(sc, (DIAG - ZS, ZS), (XG, ZS))
    gm = painted(sc, (XG, ZS), (XG, ZN), [(ZS - GWIN[1], ZS - GWIN[0], GWIN[2], GWIN[3])])
    sc.boxa((XP - .004, 0, ZN - .115), (XP + .012, CEIL, ZN + .008), "alu", .003, tess=.3)                                                            # edge trim where the partition ends
    # generator side: foam on the walls
    for a, b in (((-4.5, ZN), (XG - .12, ZN)), ((-2.87, ZS), (-4.5, 5.3)), ((-4.5, 5.3), (-4.5, ZN)), ((XG - .12, ZS), (-2.87, ZS))): wall(sc, a, b, 0, CEIL, "foam" if a[1] != 0 else "block")
    wall(sc, (XG - .12, ZN), (XG - .12, ZS), 0, CEIL, "foam", [(GWIN[0] - ZN, GWIN[1] - ZN, GWIN[2], GWIN[3])])
    flat(sc, [(-4.5, ZN, CEIL), (-4.5, 5.3, CEIL), (-2.87, ZS, CEIL), (XG - .12, ZS, CEIL), (XG - .12, ZN, CEIL)], "soffit", False)
    flat(sc, [(XG, ZN, CEIL), (XG, ZS, CEIL), (DIAG - ZS, ZS, CEIL), (DIAG - ZV, ZV, CEIL), (XP, ZV, CEIL), (XP, ZN, CEIL)], "soffit", False)
    window(sc); door_frame(sc, book); lamps(sc, book); trays(sc); small(sc, book)


def window(sc):
    """Double sound-proof glass in a rubber gasket."""
    z0, z1, y0, y1 = GWIN; zc, yc, w, h = (z0 + z1) / 2, (y0 + y1) / 2, z1 - z0, y1 - y0
    with sc.at(T(XG, yc, zc) @ RY(90)):
        frame(sc, w - .05, h - .05, .075, .03, "paint_dark", T(0, 0, .010), .012, .012, .003, back=False, tess=.2)
        frame(sc, w - .075, h - .075, .016, .02, "rubber", T(0, 0, .012), .02, .010, .004, back=False, tess=.2)
        for i in range(7):
            for sy in (-1, 1): sc.hexbolt(T((i - 3) * .2, sy * (h / 2 + .012), .022), .0052)
        for i in (-1, 0, 1):
            for sx in (-1, 1): sc.hexbolt(T(sx * (w / 2 + .012), i * .36, .022), .0052)
        for a, b in (((-w / 2, -h / 2), (w / 2, -h / 2)), ((w / 2, -h / 2), (w / 2, h / 2)), ((w / 2, h / 2), (-w / 2, h / 2)), ((-w / 2, h / 2), (-w / 2, -h / 2))): sc.quads([[(a[0], a[1], -.12), (b[0], b[1], -.12), (b[0], b[1], 0), (a[0], a[1], 0)][::-1]], "paint_dark", tess=.12)
        frame(sc, w - .02, h - .02, .05, .02, "paint_dark", T(0, 0, -.125) @ RY(180), .012, .01, .003, back=False, tess=.2)
        for z in (.004, -.10): sc.quads([[(-w / 2, -h / 2, z), (w / 2, -h / 2, z), (w / 2, h / 2, z), (-w / 2, h / 2, z)]], "glass", tess=0)
        def ears(p):
            p.fill((28, 74, 138)); c = (240, 240, 236); r = .032; x, y = .045, p.h / 2; p.dot(x, y, r, c); p.dot(x, y, r * .55, (28, 74, 138)); p.rect(x - r * 1.12, y - r * .2, x - r * .62, y + r * .72, c); p.rect(x + r * .62, y - r * .2, x + r * 1.12, y + r * .72, c)
            for i, t in enumerate(("Engine starts without warning.", "Wear ear protection inside.")): p.text(.092, y + (i - .5) * .021, t, .0145, c, "b", "lm")
        sc.print_(.36, .085, ears, T(-.42, h / 2 + .115, .002), "print", 3000)


def door_frame(sc, book):
    x0, x1, h = DOOR
    for x in (x0, x1): sc.boxa((x - .012, 0, 2.815), (x + .012, h + .02, 2.94), "paint_dark", .003, tess=.2)
    sc.boxa((x0 - .012, h - .004, 2.815), (x1 + .012, h + .02, 2.94), "paint_dark", .003, tess=.2)
    for z, s in ((2.938, 1), (2.812, -1)):       # flat architrave on both sides
        for x in (x0 - .035, x1 + .035): sc.box((.07, h + .07, .012), "paint_dark", T(x, (h + .07) / 2, z), .003, tess=.2)
        sc.box((x1 - x0 + .14, .07, .012), "paint_dark", T((x0 + x1) / 2, h + .035, z), .003, tess=.2)
    sc.boxa((x0 + .01, .0, 2.83), (x1 - .01, .0165, 2.92), "alu", .003, tess=.2)                               # threshold
    for x in (x0, x1): sc.boxa((x + (.012 if x == x0 else -.024), 0, 2.872), (x + (.024 if x == x0 else -.012), h - .004, 2.884), "rubber", .002, tess=0, wear=0)  # stop with a seal


def door_leaf(sc, book):
    """Steel door with a small window; the hinge is the origin, the leaf reaches to +x, the room is on +z."""
    w, h = DOOR[1] - DOOR[0] - .030, DOOR[2] - .018; t = .046
    with sc.at(T(0, .018, 0)):
        gx, gy, gw, gh = w - .27, 1.50, .22, .46
        for a, b in (((0, 0, 0), (gx - gw / 2, h, t)), ((gx + gw / 2, 0, 0), (w, h, t)), ((gx - gw / 2 - .001, 0, 0), (gx + gw / 2 + .001, gy - gh / 2, t)), ((gx - gw / 2 - .001, gy + gh / 2, 0), (gx + gw / 2 + .001, h, t))): sc.boxa(a, b, "paint_blue", .0 if a[0] else .0, tess=.15)
        for z, r in ((t, 0), (0, 180)):
            frame(sc, gw - .02, gh - .02, .026, .012, "paint_dark", T(gx, gy, z) @ RY(r), .012, .009, .002, back=False, tess=0)
            sc.box((w - .06, .26, .0014), "steel", T(w / 2, .17, z + (.0006 if r == 0 else -.0006)), .0004, tess=.12, wear=0)
            for x in (.05, w / 2, w - .05):
                for y in (.06, .28): sc.screw(T(x, y, z + (.0012 if r == 0 else -.0012)) @ RY(r), .004, "steel", "cross")
        sc.quads([[(gx - gw / 2, gy - gh / 2, t / 2), (gx + gw / 2, gy - gh / 2, t / 2), (gx + gw / 2, gy + gh / 2, t / 2), (gx - gw / 2, gy + gh / 2, t / 2)]], "glass", tess=0)
        for x in (w - .062,):       # lever handles and lock
            for z, s in ((t, 1), (0, -1)):
                sc.rbox((.045, .20, .008), .012, "steel", T(x, 1.03, z + s * .004), .002, tess=0); sc.cyl(.011, .045, "steel", T(x, 1.05, z + s * .026) @ RX(90), 16, .002, tess=0)
                sc.tube(smooth([(x, 1.05, z + s * .046), (x - .03, 1.05, z + s * .050), (x - .13, 1.048, z + s * .048)], 5), .0095, "steel", seg=12, tess=0); sc.cyl(.009, .006, "brass", T(x, .965, z + s * .010) @ RX(90), 16, .001, tess=0)
        # closer at the top, on the room side
        sc.rbox((.24, .06, .05), .008, "metal_light", T(.20, h - .07, t + .025), .004, tess=0); sc.box((.26, .018, .008), "metal_light", T(.30, h - .035, t + .055) @ RY(-10), .002, tess=0)
        def sign(p):
            p.fill((236, 190, 32)); p.rect(.004, .004, p.w - .004, p.h - .004, None, (24, 24, 26), .0016); p.text(p.w / 2, .032, "EQUIPMENT ROOM", .0235, (22, 22, 24), "b", "mm"); p.line([(.03, .052), (p.w - .03, .052)], (22, 22, 24), .0008)
            p.text(p.w / 2, .070, "Danger: 400 volts", .0150, (22, 22, 24), "b", "mm"); p.text(p.w / 2, .092, "Keep this door shut", .0125, (22, 22, 24), "r", "mm")
        sc.print_(.29, .11, sign, T(.30, 1.55, -.0008) @ RY(180), "print", 3500)
        def out(p): p.fill((28, 104, 66)); p.text(p.w / 2, p.h / 2, "Radar room and stairs", .0145, (238, 240, 234), "b", "mm")
        sc.print_(.22, .036, out, T(.30, 1.55, t + .0008), "print", 3500)
    book.part("door", T(0, 0, 0), "door", {"open": -95.0, "size": [round(w, 4), h, t + .01], "offset": [round(w / 2, 4), h / 2 + .018, t / 2], "words": ["Go into the equipment room", "Close the equipment room door"], "time": .9, "sound": "door_open", "solid": True, "key": "door"})
    for y in (.25, 1.06, 1.85):    # hinge knuckles
        sc.cyl(.008, .10, "steel", T(-.006, y, -.004), 12, .001, tess=0)


BATTENS = [(-.85, 5.42), (1.10, 5.42), (3.55, 4.95)]
def lamps(sc, book):
    for x, z in BATTENS:
        a = 0 if x < 3 else 45
        with sc.at(T(x, CEIL - .012, z) @ RY(a)):
            sc.boxa((-.62, -.055, -.045), (.62, .0, .045), "paint_white", .008, tess=.2, wear=0); sc.prism(rrect(.078, .034, .014, 4), 1.20, "lamp", T(0, -.064, 0) @ RY(90), .004, tess=0, wear=0)
            for sx in (-1, 1): sc.boxa((sx * .62 - .012, -.086, -.047), (sx * .62 + .012, -.002, .047), "plastic_grey", .006, tess=0)
    pipes = [[(-1.6, CEIL - .016, 5.42), (-1.47, CEIL - .016, 5.42)], [(-.23, CEIL - .016, 5.42), (.48, CEIL - .016, 5.42)], [(1.72, CEIL - .016, 5.42), (2.35, CEIL - .016, 5.42), (3.14, CEIL - .016, 5.36)]]
    for p in pipes:
        sc.tube(smooth(p, 5) if len(p) > 2 else p, .010, "zinc", seg=10, tess=0)
        for q in p: sc.box((.03, .014, .045), "zinc", T(q[0], CEIL - .006, q[2]), .002, tess=0)
    # bulkhead lamp in the generator room
    with sc.at(T(-3.0, CEIL, 4.75)):
        sc.cyl(.13, .05, "metal_dark", T(0, -.025, 0), 28, .008, tess=0); sc.lathe([(0, -.10), (.06, -.095), (.10, -.07), (.112, -.045)][::1], "lamp", None, 24, tess=0, wear=0)
        for k in range(3): sc.tube([(.118 * math.cos(a) * math.cos(b), -.045 - .065 * math.sin(b), .118 * math.sin(a) * math.cos(b)) for a in (k * math.pi / 3,) for b in [math.pi * i / 10 for i in range(11)]], .003, "metal_dark", seg=6, tess=0)
    # emergency light over the door: battery box with two spots, and the green sign
    with sc.at(T(4.45, 2.47, ZV)):
        sc.rbox((.30, .16, .075), .012, "plastic_white", T(0, 0, .0375), .006, tess=0, wear=0); sc.cyl(.004, .003, "led_green", T(.11, -.05, .0765) @ RX(90), 10, tess=0)
        for sx in (-1, 1):
            with sc.at(T(sx * .10, .115, .055) @ RY(sx * 32) @ RX(28)): sc.cyl(.046, .055, "plastic_white", RX(90), 24, .008, r2=.036, tess=0, wear=0); sc.cyl(.038, .004, "emerg", T(0, 0, .0285) @ RX(90), 24, .001, tess=0, wear=0)
            sc.cyl(.012, .05, "plastic_white", T(sx * .10, .075, .045), 12, tess=0, wear=0)
        sc.plate("EMERGENCY LIGHT", T(0, -.045, .0752), .0085, "white", screws=False)
    book.spot("emergency", T(4.45, 2.55, ZV + .12))
    def exits(p):
        p.fill((20, 120, 66)); c = (244, 248, 240); x, y = .055, p.h / 2; p.rect(.075, y - .040, .125, y + .042, c); p.dot(x - .004, y - .034, .0085, c); p.line([(x - .004, y - .022), (x + .002, y + .006)], c, .013); p.line([(x + .002, y + .006), (x + .018, y + .018), (x + .010, y + .040)], c, .0075); p.line([(x, y + .006), (x - .014, y + .020), (x - .028, y + .022)], c, .0075); p.line([(x - .006, y - .016), (x + .018, y - .006)], c, .006); p.line([(x - .006, y - .016), (x - .022, y - .002)], c, .006)
        p.text(.215, y, "EXIT", .050, c, "b", "mm")
    sc.rbox((.31, .125, .03), .006, "plastic_white", T(4.45, 2.285, ZV + .015), .004, tess=0, wear=0); sc.print_(.29, .105, exits, T(4.45, 2.285, ZV + .0306), "exit", 2000)
    # smoke detector
    for x, z, n in ((.15, 5.05, "smoke_room"),):
        with sc.at(T(x, CEIL, z)): sc.lathe([(0, -.050), (.030, -.049), (.040, -.040), (.044, -.030), (.052, -.028), (.055, -.010), (.055, 0)], "plastic_white", None, 28, tess=0, wear=0); [sc.box((.004, .008, .012), "slot", T(.042 * math.cos(a), -.035, .042 * math.sin(a)) @ RY(-math.degrees(a)), 0, tess=0) for a in [i * math.pi / 8 for i in range(16)]]
        book.lamp(n, "led", T(x + .024, CEIL - .0492, z) @ RX(90), "", {"color": "red", "size": .006}, 'room.smoke("%s")' % n, tell='"Smoke detector. The red lamp shines when it smells smoke"', size=(.014, .014))
    # daylight through the louvre behind the generator
    with sc.at(T(-3.685, 1.75, 6.115) @ RY(135)):
        frame(sc, 1.10, 1.00, .05, .10, "paint_dark", T(0, 0, .03), .01, .02, .004, back=False, tess=.2)
        for i in range(13): sc.box((1.10, .004, .105), "metal_light", T(0, -.46 + i * .077, .0) @ RX(38), .001, tess=.25, wear=0)
        sc.quads([[(-.55, -.5, -.045), (.55, -.5, -.045), (.55, .5, -.045), (-.55, .5, -.045)]], "sky", tess=0)


# ------------------------------------------------------------------ cable trays and what lies in them
def tray(sc, a, b, w=.30, hang=True, y=None):
    """Galvanised ladder tray between two points on the same height."""
    a, b = Vector(a), Vector(b); d = (b - a).normalized(); L = (b - a).length; m = Matrix((d, Vector((0, 1, 0)), d.cross(Vector((0, 1, 0))))).transposed().to_4x4(); m.translation = a
    with sc.at(m):
        for s_ in (-1, 1):
            sc.boxa((0, 0, s_ * w / 2 - .001), (L, .06, s_ * w / 2 + .001), "zinc", 0, tess=.3); sc.boxa((0, .0585, s_ * w / 2 - (.012 if s_ > 0 else 0)), (L, .0605, s_ * w / 2 + (0 if s_ > 0 else .012)), "zinc", 0, tess=0); sc.boxa((0, -.0005, s_ * w / 2 - (.012 if s_ > 0 else 0)), (L, .0015, s_ * w / 2 + (0 if s_ > 0 else .012)), "zinc", 0, tess=0)
        n = max(2, int(L / .25))
        for i in range(n): sc.boxa(((i + .5) * L / n - .014, .001, -w / 2), ((i + .5) * L / n + .014, .010, w / 2), "zinc", .002, tess=0)
        if hang:
            k = max(2, int(L / 1.3) + 1)
            for i in range(k):
                x = .18 + (L - .36) * i / (k - 1); sc.boxa((x - .02, -.024, -w / 2 - .05), (x + .02, -.001, w / 2 + .05), "zinc", .002, tess=0)
                for s_ in (-1, 1): sc.rod((x, -.035, s_ * (w / 2 + .032)), (x, CEIL - a.y, s_ * (w / 2 + .032)), .004, "zinc", 8, tess=0); sc.cyl(.0085, .008, "zinc", T(x, .004, s_ * (w / 2 + .032)), 6, .001, tess=0); sc.cyl(.0085, .008, "zinc", T(x, -.030, s_ * (w / 2 + .032)), 6, .001, tess=0)

def loom(sc, path, n, r, mats, wide, high=.035, jitter=.006, seg=6, ties=True):
    """A bundle of n cables along path [(point, sideways axis)]; they lie side by side `wide` and swap places a little on the way."""
    P = [Vector(p) for p, _ in path]; A = [Vector(a).normalized() for _, a in path]; N = len(P)
    for i in range(n):
        s_, t_ = (R.random() - .5) * wide, R.random() * high; rr = (r if not isinstance(r, tuple) else R.uniform(*r)); pts = []
        for k in range(N):
            d = (P[min(k + 1, N - 1)] - P[max(k - 1, 0)]).normalized(); up = A[k].cross(d).normalized(); up = up if up.y >= -.01 else -up
            j = 0 if k in (0, N - 1) else jitter; pts.append(P[k] + A[k] * (s_ + R.uniform(-j, j)) + up * (t_ + rr))
        sc.tube(smooth(pts, 6), rr, mats[i % len(mats)], seg=seg, tess=0, wear=0)

def trays(sc):
    TESS[0] = .3; y = 2.42; X, Z = (1, 0, 0), (0, 0, 1)
    tray(sc, (XG + .0, y, 4.42), (2.72, y, 4.42)); tray(sc, (XG + .06, y, 6.52), (2.30, y, 6.52)); tray(sc, (-1.62, y + .07, 4.42), (-1.62, y + .07, 6.52), .24)
    grey, black = ["cable_grey", "cable_black", "cable_grey", "cable_black"], ["cable_black"]
    # power along the north wall: generator -> switchboard -> distribution board -> battery cabinet
    loom(sc, [((XG - .10, y + .012, 4.42), Z), ((-1.8, y + .012, 4.42), Z), ((-1.0, y + .012, 4.42), Z), ((-.66, y - .03, 4.42), Z), ((-.60, 2.22, 4.42), X), ((-.60, 2.06, 4.40), X)], 4, .0145, ["cable_orange", "cable_orange", "cable_orange", "cable_green"], .13, .01, .002, 10)
    loom(sc, [((.05, 2.06, 4.40), X), ((.05, 2.24, 4.42), X), ((.12, y + .012, 4.42), Z), ((.7, y + .012, 4.42), Z), ((1.10, y + .012, 4.42), Z), ((1.22, 2.36, 4.38), X), ((1.24, 2.20, 4.31), X), ((1.24, 1.99, 4.27), X)], 7, (.007, .011), grey, .20, .03, .008)
    loom(sc, [((.55, 2.06, 4.40), X), ((.55, 2.22, 4.42), X), ((.70, y + .014, 4.42), Z), ((1.5, y + .014, 4.42), Z), ((2.05, y + .014, 4.42), Z), ((2.22, 2.30, 4.42), X), ((2.25, 1.95, 4.44), X), ((2.25, 1.66, 4.44), X)], 4, .011, ["cable_black", "cable_orange"], .10, .015, .004, 8)
    # out of the distribution board: up and away over the cross tray to the racks, and through the ceiling to the cab
    loom(sc, [((1.42, 1.99, 4.27), X), ((1.42, 2.2, 4.31), X), ((1.30, y + .03, 4.42), Z), ((.4, y + .035, 4.42), Z), ((-.8, y + .035, 4.42), Z), ((-1.45, y + .06, 4.50), Z), ((-1.62, y + .09, 4.85), X), ((-1.62, y + .09, 5.6), X), ((-1.62, y + .08, 6.2), X), ((-1.45, y + .04, 6.45), Z), ((-.9, y + .02, 6.52), Z), ((0.2, y + .02, 6.52), Z), ((1.0, y + .02, 6.52), Z)], 10, (.0045, .0075), ["cable_grey", "cable_black", "cable_white", "cable_blue"], .16, .035, .012)
    loom(sc, [((1.58, 1.99, 4.27), X), ((1.60, 2.22, 4.31), X), ((1.85, y + .03, 4.42), Z), ((2.35, y + .03, 4.42), Z), ((2.58, y + .08, 4.42), X), ((2.62, CEIL - .15, 4.42), X), ((2.62, CEIL + .05, 4.42), X)], 14, (.0045, .0075), ["cable_grey", "cable_white", "cable_black"], .16, .06, .010)
    for z, h in ((4.42, .16),): sc.boxa((2.50, CEIL - .03, z - h), (2.74, CEIL + .01, z + h), "zinc", .003, tess=0); sc.plate("TO THE CAB", T(2.62, CEIL - .06, z + .165), .012, "white", screws=False)
    # down into each rack through brush plates
    for x in (-.72, -.10, .52):
        loom(sc, [((x - .42, y + .014, 6.52), Z), ((x - .20, y + .012, 6.52), Z), ((x - .06, 2.33, 6.54), X), ((x, 2.18, 6.56), X), ((x, 2.02, 6.56), X)], 9, (.003, .0055), ["cable_blue", "cable_grey", "cable_blue", "cable_white", "cable_black"], .14, .05, .008)
    loom(sc, [((.2, y + .014, 6.52), Z), ((1.0, y + .014, 6.52), Z), ((1.30, 2.34, 6.55), X), ((1.38, 2.10, 6.60), X), ((1.38, 1.94, 6.62), X)], 3, .0085, ["cable_black", "cable_grey"], .06, .01, .004, 8)
    # radio feeders: thick black coax with yellow bands, through the ceiling to the aerials
    loom(sc, [((.62, 2.02, 6.62), X), ((.62, 2.25, 6.62), X), ((.80, y + .05, 6.56), Z), ((1.4, y + .05, 6.52), Z), ((1.9, y + .08, 6.52), Z), ((2.10, 2.75, 6.52), X), ((2.12, CEIL + .04, 6.52), X)], 5, .0105, black, .16, .012, .003, 10); sc.boxa((1.98, CEIL - .03, 6.38), (2.26, CEIL + .01, 6.66), "zinc", .003, tess=0); sc.plate("AERIALS ON ROOF", T(2.12, CEIL - .06, 6.375) @ RY(180), .010, "white", screws=False)
    # yellow fibre duct
    with sc.at(T(0, 2.60, 6.18)):
        sc.boxa((-1.35, 0, -.05), (.85, .004, .05), "cable_yellow", .001, tess=.3, wear=0); [sc.boxa((-1.35, 0, s_ * .05 - .002), (.85, .05, s_ * .05 + .002), "cable_yellow", .001, tess=.3, wear=0) for s_ in (-1, 1)]
        for x in (-1.1, .6): sc.rod((x, .05, 0), (x, CEIL - 2.60, 0), .004, "zinc", 8, tess=0); sc.boxa((x - .012, .046, -.06), (x + .012, .054, .06), "zinc", .002, tess=0)
    for x in (-.55, .07): loom(sc, [((x - .35, 2.61, 6.18), Z), ((x - .1, 2.62, 6.20), Z), ((x, 2.50, 6.32), X), ((x + .02, 2.25, 6.42), X), ((x + .02, 2.02, 6.44), X)], 4, .0019, ["cable_yellow"], .03, .01, .004, 5)
    for x, z, t in ((-1.3, 4.565, "POWER 400 V"), (1.75, 4.565, "POWER 400 V"), (1.35, 6.375, "DATA AND RADIO")): sc.plate(t, T(x, y + .03, z + .003) @ RY(0 if z < 5 else 180), .012, "yellow" if "V" in t else "blue", screws=False)
    TESS[0] = .11


def small(sc, book):
    """Things on the walls that make it a place where people work."""
    k = dict(tess=0)
    # hook rail on the end wall: high-visibility jacket, hard hat, ear defenders
    with sc.at(T(XP, 1.72, 3.50) @ RY(90)):
        sc.box((.62, .07, .018), "oak", T(0, 0, .009), .004, tess=.1)
        for x in (-.22, 0, .22): sc.tube(smooth([(x, -.005, .018), (x, -.02, .055), (x, .005, .070), (x, .030, .066)], 5), .005, "brass", seg=10, **k); sc.disc(.014, "brass", T(x, 0, .019), .003, 16, **k)
        vest(sc, T(-.22, -.02, .065)); helmet(sc, T(0, .028, .10)); ears(sc, T(.22, -.02, .066))
        for sx in (-1, 1): sc.screw(T(sx * .285, 0, .018), .004)
    # safety card and floor plan
    def card(p):
        p.fill((244, 243, 236)); p.rect(0, 0, p.w, .034, (156, 32, 26)); p.text(p.w / 2, .017, "WHEN THE POWER FAILS", .0165, (246, 240, 230), "b", "mm"); y = .054
        for i, t in enumerate(["Wait 15 seconds. The generator starts by itself.", "No generator? Read its panel. Turn the key to OFF,", "   press Reset, then turn the key to RUN.", "Transfer switch must be at AUTO or GENERATOR.", "Look for a tripped breaker: orange flag.", "   Push it down to OFF first, then up to ON.", "Batteries last about 25 minutes. To stretch them,", "   switch rack B off. The tower still works on A."]):
            if not t.startswith(" "): n = 1 + sum(1 for q in ["Wait", "No gen", "Transfer", "Look", "Batteries"][:["Wait", "No gen", "Transfer", "Look", "Batteries"].index(next(q for q in ["Wait", "No gen", "Transfer", "Look", "Batteries"] if t.startswith(q)))]); p.dot(.018, y, .0088, (156, 32, 26)); p.text(.018, y, str(n), .0105, (246, 240, 230), "b", "mm")
            p.text(.034, y, t.strip(), .0098, (30, 32, 36), "r", "lm"); y += .0195
        p.text(p.w - .012, p.h - .010, "Chief engineer", .0075, (110, 110, 108), "r", "rm")
    sc.print_(.30, .222, card, T(5.55, 1.62, ZV + .0065), "print_gloss", 3600); frame(sc, .30, .222, .012, .010, "alu", T(5.55, 1.62, ZV + .006), .002, .004, .001, back=False, **k)
    # extinguisher for electrical fires and its sign
    with sc.at(T(2.30, 0, 6.72)): co2(sc)
    with sc.at(T(2.30, 0, ZS) @ RY(180)):
        def ext(p): p.fill((176, 30, 24)); c = (244, 240, 232); p.rect(.034, .030, .058, .090, c); p.rect(.041, .020, .051, .032, c); p.line([(.050, .026), (.072, .030), (.074, .060)], c, .004); p.text(p.w / 2, .112, "CO2", .018, c, "b", "mm"); p.text(p.w / 2, .130, "electrical fires", .0098, c, "r", "mm")
        sc.print_(.10, .142, ext, T(0, 1.25, .002), "print", 3200)
    # floor-tile lifter with two suction cups, hung where the electrician left it
    with sc.at(T(-1.62, 1.50, ZS) @ RY(180)):
        sc.tube(smooth([(0, .02, 0), (0, 0, .05), (0, .02, .055)], 4), .005, "steel", seg=8, **k); sc.box((.30, .028, .022), "red", T(0, -.06, .055), .006, 3, **k); sc.tube(smooth([(-.07, -.045, .055), (-.06, .005, .055), (.06, .005, .055), (.07, -.045, .055)], 6), .008, "rubber", seg=10, **k)
        for sx in (-1, 1): sc.lathe([(.018, 0), (.022, .012), (.058, .030), (.062, .034), (.058, .034), (.0, .024)], "rubber", T(sx * .11, -.06, .038) @ RX(-90) @ S(1, -1, 1), 28, tess=0)
    sc.print_(.21, .297, lambda p: (p.fill((246, 246, 240)), [p.line([(.02, .05 + i * .012), (.02 + R.uniform(.09, .165), .05 + i * .012)], (120, 122, 126), .0016) for i in range(16)], p.text(.02, .022, "Monthly checks", .013, (30, 32, 36), "b", "lm"), p.hand(.10, .245, "DEC  OK  T", .014, (30, 60, 140), .0011, 4), p.hand(.10, .268, "BATTERY 2 WARM?", .011, (170, 40, 34), .0010, 7)), T(-1.86, 1.45, ZS - .003) @ RY(180) @ RZ(-1.5), "print", 2600, .006)
    # the lift shaft and the generator room must be plain walls, so nothing here
    for x, y, z, r in ((XG + .0015, 2.62, 4.42, 90),):      # fire-stop round the cables where they go through the wall
        with sc.at(T(x, y - .16, z) @ RY(r)): sc.box((.42, .16, .012), "red", None, .004, tess=0, wear=0); sc.plate("FIRE STOP|do not cut", T(.13, .055, .006), .010, "white", screws=False)
    book.solid(XP - .3, 0, ZV - .1, XP, CEIL, ZN); book.solid(XG - .12, 0, ZN, XG, CEIL, ZS); book.solid(2.14, 0, 6.58, 2.46, .7, ZS)


def vest(sc, m):
    """High-visibility waistcoat on a hook."""
    r = random.Random(2)
    def f(u, v):
        a = (u - .5) * 2; w = .13 + .10 * min(1, v * 2.4); z = .035 + .028 * math.sin(u * 19 + v * 2) * v + .022 * (1 - a * a); return (a * w, -.02 - v * .62 - .05 * abs(a) * (1 - v) * 1.4, z)
    sc.surf(f, 30, 22, "hivis", m, uv="box", tess=0, wear=0); sc.surf(lambda u, v: tuple(c - (.012 if i == 2 else 0) for i, c in enumerate(f(u, v))), 30, 22, "hivis", m, flip=True, uv="box", tess=0, wear=0)
    for v0 in (.52, .74): sc.surf(lambda u, v, v0=v0: tuple(c + (.0016 if i == 2 else 0) for i, c in enumerate(f(u, v0 + v * .085))), 30, 3, "reflective", m, uv="box", tess=0, wear=0)

def helmet(sc, m):
    with sc.at(m @ RX(100)):
        sc.lathe([(.128, 0), (.126, .035), (.112, .075), (.080, .108), (.035, .124), (0, .127)], "white_gloss", S(1, 1, 1.22), 36, tess=0, wear=0); sc.surf(lambda u, v: ((.126 + .045 * v) * math.cos(math.pi * (u - 0)) , -.004 - .010 * v, 1.22 * (.126 + .030 * v) * math.sin(math.pi * u)), 24, 3, "white_gloss", None, thick=.0025, tess=0, wear=0)
        for a in (-24, 0, 24): sc.tube([(math.sin(math.radians(a)) * .5 * .11, .129 - .03 * abs(q) ** 2.2 - .0, q * .125) for q in [i / 6 - 1 for i in range(13)]], .006, "white_gloss", seg=8, tess=0, wear=0)

def ears(sc, m):
    with sc.at(m):
        sc.tube(smooth([(-.075, -.10, .02), (-.085, -.05, .02), (-.05, .012, .02), (0, .026, .02), (.05, .012, .02), (.085, -.05, .02), (.075, -.10, .02)], 5), .006, "plastic_black", seg=10, tess=0)
        for sx in (-1, 1): sc.lathe([(0, .030), (.030, .028), (.042, .016), (.044, 0), (.040, -.008), (.0, -.010)][::-1], "red", T(sx * .072, -.13, .02) @ RZ(-sx * 90) @ S(1.0, 1, 1.0), 26, tess=0, wear=0); sc.cyl(.036, .02, "rubber", T(sx * .054, -.13, .02) @ RZ(90), 24, .006, tess=0)

def co2(sc):
    k = dict(tess=0); sc.lathe([(0, .0), (.050, 0), (.056, .008), (.057, .40), (.045, .46), (.022, .49), (.020, .51)], "red", None, 32, wear=0, **k); sc.cyl(.018, .05, "brass", T(0, .53, 0), 16, .003, **k); sc.box((.018, .010, .13), "plastic_black", T(0, .572, -.03) @ RX(-10), .003, **k); sc.box((.018, .010, .11), "plastic_black", T(0, .548, -.03) @ RX(5), .003, **k)
    sc.tube(smooth([(.02, .53, 0), (.06, .54, 0), (.085, .47, -.01), (.085, .36, -.01), (.082, .28, -.01)], 6), .009, "rubber", seg=10, **k); sc.lathe([(.012, 0), (.020, -.03), (.040, -.16), (.037, -.16), (.010, -.02)][::-1], "rubber", T(.082, .29, -.01), 20, **k)
    sc.surf(lambda u, v: (.0578 * math.sin((u - .5) * 2.2), .13 + v * .17, -.0578 * math.cos((u - .5) * 2.2)), 12, 1, "ivory", None, flip=True, tess=0, wear=0)


# ------------------------------------------------------------------ the generator: engine, alternator and radiator on a base tank. Local x along the shaft (radiator at +x), +z towards the window.
def generator(sc, book):
    k = dict(tess=0); g = "paint_green"; TESS[0] = .12
    sc.group = "generator"
    # base tank and feet stay still
    sc.boxa((-.95, .05, -.42), (.95, .20, .42), "paint_dark", .008); sc.boxa((-.97, .20, -.44), (.97, .212, .44), "paint_dark", .003)
    for x in (-.80, .80):
        for z in (-.36, .36): sc.boxa((x - .07, 0, z - .06), (x + .07, .05, z + .06), "rubber", .006, **k)
    def tank(p): p.fill((232, 184, 34)); p.text(p.w / 2, p.h / 2, "DIESEL 180 L", .032, (24, 24, 26), "b", "mm")
    sc.print_(.30, .06, tank, T(-.55, .125, .4215), "print", 2600); sc.cyl(.028, .05, "brass", T(-.80, .235, .33), 20, .004, **k); sc.cyl(.036, .016, "red", T(-.80, .265, .33), 20, .004, **k)
    # starting batteries on the tank with red and black leads
    for i in (0, 1):
        x = -.30 + i * .20; sc.rbox((.175, .17, .15), .008, "plastic_black", T(x, .30, .345), .004, **k); sc.rbox((.17, .02, .145), .008, "cable_grey", T(x, .392, .345), .003, **k)
        for sx, c in ((-1, "red"), (1, "cable_black")): sc.cyl(.010, .018, "metal_light", T(x + sx * .055, .41, .37), 14, .002, **k); sc.cyl(.014, .012, c, T(x + sx * .055, .417, .37), 14, .003, **k)
    sc.tube(smooth([(-.355, .42, .37), (-.36, .47, .36), (-.22, .50, .32), (.0, .46, .28), (.12, .42, .24)], 7), .008, "red", seg=8, **k); sc.tube(smooth([(-.045, .42, .37), (.02, .46, .36), (.06, .36, .33), (.05, .25, .30)], 7), .008, "cable_black", seg=8, **k); sc.tube(smooth([(-.245, .42, .37), (-.20, .445, .375), (-.155, .42, .37)], 6), .007, "cable_black", seg=8, **k)
    # ---- engine and alternator shake together on rubber mounts
    sc.group = "generator-engine"; book.part("gen_engine", T(0, 0, 0), "shake", {})
    for x in (-.62, .42):
        for z in (-.27, .27): sc.cyl(.042, .055, "rubber", T(x, .24, z), 20, .008, **k); sc.boxa((x - .07, .267, z - .05), (x + .07, .280, z + .05), g, .003, **k); sc.hexbolt(T(x, .280, z) @ RX(-90), .009)
    sc.boxa((-.72, .28, -.31), (.60, .335, -.24), g, .006, **k); sc.boxa((-.72, .28, .24), (.60, .335, .31), g, .006, **k)
    # alternator
    sc.cyl(.245, .50, g, T(-.52, .60, 0) @ RZ(90), 44, .016); sc.cyl(.225, .09, g, T(-.80, .60, 0) @ RZ(90), 44, .03, **k); sc.cyl(.262, .035, g, T(-.26, .60, 0) @ RZ(90), 44, .008, **k)
    for i in range(22):
        a = 2 * math.pi * i / 22
        with sc.at(T(-.52, .60, 0) @ RX(math.degrees(a))): sc.boxa((-.21, .240, -.007), (.21, .262, .007), g, .004, **k)
    for i in range(16):
        a = 2 * math.pi * i / 16
        with sc.at(T(-.847, .60, 0) @ RX(math.degrees(a))): sc.boxa((-.001, .07, -.012), (.0006, .19, .012), "slot", .004, **k)
    sc.rbox((.36, .20, .26), .014, g, T(-.52, .935, 0), .008); sc.rbox((.33, .17, .006), .008, "paint_dark", T(-.52, .935, .132), .002, **k); [sc.hexbolt(T(-.52 + sx * .15, .935 + sy * .07, .135), .005) for sx in (-1, 1) for sy in (-1, 1)]; sc.warning(T(-.55, .935, .1360), .085, None)
    # engine block, sump, head, rocker cover
    sc.prism([(-.23, .34), (.50, .34), (.50, .42), (.53, .46), (.53, .80), (-.23, .80), (-.25, .76), (-.25, .40)], .34, "paint_green", None, .012); sc.prism([(-.18, .235), (.44, .235), (.49, .345), (-.21, .345)], .27, "paint_dark", None, .012, **k)
    for x in (-.10, .06, .22, .38): sc.cyl(.032, .012, "metal_light", T(x, .60, .176) @ RX(90), 20, .003, **k); sc.boxa((x - .078, .44, .170), (x - .066, .76, .182), g, .004, **k)
    sc.boxa((-.23, .80, -.16), (.51, .89, .14), g, .010); sc.prism(rrect(.70, .10, .03, 4), .20, "metal_dark", T(.14, .945, -.01), .014, 3); [sc.hexbolt(T(-.16 + i * .15, .995, -.01) @ RX(-90), .008) for i in range(5)]; sc.cyl(.034, .03, "yellow", T(.40, 1.005, -.03), 20, .006, **k)
    sc.print_(.22, .034, lambda p: (p.fill((44, 46, 50)), p.text(p.w / 2, p.h / 2, "HALDEN MARINE D44", .019, (214, 210, 200), "b", "mm")), T(.06, .945, .0915), "print", 2600)
    # inlet manifold with four runners, air filter on top
    sc.tube([(-.18, .845, .235), (.46, .845, .235)], .040, "metal_light", seg=20, **k); [sc.cyl(.040, .02, "metal_light", T(x, .845, .235) @ RZ(90), 20, .008, **k) for x in (-.18, .46)]
    for x in (-.12, .06, .24, .42): sc.tube(smooth([(x, .845, .235), (x, .845, .18), (x, .845, .13)], 3), .026, "metal_light", seg=14, **k); sc.boxa((x - .042, .815, .138), (x + .042, .875, .152), "metal_light", .003, **k); [sc.hexbolt(T(x + s_ * .034, .845, .152), .0048) for s_ in (-1, 1)]
    sc.cyl(.105, .28, "plastic_black", T(.20, 1.19, .13) @ RZ(90), 36, .014, **k); sc.cyl(.107, .014, "metal_light", T(.28, 1.19, .13) @ RZ(90), 36, .003, **k); sc.cyl(.05, .06, "plastic_black", T(.37, 1.19, .13) @ RZ(90), 24, .01, **k); sc.tube(smooth([(.05, 1.19, .13), (-.06, 1.19, .14), (-.10, 1.08, .19), (-.10, .94, .235), (-.10, .87, .235)], 7), .034, "rubber", seg=16, **k); [sc.boxa((x - .012, 1.0, .08), (x + .012, 1.10, .16), "metal_dark", .003, **k) for x in (.12, .30)]; [sc.cyl(.0365, .012, "steel", T(-.10, y_, .230) , 18, .002, **k) for y_ in (.905,)]
    # injector pipes
    for i, x in enumerate((-.12, .06, .24, .42)): sc.tube(smooth([(.02 + i * .035, .70, .215), (.02 + i * .035, .78, .235), (x, .80, .19), (x, .905, .12), (x, .915, .08)], 5), .0032, "steel", seg=6, **k)
    sc.rbox((.20, .11, .07), .010, "metal_dark", T(.07, .655, .215), .006, **k); sc.cyl(.030, .05, "metal_light", T(.20, .655, .215) @ RZ(90), 20, .005, **k)
    # filters, dipstick, starter motor, turbo and exhaust on the far side seen over the top
    for x, c in ((-.14, "cable_white"), (-.03, "cable_white")): sc.cyl(.042, .14, c, T(x, .47, .235), 28, .010, wear=0, **k); sc.cyl(.030, .03, "metal_dark", T(x, .555, .228), 20, .004, **k); sc.print_(.05, .05, lambda p: (p.fill((222, 222, 216)), p.rect(0, .012, p.w, .022, (30, 90, 150)), p.text(p.w / 2, .036, "OIL", .012, (40, 42, 46), "b", "mm")), T(x, .47, .2775), "print", 2400)
    sc.tube(smooth([(.33, .40, .18), (.33, .52, .21), (.34, .72, .215)], 5), .005, "steel", seg=8, **k); sc.tube([(.34 + .016 * math.cos(a), .738 + .016 * math.sin(a), .215) for a in [i * math.pi / 8 for i in range(17)]], .004, "yellow", seg=8, **k)
    sc.cyl(.052, .19, "metal_dark", T(-.16, .42, -.24) @ RZ(90), 24, .008, **k)
    sc.tube([(-.16, .85, -.235), (.44, .85, -.235)], .034, "rust", seg=16, **k); sc.lathe([(.03, -.05), (.085, -.04), (.095, 0), (.085, .035), (.04, .05)], "metal_light", T(-.18, .93, -.28) @ RZ(90), 28, **k)
    # front: belt drive
    for y_, z_, r_ in ((.44, 0, .085), (.72, .0, .06), (.66, .20, .035)): sc.lathe([(0, -.012), (r_ * .8, -.012), (r_, -.010), (r_ * .93, 0), (r_, .010), (r_ * .8, .012), (0, .012)], "metal_dark", T(.565, y_, z_) @ RZ(-90), 30, **k)
    for a, b, r1, r2 in (((.44, 0), (.72, 0), .083, .058), ((.72, 0), (.66, .20), .058, .034), ((.66, .20), (.44, 0), .034, .083)):
        A, B = Vector((0, a[0], a[1])), Vector((0, b[0], b[1])); d = (B - A).normalized(); n = Vector((0, d.z, -d.y)); n = n if n.dot(A - Vector((0, .60, .07))) > 0 else -n; beam(sc, tuple(A + n * r1 + Vector((.565, 0, 0))), tuple(B + n * r2 + Vector((.565, 0, 0))), .014, .006, "rubber", (1, 0, 0), .001, tess=0)
    # radiator in its frame, header tank, hoses
    for z in (-.36, .36): sc.boxa((.70, .22, z - .03), (.90, 1.24, z + .03), g, .006)
    sc.boxa((.70, 1.18, -.38), (.90, 1.28, .38), g, .012); sc.boxa((.70, .22, -.36), (.90, .30, .36), g, .006); sc.boxa((.765, .30, -.33), (.835, 1.18, .33), "metal_dark", .002, **k)
    for i in range(30): sc.boxa((.760, .315 + i * .0287, -.33), (.840, .318 + i * .0287, .33), "metal_light", 0, wear=0, **k)
    sc.cyl(.034, .03, "brass", T(.80, 1.295, .10), 20, .005, **k); sc.tube(smooth([(.72, 1.14, -.12), (.64, 1.14, -.12), (.56, 1.05, -.08), (.50, .95, -.05), (.46, .93, -.05)], 6), .030, "rubber", seg=16, **k); sc.tube(smooth([(.72, .36, .22), (.64, .36, .22), (.58, .42, .17), (.52, .46, .14)], 6), .030, "rubber", seg=16, **k)
    # wire guard round the fan
    for i in range(6): r_ = .10 + i * .045; sc.tube([(.612, .74 + r_ * math.cos(a), r_ * math.sin(a)) for a in [2 * math.pi * j / 36 for j in range(36)]], .0022, "steel", seg=5, closed=True, **k)
    for i in range(8): a = i * math.pi / 4; sc.rod((.612, .74 + .05 * math.cos(a), .05 * math.sin(a)), (.612, .74 + .335 * math.cos(a), .335 * math.sin(a)), .0026, "steel", 6, **k)
    sc.warning(T(.80, .60, .3905), .075, None); sc.plate("STARTS BY ITSELF|keep clear", T(.80, .47, .3905), .014, "yellow", screws=False)
    # data plate
    sc.print_(.11, .075, lambda p: (p.fill((198, 200, 200)), p.rect(.002, .002, p.w - .002, p.h - .002, None, (60, 62, 66), .0008), p.text(p.w / 2, .012, "GENERATOR SET", .0085, (30, 32, 36), "b", "mm"), [p.text(.008, .026 + i * .0115, a, .0068, (40, 42, 46), "r", "lm") or p.text(p.w - .008, .026 + i * .0115, b, .0068, (40, 42, 46), "mb", "rm") for i, (a, b) in enumerate((("Power", "100 kVA / 80 kW"), ("Voltage", "400 / 230 V"), ("Speed", "1500 rpm"), ("Built", "2019")))]), T(-.36, .935, .1362), "print_gloss", 3600)
    # ---- fan
    sc.group = "generator-fan"; mf = T(.655, .74, 0) @ RY(90); book.frames[sc.group] = sc.M() @ mf; book.part("gen_fan", mf, "fan", {"circuit": "gen", "speed": 22.0})
    for i in range(7):
        a = 2 * math.pi * i / 7
        with sc.at(T(.655, .74, 0) @ RX(math.degrees(a))): sc.surf(lambda u, v: ((v - .5) * .045 * (1 - .2 * u) + .004 * math.sin(v * 3), .055 + u * .255, (v - .5) * (.085 + .045 * u)), 6, 5, "yellow", None, thick=.004, uv="box", tess=0, wear=0)
    sc.cyl(.062, .06, "metal_dark", T(.655, .74, 0) @ RZ(90), 28, .008, **k)
    # ---- exhaust, fuel and cables belong to the room, so they stand still
    sc.group = "generator"
    sc.tube(smooth([(-.18, .98, -.28), (-.18, 1.25, -.28), (-.18, 1.62, -.28), (-.18, 2.0, -.28)], 5), .058, "foil", seg=22, uv="box", **k); [sc.cyl(.0605, .012, "steel", T(-.18, y_, -.28), 22, .002, **k) for y_ in (1.12, 1.45, 1.78)]
    sc.tube(smooth([(-.18, 1.98, -.28), (-.18, 2.28, -.28), (-.10, 2.46, -.28), (.10, 2.50, -.28)], 7), .058, "foil", seg=22, **k); sc.cyl(.155, .95, "foil", T(.52, 2.50, -.28) @ RZ(90), 36, .03); [sc.cyl(.158, .016, "steel", T(x, 2.50, -.28) @ RZ(90), 36, .003, **k) for x in (.12, .52, .92)]; [sc.rod((x, 2.50, -.28 + s_ * .165), (x, CEIL, -.28 + s_ * .165), .006, "zinc", 8, **k) for x in (.20, .84) for s_ in (-1, 1)]
    sc.tube(smooth([(-.80, .13, -.43), (-.95, .13, -.50), (-1.05, .30, -.50)], 5), .008, "copper", seg=8, **k)
    loom(sc, [((-.52, 1.03, 0), (0, 0, 1)), ((-.52, 1.30, .02), (0, 0, 1)), ((-.40, 1.75, .30), (1, 0, 0)), ((.30, 2.28, .62), (1, 0, 0)), ((.80, 2.43, .80), (1, 0, 0)), ((.80, 2.43, 1.0), (1, 0, 0))], 4, .0145, ["cable_orange", "cable_orange", "cable_orange", "cable_green"], .10, .01, .002, 10)
    TESS[0] = .11
