"""What fills the cab of the big tower: the raised deck with the owner's desk and the live airport table, the oak ceiling, hanging screens,
lounge, briefing corner, museum case and all the lived-in things. Called by tools/make_tower.py inside the cab frame (y = 0 is the cab floor,
x east, z south). It uses the same modelling kit, material names and light bake as the rest of the tower."""
import math, random
from make_tower_lib import *
from make_interior_tex import RECT2, A2W, A2H

R = random.Random(21)
PLAT = (-3.10, 3.10, -3.35, 1.60, 1.25); PH = .17                   # deck: x0, x1, z0, z1, corner cut, height
TABLE = (0.0, -1.95); DESK_Z = .16
RIB0, RIB1, YS = 3.02, 5.58, 3.56                                   # oak ceiling between these distances, at this height
P = None; OUT = None; panel = collide = spot = pic = None


def setup(ns):
    global P, OUT, panel, collide, spot, pic
    P, OUT, panel, collide, spot, pic = ns["props"], ns["OUT"], ns["panel"], ns["collide"], ns["spot"], ns["pic"]


def uv2(n): x, y, w, h = RECT2[n]; return ((x + 1) / A2W, (y + 1) / A2H, (x + w - 1) / A2W, (y + h - 1) / A2H)
def pic2(sc, n, w, m, curl=0.0, mat="print2"): x, y, pw, ph = RECT2[n]; sc.decal(w, w * ph / pw, uv2(n), mat, m, curl)


# ------------------------------------------------------------------ small geometry helpers
def cut(poly, a, b):
    """Keeps the part of a convex polygon on the left of a -> b."""
    s = lambda p: (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]); out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        sp, sq = s(p), s(q)
        if sp >= 0: out.append(p)
        if (sp >= 0) != (sq >= 0): t = sp / (sp - sq); out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out

def deck(o=0.0):
    """Outline of the deck as (x, -z), counter-clockwise, grown by o."""
    x0, x1, z0, z1, c = PLAT; x0 -= o; x1 += o; z0 -= o; z1 += o; c += o * .5858
    q = [(x0 + c, z1), (x1 - c, z1), (x1, z1 - c), (x1, z0 + c), (x1 - c, z0), (x0 + c, z0), (x0, z0 + c), (x0, z1 - c)]
    return [(x, -z) for x, z in q]

def flat(sc, poly, y0, y1, mat, bevel=0.0, **k):
    """Horizontal slab from a polygon of (x, -z)."""
    sc.prism(poly, y1 - y0, mat, T(0, (y0 + y1) / 2, 0) @ RX(-90), bevel, **k)

def wood(sc, poly, y0, y1, mat="oak", bevel=.0015, **k):
    """A board with its own piece of the grain: the picture of the wood is moved for every board."""
    ox, oz = R.uniform(0, 3), R.uniform(0, 3); sc.prism([(x + ox, z + oz) for x, z in poly], y1 - y0, mat, T(-ox, (y0 + y1) / 2, oz) @ RX(-90), bevel, 1, **k)

def slat(sc, size, mat, m, bevel=.002, **k):
    """Box with its long side on x and a random piece of the grain."""
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0); o = Vector((R.uniform(0, 3), R.uniform(0, 3), R.uniform(0, 3)))
    for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect='EDGES', clamp_overlap=True)
    for v in bm.verts: v.co += o
    sc.emit(bm, mat, m @ Matrix.Translation(-o), **k)

def strip(sc, a, b, w, m_down=True, power=6.0, mat="lamp_glow", chan="b"):
    """Light strip from a to b that shines down, with its light for the bake."""
    a, b = Vector(a), Vector(b); d = b - a; L = d.length; yaw = math.degrees(math.atan2(-d.z, d.x)); c = (a + b) / 2
    sc.box((L, .004, w), mat, T(*c) @ RY(yaw), 0, tess=0); p = sc.M() @ Vector((c.x, c.y - .006, c.z)); x = (sc.M().to_3x3() @ d.normalized())
    OUT["STRIPS"].append([chan, tuple(p), tuple(x), (0, -1, 0), L, w, power])


# ------------------------------------------------------------------ ceiling
def ceiling(sc):
    C = 3.72; ns = TESS[0]; TESS[0] = .3
    # soffit above the desks with downlights and long air slots, then a step up to the oak
    sc.ring([(7.62, 3.60), (5.66, 3.60)], ALL8, "soffit", tess=.25); sc.ring([(5.66, 3.60), (5.62, 3.602), (5.62, 3.72)], ALL8, "soffit", tess=.3)
    octa(sc, 3.06, C, "sky_ceiling", False, tess=0); sc.ring([(5.7, C), (3.05, C)], ALL8, "metal_dark", tess=.4); sc.ring([(3.06, C), (3.06, C - .10), (3.00, C - .10), (3.00, C)], ALL8, "oak_dark", tess=.4)
    OUT["SKYLIGHT"] = [list(sc.M() @ Vector((0, C - .03, 0))), 2.9, 30.0]
    for h in ALL8:
        with sc.at(face(h)):
            for t in (-1.25, 1.25): P.downlight(sc, t, 3.60, -6.25); q = sc.M() @ Vector((t, 3.58, -6.25)); OUT["DOWNLIGHTS"].append([round(v, 3) for v in q])
            sc.boxa((-1.0, 3.592, -7.02), (1.0, 3.604, -6.96), "metal_dark", .002, tess=0); [sc.boxa((-.985, 3.5895, -7.012 + .017 * i), (.985, 3.593, -7.004 + .017 * i), "alu", 0, tess=0) for i in range(3)]
            # concentric oak slats between two rims; a warm light line hides behind the outer one
            d = RIB0 + .10
            while d < RIB1 - .06:
                hl = d * T225 - .055; slat(sc, (hl * 2, .070, .030), "oak", T(0, YS, -d), .002, tess=.42); d += .118
            slat(sc, (2 * RIB1 * T225 - .02, .11, .045), "oak", T(0, YS + .005, -RIB1), .003, tess=.42); slat(sc, (2 * RIB0 * T225 - .02, .11, .045), "oak", T(0, YS + .005, -RIB0), .003, tess=.42)
            L = 2 * RIB1 * T225 - .3; sc.boxa((-L / 2, 3.655, -5.655), (L / 2, 3.662, -5.625), "downlight", 0, tess=0)
            q = sc.M() @ Vector((0, 3.65, -5.62)); x = sc.M().to_3x3() @ Vector((1, 0, 0)); n = sc.M().to_3x3() @ Vector((0, .35, .94)); OUT["STRIPS"].append(["g", tuple(q), tuple(x), tuple(n), L, .03, 16.0])
    for i in range(8):      # ribs on the corners
        a = math.radians(22.5 + 45 * i); k = 1 / math.cos(math.radians(22.5)); c, s = math.cos(a), math.sin(a)
        beam(sc, (RIB0 * k * c, YS + .005, RIB0 * k * s), (RIB1 * k * c, YS + .005, RIB1 * k * s), .055, .11, "oak", bevel=.003, tess=.4)
    # night sky over the middle: tiny fibre lights, a few real constellations among them
    stars = [(R.uniform(-2.7, 2.7), R.uniform(-2.7, 2.7), R.choice((.0035, .0045, .006))) for _ in range(130)]
    dip = [(-1.6, -1.2), (-1.25, -1.35), (-1.0, -1.25), (-.72, -1.22), (-.62, -.98), (-.25, -1.0), (-.22, -1.33)]; ori = [(1.0, .5), (1.6, .42), (1.22, .95), (1.34, .93), (1.46, .91), (1.08, 1.5), (1.72, 1.42)]
    for x, z, r in stars + [(x, z, .009) for x, z in dip + ori]:
        if max(abs(x), abs(z), (abs(x) + abs(z)) / 1.4142) < 2.85: sc.cyl(r, .003, "star", T(x, C - .0015, z), 8, tess=0)
    # the light ring over the table: a rounded rectangle, black outside, glowing underneath
    y = 2.78; W, D, r = 2.5, 1.5, .55; pts = rrect(W, D, r, 10); n = len(pts)
    with sc.at(T(TABLE[0], y, TABLE[1])):
        prof = [(-.030, 0), (-.030, .062), (.030, .062), (.030, 0)]; bm = bmesh.new(); rings = []
        for i, p in enumerate(pts):
            a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % n]); t = (b - a).normalized(); o = Vector((t.y, -t.x)); rings.append([bm.verts.new((p[0] + o.x * u, v, p[1] + o.y * u)) for u, v in prof])
        for i in range(n):
            a, b = rings[i], rings[(i + 1) % n]
            for j in range(4): q = (j + 1) % 4; bm.faces.new([a[j], b[j], b[q], a[q]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); sc.emit(bm, "metal_dark", tess=0)
        bm = bmesh.new(); rings = []
        for i, p in enumerate(pts):
            a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % n]); t = (b - a).normalized(); o = Vector((t.y, -t.x)); rings.append([bm.verts.new((p[0] + o.x * u, -.002, p[1] + o.y * u)) for u in (-.022, .022)])
        for i in range(n): a, b = rings[i], rings[(i + 1) % n]; bm.faces.new([a[0], a[1], b[1], b[0]])
        bm.normal_update()
        if sum(f.normal.y for f in bm.faces) > 0: bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        sc.emit(bm, "lamp_glow", tess=0)
        for sx in (-1, 1):
            for sz in (-1, 1): sc.rod((sx * .95, .06, sz * D / 2), (sx * .95, 3.72 - y, sz * D / 2), .0022, "steel", 6, tess=0); sc.cyl(.02, .012, "metal_dark", T(sx * .95, .066, sz * D / 2), 14, .002, tess=0)
        for a, b in (((-W / 2 + .3, 0, -D / 2), (W / 2 - .3, 0, -D / 2)), ((-W / 2 + .3, 0, D / 2), (W / 2 - .3, 0, D / 2)), ((-W / 2, 0, -D / 2 + .3), (-W / 2, 0, D / 2 - .3)), ((W / 2, 0, -D / 2 + .3), (W / 2, 0, D / 2 - .3))):
            a, b = Vector(a), Vector(b); c = sc.M() @ ((a + b) / 2 + Vector((0, -.006, 0))); x = (b - a).normalized(); OUT["STRIPS"].append(["b", tuple(c), tuple(x), (0, -1, 0), (b - a).length, .04, 11.0])
    for x, z in ((2.1, 2.1), (-2.1, 1.9), (0, -2.75)): P.speaker(sc, x, C, z)
    TESS[0] = ns

ALL8 = [0, 45, 90, 135, 180, 225, 270, 315]


# ------------------------------------------------------------------ the deck
def platform(sc):
    TESS[0] = .22; CABY = sc.M().translation.y
    flat(sc, deck(-.055), .0, PH - .035, "metal_dark", tess=.3)
    edge, inner = deck(), deck(-.13)
    for i in range(8):      # mitred edge boards with a brass line, light underneath
        j = (i + 1) % 8; wood(sc, [edge[i], edge[j], inner[j], inner[i]], PH - .035, PH, "oak_dark", .003, tess=.3)
        a, b = deck(-.135), deck(-.143); flat(sc, [a[i], a[j], b[j], b[i]], PH - .02, PH + .0006, "brass", tess=0)
        q = deck(-.030); a, b = Vector((q[i][0], PH - .040, -q[i][1])), Vector((q[j][0], PH - .040, -q[j][1])); u = (b - a).normalized() * .05; strip(sc, a + u, b - u, .012, power=2.6 * (b - a).length)
    field = deck(-.146); w = .148; z = -PLAT[3] - .1; row = 0
    while z < -PLAT[2] + .1:                                          # planks along x
        x = PLAT[0] - R.uniform(0, 1.4)
        while x < PLAT[1]:
            L = R.uniform(1.1, 2.1); q = [(x + .0008, z + .0008), (x + L - .0008, z + .0008), (x + L - .0008, z + w - .0008), (x + .0008, z + w - .0008)]
            for k in range(8): q = cut(q, field[k], field[(k + 1) % 8]) if q else q
            area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(q, q[1:] + q[:1]))) / 2 if len(q) > 2 else 0
            if area > .002: wood(sc, q, PH - .02, PH - R.uniform(0, .0006), R.choice(("oak", "oak", "oak_mid")), .0012, tess=.24)
            x += L
        z += w; row += 1
    lo, hi = deck(.30), deck(0); OUT["HULLS"].append([[round(x, 4), CABY + y, round(-z, 4)] for q, y in ((lo, 0.0), (hi, PH)) for x, z in q] + [[round(x, 4), CABY - .2, round(-z, 4)] for x, z in lo])


def table(sc):
    """The live airport: a 2 m touch table that shows every runway, taxiway and aircraft as it is right now."""
    x, z = TABLE; H = .90; TESS[0] = .12
    with sc.at(T(x, PH, z)):
        W, D = 2.34, 1.40; A = 7.0
        sc.rbox((1.72, .82, .06), .10, "rubber", T(0, .03, 0) @ RX(-90), .006, tess=.2)
        n = 60; hw, hd, r = .82, .37, .16; path = rrect(hw * 2, hd * 2, r, 8)      # pedestal clad in upright slats
        sc.rbox((hw * 2 - .02, hd * 2 - .02, H - .12), r, "metal_dark", T(0, .06 + (H - .12) / 2, 0) @ RX(-90), 0, tess=.16)
        per = [Vector((*p, 0)) for p in path]; seg = [(per[i], per[(i + 1) % len(per)]) for i in range(len(per))]; tot = sum((b - a).length for a, b in seg); step = tot / 132; at = 0.0; acc = 0.0
        for a, b in seg:
            L = (b - a).length
            while acc < L - 1e-6: p = a + (b - a) * (acc / L); t = (b - a).normalized(); slat(sc, (H - .125, .030, .020), "oak", T(p.x, .06 + (H - .125) / 2, p.y) @ RY(-math.degrees(math.atan2(t.y, t.x))) @ RZ(90) , .002, tess=.2); acc += step
            acc -= L
        with sc.at(T(0, H, 0) @ RX(A)):
            sc.rbox((W, D, .05), .16, "oak", T(0, 0, 0) @ RX(-90), .008, 3, 8, tess=.12); sc.rbox((W - .07, D - .07, .006), .13, "laminate", T(0, .0265, 0) @ RX(-90), .002, 2, 8, tess=.12)
            for w_, d_, o in ((W - .068, D - .068, .0),): sc.tube([(px, .0275, pz) for px, pz in rrect(w_, d_, .131, 8)], .0022, "brass", seg=6, closed=True, tess=0)
            panel("table", T(0, .0335, -.02) @ RX(-90), .010, .02)
            pic2(sc, "tbl", .30, T(0, .0305, .625) @ RX(-90))
            for sx in (-1, 1): sc.tube([(sx * (W / 2 - .02), -.045, -D / 2 + .25), (sx * (W / 2 - .02), -.045, D / 2 - .25)], .006, "lamp_glow", seg=6, tess=0)
            P.mug(sc, T(1.085, .0295, .30) , "marker_blue", 210); P.pen(sc, T(-1.08, .0295, .1) @ RY(80), "red")
            collide((-W / 2, -.05, -D / 2), (W / 2, .03, D / 2))
        for sx, sz, L, ax in ((0, .62, 1.9, 0), (0, -.62, 1.9, 0)): strip(sc, (-L / 2, H - .055 + (-.075 if sz > 0 else .075), sz), (L / 2, H - .055 + (-.075 if sz > 0 else .075), sz), .010, power=3.5)
        collide((-hw, 0, -hd), (hw, H, hd))


def owner_desk(sc):
    """The boss's place: from here the whole room and both runways are in view."""
    TESS[0] = .12; H = .745
    with sc.at(T(0, PH, DESK_Z)):
        # one curved oak top: north edge bulges out, south edge hugs the chair
        top = []; N_ = 28
        for i in range(N_ + 1): t = i / N_ * 2 - 1; top.append((1.50 * t, .40 - .30 * t * t))           # (x, -z): north edge
        for i in range(N_ + 1): t = 1 - i / N_ * 2; top.append((1.42 * t, -.34 - .30 * t * t + .02))      # south edge
        flat(sc, top, H - .034, H, "oak", .006, tess=.12); flat(sc, [(x * .985, y * .97) for x, y in top], H - .046, H - .034, "metal_dark", tess=.3)
        flat(sc, [(-.36, -.31), (.36, -.31), (.36, .02), (-.36, .02)], H - .001, H + .0025, "leather_green", .001, tess=0)
        # slatted front that hides the backs of the monitors
        n = 74
        for i in range(n + 1):
            t = i / n * 2 - 1; px, pz = 1.49 * t, -(.415 - .30 * t * t); slope_ = math.degrees(math.atan2(.60 * t, 1.49)); slat(sc, (1.06, .030, .018), "oak", T(px, .53 + .02, pz) @ RY(-slope_) @ RZ(90), .002, tess=.2)
        for y_ in (.10, .98):
            pts = [(1.49 * (i / 30 * 2 - 1), y_, -(.398 - .30 * (i / 30 * 2 - 1) ** 2)) for i in range(31)]; sc.tube(pts, .010, "metal_dark", seg=6, tess=0)
        cap = [(1.505 * (i / 24 * 2 - 1), .435 - .30 * (i / 24 * 2 - 1) ** 2) for i in range(25)]; cap += [(x, y - .062) for x, y in cap[::-1]]; flat(sc, cap, 1.085, 1.110, "oak", .004, tess=.14)
        for sx in (-1, 1):      # drawer blocks
            with sc.at(T(sx * 1.08, 0, .28) @ RY(-sx * 18)):
                sc.boxa((-.23, .03, -.26), (.23, H - .046, .24), "metal_dark", .004); [slat(sc, (H - .09, .066, .016), "oak", T(s_ * .238, .02 + (H - .06) / 2, -.215 + .0725 * q) @ RY(90) @ RZ(90), .002, tess=.15) for s_ in (-1, 1) for q in range(7)]; [slat(sc, (H - .09, .066, .016), "oak", T(-.19 + .0762 * q, .02 + (H - .06) / 2, -.268) @ RZ(90), .002, tess=.15) for q in range(6)]; sc.boxa((-.22, 0, -.25), (.22, .03, .23), "rubber", 0, tess=0)
                for k, (a, b) in enumerate(((.05, .30), (.31, .50), (.51, .69))): slat(sc, (.444, b - a, .016), "oak", T(0, (a + b) / 2, .248), .002, tess=.14); sc.rod((-.07, (a + b) / 2 + .03, .268), (.07, (a + b) / 2 + .03, .268), .005, "brass", 8, tess=0); [sc.rod((s * .06, (a + b) / 2 + .03, .254), (s * .06, (a + b) / 2 + .03, .268), .003, "brass", 6, tess=0) for s in (-1, 1)]
                collide((-.24, 0, -.27), (.24, H, .26))
        collide((-1.0, .3, -.42), (1.0, H - .012, .32)); collide((-1.5, 0, -.42), (1.5, 1.05, -.20))     # the flat top stays free for the hand: microphone, light buttons
        # three monitors, low enough to look over
        for id, px, pz, yaw in (("boss_sys", -.80, -.10, 20), ("boss_staff", 0, -.19, 0), ("boss_cctv", .80, -.10, -20)):
            with sc.at(T(px, H, pz) @ RY(yaw)):
                panel(id, T(0, .235, 0) @ RX(-9), .010, .018, housing=.022); sc.rod((0, .02, -.06), (0, .22, -.05), .014, "metal_dark", 14, tess=0); sc.rbox((.24, .17, .010), .03, "metal_dark", T(0, .005, -.04) @ RX(-90), .003, tess=0)
        # banker's lamp
        with sc.at(T(-1.21, H, .20) @ RY(35)):
            sc.lathe([(0, 0), (.082, 0), (.085, .006), (.080, .016), (.045, .024), (.014, .032), (.009, .06), (.013, .075), (.008, .09), (.008, .30), (0, .30)], "brass", None, 40, tess=0)
            pr = [(.075 * math.cos(math.radians(a)), .30 + .062 * math.sin(math.radians(a))) for a in range(-8, 189, 12)]
            sc.surf(lambda u, v: (.27 * (v - .5), pr[round(u * 16)][1], pr[round(u * 16)][0]), 16, 6, "glass_green", None, .004, tess=0, smooth=60)
            sc.cyl(.010, .20, "lamp_glow", T(0, .318, 0) @ RZ(90), 14, tess=0); sc.rod((-.02, .30, 0), (.02, .30, 0), .012, "brass", 12, tess=0); [sc.lathe([(0, -.012), (.011, -.004), (.011, .006), (0, .013)], "brass", T(s * .142, .315, 0) @ RZ(90), 14, tess=0) for s in (-1, 1)]
            sc.tube([(.02, .30, .03), (.02, .24, .03)], .0012, "brass", seg=5, tess=0); sc.lathe([(0, 0), (.004, .003), (.003, .012), (0, .014)], "brass", T(.02, .226, .03), 10, tess=0); q = sc.M() @ Vector((0, .27, 0)); OUT["SHADES"].append([round(v, 4) for v in q] + [2.6])
        # the things on it
        pic2(sc, "nameplate", .26, T(0, 1.040, -.4235) @ RY(180)); sc.box((.28, .068, .006), "brass", T(0, 1.040, -.4195), .002, tess=0)
        P.keyboard(sc, T(-.02, H + .0025, .075)); P.trackball(sc, T(.32, H + .0025, .08)); P.phone(sc, T(.98, H, .27) @ RY(-24)); P.mug(sc, T(-.52, H, .06), "terracotta", 40)
        sc.cyl(.052, .004, "cork", T(-.52, H + .002, .06), 28, .001, tess=0); P.photo_stand(sc, T(1.30, H, .10) @ RY(-42), "photo", .13)
        with sc.at(T(-1.02, H, .36) @ RY(22)): sc.box((.215, .012, .30), "leather_tan", T(0, .006, 0), .003, tess=0); P.pad(sc, T(.006, .012, 0) @ RY(1), "paper", .196); P.pen(sc, T(.03, .019, .02) @ RY(58))
        with sc.at(T(.62, H, .20)): sc.lathe([(0, .004), (.034, 0), (.037, .004), (.037, .098), (.034, .098), (.032, .01), (0, .01)], "leather_tan", None, 26, tess=0); [sc.rod((R.uniform(-.012, .012), .02, R.uniform(-.012, .012)), (R.uniform(-.026, .026), R.uniform(.135, .16), R.uniform(-.026, .026)), .0038, R.choice(("plastic_black", "marker_blue", "red", "strip_amber", "steel")), 8, tess=0) for _ in range(7)]
        with sc.at(T(1.28, H, .42) @ RY(-30)): sc.box((.12, .010, .085), "oak_dark", T(0, .005, 0), .003, tess=0); P.model_plane(sc, T(0, .008, 0) @ RY(20) @ S(.8))
        with sc.at(T(-1.36, H, .03) @ RY(30)): sc.lathe([(0, 0), (.040, 0), (.052, .075), (.048, .078), (.040, .070), (0, .070)], "terracotta", None, 26, tess=0); succulent(sc, T(0, .070, 0), .055)
        # call everybody: gooseneck microphone with its button; the light scenes sit in a small brass plate
        with sc.at(T(.42, H, -.06) @ RY(-10)):
            sc.rbox((.10, .13, .030), .018, "metal_dark", T(0, .015, 0) @ RX(-86), .005, 3, tess=0); sc.tube(smooth([(0, .03, -.045), (0, .14, -.05), (0, .23, -.01), (0, .27, .06)], 7), .0045, "metal_dark", seg=8, tess=0); sc.lathe([(0, 0), (.009, .004), (.010, .03), (.006, .042), (0, .044)], "leather", T(0, .268, .055) @ RX(68), 14, tess=0); spot("pa_button", T(0, .0315, .025) @ RX(-86))
        with sc.at(T(.40, H + .001, .235) @ RY(-4)): sc.box((.235, .006, .072), "brass", T(0, .003, 0), .002, tess=0); pic2(sc, "scenes", .225, T(0, .0064, 0) @ RX(-90)); spot("scenes", T(0, .0066, -.006) @ RX(-90))
    OUT["CHAIRS"].append(["BOSS", g3w(sc, T(.34, PH, DESK_Z + .92) @ RY(24)), g3w(sc, T(0, PH, DESK_Z + .66))])


def g3w(sc, m):
    m = sc.M() @ m; return [round(v, 4) for v in (*m.translation, *m.to_3x3().transposed()[0], *m.to_3x3().transposed()[1], *m.to_3x3().transposed()[2])]


def succulent(sc, m, s):
    for k in range(3):
        n = 9 - k * 2
        for i in range(n):
            a = 360 / n * i + k * 17; sc.lathe([(0, 0), (s * .22, s * .25), (s * .24, s * .5), (s * .10, s * .85), (0, s)], "leaf2", m @ RY(a) @ RX(62 - k * 24) @ S(1, 1, .45), 10, tess=0)


# ------------------------------------------------------------------ screens on the ceiling rail, instruments on the window posts
def overhead(sc):
    TESS[0] = .3; y, d = 3.10, 6.46
    for h in (315, 0, 45):
        with sc.at(face(h)):
            hl = d * T225; sc.rod((-hl - .01, y, -d), (hl + .01, y, -d), .021, "metal_dark", 16, tess=.3)
            for t in ((-hl + .02), 0, (hl - .02)) if h == 0 else (0, hl - .02) if h == 315 else (-hl + .02, 0): sc.rod((t, y, -d), (t, 3.60, -d), .013, "metal_dark", 12, tess=0); sc.cyl(.045, .010, "metal_dark", T(t, 3.594, -d), 22, .003, tess=0)
            for s in (-1, 1): sc.tube([(-hl + .05 + i * (2 * hl - .1) / 12, y + .028 + .006 * math.sin(i * 2.1 + s), -d + s * .010) for i in range(13)], .005, "rubber", seg=6, tess=0)
    for h, id, t in ((0, "wall_wind", -1.80), (0, "wall_rwy", -1.08), (0, "wall_arr", 2.00), (315, "wall_field", -.36), (315, "wall_dep", .38), (45, "wall_sys", -.38), (45, "wall_cctv", .36)):
        with sc.at(face(h)):
            panel(id, T(t, 2.80, -6.30) @ RX(16), .012, .024, housing=.030)
            for s in (-.09, .09): sc.tube([(t + s, 2.88, -6.37), (t + s, 3.02, -6.42), (t + s, y, -d)], .008, "metal_dark", seg=8, tess=0)
            sc.box((.24, .10, .016), "metal_dark", T(t, 2.86, -6.365) @ RX(16), .003, tess=0)
    # needles that need no electricity, on the two posts in front of the Tower and Ground desks
    for a, names in ((22.5, ("g_wdir", "g_wspd", "g_qnh")), (-22.5, ("g_wdir2", "g_wspd2", "g_temp"))):
        with sc.at(RY(-a) @ T(0, 1.42, -(7.28 + (1.42 - .75) * math.tan(math.radians(15))) / math.cos(math.radians(22.5)) + .085) @ RX(15)):
            sc.rbox((.150, .50, .022), .014, "metal_dark", T(0, .05, 0), .004, 3, tess=.15)
            for i, n in enumerate(names): spot(n, T(0, .205 - i * .155, .0115))
            for sx in (-1, 1):
                for sy in (-.185, .285): sc.cyl(.0045, .003, "steel", T(sx * .062, sy, .012) @ RX(90), 12, .0008, tess=0)


# ------------------------------------------------------------------ desks: depth, light and the traces of people
def consoles_more(sc):
    TESS[0] = .14; YL, DF, DS = .68, 6.15, 6.40; ye, de = .68 + .62 * math.sin(math.radians(26)), 6.40 + .62 * math.cos(math.radians(26))
    slope = lambda t, s: T(t, YL + s * math.sin(math.radians(26)), -(DS + s * math.cos(math.radians(26)))) @ RX(-64)
    for h, t0, t1, peds in ((0, -2.5, 2.5, (-.24,)), (315, -2.2, 2.5, (1.02,)), (45, -2.5, 2.3, (-1.52, .22))):
        with sc.at(face(h)):
            strip(sc, (t0 + .05, YL - .034, -(DF + .045)), (t1 - .05, YL - .034, -(DF + .045)), .008, power=1.7 * (t1 - t0))
            sc.rod((t0 + .1, .15, -6.52), (t1 - .1, .15, -6.52), .016, "steel", 14, tess=.4); [sc.rod((t0 + .2 + i * (t1 - t0 - .4) / 4, .01, -6.52), (t0 + .2 + i * (t1 - t0 - .4) / 4, .15, -6.52), .009, "steel", 10, tess=0) for i in range(5)]
            for t in peds:
                sc.boxa((t - .02, .03, -6.80), (t + .42, YL - .035, -6.24), "laminate", .004); sc.boxa((t, 0, -6.78), (t + .40, .03, -6.28), "rubber", 0, tess=0)
                for a, b in ((.045, .27), (.28, .45), (.46, .635)): slat(sc, (.424, b - a, .016), "oak", T(t + .20, (a + b) / 2, -6.232), .002, tess=.15); sc.rod((t + .13, (a + b) / 2 + .02, -6.212), (t + .27, (a + b) / 2 + .02, -6.212), .005, "brass", 8, tess=0)
    coaster = lambda t, z: sc.cyl(.048, .004, "cork", T(t, YL + .002, z), 26, .001, tess=0)
    with sc.at(face(0)):
        calc(sc, T(-.42, YL, -6.27) @ RY(14)); coaster(2.36, -6.27); P.mug(sc, T(2.36, YL + .004, -6.27), "terracotta", 120)
        glasses(sc, T(-1.02, YL, -6.26) @ RY(-20)); tissue(sc, T(-.62, ye, -7.0)); candy(sc, T(.62, ye, -7.0)); penpot(sc, T(-1.62, ye, -7.0)); penpot(sc, T(.98, ye, -7.0), "terracotta")
        notes(sc, slope, [(-.24, .52, "g"), (.50, .588, "p"), (2.425, .37, "y"), (2.43, .28, "b")])
        for i, t in enumerate((1.26, 1.36, 1.46)): spot("timer%d" % i, slope(t - .02, .045) @ T(0, 0, .001))
    with sc.at(face(315)):
        clipboard(sc, slope(1.42, .32) @ RZ(-4), "roster2"); coaster(1.30, -6.28); snack(sc, T(1.62, YL, -6.27)); penpot(sc, T(.62, ye, -7.0)); plantlet(sc, T(-2.02, ye, -7.0)); calc(sc, T(.02, YL, -6.27) @ RY(-10))
        notes(sc, slope, [(-1.46, .54, "p"), (.72, .565, "y"), (.86, .56, "p")]); glasses(sc, T(1.92, YL, -6.28) @ RY(30)); book_pile(sc, T(1.55, ye, -7.0))
    with sc.at(face(45)):
        coaster(1.62, -6.27); penpot(sc, T(-.05, ye, -7.0)); fan(sc, T(2.18, YL, -6.42) @ RY(-28)); candy(sc, T(-1.38, ye, -7.0)); plantlet(sc, T(-2.32, ye, -7.0)); notes(sc, slope, [(-1.33, .57, "y"), (-1.005, .56, "p")])

def clipboard(sc, m, name):
    with sc.at(m @ T(0, 0, .002)): sc.rbox((.235, .325, .004), .008, "oak_dark", T(0, 0, .002), .001, tess=0); pic2(sc, name, .205, T(0, -.010, .0046)); sc.rbox((.09, .022, .010), .004, "steel", T(0, .148, .008), .002, tess=0)
def calc(sc, m):
    with sc.at(m @ RX(-86)):
        sc.rbox((.078, .128, .012), .008, "plastic_black", T(0, 0, .006), .003, tess=0); sc.box((.062, .022, .001), "screen_small", T(0, .043, .0124), 0, tess=0)
        for i in range(4):
            for j in range(5): sc.rbox((.0115, .0095, .003), .002, "plastic_grey" if i < 3 else "strip_amber", T(-.0225 + i * .015, .019 - j * .0155, .0132), .0006, tess=0)
def glasses(sc, m):
    with sc.at(m):
        for s in (-1, 1): sc.tube([(s * .033 + .026 * math.cos(a), .020 + .019 * math.sin(a), 0) for a in [2 * math.pi * i / 24 for i in range(24)]], .0016, "plastic_black", seg=6, closed=True, tess=0); sc.tube(smooth([(s * .059, .024, 0), (s * .066, .024, -.01), (s * .060, .006, -.10), (s * .045, .004, -.13)], 5), .0016, "plastic_black", seg=6, tess=0)
        sc.rod((-.008, .025, 0), (.008, .025, 0), .0015, "plastic_black", 6, tess=0)
def tissue(sc, m):
    with sc.at(m): sc.rbox((.22, .115, .07), .01, "marker_blue", T(0, .035, 0) @ RX(-90), .003, tess=0); sc.surf(lambda u, v: (.05 * (u - .5) * (1 - .3 * v), .07 + .055 * v, .012 * math.sin(u * 9 + v * 3) * (1 - v * .4)), 14, 6, "plastic_white", None, .0008, tess=0, smooth=80)
def candy(sc, m):
    with sc.at(m):
        sc.lathe([(0, 0), (.046, 0), (.052, .010), (.052, .075), (.040, .082), (.040, .086)], "clear_glass", None, 28, tess=0); sc.lathe([(.043, .082), (.043, .092), (.012, .097), (.010, .108), (0, .110)], "red", None, 24, tess=0)
        for i in range(34): a = R.uniform(0, 6.3); q = R.uniform(0, .040); sc.lathe([(0, -.007), (.007, -.002), (.007, .002), (0, .007)], R.choice(("red", "strip_amber", "apple2", "marker_blue", "plastic_white")), T(q * math.cos(a), .010 + (i / 34) * .052, q * math.sin(a)) @ RX(R.uniform(0, 90)), 8, tess=0)
def penpot(sc, m, mat="metal_light"):
    with sc.at(m):
        sc.lathe([(0, .003), (.030, 0), (.033, .003), (.033, .070), (.031, .070), (.029, .006), (0, .006)], mat, None, 24, tess=0)
        for _ in range(6): sc.rod((R.uniform(-.01, .01), .01, R.uniform(-.01, .01)), (R.uniform(-.026, .026), R.uniform(.10, .125), R.uniform(-.022, .022)), .0036, R.choice(("plastic_black", "marker_blue", "red", "strip_amber", "book_green")), 8, tess=0)
def snack(sc, m):
    with sc.at(m):
        sc.lathe([(0, .006), (.050, .002), (.054, 0), (.090, .016), (.092, .019), (.052, .008), (0, .010)], "plastic_white", None, 36, tess=0)
        for i, (x, z, r) in enumerate(((-.03, .01, 20), (.035, -.012, 140))):   # croissants
            q = T(x, .020, z) @ RY(r); pts = [(.045 * math.cos(a), 0, .035 * math.sin(a)) for a in [math.pi * (.08 + .84 * k / 14) for k in range(15)]]; sc.tube([q @ Vector(p) for p in pts], [.006 + .013 * math.sin(math.pi * k / 14) + .0016 * (k % 2) for k in range(15)], "croissant", seg=12, tess=0, smooth=30)
def notes(sc, slope, L):
    for t, s, c in L: P.pic({"y": "stick_y", "p": "stick_p", "b": "stick_b", "g": "stick_g"}[c], .062, slope(t, s) @ T(0, 0, .003) @ RZ(R.uniform(-7, 7)), .008)
def book_pile(sc, m):
    with sc.at(m):
        sc.box((.23, .042, .16), "book_green", T(.09, .021, 0) @ RY(3), .003, tess=0); sc.box((.21, .030, .15), "marker_blue", T(.085, .057, 0) @ RY(-5), .003, tess=0); sc.box((.222, .036, .152), "print_white", T(.092, .021, .003) @ RY(3), 0, tess=0)
def plantlet(sc, m):
    with sc.at(m): sc.lathe([(0, 0), (.036, 0), (.046, .065), (.043, .067), (.036, .060), (0, .060)], "terracotta", None, 24, tess=0); succulent(sc, T(0, .058, 0), .045)
def fan(sc, m):
    with sc.at(m):
        sc.lathe([(0, 0), (.060, 0), (.062, .008), (.020, .020), (.009, .03), (.009, .10), (0, .10)], "metal_dark", None, 28, tess=0)
        with sc.at(T(0, .17, 0) @ RX(-8)):
            for r_ in (.095, .075, .055, .035): sc.tube([(r_ * math.cos(a), r_ * math.sin(a), .030) for a in [2 * math.pi * i / 32 for i in range(32)]], .0014, "steel", seg=5, closed=True, tess=0)
            for i in range(20): a = 2 * math.pi * i / 20; sc.tube([(.012 * math.cos(a), .012 * math.sin(a), .034), (.095 * math.cos(a), .095 * math.sin(a), .030), (.097 * math.cos(a), .097 * math.sin(a), 0), (.03 * math.cos(a), .03 * math.sin(a), -.030)], .0011, "steel", seg=4, tess=0)
            for i in range(4): sc.surf(lambda u, v: (.012 + .070 * u, .034 * (v - .5) * (1 + u), .010 * (v - .5)), 5, 4, "alu", RZ(90 * i), .001, tess=0)
            sc.cyl(.022, .055, "metal_dark", T(0, 0, -.012) @ RX(90), 20, .006, tess=0)


# ------------------------------------------------------------------ the rest of the room
def tub_chair(sc, m, mat="velvet"):
    """Low round armchair on oak legs."""
    with sc.at(m):
        n = 30; a0, a1 = math.radians(-28), math.radians(208)
        for r0, r1, y0, y1 in ((.300, .375, .24, .72),):
            def f(u, v):
                a = a0 + (a1 - a0) * u; k = .5 - .5 * math.cos(v * 2 * math.pi); lift = .5 + .5 * math.sin((a - a0) / (a1 - a0) * math.pi); top = y0 + (y1 - y0) * (.62 + .38 * lift)
                ring = v * 4 % 4; q = [(r0, y0), (r0 + .012, top - .04), (r1 - .02, top), (r1, y0)]; i = int(min(3, v * 4)); w = v * 4 - i; A, B = q[i % 4], q[(i + 1) % 4]; return ((A[0] + (B[0] - A[0]) * w) * math.cos(a), A[1] + (B[1] - A[1]) * w, -(A[0] + (B[0] - A[0]) * w) * math.sin(a))
            sc.surf(f, n, 16, mat, None, tess=0, smooth=70, flip=True)
            for e in (a0, a1): sc.lathe([(0, -.24), (.03, -.235), (.038, -.2), (.038, .10), (.03, .135), (0, .14)], mat, T(.337 * math.cos(e), .455, -.337 * math.sin(e)), 18, tess=0)
        sc.lathe([(0, .26), (.27, .26), (.300, .29), (.302, .39), (.27, .425), (0, .435)], mat, None, 36, tess=0); sc.lathe([(0, .20), (.33, .20), (.345, .24), (0, .24)], "oak_dark", None, 36, tess=0)
        for a in (45, 135, 225, 315): c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); sc.rod((.21 * c, .21, .21 * s), (.27 * c, .0, .27 * s), .017, "oak_dark", 12, r2=.011, tess=0)
        collide((-.33, 0, -.33), (.33, .60, .33))

def leafy(sc, m, h, n, spread, mat="leaf", w=.13, L=.34, seed=1):
    """A full plant: arching stems, each ending in a broad leaf."""
    rr = random.Random(seed)
    with sc.at(m):
        for i in range(n):
            a = 360 / n * i * 2.4 + rr.uniform(-14, 14); t = rr.uniform(.35, 1.0); hh = h * (.45 + .55 * t); out = spread * (1.12 - .6 * t) * rr.uniform(.75, 1.15)
            with sc.at(RY(a)):
                p = smooth([(0, 0, 0), (out * .18, hh * .55, 0), (out * .55, hh * .92, 0), (out, hh, 0)], 5); sc.tube(p, .0045, "leaf2", seg=6, tess=0); l = L * rr.uniform(.75, 1.15); ww = w * rr.uniform(.8, 1.15); droop = rr.uniform(.25, .75)
                def f(u, v, l=l, ww=ww, droop=droop):
                    s = math.sin(math.pi * min(1, u * .96 + .04) ** .72) ** .8; x = l * u; k = v * 2 - 1; return (x * math.cos(droop * u), -l * droop * u * u * .8 + .05 * s * k * k, k * ww * .5 * s)
                sc.surf(f, 10, 6, mat, T(out - .01, hh, 0) @ RX(rr.uniform(-25, 25)), .0, tess=0, smooth=80)

def planter(sc, m, L=1.7):
    with sc.at(m):
        TESS[0] = .15
        for z in (-.17, .17):
            for i in range(5): slat(sc, (L, .085, .018), "oak", T(0, .09 + i * .092, z), .002)
        for s in (-1, 1):
            for i in range(5): slat(sc, (.34, .085, .018), "oak", T(s * (L / 2 - .009), .09 + i * .092, 0) @ RY(90), .002)
        sc.boxa((-L / 2 + .02, .05, -.158), (L / 2 - .02, .47, .158), "metal_dark", 0); sc.boxa((-L / 2 + .02, .47, -.155), (L / 2 - .02, .485, .155), "soil", 0, tess=.1); sc.boxa((-L / 2 + .04, 0, -.13), (L / 2 - .04, .05, .13), "rubber", 0, tess=0)
        for i, x in enumerate((-.70, -.42, -.14, .14, .42, .70)): leafy(sc, T(x * L / 1.7, .47, R.uniform(-.05, .05)), .42 + .16 * (i % 2), 13, .24, "leaf" if i % 2 else "leaf2", .16 + .03 * (i % 3), .26, 30 + i)
        for i, x in enumerate((-.56, -.02, .55)):
            for q in range(9): a = 40 * q; P.blade(sc, T(x * L / 1.7 + .035 * math.cos(a), .47, .035 * math.sin(a)) @ RY(a) @ RX(R.uniform(3, 14)), R.uniform(.45, .70), .05, R.uniform(.05, .4), R.uniform(-.7, .7))
        for i in range(9): x = R.uniform(-.75, .75) * L / 1.7; z = R.choice((-.13, .13)); leafy(sc, T(x, .47, z), .10, 7, .13, "leaf2", .05, .11, 60 + i)
        collide((-L / 2, 0, -.18), (L / 2, .9, .18))

def briefing(sc):
    """Round table under the west windows: where a shift begins and lunch is eaten."""
    with sc.at(T(-4.62, 0, 1.72)):
        TESS[0] = .1; sc.lathe([(0, .708), (.575, .708), (.590, .716), (.592, .730), (.585, .740), (0, .740)], "oak", None, 64, tess=.09); sc.lathe([(0, 0), (.30, 0), (.31, .008), (.29, .020), (.055, .040), (.045, .08), (.045, .66), (.10, .700), (0, .706)], "metal_dark", None, 40, tess=.2); collide((-.5, 0, -.5), (.5, .74, .5))
        pic2(sc, "news", .29, T(-.17, .7415, .10) @ RY(24) @ RX(-90), .004); pic2(sc, "news2", .27, T(-.16, .7455, .12) @ RY(8) @ RX(-90), .006); P.mug(sc, T(.12, .74, .22), "marker_blue", 250); P.mug(sc, T(.30, .74, -.14), "plastic_white", 20); snack(sc, T(.10, .74, -.22)); glasses(sc, T(-.32, .741, -.16) @ RY(150)); P.pad(sc, T(.33, .74, .10) @ RY(-30), "paper", .17); P.pen(sc, T(.36, .7475, .13) @ RY(-60))
        sc.lathe([(0, 0), (.032, 0), (.040, .03), (.026, .10), (.017, .13), (.021, .145), (.018, .145), (.013, .13), (0, .02)], "clear_glass", T(-.02, .74, -.02), 26, tess=0); leafy(sc, T(-.02, .76, -.02), .30, 7, .10, "leaf2", .05, .11, 8)
        for a in (28, 118, 285): tub_chair(sc, RY(a) @ T(0, 0, .98) @ RY(0), "velvet")

def lounge(sc):
    with sc.at(face(225)):
        TESS[0] = .15; tub_chair(sc, T(-1.62, .012, -4.86) @ RY(196), "leather_tan"); tub_chair(sc, T(.10, .012, -4.90) @ RY(158), "leather_tan"); planter(sc, T(-.75, 0, -4.05), 1.9)
        # woollen blanket over the end of the bench
        sc.surf(lambda u, v: (.35 + .30 * u, .468 + .004 * math.sin(u * 20) if v < .55 else .468 - (v - .55) * .62, -6.98 + .36 * min(v / .55, 1) + .008 * math.sin(u * 13 + v * 5)), 18, 14, "wool", None, .010, tess=0, smooth=70)
    leafy(sc, T(*(face(202.5) @ Vector((0, 0, -7.0)))) @ T(0, .34, 0), 1.25, 15, .55, "leaf", .24, .46, 3); q = face(202.5) @ Vector((0, 0, -7.0)); sc.lathe([(0, 0), (.17, 0), (.18, .01), (.235, .36), (.225, .372), (.205, .36), (.19, .30), (0, .30)], "terracotta", T(*q), 40, tess=.12); collide((q.x - .22, 0, q.z - .22), (q.x + .22, 1.0, q.z + .22))
    q = face(112.5) @ Vector((0, 0, -7.05)); leafy(sc, T(q.x, .34, q.z), 1.05, 13, .48, "leaf2", .20, .40, 9); sc.lathe([(0, 0), (.16, 0), (.17, .01), (.215, .35), (.205, .362), (.185, .35), (.17, .30), (0, .30)], "plastic_white", T(*q), 40, tess=.12); collide((q.x - .2, 0, q.z - .2), (q.x + .2, 1.0, q.z + .2))

def museum(sc):
    """How it all began: a glass case with the things from the first hut."""
    with sc.at(T(4.62, 0, 1.15) @ RY(-90)):
        TESS[0] = .12; W, D = 1.50, .58; Y = .78
        for i in range(int(W / .046)): x = -W / 2 + .023 + i * .046; slat(sc, (Y - .10, .032, .016), "oak_dark", T(x, .08 + (Y - .10) / 2, D / 2 - .008) @ RZ(90), .002, tess=.2); slat(sc, (Y - .10, .032, .016), "oak_dark", T(x, .08 + (Y - .10) / 2, -D / 2 + .008) @ RZ(90), .002, tess=.2)
        sc.boxa((-W / 2 + .004, .02, -D / 2 + .014), (W / 2 - .004, Y - .01, D / 2 - .014), "metal_dark", 0); sc.boxa((-W / 2 + .04, 0, -D / 2 + .04), (W / 2 - .04, .06, D / 2 - .04), "rubber", 0, tess=0); slat(sc, (W + .02, .030, D + .02), "oak_dark", T(0, Y, 0), .004); sc.boxa((-W / 2 + .03, Y + .015, -D / 2 + .03), (W / 2 - .03, Y + .024, D / 2 - .03), "felt_night", .001, tess=.1)
        gy = Y + .30
        for a, b in (((-W / 2 + .01, D / 2 - .012), (W / 2 - .01, D / 2 - .012)), ((W / 2 - .012, D / 2 - .01), (W / 2 - .012, -D / 2 + .01)), ((W / 2 - .01, -D / 2 + .012), (-W / 2 + .01, -D / 2 + .012)), ((-W / 2 + .012, -D / 2 + .01), (-W / 2 + .012, D / 2 - .01))): c = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2); sc.box((max(abs(a[0] - b[0]), .006), .28, max(abs(a[1] - b[1]), .006)), "case_glass", T(c[0], Y + .155, c[1]), 0, tess=0)
        sc.box((W, .008, D), "case_glass", T(0, gy, 0), .001, tess=0)
        for sx in (-1, 1):
            for sz in (-1, 1): sc.box((.014, .29, .014), "brass", T(sx * (W / 2 - .010), Y + .155, sz * (D / 2 - .010)), .002, tess=0)
        for z in (-1, 1): sc.box((W, .012, .012), "brass", T(0, gy - .003, z * (D / 2 - .008)), .002, tess=0)
        strip(sc, (-W / 2 + .05, gy - .012, -D / 2 + .022), (W / 2 - .05, gy - .012, -D / 2 + .022), .006, power=9.0)
        y = Y + .024
        with sc.at(T(-.56, y, .02) @ RY(14)):      # the first handheld radio
            sc.rbox((.062, .165, .036), .010, "gun_body", T(0, .083, 0) @ RX(-4), .004, tess=0); sc.rod((-.018, .165, 0), (-.018, .30, -.01), .0045, "rubber", 10, r2=.003, tess=0); sc.cyl(.008, .016, "plastic_black", T(.012, .173, 0), 16, .002, tess=0); [sc.box((.040, .0022, .002), "rubber", T(0, .060 + i * .006, .0195), 0, tess=0) for i in range(8)]; sc.box((.036, .018, .002), "screen_small", T(0, .125, .0190), 0, tess=0)
        with sc.at(T(-.30, y, .04)): sc.lathe([(0, .003), (.036, .003), (.040, .0), (.042, .006), (.042, .075), (.044, .080), (.040, .080), (.038, .010), (0, .010)], "plastic_white", RY(30), 30, tess=0); sc.lathe([(.0425, .076), (.0445, .080), (.040, .081)], "marker_blue", None, 30, tess=0); sc.tube(smooth([(.040, .064, 0), (.062, .062, 0), (.062, .030, 0), (.041, .022, 0)], 5), .004, "plastic_white", RY(30), seg=8, tess=0)
        with sc.at(T(.02, y, -.06) @ RX(-16)): sc.box((.27, .155, .010), "oak", T(0, .080, 0), .003, tess=0); pic2(sc, "note", .235, T(0, .080, .0056), mat="print2")
        with sc.at(T(.40, y, -.02) @ RY(-10)):     # a model of the hut
            sc.box((.26, .006, .19), "book_green", T(0, .003, 0), .001, tess=0); [slat(sc, (.15, .0125, .10), "bark", T(0, .013 + i * .0135, 0), .001, tess=0) for i in range(6)]; sc.prism([(-.064, .092), (.064, .092), (0, .135)], .17, "red", RY(90), .001, tess=0); sc.box((.06, .035, .002), "screen_small", T(-.02, .055, .0512), 0, tess=0); sc.box((.026, .056, .003), "oak", T(.045, .034, .0515), .001, tess=0); sc.rod((.105, .006, .05), (.105, .16, .05), .0016, "steel", 8, tess=0); sc.lathe([(.013, 0), (.006, .055)], "hivis", T(.105, .152, .05) @ RZ(-82), 14, tess=0)
        for i, x in enumerate((-.56, -.30, .02, .40)): pic2(sc, "label%d" % i, .105, T(x, y + .010, .20) @ RX(-62)); sc.box((.112, .044, .003), "brass", T(x, y + .009, .198) @ RX(-62), .001, tess=0)
        collide((-W / 2, 0, -D / 2), (W / 2, gy, D / 2)); spot("museum", T(0, gy, 0))

def telescope(sc):
    """Brass telescope: the old way to read a registration two miles away. It works."""
    with sc.at(T(-5.02, 0, -2.30) @ RY(52)):
        for a in (90, 210, 330): c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); sc.rod((.045 * c, 1.18, .045 * s), (.40 * c, .02, .40 * s), .017, "oak", 12, r2=.013, tess=.3); sc.rod((.392 * c, .05, .392 * s), (.402 * c, .0, .402 * s), .010, "brass", 10, r2=.003, tess=0); sc.rod((0, .52, 0), (.24 * c, .56, .24 * s), .005, "brass", 8, tess=0)
        sc.lathe([(0, 1.14), (.060, 1.14), (.064, 1.16), (.060, 1.20), (.028, 1.215), (.018, 1.25), (.018, 1.30), (0, 1.30)], "brass", None, 30, tess=0); sc.cyl(.022, .06, "brass", T(0, .52, 0), 20, .004, tess=0)
        with sc.at(T(0, 1.345, 0) @ RX(-3)):
            tube = [(0, -.52), (.050, -.52), (.054, -.51), (.054, -.42), (.046, -.415), (.044, .02), (.047, .025), (.047, .045), (.036, .05), (.036, .26), (.039, .265), (.039, .28), (.027, .285), (.027, .40), (.031, .405), (.031, .43), (.022, .45), (.018, .45), (.0, .44)]; sc.lathe(tube, "brass", RX(90), 36, tess=0)
            sc.lathe([(.0452, -.36), (.0470, -.355), (.0470, -.06), (.0452, -.055)], "leather_tan", RX(90), 36, tess=0); sc.lathe([(0, -.5205), (.044, -.5205)], "lens", RX(90) , 30, tess=0); sc.box((.02, .04, .06), "brass", T(0, -.045, 0), .003, tess=0); spot("telescope", T(0, 0, .30))
        collide((-.22, 0, -.22), (.22, 1.45, .22))

def pendants(sc):
    with sc.at(face(135)):
        for t in (-1.62, .05, 1.72):
            sc.rod((t, 2.34, -6.42), (t, 3.60, -6.42), .0022, "rubber", 6, tess=0); sc.cyl(.045, .014, "brass", T(t, 3.592, -6.42), 24, .003, tess=0)
            sc.lathe([(.150, 2.115), (.146, 2.135), (.090, 2.235), (.040, 2.285), (.022, 2.30), (.018, 2.34), (0, 2.345)], "enamel_green", T(t, 0, -6.42), 44, tess=0); sc.lathe([(.020, 2.29), (.040, 2.279), (.088, 2.230), (.144, 2.132), (.149, 2.115)], "plastic_white", T(t, 0, -6.42), 44, tess=0); sc.lathe([(0, 2.150), (.022, 2.158), (.032, 2.185), (.022, 2.215), (.012, 2.23), (0, 2.23)], "lamp_glow", T(t, 0, -6.42), 24, tess=0)
            q = sc.M() @ Vector((t, 2.135, -6.42)); OUT["LAMPS"].append([round(v, 4) for v in q] + [8.0])


# ------------------------------------------------------------------ the ramp desk: a console under the west windows, over the gates
def seat(name, stand, sit, idle, desk):
    OUT["SEATS"][name] = {"stand": g3w_(stand), "sit": g3w_(sit)}; OUT["CHAIRS"].append([name, g3w_(idle), g3w_(desk)])
def g3w_(m): return [round(v, 4) for v in (*m.translation, *m.to_3x3().transposed()[0], *m.to_3x3().transposed()[1], *m.to_3x3().transposed()[2])]

def ramp_desk(sc):
    YL, DF, DS, SL, ST = .68, 6.15, 6.40, 26, .62; de = DS + ST * math.cos(math.radians(SL)); ye = YL + ST * math.sin(math.radians(SL)); h, a, b = 270, -.32, 2.40; TESS[0] = .13
    slope = lambda t, s: T(t, YL + s * math.sin(math.radians(SL)), -(DS + s * math.cos(math.radians(SL)))) @ RX(-(90 - SL))
    top = [(DF, YL - .022), (DF, YL - .006), (DF + .006, YL), (DS - .004, YL), (DS + .004, YL + .003), (de - .004, ye - .002), (de + .004, ye), (7.07, ye), (7.075, ye - .005), (7.075, ye - .05)]
    sc.ring(top, [h], "laminate", a, b); sc.ring([(DF + .02, YL - .022), (DF - .012, YL - .022), (DF - .016, YL - .016), (DF - .016, YL - .006), (DF - .010, YL + .001), (DF + .004, YL + .001)], [h], "oak", a, b)
    sc.ring([(7.075, ye - .05), (7.075, .56), (6.55, .56), (DF + .02, YL - .022)], [h], "metal_dark", a, b); sc.ring([(7.02, 0), (7.02, .56)], [h], "metal_dark", a, b)
    with sc.at(face(h)):
        for t in (a - .012, b + .012): sc.prism([(-DF, .04), (-DF, YL), (-DS, YL), (-de, ye), (-7.07, ye), (-7.07, .04)][::-1], .03, "oak", T(t, 0, 0) @ RY(90) @ S(-1, 1, -1), .004)
        collide((a, -.2, -7.2), (b, ye, -(de + .01))); collide((a, -.2, -7.2), (b, YL, -DF)); collide((a, 0, -.25), (b, ST, -.008), slope(0, 0))
        for id, t in (("ramp_list", -.02), ("ramp_map", .72), ("ramp_cctv", 1.53)): panel(id, slope(t, .31) @ T(0, 0, .006), .013, .02)
        ph = T(2.06, YL + .30 * math.sin(math.radians(SL)) - .02, -(DS + .30 * math.cos(math.radians(SL)))) @ RX(SL); P.phone(sc, ph @ RY(-6)); pic2(sc, "n_ramp", .15, slope(1.53, .055) @ T(0, 0, .002))
        P.keyboard(sc, T(.66, YL, -(DF + .13))); P.trackball(sc, T(1.02, YL, -(DF + .13))); P.mug(sc, T(1.62, YL, -(DF + .12)), "plastic_white", 60); P.headset(sc, T(1.36, YL, -(DF + .13)) @ RY(-20)); P.pad(sc, T(.16, YL, -(DF + .125)) @ RY(5), "paper", .15); P.pen(sc, T(.30, YL, -(DF + .11)) @ RY(30), "marker_blue"); P.desk_lamp(sc, T(-.28, ye, -7.03), 25); P.desk_lamp(sc, T(2.32, ye, -7.03), -20)
        plantlet(sc, T(1.12, ye, -7.0)); penpot(sc, T(.32, ye, -7.0)); P.model_plane(sc, T(1.78, ye, -6.99) @ RY(24) @ S(.8)); notes(sc, slope, [(2.28, .55, "y"), (1.88, .57, "b")])
        strip(sc, (a + .05, YL - .034, -(DF + .045)), (b - .05, YL - .034, -(DF + .045)), .008, power=1.7 * (b - a)); sc.rod((a + .1, .15, -6.52), (b - .1, .15, -6.52), .016, "steel", 14, tess=.4)
        for t in (-.26, 1.32):
            sc.boxa((t - .02, .03, -6.80), (t + .42, YL - .035, -6.24), "laminate", .004); sc.boxa((t, 0, -6.78), (t + .40, .03, -6.28), "rubber", 0, tess=0)
            for y0, y1 in ((.045, .27), (.28, .45), (.46, .635)): slat(sc, (.424, y1 - y0, .016), "oak", T(t + .20, (y0 + y1) / 2, -6.232), .002, tess=.15); sc.rod((t + .13, (y0 + y1) / 2 + .02, -6.212), (t + .27, (y0 + y1) / 2 + .02, -6.212), .005, "brass", 8, tess=0)
        M = sc.M(); seat("RAMP", M @ T(.72, 1.68, -5.42) @ RX(-7), M @ T(.72, 1.46, -5.52) @ RX(-7), M @ T(1.35, 0, -4.95) @ RY(28), M @ T(.72, 0, -5.48))
    with sc.at(T(0, 0, 0)): M = sc.M(); OUT["SEATS"]["BOSS"] = {"stand": g3w_(M @ T(0, PH + 1.68, DESK_Z + .62) @ RX(-9)), "sit": g3w_(M @ T(0, PH + 1.24, DESK_Z + .56) @ RX(-9))}


# ------------------------------------------------------------------ operations centre: two more desks, the big display and power board 2
def ops_desk(sc, h, name, screens, plate, extras):
    """A straight desk with free-standing monitors on a beam. screens: [(panel id, t, turn)]"""
    TESS[0] = .14; H, F, B, W = .74, 5.18, 5.98, 2.56
    with sc.at(face(h)):
        sc.prism([(-W / 2 + .12, B), (W / 2 - .12, B), (W / 2, F), (-W / 2, F)][::-1], .036, "oak_mid", T(0, H - .018, 0) @ RX(-90), .006); sc.boxa((-W / 2 + .16, H - .06, -(B - .03)), (W / 2 - .16, H - .036, -(F + .05)), "metal_dark", .002)
        for sx in (-1, 1):
            sc.boxa((sx * 1.10 - .03, 0, -(B - .06)), (sx * 1.10 + .03, H - .05, -(F + .10)), "metal_dark", .006)
        sc.boxa((-1.06, .10, -(B - .05)), (1.06, H - .07, -(B - .075)), "felt_night", .002); strip(sc, (-1.05, H - .062, -(F + .08)), (1.05, H - .062, -(F + .08)), .008, power=3.0); strip(sc, (-1.05, H + .012, -(B - .02)), (1.05, H + .012, -(B - .02)), .008, power=2.2)
        sc.rod((-1.12, H + .16, -(B - .10)), (1.12, H + .16, -(B - .10)), .020, "metal_dark", 16, tess=.4)
        for t in (-.95, 0, .95): sc.rod((t, H, -(B - .10)), (t, H + .16, -(B - .10)), .016, "metal_dark", 14, tess=0); sc.cyl(.05, .010, "metal_dark", T(t, H + .005, -(B - .10)), 24, .003, tess=0)
        for id, t, turn, y in screens:
            with sc.at(T(t, H + y, -(B - .20) + abs(t) * .12) @ RY(turn)): panel(id, RX(-7), .011, .020, housing=.026); sc.rod((0, -.05, -.05), (0, -.10, -.12), .016, "metal_dark", 12, tess=0)
        P.keyboard(sc, T(0, H, -(F + .20))); P.trackball(sc, T(.34, H, -(F + .20))); pic2(sc, plate, .17, T(0, H + .0015, -(F + .055)) @ RX(-90)); extras(H, F); collide((-W / 2, 0, -B), (W / 2, H, -F)); collide((-1.2, H, -(B - .02)), (1.2, H + .7, -(B - .12)))     # behind the monitors, never in front of them
        M = sc.M(); seat(name, M @ T(0, 1.68, -4.45) @ RX(-8), M @ T(0, 1.24, -4.56) @ RX(-5), M @ T(.72, 0, -3.95) @ RY(-32), M @ T(0, 0, -4.52))

def raft(sc, x, z, W, D, y=2.80, C=3.10):
    """A floating oak panel under the dark ceiling: light above its edges washes the ceiling, a line of light underneath lights the floor."""
    with sc.at(T(x, 0, z)):
        sc.box((W, .02, D), "felt_night", T(0, y + .075, 0), .003, tess=.3); n = int(D / .085)
        for i in range(n): slat(sc, (W, .055, .026), "oak", T(0, y + .035, -D / 2 + (i + .5) * D / n), .002, tess=.4)
        for a, b, L in (((-W / 2, 0, -D / 2), (W / 2, 0, -D / 2), W), ((-W / 2, 0, D / 2), (W / 2, 0, D / 2), W), ((-W / 2, 0, -D / 2), (-W / 2, 0, D / 2), D), ((W / 2, 0, -D / 2), (W / 2, 0, D / 2), D)):
            va, vb = Vector(a), Vector(b); d = (vb - va).normalized(); c = (va + vb) / 2; ax = abs(d.x) > .5
            sc.box((L + .05 if ax else .03, .10, .03 if ax else L), "oak", T(c.x, y + .055, c.z), .003, tess=.4)
            ins = Vector((0, 0, -.07 if c.z > 0 else .07)) if ax else Vector((-.07 if c.x > 0 else .07, 0, 0)); g = c + ins
            sc.box((L - .2 if ax else .02, .006, .02 if ax else L - .2), "downlight", T(g.x, y + .092, g.z), 0, tess=0)
            q = sc.M() @ Vector((g.x, y + .11, g.z)); xx = sc.M().to_3x3() @ d; OUT["STRIPS"].append(["g", tuple(q), tuple(xx), (0, 1, 0), L - .2, .04, 26.0 * L])
        sc.box((W * .82, .012, .05), "alu", T(0, y + .006, 0), .002, tess=0); strip(sc, (-W * .40, y - .002, 0), (W * .40, y - .002, 0), .034, power=9.0 * W, mat="downlight", chan="g")
        for sx in (-1, 1):
            for sz in (-1, 1): sc.rod((sx * W * .42, y + .08, sz * D * .36), (sx * W * .42, C, sz * D * .36), .003, "steel", 6, tess=0)

def operations(sc):
    with sc.at(T(0, 45.5, 0)):
        raft(sc, 0, -3.0, 4.6, 1.25); raft(sc, -3.4, 0, 2.7, 1.15); raft(sc, 2.5, 0, 3.0, 1.15)
        for h in (315, 0, 45):      # oak battens on dark felt behind the desks
            with sc.at(face(h)):
                sc.boxa((-2.86, .12, -6.962), (2.86, 1.72, -6.950), "felt_night", 0, tess=.4)
                for i in range(67): t = -2.81 + i * .0852; slat(sc, (1.60, .034, .028), "oak_mid", T(t, .92, -6.936) @ RZ(90), .0015, tess=.4)
        for h in (270, 315, 0, 45, 90):      # a line of light under the window sill washes down the wall
            with sc.at(face(h)): strip(sc, (-2.78, 1.742, -6.865), (2.78, 1.742, -6.865), .016, power=20.0, mat="downlight", chan="g"); [sc.box((b - a, .075, .018), "oak", T((a + b) / 2, 1.765, -6.835), .003, tess=.4) for a, b in (((-2.84, .965), (1.935, 2.84)) if h == 90 else ((-2.84, 2.84),))]
        def flow_things(H, F): P.mug(sc, T(-.62, H, -(F + .22)), "marker_blue", 40); P.pad(sc, T(-.36, H, -(F + .19)) @ RY(6), "paper", .15); P.pen(sc, T(-.30, H, -(F + .08)) @ RY(70)); P.headset(sc, T(.66, H, -(F + .20)) @ RY(-25)); P.desk_lamp(sc, T(-1.10, H, -(F + .60)), 40); plantlet(sc, T(1.06, H, -(F + .58))); clipboard(sc, T(.98, H, -(F + .24)) @ RY(-12) @ RX(-90), "wx2"); candy(sc, T(-.95, H, -(F + .30)))
        def sys_things(H, F): P.mug(sc, T(.64, H, -(F + .20)), "terracotta", 200); P.laptop(sc, T(-.62, H, -(F + .26)) @ RY(14)); P.phone(sc, T(1.00, H, -(F + .28)) @ RY(-16)); P.desk_lamp(sc, T(1.12, H, -(F + .60)), -40); penpot(sc, T(-1.08, H, -(F + .56))); calc(sc, T(-.30, H, -(F + .10)) @ RY(8)); book_pile(sc, T(-1.10, H, -(F + .30)) @ RY(20)); glasses(sc, T(.50, H, -(F + .08)) @ RY(200))
        ops_desk(sc, 315, "FLOW", [("flow", 0, 0, .40), ("flow_field", -.80, 16, .33), ("flow_wx", .74, -16, .32)], "n_flow", flow_things); ops_desk(sc, 45, "SYS", [("sys_power", 0, 0, .40), ("sys_net", -.80, 16, .33), ("sys_log", .80, -16, .33)], "n_sys", sys_things)
        # the big picture: one wide display in the window band, in a black frame with a light line
        with sc.at(face(0)):
            sc.boxa((-1.70, 1.80, -7.02), (1.70, 2.86, -6.94), "metal_dark", .006); panel("big_air", T(0, 2.33, -6.925), .016, .02); strip(sc, (-1.66, 1.786, -6.965), (1.66, 1.786, -6.965), .008, power=5.0)
        # power board 2 on the east wall, beside the door to the equipment room
        with sc.at(face(90)):
            x0, x1, y0, y1, z = .98, 1.92, .78, 1.98, -6.84; sc.boxa((x0, y0, -6.965), (x1, y1, z), "metal_light", .006); sc.boxa((x0 + .02, y0 + .02, z), (x1 - .02, y1 - .02, z + .004), "plastic_grey", .002)
            pic2(sc, "board2", .66, T((x0 + x1) / 2, y1 - .085, z + .0052)); cx = (x0 + x1) / 2; f = z + .0045
            for i, n in enumerate(("rack_c", "desk_ramp", "desk_ops", "big_screens", "deck_lights")): spot("b2_" + n, T(x0 + .10, y1 - .25 - i * .085, f))
            for n, x, y in (("b2_gen2", x1 - .20, y1 - .30), ("b2_gen2_reset", x1 - .20, y1 - .47), ("b2_ups2", x1 - .20, y1 - .60), ("b2_solar", x0 + .20, y0 + .25), ("b2_load", cx, y0 + .25), ("b2_bat", x1 - .20, y0 + .25), ("b2_lamp_gen2", x1 - .38, y1 - .30), ("b2_lamp_shed", x1 - .38, y1 - .47), ("b2_lamp_sun", x1 - .38, y1 - .60)): spot(n, T(x, y, f))
            for i in range(4): sc.tube([(x0 + .12 + i * .07, y1, -6.90), (x0 + .12 + i * .07, 2.60, -6.90)], .011, "alu", seg=10, tess=.3)
            sc.boxa((x0 - .10, 2.58, -6.965), (x1 + .10, 2.66, -6.84), "alu", .004); collide((x0, 0, -6.97), (x1, y1, -6.847))


def solar(sc):
    """Glass on the south-west and south-east faces of the shaft that makes electricity."""
    keep = sc.group; sc.group = "ext"; TESS[0] = 0
    for h in (135, 225):
        with sc.at(face(h)):
            for t in (-1.22, 1.22): sc.boxa((t - .02, -14.6, -3.52), (t + .02, 27.0, -3.35), "steel_ext", .004)
            for k in range(21):
                y = -14.3 + k * 1.96
                for t in (-.60, .60):
                    m = T(t, y + .93, -3.56) @ RX(6); sc.box((1.14, 1.86, .035), "steel_ext", m, .004); sc.box((1.10, 1.82, .004), "solar", m @ T(0, 0, -.0185), 0)
                    for i in range(1, 6): sc.box((.004, 1.82, .001), "steel_ext", m @ T(-.55 + i * .1833, 0, -.0212), 0)
                    for i in range(1, 10): sc.box((1.10, .003, .001), "steel_ext", m @ T(0, -.91 + i * .182, -.0212), 0)
    sc.group = keep


def build(sc, ns):
    setup(ns); OUT.setdefault("STRIPS", []); keep = TESS[0]; P.pic = pic
    ceiling(sc); platform(sc); table(sc); owner_desk(sc); overhead(sc); consoles_more(sc); briefing(sc); lounge(sc); museum(sc); telescope(sc); pendants(sc); ramp_desk(sc); TESS[0] = keep

def build_radar(sc): keep, g = TESS[0], sc.group; sc.group = "radar"; operations(sc); sc.group = g; TESS[0] = keep
def build_outside(sc): solar(sc)
