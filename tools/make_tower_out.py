"""Builds what stands round and hangs on the control tower: the operations building at its foot with the entrance, the plant on its roof, the parts on the
shaft and the drum (fins, letters, aerials, cable tray, lights).
   python3 tools/make_tower_out.py      -> assets/tower_out/base.glb, assets/tower_out/skin.glb
Origin = the foot of the tower on the ground, y up, -z north (the apron). Materials are only names: airfield/af_tower_out.gd dresses them.
tools/make_lean.py adds one light mesh to each file that throws the shadow of all of it."""
import math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_tower_lib import *
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FONT = os.path.join(ROOT, "assets/fonts/B612-Bold.ttf")
sc = Scene(); sc.group = "x"; TESS[0] = 0
ALL = [0, 45, 90, 135, 180, 225, 270, 315]
rnd = random.Random(5)
G, FL, N = 5.2, 4.2, 4                      # height of the ground floor, of the others, how many others
TOP = G + FL * N                            # 22.0, the roof
XW, ZN, ZS = 18.0, -37.4, 13.0              # half width, north and south wall
ZG = -34.2                                  # the ground floor stands back under the upper ones


def q(a, b, c, d, mat): sc.quads([[a, b, c, d]], mat)
def pane(x0, x1, y0, y1, z, mat): q((x0, y0, z), (x0, y1, z), (x1, y1, z), (x1, y0, z), mat)      # looks towards -z

def wall(x0, x1, y0, y1, d, holes, mat, deep=.20, glass="glass", frame_=True, sill=True):
    """A wall in the current face frame at distance d with openings (xa, xb, ya, yb), each with a reveal, a frame, a sill and glass at the back."""
    xs = sorted({x0, x1, *[h[0] for h in holes], *[h[1] for h in holes]}); ys = sorted({y0, y1, *[h[2] for h in holes], *[h[3] for h in holes]})
    for ya, yb in zip(ys, ys[1:]):
        run = None
        for xa, xb in zip(xs, xs[1:]):
            hole = any(h[0] <= xa + 1e-6 and h[1] >= xb - 1e-6 and h[2] <= ya + 1e-6 and h[3] >= yb - 1e-6 for h in holes)
            if hole:
                if run is not None: pane(run, xa, ya, yb, -d, mat); run = None
            elif run is None: run = xa
        if run is not None: pane(run, xs[-1], ya, yb, -d, mat)
    for xa, xb, ya, yb in holes:
        i = -d + deep
        q((xa, ya, -d), (xa, yb, -d), (xa, yb, i), (xa, ya, i), mat); q((xb, ya, i), (xb, yb, i), (xb, yb, -d), (xb, ya, -d), mat); q((xa, yb, -d), (xb, yb, -d), (xb, yb, i), (xa, yb, i), mat); q((xa, ya, i), (xb, ya, i), (xb, ya, -d), (xa, ya, -d), mat)
        pane(xa, xb, ya, yb, i, glass)
        if frame_:
            t, w = .05, .07
            for a, b in (((xa, ya, i - w), (xb, ya + t, i)), ((xa, yb - t, i - w), (xb, yb, i)), ((xa, ya, i - w), (xa + t, yb, i)), ((xb - t, ya, i - w), (xb, yb, i))): sc.boxa(a, b, "frame", 0)
            n = max(1, round((xb - xa) / 1.5))
            for k in range(1, n): x = xa + (xb - xa) * k / n; sc.boxa((x - .028, ya, i - w), (x + .028, yb, i), "frame", 0)
        if sill: sc.boxa((xa - .04, ya - .035, -d - .07), (xb + .04, ya + .01, i), "alu", .004)

def text(s, h, depth, mat, m, center=True):
    cu = bpy.data.curves.new("t", "FONT"); cu.body = s; cu.font = bpy.data.fonts.load(FONT, check_existing=True); cu.size = h / .70; cu.extrude = depth / 2; cu.resolution_u = 3; cu.space_character = 1.10; cu.align_x = "CENTER" if center else "LEFT"
    ob = bpy.data.objects.new("t", cu); bpy.context.collection.objects.link(ob); dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg)); bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=bm.faces[:]); sc.emit(bm, mat, m, tess=0, smooth=20)
    bpy.data.objects.remove(ob)
# letters are drawn facing +z: turn them to look out of a face
def sign(s, h, x, y, d, mat="letters", depth=.10): text(s, h, depth, mat, T(x, y, -d - depth / 2 - .05) @ RY(180))

def rail(pts, y, h=1.1, mat="steel", closed=True):
    pts = [Vector(p) for p in pts]
    for a, b in list(zip(pts, pts[1:] + pts[:1]))[:len(pts) if closed else -1]:
        L = (b - a).length; n = max(1, round(L / 1.8))
        for k in range(n + (0 if closed else 1)): p = a.lerp(b, k / n); sc.rod((p.x, y, p.y), (p.x, y + h, p.y), .022, mat, 6)
        for r_, f in ((.024, 1.0), (.014, .66), (.014, .33)): sc.rod((a.x, y + h * f, a.y), (b.x, y + h * f, b.y), r_, mat, 6)
        sc.boxa((min(a.x, b.x) - .01, y, min(a.y, b.y) - .01), (max(a.x, b.x) + .01, y + .12, max(a.y, b.y) + .01), mat, 0)


# ================================================================== the operations building
def building():
    bays = [(-18 + 4.5 * i, -13.5 + 4.5 * i) for i in range(8)]
    hole = lambda a, b, k: (a + .55, b - .55, G + FL * k + 1.0, G + FL * k + 3.0)
    with sc.at(face(0)):      # towards the apron: six bays of offices, a glazed stair at the east end
        holes = [hole(a, b, k) for a, b in bays[:7] for k in range(N)]
        stair = (14.1, 17.4, G + .5, TOP - .7)
        wall(-XW, XW, G, TOP + 1.0, -ZN, holes + [stair], "brick")
        for k in range(1, N): sc.boxa((14.1, G + FL * k - .16, ZN + .05), (17.4, G + FL * k + .16, ZN + .3), "frame", 0)
        for k in range(N * 2): y = G + .5 + (TOP - .7 - G - .5) * (k + .5) / (N * 2); s = 1 if k % 2 else -1; beam(sc, (15.75 - 1.4 * s, y - 1.0, ZN + .75), (15.75 + 1.4 * s, y + 1.0, ZN + .75), .9, .16, "conc_in")
        for i in range(8):    # fins of bronze between the bays
            x = -18 + 4.5 * i + (.0 if i else .12)
            if i < 8: sc.boxa((x - .05, G + .15, ZN - .42), (x + .05, TOP + .6, ZN), "bronze", .008)
        sc.boxa((-XW - .06, TOP + .98, ZN - .10), (XW + .06, TOP + 1.06, ZN + .34), "alu", .01)
        for k in range(1, N): sc.boxa((-XW, G + FL * k - .10, ZN - .05), (14.05, G + FL * k + .02, ZN + .01), "band", 0)      # cast stone course at every floor
        sc.boxa((-XW - .02, G - .02, ZN - .06), (XW + .02, G + .16, ZN + .02), "band", 0)
        sign("HALDEN TOWER", .58, -2.2, G + .34, -ZN)
    for h, a, b in ((90, ZN, ZS), (270, -ZS, -ZN)):         # sides: above the roof of the terminal only the top floor has windows
        with sc.at(face(h)):
            n = 11; w = (b - a) / n; row = [(a + w * i + .5, a + w * (i + 1) - .5, TOP - 3.2, TOP - 1.2) for i in range(n)]
            wall(a, b, G, TOP + 1.0, XW, row, "brick"); sc.boxa((a - .06, TOP + .98, -XW - .06), (b + .06, TOP + 1.06, -XW + .34), "alu", .01)
    with sc.at(face(180)): wall(-XW, XW, 10.0, TOP + 1.0, ZS, [(-18 + 4.5 * i + .55, -13.5 + 4.5 * i - .55, TOP - 3.2, TOP - 1.2) for i in range(8)], "brick"); sc.boxa((-XW - .06, TOP + .98, -ZS - .06), (XW + .06, TOP + 1.06, -ZS + .34), "alu", .01)
    # inside of the parapet and the roof
    for h, d, a, b in ((0, -ZN, -XW, XW), (90, XW, ZN, ZS), (180, ZS, -XW, XW), (270, XW, -ZS, -ZN)):
        with sc.at(face(h)): q((a, TOP, -d + .30), (b, TOP, -d + .30), (b, TOP + 1.0, -d + .30), (a, TOP + 1.0, -d + .30), "membrane")
    q((-XW, TOP, ZN), (-XW, TOP, ZS), (XW, TOP, ZS), (XW, TOP, ZN), "gravel")
    # the ground floor under the overhang
    q((-XW, G, ZN), (XW, G, ZN), (XW, G, ZG + .2), (-XW, G, ZG + .2), "soffit")
    for x in [-15.75 + 4.5 * i for i in range(8)]:
        for z in (ZN + .9, ZN + 2.3): sc.cyl(.11, .03, "lamp", T(x, G - .01, z), 12)
    with sc.at(face(0)):
        wall(-XW, XW, 0, G, -ZG, [(-12, -4.5, .12, 4.5), (-4.5, 4.5, .02, 4.5), (4.5, 12, .12, 4.5)], "stone", .16, "hall", True, False)
        for x in (-4.5, 4.5): sc.boxa((x - .10, 0, ZG - .06), (x + .10, 4.62, ZG + .1), "frame", 0)
        for x0, x1 in ((-3.6, -1.2), (1.2, 3.6)):          # two sliding doors with a header, push plates and a mat
            sc.boxa((x0 - .1, 2.42, ZG - .10), (x1 + .1, 2.72, ZG + .12), "bronze", .01); xm = (x0 + x1) / 2
            for x in (x0, xm - .03, xm + .03, x1): sc.boxa((x - .03, .02, ZG + .04), (x + .03, 2.44, ZG + .11), "frame", 0)
            sc.boxa((x0, .0, ZG - 1.6), (x1, .015, ZG - .2), "rubber", 0)
        for x0, x1 in ((13.2, 17.0), (-17.0, -13.2)):      # doors for deliveries and the engine of the fire pump
            sc.boxa((x0, 0, ZG - .04), (x1, 3.3, ZG + .02), "roller", 0); sc.boxa((x0 - .14, 0, ZG - .08), (x0, 3.44, ZG + .02), "frame", 0); sc.boxa((x1, 0, ZG - .08), (x1 + .14, 3.44, ZG + .02), "frame", 0); sc.boxa((x0 - .14, 3.3, ZG - .08), (x1 + .14, 3.44, ZG + .02), "frame", 0)
        sign("1", .5, 15.1, 3.75, -ZG, "sign_white", .03); sign("2", .5, -15.1, 3.75, -ZG, "sign_white", .03)
    for s in (90, 270):
        with sc.at(face(s)):
            a, b = (ZG, -32.0) if s == 90 else (32.0, -ZG); pane(a, b, 0, G, -XW, "stone")
    for x in (-15.75, -8.6, 8.6, 15.75): sc.cyl(.30, G, "conc", T(x, G / 2, -35.35), 20, .02)
    for i in range(23):                                     # posts keep the trucks away from the glass
        x = -16.5 + 1.5 * i
        if abs(x) > 1.4: sc.cyl(.07, .95, "post", T(x, .475, -35.72 + .0), 10, .02); sc.cyl(.072, .14, "post_w", T(x, .78, -35.72), 10)
    for x in (-6.6, 6.6, -10.8, 10.8):                      # planters
        sc.boxa((x - .9, 0, -35.15), (x + .9, .55, -34.55), "conc", .03); sc.boxa((x - .82, .50, -35.07), (x + .82, .53, -34.63), "soil", 0)
        for k in range(16): sc.box((.34, .5, .34), "leaf", T(x - .72 + 1.44 * rnd.random(), .72 + .12 * rnd.random(), -34.85 + .3 * (rnd.random() - .5)) @ RY(rnd.random() * 90) @ RX(rnd.random() * 40) @ RZ(rnd.random() * 40), .05, 1)
    for x in (-13.4,):                                      # bench
        for k in range(4): sc.boxa((x - .9, .43, -35.2 + .12 * k), (x + .9, .47, -35.1 + .12 * k), "wood", .008)
        for s in (-.7, .7): sc.boxa((x + s - .04, 0, -35.2), (x + s + .04, .43, -34.76), "steel_dark", .005)

    # the plant room round the shaft
    w, zn, zs, t = 8.2, -9.6, 9.6, TOP + 4.3
    for h, d, a, b in ((0, -zn, -w, w), (90, w, zn, zs), (180, zs, -w, w), (270, w, -zs, -zn)):
        with sc.at(face(h)):
            pane(a, b, TOP, t + .5, -d, "cassette_dark"); n = 3
            for i in range(n): x = a + (b - a) * (i + .5) / n; sc.boxa((x - 1.7, TOP + 1.1, -d - .05), (x + 1.7, TOP + 3.3, -d + .02), "louvre", 0); [sc.boxa(p0, p1, "frame", 0) for p0, p1 in (((x - 1.8, TOP + 1.0, -d - .09), (x + 1.8, TOP + 1.1, -d)), ((x - 1.8, TOP + 3.3, -d - .09), (x + 1.8, TOP + 3.4, -d)), ((x - 1.8, TOP + 1.0, -d - .09), (x - 1.7, TOP + 3.4, -d)), ((x + 1.7, TOP + 1.0, -d - .09), (x + 1.8, TOP + 3.4, -d)))]
            sc.boxa((a - .05, t + .48, -d - .05), (b + .05, t + .55, -d + .25), "alu", .008); q((a, t, -d + .2), (b, t, -d + .2), (b, t + .5, -d + .2), (a, t + .5, -d + .2), "membrane")
    q((-w, t, zn), (-w, t, zs), (w, t, zs), (w, t, zn), "gravel")
    sc.ring([(3.62, t + .7), (3.62, t)], ALL, "alu"); sc.ring([(3.34, t + .78), (3.66, t + .70)][::-1], ALL, "alu")                 # collar where the shaft comes through
    with sc.at(face(90)): sc.boxa((5.2, TOP, -w - .06), (6.2, TOP + 2.15, -w + .02), "steel_dark", .004); sc.boxa((5.0, TOP + 2.4, -w - 1.0), (6.4, TOP + 2.46, -w), "alu", .005); sc.cyl(.10, .08, "lamp", T(5.7, TOP + 2.34, -w - .5), 10)
    for k in range(18): sc.boxa((w + .15 , TOP + .24 * k, 1.8 - .27 * k), (w + 1.15, TOP + .24 * k + .035, 2.1 - .27 * k), "steel", 0)                 # stair up to the roof of the plant room
    for x in (w + .14, w + 1.16): beam(sc, (x, TOP, 2.0), (x, TOP + 4.32, -2.9), .05, .22, "steel"); sc.rod((x, TOP + 1.0, 2.0), (x, TOP + 5.3, -2.9), .02, "steel", 6)
    rail([(-XW + .6, ZN + .75), (XW - .6, ZN + .75), (XW - .6, ZS - .6), (-XW + .6, ZS - .6)], TOP)
    # chillers with fans on top, ducts, hoods, skylights
    for x, z, a in ((-13.2, -2.0, 0), (-13.2, 5.0, 0), (13.0, 4.6, 0)):
        with sc.at(T(x, TOP, z) @ RY(a)):
            for u in (-2.2, 2.2): sc.boxa((-1.25, 0, u - .1), (1.25, .30, u + .1), "steel_dark", 0)
            sc.boxa((-1.2, .30, -2.7), (1.2, 2.35, 2.7), "unit", .03)
            for s in (-1, 1): sc.boxa((s * 1.2 - .02, .6, -2.4), (s * 1.2 + .02, 2.0, 2.4), "louvre", 0)
            for u in (-1.35, 0, 1.35): sc.cyl(.56, .22, "unit", T(0, 2.45, u), 24, .02); sc.cyl(.50, .02, "steel_dark", T(0, 2.565, u), 24); [sc.box((.94, .012, .09), "unit", T(0, 2.58, u) @ RY(60 * j)) for j in range(3)]
    def duct(pts, s):
        for a, b in zip(pts, pts[1:]): beam(sc, a, b, s, s * .8, "galva", bevel=.02); L = (Vector(b) - Vector(a)).length; n = int(L / 1.2); [beam(sc, tuple(Vector(a).lerp(Vector(b), k / n) - (Vector(b) - Vector(a)).normalized() * .02), tuple(Vector(a).lerp(Vector(b), k / n) + (Vector(b) - Vector(a)).normalized() * .02), s + .06, s * .8 + .06, "galva") for k in range(1, n)]
    duct([(-12.0, TOP + 1.1, -2.0), (-8.0, TOP + 1.1, -2.0)], .8); duct([(-12.0, TOP + 1.1, 5.0), (-8.0, TOP + 1.1, 5.0)], .8); duct([(11.8, TOP + 1.1, 5.4), (8.0, TOP + 1.1, 5.4)], .8); duct([(-5.0, TOP + .7, -9.7), (-5.0, TOP + .7, -15.0), (4.0, TOP + .7, -15.0)], .6)
    for x, z in ((4.6, -15.0), (-3, -13), (0.5, -12.4), (6.5, -12.2)): sc.cyl(.28, .9, "galva", T(x, TOP + .45, z), 16); sc.cyl(.46, .16, "galva", T(x, TOP + 1.0, z), 16, .03)
    for x in (-13.5, -9, 9, 13.5): sc.boxa((x - .9, TOP, -15.6), (x + .9, TOP + .35, -13.8), "alu", .02); sc.boxa((x - .8, TOP + .35, -15.5), (x + .8, TOP + .50, -13.9), "sky", .06)
    for r_ in range(4):                                     # solar panels in rows towards the south
        for k in range(12):
            x = -14.3 + 2.6 * k; z = -33.4 + 3.6 * r_
            with sc.at(T(x, TOP + .52, z) @ RX(14)): sc.box((2.46, .035, 1.6), "solar", None, 0); [sc.box((.05, .05, 1.6), "alu", T(s * 1.23, 0, 0), 0) for s in (-1, 1)]
            sc.boxa((x - 1.1, TOP, z - .7), (x - .9, TOP + .72, z - .62), "alu", 0); sc.boxa((x + .9, TOP, z - .7), (x + 1.1, TOP + .72, z - .62), "alu", 0)
    # aerials: a lattice mast with panels and dishes, two rows of whips, a dish on a frame, a small dome
    def lattice(x, z, y0, h, w=.55, step=.9):
        c = [(x - w / 2, z - w / 2), (x + w / 2, z - w / 2), (x + w / 2, z + w / 2), (x - w / 2, z + w / 2)]
        for a in c: sc.rod((a[0], y0, a[1]), (a[0], y0 + h, a[1]), .035, "steel", 6)
        n = int(h / step)
        for k in range(n):
            for i in range(4): a, b = c[i], c[(i + 1) % 4]; a, b = (a, b) if k % 2 else (b, a); sc.rod((a[0], y0 + h * k / n, a[1]), (b[0], y0 + h * (k + 1) / n, b[1]), .016, "steel", 4)
    def dish(r, m, mat="white"):
        sc.lathe([(r * k / 8, .32 * r * (k / 8) ** 2) for k in range(9)] + [(r * 1.02, .32 * r - .01), (r * .6, .06), (0, -.05)], mat, m, 28)
        sc.rod((0, 0, 0), (0, .62 * r, 0), .02, "steel_dark", 6) if False else None
    lattice(13.2, -6.6, TOP, 11.0)
    for y, a, r_ in ((7.0, 20, .60), (8.6, -70, .45), (5.6, 100, .45)):
        with sc.at(T(13.2, TOP + y, -6.6) @ RY(a) @ T(0, 0, -.62) @ RX(-90)): dish(r_, None)
    for k in range(6):
        with sc.at(T(13.2, TOP + 9.9, -6.6) @ RY(60 * k)): sc.boxa((-.13, -.75, -.72), (.13, .75, -.62), "white", .02); sc.rod((0, .4, -.62), (0, .4, -.2), .02, "steel", 5); sc.rod((0, -.4, -.62), (0, -.4, -.2), .02, "steel", 5)
    sc.rod((13.2, TOP + 11, -6.6), (13.2, TOP + 13.6, -6.6), .025, "steel", 6)
    for i, (x, z) in enumerate([(-16.2, -9.5), (-13.6, -9.5), (-11.0, -9.5), (-16.2, -7.0), (-11.0, -7.0), (16.2, 9.5), (13.4, 10.8), (10.6, 10.8)]):
        h = (5.2, 4.2, 5.6, 4.6, 6.0, 4.8, 5.6, 4.4)[i]; sc.boxa((x - .35, TOP, z - .35), (x + .35, TOP + .22, z + .35), "conc", .02); sc.rod((x, TOP + .2, z), (x, TOP + h * .5, z), .045, "steel", 8); sc.rod((x, TOP + h * .5, z), (x, TOP + h, z), .022, "white", 6)
        for k in range(4 if i % 2 else 0): a = math.radians(90 * k); y = TOP + h * .5; sc.rod((x, y, z), (x + .75 * math.cos(a), y - .45, z + .75 * math.sin(a)), .010, "steel", 4)
        if not i % 2:
            for y in (.62, .86): sc.rod((x, TOP + h * y, z), (x + .55, TOP + h * y, z), .016, "steel", 5); sc.rod((x + .55, TOP + h * y - .42, z), (x + .55, TOP + h * y + .42, z), .014, "steel", 5); sc.rod((x + .63, TOP + h * y - .42, z), (x + .63, TOP + h * y + .42, z), .014, "steel", 5)
    with sc.at(T(-13.4, TOP, -5.6 - 1.2)): sc.rod((0, 0, 0), (0, 1.2, 0), .09, "steel", 10); 
    with sc.at(T(-13.4, TOP + 1.75, -6.8) @ RY(205) @ RX(-38) @ T(0, 0, 0)): dish(1.15, None); [sc.rod((1.1 * math.cos(a), .34, 1.1 * math.sin(a)), (0, 1.05, 0), .014, "steel", 5) for a in (.5, 2.6, 4.7)]; sc.cyl(.07, .2, "steel_dark", T(0, 1.05, 0), 10)
    sc.lathe([(1.02 * math.cos(a), 1.25 + 1.02 * math.sin(a)) for a in [math.pi / 2 * k / 9 for k in range(10)]][::-1] + [(1.02, .9), (.9, .3), (0, .3)], "white", T(5.4, TOP + 4.3, 6.2), 32)


# ================================================================== parts on the tower itself; y here is the height over the ground (the tower's own zero lies 30 m up)
def skin():
    U = 30.0; T225 = math.tan(math.radians(22.5)); D = 7.52
    # fins over the blind storey of the drum, letters on the faces to the north and south
    lo, hi = U + 39.62, U + 45.02
    for h in ALL:
        with sc.at(face(h)):
            name = h in (0, 180)
            if not name:
                for k in range(-10, 11): x = k * .2935; sc.boxa((x - .022, lo, -D - .17), (x + .022, hi, -D - .02), "bronze", 0)
                for y in (lo + .45, (lo + hi) / 2, hi - .45): sc.boxa((-3.05, y - .03, -D - .06), (3.05, y + .03, -D), "steel_dark", 0)
            else: sign("HALDEN", 1.12, 0, U + 42.35, D, "letters", .12); [sc.boxa((-2.9, y - .025, -D - .055), (2.9, y + .025, -D), "steel_dark", 0) for y in (U + 42.5, U + 43.3)]; sign("KHDB", .42, 0, U + 41.25, D, "sign_dark", .04)
            sc.boxa((-3.13, lo - .10, -D - .20), (3.13, lo - .04, -D), "alu", .004); sc.boxa((-3.13, hi + .02, -D - .20), (3.13, hi + .08, -D), "alu", .004)
    for a in range(8): an = math.radians(22.5 + 45 * a); R = D / math.cos(math.radians(22.5)); c, s = math.cos(an), math.sin(an); beam(sc, (R * c, U + 32.05, R * s), (R * c, U + 47.2, R * s), .12, .05, "alu", (c, 0, s), .01)      # corner strips
    sc.ring([(D - .30, U + 31.86), (D - .30, U + 31.80), (D - .42, U + 31.80)][::-1], ALL, "ring_lamp")                                      # a line of light under the foot of the drum
    # window-cleaning rail under the catwalk
    for h in ALL:
        with sc.at(face(h)): sc.rod((-3.62 * 1.0, U + 48.60, -8.62), (3.62, U + 48.60, -8.62), .035, "steel", 8); [sc.rod((x, U + 48.60, -8.62), (x, U + 48.92, -8.62), .02, "steel", 5) for x in (-2.7, 0, 2.7)]
    # cable tray up the north-west side, ladder with hoops up the south-east side, clamps every 1.5 m
    with sc.at(face(315)):
        for x in (-.32, .32): sc.boxa((x - .02, 26.4, -3.50), (x + .02, 58.4, -3.36), "galva", 0)
        for k in range(22): y = 27.0 + 1.45 * k; sc.boxa((-.34, y, -3.47), (.34, y + .05, -3.36), "galva", 0)
        for i, x in enumerate((-.22, -.13, -.05, .06, .15, .24)): sc.rod((x, 26.4, -3.44), (x, 58.4, -3.44), (.035, .022, .028, .04, .022, .03)[i], "rubber" if i % 3 else "steel_dark", 6)
    with sc.at(face(135)):
        for x in (-.22, .22): sc.rod((x, 26.4, -3.62), (x, 58.0, -3.62), .025, "ladder", 6)
        for k in range(105): sc.rod((-.22, 26.7 + .30 * k, -3.62), (.22, 26.7 + .30 * k, -3.62), .013, "ladder", 4)
        for k in range(31):
            y = 28.8 + .95 * k; pts = [(.36 * math.sin(t), y, -3.62 - .36 - .36 * math.cos(math.pi - t)) for t in [math.radians(-150 + 30 * j) for j in range(11)]]; pts = [(p[0], y, -3.62 - .34 + .36 * math.cos(math.radians(-150 + 30 * j)) * -1) for j, p in enumerate(pts)]
            for a, b in zip(pts, pts[1:]): beam(sc, a, b, .05, .008, "ladder", bevel=0)
        for x, z in ((0, -4.32), (-.31, -4.14), (.31, -4.14)): sc.rod((x, 28.8, z), (x, 57.4, z), .010, "ladder", 4)
        for k in range(16): y = 27.4 + 2.0 * k; [sc.rod((x, y, -3.62), (x, y, -3.34), .016, "ladder", 4) for x in (-.22, .22)]
    # two radio links with drums, floodlights, red lights half way up
    for h, y, r_ in ((45, 55.6, .62), (0, 53.4, .46), (270, 54.6, .46)):
        with sc.at(face(h)):
            sc.rod((0, y - .9, -3.75), (0, y + .9, -3.75), .057, "steel", 8); [sc.rod((0, y + s, -3.75), (0, y + s, -3.32), .045, "steel", 6) for s in (-.7, .7)]
            with sc.at(T(.0, y, -4.05) @ RX(-90)): sc.cyl(r_, .46, "white", T(0, .1, 0), 28, .03); sc.cyl(r_ * .97, .03, "drumskin", T(0, .345, 0), 28)
    for h in (22.5, 112.5, 202.5, 292.5):
        with sc.at(face(h)): sc.boxa((-.10, 41.0, -4.25), (.10, 41.1, -3.55), "steel", 0); sc.cyl(.10, .20, "red_lamp", T(0, 41.2, -4.15), 12, .03); sc.boxa((-.16, 58.1, -4.55), (.16, 58.3, -4.30), "steel_dark", .01)
    # aerials on the edge of the roof: folded dipoles on arms, lightning rods at every other corner
    y0 = U + 54.5
    for i in range(8):
        with sc.at(RY(-(22.5 + 45 * i))):
            z = -9.86; sc.rod((0, y0 - .25, z + .1), (0, y0 + .05, z + .5), .03, "steel", 6)
            if i % 2: sc.rod((0, y0 - .1, z), (0, y0 + 2.6, z), .028, "steel", 6); [(sc.rod((0, y0 + y, z), (0, y0 + y, z - .5), .016, "steel", 5), sc.rod((-.0, y0 + y - .36, z - .5), (0, y0 + y + .36, z - .5), .014, "steel", 5), sc.rod((.07, y0 + y - .36, z - .5), (.07, y0 + y + .36, z - .5), .014, "steel", 5)) for y in (.9, 2.1)]
            else: sc.rod((0, y0 - .1, z), (0, y0 + 1.9, z), .012, "steel", 5)


def export(name, fn):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc.groups.clear(); fn(); obs = build_objects(sc)
    path = os.path.join(ROOT, "assets/tower_out", name + ".glb"); os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=False, export_materials="PLACEHOLDER", export_animations=False)
    print(name, "tris", tri_count(obs), "parts", len(obs), os.path.getsize(path) // 1024, "KB", flush=True)

export("base", building); export("skin", skin)
import make_lean; make_lean.main(["out"], True)
