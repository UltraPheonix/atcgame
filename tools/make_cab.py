"""The cab of the big tower, its fixed parts: the lit field in the middle of the oak ceiling and the felt round it, the rail with the hanging screens, covers of the window
columns, the engraved sill, two carpets with the compass ring, the joinery under the desks, the glass rail of the deck, the wall towards the stair, the coat wall with the lockers.
Called by tools/make_interior.py and tools/make_tower.py inside the cab frame (y = 0 is the cab floor, x east, z south). Loose things: tools/make_cab_things.py."""
import math, random
from make_tower_lib import *
import make_cab_tex as TX
from make_cab_tex import RECT3, W as A3W, H as A3H

R = random.Random(77); ALL8 = [0, 45, 90, 135, 180, 225, 270, 315]
I = None; P = None; OUT = None; panel = collide = spot = pic = None
SOFF = 3.60; IN = 3.02; TOPF = 4.10; SLY = 3.995; RINGR = .92           # felt band, edge of the raised field, its dark back, its slats, the ring in the middle
RAILD, RAILY = 6.46, 3.13

def setup(ns, interior):
    global I, P, OUT, panel, collide, spot, pic, PSIZE
    PSIZE = ns["PSIZE"]; I = interior; P, OUT, panel, collide, spot, pic = ns["props"], ns["OUT"], ns["panel"], ns["collide"], ns["spot"], ns["pic"]

def uv3(n): x, y, w, h = RECT3[n]; return ((x + 1) / A3W, (y + 1) / A3H, (x + w - 1) / A3W, (y + h - 1) / A3H)
def pic3(sc, n, w, m, curl=0.0, mat="print_cab"): x, y, pw, ph = RECT3[n]; sc.decal(w, w * ph / pw, uv3(n), mat, m, curl)

def letters(sc, text, high, deep, mat, m, font="B612-Bold.ttf", gap=1.0, lit=None):
    """Words cut from metal: capitals of a given height, standing on the baseline, middle at the origin, face towards +z."""
    f = bpy.data.fonts.load(TX.ROOT + "/assets/fonts/" + font); c = bpy.data.curves.new("t", "FONT"); c.body = text; c.font = f; c.size = high / .70; c.extrude = deep / 2; c.bevel_depth = min(.0012, deep * .1); c.bevel_resolution = 1; c.resolution_u = 4; c.space_character = gap; c.align_x = "CENTER"
    o = bpy.data.objects.new("t", c); bpy.context.collection.objects.link(o); dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=bm.faces[:]); bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bpy.data.objects.remove(o); sc.emit(bm, mat, m @ T(0, 0, deep / 2), tess=0, smooth=30)

def lamp(sc, chan, p, x, n, L, w, power):
    """Light for the bake alone: nothing of it is seen."""
    M = sc.M(); q = M @ Vector(p); r = M.to_3x3(); OUT["STRIPS"].append([chan, tuple(q), tuple(r @ Vector(x)), tuple(r @ Vector(n)), L, w, power])

def octpts(d): k = 1 / math.cos(math.radians(22.5)); return [(d * k * math.cos(math.radians(22.5 + 45 * i)), d * k * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]


# ------------------------------------------------------------------ ceiling
def ceiling(sc):
    """The concentric oak ring stays (tools/make_interior.py). Round it a band of dark felt with shadow joints; inside it the ceiling rises half a metre to radial oak slats
    in the light of a hidden line, up to a black ring in the middle."""
    keep = TESS[0]; TESS[0] = .3
    for h in ALL8:
        with sc.at(face(h)):
            # felt panels: five across, two deep, 12 mm apart, before a black back
            for d0, d1 in ((5.70, 6.54), (6.553, 7.22)):
                for k in range(5):
                    u0, u1 = -1 + .4 * k, -.6 + .4 * k; g = .006; q = [(u0 * d0 * T225 + g, d0), (u1 * d0 * T225 - g, d0), (u1 * d1 * T225 - g, d1), (u0 * d1 * T225 + g, d1)]
                    sc.prism([(a, b) for a, b in q], .016, "felt_band", T(0, SOFF - .001, 0) @ RX(-90), .004, 1, tess=.28)
            sc.boxa((-7.40 * T225, SOFF - .004, -7.60), (7.40 * T225, SOFF + .004, -7.42), "metal_dark", 0, tess=.6)
            # the black air slot along the windows, three thin blades in it
            for i in range(3): sc.boxa((-7.24 * T225, SOFF - .010, -7.262 - i * .048), (7.24 * T225, SOFF + .010, -7.254 - i * .048), "metal_dark", 0, tess=0)
            # small warm spots, deep in black rings
            for u in (-.8, -.4, 0, .4, .8):
                t = u * 6.10 * T225
                with sc.at(T(t, SOFF - .009, -6.10)): sc.lathe([(.040, .004), (.047, -.003), (.054, -.003), (.055, .003)], "metal_dark", None, 24, tess=0); sc.lathe([(0, .016), (.040, .004)][::-1], "downlight", None, 20, tess=0)
                q = sc.M() @ Vector((t, SOFF - .012, -6.10)); OUT["DOWNLIGHTS"].append([round(v, 3) for v in q] + [15.0])
            # what a ceiling needs
            if h in (45, 135, 225, 315): P.speaker(sc, 0, SOFF - .010, -6.90)
            if h in (0, 90, 180, 270): P.smoke(sc, 0, SOFF - .008, -6.90)
            for u in (-.6, .6): t = u * 6.547 * T225; sc.lathe([(0, -.030), (.009, -.030), (.010, -.026), (.003, -.024), (.004, -.010), (.016, -.004), (.017, 0)], "brass", T(t, SOFF - .008, -6.547), 16, tess=0)
            if h in (135, 270):
                t = -.8 * 6.88 * T225
                with sc.at(T(t, SOFF - .010, -6.88)): frame(sc, .44, .44, .022, .008, "alu", RX(90), .004, .002, .001, back=False, tess=0); [sc.cyl(.009, .003, "steel", T(x, -.001, 0), 14, .001, tess=0) for x in (-.232, .232)]
            if h in (22, 0, 180): sc.lathe([(0, -.058), (.030, -.050), (.048, -.028), (.052, -.006)], "smoke_glass", T(.6 * 6.9 * T225 - .5, SOFF - .008, -7.05), 26, tess=0); sc.lathe([(.052, -.010), (.064, -.008), (.066, 0)], "metal_dark", T(.6 * 6.9 * T225 - .5, SOFF - .008, -7.05), 26, tess=0)
            # ---- the edge: a light shelf hidden behind the inner oak board, a pale wall that takes the light, the raised field above
            sc.ring([(IN + .04, SOFF + .012), (IN + .24, SOFF + .012)], [0], "soffit", tess=.2)
            sc.ring([(IN + .24, SOFF + .012), (IN + .24, TOPF + .02)], [0], "soffit", tess=.10)
            L = 2 * (IN + .12) * T225 - .02; sc.boxa((-L / 2, SOFF + .016, -(IN + .145)), (L / 2, SOFF + .024, -(IN + .125)), "lamp_glow", 0, tess=0)
            lamp(sc, "b", (0, SOFF + .035, -(IN + .13)), (1, 0, 0), (0, .93, .36), L, .03, 44.0); lamp(sc, "g", (0, SOFF + .035, -(IN + .10)), (1, 0, 0), (0, .93, .36), L, .03, 18.0)
    octa(sc, IN + .25, TOPF, "felt_night", False, tess=.5)
    sc.ring([(7.62, SOFF + .055), (IN + .245, SOFF + .055)], ALL8, "felt_night", tess=.5)      # the black back of the band, its joints and the air slot: without it the sky shows between the blades
    # radial slats: 72 long ones, 72 that begin where there is room for them
    N = 72; dev = lambda a: (a + 22.5) % 45 - 22.5
    for i in range(2 * N):
        a = 360 / (2 * N) * (i + .5); r1 = (IN + .10) / math.cos(math.radians(dev(a))); r0 = RINGR + .10 if i % 2 == 0 else 1.92
        I.slat(sc, (r1 - r0, .075, .036), "oak", RY(-a) @ T(0, SLY, -(r0 + r1) / 2) @ RY(90), .002, tess=.20)
    # the ring: black steel, brass line, inside it felt with a small round lamp over the map
    sc.lathe([(RINGR - .012, TOPF), (RINGR - .012, SLY - .10), (RINGR - .004, SLY - .108), (RINGR + .092, SLY - .108), (RINGR + .10, SLY - .10), (RINGR + .10, TOPF)], "metal_dark", None, 96, tess=.3)
    sc.lathe([(RINGR + .040, SLY - .1095), (RINGR + .052, SLY - .1095)], "brass", None, 96, tess=0)
    n = 12
    for i in range(n):      # felt fins like the spokes of a wheel inside the ring
        I.slat(sc, (RINGR - .24, .11, .014), "felt_band", RY(360 / n * i) @ T((RINGR + .21) / 2, TOPF - .06, 0), .002, tess=.2)
    sc.lathe([(0, SLY - .06), (.19, SLY - .06), (.20, SLY - .05), (.20, TOPF)], "metal_dark", None, 48, tess=.2); sc.lathe([(0, SLY - .0615), (.165, SLY - .0615)], "lamp_glow", None, 48, tess=0); OUT["DOWNLIGHTS"].append([round(v, 3) for v in sc.M() @ Vector((0, SLY - .07, 0))] + [30.0])
    TESS[0] = keep


# ------------------------------------------------------------------ the rail and what hangs on it
def rail(sc):
    TESS[0] = .3; d, y = RAILD, RAILY; lo, hi = y - .10, y + .06
    for h in (270, 315, 0, 45, 90):
        with sc.at(face(h)):
            for yy, r in ((lo, .019), (hi, .015)): hl = d * T225; sc.rod((-hl, yy, -d), (hl, yy, -d), r, "metal_dark", 16, tess=.4)
            for i in range(11): t = -hl + .02 + (2 * hl - .04) * i / 10; sc.rod((t, lo, -d), (t, hi, -d), .007, "metal_dark", 8, tess=0)
            for t in (-hl * .999, -hl / 3, hl / 3) if h != 90 else (-hl * .999, -hl / 3, hl / 3, hl * .999):      # rods to the ceiling, with clamps and flanges
                sc.rod((t, hi, -d), (t, SOFF, -d), .011, "metal_dark", 14, tess=0); sc.cyl(.042, .012, "metal_dark", T(t, SOFF - .014, -d), 24, .003, tess=0); sc.rbox((.052, .235, .050), .008, "metal_dark", T(t, (lo + hi) / 2, -d), .004, tess=0); [sc.cyl(.0055, .004, "steel", T(t, yy, -d + .0265) @ RX(90), 12, .001, tess=0) for yy in (lo + .03, hi - .03)]
            # the wire basket on top with its cables
            for s in (-.045, .045): sc.rod((-hl, hi + .055, -d + s), (hl, hi + .055, -d + s), .0026, "steel", 6, tess=0)
            for i in range(26): t = -hl + .05 + (2 * hl - .1) * i / 25; sc.tube([(t, hi + .055, -d - .045), (t, hi + .020, -d - .045), (t, hi + .018, -d + .045), (t, hi + .055, -d + .045)], .0020, "steel", seg=5, tess=0)
            for k, (o, r, m) in enumerate(((-.026, .0085, "rubber"), (-.006, .0065, "rubber"), (.011, .0055, "plastic_grey"), (.026, .0075, "rubber"), (.004, .0050, "marker_blue"))):
                sc.tube([(-hl + 2 * hl * i / 24, hi + .031 + (.010 if k == 4 else 0) + .003 * math.sin(i * 1.7 + k), -d + o + .005 * math.sin(i * .9 + k * 2)) for i in range(25)], r, m, seg=7, tess=0)

def hang(sc, h, screens, y=2.80, tilt=16):
    """Screens side by side on one crossbar: two drop tubes with clamps on the rail, plates, housings with vents, plugs and a loom of cables up into the basket."""
    d = RAILD; lo, hi = RAILY - .10, RAILY + .06; TESS[0] = .3; from_ = lambda i: PSIZE[i]
    W = sum(from_(i)[0] for i, _ in screens); t0 = min(t - from_(i)[0] / 2 for i, t in screens); t1 = max(t + from_(i)[0] / 2 for i, t in screens); c = (t0 + t1) / 2; zb = -6.40; yb = y + .03
    with sc.at(face(h)):
        sc.rbox((t1 - t0 - .16, .070, .045), .010, "metal_dark", T(c, yb, zb), .004, tess=.3)
        for s in (-1, 1):
            t = c + s * (t1 - t0) * .30; sc.rbox((.052, .052, lo - yb + .05), .008, "metal_dark", T(t, (lo + yb) / 2, zb - .035) @ RX(90), .003, tess=0); sc.tube(smooth([(t, lo - .03, zb - .035), (t, lo - .01, -d + .02), (t, lo, -d)], 4), .017, "metal_dark", seg=10, tess=0); sc.rbox((.075, .060, .075), .010, "metal_dark", T(t, lo, -d), .005, tess=0)
            for q in (-.022, .022): sc.cyl(.0045, .006, "steel", T(t + q, lo - .004, -d + .0395) @ RX(90), 12, .001, tess=0)
            sc.rbox((.075, .10, .012), .006, "steel", T(t, yb, zb + .024), .002, tess=0)
        for id, t in screens:
            w, hh = from_(id); m = T(t, y, -6.30) @ RX(tilt); panel(id, m, .011, .034, r=.012)
            with sc.at(m):      # housing, vents, plate with bolts, plugs, a type label
                sc.rbox((w - .05, hh - .06, .026), .016, "plastic_black", T(0, 0, -.040), .010, 3, tess=.3); sc.rbox((w * .55, hh * .55, .022), .014, "metal_dark", T(0, -.01, -.060), .008, 3, tess=0)
                for i in range(12): sc.box((w * .40, .0035, .002), "rubber", T(0, hh * .5 - .055 - i * .0075, -.0535), 0, tess=0)
                sc.rbox((.16, .13, .012), .006, "metal_dark", T(0, 0, -.076), .003, tess=0); [sc.cyl(.0050, .005, "steel", T(a, b, -.083) @ RX(90), 10, .001, tess=0) for a in (-.05, .05) for b in (-.05, .05)]
                for i, x in enumerate((-.13, -.09, -.05)): sc.boxa((w * .27 + x, -hh * .30, -.082), (w * .27 + x + .028, -hh * .30 + .016, -.066), ("marker_blue", "plastic_grey", "rubber")[i], .002, tess=0)
                sc.box((.075, .030, .001), "print_white", T(-w * .20, -hh * .22, -.0715), 0, tess=0)
                sc.box((.010, .0022, .001), "led_green", T(w / 2 - .03, -hh / 2 - .0055, .0052), 0, tess=0)
                sc.rod((0, 0, -.080), (0, .02, -.115), .020, "metal_dark", 14, tess=0)
            q = lambda x, yy, z: tuple(m @ Vector((x, yy, z)))
            for i, x in enumerate((-.10, -.06, -.02)):      # the loom: three cables from the plugs, together over the bar, up into the basket
                s = 1 if t >= c else -1; e = c + s * (t1 - t0) * .30 - s * .05
                sc.tube(smooth([q(w * .27 + x, -hh * .30, -.082), q(w * .20 + x, -hh * .42, -.105), (t + .06 * s, yb + .02, zb - .05 - i * .008), (e, yb + .16, zb - .075 + i * .009), (e, lo + .05, -d + .05 + i * .006), (e, hi + .055, -d + .045), (e - .05, hi + .034, -d + .01)], 6), .0042 - i * .0005, ("rubber", "rubber", "plastic_grey")[i], seg=7, tess=0)
            [sc.lathe([(.014, -.004), (.0165, -.004), (.0165, .004), (.014, .004)], "strip_amber", T(c + (1 if t >= c else -1) * ((t1 - t0) * .30 - .05), yy, zb - .062 - (yy - yb - .16) * .10), 12, tess=0) for yy in ()]

def overhead(sc):
    rail(sc)
    hang(sc, 315, [("wall_field", -.45), ("wall_dep", .45)]); hang(sc, 45, [("wall_sys", -.45), ("wall_cctv", .45)])
    hang(sc, 0, [("wall_wind", -1.92), ("wall_rwy", -1.02)]); hang(sc, 0, [("weather", 1.02), ("wall_arr", 1.815)])
    with sc.at(face(0) @ T(.065, 2.94, -6.36)):      # the long clock between the pairs
        sc.rbox((.98, .22, .055), .018, "plastic_black", RX(12), .008); sc.rbox((.90, .15, .03), .012, "metal_dark", RX(12) @ T(0, 0, -.038), .006, tess=0); spot("clock_bar", RX(12) @ T(0, 0, .0290))
        for x in (-.32, .32): sc.rbox((.040, .040, .12), .006, "metal_dark", T(x, .10, -.07) @ RX(90), .003, tess=0); sc.rbox((.066, .060, .070), .010, "metal_dark", T(x, RAILY - .10 - 2.94, -.10), .005, tess=0)
        sc.tube(smooth([(.10, -.02, -.055), (.12, .06, -.10), (.05, .18, -.09), (.0, .29, -.08)], 6), .004, "rubber", seg=7, tess=0)


# ------------------------------------------------------------------ window columns, blinds, the engraved sill, wipers
def columns(sc, gd):
    """A folded cover over each corner post: charcoal wings, a face of oak between two shadow lines, a steel shoe and collar."""
    TESS[0] = .25; k = 1 / math.cos(math.radians(22.5))
    for i in range(8):
        a = math.radians(22.5 + 45 * i); c, s = math.cos(a), math.sin(a); p = lambda d, y: (d * k * c, y, d * k * s); y0, y1 = .98, 3.63; o = -.055
        beam(sc, p(gd(y0) + o, y0), p(gd(y1) + o, y1), .118, .130, "metal_dark", (c, 0, s), .016, tess=.25); beam(sc, p(gd(y0) + o - .066, y0 + .05), p(gd(y1) + o - .066, y1 - .04), .064, .016, "oak", (c, 0, s), .005, tess=.25)
        for y in (y0 + .02, y1 - .02): beam(sc, p(gd(y - .0205) + o, y - .0205), p(gd(y + .0205) + o, y + .0205), .128, .144, "steel", (c, 0, s), .012, tess=0)
        # thin steel lines that guide the shades of the two windows beside it
        for w in (-1, 1): t = Vector((-s, 0, c)) * w * .16; sc.rod(Vector(p(gd(.99) - .06, .99)) + t, Vector(p(gd(3.62) - .06, 3.62)) + t, .0022, "steel", 6, tess=0)

def sill(sc, gd):
    """The deep sill: a dark engraved shelf over the desks, sloping towards the eye, with the bearings and what lies in each direction."""
    y0, y1 = .957, .957; d0, d1 = TX.SILL_D0, TX.SILL_D1; TESS[0] = .2; m = (y0 + y1) / 2; hyp = math.hypot(d1 - d0, y1 - y0); tilt = math.degrees(math.atan2(y1 - y0, d1 - d0))
    for h in ALL8:
        rng = [(None, None)] if h != 180 else [(None, -.62), (.62, None)]
        for a, b in rng:
            sc.ring([(d0 + .004, .73), (d0 + .004, y0 - .030)], [h], "walnut", a, b); sc.ring([(d1, y1), (gd(.76) - .012, .755)], [h], "metal_dark", a, b)
            sc.ring([(d0 + .012, y0 - .034), (d0 - .004, y0 - .034), (d0 - .010, y0 - .028), (d0 - .010, y0 - .006), (d0 - .004, y0 + .001), (d0 + .004, y0 + .001)], [h], "walnut", a, b)
            for q in ([a] if a is not None else []) + ([b] if b is not None else []): sc.prism([(-d0, .76), (-d1 - .02, .76), (-d1 - .02, y1 - .0005), (-d0, y0 - .0005)], .012, "metal_dark", face(h) @ T(q, 0, 0) @ RY(90) @ S(-1, 1, -1), .002, tess=0)
        # the engraved face as a grid, cut at the corners, picture coordinates by place
        bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); u0, v0, u1, v1 = uv3("sill%d" % h); half = d1 * T225; n = 24
        for a, b in rng:
            lo_, hi_ = (a if a is not None else -half), (b if b is not None else half); rows = []
            for j in range(3):
                d = d0 + (d1 - d0) * j / 2; y = y0 + (y1 - y0) * j / 2; lim = d * T225; rows.append([(max(-lim, min(lim, lo_ + (hi_ - lo_) * i / n)), y, -d) for i in range(n + 1)])
            V = [[bm.verts.new(p) for p in r] for r in rows]
            for j in range(2):
                for i in range(n):
                    f = bm.faces.new([V[j][i], V[j][i + 1], V[j + 1][i + 1], V[j + 1][i]])
                    for l in f.loops: x, _, z = l.vert.co; l[lay].uv = (u0 + (u1 - u0) * (x / half + 1) / 2, v1 + (v0 - v1) * (-z - d0) / (d1 - d0))
        sc.emit(bm, "engraved", face(h), uv="keep", tess=0)
    # wipers outside, parked along the lower edge of the northern windows
    for h in (315, 0, 45):
        with sc.at(face(h)):
            for t, s in ((-.12, -1), (.12, 1)):
                y = .86; d = lambda y: gd(y) + .055; sc.cyl(.030, .05, "metal_dark", T(t, y, -d(y)) @ RX(90 - 15), 18, .004, tess=0); sc.rod((t, y, -d(y) - .02), (t + s * 1.25, y + .11, -d(y + .11) + .02), .011, "metal_dark", 10, tess=0); sc.rod((t + s * .55, y + .055, -d(y + .06) + .035), (t + s * 1.95, y + .165, -d(y + .165) + .035), .009, "rubber", 8, tess=0)


# ------------------------------------------------------------------ floor
WALKED = [  # where people walk: polylines in the room with the width of the path, for the worn carpet
    ([(3.7, 3.3), (3.75, 1.9), (3.9, .2), (3.6, -2.6), (2.0, -4.35), (-.4, -4.5), (-2.6, -4.1), (-3.8, -2.4), (-3.9, -.6), (-3.4, 1.6), (-2.6, 3.0), (-2.3, 4.7), (0, 5.5), (2.6, 5.3), (3.7, 4.3), (3.7, 3.3)], .42),
    ([(3.7, 4.3), (4.4, 4.2)], .5), ([(0, 5.4), (0, 7.1)], .45), ([(2.7, 1.7), (3.5, 2.3)], .4), ([(-2.7, 1.7), (-3.2, 2.3)], .4), ([(2.0, -4.35), (1.1, -5.1)], .5), ([(-.4, -4.5), (-1.6, -5.1)], .5), ([(-2.6, -4.1), (-4.2, -3.6)], .5), ([(-1.7, 2.2), (1.9, 2.2)], .3), ([(3.7, -2.4), (4.4, -3.4)], .5)]

def worn(x, z):
    k = 0.0
    for pts, w in WALKED:
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            dx, dz = bx - ax, bz - az; t = max(0, min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz))); d = math.hypot(x - ax - dx * t, z - az - dz * t); k = max(k, math.exp(-(d / w) ** 2))
    return k

def floor(sc, hole):
    """Charcoal under the desks, a warmer one where one walks, between them a steel ring with the bearings let into the carpet; boxes with sockets; the four winds."""
    d0, d1 = TX.RING_D0, TX.RING_D1
    octa(sc, d0, 0.0, "carpet_walk", True, hole, tess=.12); sc.ring([(7.24, 0), (d1, 0)][::-1], ALL8, "carpet", tess=.14)
    # a runner in petrol between two lines of brass goes round the platform, only the stair interrupts it
    w0, w1 = 4.02, 4.62; edge = hole[2] + .085      # the nosing of the top step: here the runner ends in the south-east, its way would go on over the open stair
    m = face(135); at = lambda x, z: m.inverted() @ Vector((x, 0, z)); a, b, c, d = (at(x, z) for x, z in ((w1, w1 * T225), (w0, w0 * T225), (edge, w0 * math.sqrt(2) - edge), (edge, w1 * math.sqrt(2) - edge)))
    sc.quads([[(p.x, .0028, p.z) for p in (a, b, c, d)]], "carpet_blue", m, tess=.12)
    with sc.at(m):
        for p, q in ((b, c), (a, d)): t = sorted((p.x, q.x)); sc.boxa((t[0], 0, p.z - .007), (t[1], .0042, p.z + .007), "brass", 0, tess=.5)
    for h in ALL8:
        if h in (135, 180): continue
        sc.ring([(w0, .0028), (w1, .0028)], [h], "carpet_blue", tess=.12)
        with sc.at(face(h)):
            for d in (w0, w1): L = d * T225; sc.boxa((-L, 0, -d - .007), (L, .0042, -d + .007), "brass", 0, tess=.5)
    for x in (1,):      # its end west of the stair (x runs to the west in this frame)
        with sc.at(face(180) @ T(x * (w0 + w1) / 2 * T225, 0, -(w0 + w1) / 2) @ RY(-22.5 * x)): L = (w1 - w0) / 2 / math.cos(math.radians(22.5)); sc.boxa((-.007, 0, -L), (.007, .0042, L), "brass", 0, tess=0)
    for h, t in ((315, .9), (45, -.75), (90, -1.2), (270, 1.6)):      # cable ramps from the floor boxes to the desks
        far = 5.315 if h == 90 else 6.29      # the cables of the Airfield desk go on under its rubber mat
        with sc.at(face(h) @ T(t, 0, 0)): sc.prism([(-.055, 0), (.055, 0), (.030, .011), (-.030, .011)], far - 4.95, "rubber", T(0, .0005, -(far + 4.95) / 2), .001, tess=.5); [sc.boxa((-.030, .0112, -q - .012), (.030, .0128, -q + .012), "steel", 0, tess=0) for q in (4.99, far - .05)]
    for h in ALL8:
        bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); u0, v0, u1, v1 = uv3("ring%d" % h); half = d1 * T225; n = 20; V = [[bm.verts.new((d * T225 * (2 * i / n - 1), .0022, -d)) for i in range(n + 1)] for d in (d0, d1)]
        for i in range(n):
            f = bm.faces.new([V[0][i], V[0][i + 1], V[1][i + 1], V[1][i]])
            for l in f.loops: x, _, z = l.vert.co; l[lay].uv = (u0 + (u1 - u0) * (x / half + 1) / 2, v1 + (v0 - v1) * (-z - d0) / (d1 - d0))
        sc.emit(bm, "engraved_floor", face(h), uv="keep", tess=0)
        with sc.at(face(h)):
            for d in (d0, d1): L = d * T225; sc.boxa((-L, 0, -d - .0015), (L, .0030, -d + .0015), "steel", 0, tess=0)
    for h, w in ((0, "N"), (90, "E"), (180, "S"), (270, "W")):      # letters and arrow heads of brass in the carpet
        with sc.at(face(h) @ T(0, 0, -4.80)): letters(sc, w, .17, .004, "brass", T(0, -.0015, .05) @ RX(-90)); sc.prism([(-.07, .10), (.07, .10), (0, .17)], .004, "brass", T(0, .0005, 0) @ RX(-90), 0, tess=0)
    for h, t, d in ((0, -.40, 4.81), (0, 1.75, 4.81), (315, .9, 4.81), (45, -.75, 4.81), (270, 1.6, 4.81), (90, -1.2, 4.81), (225, -.7, 4.81)):      # floor boxes: steel lid in a frame, a cord comes out of some
        with sc.at(face(h) @ T(t, 0, -d)):
            sc.rbox((.26, .26, .006), .012, "steel", T(0, .0015, 0) @ RX(-90), .002, tess=0); sc.rbox((.232, .232, .004), .006, "metal_dark", T(0, .0035, 0) @ RX(-90), .001, tess=0); sc.rbox((.220, .220, .004), .005, "alu", T(0, .0050, 0) @ RX(-90), .001, tess=0)
            sc.rbox((.092, .036, .002), .017, "metal_dark", T(0, .0066, .066) @ RX(-90), 0, tess=0); sc.rod((-.040, .0085, .066), (.040, .0085, .066), .0035, "steel", 12, tess=0); sc.rbox((.110, .022, .002), .010, "rubber", T(0, .0066, -.090) @ RX(-90), 0, tess=0)      # sunk handle, brush for the cords
            for x in (-.121, .121):
                for z in (-.121, .121): sc.cyl(.0045, .002, "metal_dark", T(x, .0052, z), 12, .0005, tess=0)


# ------------------------------------------------------------------ joinery of the desks
YL, DF, DS, SLEN = .68, 6.15, 6.40, .62; SL = math.radians(26); YE = YL + SLEN * math.sin(SL); DE = DS + SLEN * math.cos(SL)
KNEES = {315: [], 45: [(.12, 1.50)], 270: [(0.02, 1.42)]}
SPAN = {315: (.52, 2.05), 45: (-2.36, 2.35), 270: (-.32, 2.40)}

def unit(sc, a, b, kind, n):
    """One cabinet under the top, a..b along the desk. kinds: drawers, door, vent, shelf"""
    z = -(DF + .055); y0, y1 = .085, YL - .040; g = .0025; w = b - a; c = (a + b) / 2; TESS[0] = .16
    def pull(y, L=.12): sc.rod((c - L / 2, y, z + .030), (c + L / 2, y, z + .030), .0050, "brass", 10, tess=0); [sc.rod((c + s * (L / 2 - .012), y, z + .002), (c + s * (L / 2 - .012), y, z + .030), .0038, "brass", 8, tess=0) for s in (-1, 1)]
    if kind == "drawers":
        for f0, f1 in ((0, .42), (.42, .71), (.71, 1)): lo, hi = y0 + (y1 - y0) * f0 + g, y0 + (y1 - y0) * f1 - g; I.slat(sc, (w - 2 * g, hi - lo, .018), "walnut", T(c, (lo + hi) / 2, z - .009), .003, tess=.15); pull(hi - .035)
        sc.cyl(.009, .004, "brass", T(b - .045, y1 - .022, z + .002) @ RX(90), 16, .001, tess=0)
    elif kind == "door":
        I.slat(sc, (y1 - y0 - 2 * g, w - 2 * g, .018), "walnut", T(c, (y0 + y1) / 2, z - .009) @ RZ(90), .003, tess=.15); s = 1 if n % 2 else -1; x = c + s * (w / 2 - .035); sc.rod((x, y1 - .20, z + .030), (x, y1 - .06, z + .030), .005, "brass", 10, tess=0); [sc.rod((x, yy, z + .002), (x, yy, z + .030), .0038, "brass", 8, tess=0) for yy in (y1 - .19, y1 - .07)]
    elif kind == "felt":
        sc.rbox((w - 2 * g, y1 - y0 - 2 * g, .020), .006, "felt_petrol", T(c, (y0 + y1) / 2, z - .010), .005, tess=.15); [sc.box((.0035, y1 - y0 - .05, .002), "metal_dark", T(a + w * (i + 1) / 5, (y0 + y1) / 2, z + .0002), 0, tess=0) for i in range(4)]
    elif kind == "vent":
        frame(sc, w - 2 * g - .05, y1 - y0 - 2 * g - .05, .025, .016, "metal_dark", T(c, (y0 + y1) / 2, z - .004), .005, .002, .002, back=False, tess=.2); k = int((y1 - y0 - .06) / .021)
        for i in range(k): sc.box((w - .055, .013, .004), "metal_dark", T(c, y0 + .038 + i * .021, z - .012) @ RX(-32), 0, tess=0)
        sc.boxa((a + .02, y0 + .02, z - .06), (b - .02, y1 - .02, z - .05), "rubber", 0, tess=0); [sc.box((.006, .003, .002), q, T(c + (i - 1) * .022, y1 - .020, z - .0015), 0, tess=0) for i, q in enumerate(("led_green", "led_green", "led_amber"))]
    elif kind == "shelf":
        for x in (a + g + .009, b - g - .009): sc.boxa((x - .009, y0, z - .33), (x + .009, y1, z), "walnut", .002, tess=.2)
        for y in (y0 + .009, (y0 + y1) / 2, y1 - .009): sc.boxa((a + .02, y - .008, z - .33), (b - .02, y + .008, z - .004), "walnut", .002, tess=.2)
        sc.boxa((a + .01, y0, z - .34), (b - .01, y1, z - .325), "felt_petrol", 0, tess=.2); return
    sc.boxa((a + g, y0, z - .50), (b - g, y1, z - .018), "metal_dark", 0, tess=0)

PLAN = {315: ["drawers", "door", "vent"], 45: ["door", "vent", "drawers", "shelf", None, "drawers", "vent"], 270: ["felt", None, "drawers", "door"]}

def joinery(sc):
    for h, knees in KNEES.items():
        lo, hi = SPAN[h]; runs = []; x = lo; want = [[]]
        for k in PLAN[h]: want.append([]) if k is None else want[-1].append(k)
        for a, b in knees: runs.append((x, a)); x = b
        runs.append((x, hi))
        with sc.at(face(h)):
            for (a, b), kinds in zip(runs, want):
                w = (b - a) / len(kinds)
                for i, k in enumerate(kinds): unit(sc, a + i * w, a + (i + 1) * w, k, i)
                TESS[0] = .2; sc.boxa((a + .01, 0, -7.0), (b - .01, .085, -(DF + .115)), "rubber", 0, tess=.3)                 # plinth, back in the shade
                for x in (a, b):
                    if lo + .05 < x < hi - .05: sc.boxa((x - .009, .02, -6.92), (x + .009, YL - .035, -(DF + .05)), "walnut", .003)       # the cheek beside the knees
            for a, b in knees:      # where the knees go: felt with upright ribs behind, a closed channel for cables, foot rail, a line of warm light under the edge
                TESS[0] = .16; sc.boxa((a, .06, -6.90), (b, YL - .06, -6.88), "felt_petrol", 0, tess=.16); n = int((b - a) / .12)
                for i in range(1, n): sc.boxa((a + (b - a) * i / n - .006, .07, -6.882), (a + (b - a) * i / n + .006, .47, -6.868), "metal_dark", 0, tess=0)
                sc.rbox((b - a - .04, .085, .090), .012, "metal_dark", T((a + b) / 2, .545, -6.82), .005, tess=.3); [sc.box((.05, .0035, .002), "rubber", T(a + .15 + i * .09, .560, -6.7745), 0, tess=0) for i in range(int((b - a - .3) / .09))]
                x = b - .22; sc.tube(smooth([(x, .52, -6.80), (x + .01, .35, -6.78), (x - .015, .18, -6.80), (x, .01, -6.78)], 6), .017, "metal_dark", seg=10, tess=0); sc.cyl(.045, .012, "metal_dark", T(x, .006, -6.78), 22, .003, tess=0)
                for s in (.20,): sc.rod((a + .02, .16, -6.47), (b - .02, .16, -6.47), .017, "steel", 16, tess=.4); [sc.rod((q, .01, -6.47), (q, .16, -6.47), .010, "steel", 10, tess=0) for q in (a + .12, (a + b) / 2, b - .12)]; [sc.cyl(.024, .006, "steel", T(q, .003, -6.47), 18, .001, tess=0) for q in (a + .12, (a + b) / 2, b - .12)]
                I.strip(sc, (a + .05, YL - .040, -(DF + .06)), (b - .05, YL - .040, -(DF + .06)), .008, power=2.2 * (b - a))
            # the thick rounded nosing of oak
            sc.ring([(DF + .045, YL - .046), (DF - .006, YL - .046), (DF - .017, YL - .040), (DF - .023, YL - .030), (DF - .024, YL - .018), (DF - .020, YL - .006), (DF - .011, YL + .0008), (DF + .012, YL + .0014), (DF + .020, YL - .001)], [0], "walnut", lo - .015, hi + .03, tess=.14)
    # felt between the stations: a low screen that follows the slope, with an oak cap. None in the middle of a desk: the owner saw it there as a beam that sticks through
    for h, t in ((315, .56), (45, -2.334), (270, -.28)):
        with sc.at(face(h)): divider(sc, t)

def fascia(sc, slope, t0, t1, s0, s1):
    """A charcoal plate with rounded corners on the slope of a desk; its screens and keys sit in it, not beside each other on the bare top."""
    c = slope((t0 + t1) / 2, (s0 + s1) / 2); w, h = t1 - t0, s1 - s0; TESS[0] = .12
    with sc.at(c):
        sc.rbox((w, h, .012), .020, "metal_dark", T(0, 0, -.0005), .003, tess=.12)
        for sx in (-1, 1):
            for sy in (-1, 1): sc.cyl(.0050, .0024, "steel", T(sx * (w / 2 - .016), sy * (h / 2 - .016), .0060) @ RX(90), 14, .0008, tess=0)

RADIO = {"GND": (0, -.44, -38), "TWR": (0, 2.36, -40), "DEL": (315, .30, -36)}      # the small radio box beside every curved desk stands on a foot of its own on the oak ring: face, sideways, turn
def radio_at(pos): h, t, a = RADIO[pos]; return face(h) @ T(t, 1.005, -6.94) @ RY(a) @ RX(-32)      # its front; tools/make_plant.py puts the switches there
def radio_feet(sc):
    for k in RADIO:
        with sc.at(radio_at(k)): sc.rbox((.412, .156, .016), .012, "metal_dark", T(0, 0, -.009), .003, tess=0); sc.box((.10, .07, .012), "metal_dark", T(0, -.005, -.022), .002, tess=0)
        h, t, a = RADIO[k]
        with sc.at(face(h) @ T(t, .735, -6.955) @ RY(a)): sc.rbox((.17, .13, .012), .02, "metal_dark", T(0, .006, 0) @ RX(-90), .003, tess=0); sc.rod((0, .01, 0), (0, .262, 0), .014, "steel", 16, tess=0); sc.tube([(.02, .0, -.05), (.03, .06, -.055), (.012, .15, -.03), (.0, .24, -.012)], .0035, "rubber", seg=6, tess=0)

def low_cabinets(sc):
    """The oak ring under the windows: cupboards 46 cm deep behind the curved consoles and between the desks, so that no wall and no cable is seen."""
    H = .735; d0, d1 = 6.74, 7.19
    for h, a, b, show in ((270, 2.43, None, 1), (315, None, .495, 0), (315, 2.075, None, 1), (0, None, None, 0), (45, None, -2.385, 1), (45, 2.375, None, 1), (90, None, -2.01, 1)):
        TESS[0] = .16; L = d0 * T225; x0, x1 = (-L if a is None else a), (L if b is None else b)
        sc.ring([(d1, H - .034), (d0 - .012, H - .034), (d0 - .020, H - .026), (d0 - .021, H - .010), (d0 - .015, H - .002), (d0 - .006, H), (d1, H)], [h], "walnut", a, b, tess=.14)
        sc.ring([(d0 + .024, H - .034), (d0 + .024, .085)], [h], "metal_dark", a, b, tess=.3); sc.ring([(d0 + .075, .085), (d0 + .075, 0)], [h], "rubber", a, b, tess=.3); sc.ring([(d0 + .075, .085), (d0 + .0, .085)], [h], "metal_dark", a, b, tess=.3)
        with sc.at(face(h)):
            n = max(1, round((x1 - x0) / .58)); w = (x1 - x0) / n; y0, y1 = .090, H - .040
            for i in range(n):
                c = x0 + w * (i + .5); k = i % 4
                if k == 1:      # air from the machines behind
                    frame(sc, w - .056, y1 - y0 - .056, .025, .016, "metal_dark", T(c, (y0 + y1) / 2, -d0 - .004), .005, .002, .002, back=False, tess=.2)
                    for j in range(int((y1 - y0 - .07) / .024)): sc.box((w - .06, .014, .004), "metal_dark", T(c, y0 + .044 + j * .024, -d0 - .012) @ RX(-32), 0, tess=0)
                else:
                    I.slat(sc, (y1 - y0, w - .005, .018), "walnut", T(c, (y0 + y1) / 2, -d0 - .009) @ RZ(90), .003, tess=.15)
                    if show: x = c + (1 if i % 2 else -1) * (w / 2 - .035); sc.rod((x, y1 - .20, -d0 + .030), (x, y1 - .07, -d0 + .030), .005, "brass", 10, tess=0); [sc.rod((x, q, -d0), (x, q, -d0 + .030), .0038, "brass", 8, tess=0) for q in (y1 - .19, y1 - .08)]
            for q in ([x0] if a is not None else []) + ([x1] if b is not None else []): sc.boxa((q - .009, .02, -d1), (q + .009, H - .034, -d0 - .0025), "walnut", .003, tess=.2)
            collide((x0, -.2, -7.2), (x1, H, -d0 + .02))

def barograph(sc, m):
    """A brass barograph under glass: the drum turns once a week and the pen draws the pressure."""
    with sc.at(m):
        I.slat(sc, (.34, .030, .19), "oak_dark", T(0, .022, 0), .005, tess=0); [sc.cyl(.012, .010, "brass", T(x, .005, z), 14, .002, tess=0) for x in (-.14, .14) for z in (-.07, .07)]
        sc.cyl(.046, .094, "print_white", T(.075, .092, 0), 40, .001, tess=0); [sc.lathe([(.0462, y), (.0475, y + .002), (.0462, y + .004)], "brass", T(.075, 0, 0), 40, tess=0) for y in (.046, .134)]
        for i in range(12): a = math.pi * (.05 + .9 * i / 11); sc.box((.0006, .080, .0006), "strip_blue", T(.075 + .0464 * math.cos(a), .092, .0464 * math.sin(a)), 0, tess=0)
        sc.tube([(.075 + .0467 * math.cos(math.pi * (.08 + .84 * i / 24)), .092 + .010 * math.sin(i * .5) + .006 * math.sin(i * 1.3), .0467 * math.sin(math.pi * (.08 + .84 * i / 24))) for i in range(25)], .0006, "marker_blue", seg=4, tess=0)
        for i in range(7): sc.lathe([(0, .040 + i * .010), (.026, .042 + i * .010), (.028, .045 + i * .010), (.026, .048 + i * .010), (0, .050 + i * .010)], "brass", T(-.085, 0, 0), 28, tess=0)
        sc.rod((-.085, .110, 0), (-.085, .128, 0), .003, "steel", 8, tess=0); sc.rod((-.085, .126, .012), (.070, .096, .050), .0013, "steel", 6, tess=0); sc.rod((-.12, .037, -.03), (-.12, .13, -.03), .003, "brass", 8, tess=0); sc.rod((-.12, .128, -.03), (-.085, .126, .012), .002, "brass", 8, tess=0)
        for a, b in (((-.158, .083), (.158, .083)), ((-.158, -.083), (.158, -.083)), ((-.158, -.083), (-.158, .083)), ((.158, -.083), (.158, .083))): sc.box((max(abs(a[0] - b[0]), .003), .135, max(abs(a[1] - b[1]), .003)), "case_glass", T((a[0] + b[0]) / 2, .105, (a[1] + b[1]) / 2), 0, tess=0)
        sc.box((.320, .003, .170), "case_glass", T(0, .174, 0), 0, tess=0); frame(sc, .308, .158, .008, .006, "brass", T(0, .177, 0) @ RX(-90), .002, .001, .001, back=False, tess=0); [sc.rod((x, .037, z), (x, .175, z), .003, "brass", 8, tess=0) for x in (-.158, .158) for z in (-.083, .083)]

def divider(sc, t, up=.235):
    p = [(-(DF + .10), YL + .002), (-(DE + .02), YE + .002), (-(DE + .03), YE + up), (-(DS + .20), YE + up), (-(DF + .10), YL + .15)]; TESS[0] = .14
    sc.prism(p[::-1], .022, "felt_petrol", T(t, 0, 0) @ RY(90) @ S(-1, 1, -1), .006, tess=.12)
    cap = [Vector((t, y + .004, z)) for z, y in (p[4], p[3], p[2])]
    for a, b in zip(cap, cap[1:]): beam(sc, a, b, .028, .012, "oak", (0, 1, 0), .004, tess=.2)


# ------------------------------------------------------------------ the deck
def glass_run(sc, a, b, y, end=True):
    """Glass between black posts under a round oak handrail; a line of light sits under the wood. a, b: (x, z)"""
    A, B = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1])); L = (B - A).length; n = max(1, round(L / 1.15)); u = (B - A).normalized(); yaw = math.degrees(math.atan2(-u.z, u.x)); H = .90
    for i in range(n + 1):
        p = A + (B - A) * i / n; sc.rbox((.014, .046, H - .03), .003, "metal_dark", T(p.x, y + (H - .03) / 2, p.z) @ RY(yaw) @ RX(90), .002, tess=.25); sc.rbox((.075, .060, .010), .006, "metal_dark", T(p.x, y + .005, p.z) @ RY(yaw) @ RX(90), .002, tess=0)
    for i in range(n):
        c = A + (B - A) * (i + .5) / n; w = L / n - .040; sc.box((w, H - .15, .010), "clear_glass", T(c.x, y + .045 + (H - .15) / 2, c.z) @ RY(yaw), .001, tess=0)
        for s in (-1, 1):
            for yy in (.13, .70): sc.rbox((.034, .042, .024), .005, "steel", T(c.x, y + yy, c.z) @ RY(yaw) @ T(s * (w / 2 - .004), 0, 0), .003, tess=0)
    m = T((A.x + B.x) / 2, y + H, (A.z + B.z) / 2) @ RY(yaw); sc.prism(rrect(.062, .044, .020, 5), L + .05, "oak", m @ RY(90), .003, tess=.2)
    I.strip(sc, tuple(A + u * .06 + Vector((0, y + H - .0245, 0))), tuple(B - u * .06 + Vector((0, y + H - .0245, 0))), .008, power=2.0 * L)
    M = sc.M() @ m; OUT["BOXES"].append(["glass", [round(L + .05, 4), H + .02, .06], [round(v, 4) for v in (*(M @ Vector((0, -H / 2, 0))), *M.to_3x3().transposed()[0], *M.to_3x3().transposed()[1], *M.to_3x3().transposed()[2])]])

def deck_rail(sc):
    x0, x1, z0, z1, c = I.PLAT; y = I.PH; k = .065; e = .5858 * k; TESS[0] = .25
    for a, b in (((x0 + c - k + e + .02, z0 + k), (x1 - c + k - e - .02, z0 + k)), ((x1 - c + e, z0 + k + .02), (x1 - k - .02, z0 + c - e)), ((x1 - k, z0 + c - e + .02), (x1 - k, z1 - c - .03)), ((x0 + k, z1 - c - .03), (x0 + k, z0 + c - e + .02)), ((x0 + k + .02, z0 + c - e), (x0 + c - e, z0 + k + .02)), ((x1 - c - .04, z1 - k), (x0 + c + .04, z1 - k))): glass_run(sc, a, b, y)

def rug(sc, m, w, d):
    """Woven rug: petrol field, a pale line and a warm band along the edge, short fringes."""
    with sc.at(m):
        sc.rbox((w, d, .010), .02, "rug_dark", T(0, .005, 0) @ RX(-90), .004, tess=.2); sc.rbox((w - .16, d - .16, .002), .01, "wool", T(0, .0105, 0) @ RX(-90), 0, tess=.2); sc.rbox((w - .24, d - .24, .002), .01, "velvet", T(0, .0114, 0) @ RX(-90), 0, tess=.2); sc.rbox((w - .62, d - .62, .002), .01, "linen", T(0, .0122, 0) @ RX(-90), 0, tess=.2); sc.rbox((w - .66, d - .66, .002), .01, "velvet", T(0, .0130, 0) @ RX(-90), 0, tess=.2)
        for s in (-1, 1):
            for i in range(int(d / .022)): z = -d / 2 + .02 + i * .022; sc.boxa((s * w / 2, .0015, z), (s * (w / 2 + .035 + .006 * math.sin(i * 2.3)), .004, z + .009), "linen", 0, tess=0)


def deck_things(sc):
    """What makes the deck a place to work: a woven rug under the desk of the boss, an armchair and a small table for the deputy, a low oak cupboard with the things one wants near."""
    y = I.PH; TESS[0] = .15
    rug(sc, T(-.11, y, -1.92), 3.70, 2.30)
    P.side_table(sc, T(2.52, y, -.86)); collide((2.34, y - .1, -1.04), (2.70, y + .46, -.68)); P.mug(sc, T(2.64, y + .46, -.90), "terracotta", 40)
    with sc.at(T(-2.70, y, -.98) @ RY(90)):      # long side on x, doors towards the middle of the room
        L, D, H = 1.62, .40, .56; sc.boxa((-L / 2 + .02, .06, -D / 2 + .012), (L / 2 - .02, H - .02, D / 2 - .016), "metal_dark", 0, tess=.2); I.slat(sc, (L, .028, D), "walnut", T(0, H - .006, 0), .004, tess=.14)
        for s in (-1, 1): I.slat(sc, (H - .03, .022, D - .01), "walnut", T(s * (L / 2 - .011), (H - .03) / 2 + .01, 0) @ RZ(90), .003, tess=.15); sc.boxa((s * (L / 2 - .25) - .012, 0, -D / 2 + .05), (s * (L / 2 - .25) + .012, .06, D / 2 - .05), "metal_dark", .002, tess=0)
        w = (L - .06) / 3
        for i in range(3):
            x = -L / 2 + .03 + w * (i + .5)
            if i == 1:
                for k in range(2): I.slat(sc, (w - .006, .222, .016), "walnut", T(x, .075 + .111 + k * .228, D / 2 - .008), .003, tess=.15); sc.rod((x - .06, .245 + k * .228, D / 2 + .024), (x + .06, .245 + k * .228, D / 2 + .024), .0048, "brass", 10, tess=0)
            else: sc.rbox((w - .006, .45, .016), .005, "felt_petrol", T(x, .30, D / 2 - .008), .003, tess=.15); sc.rod((x + (.18 if i == 0 else -.18), .40, D / 2 + .022), (x + (.18 if i == 0 else -.18), .48, D / 2 + .022), .0048, "brass", 10, tess=0)
        collide((-L / 2, -.1, -D / 2), (L / 2, H + .01, D / 2)); h = H + .008
        P.shade_lamp(sc, T(-.62, h, -.03), .40, .115, 3.4, False); P.model_plane(sc, T(.52, h, .02) @ RY(24)); P.books(sc, T(.10, h, -.04), 5)

# ------------------------------------------------------------------ the wall towards the stair
W0, W1, WH = -1.62, 1.92, 2.46
def wall(sc, z, x0, x1, whole):
    """Oak-slatted wall between room and stair: name of the airport in metal, two clocks, the duty board, a shelf unit at its east end. z = the plane of the stair opening."""
    TESS[0] = .22; f = z - .12; S0 = 1.00                       # the shelves begin here
    sc.boxa((W0, 0, f), (W1, WH, z - .005), "plaster", .006); sc.boxa((W0 - .02, WH, f - .06), (W1 + .02, WH + .04, z + .012), "oak", .006); sc.boxa((W0 - .01, 0, f - .012), (W1 + .01, .09, f + .02), "rubber", .003); collide((W0, -.3, f), (W1, WH, z)); collide((S0 - .02, -.3, f - .24), (W1 + .02, 1.96, f))
    sc.boxa((W0 + .01, .09, f - .004), (S0, WH - .005, f + .001), "felt_night", 0, tess=.2); n = 58; pw = (S0 - W0 - .02) / n
    for i in range(n):
        xc = W0 + .01 + (i + .5) * pw; parts = ((.095, 1.215), (1.545, WH - .004)) if abs(xc + 1.51) < .12 else ((.095, WH - .004),)      # a gap for the fire alarm (tools/make_plant.py fire_cab)
        for lo, hi in parts: sc.boxa((xc - pw / 2 + .009, lo, f - .030), (xc + pw / 2 - .009, hi, f - .003), "oak", .003, tess=.22)
    sc.rbox((.25, .32, .012), .008, "metal_dark", T(-1.51, 1.38, f - .010), .003, tess=0)
    for x in (W0 + .06, W1 - .06): pass
    I.strip(sc, (W0 + .06, WH - .006, f - .046), (W1 - .06, WH - .006, f - .046), .010, power=16.0)                                    # light from the cornice down the slats
    with sc.at(T(0, 0, z - .005)):                              # the back, seen from the stair: petrol felt, the chart of the field with a lamp over it, two posters
        n = 4; pw = (W1 - W0 - .04) / n
        for i in range(n): sc.box((pw - .008, WH - .12, .016), "felt_petrol", T(W0 + .02 + (i + .5) * pw, .10 + (WH - .12) / 2, .008), .004, tess=.2)
        for n_, w, h, x, y, q in (("diagram", 1.29, .86, -.55, 1.50, 0), ("post1", .39, .52, .62, 1.52, 1), ("post2", .39, .52, 1.24, 1.52, 1)):
            frame(sc, w, h, .024, .024, "walnut", T(x, y, .042), r=.004, lip=.006); (pic3 if q else lambda s_, *a_: pic(*a_))(sc, n_, w, T(x, y, .0405))
        sc.rod((-.95, 2.10, .16), (-.15, 2.10, .16), .011, "brass", 14, tess=0); [sc.tube([(x, 2.02, .018), (x, 2.12, .05), (x, 2.10, .16)], .005, "brass", seg=8) for x in (-.80, -.30)]; I.strip(sc, (-.94, 2.088, .16), (-.16, 2.088, .16), .010, power=5.0)
    with sc.at(T(0, 0, f - .031) @ RY(180)):                    # the wall face: x runs the other way
        letters(sc, "HALDEN TOWER", .150, .016, "brass", T(.03, 2.165, .010), gap=1.12); [sc.rod((.03 + q, 2.23, 0), (.03 + q, 2.23, .012), .004, "steel", 8, tess=0) for q in (-.6, 0, .6)]
        panel("staffing", T(1.02, 1.52, .024), depth=.03); sc.rbox((.70, .51, .02), .010, "metal_dark", T(1.02, 1.52, .008), .003, tess=.2)
        sc.box((1.36, .81, .012), "alu", T(-.17, 1.48, .004), .004); pic("whiteboard", 1.30, T(-.17, 1.48, .0112), mat="print_gloss"); sc.box((.9, .02, .05), "alu", T(-.17, 1.065, .03), .003)
        for i, c in enumerate(("plastic_black", "marker_blue", "red")): sc.rod((-.45 + i * .16, 1.083, .035), (-.33 + i * .16, 1.083, .035), .008, c, 8)
        sc.rbox((.12, .05, .03), .008, "plastic_grey", T(.12, 1.092, .035), .004)
        for n_, w, x, y, r in (("roster", .27, 1.18, 1.03, 1), ("doodle", .22, .70, .84, -3), ("freqs", .19, -.62, .84, 1), ("notam", .19, -.36, .84, -1.5)): pic(n_, w, T(x, y, .003) @ RZ(r), .01); P.pin(sc, T(x, y + w * __import__("make_tower_tex").RECT[n_][3] / __import__("make_tower_tex").RECT[n_][2] / 2 - .012, .006))
        pic3(sc, "rota", .30, T(.10, .86, .003) @ RZ(.6), .006); P.pin(sc, T(.10, .955, .006)); pic3(sc, "map", .42, T(1.10, .72, .003), .004)
        for i, k in enumerate(("clock_local", "clock_utc")):    # two round clocks beside the name; the hands are the game's (tower/cab_life.gd)
            with sc.at(T(1.36 - i * .33, 2.21, .006)):
                with sc.at(RX(90)): sc.lathe([(.128, 0), (.140, .004), (.143, .030), (.136, .037), (.128, .031)], "metal_dark", None, 44, tess=0); sc.lathe([(0, .010), (.130, .010)][::-1], "plastic_white", None, 44, tess=0)
                disc3(sc, k, .127, T(0, 0, .0112)); spot("cab_" + k, T(0, 0, .0125))
    # shelves: oak boxes on black sides, lit from above; what stands in them comes with the loose things
    with sc.at(T((S0 + W1) / 2, 0, f)):
        w = W1 - S0; dp = .235
        for x in (-w / 2, 0, w / 2): sc.boxa((x - .010, .09, -dp), (x + .010, 1.96, 0), "metal_dark", .003, tess=.25)
        sc.boxa((-w / 2, .09, -.012), (w / 2, 1.96, -.002), "felt_petrol", 0, tess=.2)
        for i, y in enumerate(SHELVES): I.slat(sc, (w + .021, .026, dp + .012), "walnut", T(0, y, -dp / 2 - .002), .004, tess=.2)
        for y in SHELVES[2:]: I.strip(sc, (-w / 2 + .03, y - .0145, -dp + .035), (w / 2 - .03, y - .0145, -dp + .035), .008, power=3.2)
        for s in (-1, 1): I.slat(sc, (w / 2 - .014, .40, .016), "walnut", T(s * w / 4, .30, -dp - .002), .003, tess=.15); sc.rod((s * .045, .40, -dp - .034), (s * .045, .48, -dp - .034), .005, "brass", 10, tess=0); [sc.rod((s * .045, yy, -dp - .008), (s * .045, yy, -dp - .034), .0038, "brass", 8, tess=0) for yy in (.41, .47)]
    return W1

SHELVES = [.103, .515, .875, 1.235, 1.595, 1.947]

def disc3(sc, n, r, m, mat="print_cab"):
    """A round piece of a picture."""
    u0, v0, u1, v1 = uv3(n); bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); c = bm.verts.new((0, 0, 0)); N = 40; ring = [bm.verts.new((r * math.cos(2 * math.pi * i / N), r * math.sin(2 * math.pi * i / N), 0)) for i in range(N)]
    for i in range(N):
        f = bm.faces.new([c, ring[i], ring[(i + 1) % N]])
        for l in f.loops: l[lay].uv = ((u0 + u1) / 2 + (u1 - u0) * .485 * l.vert.co.x / r, (v0 + v1) / 2 - (v1 - v0) * .485 * l.vert.co.y / r)
    sc.emit(bm, mat, m, uv="keep", tess=0)


# ------------------------------------------------------------------ the south side of the stair: coats, lockers, keys
def coat_wall(sc, z, x0):
    """The back of the stair rail as a hall: oak boards with hooks and jackets, a shelf for helmets, four lockers, a mirror. z = the plane of the rail."""
    TESS[0] = .2; a, b, H = -1.60, 1.62, 2.02
    with sc.at(T(0, 0, z)):
        sc.boxa((a, 0, .0), (b, H, .045), "plaster", .004); sc.boxa((a - .015, H, -.012), (b + .015, H + .035, .11), "oak", .005); sc.boxa((a, 0, .043), (b, .10, .056), "rubber", .002); collide((a, -.3, 0), (b, H, .05))
        x = a + .012; L1 = .14; sc.boxa((a + .01, .10, .044), (L1, H - .01, .047), "felt_petrol", 0, tess=.2)
        while x < L1 - .03: I.slat(sc, (H - .125, .052, .018), "oak", T(x + .026, .105 + (H - .125) / 2, .058) @ RZ(90), .003, tess=.22); x += .076
        I.strip(sc, (a + .05, H - .004, .085), (b - .05, H - .004, .085), .010, power=13.0)
        # hat shelf of steel rods over a row of hooks
        for q in (.10, .16, .22, .28): sc.rod((a + .10, 1.80, q), (L1 - .05, 1.80, q), .006, "metal_dark", 8, tess=0)
        for x in (a + .14, -.72, L1 - .09): sc.tube([(x, 1.70, .062), (x, 1.79, .07), (x, 1.79, .30)], .008, "metal_dark", seg=8, tess=0)
        I.slat(sc, (L1 - a - .10, .10, .020), "oak_dark", T((a + L1) / 2, 1.62, .078), .004, tess=.2); hooks = [a + .20 + i * .235 for i in range(7)]
        for x in hooks: sc.tube(smooth([(x, 1.605, .086), (x, 1.595, .115), (x, 1.61, .140), (x, 1.645, .148)], 4), .0055, "brass", seg=8, tess=0); sc.lathe([(0, -.009), (.009, 0), (0, .009)], "brass", T(x, 1.648, .148), 12, tess=0); sc.cyl(.014, .006, "brass", T(x, 1.62, .090) @ RX(90), 16, .001, tess=0)
        for i, m, w, h, s in ((0, "fabric_dark", .44, .80, 11), (1, "hivis", .44, .66, 12), (2, "fabric_petrol", .46, .84, 13), (4, "hivis", .44, .64, 15), (5, "leather_tan", .43, .70, 16)): P.coat(sc, T(hooks[i], 1.625, .165) @ RY(R.uniform(-9, 9)), m, w, h, s, m != "hivis")
        # lockers, blue-grey steel, with name plates
        for i in range(4):
            with sc.at(T(L1 + .20 + i * .365, 0, .255)):
                sc.boxa((-.18, .08, -.205), (.18, 1.86, .16), "cabinet", .004, tess=.25); sc.boxa((-.176, .085, .16), (.176, 1.855, .176), "locker_blue", .004, tess=.22); sc.boxa((-.17, 0, -.19), (.17, .08, .13), "rubber", 0, tess=0)
                for j in range(5): sc.boxa((-.075, 1.66 + j * .024, .1755), (.075, 1.669 + j * .024, .1772), "rubber", 0, tess=0); sc.boxa((-.075, .20 + j * .024, .1755), (.075, .209 + j * .024, .1772), "rubber", 0, tess=0)
                sc.rbox((.022, .11, .014), .005, "steel", T(.135, 1.02, .183), .003, tess=0); sc.cyl(.012, .008, "steel", T(.135, .92, .179) @ RX(90), 16, .002, tess=0)
                pic3(sc, ("lock1", "lock2", "lock3", "lock1")[i], .085, T(0, 1.58, .1775))
        sc.boxa((L1 + .02, 1.865, .05), (L1 + 1.45, 1.885, .43), "oak", .003); collide((L1 + .01, -.2, .0), (L1 + 1.47, 1.88, .435)); collide((a, .9, 0), (L1, 1.9, .24))
        # a bench under the coats with shoes beneath
        I.slat(sc, (L1 - a - .14, .045, .30), "oak", T((a + L1) / 2 - .02, .44, .225), .006, tess=.18)
        for x in (a + .16, L1 - .20): sc.boxa((x - .012, 0, .09), (x + .012, .42, .36), "metal_dark", .003, tess=.2)
        collide((a + .04, -.2, .05), (L1 - .05, .46, .375))
        for x, t in ((-1.25, 6), (-.62, -8), (-.12, 4)): shoes(sc, T(x, 0, .23) @ RY(t))

def shoes(sc, m, mat="leather"):
    with sc.at(m):
        for s in (-1, 1):
            f = lambda u, v, s=s: ((.040 - .008 * math.cos(2 * math.pi * u)) * math.cos(2 * math.pi * u) * (1 - .25 * v) + s * .058, .012 + .085 * v * (1 - .35 * math.sin(2 * math.pi * u)), .130 * math.sin(2 * math.pi * u) * (1 - .30 * v) - .02 * v)
            sc.surf(f, 20, 5, mat, None, closed_u=True, tess=0, smooth=70); sc.prism([(s * .058 + .036 * math.cos(2 * math.pi * i / 16), .134 * math.sin(2 * math.pi * i / 16)) for i in range(16)], .012, "rubber", T(0, .006, 0) @ RX(90), .002, tess=0)


# ------------------------------------------------------------------ fire point beside the balcony door
def fire_point(sc):
    with sc.at(T(-1.30, 0, 7.052) @ RY(180)):
        sc.rbox((.56, 1.06, .012), .012, "red", T(0, 1.02 - .30, .006), .003, tess=.2); pic3(sc, "fire", .30, T(0, 1.42 - .30, .0135));
        sc.rbox((.20, .28, .06), .010, "red", T(-.13, .95 - .30, .044), .006, tess=0); sc.box((.13, .035, .002), "print_white", T(-.13, 1.02 - .30, .0752), 0, tess=0); [sc.boxa((-.17 + q, .74 - .30, .055), (-.145 + q, .82 - .30, .062), "plastic_black", .002, tess=0) for q in (0, .055)]
