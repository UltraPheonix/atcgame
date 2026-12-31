"""Builds the floors below the cab and the radar room: 10 (computers), 9 (monitoring centre), 8 (break room), B (plant hall), the lift, the
landing on 11, and the roof deck. Same kit, props and materials as tools/make_tower.py, with its own light bake.
   python3 tools/make_floors.py [--only=9,8,lift] [--samples=64] [--nobake] [--tex]     -> assets/floors/*.glb, assets/floors/print.png, floors/layout.gd
Coordinates as in the tower: x east, z south, y up, metres from Airport.TOWER_POS. The plan is in ROOMS.md."""
import json, math, os, random, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_tower as mt
import make_grain as mg
import make_merge
from make_tower_lib import *
import make_tower_props as P
import make_interior as I
from make_floors_print import RECT3, SIZE3, draw_atlas

ROOT = mt.ROOT; sc = mt.sc; OUT = mt.OUT; pic, panel, spot, collide, g3 = mt.pic, mt.panel, mt.spot, mt.collide, mt.g3
I.setup(vars(mt)); P.pic = pic
R = random.Random(9)
Y = {"10": 41.2, "9": 36.9, "8": 32.6, "B": -36.0, "11": 45.5}
A = 7.20                                     # inner face of the outer wall
W = .06                                      # half a partition
LIFT_X, STAIR_X, LZ = -5.15, -3.2, 4.05      # lift and stairs doors in the wall z 4.05
LW, LH = .92, 2.10
CAR = (-5.78, -4.53, 4.17, 5.62, 2.30)       # inside of the cabin: x0, x1, z0, z1, height
WIN = {"9": (1.25, 2.35), "8": (.85, 2.45)}
# windows: face -> [(t0, t1)]; face 90 looks east (t runs south), face 270 looks west (t runs north), 135 south-east
PANES = {"9": {270: [(-2.70, -1.62), (-1.18, 2.70)], 315: [(-2.70, 2.70)], 45: [(-2.70, 2.70)], 90: [(-2.70, 1.18), (1.62, 2.70)], 135: [(-2.5, 2.5)]},
         "8": {270: [(-2.70, -1.62), (-1.18, 2.70)], 315: [(-2.70, 2.70)], 0: [(-2.70, 2.70)], 45: [(-2.70, 2.70)], 90: [(-2.70, 1.18), (1.62, 2.70)], 135: [(-2.5, 2.5)]}}
mt.PSIZE.update({"mon_net": (.68, .425), "mon_power": (.74, .41625), "mon_cam": (.74, .4625), "mon_airport": (.72, .45), "mon_log": (.56, .35), "mon_sys": (.56, .35), "mon_list": (.56, .35), "mon_load": (.56, .35), "mon_cam2": (.56, .35), "mon_cam3": (.56, .35),
    "mon_wx": (.4667, .35), "mon_field": (.56, .35), "mon_line": (.24, .18), "vid_air": (2.56, .72), "vid_status": (2.56, .72), "vid_cctv": (1.28, .72), "vid_rwy": (1.28, .72), "vid_arr": (1.28, .72), "vid_wind": (1.28, .72),
    "brief_wall": (2.0, 1.125), "arch_tape": (.62, .3875), "break_tv": (1.3, .73125), "train_desk": (.68, .425)})
mt.ALBEDO.update({"lino": .30, "ceil_night": .12, "print3": .55, "oak_mid": .28, "soffit": .42, "felt_night": .02, "tile": .3, "leather_green": .06, "leather_tan": .16, "velvet": .06, "cabinet_green": .12, "wool": .2, "terracotta": .2, "oak_dark": .1, "concrete": .38, "strip_amber": .45, "fabric_blue": .12, "metal_dark": .07, "steel": .4})
C8 = math.cos(math.radians(22.5)); OCTO = [(A / C8 * math.cos(math.radians(22.5 + 45 * i)), A / C8 * math.sin(math.radians(22.5 + 45 * i))) for i in range(-4, 4)]
DOORS = {}; SITS = {}


# ================================================================== small helpers
def p3(n, w, m, curl=0.0):
    x, y, pw, ph = RECT3[n]; a, b = SIZE3; sc.decal(w, w * ph / pw, ((x + 1) / a, (y + 1) / b, (x + pw - 1) / a, (y + ph - 1) / b), "print3", m, curl)
def h3(n, w): return w * RECT3[n][3] / RECT3[n][2]
def clip(poly, ax, lim, less):
    out = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        ia, ib = ((a[ax] <= lim) == less, (b[ax] <= lim) == less)
        if ia: out.append(a)
        if ia != ib: t = (lim - a[ax]) / (b[ax] - a[ax]); out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out
def cut(poly, x0=None, x1=None, z0=None, z1=None):
    for ax, lim, less in ((0, x0, False), (0, x1, True), (1, z0, False), (1, z1, True)):
        if lim is not None: poly = clip(poly, ax, lim, less)
    return poly

def hflat(pts, y, mat, up=True, tess=None):
    """Horizontal polygon through (x, z) points."""
    bm = bmesh.new(); f = bm.faces.new([bm.verts.new((p[0], y, p[1])) for p in pts]); f.normal_update()
    if (f.normal.y > 0) != up: f.normal_flip()
    sc.emit(bm, mat, tess=tess)

def wall(a, b, y0, y1, mat, holes=(), tess=None):
    """Upright wall from a to b (x, z); its front is on the right hand when walking from a to b. holes: (s0, s1, y0, y1)."""
    a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1])); L = (b - a).length; d = (b - a) / L; n = Vector((-d.z, 0, d.x))
    xs = sorted({0.0, L, *[h[0] for h in holes], *[h[1] for h in holes]}); ys = sorted({y0, y1, *[min(max(v, y0), y1) for h in holes for v in h[2:]]})
    m = Matrix((d, Vector((0, 1, 0)), n)).transposed().to_4x4(); m.translation = a; bm = bmesh.new()
    for x0, x1 in zip(xs, xs[1:]):
        for q0, q1 in zip(ys, ys[1:]):
            if any(h[0] - 1e-4 <= x0 and x1 <= h[1] + 1e-4 and h[2] - 1e-4 <= q0 and q1 <= h[3] + 1e-4 for h in holes): continue
            bm.faces.new([bm.verts.new(v) for v in ((x0, q0, 0), (x1, q0, 0), (x1, q1, 0), (x0, q1, 0))])
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5); sc.emit(bm, mat, m, tess=tess); return m

def room(poly, H=3.0, floor="carpet", top="soffit", side="plaster", low=None, lowh=1.0, skirt="rubber", holes=(), styles={}):
    """Floor, ceiling and walls of a convex room; poly runs clockwise seen from above. holes: (p, q, y0, y1, kind), kind "door" or "glass".
    styles: {edge number: (upper, lower)} for single walls."""
    if floor: hflat(poly, 0, floor)
    if top: hflat(poly, H, top, False)
    for i, (a, b) in enumerate(zip(poly, poly[1:] + poly[:1])):
        va, vb = Vector(a), Vector(b); L = (vb - va).length
        if L < .02: continue
        d = (vb - va) / L; hs = []
        for p, q, y0, y1, kind in holes:
            sp, sq = (Vector(p) - va), (Vector(q) - va)
            if abs(sp.x * d.y - sp.y * d.x) < .13 and abs(sq.x * d.y - sq.y * d.x) < .13:
                s0, s1 = sorted((sp.dot(d), sq.dot(d)))
                if s0 > -.02 and s1 < L + .02: hs.append((max(s0, 0), min(s1, L), y0, y1, kind))
        up, lo = styles.get(i, (side, low)); cuts = [h[:4] for h in hs]
        if lo: m = wall(a, b, lowh, H, up, cuts); wall(a, b, 0, lowh, lo, cuts); 
        else: m = wall(a, b, 0, H, up, cuts)
        run = [0.0]
        for h in sorted(h for h in cuts if h[2] < .05): run += [h[0], h[1]]
        run.append(L)
        for s0, s1 in zip(run[::2], run[1::2]):
            if s1 - s0 > .02: sc.box((s1 - s0, .09, .012), skirt, m @ T((s0 + s1) / 2, .045, .005), .003, tess=.3); collide((s0, -.2, -.10), (s1, H, 0), m) if not any(h[4] == "glass" and h[0] >= s0 - .01 and h[1] <= s1 + .01 for h in hs) else holed(s0, s1, H, [h for h in hs if h[4] == "glass" and h[0] >= s0 - .01 and h[1] <= s1 + .01], m)
        for h in hs:
            if h[4] == "door": collide((h[0], h[3], -.10), (h[1], H, 0), m)

def holed(s0, s1, H, hs, m):
    """Wall with windows to bump into: glass lets the eye through."""
    x = s0
    for h in sorted(hs):
        if h[0] - x > .02: collide((x, -.2, -.10), (h[0], H, 0), m)
        collide((h[0], -.2, -.10), (h[1], h[2], 0), m); collide((h[0], h[3], -.10), (h[1], H, 0), m); collide((h[0], h[2], -.10), (h[1], h[3], 0), m, "glass"); x = h[1]
    if s1 - x > .02: collide((x, -.2, -.10), (s1, H, 0), m)

def pane_holes(lv):
    y0, y1 = WIN[lv]; out = []
    for h, l in PANES[lv].items():
        for t0, t1 in l: p, q = face(h) @ Vector((t0, 0, -A)), face(h) @ Vector((t1, 0, -A)); out.append(((p.x, p.z), (q.x, q.z), y0, y1, "glass"))
    return out

def windows(lv, trim="oak_mid"):
    y0, y1 = WIN[lv]; keep = sc.group
    for h, l in PANES[lv].items():
        for t0, t1 in l:
            c, w = (t0 + t1) / 2, t1 - t0
            with sc.at(face(h)):
                sc.boxa((t0 - .02, y0 - .035, -7.46), (t1 + .02, y0, -(A - .045)), "oak", .004); sc.boxa((t0 - .02, y1, -7.46), (t1 + .02, y1 + .02, -A), "plaster_dark", 0)
                for x in (t0, t1): sc.boxa((min(x, x + (.02 if x > c else -.02)), y0, -7.46), (max(x, x + (.02 if x > c else -.02)), y1, -A), "plaster_dark", 0)
                for a, b in (((t0 - .05, y1), (t1 + .05, y1 + .05)), ((t0 - .05, y0), (t0, y1)), ((t1, y0), (t1 + .05, y1))): sc.boxa((a[0], a[1], -(A + .002)), (b[0], b[1], -(A - .014)), trim, .003)
                n = max(1, round(w / 1.2))
                for k in range(n + 1): x = t0 + w * k / n; sc.boxa((x - .022, y0, -7.44), (x + .022, y1, -7.37), "metal_dark", .004)
                for y in (y0 + .015, y1 - .015): sc.boxa((t0, y - .015, -7.44), (t1, y + .015, -7.37), "metal_dark", .003)
                sc.group = "glass"
                for side, o in ((0, 7.398), (1, 7.412)): q = [(t0, y0, -o), (t1, y0, -o), (t1, y1, -o), (t0, y1, -o)]; sc.quads([q if side == 0 else q[::-1]], ("glass_in" if side == 0 else "glass_out") + "_low", smooth=1, tess=0)
                sc.group = keep

def battens(a, b, y0, y1, step=.085, mat="oak_mid", felt=True, off=0.0):
    """Upright oak battens on dark felt along a wall from a to b (front on the right hand)."""
    a, b = Vector((a[0], 0, a[1])), Vector((b[0], 0, b[1])); L = (b - a).length; d = (b - a) / L; m = Matrix((d, Vector((0, 1, 0)), Vector((-d.z, 0, d.x)))).transposed().to_4x4(); m.translation = a
    if felt: sc.box((L, y1 - y0, .010), "felt_night", m @ T(L / 2, (y0 + y1) / 2, .005 + off), 0, tess=.4)
    n = int(L / step)
    for i in range(n): I.slat(sc, (y1 - y0, .034, .026), mat, m @ T((i + .5) * L / n, (y0 + y1) / 2, .022 + off) @ RZ(90), .0015, tess=.4)
    for y in (y0, y1): sc.box((L, .022, .036), mat, m @ T(L / 2, y, .018 + off), .002, tess=.4)

def on_wall(x, z, h): return T(x, 0, z) @ RY({"N": 0, "S": 180, "E": -90, "W": 90}[h])          # frame whose +z looks away from a wall that stands on that side of the room

def lights(pts, H, power=40, floor_y=0.0, fill=9.0):
    """Round ceiling lamps. fill: soft light on the ceiling above them, for what a real room gets back from its walls and floor."""
    for x, z in pts: P.downlight(sc, x, H - .012, z); sc.cyl(.066, .004, "downlight", T(x, H - .0225, z), 28, tess=0); q = sc.M() @ Vector((x, H - .02, z)); OUT["DOWNLIGHTS"].append([q.x, q.y, q.z, power]); q2 = sc.M() @ Vector((x, H - .75, z)); OUT["STRIPS"].append(["g", tuple(q2), (1, 0, 0), (0, 1, 0), .9, .9, fill]) if fill else None

def batten_lamp(x, z, L=1.25, turn=0, H=3.0, power=46, drop=0.0):
    """Long workshop lamp under the ceiling."""
    with sc.at(T(x, H - drop, z) @ RY(turn)):
        sc.boxa((-L / 2, -.055, -.05), (L / 2, -.002, .05), "plastic_white", .008, tess=.3); sc.prism(rrect(.082, .030, .013, 4), L - .04, "downlight", T(0, -.064, 0) @ RY(90), .003, tess=0)
        for s in (-1, 1): sc.boxa((s * L / 2 - .012, -.084, -.052), (s * L / 2 + .012, -.002, .052), "plastic_grey", .005, tess=0)
        if drop:
            for s in (-1, 1): sc.rod((s * L * .4, 0, 0), (s * L * .4, drop, 0), .004, "steel", 6, tess=0)
        q = sc.M() @ Vector((0, -.09, 0)); OUT["STRIPS"].append(["g", tuple(q), tuple(sc.M().to_3x3() @ Vector((1, 0, 0))), (0, -1, 0), L, .07, power])

def frame_pic(n, w, m, mat="oak_dark", mount=.05, own=True):
    """Picture in a wooden frame with a paper mount; m: middle of the picture, looking along +z."""
    h = h3(n, w) if own else w * mt.RECT[n][3] / mt.RECT[n][2]
    with sc.at(m):
        sc.box((w + mount * 2, h + mount * 2, .006), "print_white", T(0, 0, .006), 0, tess=.2); frame(sc, w + mount * 2, h + mount * 2, .022, .026, mat, T(0, 0, .018), .003, .004, back=False, tess=.3)
        (p3 if own else pic)(n, w, T(0, 0, .0105)); sc.box((w + mount * 2, h + mount * 2, .002), "clear_glass", T(0, 0, .017), 0, tess=0)

def doorway(id, x, z, side, width, name, slide, leaf_side=1, H=2.12):
    """Opening in a partition with an oak lining and a sliding door that hangs on a rail. x, z: middle on the centre line of the wall; the
    door hangs on the side the frame +z looks to; slide: +1 or -1 along the frame's x."""
    with sc.at(T(x, 0, z) @ RY({"N": 180, "S": 0, "E": 90, "W": -90}[side])):
        w = width / 2; d = W + .012
        for s in (-1, 1): sc.boxa((s * w - (.022 if s < 0 else 0), 0, -d), (s * w + (.022 if s > 0 else 0), H + .022, d), "oak", .003, tess=.3)
        sc.boxa((-w, H, -d), (w, H + .022, d), "oak", .003, tess=.3); sc.boxa((-w, 0, -d), (w, .006, d), "alu", .001, tess=.3)
        lw = width + .10; z0 = W + .030; e = slide * width
        a, b = min(-lw / 2, e - lw / 2) - .04, max(lw / 2, e + lw / 2) + .04; sc.boxa((a, H + .10, W + .004), (b, H + .165, W + .014), "metal_dark", .002, tess=.3); sc.rod((a, H + .145, z0 + .018), (b, H + .145, z0 + .018), .011, "steel", 14, tess=.4)
        for x_ in (a + .10, b - .10, (a + b) / 2): sc.boxa((x_ - .018, H + .125, W + .010), (x_ + .018, H + .165, z0 + .020), "metal_dark", .002, tess=0)
        DOORS[id] = {"at": g3(sc.M() @ T(0, 0, z0)), "slide": round(slide * (width - .02), 3), "wide": width > 1.1, "w": lw, "h": H + .03, "name": name}

def door_leaf(w, H=2.15):
    """Sliding oak door with a tall slot of glass; origin at the middle of its foot, hangs from two rollers."""
    t = .040; g0, g1 = .30, 1.95; gx = w * .20; gw = .16
    for a, b in ((-w / 2, gx - gw / 2), (gx + gw / 2, w / 2)):
        n = max(1, round((b - a) / .19))
        for i in range(n): I.slat(sc, (H - .012, (b - a) / n - .002, t), "oak", T(a + (b - a) * (i + .5) / n, H / 2 + .006, 0) @ RZ(90), .002, tess=.4)
    for y0, y1 in ((.006, g0), (g1, H)): I.slat(sc, (gw - .002, y1 - y0 - .002, t), "oak", T(gx, (y0 + y1) / 2, 0), .002, tess=.3)
    sc.box((gw, g1 - g0, .006), "clear_glass", T(gx, (g0 + g1) / 2, 0), 0, tess=0)
    for z in (-1, 1):
        for s in (-1, 1): sc.boxa((gx + s * gw / 2 - .006, g0, z * t / 2 - .003), (gx + s * gw / 2 + .006, g1, z * t / 2 + .003), "brass", .001, tess=.4)
        sc.rod((-w * .30, .85, z * (t / 2 + .028)), (-w * .30, 1.30, z * (t / 2 + .028)), .011, "brass", 16, .003, tess=.2) if z > 0 else sc.rbox((.045, .22, .004), .018, "brass", T(-w * .30, 1.07, z * (t / 2 + .001)), .001, tess=0)
        if z > 0:
            for y in (.90, 1.25): sc.rod((-w * .30, y, t / 2), (-w * .30, y, t / 2 + .028), .008, "brass", 12, tess=0)
    for s in (-1, 1):
        x = s * w * .34; sc.boxa((x - .020, H - .12, t / 2), (x + .020, H + .10, t / 2 + .005), "metal_dark", .002, tess=0); sc.cyl(.034, .014, "metal_dark", T(x, H + .152, .018) @ RX(90), 28, .003, tess=0); sc.cyl(.008, .03, "steel", T(x, H + .152, .018) @ RX(90), 12, .002, tess=0)


# ================================================================== what every landing has
def lift_front():
    """Steel frame of the lift, its display and the lining between the lobby and the cabin. Frame: +z looks north, x runs west."""
    with sc.at(T(LIFT_X, 0, LZ) @ RY(180)):
        frame(sc, LW, LH, .075, .03, "steel", T(0, LH / 2, .004), .004, .012, back=False, tess=.3)
        for s in (-1, 1): sc.boxa((min(s * LW / 2, s * (LW / 2 + .012)), 0, -.12), (max(s * LW / 2, s * (LW / 2 + .012)), LH, .004), "metal_light", .001, tess=.3)
        sc.boxa((-LW / 2, LH, -.12), (LW / 2, LH + .012, .004), "metal_light", .001, tess=.3); sc.boxa((-LW / 2, -.012, -.125), (LW / 2, .001, .006), "alu", .001, tess=.3)
        for k in (.045, .075): sc.boxa((-LW / 2, .0005, -k - .006), (LW / 2, .0015, -k + .006), "rubber", 0, tess=0)
        sc.rbox((.30, .10, .016), .008, "plastic_black", T(0, LH + .20, .010), .003, tess=0); spot("lift_over", T(0, LH + .20, .0185))

def call_plate(x=-4.49):
    with sc.at(T(x, 1.10, LZ) @ RY(180)): sc.rbox((.075, .17, .010), .006, "steel", T(0, 0, .005), .002, tess=0); sc.cyl(.019, .006, "metal_dark", T(0, -.02, .011) @ RX(90), 28, .001, tess=0); spot("call", T(0, -.02, .013))

def stairs_door(m, up, down, lit=True):
    """A shut fire door with a window; m: middle of its foot on the wall, +z into the room."""
    w, h = .90, 2.08
    with sc.at(m):
        frame(sc, w, h, .055, .05, "metal_dark", T(0, h / 2, .014), .004, .012, back=False, tess=.3); sc.boxa((-w / 2, .006, -.03), (w / 2, h, .004), "cabinet_green", .002, tess=.05)
        gx = .20; frame(sc, .20, .74, .022, .016, "metal_dark", T(gx, 1.42, .004), .010, .008, back=False, tess=0); sc.box((.20, .74, .002), "frosted", T(gx, 1.42, .005), 0, tess=0); [sc.box((.0012, .72, .0006), "metal_dark", T(gx - .08 + i * .04, 1.42, .0063), 0, tess=0) for i in range(5)]; [sc.box((.19, .0012, .0006), "metal_dark", T(gx, 1.08 + i * .04, .0063), 0, tess=0) for i in range(18)]     # wired glass, the stairs behind it are lit
        sc.boxa((-w / 2 + .03, .02, .004), (w / 2 - .03, .24, .0055), "steel", .0004, tess=.3)
        sc.rod((-w / 2 + .10, 1.02, .062), (w / 2 - .10, 1.02, .062), .014, "steel", 18, .004, tess=.3)
        for x in (-w / 2 + .10, w / 2 - .10): sc.boxa((x - .030, .975, .004), (x + .030, 1.065, .066), "metal_dark", .008, tess=0)
        if up: p3("up_" + up, .36, T(-.16, 1.56, .0055))
        if down: p3("down_" + down, .36, T(-.16, 1.34, .0055))
        p3("stairs", .30, T(-.16, 1.79, .0055)); spot("stairs", T(0, 0, 0))
        if lit: sc.box((.34, .17, .035), "plastic_white", T(0, h + .21, .018), .006, tess=0); pic("exit", .31, T(0, h + .21, .0360), mat="print_glow")
        sc.rbox((.22, .05, .045), .008, "metal_light", T(-w / 2 + .20, h - .06, .028), .003, tess=0)

def lobby(lv, names, H=3.0):
    """Lift lobby of floors 8 to 10. names: big room, south-east room, small room."""
    poly = cut(OCTO, x1=1 - W, z0=1.4 + W, z1=LZ); holes = [((LIFT_X - LW / 2, LZ), (LIFT_X + LW / 2, LZ), 0, LH, "door"), ((-1.6, 1.4), (-.4, 1.4), 0, 2.12, "door"), ((1, 2.25), (1, 3.15), 0, 2.12, "door"), ((-1.1, LZ), (-.1, LZ), 0, 2.12, "door")] + (pane_holes(lv) if lv in WIN else [])
    TESS[0] = .20; hflat(poly, 0, "laminate" if lv == "10" else "carpet"); room(poly, H, None, "soffit", "plaster", holes=holes)
    lift_front(); call_plate(); stairs_door(T(STAIR_X, 0, LZ) @ RY(180), {"8": "9", "9": "10", "10": "11"}[lv], {"8": "B", "9": "8", "10": "9"}[lv])
    with sc.at(T(0, 0, LZ) @ RY(180)):                 # looking north, x runs west
        p3("directory", .40, T(4.02, 1.55, .010)); frame(sc, .40, h3("directory", .40), .012, .014, "brass", T(4.02, 1.55, .008), .003, .004, back=True, tess=0); spot("directory", T(4.02, 1.55, .012), w=.40, h=h3("directory", .40))
        p3("lv_" + lv, .46, T(2.12, 1.62, .012)); sc.box((.50, h3("lv_" + lv, .46) + .04, .012), "oak_dark", T(2.12, 1.62, .005), .003, tess=0)
        P.extinguisher(sc, T(1.42, 0, .13)); pic("extsign", .10, T(1.42, .74, .003)); collide((1.32, 0, .0), (1.52, .55, .24))
        p3("n_" + names[2][0], .40, T(-.38, 2.45, .003))
    with sc.at(T(0, 0, 1.4 + W)):                      # looking south, x runs east
        battens((-6.95, 0), (-2.98, 0), .10, 2.55); p3("n_" + names[0][0], .52, T(-1.0, 2.47, .003))
        with sc.at(T(-5.2, 0, 0)):                     # bench in front of the battens
            I.slat(sc, (1.70, .045, .40), "oak", T(0, .43, .26), .006, tess=.2); sc.boxa((-.80, .452, .08), (.80, .50, .44), "fabric_blue", .02, seg=3, tess=.15)
            for s in (-1, 1): sc.boxa((s * .70 - .02, 0, .10), (s * .70 + .02, .41, .42), "metal_dark", .004, tess=0)
            collide((-.85, 0, .0), (.85, .48, .46))
        I.strip(sc, (-6.9, 2.565, .05), (-3.02, 2.565, .05), .012, power=9.0, mat="downlight", chan="g")
    with sc.at(T(1 - W, 0, 0) @ RY(-90)): p3("n_" + names[1][0], .40, T(2.70, 2.45, .003))         # looking west, x runs south
    doorway("big", -1.0, 1.4, "S", 1.2, names[0][1], -1); doorway("se", 1.0, 2.70, "E", .90, names[1][1], -1); doorway("sw", -.6, LZ + W, "N", 1.0, names[2][1], -1)
    q = Vector((-6.55, 0, 1.95)); I.leafy(sc, T(q.x, .32, q.z), .95, 13, .42, "leaf2", .19, .36, 5); sc.lathe([(0, 0), (.15, 0), (.16, .01), (.205, .34), (.195, .352), (.175, .34), (.16, .29), (0, .29)], "terracotta", T(*q), 36, tess=.12); collide((q.x - .2, 0, q.z - .2), (q.x + .2, 1.0, q.z + .2))
    lights([(-5.6, 2.7), (-3.4, 2.7), (-1.2, 2.7)], H, 30)
    with sc.at(T(-3.9, 0, 2.75)): sc.box((3.3, .010, 1.5), "fabric_dark", T(0, .006, 0), .003, tess=.2); sc.box((3.18, .0105, 1.38), "rug_dark", T(0, .0065, 0), .002, tess=.2)
    collide((-7.4, -.3, -7.4), (7.4, 0, LZ + .06)); collide((-2.4, -.3, LZ), (7.4, 0, 7.4)); collide((-7.4, H, -7.4), (7.4, H + .1, 7.4))

def shells(lv, big, se, sw, H=3.0):
    """The three rooms of a floor. Each argument: dict of options for room(); returns their outlines."""
    g = pane_holes(lv) if lv in WIN else []
    pb = cut(OCTO, z1=1.4 - W); ps = cut(OCTO, x0=1 + W, z0=1.4 + W); pw = cut(OCTO, x0=-2.3, x1=1 - W, z0=LZ + 2 * W)
    TESS[0] = .22; room(pb, H, holes=g + [((-1.6, 1.4), (-.4, 1.4), 0, 2.12, "door")], **big); TESS[0] = .20; room(ps, H, holes=g + [((1, 2.25), (1, 3.15), 0, 2.12, "door")], **se); room(pw, H, holes=[((-1.1, LZ + W), (-.1, LZ + W), 0, 2.12, "door")], **sw); return pb, ps, pw

def planks(poly, w=.16, y=.004):
    """Oak boards, each with its own piece of the grain, cut to the room."""
    z0, z1 = min(p[1] for p in poly), max(p[1] for p in poly); x0, x1 = min(p[0] for p in poly), max(p[0] for p in poly); z = z0; g = 0      # laid tight: a gap thinner than a pixel is a row of black dashes from a few steps away
    while z < z1 - .01:
        x = x0 - R.uniform(0, 1.2)
        while x < x1:
            L = R.uniform(1.1, 2.0); q = cut(poly, x + g, x + L - g, z + g, min(z + w, z1) - g); x += L
            if len(q) > 2: ox, oz = R.uniform(0, 3), R.uniform(0, 3); sc.push(T(-ox, 0, -oz)); hflat([(a + ox, b + oz) for a, b in q], y, "oak" if R.random() < .34 else "oak_mid", tess=.32); sc.pop()
        z += w

def fixed_seat(id, m, words, eye=1.12, stand=(0, 0, .75)):
    """Somewhere to sit that does not roll. m: seat, looking along -z."""
    with sc.at(m): SITS[id] = {"at": g3(sc.M()), "sit": g3(sc.M() @ T(0, eye, 0) @ RX(-4)), "stand": g3(sc.M() @ T(stand[0], 1.68, -stand[2]) @ RX(-4)), "words": words}

def seat(id, m, stand=1.12, sit=.98, idle=(.72, 1.55, -30), pitch=-5):
    """Rolling chair of a desk that stands at the origin of m and looks along -z."""
    M = sc.M() @ m; OUT["SEATS"][id] = {"stand": g3(M @ T(0, 1.68, stand) @ RX(pitch - 5)), "sit": g3(M @ T(0, 1.24, sit) @ RX(pitch))}; OUT["CHAIRS"].append([id, g3(M @ T(idle[0], 0, idle[1]) @ RY(idle[2])), g3(M @ T(0, 0, sit + .04))])


# ================================================================== desks and seats
def station(id, m, screens, name, wide=2.36, lamp=1):
    """Operator's desk: oak top with a rounded front, screens on a beam, keyboard, lamp and a phone. m: middle of the desk on the floor,
    the operator sits at +z. screens: [(panel, x, turn)]"""
    H = .74; w = wide / 2; TESS[0] = .15
    with sc.at(m):
        sc.prism([(-w + .10, .40), (w - .10, .40), (w, -.28), (w - .10, -.40), (-w + .10, -.40), (-w, -.28)][::-1], .036, "oak_mid", T(0, H - .018, 0) @ RX(-90), .007); sc.boxa((-w + .14, H - .062, -.34), (w - .14, H - .036, .30), "metal_dark", .003)
        for s in (-1, 1): sc.prism([(-.30, 0), (.26, 0), (.32, H - .06), (-.34, H - .06)], .045, "oak_dark", T(s * (w - .20), 0, 0) @ RY(90), .006); sc.boxa((s * (w - .20) - .03, 0, -.30), (s * (w - .20) + .03, .02, .28), "metal_dark", .003, tess=0)
        n = int((wide - .5) / .07)
        for i in range(n): I.slat(sc, (H - .20, .030, .018), "oak_dark", T(-w + .27 + (i + .5) * (wide - .54) / n, .10 + (H - .20) / 2, -.31) @ RZ(90), .002, tess=.3)
        sc.boxa((-w + .22, .10, -.300), (w - .22, H - .08, -.290), "felt_night", 0)
        I.strip(sc, (-w + .25, H - .066, .22), (w - .25, H - .066, .22), .010, power=3.0); I.strip(sc, (-w + .22, H + .014, -.36), (w - .22, H + .014, -.36), .010, power=2.4)
        sc.rod((-w + .16, H + .17, -.30), (w - .16, H + .17, -.30), .020, "metal_dark", 16, tess=.4)
        for t in (-w + .34, 0, w - .34): sc.rod((t, H, -.30), (t, H + .17, -.30), .016, "metal_dark", 14, tess=0); sc.cyl(.05, .010, "metal_dark", T(t, H + .005, -.30), 24, .003, tess=0)
        for p, x, turn in screens:
            hh = mt.PSIZE[p][1]
            with sc.at(T(x, H + .085 + hh / 2, -.20 + abs(x) * .13) @ RY(turn)): panel(p, RX(-7), .011, .020, housing=.026); sc.rod((0, -hh / 2 + .13, -.05), (0, -hh / 2 + .09, -.12), .016, "metal_dark", 12, tess=0)
        P.keyboard(sc, T(-.02, H, .21)); P.trackball(sc, T(.32, H, .21)); P.phone(sc, T(-.62, H, .17) @ RY(16)); spot("phone_" + id, T(-.62, H + .06, .17)); P.desk_lamp(sc, T(w - .075, H, -.12), 0); p3("n_" + name, .24, T(.62, H + .0012, .325) @ RX(-90)); sc.box((.262, .0012, .052), "brass", T(.62, H + .0004, .325), 0, tess=0)
        collide((-w, 0, -.40), (w, H, .40)); collide((-w + .1, H, -.38), (w - .1, H + .62, -.26)); seat(id, T())
    return H

def meeting_table(m, L=2.5, D=1.02):
    with sc.at(m):
        sc.prism(rrect(L, D, .30, 8), .040, "oak_mid", T(0, .72, 0) @ RX(-90), .012, 3); sc.prism(rrect(L - .5, D - .42, .14, 6), .03, "metal_dark", T(0, .685, 0) @ RX(-90), .003)
        for s in (-1, 1): sc.lathe([(0, 0), (.26, 0), (.27, .012), (.10, .035), (.055, .09), (.050, .60), (.12, .67), (0, .675)], "metal_dark", T(s * L * .27, 0, 0), 32, tess=.2)
        collide((-L / 2 + .06, 0, -D / 2 + .04), (L / 2 - .06, .74, D / 2 - .04))

def sofa(m, w=2.2, mat="leather_tan", id=None, words="Sit on the sofa"):
    """Low sofa on an oak frame; the sitter looks along -z."""
    with sc.at(m):
        h = w / 2
        sc.boxa((-h, .10, -.40), (h, .16, .44), "oak_dark", .008); [sc.rod((sx * (h - .10), 0, z), (sx * (h - .10), .11, z), .016, "oak_dark", 12, tess=0) for sx in (-1, 1) for z in (-.32, .36)]
        n = 3 if w > 1.9 else 2; cw = (w - .30) / n
        for i in range(n):
            x = -h + .15 + (i + .5) * cw; sc.boxa((x - cw / 2 + .004, .16, -.42), (x + cw / 2 - .004, .41, .22), mat, .055, seg=4, tess=.12)
            sc.box((cw - .010, .46, .19), mat, T(x, .60, .27) @ RX(12), .060, 4, tess=.12)
        for s in (-1, 1): sc.boxa((s * h - (.15 if s > 0 else 0), .16, -.40), (s * h + (.15 if s < 0 else 0), .60, .42), mat, .05, seg=4, tess=.12)
        P.cushion(sc, T(-h + .34, .56, .06) @ RX(-20) @ RZ(8), "fabric_warm"); P.cushion(sc, T(h - .36, .555, .06) @ RX(-20) @ RZ(-7), "velvet")
        collide((-h, 0, -.42), (h, .44, .44)); collide((-h, .44, .18), (h, .80, .44))
        if id:
            for i in range(n): x = -h + .15 + (i + .5) * cw; fixed_seat("%s%d" % (id, i), T(x, 0, -.06), words, stand=((cw if n == 3 and i == 1 else 0), 0, .75))

def bench_window(h, t0, t1, id, words="Sit by the window"):
    """Cushioned window seat along an outer wall; you sit sideways on it and look out."""
    with sc.at(face(h)):
        sc.boxa((t0, .06, -7.19), (t1, .40, -6.68), "oak_mid", .004); sc.boxa((t0 + .03, 0, -7.18), (t1 - .03, .06, -6.74), "rubber", 0); n = max(1, round((t1 - t0) / .95)); w = (t1 - t0) / n
        for i in range(n):
            a = t0 + i * w; sc.boxa((a + .006, .40, -7.17), (a + w - .006, .49, -6.67), "fabric_blue" if i % 2 else "velvet", .028, seg=3, tess=.14); sc.boxa((a + .02, .10, -6.679), (a + w - .02, .38, -6.668), "oak_mid", .003); sc.rod((a + w / 2 - .06, .33, -6.655), (a + w / 2 + .06, .33, -6.655), .005, "brass", 8, tess=0)
            fixed_seat("%s%d" % (id, i), T(a + w / 2, 0, -6.86), words, 1.16, (0, 0, -.78))
        P.cushion(sc, T(t0 + .25, .66, -7.03) @ RX(-14) @ RZ(6), "fabric_warm"); P.cushion(sc, T(t1 - .28, .655, -7.03) @ RX(-14) @ RZ(-9), "wool"); collide((t0, -.2, -7.2), (t1, .49, -6.67))

def fern(x, z, h=1.25, seed=3, pot="terracotta", mat="leaf2"):
    with sc.at(T(x, 0, z)): I.leafy(sc, T(0, .32, 0), h, 15, .50, mat, .20, .40, seed); sc.lathe([(0, 0), (.17, 0), (.18, .01), (.225, .36), (.215, .375), (.195, .36), (.18, .31), (0, .31)], pot, None, 36, tess=.12); sc.lathe([(0, .335), (.19, .33)], "soil", None, 24, tess=0); collide((-.2, 0, -.2), (.2, 1.0, .2))

def pendant(x, z, H, y=1.62, r=.17, watt=5.0, mat="enamel_green"):
    """Enamel lamp hanging over a table."""
    with sc.at(T(x, 0, z)):
        sc.rod((0, y + .22, 0), (0, H, 0), .003, "rubber", 6, tess=0); sc.cyl(.045, .025, "metal_dark", T(0, H - .012, 0), 24, .004, tess=0)
        sc.lathe([(r, y), (r * .96, y + .05), (r * .60, y + .15), (.035, y + .19), (.022, y + .24), (0, y + .24)], mat, None, 40, tess=0); sc.lathe([(0, y + .185), (.03, y + .185), (r * .57, y + .145), (r * .93, y + .05), (r * .975, y)], "plastic_white", None, 40, tess=0); sc.lathe([(0, y + .05), (.030, y + .06), (.036, y + .09), (.02, y + .13)], "lamp_glow", None, 20, tess=0)
        q = sc.M() @ Vector((0, y + .045, 0)); OUT["LAMPS"].append([*q, watt])

def shelf(m, w, n, H=2.05, D=.30, mat="oak_mid"):
    """Open oak shelf with n boards against a wall (+z into the room); returns the heights of the boards."""
    ys = []
    with sc.at(m):
        for s in (-1, 1): sc.boxa((s * w / 2 - (.022 if s > 0 else 0), 0, .005), (s * w / 2 + (.022 if s < 0 else 0), H, D), "metal_dark", .003, tess=.3)
        for i in range(n): y = .08 + i * (H - .10) / (n - 1); I.slat(sc, (w - .046, .024, D - .01), mat, T(0, y, D / 2), .002, tess=.25); ys.append(y + .012)
        sc.boxa((-w / 2, .05, 0), (w / 2, H, .008), "felt_night", 0, tess=.3); collide((-w / 2, 0, 0), (w / 2, H, D))
    return ys


def room_shelf(m, L=2.0, seed=1):
    """Low open shelf that stands in the room and parts it: books and boxes below, a trough of plants on top. +z is the side one walks along."""
    rr = __import__("random").Random(seed); h = L / 2
    with sc.at(m):
        for x in (-h + .015, 0, h - .015): sc.boxa((x - .015, .04, -.17), (x + .015, .80, .17), "oak_dark", .003, tess=.2)
        for y in (.06, .42, .79): sc.boxa((-h, y, -.175), (h, y + .028, .175), "oak_mid", .004, tess=.18)
        for x in (-h + .12, h - .12): sc.boxa((x - .05, 0, -.13), (x + .05, .06, .13), "metal_dark", .003, tess=0)
        for x, y, n in ((-h + .32, .448, 6), (h * .34, .448, 5), (h - .42, .088, 6)): P.books(sc, T(x, y, .02), n)
        for i, (x, w, c) in enumerate(((-h * .30, .30, "cork"), (-h + .30, .34, "fabric_blue"), (h * .30, .32, "cork"))): y = .088 if i else .448; sc.box((w, .20, .26), c, T(x, y + .10, 0) @ RY(rr.uniform(-4, 4)), .010, tess=.2); sc.rod((x - .05, y + .13, .137), (x + .05, y + .13, .137), .005, "brass", 8, tess=0)
        a, b = -h + .10, h * .42; sc.boxa((a, .818, -.12), (b, .985, .12), "metal_dark", .010, tess=.2); sc.boxa((a + .015, .980, -.105), (b - .015, .988, .105), "soil", 0, tess=.2); n = max(2, round((b - a) / .30))
        for i in range(n): I.leafy(sc, T(a + (i + .5) * (b - a) / n, .985, 0), rr.uniform(.30, .52), 9, .24, "leaf2" if i % 2 else "leaf", .09, .24, seed * 10 + i)
        collide((-h, 0, -.18), (h, .84, .18))

def bar_stool(m, H=.68, mat="leather_tan"):
    with sc.at(m):
        sc.lathe([(0, H - .065), (.15, H - .065), (.178, H - .045), (.182, H - .02), (.165, H), (0, H + .004)], mat, None, 40, tess=.1)
        for i in range(4): a = math.radians(45 + 90 * i); c, d = math.cos(a), math.sin(a); sc.rod((.10 * c, H - .06, .10 * d), (.205 * c, 0, .205 * d), .014, "oak_dark", 14, r2=.011, tess=0)
        sc.tube([(.158 * math.cos(i / 28 * math.tau), .27, .158 * math.sin(i / 28 * math.tau)) for i in range(29)], .007, "brass", seg=8, tess=0); collide((-.17, 0, -.17), (.17, H, .17))

def island(m):
    """Kitchen island: work on one side, bar stools on the other, three lamps above."""
    with sc.at(m):
        w = 1.12; sc.boxa((-w, .08, -.24), (w, .88, .36), "cabinet_green", .004, tess=.2); sc.boxa((-w + .03, 0, -.20), (w - .03, .08, .32), "rubber", 0); sc.boxa((-w - .05, .88, -.56), (w + .05, .925, .40), "oak_mid", .007, tess=.14)
        for i in range(4): x = -w + (i + .5) * w / 2; sc.boxa((x - w / 4 + .004, .10, .36), (x + w / 4 - .004, .865, .378), "cabinet_green", .003, tess=.2); sc.rod((x + (.20 if i % 2 == 0 else -.20), .66, .393), (x + (.20 if i % 2 == 0 else -.20), .80, .393), .005, "brass", 8, tess=0)
        for i in range(26): x = -w + (i + .5) * 2 * w / 26; I.slat(sc, (.78, .034, .018), "oak_mid", T(x, .48, -.249) @ RZ(90), .002, tess=.3)
        for x in (-w + .02, w - .02): sc.rod((x, 0, -.50), (x, .88, -.50), .016, "metal_dark", 14, tess=.3)
        P.fruit(sc, T(-.62, .925, .10)); P.towel(sc, T(.96, .925, .22)); sc.box((.40, .018, .26), "oak_dark", T(.18, .934, .14) @ RY(8), .006, tess=0); sc.lathe([(0, 0), (.055, 0), (.075, .03), (.070, .055), (.040, .070), (0, .074)], "croissant", T(.13, .943, .13), 20, tess=0); sc.box((.17, .002, .015), "steel", T(.27, .945, .20) @ RY(30), 0, tess=0)
        sc.lathe([(0, 0), (.05, 0), (.062, .05), (.052, .15), (.030, .20), (.034, .225), (.026, .222), (0, .16)], "glazed2", T(.62, .925, -.02), 28, tess=0); I.leafy(sc, T(.62, 1.10, -.02), .34, 9, .16, "leaf2", .05, .15, 44)
        for x, z, c, a in ((-.74, -.36, "marker_blue", 40), (.06, -.33, "plastic_white", 190)): P.mug(sc, T(x, .925, z), c, a)
        I.pic2(sc, "news", .27, T(-.30, .9262, -.36) @ RX(-90) @ RZ(9))
        collide((-w - .04, 0, -.24), (w + .04, .925, .40)); collide((-w - .04, .86, -.56), (w + .04, .925, -.2))
        for i, x in enumerate((-.74, 0, .74)): bar_stool(T(x, 0, -.78)); fixed_seat("BAR8%d" % i, T(x, 0, -.78) @ RY(180), "Sit at the counter", 1.40, (0, 0, -.62)); pendant(x, -.10, 3.0, 1.70, .16, 6.0, "enamel_green")

# ================================================================== level 9: monitoring centre, briefing room, archive
def level9():
    lobby("9", (("monitoring", "Monitoring centre"), ("briefing", "Briefing room"), ("archive", "Recording archive")))
    shells("9", {"top": "ceil_night", "side": "plaster", "styles": {0: ("plaster", None)}}, {"top": "soffit", "side": "plaster"}, {"floor": "lino", "side": "plaster", "low": "wall_blue", "lowh": 1.05, "top": "soffit"}); windows("9")
    # ---- video wall
    with sc.at(face(0)):
        TESS[0] = .25; sc.boxa((-2.94, .10, -7.19), (2.94, 2.98, -7.10), "felt_night", .004)
        for s in (-1, 1): battens((s * 2.94 if s < 0 else 2.66, -7.10), (-2.66 if s < 0 else 2.94, -7.10), .10, 2.96, .07, "oak_dark", False)
        for id, x, y in (("vid_air", 0, 2.515), ("vid_status", 0, 1.775), ("vid_cctv", -1.93, 2.515), ("vid_rwy", -1.93, 1.775), ("vid_arr", 1.93, 2.515), ("vid_wind", 1.93, 1.775)): panel(id, T(x, y, -7.065), .008, .030)
        sc.boxa((-2.62, 1.30, -7.12), (2.62, 1.40, -7.02), "oak_dark", .006); sc.boxa((-2.62, 2.888, -7.12), (2.62, 2.94, -7.02), "oak_dark", .006); I.strip(sc, (-2.55, 1.298, -7.045), (2.55, 1.298, -7.045), .012, power=5.0)
        sc.boxa((-2.62, .08, -7.12), (2.62, .60, -6.78), "oak_dark", .005); sc.boxa((-2.64, .60, -7.12), (2.64, .635, -6.75), "oak_mid", .005); sc.boxa((-2.58, 0, -7.10), (2.58, .08, -6.82), "rubber", 0); collide((-2.66, -.2, -7.2), (2.66, .635, -6.75))
        for i in range(8): a = -2.60 + i * .65; sc.boxa((a + .005, .10, -6.782), (a + .645, .585, -6.766), "oak_dark", .003); [sc.boxa((a + .10 + k * .055, .16, -6.767), (a + .125 + k * .055, .50, -6.763), "rubber", 0, tess=0) for k in range(9)] if i in (2, 5) else sc.rod((a + .30, .50, -6.752), (a + .36, .50, -6.752), .005, "brass", 8, tess=0)
        P.snake_plant(sc, T(-2.25, .635, -6.94), .5, 6); P.model_plane(sc, T(1.95, .635, -6.94) @ RY(24)); P.books(sc, T(-1.6, .635, -6.97), 5); P.photo_stand(sc, T(1.35, .635, -6.92) @ RY(8), "photo", .19)
    # ---- the four stations in an arc
    for id, x, z, turn, name, s in (("MON_NET", -4.15, -1.62, -22, "phone_net", (("mon_sys", -.72, 24), ("mon_net", 0, 0), ("mon_list", .72, -24))), ("MON_POWER", -1.42, -2.32, -7, "phone_pow", (("mon_log", -.76, 24), ("mon_power", 0, 0), ("mon_load", .76, -24))),
            ("MON_CAM", 1.42, -2.32, 7, "phone_cam", (("mon_cam2", -.76, 24), ("mon_cam", 0, 0), ("mon_cam3", .76, -24))), ("MON_FIELD", 4.15, -1.62, 22, "phone_air", (("mon_wx", -.69, 24), ("mon_airport", 0, 0), ("mon_field", .74, -24)))):
        H = station(id, T(x, 0, z) @ RY(turn), s, name)
        with sc.at(T(x, H, z) @ RY(turn)):
            if id == "MON_NET": P.mug(sc, T(-.40, 0, .24), "marker_blue", 30); P.pad(sc, T(.86, 0, .16) @ RY(-10), "paper", .19); P.pen(sc, T(.90, .007, .20) @ RY(35))
            if id == "MON_POWER": P.mug(sc, T(.50, 0, .26), "plastic_white", 200); I.clipboard(sc, T(.88, 0, .16) @ RY(-14) @ RX(-90), "roster2"); P.radio(sc, T(-1.0, 0, -.02) @ RY(20))
            if id == "MON_CAM": P.headset(sc, T(.88, 0, .16) @ RY(30)); I.tissue(sc, T(-1.0, 0, .0) @ RY(12)); P.mug(sc, T(-.38, 0, .27), "red", 80)
            if id == "MON_FIELD": I.calc(sc, T(.50, 0, .23) @ RY(-8)); I.plantlet(sc, T(-1.02, 0, -.02)); P.pad(sc, T(.88, 0, .15) @ RY(-16), "wake", .18)
    TESS[0] = .25
    for x, z, turn in ((-2.85, -1.55, -14), (2.85, -1.55, 14)):
        with sc.at(T(x, 0, z) @ RY(turn)): I.raft(sc, 0, 0, 4.7, 1.5, 2.64, 3.0); q = sc.M() @ Vector((0, 2.74, 0)); OUT["STRIPS"].append(["g", tuple(q), tuple(sc.M().to_3x3() @ Vector((1, 0, 0))), (0, 1, 0), 4.3, 1.1, 26])      # light on the ceiling above the slats
    lights([(-5.6, .65), (-3.5, .65), (-1.0, .65), (1.4, .65), (3.5, .65), (5.6, .65)], 3.0, 26, fill=11); lights([(-5.4, -3.9), (5.2, -4.2)], 3.0, 26, fill=11)
    # ---- back wall: sideboard, pictures, the card that says what to do
    with sc.at(T(0, 0, 1.4 - W) @ RY(180)):            # x runs west
        frame_pic("map", 1.10, T(-3.0, 1.62, 0)); frame_pic("poster_b", .46, T(-1.55, 1.62, 0)); frame_pic("poster_a", .46, T(-5.0, 1.62, 0)); p3("quick", .50, T(2.35, 1.55, .012)); sc.box((.54, h3("quick", .50) + .04, .012), "oak_dark", T(2.35, 1.55, .005), .003, tess=0); spot("quick", T(2.35, 1.55, .014), w=.5, h=h3("quick", .50))
        sc.boxa((-4.5, .08, .01), (-1.2, .70, .46), "metal_dark", .004); sc.boxa((-4.51, .70, 0), (-1.19, .735, .49), "oak_mid", .005); sc.boxa((-4.46, 0, .02), (-1.24, .08, .41), "rubber", 0); collide((-4.5, -.2, 0), (-1.2, .735, .48))
        for i in range(6): a = -4.49 + i * .547; sc.boxa((a + .004, .10, .458), (a + .543, .69, .478), "oak_mid", .003); hx = a + (.49 if i % 2 == 0 else .055); sc.rod((hx, .50, .492), (hx, .62, .492), .005, "brass", 8, tess=0)
        P.printer(sc, T(-2.0, .735, .23)); P.shade_lamp(sc, T(-1.42, .735, .22), .38, .13, 3.0, False); P.shade_lamp(sc, T(-4.30, .735, .22), .38, .13, 3.0, False); P.books(sc, T(-3.0, .735, .16), 6); I.leafy(sc, T(-3.65, .93, .22), .55, 9, .26, "leaf", .11, .24, 8); sc.lathe([(0, 0), (.09, 0), (.115, .19), (.105, .20), (.09, .17), (0, .17)], "terracotta", T(-3.65, .735, .22), 30, tess=0)
        battens((3.05, 0), (6.95, 0), .10, 2.9)
        with sc.at(T(4.55, 0, .30)):                   # coffee corner on a trolley
            sc.boxa((-.55, .82, -.24), (.55, .86, .24), "oak_mid", .005); sc.boxa((-.52, .20, -.22), (.52, .225, .22), "oak_mid", .004); [sc.rod((sx * .50, .05, z), (sx * .50, .82, z), .013, "brass", 14, tess=.3) for sx in (-1, 1) for z in (-.20, .20)]; [sc.cyl(.035, .022, "rubber", T(sx * .50, .035, z) @ RX(90), 20, .004, tess=0) for sx in (-1, 1) for z in (-.20, .20)]
            P.coffee_machine(sc, T(-.22, .86, -.02)); spot("coffee9", T(-.22, 1.04, .10)); [P.mug(sc, T(.10 + i * .11, .86, -.06 + (i % 2) * .10), ["plastic_white", "marker_blue", "plastic_white"][i], 40 + i * 70) for i in range(3)]; P.jar(sc, T(.44, .86, -.08)); P.books(sc, T(-.42, .225, 0), 4); collide((-.55, 0, -.24), (.55, .9, .24))
    fern(-6.45, .75, 1.35, 4); fern(6.55, .7, 1.2, 9); P.bin(sc, T(-2.85, 0, -.95)); collide((-3.0, 0, -1.1), (-2.7, .43, -.8)); P.bin(sc, T(2.85, 0, -.95), "marker_blue"); collide((2.7, 0, -1.1), (3.0, .43, -.8))
    # ---- two armchairs at the north-east windows, a bench of plants on the other side
    with sc.at(face(45) @ T(0, 0, -5.55)):
        P.rug(sc, T(0, 0, .1), 2.6, 1.7)
        for i, (x, a) in enumerate(((-.78, 24), (.78, -24))): I.tub_chair(sc, T(x, .012, .1) @ RY(a), "velvet"); fixed_seat("TUB9%d" % i, T(x, 0, .06) @ RY(a), "Sit in the armchair", 1.08)
        P.side_table(sc, T(0, .012, -.32)); collide((-.24, 0, -.56), (.24, .46, -.08)); P.mug(sc, T(.09, .472, -.36), "plastic_white", 20); I.pic2(sc, "news2", .26, T(-.07, .4735, -.26) @ RX(-90) @ RZ(14))
        P.shade_lamp(sc, T(1.55, 0, -.62), 1.45, .19, 5.0); collide((1.43, 0, -.74), (1.67, 1.2, -.5))
    with sc.at(face(315)): I.planter(sc, T(0, 0, -6.86), 2.6); collide((-1.35, -.2, -7.2), (1.35, .95, -6.55))
    briefing9(); archive9()

def briefing9():
    TESS[0] = .2
    with sc.at(T(0, 0, 1.4 + W)):                      # north wall, x runs east
        panel("brief_wall", T(3.75, 1.62, .045), .014, .040); battens((1.55, 0), (2.58, 0), .10, 2.9); battens((4.92, 0), (6.6, 0), .10, 2.9); I.strip(sc, (2.70, 2.30, .05), (4.80, 2.30, .05), .012, power=3.0); sc.boxa((2.62, 2.30, .0), (4.88, 2.345, .07), "oak_dark", .004)
        sc.boxa((2.62, .62, .0), (4.88, .66, .28), "oak_mid", .005); [sc.boxa((x - .015, .44, .0), (x + .015, .62, .24), "metal_dark", .003, tess=0) for x in (2.9, 4.6)]; collide((2.62, 0, 0), (4.88, .66, .28)); [sc.rod((3.2 + i * .16, .67, .10), (3.32 + i * .16, .67, .11), .008, ["red", "marker_blue", "book_green"][i], 10, tess=0) for i in range(3)]; I.clipboard(sc, T(4.35, .66, .14) @ RY(98) @ RX(-90), "wx2")
    meeting_table(T(3.65, 0, 4.05)); I.pic2(sc, "wx2", .21, T(3.2, .7412, 3.85) @ RX(-90) @ RZ(8)); I.pic2(sc, "roster2", .21, T(4.1, .7412, 4.2) @ RX(-90) @ RZ(-172)); P.bottle(sc, T(3.62, .74, 4.02)); [P.mug(sc, T(x, .74, z), m, a) for x, z, m, a in ((2.95, 3.98, "plastic_white", 10), (4.42, 3.86, "marker_blue", 120), (3.9, 4.28, "plastic_white", 220))]; P.pen(sc, T(3.42, .741, 3.92) @ RY(30))
    for i, (x, z, a) in enumerate(((3.05, 4.95, 6), (4.15, 4.98, -9), (2.05, 4.15, -84), (5.15, 4.0, 82))): OUT["CHAIRS"].append(["SPARE_B%d" % i, g3(sc.M() @ T(x, 0, z) @ RY(a)), g3(sc.M() @ T(x, 0, z) @ RY(a))])
    with sc.at(T(1 + W, 0, 0) @ RY(90)): frame_pic("clouds", .92, T(-4.75, 1.6, 0)); P.wall_clock(sc, T(-3.55, 2.15, 0)) ; spot("clock9", T(-3.55, 2.15, .036))      # west wall, x runs north
    with sc.at(T(0, 0, A) @ RY(180)): frame_pic("poster_c", .46, T(-1.95, 1.6, 0))
    pendant(3.05, 4.05, 3.0, 1.72, .19, 6.0); pendant(4.25, 4.05, 3.0, 1.72, .19, 6.0); lights([(2.0, 2.3), (3.75, 2.3), (5.6, 2.3), (2.2, 6.1), (5.4, 4.4)], 3.0, 26); fern(1.62, 6.6, 1.3, 12)
    with sc.at(T(3.6, 0, 4.1)): sc.box((3.9, .010, 2.9), "rug_dark", T(0, .006, 0), .003, tess=.2); sc.box((3.72, .0105, 2.72), "fabric_dark", T(0, .0065, 0), .002, tess=.2)

def reel_deck(m, id):
    """Tape recorder in a cabinet; its two reels turn on their own."""
    with sc.at(m):
        sc.boxa((-.32, 0, .0), (.32, .06, .40), "rubber", .003, tess=0); sc.boxa((-.32, .06, .0), (.32, 1.60, .42), "cabinet", .006, tess=.2); sc.boxa((-.33, 1.60, -.0), (.33, 1.62, .43), "oak_mid", .004, tess=.2); frame(sc, .56, .50, .02, .014, "alu", T(0, 1.26, .425), .008, .006, back=False, tess=0); sc.box((.56, .50, .004), "plastic_grey", T(0, 1.26, .421), 0, tess=0)
        for s, k in ((-1, "a"), (1, "b")): spot("reel_%s%s" % (id, k), T(s * .135, 1.335, .430) @ RX(90))
        sc.rbox((.10, .06, .024), .008, "metal_light", T(0, 1.13, .432), .003, tess=0); [sc.cyl(.013, .016, "chrome", T(x, 1.17, .432) @ RX(90), 16, .003, tess=0) for x in (-.10, .10)]; [sc.rbox((.040, .022, .012), .003, ["led_red", "plastic_black", "plastic_black", "plastic_white"][i], T(-.075 + i * .05, 1.055, .430), .002, tess=0) for i in range(4)]
        for j in range(3): y = .20 + j * .26; sc.boxa((-.29, y, .418), (.29, y + .24, .432), "plastic_black", .003, tess=0); [sc.boxa((-.24 + i * .06, y + .08, .4322), (-.205 + i * .06, y + .16, .4332), "screen_small" if (i + j) % 3 else "led_green", 0, tess=0) for i in range(9)]
        collide((-.32, 0, 0), (.32, 1.62, .43))

def archive9():
    TESS[0] = .18
    with sc.at(T(0, 0, A) @ RY(180)):                  # south wall, x runs west; desk
        sc.boxa((-.62, .70, .0), (1.62, .74, .62), "oak_mid", .006); [sc.boxa((x - .02, 0, .04), (x + .02, .70, .58), "metal_dark", .004) for x in (-.55, 1.55)]; collide((-.62, 0, 0), (1.62, .74, .62)); panel("arch_tape", T(.45, 1.13, .13) @ RX(-6), .012, .022, housing=.03); sc.rod((.45, .74, .07), (.45, .95, .07), .02, "metal_dark", 14, tess=0); sc.cyl(.09, .012, "metal_dark", T(.45, .746, .09), 28, .004, tess=0)
        P.keyboard(sc, T(.45, .74, .43)); P.headset(sc, T(1.12, .74, .34) @ RY(20)); P.desk_lamp(sc, T(-.42, .74, .14), 24); I.strip(sc, (-.52, 1.50, .06), (1.52, 1.50, .06), .018, power=6.0, mat="downlight", chan="g"); sc.boxa((-.56, 1.502, 0), (1.56, 1.54, .10), "oak_dark", .004, tess=.3); P.mug(sc, T(-.10, .74, .45), "red", 50); I.book_pile(sc, T(1.38, .74, .22)); p3("n_archive", .30, T(.45, .7412, .585) @ RX(-90)); seat("ARCH", T(.45, 0, .22), idle=(-.6, 1.2, 40))
    ys = shelf(T(-2.3, 0, 5.72) @ RY(90), 2.6, 5, 2.30, .34)
    with sc.at(T(-2.3, 0, 5.72) @ RY(90)):
        for j, y in enumerate(ys[:-1]):
            for i in range(9): x = -1.13 + i * .283; h = .30; sc.box((.262, h, .27), ["cabinet", "fabric_dark", "cabinet", "metal_dark"][(i * 7 + j * 3) % 4], T(x, y + h / 2, .175), .004, tess=.3); p3("tape%d" % ((i + j * 2) % 6), .17, T(x, y + .19, .3112))
    reel_deck(T(.94, 0, 5.05) @ RY(-90), "0"); reel_deck(T(.94, 0, 5.71) @ RY(-90), "1"); reel_deck(T(.94, 0, 6.37) @ RY(-90), "2")
    with sc.at(T(0, 0, LZ + 2 * W)): frame_pic("poster_d", .40, T(-1.72, 1.62, 0))
    lights([(-.6, 4.75), (-1.35, 5.5), (-.2, 6.3)], 3.0, 40, fill=13)
    with sc.at(T(-2.3, 0, 5.72) @ RY(90)):             # lit rail over the shelf
        for x in (-1.1, 0, 1.1): sc.rod((x, 2.42, 0), (x, 2.42, .56), .008, "metal_dark", 8, tess=0)
        sc.boxa((-1.30, 2.405, .54), (1.30, 2.45, .60), "oak_dark", .004, tess=.3); I.strip(sc, (-1.26, 2.402, .57), (1.26, 2.402, .57), .030, power=15.0, mat="downlight", chan="g")
    with sc.at(T(1 - W, 0, 0) @ RY(-90)): sc.boxa((4.72, 1.98, 0), (6.70, 2.03, .16), "oak_dark", .004, tess=.3); I.strip(sc, (4.76, 1.978, .12), (6.66, 1.978, .12), .022, power=9.0, mat="downlight", chan="g")      # over the tape recorders


# ================================================================== level 8: break room, training room, lockers
def simple_chair(m, mat="fabric_warm"):
    """Dining chair: bent oak shell with a pad on four thin legs."""
    with sc.at(m):
        def f(u, v):
            x = (u - .5) * .46; t = v * 1.45
            if t < .62: y, z = .445 - .012 * math.sin(t * 5), .21 - t * .62 / .62 * .60
            else: q = (t - .62) / .83; y, z = .445 + .40 * q ** .92, -.17 - .10 * q
            return (x * (1 - .10 * max(0, t - .9)), y + .05 * (2 * u - 1) ** 2 * (1 if t > .5 else .4), z - .035 * (1 - (2 * u - 1) ** 2) * max(0, t - .62))
        sc.surf(f, 12, 22, "oak_mid", None, .014, tess=0, smooth=70); sc.box((.40, .03, .38), mat, T(0, .468, .02), .014, 3, tess=0)
        for sx in (-1, 1):
            for z0, z1 in ((.15, .22), (-.13, -.22)): sc.rod((sx * .16, .44, z0), (sx * .21, 0, z1), .012, "metal_dark", 12, r2=.008, tess=0)
        collide((-.21, 0, -.24), (.21, .47, .21)); collide((-.21, .47, -.28), (.21, .84, -.16))

def table_football(m):
    with sc.at(m):
        L, W_ = 1.30, .72
        for sx in (-1, 1):
            for sz in (-1, 1): sc.boxa((sx * (L / 2 - .02) - .035, 0, sz * (W_ / 2 - .02) - .035), (sx * (L / 2 - .02) + .035, .92, sz * (W_ / 2 - .02) + .035), "oak_dark", .008, tess=.3)
        for sz in (-1, 1): sc.boxa((-L / 2, .66, sz * W_ / 2 - .014), (L / 2, .91, sz * W_ / 2 + .014), "oak_mid", .004)
        for sx in (-1, 1): sc.boxa((sx * L / 2 - .014, .66, -W_ / 2), (sx * L / 2 + .014, .91, W_ / 2), "oak_mid", .004); sc.boxa((sx * (L / 2 - .016) - .004, .775, -.10), (sx * (L / 2 - .016) + .004, .85, .10), "rubber", 0, tess=0)
        p3("football", L - .03, T(0, .770, 0) @ RX(-90) @ S(1, (W_ - .03) / h3("football", L - .03), 1)); sc.boxa((-L / 2, .66, -W_ / 2), (L / 2, .765, W_ / 2), "oak_dark", 0, tess=0)
        for i in range(8):
            x = -L / 2 + (i + .5) * L / 8; red = i in (0, 1, 3, 5); n = (1, 2, 3, 5, 5, 3, 2, 1)[i]; s = -1 if red else 1
            sc.rod((x, .855, -W_ / 2 - (.05 if red else .24)), (x, .855, W_ / 2 + (.24 if red else .05)), .007, "chrome", 12, tess=0); sc.rod((x, .855, -s * (W_ / 2 + .15)), (x, .855, -s * (W_ / 2 + .27)), .016, "rubber", 14, .004, tess=0)
            a = R.uniform(-14, 14)
            for k in range(n):
                z = (k - (n - 1) / 2) * (W_ - .16) / max(n, 2); q = T(x, .855, z) @ RZ(a); mat = "red" if red else "marker_blue"
                sc.box((.020, .062, .026), mat, q @ T(0, -.012, 0), .006, tess=0); sc.box((.022, .018, .024), "rubber", q @ T(.002, -.052, 0), .003, tess=0); sc.lathe([(0, -.012), (.010, -.008), (.012, 0), (.008, .010), (0, .012)], "cork", q @ T(0, .030, 0), 12, tess=0)
        spot("football", T(0, .861, 0)); collide((-L / 2 - .02, 0, -W_ / 2 - .02), (L / 2 + .02, .92, W_ / 2 + .02))

def kitchen(m, L):
    """Kitchen run along a wall, x from 0 to L, +z into the room."""
    with sc.at(m):
        n = round(L / .60); w = L / n; sc.boxa((0, .08, .0), (L, .86, .58), "metal_dark", .004); sc.boxa((.02, 0, .01), (L - .02, .08, .52), "rubber", 0); collide((0, -.2, 0), (L, .90, .61))
        a, b = w * 1 + .06, w * 2 - .06
        for p, q in (((-.01, .86, 0), (a, .90, .62)), ((b, .86, 0), (L + .01, .90, .62)), ((a, .86, 0), (b, .90, .12)), ((a, .86, .47), (b, .90, .62))): sc.boxa(p, q, "oak_mid", .003)
        P.sink(sc, a, b, .90, .12, .47)
        for i in range(n):
            x = i * w
            if i == n - 1: P.fridge(sc, x + .004, x + w - .004, .58); continue
            sc.boxa((x + .003, .10, .58), (x + w - .003, .85, .598), "cabinet_green", .003); hx = x + (w - .055 if i % 2 else .055); sc.rod((hx, .66, .613), (hx, .79, .613), .005, "brass", 8, tess=0)
        for j in range(6):                             # glazed tiles behind the worktop
            for i in range(int(L / .152)): sc.boxa((i * .152 + (.076 if j % 2 else 0) + .001, .902 + j * .077, 0), (min(L, i * .152 + (.076 if j % 2 else 0) + .151), .902 + j * .077 + .075, .009), "glazed2" if j == 1 else "glazed", .0015, seg=1, tess=0)
        for y in (1.50, 1.86): I.slat(sc, (L - .10, .030, .24), "oak_mid", T(L / 2, y, .125), .003, tess=.2); [sc.rod((x, y - .015, .05), (x, y - .10, .008), .007, "brass", 8, tess=0) for x in (.3, L / 2, L - .3)]
        I.strip(sc, (.10, 1.483, .10), (L - .10, 1.483, .10), .012, power=10.0, mat="downlight", chan="g")
        for i in range(9): P.mug(sc, T(.28 + i * .125, 1.515, .13 + (i % 2) * .03), ["plastic_white", "marker_blue", "plastic_white", "red", "book_green"][i % 5], i * 47, False)
        for i in range(6): sc.lathe([(0, 0), (.085, .004), (.11, .014), (.106, .015), (.08, .008), (0, .007)], "plastic_white", T(1.75, 1.515 + i * .012, .13), 32, tess=0)
        P.jar(sc, T(2.1, 1.515, .12)); P.jar(sc, T(2.22, 1.515, .12), .85); I.plantlet(sc, T(L - .3, 1.515, .13)); P.snake_plant(sc, T(.35, 1.875, .12), .42, 6); P.books(sc, T(L - .75, 1.875, .13), 5); I.leafy(sc, T(1.5, 1.95, .13), .22, 9, .24, "leaf", .07, .18, 21); sc.lathe([(0, 0), (.06, 0), (.075, .11), (.066, .115), (.06, .10), (0, .10)], "terracotta", T(1.5, 1.875, .13), 24, tess=0)
        P.coffee_machine(sc, T(w * 2.6, .90, .24)); spot("coffee8", T(w * 2.6, 1.08, .36)); P.kettle(sc, T(w * 3.3, .90, .24)); P.microwave(sc, T(w * 4.15, .90, .22)); P.fruit(sc, T(w * .5, .90, .28)); P.towel(sc, T(w * 2.12, .90, .10)); pic("fridge_note", .16, T(L - w * .5, .62, .604) @ RZ(-4), .006)

def level8():
    lobby("8", (("break", "Break room"), ("training", "Training room"), ("lockers", "Lockers")))
    shells("8", {"floor": None, "side": "plaster", "top": "soffit"}, {"side": "plaster"}, {"side": "plaster", "low": "wall_blue", "lowh": 1.05, "floor": "lino"}); windows("8"); TESS[0] = .22
    planks([(-7.2, 1.34), (-7.2, -2.98), (-2.98, -7.2), (2.98, -7.2), (7.2, -2.98), (7.2, 1.34)]); sc.boxa((-1.6, -.01, 1.32), (-.4, .008, 1.48), "alu", .001, tess=.3)
    # ---- wall to the lobby: kitchen east of the door, television west of it
    kitchen(T(5.75, 0, 1.4 - W) @ RY(180), 5.4)
    with sc.at(T(0, 0, 1.4 - W) @ RY(180)):            # x runs west
        battens((2.0, 0), (6.9, 0), .10, 2.9, .075); panel("break_tv", T(4.2, 1.58, .075), .012, .034); sc.boxa((3.1, .30, .04), (5.3, .56, .42), "oak_dark", .006); sc.boxa((3.08, .56, .04), (5.32, .59, .44), "oak_mid", .004); collide((3.1, 0, 0), (5.3, .59, .44)); P.books(sc, T(3.25, .59, .20), 6); P.snake_plant(sc, T(5.05, .59, .22), .55, 5); P.model_plane(sc, T(4.55, .59, .24) @ RY(-20)); P.wall_clock(sc, T(2.36, 2.2, .045)); spot("clock8", T(2.36, 2.2, .081))
    with sc.at(T(6.32, 0, 1.4 - W) @ RY(180)): p3("menu", .44, T(0, 1.55, .014)); sc.box((.48, h3("menu", .44) + .04, .012), "oak_dark", T(0, 1.55, .006), .003, tess=0)
    # ---- sofas round a low table, facing the north-west windows and each other
    with sc.at(face(315) @ T(0, 0, -4.15)):
        P.rug(sc, T(0, 0, -.2), 3.3, 2.5); sofa(T(0, .012, .92), 2.3, "leather_tan", "SOFA8"); I.tub_chair(sc, T(-1.35, .012, -.75) @ RY(-142), "velvet"); fixed_seat("TUB8", T(-1.35, 0, -.80) @ RY(-142), "Sit in the armchair", 1.08)
        sc.prism(rrect(1.15, .62, .20, 8), .034, "oak_mid", T(0, .40, -.28) @ RX(-90), .010, 3); sc.prism(rrect(.90, .42, .14, 6), .02, "oak_dark", T(0, .17, -.28) @ RX(-90), .004); [sc.rod((sx * .42, 0, -.28 + sz * .19), (sx * .40, .39, -.28 + sz * .17), .016, "oak_dark", 12, tess=0) for sx in (-1, 1) for sz in (-1, 1)]; collide((-.56, 0, -.58), (.56, .42, .02))
        with sc.at(T(.22, .418, -.28) @ RY(12)):       # a game of chess, never finished
            sc.box((.36, .016, .36), "oak_dark", T(0, .008, 0), .003, tess=0)
            for i in range(8):
                for j in range(8):
                    if (i + j) % 2: sc.box((.0395, .001, .0395), "linen", T(-.14 + i * .04, .0165, -.14 + j * .04), 0, tess=0)
            for i, j, c, h_ in ((0, 0, 0, .07), (3, 1, 0, .045), (4, 1, 0, .045), (6, 0, 0, .06), (2, 3, 0, .045), (4, 7, 1, .075), (3, 6, 1, .045), (5, 5, 1, .045), (1, 6, 1, .045), (6, 7, 1, .06), (5, 3, 1, .055)): sc.lathe([(0, 0), (.013, 0), (.014, .005), (.007, .012), (.005, h_ * .6), (.010, h_ * .68), (.009, h_ * .88), (0, h_)], "rubber" if c else "linen", T(-.14 + i * .04, .017, -.14 + j * .04), 14, tess=0)
        P.mug(sc, T(-.33, .418, -.16), "marker_blue", 200); I.pic2(sc, "news", .25, T(-.32, .4185, -.40) @ RX(-90) @ RZ(20)); P.shade_lamp(sc, T(1.62, 0, .85), 1.52, .20, 6.0); collide((1.50, 0, .73), (1.74, 1.3, .97))
    # ---- long table under two lamps in the east
    with sc.at(T(4.35, 0, -2.35) @ RY(-18)):
        sc.prism(rrect(2.1, .92, .10, 6), .036, "oak_mid", T(0, .725, 0) @ RX(-90), .010, 3)
        for s in (-1, 1): beam(sc, (s * .88, 0, -.34), (s * .74, .71, -.16), .05, .05, "oak_dark", (1, 0, 0)); beam(sc, (s * .88, 0, .34), (s * .74, .71, .16), .05, .05, "oak_dark", (1, 0, 0)); beam(sc, (s * .75, .685, -.36), (s * .75, .685, .36), .05, .05, "oak_dark")
        beam(sc, (-.80, .35, 0), (.80, .35, 0), .045, .06, "oak_dark"); collide((-1.05, 0, -.44), (1.05, .745, .44))
        for i, (x, z, a, c) in enumerate(((-.55, .74, 180, "fabric_warm"), (.52, .80, 172, "fabric_blue"), (-.50, -.78, 6, "fabric_blue"), (.55, -.74, 0, "fabric_warm"))): simple_chair(T(x, 0, z) @ RY(a), c); fixed_seat("TABLE8%d" % i, T(x, 0, z) @ RY(a + 180), "Sit at the table", 1.16)
        P.fruit(sc, T(0, .743, 0)); [P.mug(sc, T(x, .743, z), c, a) for x, z, c, a in ((-.60, .26, "plastic_white", 30), (.42, -.25, "red", 140))]; [sc.lathe([(0, .002), (.10, 0), (.13, .012), (.126, .014), (.09, .006), (0, .006)], "plastic_white", T(x, .743, z), 32, tess=0) for x, z in ((-.42, .24), (.58, -.24))]; sc.lathe([(0, 0), (.028, .001), (.036, .012), (.030, .026), (0, .024)], "croissant", T(-.42, .752, .24), 16, tess=0)
        pendant(-.52, 0, 3.0, 1.60, .21, 7.0); pendant(.52, 0, 3.0, 1.60, .21, 7.0)
    # ---- the middle: an island in front of the kitchen, a green shelf behind the sofa, two chairs with a view in the north
    island(T(1.75, 0, -1.02)); room_shelf(face(315) @ T(0, 0, -2.52), 2.1, 3)
    P.rug(sc, T(1.75, 0, -4.92), 2.5, 1.9)
    for i, (x, t, c) in enumerate(((1.02, -20, "velvet"), (2.50, 22, "fabric_warm"))): I.tub_chair(sc, T(x, .012, -4.62) @ RY(t), c); fixed_seat("READ8%d" % i, T(x, 0, -4.66) @ RY(t), "Sit in the armchair", 1.08)
    P.side_table(sc, T(1.76, .012, -4.86), .46, .23); P.mug(sc, T(1.70, .472, -4.80), "book_green", 20); I.pic2(sc, "news", .23, T(1.84, .4735, -4.93) @ RX(-90) @ RZ(-25)); P.shade_lamp(sc, T(.36, 0, -4.28), 1.56, .20, 7.0); collide((.24, 0, -4.40), (.48, 1.3, -4.16)); I.leafy(sc, T(3.30, .32, -5.35), 1.0, 13, .42, "leaf2", .18, .36, 31); sc.lathe([(0, 0), (.15, 0), (.16, .01), (.205, .34), (.195, .352), (.175, .34), (.16, .29), (0, .29)], "terracotta", T(3.30, 0, -5.35), 36, tess=.12); collide((3.10, 0, -5.55), (3.50, 1.0, -5.15))
    # ---- football by the west window, seats along the north and east windows, plants, darts
    table_football(T(-5.25, 0, -.62) @ RY(90)); bench_window(0, -2.7, 2.7, "WIN8N"); bench_window(45, -1.9, 1.9, "WIN8E")
    fern(6.55, -.55, 1.5, 7); fern(-6.62, .72, 1.45, 15)
    with sc.at(face(270)): p3("dart", .46, T(-1.40, 1.72, -(A - .035))); frame(sc, .46, .46, .02, .03, "oak_dark", T(-1.40, 1.72, -(A - .030)), .23, .006, tess=0); spot("darts", T(-1.40, 1.72, -(A - .036)))
    TESS[0] = .25; I.raft(sc, 3.0, .1, 5.0, 1.3, 2.70, 3.0)
    with sc.at(face(315)): I.raft(sc, 0, -4.05, 3.0, 1.9, 2.70, 3.0)
    lights([(-5.6, .4), (-3.6, .4), (-1.0, .4), (-5.25, -1.4), (0, -4.2), (-1.7, -1.6), (1.4, -2.2)], 3.0, 26)
    training8(); lockers8()

def training8():
    TESS[0] = .2
    station("TRAIN", T(3.9, 0, 2.25), (("train_desk", 0, 0),), "training", 2.0, 1)
    with sc.at(T(0, 0, 1.4 + W)): p3("wb", 1.30, T(2.15, 1.62, .012)); frame(sc, 1.30, h3("wb", 1.30), .018, .022, "alu", T(2.15, 1.62, .012), .006, .008, back=False, tess=.3); sc.boxa((1.75, 1.20, .0), (2.55, 1.215, .07), "alu", .003, tess=0); [sc.rod((1.9 + i * .15, 1.223, .03), (2.0 + i * .15, 1.223, .035), .008, ["marker_blue", "red", "led_dark"][i], 10, tess=0) for i in range(3)]; frame_pic("phon", .46, T(5.35, 1.60, 0)); battens((5.85, 0), (6.85, 0), .10, 2.9)
    # model of the airport on a table: runways, terminal and little planes to push
    with sc.at(T(3.0, 0, 4.75)):
        L, D = 2.3, 1.25; sc.boxa((-L / 2, .68, -D / 2), (L / 2, .78, D / 2), "oak_dark", .006); sc.boxa((-L / 2 + .02, .78, -D / 2 + .02), (L / 2 - .02, .786, D / 2 - .02), "book_green", .001); collide((-L / 2, 0, -D / 2), (L / 2, .80, D / 2))
        for sx in (-1, 1): [sc.boxa((sx * (L / 2 - .10) - .04, 0, sz * (D / 2 - .10) - .04), (sx * (L / 2 - .10) + .04, .68, sz * (D / 2 - .10) + .04), "oak_dark", .006, tess=.3) for sz in (-1, 1)]
        k = 2.0 / 3400
        for z, x0, x1 in ((-.36, -1400, 1600), (-.12, -1700, 1700)):
            sc.boxa((x0 * k, .786, z - .022), (x1 * k, .789, z + .022), "rubber", 0, tess=.2); [sc.boxa((x0 * k + .05 + i * .06, .789, z - .0012), (x0 * k + .08 + i * .06, .7894, z + .0012), "plastic_white", 0, tess=0) for i in range(int((x1 - x0) * k / .06) - 1)]
        for x in (-.62, -.30, 0, .32, .66): sc.boxa((x - .007, .786, -.36), (x + .007, .7885, .06), "metal_dark", 0, tess=0)
        sc.boxa((-.95, .786, .05), (.95, .7885, .066), "metal_dark", 0, tess=0); sc.boxa((-.70, .786, .066), (.55, .788, .30), "plastic_grey", 0, tess=0); sc.boxa((-.55, .786, .32), (.40, .83, .42), "plastic_white", .004, tess=0); [sc.boxa((-.48 + i * .20, .786, .20), (-.455 + i * .20, .815, .33), "plastic_white", .002, tess=0) for i in range(5)]
        sc.lathe([(0, 0), (.012, 0), (.009, .055), (.024, .062), (.026, .078), (0, .082)], "oak", T(0, .786, .12), 14, tess=0); [sc.boxa((.62 + i * .13, .786, .16), (.72 + i * .13, .82, .28), ["cabinet", "marker_blue", "red"][i], .003, tess=0) for i in range(3)]
        for i, (x, z, a) in enumerate(((-.85, -.12, 90), (-.38, .15, 200), (-.18, .15, 170), (.05, .15, 184), (.40, .058, -90), (.75, -.36, -90), (.30, -.22, 20))): spot("toy%d" % i, T(x, .794, z) @ RY(a))
    for i, (x, z, a) in enumerate(((2.35, 5.85, 8), (3.55, 5.95, -10))): OUT["CHAIRS"].append(["SPARE_T%d" % i, g3(sc.M() @ T(x, 0, z) @ RY(a)), g3(sc.M() @ T(x, 0, z) @ RY(a))])
    with sc.at(T(1 + W, 0, 0) @ RY(90)): frame_pic("poster_a", .50, T(-4.0, 1.62, 0)); frame_pic("poster_c", .50, T(-4.75, 1.62, 0))
    pendant(2.4, 4.75, 3.0, 1.75, .19, 6.0); pendant(3.6, 4.75, 3.0, 1.75, .19, 6.0); lights([(2.0, 2.4), (3.9, 2.6), (5.7, 2.5), (1.9, 6.5), (5.3, 4.3)], 3.0, 26); fern(1.55, 6.65, 1.3, 31); fern(6.6, 2.2, 1.1, 41)

def lockers8():
    TESS[0] = .18
    for i in range(6):                                 # west wall
        with sc.at(T(-2.3 + .25, 0, 4.56 + i * .40) @ RY(90)):
            P.locker(sc, T(), i)
            if i == 3: spot("my_locker", T(-.185, .065, .238))
            p3("name%d" % [0, 1, 2, 4, 3, 5][i], .13, T(0, 1.60, .241)) if i != 3 else None
    collide((-2.31, 0, 4.36), (-1.80, 1.82, 6.78))
    with sc.at(T(-.98, 0, 6.05) @ RY(90)):             # bench in the middle, clear of the door
        [I.slat(sc, (1.10, .035, .085), "oak_mid", T(0, .44, -.15 + i * .10), .004, tess=.2) for i in range(4)]; [sc.boxa((s * .40 - .02, 0, -.18), (s * .40 + .02, .42, .18), "metal_dark", .004, tess=.3) for s in (-1, 1)]; collide((-.55, 0, -.20), (.55, .46, .20)); P.bag(sc, T(-.42, .46, 0))
        for x in (.30, .44): sc.box((.10, .10, .26), "leather", T(x, .05, .02), .03, 3, tess=0); sc.cyl(.052, .16, "leather", T(x, .16, -.05), 20, .01, tess=0)
    with sc.at(T(1 - W, 0, 0) @ RY(-90)):              # east wall, x runs south: hooks with jackets
        I.slat(sc, (2.0, .12, .024), "oak_mid", T(5.75, 1.72, .012), .003)
        for i in range(6): x = 4.90 + i * .34; sc.tube(smooth([(x, 1.74, .024), (x, 1.735, .07), (x, 1.71, .085), (x, 1.735, .10)], 4), .006, "brass", seg=8, tess=0)
        for i, (k, mat) in enumerate(((0, "hivis"), (1, "hivis"), (2, "fabric_blue"), (4, "fabric_dark"))): P.coat(sc, T(4.90 + k * .34, 1.66, .115), mat, .44, .74 if mat != "hivis" else .62, 20 + i, mat != "hivis")
        sc.boxa((4.75, .10, .04), (6.75, .13, .34), "oak_dark", .004); [sc.box((.095, .10, .27), ["leather", "rubber"][i % 2], T(4.95 + i * .12 + (i // 2) * .10, .18, .19), .03, 3, tess=0) for i in range(8)]; collide((4.75, 0, 0), (6.75, .24, .34))
    with sc.at(T(0, 0, A) @ RY(180)): sc.boxa((-.62, .95, .0), (.42, 1.95, .012), "chrome", .002, tess=.2); frame(sc, 1.04, 1.0, .02, .016, "oak_dark", T(-.10, 1.45, .012), .004, .006, back=False, tess=.3); sc.boxa((-.62, .86, 0), (.42, .885, .12), "oak_mid", .003); P.jar(sc, T(-.4, .885, .06), .7); I.strip(sc, (-.6, 1.99, .04), (.4, 1.99, .04), .014, power=5.0, mat="downlight", chan="g")
    lights([(-.9, 4.7), (-.9, 5.6), (-.9, 6.5)], 3.0, 40, fill=13); P.bin(sc, T(.70, 0, 6.92))
    with sc.at(T(-2.3, 0, 5.56) @ RY(90)):             # oak canopy with a lamp over the lockers
        sc.boxa((-1.22, 2.06, 0), (1.22, 2.10, .66), "oak_mid", .005, tess=.25); sc.boxa((-1.22, 2.00, .635), (1.22, 2.06, .66), "oak_dark", .004, tess=.3); I.strip(sc, (-1.18, 2.056, .59), (1.18, 2.056, .59), .030, power=15.0, mat="downlight", chan="g")
    with sc.at(T(1 - W, 0, 0) @ RY(-90)): sc.boxa((4.74, 2.02, 0), (6.76, 2.06, .22), "oak_mid", .004, tess=.3); I.strip(sc, (4.80, 2.016, .19), (6.70, 2.016, .19), .024, power=10.0, mat="downlight", chan="g")      # over the coats


# ================================================================== level 10: shells only, the machines come from systems/machines
def cable_tray(a, b, y, w=.42, H=3.0):
    """Wire basket under the ceiling with a bundle of cables."""
    a, b = Vector((a[0], y, a[1])), Vector((b[0], y, b[1])); d = (b - a).normalized(); L = (b - a).length; n = Vector((-d.z, 0, d.x))
    for s in (-1, 1): sc.rod(a + n * s * w / 2, b + n * s * w / 2, .005, "steel", 6, tess=0); sc.rod(a + n * s * w / 2 + Vector((0, .06, 0)), b + n * s * w / 2 + Vector((0, .06, 0)), .005, "steel", 6, tess=0)
    for i in range(int(L / .16) + 1): c = a + d * min(L, i * .16); sc.rod(c - n * w / 2, c + n * w / 2, .0035, "steel", 5, tess=0)
    for i in range(int(L / 1.4) + 1): c = a + d * min(L, .2 + i * 1.4); [sc.rod(c + n * s * w / 2, c + n * s * w / 2 + Vector((0, H - y, 0)), .004, "steel", 6, tess=0) for s in (-1, 1)]
    for k, m in enumerate(("marker_blue", "rubber", "marker_blue", "strip_amber", "rubber", "plastic_grey", "rubber")): o = n * (-w * .36 + k * w * .12); sc.tube(smooth([tuple(a + d * L * t + o + Vector((0, .014 + .008 * (k % 2), 0)) + n * .012 * math.sin(k * 2 + t * 9)) for t in [i / 8 for i in range(9)]], 3), .012 if k % 3 else .017, m, seg=7, tess=0)

def tiles(poly, s=.6):
    """Raised floor of square plates with thin joints."""
    x0, x1, z0, z1 = min(p[0] for p in poly), max(p[0] for p in poly), min(p[1] for p in poly), max(p[1] for p in poly); i0 = math.floor(x0 / s); j0 = math.floor(z0 / s)
    for i in range(i0, math.ceil(x1 / s)):
        for j in range(j0, math.ceil(z1 / s)):
            q = cut(poly, i * s, (i + 1) * s, j * s, (j + 1) * s)
            if len(q) > 2: hflat(q, 0, "laminate" if (i * 7 + j * 5) % 11 else "vent", tess=.3)
    for i in range(i0, math.ceil(x1 / s) + 1):         # the joints lie on top, a little darker than the plates, so that they are seen as lines and not as dots
        q = cut(poly, i * s - .003, i * s + .003); hflat(q, .0006, "plastic_grey", tess=.3) if len(q) > 2 else None
    for j in range(j0, math.ceil(z1 / s) + 1):
        q = cut(poly, None, None, j * s - .003, j * s + .003); hflat(q, .0006, "plastic_grey", tess=.3) if len(q) > 2 else None

def level10():
    lobby("10", (("server", "Server hall"), ("telecom", "Telecom room"), ("battery", "Battery room")))
    o = {"floor": None, "side": "plaster", "low": "wall_blue", "lowh": 1.1, "top": "soffit"}; ps = shells("10", o, o, {"floor": "concrete", "side": "plaster", "low": "wall_blue", "lowh": 1.1, "top": "soffit"}); TESS[0] = .3; tiles(ps[0]); tiles(ps[1])
    for z in (-5.6, -3.4, -1.2): [batten_lamp(x, z, 1.4, 0, 3.0, 66) for x in ((-1.9, 0.0, 1.9) if z < -5 else (-4.4, -1.5, 1.5, 4.4))]
    batten_lamp(3.0, 2.7, 1.4, 0, 3.0, 40); batten_lamp(5.0, 2.7, 1.4, 0, 3.0, 40); batten_lamp(3.0, 5.0, 1.4, 0, 3.0, 40); batten_lamp(-.6, 5.0, 1.2, 0, 3.0, 34); batten_lamp(-.6, 6.4, 1.2, 0, 3.0, 34)
    cable_tray((-6.4, -2.3), (6.4, -2.3), 2.62); cable_tray((-6.4, -4.5), (6.4, -4.5), 2.62); cable_tray((0, .9), (0, -6.6), 2.74, .5); cable_tray((1.5, 3.8), (6.0, 3.8), 2.62)
    with sc.at(T(0, 0, 1.4 - W) @ RY(180)): p3("volt", .22, T(2.0, 1.62, .004)); P.extinguisher(sc, T(-.12, 0, .13)); pic("extsign", .10, T(-.12, .74, .003)); collide((-.22, 0, 0), (-.02, .55, .24)); frame_pic("map", .80, T(-2.2, 1.62, 0))
    with sc.at(T(1 - W, 0, 0) @ RY(-90)): p3("volt", .20, T(4.9, 1.62, .004))
    telecom10()

def cable_drum(m, r, w, cable, mat="oak_mid"):
    """Wooden drum with cable; its axle runs along x."""
    with sc.at(m):
        for q in (-1, 1): sc.cyl(r, .016, mat, T(q * w / 2, 0, 0) @ RZ(90), 40, .003, tess=0); sc.cyl(r * .24, .020, "metal_dark", T(q * w / 2, 0, 0) @ RZ(90), 20, .002, tess=0)
        for i in range(9): sc.cyl(r * .76 + .005 * (i % 2), w / 9.4, cable, T(-w / 2 + w * (i + .5) / 9, 0, 0) @ RZ(90), 36, w / 30, tess=0)

def stool(m, H=.62):
    with sc.at(m): sc.cyl(.17, .06, "leather", T(0, H - .03, 0), 36, .018, tess=0); sc.cyl(.05, .03, "metal_dark", T(0, H - .075, 0), 20, .004, tess=0); sc.rod((0, .10, 0), (0, H - .07, 0), .020, "chrome", 18, tess=0); sc.tube([(.15 * math.cos(i / 24 * math.tau), .26, .15 * math.sin(i / 24 * math.tau)) for i in range(25)], .009, "chrome", seg=8, tess=0); [sc.rod((0, .26, 0), (.15 * math.cos(a), .26, .15 * math.sin(a)), .006, "chrome", 8, tess=0) for a in (0, 2.09, 4.19)]; [(sc.rod((0, .11, 0), (.23 * math.cos(a), .060, .23 * math.sin(a)), .015, "metal_dark", 10, tess=0), sc.cyl(.026, .020, "rubber", T(.23 * math.cos(a), .027, .23 * math.sin(a)) @ RX(90), 16, .004, tess=0)) for a in [i * math.tau / 5 for i in range(5)]]; collide((-.17, 0, -.17), (.17, H, .17))

def telecom10():
    """The telecom room between the working cabinets of the machines helper: a second row of racks, a test bench, cable drums, a ladder, a store cabinet."""
    TESS[0] = .3
    for i, x in enumerate((2.85, 3.46, 4.07)):         # second row, front to the north; cables rise into the tray above
        P.rack(sc, T(x, 0, 3.97) @ RY(180), 11 + i)
        with sc.at(T(x, 0, 3.97)): sc.boxa((-.27, .10, .401), (.27, 1.88, .412), "vent", .002, tess=.4); sc.rod((.22, .92, .425), (.22, 1.10, .425), .006, "alu", 8, tess=0); [sc.boxa((-.24, .22 + j * .07, .4125), (.17, .245 + j * .07, .4132), "metal_dark", 0, tess=0) for j in range(22)]
        for k in range(5): a = x - .16 + k * .08; sc.tube(smooth([(a, 1.97, 3.80), (a + .01 * (k - 2), 2.20, 3.80 + .02 * (k % 2)), (a - .02 * (k - 2), 2.45, 3.76), (a, 2.64, 3.70 + .04 * k)], 4), .011 if k % 2 else .014, ("marker_blue", "rubber", "strip_amber", "plastic_grey", "rubber")[k], seg=7, tess=0)
    sc.boxa((2.545, 1.98, 3.61), (4.375, 2.03, 4.37), "metal_dark", .005, tess=.3); collide((2.55, 0, 3.58), (4.37, 2.06, 4.39))
    for x, t in ((2.55, -90), (4.37, 90)):             # light end panels with a frame and a row of screws
        with sc.at(T(x, 0, 3.99) @ RY(t)): sc.boxa((-.375, .08, .0), (.375, 1.96, .008), "cabinet", .003, tess=.2); [sc.boxa((-.33, y, .008), (.33, y + .012, .0095), "metal_dark", 0, tess=0) for y in (.40, 1.86)]; [sc.cyl(.006, .003, "steel", T(a, b, .009) @ RX(90), 10, 0, tess=0) for a in (-.345, .345) for b in (.12, .72, 1.32, 1.92)]; sc.boxa((-.375, 0, 0), (.375, .08, .006), "rubber", 0, tess=0)
    with sc.at(T(2.54, 0, 3.98) @ RY(-90)): p3("n_telecom", .42, T(0, 1.62, .0165)); sc.boxa((-.22, 1.575, .0), (.22, 1.665, .0145), "oak_dark", .002, tess=0)
    with sc.at(T(1 + W, 0, 5.0) @ RY(90)):             # drums on two axles, west wall
        for x in (-.66, .66):
            for z in (.04, .50): sc.boxa((x - .02, 0, z - .02), (x + .02, 1.62, z + .02), "metal_dark", .004, tess=.4)
            for y in (.10, .44, 1.20, 1.60): sc.boxa((x - .015, y - .02, .04), (x + .015, y + .02, .50), "metal_dark", .003, tess=0)
        for y in (.44, 1.20): sc.rod((-.70, y + .02, .27), (.70, y + .02, .27), .014, "steel", 14, tess=0)
        sc.boxa((-.66, 1.60, .02), (.66, 1.625, .52), "oak_mid", .004, tess=.3)
        for x, w, c in ((-.42, .34, "marker_blue"), (.0, .34, "rubber"), (.43, .32, "strip_amber")): cable_drum(T(x, .46, .27), .34, w, c)
        for x, w, c in ((-.46, .24, "plastic_grey"), (-.14, .24, "marker_blue"), (.18, .24, "plastic_white"), (.48, .20, "rubber")): cable_drum(T(x, 1.22, .27), .23, w, c, "plastic_black" if c == "plastic_white" else "oak_mid")
        for i, (x, w, h) in enumerate(((-.40, .34, .22), (.04, .40, .16), (.42, .26, .26))): sc.box((w, h, .32), "cork", T(x, 1.625 + h / 2, .27) @ RY(i * 5 - 4), .004, tess=.3); sc.box((.04, h + .001, .321), "soffit", T(x, 1.625 + h / 2, .27) @ RY(i * 5 - 4), 0, tess=0)
        collide((-.69, 0, 0), (.69, 1.86, .62))
    with sc.at(T(A, 0, 2.22) @ RY(-90)):               # test bench under the east wall, x runs south
        sc.boxa((-.70, .86, .01), (.70, .90, .66), "oak_mid", .006, tess=.2); [sc.boxa((x - .025, 0, z - .025), (x + .025, .86, z + .025), "metal_dark", .004, tess=.4) for x in (-.66, .66) for z in (.06, .61)]; sc.boxa((-.66, .20, .06), (.20, .225, .60), "metal_dark", .003, tess=.3)
        sc.boxa((.22, .06, .06), (.64, .84, .62), "cabinet", .004, tess=.3)
        for j in range(4): sc.boxa((.232, .08 + j * .19, .62), (.628, .262 + j * .19, .636), "cabinet", .004, tess=.3); sc.rod((.34, .22 + j * .19, .65), (.52, .22 + j * .19, .65), .006, "alu", 8, tess=0)
        for i, (x, w, h) in enumerate(((-.48, .32, .26), (-.10, .36, .20))): sc.box((w, h, .40), "cork", T(x, .225 + h / 2, .33) @ RY(6 - i * 9), .004, tess=.3)
        sc.boxa((-.70, .90, .005), (.70, 1.34, .022), "plastic_grey", .003, tess=.25); [sc.cyl(.004, .003, "rubber", T(-.62 + i * .08, .98 + j * .08, .0225) @ RX(90), 8, 0, tess=0) for i in range(16) for j in range(5)]
        for i, c in enumerate(("red", "strip_amber", "marker_blue", "plastic_black", "red")): x = .28 + i * .075; sc.rod((x, 1.06, .040), (x, 1.17, .040), .009, c, 10, tess=0); sc.rod((x, 1.17, .040), (x, 1.27, .040), .0035, "steel", 8, tess=0); sc.rod((x, 1.17, .02), (x, 1.17, .05), .003, "steel", 6, tess=0)
        sc.boxa((-.70, 1.36, .005), (.70, 1.385, .32), "oak_mid", .004, tess=.25); [sc.boxa((x - .012, 1.20, .005), (x + .012, 1.36, .26), "metal_dark", .003, tess=0) for x in (-.62, .62)]; I.strip(sc, (-.62, 1.356, .26), (.62, 1.356, .26), .026, power=9.0, mat="downlight", chan="g")
        sc.box((.62, .003, .42), "fabric_blue", T(-.12, .9018, .40), 0, tess=.2); p3("s_esd", .15, T(-.58, 1.28, .024))
        with sc.at(T(-.42, .90, .24) @ RY(14)):        # oscilloscope
            sc.boxa((-.17, .015, -.13), (.17, .235, .10), "cabinet", .008, tess=.3); sc.rbox((.17, .13, .004), .006, "screen_small", T(-.06, .13, .1015), 0, tess=0); [sc.cyl(.012, .014, "plastic_black", T(.075 + (i % 2) * .05, .19 - (i // 2) * .05, .107) @ RX(90), 16, .003, tess=0) for i in range(6)]; [sc.cyl(.008, .012, "brass", T(-.12 + i * .06, .038, .106) @ RX(90), 14, .002, tess=0) for i in range(3)]; [sc.box((.03, .015, .20), "rubber", T(q * .13, .0075, -.01), .003, tess=0) for q in (-1, 1)]
            sc.tube(smooth([(-.12, .038, .115), (-.10, .02, .17), (.02, .006, .22), (.16, .006, .19), (.24, .012, .24)], 5), .0035, "rubber", seg=7, tess=0)
        with sc.at(T(-.02, .90, .38) @ RY(-6)): sc.boxa((-.17, .006, -.11), (.17, .05, .11), "metal_light", .004, tess=0); sc.boxa((-.155, .050, -.10), (.155, .052, .10), "led_dark", 0, tess=0); [sc.box((.03 + .012 * (i % 3), .012, .022), ["plastic_black", "metal_dark", "steel"][i % 3], T(-.125 + (i % 6) * .05, .058, -.06 + (i // 6) * .06), .001, tess=0) for i in range(18)]      # a module with its lid off
        with sc.at(T(.42, .90, .22) @ RY(-10)): sc.boxa((-.07, 0, -.08), (.07, .10, .08), "marker_blue", .006, tess=0); sc.cyl(.014, .012, "plastic_white", T(-.03, .055, .085) @ RX(90), 16, .003, tess=0); sc.rbox((.045, .022, .003), .003, "screen_small", T(.03, .065, .081), 0, tess=0); sc.tube(smooth([(.05, .02, .08), (.10, .01, .16), (.02, .02, .24), (-.06, .05, .22)], 5), .004, "rubber", seg=7, tess=0); sc.rod((-.06, .05, .22), (-.13, .085, .20), .008, "strip_amber", 10, tess=0); sc.rod((-.13, .085, .20), (-.17, .105, .19), .003, "steel", 8, tess=0)
        with sc.at(T(.30, .90, .50) @ RY(20)): sc.rbox((.075, .15, .03), .010, "strip_amber", T(0, .016, 0) @ RX(-90), .006, tess=0); sc.rbox((.05, .035, .002), .003, "screen_small", T(0, .032, -.04) @ RX(-90), 0, tess=0); sc.cyl(.018, .006, "plastic_black", T(0, .034, .02), 18, .002, tess=0)
        for x, c in ((-.55, "cabinet"), (-.24, "metal_light")): sc.boxa((x - .13, 1.386, .03), (x + .13, 1.52, .27), c, .005, tess=0); [sc.cyl(.014, .012, "plastic_black", T(x - .08 + i * .055, 1.42, .276) @ RX(90), 14, .003, tess=0) for i in range(4)]; sc.rbox((.12, .035, .003), .003, "screen_small", T(x - .03, 1.475, .271), 0, tess=0)
        P.books(sc, T(.12, 1.386, .14), 6); [sc.box((.14, .10, .20), ["marker_blue", "red"][i], T(.40 + i * .18, 1.436, .16), .006, tess=0) for i in range(2)]; P.mug(sc, T(.60, .90, .46), "plastic_white", 60)
        collide((-.70, 0, 0), (.70, .92, .66)); collide((-.70, 1.18, 0), (.70, 1.56, .32)); stool(T(-.22, 0, .86))
    with sc.at(T(5.93, 0, 1.4 + W)):                   # ladder against the north wall
        for q in (-1, 1): sc.rod((q * .20, .02, .46), (q * .17, 2.36, .05), .021, "alu", 12, tess=.4); sc.box((.05, .035, .06), "rubber", T(q * .20, .0175, .46), .006, tess=0)
        for i in range(8): f = .115 + i * .115; sc.rod((-.20 + .03 * f, .02 + 2.34 * f, .46 - .41 * f), (.20 - .03 * f, .02 + 2.34 * f, .46 - .41 * f), .013, "alu", 10, tess=0)
        collide((-.23, 0, 0), (.23, 2.38, .50))
    with sc.at(face(135)):                             # store cabinet in the south-east corner
        sc.boxa((1.68, .06, -7.19), (2.62, .96, -6.79), "cabinet", .005, tess=.25); sc.boxa((1.70, 0, -7.17), (2.60, .06, -6.82), "rubber", 0); sc.boxa((1.66, .96, -7.20), (2.64, .985, -6.77), "oak_mid", .004, tess=.25)
        for q in (0, 1): sc.boxa((1.69 + q * .465, .075, -6.79), (2.145 + q * .465, .945, -6.774), "cabinet", .004, tess=.3); hx = 2.10 if q == 0 else 2.20; sc.rod((hx, .60, -6.758), (hx, .74, -6.758), .006, "alu", 8, tess=0)
        with sc.at(T(1.92, .985, -6.98) @ RY(8)): sc.boxa((-.19, 0, -.10), (.19, .15, .10), "red", .008, tess=0); sc.boxa((-.19, .15, -.10), (.19, .19, .10), "red", .014, tess=0); sc.tube(smooth([(-.08, .19, 0), (-.07, .235, 0), (.07, .235, 0), (.08, .19, 0)], 4), .008, "plastic_black", seg=8, tess=0); [sc.box((.03, .04, .006), "steel", T(q * .11, .15, .102), .001, tess=0) for q in (-1, 1)]
        for i, c in enumerate(("marker_blue", "strip_amber", "plastic_grey")): sc.cyl(.055, .045, c, T(2.28 + (i % 2) * .13, .985 + .0225 + .047 * (i // 2), -6.96), 28, .006, tess=0)
        I.succulent(sc, T(2.52, .985, -7.06), 1.0); frame_pic("map", .74, T(2.15, 1.62, -A)); collide((1.66, 0, -7.2), (2.64, 1.0, -6.75))
    P.bin(sc, T(6.55, 0, 3.22)); batten_lamp(6.15, 2.55, 1.2, 90, 3.0, 38); batten_lamp(2.0, 5.0, 1.2, 90, 3.0, 30)


# ================================================================== the plant hall
def pipe(pts, r, mat="steel", step=1.6, up=None):
    """Pipe with clamps; up: height of the ceiling the hangers reach."""
    sc.tube(smooth(pts, 5) if len(pts) > 2 else pts, r, mat, seg=18, tess=.5)
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b); d = b - a
        if abs(d.y) > .3 or d.length < 1: continue
        for i in range(int(d.length / step) + 1): c = a + d.normalized() * (.3 + i * step); q = Vector((0, 1, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4(); q.translation = c; sc.cyl(r + .008, .03, "metal_dark", q, 20, .002, tess=0); sc.rod(c, (c.x, up, c.z), .005, "steel", 6, tess=0) if up else None

def levelB():
    H = 4.2; TESS[0] = .34; hall = "concrete"; g = dict(tess=.34)
    # floor and ceiling of the whole rectangle, except the stairs core behind the lift wall
    for x0, x1, z0, z1 in ((-9, 9, -7, 2.2 - W), (-2.3 + W, 9, 2.2 - W, 7), (-9, -7.2 - W, 2.2 - W, LZ)): hflat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], 0, "epoxy"); hflat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], H, "plaster_dark", False)
    P_ = [(-9, LZ), (-9, -7), (9, -7), (9, 1 - W)]; walls = [((-9, LZ), (-9, -7)), ((-9, -7), (9, -7)), ((9, -7), (9, 1 - W)), ((9, 1 - W), (3 - W, 1 - W)), ((3 - W, 1 - W), (3 - W, 7)), ((3 - W, 7), (-2.3 + W, 7)), ((-2.3 + W, 7), (-2.3 + W, 2.2 - W)), ((-2.3 + W, 2.2 - W), (-7.2 - W, 2.2 - W)), ((-7.2 - W, 2.2 - W), (-7.2 - W, LZ)), ((-7.2 - W, LZ), (-9, LZ))]
    def run(a, b, holes=(), up=hall, low="wall_blue", y1=H, dado=1.25):
        """a -> b with the room on the right hand."""
        va, vb = Vector(a), Vector(b); L = (vb - va).length; d = (vb - va) / L; hs = []
        for p, q, h0, h1 in holes: s = sorted(((Vector(p) - va).dot(d), (Vector(q) - va).dot(d))); hs.append((s[0], s[1], h0, h1))
        m = wall(a, b, dado, y1, up, hs); wall(a, b, 0, dado, low, hs)
        cuts = [0.0] + [v for h in sorted(hs) for v in h[:2]] + [L]
        for s0, s1 in zip(cuts[::2], cuts[1::2]):
            if s1 - s0 > .02: collide((s0, -.2, -.10), (s1, y1, 0), m); sc.box((s1 - s0, .10, .014), "rubber", m @ T((s0 + s1) / 2, .05, .006), .003, tess=.4); sc.box((s1 - s0, .035, .004), "strip_amber", m @ T((s0 + s1) / 2, dado, .002), 0, tess=.4)
        for h in hs: collide((h[0], h[3], -.10), (h[1], y1, 0), m)
    lob = ((-4.9, 2.2), (-3.3, 2.2), 0, 2.4); shop = ((3, 1.9), (3, 3.1), 0, 2.4)
    for a, b in walls: run(a, b, [lob] if a[1] == b[1] and abs(a[1] - 2.14) < .01 else ([shop] if a[0] == b[0] and abs(a[0] - 2.94) < .01 else []))
    # workshop
    q = [(3 + W, 1 + W), (9, 1 + W), (9, 7), (3 + W, 7)]; [run(a, b, [shop] if a[0] == b[0] and a[0] < 4 else [], "plaster", "wall_blue") for a, b in zip(q, q[1:] + q[:1])]
    hflat([(3, 1), (9, 1), (9, 7), (3, 7)], .001, "epoxy")          # its ceiling is the one of the hall
    # lift lobby, lower
    HL = 3.0; room([(-7.2, LZ), (-7.2, 2.2 + W), (-2.3 - W, 2.2 + W), (-2.3 - W, LZ)], HL, "epoxy", "soffit", "plaster", "wall_blue", 1.25, holes=[((LIFT_X - LW / 2, LZ), (LIFT_X + LW / 2, LZ), 0, LH, "door"), (lob[0], lob[1], 0, 2.4, "door")]); lift_front(); call_plate(); stairs_door(T(STAIR_X, 0, LZ) @ RY(180), "8", None); lights([(-5.8, 3.1), (-3.6, 3.1)], HL, 30)
    with sc.at(T(0, 0, LZ) @ RY(180)): p3("directory", .36, T(4.05, 1.62, .010)); spot("directory", T(4.05, 1.62, .012), w=.36, h=h3("directory", .36)); p3("volt", .24, T(6.55, 1.75, .004)); P.extinguisher(sc, T(6.95, 0, .13)); collide((6.85, 0, 0), (7.05, .55, .24))
    with sc.at(T(0, 0, 2.2 - W) @ RY(180)): p3("lv_B", .62, T(5.5, 1.95, .008)); p3("n_lift", .62, T(4.1, 2.62, .004))
    for m, w, hh in ((T(-4.1, 0, 2.2), 1.6, 2.4), (T(3, 0, 2.5) @ RY(90), 1.2, 2.4)):         # steel frames round the two openings
        with sc.at(m): [sc.boxa((s * w / 2 - (.05 if s > 0 else 0), 0, -W - .015), (s * w / 2 + (.05 if s < 0 else 0), hh, W + .015), "metal_dark", .004, tess=.3) for s in (-1, 1)]; sc.boxa((-w / 2, hh - .05, -W - .015), (w / 2, hh, W + .015), "metal_dark", .004, tess=.3)
    with sc.at(T(3 - W, 0, 0) @ RY(-90)): p3("n_workshop", .62, T(2.5, 2.62, .004)); P.extinguisher(sc, T(1.55, 0, .13)); collide((1.45, 0, 0), (1.65, .55, .24)); pic("extsign", .12, T(1.55, .78, .003))
    with sc.at(T(0, 0, -7)): p3("n_plant", 1.3, T(0, 3.05, .004)); [p3("volt", .30, T(x, 1.75, .004)) for x in (-7.2, -2.0)]
    # painted ways and the places of the machines
    def line(x0, z0, x1, z1, w=.07, mat="strip_amber"): hflat([(min(x0, x1) - (w / 2 if x0 == x1 else 0), min(z0, z1) - (w / 2 if z0 == z1 else 0)), (max(x0, x1) + (w / 2 if x0 == x1 else 0), min(z0, z1) - (w / 2 if z0 == z1 else 0)), (max(x0, x1) + (w / 2 if x0 == x1 else 0), max(z0, z1) + (w / 2 if z0 == z1 else 0)), (min(x0, x1) - (w / 2 if x0 == x1 else 0), max(z0, z1) + (w / 2 if z0 == z1 else 0))], .0015, mat, tess=.5)
    for x0, z0, x1, z1 in ((-8.6, -6.6, -5.9, -3.9), (-4.6, -6.1, .6, -3.4), (1.4, -6.6, 4.6, -3.9), (5.4, -6.6, 8.6, -.9), (-8.6, -2.1, -5.9, .1)): line(x0, z0, x1, z0); line(x0, z1, x1, z1); line(x0, z0, x0, z1); line(x1, z0, x1, z1)
    for x in (-4.75, -3.45): line(x, -1.7, x, 2.1, .09, "plastic_white")
    # columns, beams, pipes, trays, lamps
    for x in (-5.2, .95, 5.0):
        sc.box((.36, H, .36), "concrete", T(x, H / 2, -2.85 if x != 5.0 else .3), .02, tess=.35); z = -2.85 if x != 5.0 else .3; collide((x - .18, 0, z - .18), (x + .18, H, z + .18)); [sc.box((.372, .22, .372), "strip_amber" if i % 2 == 0 else "rubber", T(x, .11 + i * .22, z), .02, tess=0) for i in range(5)]
    for z in (-2.85, .55): sc.boxa((-9, H - .36, z - .16), (9, H, z + .16), "concrete", .01, tess=.4)
    pipe([(-8.6, 3.35, -6.75), (8.7, 3.35, -6.75)], .11, "led_dark", up=H); pipe([(-8.6, 3.38, -6.42), (8.7, 3.38, -6.42)], .08, "marker_blue", up=H); pipe([(-8.75, 3.0, -6.5), (-8.75, 3.0, 3.6)], .075, "red", up=H); pipe([(-8.75, 3.0, -1.0), (-8.75, 3.0, -1.2), (-8.75, .55, -1.2)], .075, "red")
    for z in (-5.0, -2.2): [batten_lamp(x, z, 1.5, 0, 3.55, 62, .0) for x in (-7.2, -4.0, -.8, 2.6, 6.0)]; [[sc.rod((x + s * .55, 3.55, z), (x + s * .55, H, z), .004, "steel", 6, tess=0) for s in (-1, 1)] for x in (-7.2, -4.0, -.8, 2.6, 6.0)]
    for x, z in ((-6.6, .9), (-.8, 1.4), (1.4, 5.2), (-.8, 5.2), (5.4, .1)): batten_lamp(x, z, 1.5, 0, 3.55, 52); [sc.rod((x + s * .55, 3.55, z), (x + s * .55, H, z), .004, "steel", 6, tess=0) for s in (-1, 1)]
    for x, z in ((4.6, 2.9), (7.4, 2.9), (4.6, 5.4), (7.4, 5.4)): batten_lamp(x, z, 1.5, 0, 3.3, 48); [sc.rod((x + s * .55, 3.3, z), (x + s * .55, H, z), .004, "steel", 6, tess=0) for s in (-1, 1)]
    cable_tray((-8.4, -3.25), (8.6, -3.25), 3.4, .5, H); cable_tray((-1.9, 1.7), (-1.9, 6.7), 3.3, .4, H)
    for x, z, sx, sz in ((-9, LZ, -1, 1), (-9, -7, -1, -1), (9, -7, 1, -1), (9, 1 - W, 1, 1), (3 - W, 7, 1, 1), (-2.3 + W, 7, -1, 1), (-7.2 - W, LZ, 1, 1), (3 + W, 1 + W, -1, -1), (9, 1 + W, 1, -1), (9, 7, 1, 1), (3 + W, 7, -1, 1)): collide((min(x, x + sx * .05), 0, min(z, z + sz * .05)), (max(x, x + sx * .05), H, max(z, z + sz * .05)))   # posts that close the corners
    collide((-9.3, -.3, -7.3), (9.3, 0, 7.3)); collide((-9.3, H, -7.3), (9.3, H + .1, 7.3))
    plant_dress(H)
    # something to sit on for the person who waits for the generator
    with sc.at(T(-.9, 0, 6.55)): [I.slat(sc, (1.5, .035, .085), "oak_mid", T(0, .44, -.15 + i * .10), .004, tess=.25) for i in range(4)]; [sc.boxa((s * .58 - .02, 0, -.18), (s * .58 + .02, .42, .18), "metal_dark", .004, tess=.3) for s in (-1, 1)]; collide((-.75, 0, -.20), (.75, .46, .20)); fixed_seat("BENCHB", T(0, 0, 0), "Sit on the bench")
    with sc.at(T(0, 0, 7) @ RY(180)): frame_pic("poster_d", .55, T(.9, 1.75, 0)); p3("quick", .55, T(-.35, 1.75, .006))


def bent(pts, r):
    """Straight runs with round elbows."""
    out = [Vector(pts[0])]
    for a, b, c in zip(pts, pts[1:], pts[2:]):
        a, b, c = Vector(a), Vector(b), Vector(c); p, q = b + (a - b).normalized() * r, b + (c - b).normalized() * r
        for i in range(8): t = i / 7; out.append(p * (1 - t) ** 2 + b * 2 * t * (1 - t) + q * t * t)
    return [tuple(v) for v in out + [Vector(pts[-1])]]

def pipe_run(pts, r, mat, up=None, step=1.7, wall_z=None):
    """Pipe with elbows, joints and hangers (up: height they reach) or brackets on the wall behind (wall_z)."""
    sc.tube(bent(pts, r * 2.6), r, mat, seg=20, tess=.45)
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b); d = b - a; n = d.normalized(); q = Vector((0, 1, 0)).rotation_difference(n).to_matrix().to_4x4()
        for i in range(max(1, int((d.length - .6) / step) + 1)):
            c = a + n * (.45 + i * step)
            if (c - a).length > d.length - .15: break
            m = q.copy(); m.translation = c; sc.cyl(r + .010, .035, "metal_dark", m, 22, .003, tess=0)
            if abs(n.y) < .3 and up: sc.rod(c + Vector((0, r, 0)), (c.x, up, c.z), .006, "steel", 6, tess=0)
            elif wall_z is not None: sc.boxa((c.x - .02, c.y - .02, min(c.z, wall_z)), (c.x + .02, c.y + .02, max(c.z, wall_z)), "metal_dark", .003, tess=0)

def collar(p, n, r):
    q = Vector((0, 1, 0)).rotation_difference(Vector(n)).to_matrix().to_4x4(); q.translation = Vector(p) + Vector(n) * .012; sc.cyl(r * 1.8, .024, "steel", q, 28, .004, tess=0)

def gate_valve(p, n, r):
    """Shut-off valve in a pipe; hung so high that one needs the ladder."""
    n = Vector(n); q = Vector((0, 1, 0)).rotation_difference(n).to_matrix().to_4x4()
    def at(d): m = q.copy(); m.translation = Vector(p) + n * d; return m
    sc.cyl(r * 1.45, .16, "metal_dark", at(0), 24, .02, tess=0)
    for d in (-.10, .10): sc.cyl(r * 1.9, .022, "metal_dark", at(d), 28, .003, tess=0); [sc.cyl(.009, .040, "steel", at(d) @ T(r * 1.62 * math.cos(k * math.tau / 6), 0, r * 1.62 * math.sin(k * math.tau / 6)), 8, .001, tess=0) for k in range(6)]
    with sc.at(T(*p)): sc.cyl(r * .8, .09, "metal_dark", T(0, r * 1.45 + .03, 0), 20, .006, tess=0); sc.rod((0, r, 0), (0, r * 1.45 + .20, 0), .010, "steel", 10, tess=0); y = r * 1.45 + .17; w = max(.075, r * 1.2); sc.tube([(w * math.cos(i / 24 * math.tau), y, w * math.sin(i / 24 * math.tau)) for i in range(25)], .010, "red", seg=9, tess=0); [sc.rod((0, y, 0), (w * math.cos(a), y, w * math.sin(a)), .006, "red", 8, tess=0) for a in (0, 1.571, 3.1416, 4.712)]

def pallet(m, seed=0):
    """Euro pallet, 1.20 (x) by 0.80 (z), 0.144 high."""
    with sc.at(m):
        for z in (-.35, 0, .35): sc.boxa((-.60, 0, z - .05), (.60, .022, z + .05), "oak_mid", .002, tess=0); [sc.boxa((x - .07, .022, z - .05), (x + .07, .100, z + .05), "oak_dark", .002, tess=0) for x in (-.53, 0, .53)]; 
        for x in (-.53, 0, .53): sc.boxa((x - .07, .100, -.40), (x + .07, .122, .40), "oak_mid", .002, tess=0)
        for i in range(5): z = -.34 + i * .17; sc.boxa((-.60, .122, z - (.072 if i % 2 == 0 else .05)), (.60, .144, z + (.072 if i % 2 == 0 else .05)), "oak_mid", .002, tess=0)

def floor_drain(x0, z0, x1, z1, y=.0018):
    """Flush steel channel with slots."""
    hflat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y, "steel", tess=.4); lx = x1 - x0 > z1 - z0; L = (x1 - x0) if lx else (z1 - z0); n = int(L / .05)
    for i in range(n):
        t = (i + .5) * L / n; a, b, c, d = (x0 + t - .012, x0 + t + .012, z0 + .025, z1 - .025) if lx else (x0 + .025, x1 - .025, z0 + t - .012, z0 + t + .012); hflat([(a, c), (b, c), (b, d), (a, d)], y + .0008, "rubber", tess=1.0)

def plant_dress(H):
    """What stands and hangs between the lobby, the workshop and the pumps. Nothing here is a control."""
    N = 1 - W                                          # north face of the workshop wall
    # ---- pipes along the workshop wall and round its corner
    for z, x, mat, tag in ((.74, 2.72, "marker_blue", "s_water"), (.50, 2.48, "led_dark", "s_return")):
        pipe_run([(9, 3.28, z), (x, 3.28, z), (x, 3.28, 7)], .070, mat, up=H - .36 if z > .6 else H); collar((9, 3.28, z), (-1, 0, 0), .07); collar((x, 3.28, 7), (0, 0, -1), .07); gate_valve((6.15 if z > .6 else 5.75, 3.28, z), (1, 0, 0), .07); gate_valve((x, 3.28, 4.9 if z > .6 else 4.4), (0, 0, 1), .07)
    with sc.at(T(0, 0, .50 - .085) @ RY(180)): [(sc.boxa((x - .245, 3.225, -.012), (x + .245, 3.335, -.002), "metal_dark", .002, tess=0), p3("s_return", .48, T(x, 3.28, 0))) for x in (-7.6, -3.6)]
    with sc.at(T(2.48 - .085, 0, 0) @ RY(-90)): sc.boxa((5.355, 3.225, -.012), (5.845, 3.335, -.002), "metal_dark", .002, tess=0); p3("s_return", .48, T(5.6, 3.28, 0))
    pipe_run([(3.34, 0, N - .13), (3.34, 2.78, N - .13), (9, 2.78, N - .13)], .055, "red", wall_z=N); collar((3.34, 0, N - .13), (0, 1, 0), .055); collar((9, 2.78, N - .13), (-1, 0, 0), .055); gate_valve((7.2, 2.78, N - .13), (1, 0, 0), .055); collide((3.26, 0, N - .22), (3.42, 2.8, N))
    pipe_run([(5.6, 2.78, N - .13), (5.6, H, N - .13)], .035, "red", wall_z=N)
    with sc.at(T(0, 0, N - .20) @ RY(180)): sc.boxa((-4.745, 2.725, -.012), (-4.255, 2.835, -.002), "metal_dark", .002, tess=0); p3("s_fire", .48, T(-4.5, 2.78, 0))
    with sc.at(T(0, 0, N) @ RY(180)):                  # signs at eye height; x runs west
        for n, x in (("s_ears", -5.62), ("s_flame", -5.92)): sc.boxa((x - .125, 1.60, 0), (x + .125, 1.90, .004), "alu", .001, tess=0); p3(n, .24, T(x, 1.75, .006))
        for i in range(3): sc.rod((-3.55 - i * .06, 1.42, .02), (-3.55 - i * .06, 2.62, .02), .010, "steel", 8, tess=.5); sc.rod((-3.55 - i * .06, 2.60 - i * .05, .02), (-8.9, 2.60 - i * .05, .02), .010, "steel", 8, tess=.5)
        sc.boxa((-3.76, 1.12, 0), (-3.46, 1.42, .12), "plastic_grey", .006, tess=0); p3("volt", .12, T(-3.61, 1.28, .121))
        # tool trolley
        with sc.at(T(-4.18, 0, .30)):
            sc.boxa((-.36, .13, -.23), (.36, .90, .21), "red", .010, tess=.3); sc.boxa((-.37, .90, -.24), (.37, .925, .24), "rubber", .005, tess=.3); [(sc.boxa((-.34, .15 + a, .21), (.34, .15 + a + h - .012, .228), "red", .004, tess=0), sc.boxa((-.32, .15 + a + h - .035, .228), (.32, .15 + a + h - .022, .240), "alu", .002, tess=0)) for a, h in ((0, .24), (.24, .16), (.40, .11), (.51, .11), (.62, .11))]
            for x in (-.30, .30):
                for z in (-.17, .15): sc.cyl(.050, .030, "rubber", T(x, .050, z) @ RZ(90), 22, .006, tess=0); sc.boxa((x - .024, .085, z - .03), (x + .024, .13, z + .03), "steel", .003, tess=0)
            sc.tube(smooth([(.36, .84, -.17), (.43, .86, -.17), (.44, .86, 0), (.43, .86, .15), (.36, .84, .15)], 4), .011, "chrome", seg=10, tess=0)
            for i in range(5): sc.rod((-.26 + i * .035, .930, -.12), (-.24 + i * .037, .930, .02 + i * .022), .006, "chrome", 8, tess=0); sc.cyl(.012, .006, "chrome", T(-.24 + i * .037, .930, .03 + i * .022), 14, .001, tess=0)
            sc.boxa((.08, .925, -.14), (.28, .985, .02), "marker_blue", .006, tess=0); sc.rod((.06, .935, .13), (.24, .935, .10), .011, "strip_amber", 10, tess=0); sc.rod((.24, .935, .10), (.31, .935, .088), .004, "steel", 8, tess=0); collide((-.38, 0, -.24), (.45, .98, .25))
        # empty pallets, and two drums of glycol on a tray
        for i in range(6): pallet(T(-6.72 + .018 * math.sin(i * 2.3), i * .146, .46 + .012 * math.cos(i * 3.1)) @ RY(1.6 * math.sin(i * 1.9)))
        collide((-7.36, 0, .02), (-6.08, .88, .90))
        with sc.at(T(-8.15, 0, .46)):
            sc.boxa((-.66, 0, -.36), (.66, .10, .36), "strip_amber", .010, tess=.3); sc.boxa((-.63, .101, -.33), (.63, .104, .33), "vent", 0, tess=.3); collide((-.66, 0, -.38), (.66, 1.0, .38))
            for x in (-.32, .32): sc.lathe([(0, 0), (.285, 0), (.292, .012), (.286, .03), (.286, .29), (.294, .30), (.286, .31), (.286, .58), (.294, .59), (.286, .60), (.286, .86), (.292, .878), (.280, .885), (.274, .872), (0, .872)], "marker_blue", T(x, .104, 0), 44, tess=0); sc.cyl(.034, .016, "steel", T(x + .17, .984, .06), 20, .003, tess=0); sc.cyl(.018, .014, "steel", T(x - .19, .983, -.05), 16, .003, tess=0); p3("s_water", .30, T(x, .60, .288))
    # ---- west face of the workshop: a delivery that waits
    with sc.at(T(2.94, 0, 5.72) @ RY(-90)):            # x runs south, z towards the hall
        pallet(T(0, 0, .48)); k = 0
        for y in range(3):
            for x in (-.39, 0, .39):
                for z in (.29, .67):
                    k += 1
                    if y == 2 and k % 3 != 1: continue
                    sc.box((.375, .30, .365), "cork", T(x + .006 * math.sin(k * 3), .144 + .151 + y * .302, z + .005 * math.cos(k * 5)) @ RY(1.5 * math.sin(k * 2)), .005, tess=.3); sc.box((.05, .3015, .3665), "soffit", T(x + .006 * math.sin(k * 3), .144 + .151 + y * .302, z + .005 * math.cos(k * 5)) @ RY(1.5 * math.sin(k * 2)), 0, tess=0)
        collide((-.62, 0, .06), (.62, 1.06, .90))
    # ---- outside the lobby: lengths of pipe on a rack
    with sc.at(T(-2.3 + W, 0, 4.45) @ RY(90)):         # x runs north, z towards the hall
        for x in (-1.2, 0, 1.2):
            sc.boxa((x - .03, 0, .0), (x + .03, 1.86, .06), "metal_dark", .004, tess=.4); sc.boxa((x - .03, 0, .06), (x + .03, .06, .46), "metal_dark", .004, tess=0); [(sc.boxa((x - .02, y, .06), (x + .02, y + .045, .42), "strip_amber", .004, tess=0), sc.boxa((x - .02, y + .045, .40), (x + .02, y + .10, .42), "strip_amber", .003, tess=0)) for y in (.42, .86, 1.30, 1.72)]
        k = 0
        for y, r, n, mats_ in ((.465, .042, 4, ("steel", "steel", "steel", "steel")), (.905, .030, 5, ("marker_blue", "marker_blue", "red", "red", "steel")), (1.345, .022, 7, ("plastic_white", "plastic_white", "plastic_grey", "plastic_grey", "plastic_white", "brass", "brass")), (1.765, .013, 9, ("steel", "brass", "steel"))):
            for i in range(n): k += 1; L = 1.42 + .10 * math.sin(k * 2.7); o = .08 * math.sin(k * 1.7); sc.cyl(r, 2 * L, mats_[i % len(mats_)], T(o, y + r, .09 + r + i * (2 * r + .004)) @ RZ(90), 16, .0015, tess=.5)
        collide((-1.62, 0, 0), (1.62, 1.86, .47))
    # ---- middle of the hall: a marked bay with a spare motor, the pallet truck under it
    def mark(x0, z0, x1, z1, w=.07): [hflat([(a, c), (b, c), (b, d), (a, d)], .0015, "strip_amber", tess=.5) for a, c, b, d in ((x0, z0, x1, z0 + w), (x0, z1 - w, x1, z1), (x0, z0 + w, x0 + w, z1 - w), (x1 - w, z0 + w, x1, z1 - w))]
    mark(-1.35, -1.15, 1.25, 1.75); [sc.decal(1.10, 1.10 * h3("s_keep", 1.0), *[((lambda q: ((q[0] + 1) / SIZE3[0], (q[1] + 1) / SIZE3[1], (q[0] + q[2] - 1) / SIZE3[0], (q[1] + q[3] - 1) / SIZE3[1]))(RECT3["s_keep"]))], "print3", T(-.05, .003, 2.05) @ RX(-90), 0.0)]
    with sc.at(T(-.05, .03, -.30) @ RY(90)):           # pallet lifted by the truck; its long side runs north to south
        pallet(T(0, .06, 0)); y = .204
        with sc.at(T(0, y, 0)):
            for x in (-.20, .20): sc.boxa((x - .05, 0, -.24), (x + .05, .035, .24), "metal_dark", .004, tess=0); [sc.boxa((x - .035, .035, z - .04), (x + .035, .13, z + .04), "marker_blue", .006, tess=0) for z in (-.17, .17)]
            sc.cyl(.235, .56, "marker_blue", T(0, .33, 0) @ RZ(90), 48, .008, tess=.3)
            for i in range(36):
                a = i / 36 * math.tau
                if not (60 < i * 10 < 120): sc.box((.52, .030, .007), "marker_blue", T(0, .33, 0) @ RX(-i * 10) @ T(0, .248, 0) @ RX(90) @ RX(90), .001, tess=0)
            for q in (-1, 1): sc.cyl(.262, .055, "marker_blue", T(q * .30, .33, 0) @ RZ(90), 48, .012, tess=.3)
            sc.cyl(.225, .15, "metal_dark", T(-.40, .33, 0) @ RZ(90), 40, .02, tess=.3); [sc.cyl(.05 + k * .045, .003, "vent", T(-.4765 - k * .0002, .33, 0) @ RZ(90), 32, 0, tess=0) for k in range(3, -1, -1)]
            sc.cyl(.10, .06, "metal_dark", T(.355, .33, 0) @ RZ(90), 30, .008, tess=0); sc.cyl(.030, .17, "steel", T(.46, .33, 0) @ RZ(90), 24, .004, tess=0); sc.boxa((-.12, .56, -.10), (.10, .68, .10), "marker_blue", .008, tess=0); sc.boxa((-.125, .68, -.105), (.105, .692, .105), "metal_dark", .003, tess=0)
            for x in (-.14, .16): sc.tube([(x, .33 + .272 * math.sin(math.radians(a)), .272 * math.cos(math.radians(a))) for a in range(-14, 196, 10)], .007, "strip_amber", seg=6, tess=0); [sc.rod((x, .27, q * .268), (x, -.05, q * .36), .006, "strip_amber", 6, tess=0) for q in (-1, 1)]
        p3("s_spare", .24, T(0, y + .33, .2665)); sc.boxa((-.125, y + .272, .240), (.125, y + .388, .2655), "metal_light", .002, tess=0)
        collide((-.60, 0, -.40), (.62, .95, .40))
    with sc.at(T(-.05, 0, .52)):                       # pallet truck, handle towards the south
        for x in (-.18, .18): sc.boxa((x - .08, .055, -1.15), (x + .08, .085, .10), "strip_amber", .006, tess=.3); sc.cyl(.040, .070, "rubber", T(x, .040, -1.0) @ RZ(90), 20, .004, tess=0)
        sc.boxa((-.26, .055, .10), (.26, .46, .17), "strip_amber", .010, tess=.3); sc.cyl(.045, .30, "metal_dark", T(0, .40, .26), 24, .008, tess=0); sc.boxa((-.09, .20, .17), (.09, .27, .32), "strip_amber", .008, tess=0); [sc.cyl(.085, .045, "rubber", T(q * .055, .085, .27) @ RZ(90), 30, .006, tess=0) for q in (-1, 1)]
        sc.rod((0, .30, .29), (0, 1.12, .50), .017, "strip_amber", 14, tess=0); sc.tube(smooth([(0, 1.10, .495), (-.10, 1.16, .51), (-.11, 1.27, .54), (0, 1.29, .545), (.11, 1.27, .54), (.10, 1.16, .51), (0, 1.10, .495)], 4), .012, "metal_dark", seg=10, tess=0); collide((-.27, 0, .06), (.27, 1.28, .56))
    # ---- water finds its way: channels and gullies
    floor_drain(-3.2, -2.42, 4.7, -2.20); floor_drain(3.6, -.55, 8.3, -.36); [floor_drain(x - .13, z - .13, x + .13, z + .13) for x, z in ((1.4, 4.3), (-.9, 3.2), (-6.6, 1.2))]
    # ---- cable ducts on the north side of the lobby
    with sc.at(T(0, 0, 2.2 - W) @ RY(180)):
        for i in range(4): sc.rod((2.32, 3.06 + i * .055, .022), (7.18, 3.06 + i * .055, .022), .011, "steel", 8, tess=.5)
        for x in (2.8, 4.6, 6.4): sc.boxa((x - .02, 3.03, 0), (x + .02, 3.25, .04), "metal_dark", .003, tess=0)
        for i in range(2): sc.rod((6.72 + i * .06, 1.62, .022), (6.72 + i * .06, 3.06 + i * .055, .022), .011, "steel", 8, tess=.5)
        sc.boxa((6.60, 1.30, 0), (6.90, 1.62, .13), "plastic_grey", .006, tess=0); p3("volt", .12, T(6.75, 1.46, .131))


# ================================================================== the lift
def leaf(w, H, mat="steel", line=True):
    sc.boxa((0, .004, -.012), (w, H, .012), mat, .002, tess=.2)
    if line:
        for i in range(1, 5): sc.boxa((w * i / 5 - .0015, .05, .0121), (w * i / 5 + .0015, H - .05, .0124), "metal_dark", 0, tess=0)

def lift():
    x0, x1, z0, z1, H = CAR; TESS[0] = .11; sc.group = "car"; cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    hflat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], .002, "carpet"); hflat([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], H, "metal_dark", False); collide((x0 - .1, -.2, LZ - .02), (x1 + .1, .002, z1 + .1), None, "car"); collide((x0 - .1, H, LZ), (x1 + .1, H + .1, z1 + .1), None, "car")
    a, b = LIFT_X - LW / 2, LIFT_X + LW / 2
    for p, q, tag in (((x0, z1), (x0, z0), "W"), ((x1, z0), (x1, z1), "E"), ((x1, z1), (x0, z1), "S")):
        m = wall(p, q, 0, H, "metal_light"); L = (Vector(p) - Vector(q)).length; collide((0, -.2, -.08), (L, H, 0), m, "car"); n = 3
        for i in range(n): I.slat(sc, (H - 1.32, L / n - .012, .016), "oak_mid", m @ T((i + .5) * L / n, 1.10 + (H - 1.32) / 2, .008) @ RZ(90), .002) if tag != "S" else None; I.slat(sc, (.72, L / n - .012, .016), "oak_dark", m @ T((i + .5) * L / n, .16 + .36, .008) @ RZ(90), .002)
        if tag == "S": sc.box((L - .06, 1.08, .008), "chrome", m @ T(L / 2, 1.62, .006), .002)
        sc.rod(m @ Vector((.08 if tag != "E" else .55, .96, .055)), m @ Vector((L - .08, .96, .055)), .017, "brass", 20, .004); [sc.rod(m @ Vector((x, .96, 0)), m @ Vector((x, .96, .055)), .010, "brass", 12, tess=0) for x in ((.16, L - .16) if tag != "E" else (.60, L - .16))]; sc.box((L, .10, .012), "steel", m @ T(L / 2, .05, .006), .002)
    for p, q in (((x0, z0), (a, z0)), ((b, z0), (x1, z0))): m = wall(q, p, 0, H, "metal_light"); wall(p, q, 0, H, "metal_light"); L = (Vector(p) - Vector(q)).length; collide((0, -.2, -.02), (L, H, .06), m, "car")
    m = wall((b, z0), (a, z0), LH, H, "metal_light"); wall((a, z0), (b, z0), LH, H, "metal_light"); collide((0, LH, -.02), (LW, H, .06), m, "car")
    sc.boxa((a, -.012, LZ + .10), (b, .002, z0 + .01), "alu", .001); [sc.boxa((a, .002, z), (b, .003, z + .006), "rubber", 0, tess=0) for z in (LZ + .125, LZ + .140)]
    # ceiling: an oak tray with light round its edge
    sc.box((x1 - x0 - .24, .03, z1 - z0 - .24), "oak_mid", T(cx, H - .10, cz), .006); sc.box((x1 - x0 - .30, .012, z1 - z0 - .30), "downlight", T(cx, H - .076, cz), 0, tess=0)
    for s in (-1, 1): I.strip(sc, (x0 + .2, H - .075, cz + s * .42), (x1 - .2, H - .075, cz + s * .42), .02, power=4.0, mat="downlight", chan="g"); OUT["STRIPS"][-1][3] = (0, 1, 0)
    for x in (-.30, .30): P.downlight(sc, cx + x, H - .1155, cz); q = sc.M() @ Vector((cx + x, H - .13, cz)); OUT["DOWNLIGHTS"].append([q.x, q.y, q.z, 16])
    # button plate on the right-hand side as you walk in, floor list, display over the doors
    with sc.at(T(x1, 1.22, z0 + .32) @ RY(-90)):
        sc.rbox((.20, .72, .014), .012, "steel", T(0, 0, .022), .003); sc.rbox((.15, .075, .006), .006, "plastic_black", T(0, .29, .030), .001, tess=0); spot("car_display", T(0, .29, .0335))
        for i, k in enumerate(("11", "10", "9", "8", "B")): spot("btn_" + k, T(0, .19 - i * .078, .029))
        for k, x in (("open", -.045), ("bell", .045)): spot("btn_" + k, T(x, -.25, .029))
        p3("carplate", .15, T(0, -.325, .0295))
    with sc.at(T(x1, 1.22, z0 + .62) @ RY(-90)): p3("lift_dir", .20, T(0, .16, .0185)); sc.box((.212, h3("lift_dir", .20) + .012, .004), "steel", T(0, .16, .0165), .001, tess=0)
    with sc.at(T(LIFT_X, 2.20, z0) @ RY(0)): sc.rbox((.24, .085, .012), .008, "plastic_black", T(0, 0, .006), .003, tess=0); spot("car_over", T(0, 0, .0125))
    P.speaker(sc, cx, H - .1155, cz + .40)
    for g, z, face_ in (("dyn_land", 0, 1), ("dyn_door", 0, -1)):     # one leaf each, origin at the lower outer corner; the game mirrors it
        sc.group = g; sc.push(Matrix.Identity(4)); leaf(LW / 2 + .001, LH, "steel" if g == "dyn_land" else "metal_light", True); sc.pop()
    sc.group = "car"; spot("land_l", T(LIFT_X + LW / 2, 0, LZ + .045) @ RY(180)); spot("land_r", T(LIFT_X, 0, LZ + .045) @ RY(180)); spot("door_l", T(LIFT_X - LW / 2, 0, LZ + .100)); spot("door_r", T(LIFT_X, 0, LZ + .100))

def land11():
    """What the radar room needs: frame of the lift and the stairs door on the slanting wall in the south-west."""
    sc.group = "land11"; TESS[0] = .12; lift_front(); room_shelf(T(1.80, 0, -1.50) @ RY(-14), 2.0, 6)      # behind the planning table, clear of the way from the lift to the Approach desk
    with sc.at(face(225)): stairs_door(T(2.227, 0, -6.985), None, "10")


# ================================================================== doors, toys, reels
def movables():
    TESS[0] = 0
    for g, w in (("dyn_leaf", 1.0), ("dyn_leafw", 1.3)): sc.group = g; door_leaf(w)
    sc.group = "dyn_toy"; sc.lathe([(0, -.026), (.0022, -.024), (.0034, -.016), (.0034, .012), (.0018, .024), (0, .026)], "plastic_white", RX(90) @ T(0, 0, 0), 14, tess=0); [sc.prism([(-.004, 0), (.006, 0), (-.012, .028), (-.016, .028)], .0012, "alu", RY(90) @ RX(90 * s), .0002, tess=0) for s in (-1, 1)]; sc.prism([(-.016, 0), (-.024, 0), (-.028, .012), (-.023, .012)], .001, "marker_blue", RY(90) @ T(0, .002, 0), 0, tess=0)
    sc.group = "dyn_reel"; sc.cyl(.118, .004, "alu", T(0, .002, 0), 48, .001, tess=0); sc.lathe([(0, .004), (.10, .004), (.10, .014), (.04, .014), (.04, .018), (0, .018)], "coffee", None, 48, tess=0); [sc.cyl(.022, .002, "plastic_black", RY(i * 120) @ T(.070, .0155, 0), 20, tess=0) for i in range(3)]; sc.cyl(.018, .012, "chrome", T(0, .022, 0), 20, .002, tess=0)
    sc.group = "dyn_locker"; sc.boxa((0, 0, -.014), (.37, 1.73, 0), "wall_blue", .004, tess=0); p3("name4", .13, T(.185, 1.535, .003)); [sc.boxa((.10, 1.62 + i * .022, .0), (.27, 1.63 + i * .022, .0008), "rubber", 0, tess=0) for i in range(4)]; sc.rbox((.018, .09, .014), .006, "steel", T(.335, .92, .008), .003, tess=0)


# ================================================================== the roof
def roof():
    """Walking deck, railing and the ladder from the catwalk. Everything else up there belongs to the tower model."""
    sc.group = "ext"; TESS[0] = 1.2; Y0 = 54.66; D = 8.86; ALL = mt.ALL
    sc.ring([(2.35, Y0), (D, Y0)], ALL, "plate"); sc.ring([(D, Y0), (D + .02, Y0 - .02), (D + .02, Y0 - .24)], ALL, "steel_ext"); sc.ring([(2.35, Y0 - .06), (2.35, Y0)], ALL, "steel_ext")
    for h in ALL:
        with sc.at(face(h)):
            hl = (D - .06) * T225; xs = [-hl + 2 * hl * i / 4 for i in range(5)]
            for x in xs[:-1]: sc.rod((x, Y0, -(D - .06)), (x, Y0 + 1.10, -(D - .06)), .021, "steel_ext", 10, tess=0)
            for o, r_ in ((1.10, .024), (.74, .013), (.38, .013)): sc.rod((-hl, Y0 + o, -(D - .06)), (hl, Y0 + o, -(D - .06)), r_, "steel_ext", 10, tess=0)
            sc.boxa((-hl, Y0, -(D - .045)), (hl, Y0 + .12, -(D - .055)), "steel_ext", 0, tess=0); collide((-3.8, Y0 - .3, -(D + .3)), (3.8, Y0 + 2.6, -(D - .06)), tag="glass")
    collide((-9.2, Y0 - .3, -9.2), (9.2, Y0, 9.2))
    for a, b in (((-2.12, Y0, -.88), (2.12, Y0 + 1.1, .88)), ((-.88, Y0, -2.12), (.88, Y0 + 1.1, 2.12)), ((-1.55, Y0, -1.55), (1.55, Y0 + 1.1, 1.55)), ((-3.75, Y0, 1.25), (-3.05, Y0 + 3, 1.95)), ((2.5, Y0, 2.0), (4.3, Y0 + .9, 3.2)), ((2.5, Y0, 3.6), (4.3, Y0 + .9, 4.8)), ((-2.9, Y0, -5.3), (-1.5, Y0 + 1.1, -3.9)), ((-.7, Y0, 5.4), (.5, Y0 + .4, 6.4))): collide(a, b)
    for x, z in ((-6.2, -3.6), (-4.6, -5.4), (5.2, -5.0), (6.8, -1.8), (6.4, 3.8), (-6.9, .4), (3.2, 6.6), (4.0, -3.0), (4.0, -2.0), (1.6, -4.2)): collide((x - .1, Y0, z - .1), (x + .1, Y0 + 2.2, z + .1))
    for x, z, h_ in ((-7.7, -2.2, 3.4), (7.7, 2.2, 3.4), (2.2, 7.7, 3.4), (-2.2, -7.7, 3.4)): sc.rod((x, Y0, z), (x, Y0 + h_, z), .022, "steel_ext", 10, r2=.006, tess=0); sc.cyl(.09, .03, "steel_ext", T(x, Y0 + .015, z), 16, .005, tess=0); collide((x - .06, Y0, z - .06), (x + .06, Y0 + 2.2, z + .06))      # lightning rods
    # the windows of floors 9 and 8 while nobody is there (floors/window.gdshader)
    for lv in WIN:
        sc.group = "veil"
        for h, l in PANES[lv].items():
            for t0, t1 in l:
                with sc.at(face(h)): q = [(t0 - .01, Y[lv] + WIN[lv][0], -7.43), (t1 + .01, Y[lv] + WIN[lv][0], -7.43), (t1 + .01, Y[lv] + WIN[lv][1], -7.43), (t0 - .01, Y[lv] + WIN[lv][1], -7.43)]; sc.quads([q[::-1]], "veil_" + lv, smooth=1, tess=0)
    sc.group = "ext"
    # a bench that looks at the runways, for the sunset
    with sc.at(T(0, Y0, -6.9)):
        [sc.boxa((-.95, .42, -.22 + i * .115), (.95, .455, -.12 + i * .115), "bark", .006, tess=0) for i in range(4)]; [sc.boxa((s * .72 - .03, 0, -.20), (s * .72 + .03, .42, .20), "steel_ext", .006, tess=0) for s in (-1, 1)]; collide((-.95, 0, -.24), (.95, .46, .24)); fixed_seat("ROOF", T(0, 0, 0), "Sit and watch", 1.16, (0, 0, -.8))
    # ladder at the south-south-west corner: from the catwalk through a hatch in the overhang
    yd = mt.CAB + mt.DECK
    with sc.at(RY(-202.5)):
        d = 9.16
        for s in (-1, 1): sc.rod((s * .21, yd, -d), (s * .21, Y0 + 1.15, -d), .020, "steel_ext", 12, tess=0)
        for i in range(int((Y0 + .9 - yd) / .28)): sc.rod((-.21, yd + .28 * (i + 1), -d), (.21, yd + .28 * (i + 1), -d), .013, "steel_ext", 10, tess=0)
        for i in range(4):                            # hoops of the cage
            y = yd + 2.3 + i * .78; sc.tube([(math.cos(a) * .36, y, -d + .02 + math.sin(a) * .62) for a in [math.pi * k / 14 for k in range(15)]], .010, "steel_ext", seg=6, tess=0)
        for a in (.25, .5, .75): q = (math.cos(math.pi * a) * .36, -d + .02 + math.sin(math.pi * a) * .62); sc.rod((q[0], yd + 2.3, q[1]), (q[0], yd + 4.64, q[1]), .008, "steel_ext", 6, tess=0)
        sc.boxa((-.46, 53.80, -d - .30), (.46, 54.02, -d + .80), "clad_dark", .01, tess=0); sc.boxa((-.36, 53.79, -d - .10), (.36, 53.80, -d + .68), "slit", 0, tess=0)
        sc.boxa((-.46, Y0 - .02, -d - .24), (.46, Y0 + .16, -d + .80), "steel_ext", .01, tess=0); sc.boxa((-.40, Y0 + .16, -d - .04), (.40, Y0 + .20, -d + .74), "clad_dark", .01, tess=0); collide((-.46, Y0, -d - .24), (.46, Y0 + .20, -d + .80))
        spot("ladder_up", T(0, yd + 1.2, -d)); spot("ladder_down", T(0, Y0 + .7, -d + .1)); spot("roof_stand", T(0, Y0, -d + 1.45)); spot("walk_stand", T(.95, yd, -8.55))


# ================================================================== put it all together
FILES = {"l9": ("9", level9), "l8": ("8", level8), "l10": ("10", level10), "lb": ("B", levelB), "lift": (None, lift), "land11": ("11", land11), "roof": (None, roof), "move": (None, movables)}
LISTS = ("PANELS", "SEATS", "SPOTS", "BOXES", "CHAIRS", "LAMPS", "DOWNLIGHTS", "SHADES", "STRIPS", "COVES", "SCENES", "SHELF")

SMOOTH = {"lino": .20, "ceil_night": .30, "soffit": .34, "felt_night": .26, "plaster": .20, "plaster_dark": .24, "laminate": .20, "epoxy": .24, "tile": .20, "wall_blue": .20, "concrete": .24, "fabric_warm": .08, "leather_tan": .08, "velvet": .08}
def calm(obs):
    """Takes the last blotches of the light bake out of the large plain surfaces (mt.denoise knows only those of the cab)."""
    import numpy as np
    from scipy.spatial import cKDTree
    for name, o in obs.items():
        sig = SMOOTH.get(name.split("__")[1] if "__" in name else "")
        if not sig or name.startswith(("glass", "ext", "dyn", "veil")): continue
        me = o.data; nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]
        nn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3); a = np.empty(nl * 4, np.float32); me.color_attributes[0].data.foreach_get("color", a); a = a.reshape(-1, 4)
        key = np.round(np.hstack([co * 500, nn * 4])).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); p = np.hstack([co[first], nn[first] * sig * 6]); k = min(40, len(p))
        if k < 4: continue
        v = a[first, :3] ** 2; d, j = cKDTree(p).query(p, k=k, workers=2); w = np.exp(-(d / sig) ** 2)
        mid = np.median(v[j[:, :9]], 1); v = np.minimum(v, mid * 1.6 + .004)            # single bright points first
        a[:, :3] = np.sqrt((v[j] * w[..., None]).sum(1) / w.sum(1)[:, None])[inv]; me.color_attributes[0].data.foreach_set("color", a.ravel())

def export(path):
    import bpy
    for o in list(bpy.data.objects):
        if o.type != "MESH": bpy.data.objects.remove(o)
    for m in bpy.data.materials: m.use_nodes = True
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_lights=False, export_cameras=False, export_image_format="NONE")

def flatcol(obs, c=(.6, .5, .3, 1)):
    for o in obs.values():
        if len(o.data.color_attributes): continue
        o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); o.data.color_attributes[0].data.foreach_set("color", np.tile(np.array(c, np.float32), len(o.data.loops))); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0

def sounds(dst):
    """Lift, doors and games, made from noise and sines."""
    import wave
    rate = 44100; g = np.random.default_rng(5); t = lambda s: np.arange(int(s * rate)) / rate
    def low(x, hz): k = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / rate); return np.fft.irfft(k / (1 + (q / hz) ** 4), len(x))
    def band(x, a, b): return low(x, b) - low(x, a)
    def save(n, x, peak=.8):
        x = x / max(1e-9, np.abs(x).max()) * peak; w = wave.open(f"{dst}/{n}.wav", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate); w.writeframes((x * 32767).astype("<i2").tobytes()); w.close()
    a = t(4.0); hum = sum(k * np.sin(2 * np.pi * h * a + i) for i, (h, k) in enumerate(((49, .5), (98, .9), (147, .45), (196, .30), (294, .14), (588, .05)))); wind = band(g.normal(size=len(a)), 120, 700); wind /= np.abs(wind).max(); save("lift_hum", hum * (1 + .06 * np.sin(2 * np.pi * .5 * a)) + .55 * wind, .6)
    a = t(1.5); env = np.minimum(1, a / .12) * np.minimum(1, (1.5 - a) / .25); roll = band(g.normal(size=len(a)), 90, 900); roll /= np.abs(roll).max(); x = roll * env * .6 + .25 * np.sin(2 * np.pi * (70 + 40 * a) * a) * env
    for at, k in ((.02, .5), (1.36, .9)): i = int(at * rate); n = int(.09 * rate); x[i:i + n] += k * band(g.normal(size=n + 400), 60, 1200)[:n] * np.exp(-np.arange(n) / (.018 * rate)) * 6
    save("lift_door", x, .7)
    a = t(.7); save("lift_stop", (np.sin(2 * np.pi * 62 * a) + .6 * low(g.normal(size=len(a)), 260) * 4) * np.exp(-a / .10), .8)
    a = t(1.9); save("ding", sum(k * np.sin(2 * np.pi * h * a) * np.exp(-a / d) for h, k, d in ((1318.5, 1, .55), (2637, .35, .30), (3955, .16, .16), (1322, .4, .6))) * np.minimum(1, a / .002), .5)
    a = t(.85); env = np.minimum(1, a / .08) * np.minimum(1, (.85 - a) / .12); x = band(g.normal(size=len(a)), 200, 1600); x = x / np.abs(x).max() * env * (.7 + .3 * np.sin(2 * np.pi * 23 * a)); i = int(.74 * rate); n = int(.08 * rate); x[i:i + n] += np.exp(-np.arange(n) / (.012 * rate)) * np.sin(2 * np.pi * 150 * a[:n]) * 1.2; save("slide", x, .55)
    a = t(.16); save("dart", (np.sin(2 * np.pi * 180 * a) + low(g.normal(size=len(a)), 1500) * 2) * np.exp(-a / .018), .7)
    a = t(.10); save("kick", (np.sin(2 * np.pi * 900 * a) * .6 + band(g.normal(size=len(a)), 500, 4000) * 2) * np.exp(-a / .009), .55)
    a = t(.5); save("goal", (np.sin(2 * np.pi * 210 * a) + .5 * band(g.normal(size=len(a)), 100, 900) * 3) * (np.exp(-a / .05) + .6 * np.exp(-np.abs(a - .16) / .03) * (a > .16)), .7)
    a = t(.05); save("click", band(g.normal(size=len(a)), 900, 6000) * np.exp(-a / .004), .45)

def main():
    import bpy
    arg = lambda k, d=None: next((a.split("=")[1] for a in sys.argv if a.startswith("--" + k + "=")), d)
    only = arg("only"); names = [k for k in FILES if only is None or k in only.split(",")]; dst = ROOT + "/assets/floors"; os.makedirs(dst, exist_ok=True); os.makedirs(ROOT + "/floors", exist_ok=True)
    if "--tex" in sys.argv or not os.path.exists(dst + "/print.png"): draw_atlas(ROOT, dst + "/print.png")
    if "--sound" in sys.argv or not os.path.exists(dst + "/ding.wav"): sounds(dst)
    mt.guests = lambda: []                 # the curved desks stand in the top room only
    side = ROOT + "/tools/floors_layout.json"; keep = json.load(open(side)) if os.path.exists(side) else {}
    for f in names:
        lv, fn = FILES[f]; t = time.time(); R.seed(9); P.R.seed(4) if hasattr(P, "R") else None; I.R.seed(4) if hasattr(I, "R") else None
        bpy.ops.wm.read_factory_settings(use_empty=True); sc.groups.clear(); DOORS.clear(); SITS.clear(); sc.stack[:] = [T(0, Y[lv], 0) if lv else Matrix.Identity(4)]; sc.group = f
        for k in LISTS:
            if k in OUT: OUT[k].clear()
        fn(); obs = build_objects(sc); tris = tri_count(obs); print("==", f, "modelled in", round(time.time() - t), "s,", tris, "triangles", flush=True)
        if "--nobake" not in sys.argv and f not in ("roof", "move", "land11"):
            pane = [n for n in obs if n.endswith("clear_glass")]
            for n in pane: obs[n].hide_render = True
            part = {n: o for n, o in obs.items() if n not in pane}; bpy.context.scene.cycles.sample_clamp_indirect = 1.5; again = "--reuse" in sys.argv; (mt.reuse(part, f"{dst}/{f}.glb") if again else (mt.bake(part, int(arg("samples", 128))), mt.denoise(part), calm(part)))          # --reuse: the light of the last bake, for small changes
        flatcol(obs, {"move": (.8, .8, .8, 1), "land11": (.28, .52, .12, 1), "roof": (.9, .9, .9, 1)}.get(f, (.6, .5, .3, 1)))
        for o in obs.values(): o.hide_render = False
        export(f"{dst}/{f}.glb"); mg.fix(f"{dst}/{f}.glb") if f != "roof" else None; make_merge.merge(f"{dst}/{f}.glb") if f in ("l10", "l9", "l8", "lb", "land11") else None; print("  ", f, "done in", round(time.time() - t), "s", os.path.getsize(f"{dst}/{f}.glb") // 1024, "KB", flush=True)
        keep[f] = {k: json.loads(json.dumps(v)) for k, v in {**{k: OUT[k] for k in ("PANELS", "SEATS", "SPOTS", "BOXES", "CHAIRS", "LAMPS", "SHADES")}, "DOORS": DOORS, "SITS": SITS}.items()}
        for i, (tag, size, at) in enumerate(keep[f]["BOXES"]): assert min(size) > 0, (f, tag, size)
    json.dump(keep, open(side, "w"))
    with open(ROOT + "/floors/layout.gd", "w") as g:
        g.write("class_name FloorLayout\nextends RefCounted\n## GENERATED by tools/make_floors.py, do not edit. Per model file: panels, seats, chairs, colliders, things. Positions as in TowerLayout.\n\nconst F := {\n")
        for f in FILES:
            if f not in keep: continue
            g.write(f'\t"{f}": {{\n')
            for k, v in keep[f].items():
                if isinstance(v, dict): g.write(f'\t\t"{k}": {{\n' + "".join(f'\t\t\t"{a}": {mt.fmt(b)},\n' for a, b in v.items()) + "\t\t},\n")
                else: g.write(f'\t\t"{k}": [\n' + "".join(f"\t\t\t{mt.fmt(b)},\n" for b in v) + "\t\t],\n")
            g.write("\t},\n")
        g.write("}\n")


if __name__ == "__main__": main()
