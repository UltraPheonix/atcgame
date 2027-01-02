"""Props and movable objects of the control tower. Called by tools/make_tower.py. Conventions: y up, +z towards the person using the thing."""
import math, random
from make_tower_lib import *

uvr = pic = OUT = spot = None
R = random.Random(9)
def setup(sc, u, p, o, sp):
    global uvr, pic, OUT, spot
    uvr, pic, OUT, spot = u, p, o, sp
def wpos(sc, x=0, y=0, z=0): v = sc.M() @ Vector((x, y, z)); return [round(c, 4) for c in v]


# ------------------------------------------------------------------ building bits
def roof(sc):
    """Plant and aerials on the roof; origin on the roof deck."""
    k = dict(tess=0)
    sc.cyl(2.1, .9, "clad", T(0, .62, 0), 40, .04, tess=1.0); sc.cyl(2.16, .08, "clad_dark", T(0, 1.10, 0), 40, .02, tess=0)
    for i in range(20): a = 2 * math.pi * i / 20; sc.box((.10, .55, .05), "clad_dark", RY(math.degrees(a)) @ T(0, .62, 2.09), .006, **k)
    sc.cyl(.42, .7, "clad", T(0, 1.45, 0), 28, .03, **k); sc.cyl(.30, .5, "metal_light", T(0, 1.95, 0), 24, .02, **k)      # surface radar pedestal, the bar turns (dynamic)
    spot("radar_bar", T(0, 2.28, 0))
    # beacon mast on the west side
    with sc.at(T(-3.4, 0, 1.6)):
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)): sc.rod((sx * .30, 0, sz * .30), (sx * .16, 5.0, sz * .16), .028, "steel_ext", 8, **k)
        for i in range(9):
            y0, y1 = i * .55, (i + 1) * .55; a, b = .30 - .028 * y0, .30 - .028 * y1
            for (p, q) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))): sc.rod((p[0] * a, y0, p[1] * a), (q[0] * b, y1, q[1] * b), .012, "steel_ext", 6, **k); sc.rod((p[0] * b, y1, p[1] * b), (q[0] * b, y1, q[1] * b), .012, "steel_ext", 6, **k)
        sc.cyl(.42, .05, "steel_ext", T(0, 5.02, 0), 28, .01, **k); spot("beacon", T(0, 5.05, 0))
    # whip aerials, wind mast, obstruction lights, cooling units
    for x, z, h in ((-6.2, -3.6, 3.6), (-4.6, -5.4, 2.8), (5.2, -5.0, 3.2), (6.8, -1.8, 4.2), (6.4, 3.8, 3.0), (-6.9, .4, 3.0), (3.2, 6.6, 2.6)):
        sc.cyl(.05, .3, "steel_ext", T(x, .25, z), 12, .008, **k); sc.rod((x, .3, z), (x, h, z), .016, "plastic_white", 8, r2=.007, **k)
        for j in range(3): a = j * 2.09; sc.rod((x, .5, z), (x + .28 * math.cos(a), .10, z + .28 * math.sin(a)), .008, "steel_ext", 6, **k)
    for x, z in ((4.0, -3.0), (4.0, -2.0)):
        sc.rod((x, .1, z), (x, 1.9, z), .03, "steel_ext", 10, **k)
        for j in range(7): sc.box((.02, .02, .9 - j * .07), "steel_ext", T(x, 1.2 + j * .09, z), 0, **k)
    with sc.at(T(1.6, 0, -4.2)): sc.rod((0, .1, 0), (0, 2.6, 0), .03, "steel_ext", 10, **k); sc.rod((-.5, 2.5, 0), (.5, 2.5, 0), .016, "steel_ext", 8, **k); spot("anemometer", T(-.5, 2.52, 0)); spot("vane", T(.5, 2.52, 0))
    for x, z in ((3.4, 2.6), (3.4, 4.2)):
        sc.boxa((x - .9, .10, z - .6), (x + .9, 1.05, z + .6), "clad", .03, **k); sc.cyl(.42, .05, "clad_dark", T(x, 1.07, z), 28, .01, **k)
        for j in range(5): sc.boxa((x - .86, .25 + j * .14, z - .615), (x + .86, .30 + j * .14, z - .6), "clad_dark", 0, **k)
    for i, (x, z) in enumerate(((-8.55, -3.5), (8.55, -3.5), (8.55, 3.5), (-8.55, 3.5))): sc.cyl(.05, .30, "steel_ext", T(x, .30, z), 12, .006, **k); sc.lathe([(.075, 0), (.085, .06), (.07, .14), (.03, .18), (0, .185)], "obstruction", T(x, .45, z), 16, **k); spot("obstruction%d" % i, T(x, .55, z))
    sc.lathe([(.55, 0), (.72, .25), (.74, .55), (.60, .92), (.32, 1.14), (0, 1.22)], "clad", T(-2.2, .3, -4.6), 28, **k); sc.cyl(.5, .3, "steel_ext", T(-2.2, .2, -4.6), 24, .02, **k)     # small radome
    sc.boxa((-.7, .06, 5.4), (.5, .5, 6.4), "clad_dark", .02, **k)      # roof hatch


def downlight(sc, x, y, z):
    with sc.at(T(x, y, z)): sc.lathe([(.085, -.008), (.095, -.008), (.098, -.004), (.098, 0)][::-1], "plastic_white", None, 28, tess=0); sc.lathe([(.066, .035), (.085, -.008)][::-1], "alu", None, 28, tess=0, smooth=60); sc.lathe([(0, .0), (.068, .001)][::-1], "downlight", T(0, .004, 0), 24, tess=0)
def diffuser(sc, x, y, z):
    with sc.at(T(x, y, z)):
        for i in range(4): w = .54 - i * .12; frame(sc, w, w, .05, .02, "plastic_white", RX(90) @ T(0, 0, .012 - i * .003), .004, .004, .002, back=i == 3, tess=0)
def speaker(sc, x, y, z):
    with sc.at(T(x, y, z)):
        sc.lathe([(0, -.012), (.10, -.010), (.12, -.002), (.12, 0)][::-1][::-1][::-1], "plastic_white", None, 32, tess=0)
        for r, n in ((.03, 8), (.055, 14), (.08, 20)):
            for i in range(n): a = 2 * math.pi * i / n; sc.cyl(.004, .002, "rubber", T(r * math.cos(a), -.0125, r * math.sin(a)), 6, tess=0)
def smoke(sc, x, y, z): sc.lathe([(0, -.05), (.035, -.048), (.045, -.03), (.055, -.026), (.058, -.006), (.05, 0)][::-1][::-1][::-1], "plastic_white", T(x, y, z), 24, tess=0); sc.cyl(.003, .002, "led_red", T(x + .03, y - .049, z), 8, tess=0)
def pin(sc, m): sc.lathe([(.002, 0), (.002, .004), (.0055, .005), (.0055, .011), (.0, .012)], R.choice(["red", "marker_blue", "led_dark", "plastic_white"]), m @ RX(90), 10, tess=0)

def balustrade(sc, pts):
    a, b = Vector(pts[0]), Vector(pts[1]); L = (b - a).length; n = max(1, round(L / .95)); d = (b - a) / n
    for i in range(n + 1): p = a + d * i; sc.rbox((.045, .045, 1.02), .008, "metal_dark", T(p.x, .51, p.z) @ RX(90), .003, tess=.2); sc.box((.09, .012, .09), "metal_dark", T(p.x, .006, p.z), .003, tess=0)
    for i in range(n):
        p = a + d * i; q = a + d * (i + 1); u = d.normalized(); c = (p + q) / 2
        sc.box((abs(d.x) - .09, .80, .010) if abs(d.x) > abs(d.z) else (.010, .80, abs(d.z) - .09), "clear_glass", T(c.x, .52, c.z), .002, tess=0)
        for s_ in (.2, .84):
            for e in (p + u * .035, q - u * .035): sc.box((.03, .05, .022), "steel", T(e.x, s_, e.z), .003, tess=0)
    u = d.normalized(); sc.box((abs((b - a).x) + .06, .035, .062) if abs(d.x) > abs(d.z) else (.062, .035, abs((b - a).z) + .06), "oak", T((a.x + b.x) / 2, 1.035, (a.z + b.z) / 2), .012, 4, tess=.2)

def cable_tray(sc, t0, t1):
    y, d = .36, 6.88; k = dict(tess=0)
    for z in (-.08, .08): sc.rod((t0, y, -d + z), (t1, y, -d + z), .005, "steel", 6, **k); sc.rod((t0, y + .06, -d + z), (t1, y + .06, -d + z), .005, "steel", 6, **k)
    n = int((t1 - t0) / .16)
    for i in range(n + 1): t = t0 + (t1 - t0) * i / n; sc.tube([(t, y + .06, -d - .08), (t, y, -d - .08), (t, y, -d + .08), (t, y + .06, -d + .08)], .003, "steel", seg=5, **k)
    for j in range(5):
        pts = [(t0 + (t1 - t0) * i / 10, y + .018 + R.uniform(0, .018), -d + R.uniform(-.055, .055)) for i in range(11)]; sc.tube(smooth(pts, 3), R.uniform(.004, .008), R.choice(["rubber", "plastic_black", "marker_blue", "plastic_grey"]), seg=6, **k)
    for i in range(int((t1 - t0) / .55)):
        t = t0 + .3 + i * .55 + R.uniform(-.1, .1); sc.tube(smooth([(t, y + .03, -d), (t + .03, y + .10, -d + .02), (t + R.uniform(-.1, .1), .57, -d + R.uniform(-.1, .2))], 6), .005, "rubber", seg=6, **k)
    for t in (t0 + .25, t1 - .5):   # small computers on the floor
        sc.boxa((t, .02, -6.98), (t + .20, .44, -6.60), "metal_dark", .008, tess=.2); sc.cyl(.004, .003, "led_green", T(t + .03, .40, -6.599) @ RX(90), 8, **k); sc.tube(smooth([(t + .1, .40, -6.98), (t + .1, .44, -6.95), (t + .12, .42, -6.88)], 5), .006, "rubber", seg=6, **k)
        for i in range(8): sc.boxa((t + .03, .08 + i * .02, -6.601), (t + .17, .087 + i * .02, -6.598), "rubber", 0, **k)


# ------------------------------------------------------------------ desk things
def keyboard(sc, m):
    with sc.at(m @ RX(3)):
        sc.rbox((.37, .135, .012), .008, "plastic_black", T(0, .008, 0) @ RX(-90), .003, tess=.2)
        x, y, w, h = uvr("keys"); U, V = w - x, h - y; du = lambda a: x + U * a / 560; dv = lambda b: y + V * b / 200
        def key(cx, cz, kw, kd, r):
            bm = bmesh.new(); lay = bm.loops.layers.uv.new("UVMap"); t = .0016; q = [(-1, 1), (1, 1), (1, -1), (-1, -1)]
            lo = [bm.verts.new((cx + a * kw / 2, .0135, cz + b * kd / 2)) for a, b in q]; hi = [bm.verts.new((cx + a * (kw / 2 - t), .0195, cz + b * (kd / 2 - t))) for a, b in q]
            f = bm.faces.new(hi)
            for l, uv_ in zip(f.loops, [(r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1])]): l[lay].uv = uv_
            for i in range(4):
                f = bm.faces.new([lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]])
                for l in f.loops: l[lay].uv = (r[0], r[1])
            sc.emit(bm, "print", uv="keep", tess=0, smooth=10)
        for r_, n in enumerate((13, 13, 11, 10)):
            for i in range(n): px = 8 + (i + [0, .5, .75, 1.25][r_]) * 36; py = 6 + r_ * 38; key((px + 16.5 - 280) * .00063, (py + 17 - 100) * .00063, .0205, .0205, (du(px + 2), dv(py + 2), du(px + 31), dv(py + 32)))
        key((260 - 280) * .00063, (175 - 100) * .00063, .137, .0205, (du(152), dv(160), du(368), dv(190)))
        for i in range(4): key((526 - 280) * .00063, (23 + i * 38 - 100) * .00063, .032, .0205, (du(502), dv(8 + i * 38), du(550), dv(38 + i * 38)))
    with sc.at(m): sc.tube(smooth([(0, .008, -.07), (.02, .006, -.10), (.02, .006, -.125)], 5), .0022, "rubber", seg=6, tess=0)

def trackball(sc, m):
    with sc.at(m): sc.rbox((.10, .13, .022), .025, "plastic_black", T(0, .012, 0) @ RX(-84), .006, 3, tess=0); sc.lathe([(.024, .018), (.0235, .026), (.019, .036), (.010, .0425), (0, .0445)], "ball_blue", T(0, .001, -.01), 24, tess=0); sc.lathe([(.025, .016), (.029, .024), (.026, .027), (.0235, .0245)], "steel", T(0, .002, -.01), 24, tess=0); [sc.rbox((.026, .03, .006), .005, "plastic_grey", T(x, .022, .045) @ RX(-84), .002, tess=0) for x in (-.028, 0, .028)]

def desk_lamp(sc, m, turn=0):
    """Low LED task light with its head over the desk. The baked light starts at the head."""
    with sc.at(m @ RY(turn)):
        sc.cyl(.032, .016, "metal_dark", T(0, .008, 0), 24, .004, tess=0); pts = smooth([(0, .01, 0), (0, .10, -.004), (0, .20, .03), (0, .245, .13), (0, .235, .24)], 6); sc.tube(pts, .0055, "metal_dark", seg=10, tess=0)
        sc.rbox((.036, .13, .012), .014, "metal_dark", T(0, .232, .30) @ RX(-90 + 6), .004, tess=0); sc.boxa((-.011, .2235, .25), (.011, .2245, .35), "lamp_glow", 0, tess=0); OUT["LAMPS"].append(wpos(sc, 0, .222, .30))

def pad(sc, m, name, w):
    with sc.at(m): h = w * 1.4134; sc.box((w, .006, h), "print_white", T(0, .003, 0), .0008, 1, tess=0); pic(name, w, T(0, .0066, 0) @ RX(-90), .0)
def pen(sc, m, mat="plastic_black"): sc.rod((m @ Vector((-.068, .004, 0))), (m @ Vector((.05, .004, 0))), .004, mat, 8, tess=0); sc.rod((m @ Vector((.05, .004, 0))), (m @ Vector((.066, .004, 0))), .004, "steel", 8, r2=.001, tess=0)

MUG = [(0, .003), (.030, .003), (.034, .001), (.037, .006), (.0395, .03), (.040, .092), (.0385, .0945), (.037, .092), (.0365, .03), (.030, .012), (0, .011)]
def mug(sc, m, mat, turn=0, coffee=True):
    with sc.at(m @ RY(turn)):
        sc.lathe(MUG, mat, None, 32, tess=0); sc.tube(smooth([(.038, .076, 0), (.058, .078, 0), (.067, .055, 0), (.058, .028, 0), (.038, .022, 0)], 5), .0048, mat, seg=8, tess=0)
        if coffee: sc.lathe([(.0368, .075), (0, .075)], "coffee", None, 24, tess=0)

def headset(sc, m):
    with sc.at(m @ RX(-90) @ RZ(0)):    # lying on the desk
        c = (0, 0, .03); band = [(math.cos(a) * .078, math.sin(a) * .085 + .0, .030) for a in [math.pi * i / 16 for i in range(17)]]; sc.tube(band, .0055, "plastic_black", seg=8, tess=0)
        for s_ in (-1, 1): q = T(s_ * .080, -.012, .030) @ RZ(90 * s_); sc.cyl(.032, .016, "plastic_black", q, 28, .004, tess=0); sc.lathe([(.034, 0), (.038, .008), (.034, .018), (.022, .019), (.018, .010), (0, .010)], "leather", T(s_ * .070, -.012, .030) @ RZ(90 * s_), 24, tess=0)
        sc.tube(smooth([(-.09, -.02, .030), (-.085, -.07, .04), (-.045, -.115, .036), (-.01, -.13, .030)], 6), .0022, "steel", seg=6, tess=0); sc.lathe([(0, 0), (.007, .003), (.008, .012), (.005, .02), (0, .022)], "leather", T(-.012, -.128, .03) @ RZ(-80), 12, tess=0)
        sc.tube(smooth([(.09, -.04, .025), (.10, -.09, .006), (.05, -.13, .004), (.11, -.15, .004), (.16, -.10, .004), (.17, -.02, .004)], 6), .002, "rubber", seg=6, tess=0)

def stripstack(sc, m, n):
    with sc.at(m):
        for i in range(n):
            a = R.uniform(-3, 3); q = T(R.uniform(-.004, .004), .005 + i * .0095, 0) @ RY(a); sc.box((.205, .008, .028), R.choice(["strip_blue", "strip_amber"]), q, .0015, 1, tess=0); pic("strip", .16, q @ T(.008, .0043, 0) @ RX(-90))
def strip_printer(sc, m):
    with sc.at(m @ RX(0)):
        sc.rbox((.24, .20, .15), .02, "plastic_grey", T(0, .13, 0) @ RX(-90), .008, 3, tess=.15); sc.box((.17, .012, .02), "rubber", T(0, .16, .10), .002, tess=0); pic("strip", .15, T(0, .153, .13) @ RX(-60), .01); sc.cyl(.004, .003, "led_green", T(.09, .19, .101) @ RX(90), 8, tess=0); sc.rbox((.05, .02, .004), .004, "plastic_black", T(.08, .12, .101), .001, tess=0)
def bottle(sc, m): sc.lathe([(0, .002), (.030, .0), (.033, .006), (.033, .13), (.030, .15), (.016, .175), (.015, .185)], "marker_blue", m, 24, tess=0); sc.cyl(.018, .03, "plastic_black", m @ T(0, .20, 0), 20, .003, tess=0)

def handset(sc, mat):
    """Telephone handset along x, origin at its middle, ear pieces pointing down."""
    sc.tube(smooth([(-.085, .012, 0), (-.05, .032, 0), (0, .037, 0), (.05, .032, 0), (.085, .012, 0)], 5), [.013 + .003 * abs(i - 10) / 10 for i in range(21)], mat, seg=12, tess=0)
    for s_ in (-1, 1): sc.lathe([(0, -.014), (.020, -.013), (.026, -.006), (.026, .006), (.018, .022), (0, .026)], mat, T(s_ * .088, .004, 0) @ RZ(-10 * s_), 20, tess=0)
def phone_base(sc, mat, w=.17):
    sc.rbox((w, .21, .045), .018, mat, T(0, .024, 0) @ RX(-90), .007, 3, tess=0); pic("keypad", .072, T(.03, .0475, .035) @ RX(-90)) if mat != "red" else sc.cyl(.02, .008, "led_red", T(.0, .050, .055), 24, .003, tess=0)
    pts = [(-w / 2 + .012 * math.cos(i * .9), .012 + .012 * math.sin(i * .9) + .0, .09 + .0009 * i * 1.0 - .0016 * i) for i in range(70)]; sc.tube(pts, .0022, "rubber" if mat != "red" else "red", seg=5, tess=0)
def crash_phone(sc, m):
    with sc.at(m): phone_base(sc, "red", .19); spot("handset", T(0, .046, -.05))
def phone(sc, m):
    with sc.at(m):
        phone_base(sc, "plastic_black")
        with sc.at(T(0, .046, -.055)): handset(sc, "plastic_black")

def laptop(sc, m):
    with sc.at(m): sc.rbox((.33, .225, .011), .012, "metal_light", T(0, .006, 0) @ RX(-90), .003, tess=.15); sc.rbox((.33, .225, .007), .012, "metal_light", T(0, .016, 0) @ RX(-90), .003, tess=.15); sc.cyl(.018, .0006, "alu", T(0, .0198, 0), 20, tess=0)
def books(sc, m, n):
    with sc.at(m):
        x = 0; names = ["book1", "book3", "book2", "book4", "book1", "book2"]
        for i in range(n):
            w = [.030, .036, .026, .022][i % 4]; h = [.24, .26, .23, .21][i % 4]; mat = ["marker_blue", "book_green", "red", "strip_amber"][["book1", "book3", "book2", "book4"].index(names[i])]
            tilt = RZ(-9) if i == n - 1 else RZ(0); q = T(x + w / 2 + (.018 if i == n - 1 else 0), h / 2, 0) @ tilt; sc.box((w, h, .19), mat, q, .003, tess=0); sc.box((w - .006, h - .008, .186), "print_white", q @ T(0, .001, -.003), 0, tess=0); u = uvr(names[i]); sc.decal(w - .004, h * .9, u, "print", q @ T(0, 0, .0953)); x += w + .001

def ceiling_arm(sc, up):
    sc.tube(smooth([(0, .0, -.075), (0, .10, -.10), (0, .22, -.10), (0, up, -.10)], 5), .018, "metal_dark", seg=14, tess=.2); sc.box((.12, .12, .02), "metal_dark", T(0, 0, -.068) @ RX(16), .006, tess=0); sc.cyl(.06, .02, "metal_dark", T(0, up - .01, -.10), 28, .004, tess=0); sc.tube(smooth([(.03, -.05, -.07), (.05, .06, -.13), (.02, .2, -.12), (.02, up, -.12)], 6), .004, "rubber", seg=6, tess=0)

def printer(sc, m):
    with sc.at(m): sc.rbox((.42, .40, .24), .02, "plastic_grey", T(0, .14, 0) @ RX(-90), .012, 3, tess=.15); sc.rbox((.40, .36, .05), .02, "plastic_black", T(0, .285, -.01) @ RX(-90), .01, tess=.2); sc.box((.32, .03, .02), "rubber", T(0, .20, .196), .002, tess=0); sc.box((.36, .008, .12), "plastic_grey", T(0, .175, .22) @ RX(8), .003, tess=0); pic("paper", .21, T(0, .185, .21) @ RX(-82) @ RZ(90), .0); sc.rbox((.10, .04, .006), .004, "screen_small", T(.12, .255, .200), .001, tess=0); sc.box((.40, .003, .003), "rubber", T(0, .075, .2015), 0, tess=0)
def papers(sc, m):
    with sc.at(m):
        for i in range(3): sc.box((.25, .008, .34), "plastic_black", T(0, .01 + i * .055, 0), .003, tess=0); sc.box((.21, .018 - i * .004, .297), "print_white", T(R.uniform(-.008, .008), .024 + i * .055, .005) @ RY(R.uniform(-2, 2)), .001, 1, tess=0); [sc.box((.008, .055, .008), "plastic_black", T(sx * .12, .035 + i * .055, sz * .16), .001, tess=0) for sx in (-1, 1) for sz in (-1, 1)]
        pic("notam", .20, T(0, .1395, .005) @ RX(-90))
def first_aid(sc, m):
    with sc.at(m): sc.rbox((.28, .19, .10), .02, "led_dark", T(0, .096, 0), .008, 3, tess=0); sc.box((.07, .022, .002), "plastic_white", T(0, .1, .051), 0, tess=0); sc.box((.022, .07, .002), "plastic_white", T(0, .1, .0512), 0, tess=0); sc.tube(smooth([(-.05, .19, 0), (-.04, .215, 0), (.04, .215, 0), (.05, .19, 0)], 4), .006, "plastic_black", seg=8, tess=0)
def radio(sc, m):
    with sc.at(m): sc.rbox((.26, .15, .07), .012, "oak", T(0, .082, 0), .005, tess=0); sc.cyl(.05, .004, "fabric_dark", T(-.06, .085, .036) @ RX(90), 28, tess=0); sc.cyl(.018, .014, "alu", T(.075, .06, .040) @ RX(90), 24, .003, tess=0); sc.rbox((.08, .03, .003), .003, "screen_small", T(.075, .115, .036), .001, tess=0); sc.rod((.11, .15, -.02), (.16, .42, -.03), .002, "steel", 6, tess=0)

def blade(sc, m, L, W, bend, twist, mat="leaf"):
    def f(u, v):
        w = W * (math.sin(min(1, v * 1.25 + .12) * math.pi * .5) if v < .7 else max(.02, 1 - ((v - .7) / .3) ** 1.6)); a = twist * v; x = (u - .5) * w; cup = abs(u - .5) * w * .5
        return (x * math.cos(a) + cup * math.sin(a), L * v * (1 - .10 * bend * v), bend * L * v * v * .5 + x * math.sin(a) - cup * math.cos(a))
    sc.surf(f, 4, 9, mat, m, uv="keep", tess=0, smooth=80); sc.surf(f, 4, 9, mat, m, uv="keep", tess=0, smooth=80, flip=True)
def pot(sc, m, r, h, mat): sc.lathe([(0, 0), (r * .72, 0), (r * .76, .006), (r, h * .9), (r, h), (r * .92, h), (r * .90, h * .86)], mat, m, 32, tess=0); sc.lathe([(r * .92, h * .86), (0, h * .88)], "soil", m, 20, tess=0)
def snake_plant(sc, m, s=1.0, n=11):
    pot(sc, m, .085 * s, .14 * s, "plastic_white")
    for i in range(n): a = 360 * i / n + R.uniform(-20, 20); r = R.uniform(.01, .045) * s; blade(sc, m @ RY(a) @ T(0, .11 * s, r) @ RX(R.uniform(2, 12)), R.uniform(.22, .42) * s, .038 * s, R.uniform(.05, .5), R.uniform(-.8, .8))
def ficus(sc, m, seed=1):
    rr = random.Random(seed); pot(sc, m, .19, .34, "plastic_grey")
    for k in range(4):
        a = k * 1.7 + rr.uniform(-.3, .3); H = rr.uniform(1.15, 1.65); p = [(.05 * math.cos(a), .28, .05 * math.sin(a))]
        for i in range(1, 6): p.append((p[0][0] + math.cos(a) * .07 * i * rr.uniform(.6, 1.2), .28 + H * i / 5, p[0][2] + math.sin(a) * .07 * i * rr.uniform(.6, 1.2)))
        S_ = smooth(p, 5); sc.tube(S_, [.010 * (1 - .6 * i / len(S_)) for i in range(len(S_))], "bark", m, seg=7, tess=0)
        for i in range(5, len(S_)):
            for _ in range(2): q = S_[i]; blade(sc, m @ T(*q) @ RY(rr.uniform(0, 360)) @ RX(rr.uniform(45, 85)), rr.uniform(.13, .22), rr.uniform(.06, .095), rr.uniform(-.7, -.2), rr.uniform(-.3, .3), "leaf2")
def binocase(sc, m):
    with sc.at(m): sc.rbox((.20, .16, .09), .03, "leather", T(0, .046, 0) @ RX(-90), .012, 3, tess=0); sc.tube(smooth([(-.10, .06, 0), (-.16, .02, .08), (-.05, .006, .16), (.10, .006, .15), (.17, .02, .06), (.10, .06, 0)], 6), .005, "leather", seg=6, tess=0)
def bag(sc, m):
    with sc.at(m): sc.rbox((.34, .26, .16), .05, "book_green", T(0, .14, 0), .035, 4, tess=0, smooth=70); sc.rbox((.24, .13, .03), .03, "book_green", T(0, .11, .085), .012, 3, tess=0); sc.tube(smooth([(-.08, .26, 0), (-.06, .34, .01), (.06, .34, .01), (.08, .26, 0)], 6), .009, "leather", seg=8, tess=0)
def cushion(sc, m, mat): sc.lathe([(0, 0), (0, 0)], mat, m, 3, tess=0) if False else pillow(sc, m, .42, .36, .12, mat)
def pillow(sc, m, w, h, t, mat):
    def f(s_): return lambda u, v: ((u - .5) * w * (1 - .10 * (4 * v * (1 - v)) * 0 - .06 * math.sin(v * math.pi)), (v - .5) * h * (1 - .06 * math.sin(u * math.pi)), s_ * t / 2 * (max(0, math.sin(u * math.pi) * math.sin(v * math.pi))) ** .45)
    sc.surf(f(1), 14, 12, mat, m, tess=0, smooth=80); sc.surf(f(-1), 14, 12, mat, m, tess=0, smooth=80, flip=True)
def extinguisher(sc, m):
    with sc.at(m): sc.lathe([(0, .0), (.070, .0), (.076, .01), (.076, .40), (.066, .45), (.030, .48), (.022, .50)], "red", None, 32, tess=0); sc.cyl(.018, .05, "steel", T(0, .52, 0), 16, .003, tess=0); sc.box((.02, .012, .13), "plastic_black", T(0, .555, .03) @ RX(12), .003, tess=0); sc.box((.02, .010, .11), "steel", T(0, .535, .03) @ RX(-4), .003, tess=0); sc.tube(smooth([(.02, .52, 0), (.07, .53, .01), (.10, .44, .02), (.095, .30, .02), (.092, .2, .02)], 6), .009, "rubber", seg=8, tess=0); sc.lathe([(.012, 0), (.030, -.15), (.026, -.15), (.008, 0)][::-1], "rubber", T(.092, .2, .02), 16, tess=0); sc.lathe([(.0768, .16), (.0768, .32)], "print_white", None, 32, tess=0)
def bin(sc, m, mat="plastic_black"): sc.lathe([(0, .004), (.12, 0), (.125, .01), (.155, .42), (.162, .42), (.162, .435), (.150, .435), (.118, .02), (0, .018)], mat, m, 32, tess=0)

def sink(sc, x0, x1, y, z0, z1):
    d = .17; k = dict(tess=.15); w = x1 - x0; zc = (z0 + z1) / 2; xc = (x0 + x1) / 2; f = (x0, x1, z0, z1)
    x0 += .0015; x1 -= .0015; z0 += .0015; z1 -= .0015      # the steel stands before the cut edge of the wood: in one plane with it the two flicker
    sc.quads([[(x0, y - d, z1), (x1, y - d, z1), (x1, y - d, z0), (x0, y - d, z0)], [(x0, y, z0), (x0, y - d, z0), (x1, y - d, z0), (x1, y, z0)], [(x1, y, z1), (x1, y - d, z1), (x0, y - d, z1), (x0, y, z1)], [(x0, y, z1), (x0, y - d, z1), (x0, y - d, z0), (x0, y, z0)], [(x1, y, z0), (x1, y - d, z0), (x1, y - d, z1), (x1, y, z1)]], "metal_light", **k); x0, x1, z0, z1 = f
    frame(sc, w - .004, z1 - z0 - .004, .018, .004, "metal_light", T(xc, y + .001, zc) @ RX(-90), .01, .002, .001, back=False, tess=0); sc.cyl(.025, .004, "steel", T(xc, y - d + .003, zc), 20, tess=0)
    sc.tube(smooth([(xc, y, z0 - .07), (xc, y + .20, z0 - .07), (xc, y + .27, z0 - .01), (xc, y + .25, z0 + .07), (xc, y + .21, z0 + .085)], 6), .011, "chrome", seg=12, tess=0); sc.cyl(.022, .04, "chrome", T(xc, y + .02, z0 - .07), 20, .004, tess=0); sc.rod((xc + .02, y + .03, z0 - .07), (xc + .08, y + .05, z0 - .06), .005, "chrome", 8, tess=0)
def fridge(sc, x0, x1, z): sc.boxa((x0, .10, z), (x1, .85, z + .022), "metal_light", .005, tess=.2); sc.rod((x0 + .04, .30, z + .045), (x0 + .04, .70, z + .045), .008, "steel", 12, tess=0); [sc.rod((x0 + .04, y, z + .02), (x0 + .04, y, z + .045), .006, "steel", 8, tess=0) for y in (.32, .68)]
def coffee_machine(sc, m):
    with sc.at(m):
        sc.rbox((.26, .40, .34), .02, "plastic_black", T(0, .17, -.02) @ RX(-90) @ T(0, 0, 0), .010, 3, tess=.12); sc.boxa((-.115, .30, .175), (.115, .345, .20), "metal_light", .006, tess=0)
        sc.boxa((-.10, .085, .165), (.10, .275, .1835), "rubber", .004, tess=0); sc.boxa((-.125, 0, .10), (.125, .055, .26), "plastic_black", .008, tess=0); sc.boxa((-.10, .055, .17), (.10, .060, .25), "steel", .001, tess=0)
        for i in range(7): sc.boxa((-.09 + i * .028, .0601, .175), (-.083 + i * .028, .0606, .245), "rubber", 0, tess=0)
        sc.rbox((.07, .05, .05), .012, "metal_light", T(0, .225, .21), .005, tess=0); [sc.cyl(.006, .03, "chrome", T(x, .19, .215), 12, tess=0) for x in (-.014, .014)]
        sc.rbox((.085, .032, .004), .004, "screen_small", T(-.045, .323, .2015), .001, tess=0); [sc.cyl(.009, .006, "steel", T(.03 + i * .028, .323, .202) @ RX(90), 16, .002, tess=0) for i in range(3)]
        sc.lathe([(.085, 0), (.095, .09), (.088, .095), (0, .10)], "smoke_glass", T(0, .335, -.08), 28, tess=0); sc.tube(smooth([(.12, .28, .19), (.135, .24, .215), (.13, .14, .225)], 5), .005, "chrome", seg=8, tess=0)
def kettle(sc, m):
    with sc.at(m): sc.lathe([(0, .02), (.078, .02), (.080, .03), (.070, .16), (.055, .205), (.030, .215), (0, .218)], "metal_light", None, 32, tess=0); sc.cyl(.085, .02, "plastic_black", T(0, .01, 0), 32, .004, tess=0); sc.lathe([(.012, 0), (.012, .012), (0, .016)], "plastic_black", T(0, .216, 0), 16, tess=0); sc.tube(smooth([(-.055, .20, 0), (-.11, .20, 0), (-.125, .13, 0), (-.085, .06, 0)], 6), .010, "plastic_black", seg=10, tess=0); sc.rod((.058, .15, 0), (.105, .19, 0), .016, "metal_light", 12, r2=.010, tess=0)
def microwave(sc, m):
    with sc.at(m): sc.rbox((.48, .36, .27), .012, "metal_light", T(0, .145, -.02) @ RX(-90), .008, tess=.15); sc.rbox((.33, .21, .012), .01, "smoke_glass", T(-.055, .145, .162), .003, tess=0); sc.rod((.125, .06, .185), (.125, .23, .185), .007, "steel", 10, tess=0); sc.rbox((.075, .03, .004), .003, "screen_small", T(.182, .225, .1615), .001, tess=0); pic("keypad", .06, T(.182, .14, .1615)); sc.rbox((.06, .028, .006), .004, "plastic_black", T(.182, .055, .162), .002, tess=0)
def fruit(sc, m):
    with sc.at(m):
        sc.lathe([(0, .004), (.05, 0), (.06, .006), (.115, .055), (.120, .056), (.118, .062), (.055, .014), (0, .012)], "oak", None, 32, tess=0)
        for x, y, z, c in ((-.045, .048, .01, "apple"), (.04, .046, .03, "apple"), (.01, .048, -.045, "strip_amber"), (0, .085, 0, "apple2")): sc.lathe([(.004, .058), (.02, .067), (.034, .052), (.038, .034), (.030, .012), (.012, .001), (0, .004)][::-1], c, T(x, y - .032, z) @ RZ(R.uniform(-20, 20)), 20, tess=0, smooth=80); sc.rod((x, y + .026, z), (x + .004, y + .042, z), .0012, "bark", 5, tess=0)
def towel(sc, m): sc.cyl(.075, .012, "steel", m @ T(0, .006, 0), 28, .003, tess=0); sc.rod(m @ Vector((0, 0, 0)), m @ Vector((0, .30, 0)), .006, "steel", 10, tess=0); sc.lathe([(.02, .015), (.056, .015), (.058, .02), (.058, .24), (.055, .245), (.02, .245)], "print_white", m, 32, tess=0)
def jar(sc, m, s=1.0): sc.lathe([(0, 0), (.040 * s, 0), (.044 * s, .006), (.044 * s, .10 * s), (.038 * s, .115 * s)], "coffee", m, 24, tess=0); sc.cyl(.042 * s, .022, "oak", m @ T(0, .125 * s, 0), 24, .003, tess=0)
def dimmer(sc, m):
    with sc.at(m): sc.rbox((.09, .09, .010), .006, "plastic_white", T(0, 0, .005), .002, tess=0); sc.cyl(.022, .016, "alu", T(0, 0, .018) @ RX(90), 28, .003, tess=0); sc.box((.003, .012, .002), "red", T(.0, .013, .0265), 0, tess=0)
def exit_box(sc, m, up):
    with sc.at(m):
        sc.box((.36, .18, .05), "plastic_white", None, .008, tess=0); pic("exit", .33, T(0, 0, .0255), mat="print_glow"); [sc.rod((x, .09, 0), (x, up, 0), .005, "steel", 8, tess=0) for x in (-.12, .12)]
        with sc.at(RY(180)): pic("exit", .33, T(0, 0, .0255), mat="print_glow")

def rack(sc, m, i):
    with sc.at(m):
        k = dict(tess=0); sc.boxa((-.30, 0, -.40), (.30, 1.98, .36), "metal_dark", .006, tess=.25); frame(sc, .50, 1.80, .045, .03, "metal_dark", T(0, .99, .38), .006, .006, back=False, **k); y = .12; rr = random.Random(40 + i)
        while y < 1.82:
            u = rr.choice([.045, .045, .09, .09, .135])
            if y + u > 1.87: break
            sc.boxa((-.245, y + .002, .36), (.245, y + u - .002, .375), rr.choice(["plastic_black", "metal_dark", "plastic_grey"]), .002, **k)
            t = rr.random()
            if t < .45:
                for j in range(rr.randint(4, 12)): sc.boxa((-.22 + j * .018, y + u * .45, .3752), (-.213 + j * .018, y + u * .45 + .006, .3765), rr.choice(["led_green", "led_green", "led_blink", "led_amber"]), 0, **k)
            elif t < .75:
                for j in range(int(u / .015)): sc.boxa((-.12, y + .006 + j * .014, .3752), (.20, y + .012 + j * .014, .3758), "rubber", 0, **k)
            else: sc.rbox((.10, u * .5, .002), .002, "screen_small", T(.12, y + u / 2, .3755), 0, **k); sc.cyl(.008, .008, "alu", T(-.18, y + u / 2, .378) @ RX(90), 12, .002, **k)
            y += u + .001
def locker(sc, m, i):
    with sc.at(m): sc.boxa((-.19, .06, -.25), (.19, 1.80, .22), "cabinet", .004, tess=.25); sc.boxa((-.185, .065, .22), (.185, 1.795, .236), "wall_blue", .004, tess=.25); [sc.boxa((-.08, 1.60 + j * .025, .2355), (.08, 1.608 + j * .025, .2365), "rubber", 0, tess=0) for j in range(4)]; sc.rbox((.02, .10, .014), .004, "steel", T(.14, 1.0, .243), .003, tess=0); sc.box((.05, .022, .002), "print_white", T(0, 1.74, .2365), 0, tess=0)
def water_cooler(sc, m):
    with sc.at(m): sc.rbox((.30, .32, .96), .03, "plastic_white", T(0, .48, 0) @ RX(-90), .012, 3, tess=.2); sc.boxa((-.10, .60, .12), (.10, .82, .165), "rubber", .006, tess=0); [sc.box((.025, .03, .05), c, T(x, .80, .175), .005, tess=0) for x, c in ((-.045, "red"), (.045, "marker_blue"))]; sc.lathe([(.05, 0), (.06, .02), (.125, .06), (.130, .09), (.128, .30), (.110, .345), (0, .35)], "water", T(0, .96, 0), 32, tess=0)
def wall_clock(sc, m):
    with sc.at(m @ RX(90)): sc.lathe([(.15, 0), (.165, .004), (.168, .03), (.160, .036), (.152, .030)], "metal_dark", None, 40, tess=0); sc.lathe([(.153, .012), (0, .012)], "plastic_white", None, 40, tess=0); [sc.box((.004 if i % 3 else .008, .0012, .018 if i % 3 else .026), "rubber", RY(30 * i) @ T(0, .0128, .132), 0, tess=0) for i in range(12)]
def lift(sc, m):
    with sc.at(m):
        frame(sc, .92, 2.10, .08, .10, "steel", T(0, 1.05, .02), .004, .012, back=False, tess=.2); [sc.boxa((s_ * .003 if s_ > 0 else -.46, 0, -.04), (.46 if s_ > 0 else -.003, 2.10, -.02), "metal_light", .003, tess=.2) for s_ in (-1, 1)]
        sc.rbox((.08, .20, .012), .006, "steel", T(-.66, 1.10, .008), .002, tess=0); sc.cyl(.016, .008, "led_amber", T(-.66, 1.13, .016) @ RX(90), 20, .002, tess=0); sc.cyl(.016, .008, "plastic_grey", T(-.66, 1.07, .016) @ RX(90), 20, .002, tess=0); sc.rbox((.20, .08, .012), .006, "plastic_black", T(0, 2.28, .008), .002, tess=0)


# ------------------------------------------------------------------ things that move: separate nodes around their own origin
def shade_lamp(sc, m, h, r=.17, watt=4.0, floor=True, seg=44):
    """Lamp with a linen shade: brass stem, oak foot. The shade lets light through, so the bake makes it glow by itself. seg: how round it is; fewer where many of them stand in one room."""
    with sc.at(m):
        sc.lathe([(0, 0), (.13 if floor else .065, 0), (.135 if floor else .07, .006), (.13 if floor else .065, .022), (.02, .026)], "oak", None, 40, tess=0)
        sc.rod((0, .02, 0), (0, h - .10, 0), .008 if floor else .010, "brass", 14, tess=0); sc.lathe([(.012, h - .13), (.022, h - .125), (.022, h - .07), (.010, h - .065)], "brass", None, 20, tess=0)
        sc.lathe([(r, h - .13), (r * .80, h + .13)], "linen", None, seg, tess=2.2 / seg); sc.lathe([(r * .795, h + .13), (r * .995, h - .13)], "linen", None, seg, tess=2.2 / seg)
        for q, y in ((r, h - .13), (r * .80, h + .13)): sc.tube([(q * math.cos(a), y, q * math.sin(a)) for a in [2 * math.pi * i / (seg - 4) for i in range(seg - 4)]], .0022, "brass", seg=6 if seg > 30 else 4, closed=True, tess=0)
        OUT["SHADES"].append(wpos(sc, 0, h, 0) + [watt])

def coat(sc, m, mat, w=.46, h=.78, seed=1, sleeves=True):
    """A jacket on a hook: shoulders, loose folds towards the hem, sleeves hanging down."""
    rr = random.Random(seed); ph = [rr.uniform(0, 6.3) for _ in range(5)]
    def f(u, v):
        a = 2 * math.pi * u; top = 1 - v; W = w * .5 * (1.0 - .82 * max(0, (top - .84) / .16) ** 1.5) * (1 + .06 * v); D = .075 * (1 - .55 * max(0, (top - .80) / .20)) * (1 + .5 * v)
        k = .012 * v * (math.sin(a * 5 + ph[0]) + .7 * math.sin(a * 8 + ph[1] + v * 2)); y = -h * v + .05 * abs(math.cos(a)) * -max(0, (top - .8) / .2) + .012 * v * math.sin(a * 3 + ph[2])
        return ((W + k) * math.cos(a), y, (D + k) * math.sin(a) * (1 if math.sin(a) > 0 else .55))
    sc.surf(f, 48, 18, mat, m, closed_u=True, tess=0, smooth=80)
    if sleeves:
        for sx in (-1, 1): sc.tube([m @ Vector(q) for q in smooth([(sx * w * .40, -.09, .005), (sx * w * .55, -.22, .02), (sx * w * .585, -.42, .035), (sx * w * .57, -.60, .05)], 6)], [.060 - .0010 * i for i in range(19)][:19] if False else .052, mat, seg=14, tess=0)
    sc.tube([m @ Vector(q) for q in ((-.02, -.02, 0), (0, .03, 0), (.02, -.02, 0))], .003, mat, seg=6, tess=0)

def coat_stand(sc, m):
    with sc.at(m):
        sc.rod((0, .03, 0), (0, 1.72, 0), .019, "oak", 18, tess=.2); sc.lathe([(0, 1.71), (.024, 1.715), (.030, 1.74), (.018, 1.765), (0, 1.77)], "brass", None, 20, tess=0)
        for i in range(3): sc.tube(smooth([(.0, .20, 0), (.12, .15, 0), (.24, .014, 0), (.27, .012, 0)], 5), .014, "oak", RY(120 * i + 20), seg=10, tess=0)
        for i in range(6): sc.tube(smooth([(.012, 1.60, 0), (.07, 1.585, 0), (.12, 1.61, 0), (.135, 1.66, 0)], 5), .0055, "brass", RY(60 * i), seg=8, tess=0)
        coat(sc, RY(0) @ T(.125, 1.60, 0) @ RY(90), "fabric_blue", seed=3); coat(sc, RY(180) @ T(.125, 1.60, 0) @ RY(90), "hivis", .42, .62, 5, False)
        for y in (-.30, -.42): sc.surf(lambda u, v: (.236 * (u * 2 - 1), 1.60 + y - .045 * v, .125 + .098 * math.sqrt(max(0, 1 - (u * 2 - 1) ** 2)) + .012), 24, 1, "reflex", RY(180) @ RY(90), tess=0, smooth=80) if False else None
        sc.tube(smooth([(-.03, 1.64, .125), (-.05, 1.40, .15), (-.02, 1.20, .16), (.03, 1.21, .16), (.05, 1.42, .15), (.03, 1.64, .125)], 6), .014, "fabric_warm", RY(60) @ T(0, 0, 0), seg=10, tess=0)

def model_plane(sc, m):
    """Desk model of an airliner on a stand."""
    with sc.at(m):
        sc.rbox((.16, .012, .08), .02, "oak", T(0, .006, 0), .003, tess=0) if False else sc.box((.16, .014, .08), "oak", T(0, .007, 0), .003, tess=0); sc.rod((0, .012, 0), (.012, .115, 0), .003, "brass", 10, tess=0)
        with sc.at(T(.012, .135, 0) @ RZ(7)):
            sc.lathe([(0, -.17), (.006, -.165), (.013, -.10), (.0165, -.05), (.017, .09), (.014, .125), (.007, .143), (0, .147)], "plastic_white", RZ(-90), 24, tess=0)
            for sz in (-1, 1): sc.prism([(.035, 0), (.005, 0), (-.075, .155), (-.055, .155)], .003, "alu", T(0, -.007, 0) @ RX(90 * sz) @ T(0, .012, 0), .0008); sc.lathe([(.004, -.018), (.0075, -.014), (.008, .012), (.006, .018), (0, .018)], "marker_blue", T(.012, -.017, sz * .055) @ RZ(-90), 16, tess=0); sc.prism([(-.135, 0), (-.158, 0), (-.172, .055), (-.160, .055)], .002, "alu", T(0, .004, 0) @ RX(90 * sz) @ T(0, .008, 0), .0005)
            sc.prism([(-.115, .012), (-.150, .012), (-.176, .075), (-.158, .075)], .003, "marker_blue", None, .0006)

def photo_stand(sc, m, name, w):
    h = w * uvr(name)[3] if False else w * .667
    with sc.at(m @ RX(-14)): sc.box((w + .03, h + .03, .012), "brass", T(0, h / 2 + .015, 0), .003, tess=0); pic(name, w, T(0, h / 2 + .015, .0068), mat="print_gloss")
    sc.rod(m @ Vector((0, .5 * h, -.02)), m @ Vector((0, .003, -.085)), .003, "brass", 8, tess=0)

def side_table(sc, m, h=.46, r=.24):
    with sc.at(m): sc.lathe([(0, h - .022), (r - .004, h - .022), (r, h - .016), (r, h - .004), (r - .005, h), (0, h)], "oak", None, 48, tess=.1); sc.cyl(.014, h - .03, "brass", T(0, h / 2, 0), 16, .001, tess=0); sc.lathe([(0, 0), (.14, 0), (.14, .008), (.02, .014)], "brass", None, 36, tess=0)

def rug(sc, m, w, d):
    with sc.at(m):
        sc.box((w, .010, d), "rug", T(0, .006, 0), .003, tess=.18); sc.box((w - .16, .0105, d - .16), "rug_dark", T(0, .0065, 0), .002, tess=.18); sc.box((w - .22, .0110, d - .22), "rug", T(0, .007, 0), .002, tess=.18)
        for z in (-.24, 0, .24): sc.box((w - .22, .0112, .05 if z else .09), "rug_dark" if z else "rug_light", T(0, .0072, z), .001, tess=.18)
        for sx in (-1, 1):
            for i in range(int(d / .025)): sc.box((.045, .003, .008), "linen", T(sx * (w / 2 + .02), .003, -d / 2 + .0125 + i * .025), 0, tess=0)

def dynamics(sc):
    TESS[0] = 0; keep = sc.group
    # chair (front is -z); its arms are low enough to go under the edge of every desk (.628)
    sc.group = "dyn_chair"
    for i in range(5):
        with sc.at(RY(72 * i + 20)):
            sc.tube([(0, .085, -.03), (0, .088, -.10), (0, .078, -.22), (0, .070, -.31)], [.026, .023, .018, .015], "plastic_black", seg=10); sc.rod((0, .035, -.31), (0, .08, -.31), .007, "steel", 8)
            for s_ in (-1, 1): sc.cyl(.029, .017, "rubber", T(s_ * .013, .029, -.322) @ RZ(90), 20, .005)
            sc.rbox((.018, .05, .03), .006, "plastic_black", T(0, .040, -.318) @ RX(-90), .003)
    sc.cyl(.036, .10, "plastic_black", T(0, .11, 0), 24, .006); sc.cyl(.028, .16, "plastic_black", T(0, .22, 0), 24); sc.cyl(.015, .10, "chrome", T(0, .34, 0), 16)
    sc.rbox((.20, .26, .05), .03, "plastic_black", T(0, .40, .01) @ RX(-90), .008, 3); sc.rod((.10, .40, -.02), (.25, .395, -.04), .005, "plastic_black", 8); sc.rbox((.04, .02, .01), .008, "plastic_black", T(.26, .395, -.04) @ RX(-90), .003)
    sg = lambda c, p: math.copysign(abs(c) ** p, c)
    def slab(a, b, c, bow, mat, m, v0=0.0):     # closed cushion: half sizes a (x), b (long axis y), c (thickness z); bow bends the edges forward
        def f(u, v):
            t = 2 * math.pi * u; q = 2 * v - 1; e = (1 - abs(q) ** 4.5) ** (1 / 4.5) if abs(q) < 1 else 0; x = a * e * sg(math.cos(t), .5); return (x, b * q, c * (e ** .55) * sg(math.sin(t), .8) + bow * (x / a) ** 2 + .0 * v0)
        sc.surf(f, 32, 22, mat, m, closed_u=True, smooth=80)
    slab(.245, .245, .042, -.012, "fabric_petrol", T(0, .475, -.01) @ RX(90) @ S(1, 1, -1) @ S(1, 1, -1))
    slab(.225, .30, .026, -.045, "fabric_petrol", T(0, .87, .235) @ RX(9)); slab(.17, .09, .034, -.02, "fabric_petrol", T(0, .66, .205) @ RX(4)); slab(.14, .075, .026, -.03, "fabric_petrol", T(0, 1.235, .285) @ RX(4))
    sc.tube(smooth([(0, .39, .12), (0, .40, .24), (0, .50, .285), (0, .75, .285), (0, .98, .295), (0, 1.22, .325)], 5), .020, "plastic_black", seg=12); sc.rbox((.30, .05, .02), .02, "plastic_black", T(0, .92, .29) @ RX(9), .006)
    for s_ in (-1, 1): sc.tube(smooth([(s_ * .10, .40, .04), (s_ * .24, .41, .05), (s_ * .285, .47, .05), (s_ * .29, .578, .04)], 6), .015, "plastic_black", seg=10); sc.rbox((.085, .25, .028), .035, "leather", T(s_ * .285, .603, -.01) @ RX(-90), .010, 3)
    # door leaf: hinge at the origin, leaf towards -x, outside is -z
    sc.group = "dyn_door"; w, h = .99, 2.08
    sc.boxa((-w, .012, -.022), (0, .95, .022), "metal_dark", .004, tess=.3); sc.boxa((-w, 1.95, -.022), (0, h, .022), "metal_dark", .004); sc.boxa((-w, .95, -.022), (-w + .10, 1.95, .022), "metal_dark", .004); sc.boxa((-.10, .95, -.022), (0, 1.95, .022), "metal_dark", .004); sc.boxa((-w + .10, .95, -.005), (-.10, 1.95, .005), "clear_glass", 0)
    for s_ in (-1, 1): sc.boxa((-w + .06, .98, s_ * .030 - .008), (-.06, 1.04, s_ * .030 + .008), "steel", .005); sc.tube(smooth([(-w + .10, 1.01, s_ * .03), (-w + .10, 1.01, s_ * .075), (-w / 2, 1.01, s_ * .085), (-.10, 1.01, s_ * .075), (-.10, 1.01, s_ * .03)], 5), .012, "steel", seg=10)
    sc.boxa((-w + .02, .02, .022), (-.02, .20, .024), "steel", .001)
    # signal lamp: pistol grip at the origin, shines along -z
    sc.group = "dyn_gun"
    sc.lathe([(0, .10), (.030, .10), (.040, .085), (.046, .06), (.050, -.04), (.052, -.12), (.064, -.14), (.066, -.20), (.062, -.205), (.056, -.200), (.054, -.150)][::1], "gun_body", T(0, .075, 0) @ RX(90), 32); sc.lathe([(.055, -.150), (0, -.150)], "gun_lens", T(0, .075, 0) @ RX(90) @ S(1, 1, 1), 28)
    sc.rbox((.034, .13, .046), .012, "plastic_black", T(0, -.02, .02) @ RX(-14) @ RY(90) @ S(1.3, 1, .8), .006, 3); sc.box((.010, .028, .012), "red", T(0, .012, -.018) @ RX(-15), .003); [sc.cyl(.054, .008, "plastic_black", T(0, .075, z) @ RX(90), 32, .002) for z in (.05, .02, -.01)]
    sc.boxa((-.004, .128, -.12), (.004, .150, -.112), "plastic_black", .001); sc.boxa((-.010, .122, .05), (.010, .148, .058), "plastic_black", .002); sc.tube(smooth([(0, .075, .10), (0, .085, .13), (0, .12, .14), (0, .15, .09)], 5), .006, "steel", seg=8)
    # binoculars standing on their objectives' side: eyepieces to +z, look along -z
    sc.group = "dyn_bino"
    for s_ in (-1, 1): sc.lathe([(.013, .075), (.021, .078), (.022, .055), (.018, .052), (.019, .03), (.026, .015), (.029, -.02), (.028, -.05), (.032, -.085), (.035, -.105), (.034, -.110), (.031, -.108), (.029, -.095)], "leather", T(s_ * .034, 0, 0) @ RX(90), 28); sc.lathe([(.030, -.097), (0, -.095)], "lens", T(s_ * .034, 0, 0) @ RX(90), 24); sc.lathe([(0, .070), (.014, .072)], "lens", T(s_ * .034, 0, 0) @ RX(90), 20)
    sc.rbox((.045, .05, .018), .006, "leather", T(0, .006, .0) @ RX(-90), .004); sc.cyl(.011, .035, "rubber", T(0, .016, .015) @ RX(90), 20, .003); sc.tube(smooth([(-.062, .005, .02), (-.10, -.028, .06), (-.06, -.031, .15), (.05, -.031, .17), (.12, -.030, .10), (.062, .005, .02)], 7), .0035, "leather", seg=6)
    sc.group = "dyn_handset"; handset(sc, "red")
    sc.group = "dyn_mug"; mug(sc, T(0, 0, 0), "plastic_white", 20); u = uvr("mug"); sc.surf(lambda a, v: ((.0403) * math.sin((a - .5) * 1.5), .025 + .05 * v, .0403 * math.cos((a - .5) * 1.5)), 10, 1, "mug_print", None, uv="keep", smooth=80)
    # roof machinery
    sc.group = "dyn_radar"; sc.cyl(.10, .30, "metal_light", T(0, .10, 0), 20, .01); sc.prism([(-.16, -.14), (.10, -.16), (.16, 0), (.10, .16), (-.16, .14)], 5.2, "clad", T(0, .36, 0) @ RY(90) @ S(-1, 1, -1), .03); sc.boxa((-.5, .16, -.10), (.5, .24, .10), "metal_dark", .02)
    sc.group = "dyn_beacon"; sc.cyl(.10, .16, "metal_dark", T(0, .08, 0), 20, .01)
    for a, lens in ((0, "beacon_white"), (180, "beacon_green")):
        with sc.at(RY(a)): sc.cyl(.19, .26, "metal_dark", T(0, .38, -.17) @ RX(90), 28, .02); sc.lathe([(.18, 0), (.12, .04), (0, .055)], lens, T(0, .38, -.30) @ RX(-90), 24)
    sc.boxa((-.05, .14, -.05), (.05, .40, .05), "metal_dark", .01)
    sc.group = "dyn_anemo"; sc.cyl(.02, .10, "metal_dark", T(0, .05, 0), 12, .003)
    for i in range(3):
        with sc.at(RY(120 * i)): sc.rod((0, .09, 0), (.16, .09, 0), .005, "steel_ext", 6); sc.lathe([(0, -.04), (.025, -.033), (.04, 0), (.036, 0), (.022, -.03), (0, -.036)], "metal_dark", T(.18, .09, 0) @ RX(90), 14)
    sc.group = "dyn_vane"; sc.cyl(.02, .10, "metal_dark", T(0, .05, 0), 12, .003); sc.rod((0, .09, -.25), (0, .09, .22), .006, "steel_ext", 8); sc.box((.006, .14, .14), "metal_dark", T(0, .11, .24), .002); sc.lathe([(0, .05), (.015, 0), (0, 0)][::-1], "metal_dark", T(0, .09, -.25) @ RX(-90), 10)
    sc.group = keep
