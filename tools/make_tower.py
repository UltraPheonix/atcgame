"""Builds the control tower (exterior, cab, radar room, props) and bakes its interior light into vertex colours.
   python3 tools/make_tower.py [--nobake] [--samples=N]     -> assets/tower/tower.glb and tower/layout.gd
   python3 tools/make_tower.py --outside[=4.3]              only the walls that one sees from outside, in the tower.glb that is there: the rooms and their light stay as they are, number for number.
                                                            The light of the walls comes from the old ones; what hangs below the windows of level 8 takes it from that many metres further up
Vertex colour (stored as square root): r = daylight from the sky through the windows, g = ceiling lights, b = desk lamps.
tower/layout.gd receives everything the game code needs to know: panels, seats, colliders, interactables, lamps."""
import json, math, os, random, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_tower_lib import *
from make_tower_tex import RECT, A as ATLAS
import make_tower_props as props
import make_interior as interior
import make_cab as cabin
import make_cab_things as things

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sc = Scene()
CAB, RAD = 50.0, 45.5
AP = 7.2; SILL = 0.75; HEAD = 3.85; LEAN = math.tan(math.radians(15)); GD = 7.28          # glass starts at d = GD on the sill
CEIL = 3.72; RCEIL = 3.10; RAP = 7.0
gd = lambda y: GD + (y - SILL) * LEAN                                                      # distance of the glass at height y
ALL = [0, 45, 90, 135, 180, 225, 270, 315]
FOOT = -30.5                                                                               # the ground lies 30 m below the origin of the model
DECK = -0.95                                                                                # catwalk deck below the cab floor
# stair: straight flight going down to the west, with a landing
XT, SZ0, SZ1 = 2.9, 2.90, 4.05; RISE, TREAD = 0.18, 0.26; HOLE = (-1.55, SZ0, XT, SZ1)
OUT = {"PANELS": {}, "SEATS": {}, "BOXES": [], "CHAIRS": [], "LAMPS": [], "SPOTS": {}, "DOWNLIGHTS": [], "PROPS": {}, "COVES": [], "SHADES": [], "STRIPS": []}


def g3(m): return [round(v, 4) for v in (*m.translation, *m.to_3x3().transposed()[0], *m.to_3x3().transposed()[1], *m.to_3x3().transposed()[2])]   # origin, x, y, z axes
def collide(a, b, m=None, tag="solid"):
    """Collision box from corner a to b in the current frame."""
    m = sc.M() @ (m or Matrix.Identity(4)) @ T(*[(a[i] + b[i]) / 2 for i in range(3)])
    OUT["BOXES"].append([tag, [round(abs(b[i] - a[i]), 4) for i in range(3)], g3(m)])
def spot(name, m=None, **k): OUT["SPOTS"][name] = [g3(sc.M() @ (m or Matrix.Identity(4))), k]
def uvr(n): x, y, w, h = RECT[n]; return ((x + 1) / ATLAS, (y + 1) / ATLAS, (x + w - 1) / ATLAS, (y + h - 1) / ATLAS)
def pic(n, w, m, curl=0.0, mat="print"): x, y, pw, ph = RECT[n]; sc.decal(w, w * ph / pw, uvr(n), mat, m, curl)
props.setup(sc, uvr, pic, OUT, spot)

PSIZE = {**{k: (.86, .48375) for k in ("wall_wind", "wall_rwy", "wall_arr", "wall_dep", "wall_field", "wall_sys", "wall_cctv")}, "table": (2.0, 1.125), "ramp_map": (.92, .5175), "ramp_list": (.42, .56), "ramp_cctv": (.56, .35), "flow": (.92, .5175), "flow_wx": (.44, .33), "flow_field": (.56, .35), "sys_power": (.92, .5175), "sys_net": (.56, .35), "sys_log": (.56, .35), "big_air": (3.2, .9), 
         "voice_del": (.26, .325), "voice_gnd": (.26, .325), "voice_twr": (.26, .325), "voice_app": (.26, .325), "weather": (.645, .48375), "weather_app": (.44, .33), "atis": (.44, .3344), "lighting": (.56, .37625), "runway_config": (.44, .3344), "emergency": (.34, .255), "staffing": (.62, .4284)}
# The four working stations: every screen 0.45 mm per point and 468 mm high, sizes as in core/panel_registry.gd
def panel(id, m, border=0.016, depth=0.028, mat="plastic_black", housing=0.0, r=0.014):
    w, h = PSIZE[id]; OUT["PANELS"][id] = g3(sc.M() @ m)
    frame(sc, w, h, border, depth, mat, m, r=r, lip=0.005)
    if housing:   # free-standing monitor body behind the frame
        sc.rbox((w - 0.02, h - 0.02, housing), 0.02, mat, m @ T(0, 0, -depth - housing / 2 + 0.004), 0.012, 3)
        for i in range(9): sc.box((w * 0.5, 0.004, 0.003), "rubber", m @ T(0, h * 0.18 + i * 0.012, -depth - housing + 0.004), 0, tess=0)


# ================================================================== exterior
def exterior():
    sc.group = "ext"; TESS[0] = 1.4
    sh = 3.35; DR = 27.7; FB = 24.2        # half width of the shaft, foot of the drum, foot of the flare
    with sc.at(T(0, 0, 0)):
        sc.ring([(sh, FB + 1.0), (sh, FOOT)], ALL, "concrete")
        for i in range(8):   # corner fins
            a = math.radians(22.5 + 45 * i); R = sh / math.cos(math.radians(22.5)); c, s_ = math.cos(a), math.sin(a)
            beam(sc, (R * c, FOOT, R * s_), (R * c, FB + .8, R * s_), 0.34, 0.5, "concrete", (c, 0, s_), 0.05)
        for h in (0, 180):   # stair windows
            with sc.at(face(h)):
                sc.boxa((-0.62, -10, -sh - 0.05), (0.62, FB - .2, -sh + 0.2), "clad_dark", 0.02)
                for k in range(14): sc.boxa((-0.46, -9.4 + k * 2.3, -sh - 0.07), (0.46, -7.6 + k * 2.3, -sh), "slit", 0.01)
        for h in (90, 270):
            with sc.at(face(h)): sc.boxa((-0.05, -11, -sh - 0.09), (0.05, FB + .4, -sh), "steel", 0.01)     # lightning conductor / cable duct
        # flare and drum
        fl = [(7.52, DR)] + [(sh + (7.52 - sh) * (1 - math.sin(k / 10 * math.pi / 2)) ** 0.9, DR - 3.4 * k / 10) for k in range(1, 10)] + [(sh, FB)]
        sc.ring(fl, ALL, "clad")
        for h in ALL:        # radial ribs under the flare
            for tt in (-0.5, 0.5):
                with sc.at(face(h)):
                    for a, b in zip(fl, fl[1:]): beam(sc, (tt * a[0] * T225 * 1.0, a[1] - 0.02, -a[0]), (tt * b[0] * T225, b[1] - 0.02, -b[0]), 0.07, 0.16, "clad_dark", (0, 0, 1), 0.0)
        lower_drum(DR); lift_shaft()
        TESS[0] = 0.9
        sc.ring([(7.52, 47.30), (7.52, 45.1)], ALL, "clad"); sc.ring([(7.56, 45.34), (7.56, 45.1), (7.45, 45.05)], ALL, "clad_dark"); sc.ring([(7.52, 48.92), (7.52, 48.36)], ALL, "clad")
        sc.ring([(7.52, 47.30), (7.52, 48.36)][::-1], [135, 180, 225], "clad")
        for h in [270, 315, 0, 45, 90]:     # strip window reveal
            sc.ring([(7.30, 47.30), (7.60, 47.30), (7.60, 47.24), (7.52, 47.24)], [h], "clad_dark"); sc.ring([(7.52, 48.42), (7.60, 48.42), (7.60, 48.36), (7.30, 48.36)][::1], [h], "clad_dark")
            with sc.at(face(h)):
                for k in range(-2, 3): sc.boxa((k * 1.2 - 0.03, 47.28, -7.5), (k * 1.2 + 0.03, 48.38, -7.38), "clad_dark", 0.005)
        for y in (45.98, 46.62): sc.ring([(7.535, y + 0.02), (7.535, y - 0.02)], ALL, "clad_dark")
        # catwalk
        D0, D1, yd = 7.44, 8.78, CAB + DECK; TESS[0] = 0.5
        sc.ring([(D0, yd), (D1, yd)], ALL, "plate"); sc.ring([(D1 + .03, yd + .10), (D1 + .03, yd - .16), (D1 - .05, yd - .16), (7.5, yd - .13)], ALL, "steel_ext"); sc.ring([(D1, yd), (D1, yd + .10), (D1 + .03, yd + .10)], ALL, "steel_ext")
        for i in range(8):
            for off in (-0.25, 0.25):
                a = math.radians(45 * i); t = off * 5.0
                with sc.at(face(45 * i)): sc.prism([(-7.5, yd - .13), (-7.5, yd - .75), (-8.7, yd - .17), (-8.7, yd - .13)][::-1], 0.05, "steel_ext", T(t, 0, 0) @ RY(90) @ S(1, 1, 1) @ S(-1, 1, -1), 0.004)
        # sill wall of the cab, frame and cheeks
        sc.ring([(7.46, 50.70), (7.46, yd)], [h for h in ALL if h != 180], "clad"); sc.ring([(7.46, 50.70), (7.46, yd)], [180], "clad", None, -0.6); sc.ring([(7.46, 50.70), (7.46, yd)], [180], "clad", 0.6, None); sc.ring([(7.46, 50.0), (7.46, yd)], [180], "clad", -0.6, 0.6)
        for rng in ((None, -0.6), (0.6, None)): sc.ring([(GD, 50.76), (7.52, 50.72), (7.52, 50.64), (7.46, 50.64)], [180], "clad_dark", *rng)
        sc.ring([(GD, 50.76), (7.52, 50.72), (7.52, 50.64), (7.46, 50.64)], [h for h in ALL if h != 180], "clad_dark")
        # roof
        TESS[0] = 0.8
        RD = 9.35; y0 = 53.92
        sc.ring([(8.0, y0 - .04), (RD - .1, y0 + .10), (RD, y0 + .16), (RD, y0 + .52), (RD - .06, y0 + .58)][::-1], ALL, "clad_dark")
        sc.ring([(RD - .06, y0 + .58), (RD - .35, y0 + .58), (RD - .35, y0 + .44), (0.6, y0 + .74)][::-1], ALL, "roof")
        sc.ring([(RD + .012, y0 + .50), (RD + .012, y0 + .44)], ALL, "steel_ext")
        octa(sc, 0.62, y0 + .74, "roof")
        with sc.at(T(0, y0 + .5, 0)): props.roof(sc)
        # platform and steps outside the door
        TESS[0] = 0.4
        sc.boxa((-0.72, CAB - .05, 7.44), (0.72, CAB, 8.76), "plate", 0.004)
        for sx in (-1, 1):
            for k in range(1, 5): sc.boxa((sx * (0.72 + .26 * (k - 1)), CAB - .19 * k - .04, 7.50), (sx * (0.72 + .26 * k + .02), CAB - .19 * k, 8.72), "plate", 0.003)
            for z in (7.52, 8.70): beam(sc, (sx * .70, CAB - .10, z), (sx * 1.80, CAB - .90, z), 0.03, 0.2, "steel_ext")
        rails()


# windows of the floors below, the same places as PANES and WIN in tools/make_floors.py: face -> [(from, to)], heights
LOW_WIN = {39.25: (38.15, {270: [(-2.70, -1.62), (-1.18, 2.70)], 315: [(-2.70, 2.70)], 45: [(-2.70, 2.70)], 90: [(-2.70, 1.18), (1.62, 2.70)], 135: [(-2.5, 2.5)]}),
           35.05: (33.45, {270: [(-2.70, -1.62), (-1.18, 2.70)], 315: [(-2.70, 2.70)], 0: [(-2.70, 2.70)], 45: [(-2.70, 2.70)], 90: [(-2.70, 1.18), (1.62, 2.70)], 135: [(-2.5, 2.5)]}),
           30.75: (29.15, {270: [(-2.70, -1.62), (-1.18, 2.70)], 0: [(-2.70, 2.70)], 45: [(-2.70, 2.70)], 90: [(-2.70, 1.18), (1.62, 2.70)], 135: [(-2.5, 2.5)]})}

def lower_drum(foot):
    """Four floors under the radar room: cladding with three bands of windows, a dark joint at every floor."""
    D = 7.52; TESS[0] = 1.1; edges = [45.1] + [y for top, (low, _) in sorted(LOW_WIN.items(), reverse=True) for y in (top, low)] + [foot]
    for y1, y0 in zip(edges[::2], edges[1::2]): sc.ring([(D, y1), (D, y0)], ALL, "clad")
    for y1, (y0, faces) in LOW_WIN.items():
        for h in ALL:
            gaps = faces.get(h, []); x = None
            for t0, t1 in gaps: sc.ring([(D, y1), (D, y0)], [h], "clad", x, t0); x = t1
            sc.ring([(D, y1), (D, y0)], [h], "clad", x, None)
            with sc.at(face(h)):
                for t0, t1 in gaps:            # frame round the opening, back to the glass
                    for q0, q1 in (((t0 - .05, y1 - .012, 0), (t1 + .05, y1 + .06, 0)), ((t0 - .05, y0 - .06, 0), (t1 + .05, y0 + .012, 0)), ((t0 - .05, y0, 0), (t0 + .012, y1, 0)), ((t1 - .012, y0, 0), (t1 + .05, y1, 0))): sc.boxa((q0[0], q0[1], -D - .045), (q1[0], q1[1], -7.42), "clad_dark", .006, tess=0)
                    n = max(1, round((t1 - t0) / 1.2))
                    for k in range(1, n): x_ = t0 + (t1 - t0) * k / n; sc.boxa((x_ - .025, y0, -D - .02), (x_ + .025, y1, -7.42), "clad_dark", .005, tess=0)
        sc.ring([(D + .30, y1 + .16), (D + .30, y1 + .11), (D, y1 + .09)], ALL, "clad_dark"); sc.ring([(D, y1 + .20), (D + .30, y1 + .16)][::-1], ALL, "clad")          # sunshade
    for y in (41.0, 40.35, 36.72, 32.42, 28.12): sc.ring([(D + .015, y + .02), (D + .015, y - .02)], ALL, "clad_dark")
    sc.ring([(D + .04, foot + .24), (D + .04, foot), (D - .07, foot - .05)], ALL, "clad_dark")

def lift_shaft():
    """The lift runs beside the shaft in the south-west: a slim pier with a ladder of shadow joints, tied to the shaft every ten metres."""
    x0, x1, z0, z1 = -6.14, -4.16, 4.05, 6.02; TESS[0] = 1.4; top = 48.70
    IN = 27.5          # from here up the lift doors open into the building: the pier has no side towards the rooms
    sc.boxa((x0, FOOT, z0), (x1, IN, z1), "concrete", .06); sc.boxa((x0 - .05, top, z0 - .05), (x1 + .05, top + .16, z1 + .05), "clad_dark", .02)
    def sides(y0, y1, o, mat):
        for a, b in (((x0 - o, z0), (x0 - o, z1 + o)), ((x0 - o, z1 + o), (x1 + o, z1 + o)), ((x1 + o, z1 + o), (x1 + o, z0))): sc.quads([[(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])]], mat)
    sides(IN - .06, top, 0, "concrete"); y = FOOT + 3.5
    while y < top - 1:
        if y < IN: sc.boxa((x0 - .006, y - .025, z0 - .006), (x1 + .006, y + .025, z1 + .006), "clad_dark", 0)
        else: sides(y - .025, y + .025, .006, "clad_dark")
        y += 3.0
    for a, b in (((x0 - .03, FOOT + 3, 4.85), (x0 + .05, 27.1, 5.22)), ((-5.34, FOOT + 3, z1 - .05), (-4.97, 27.1, z1 + .03))): sc.boxa(a, b, "slit", .004)      # a strip of glass on the two outer sides
    sc.boxa((x0 - .35, FOOT, 4.40), (x0 + .02, FOOT + 2.9, 5.70), "clad_dark", .02); sc.boxa((x0 - .37, FOOT, 4.62), (x0 - .34, FOOT + 2.3, 5.48), "slit", .004)     # door at the foot
    for y in (-20.0, -10.0, 0.0, 10.0, 20.0): beam(sc, (-4.35, y, 4.25), (-2.1, y, 2.1), .9, .34, "concrete", bevel=.03); beam(sc, (-4.35, y + .20, 4.25), (-2.1, y + .20, 2.1), .98, .05, "clad_dark", bevel=.01)


def rails():
    """Handrail right round the catwalk: raised over the door platform on the south side."""
    yd = CAB + DECK; d = 8.72; hl = d * T225
    top = lambda x: yd + 1.10 + (0.95 if abs(x) < 0.72 else max(0.0, 0.95 * (1 - (abs(x) - 0.72) / 1.04)))
    for h in ALL:
        with sc.at(face(h)):
            xs = [-hl, -hl / 3, hl / 3, hl] if h != 180 else [-hl, -1.80, -0.72, 0.72, 1.80, hl]
            Y = (lambda x: top(x)) if h == 180 else (lambda x: yd + 1.10)
            for x in xs[:-1]:
                sc.rod((x, yd - .1 if h != 180 or abs(x) > 1 else CAB - .1, -d), (x, Y(x), -d), 0.021, "steel_ext", 10, tess=0)
            for a, b in zip(xs, xs[1:]):
                for k, o in enumerate((0, -.36, -.72)): sc.rod((a, Y(a) + o, -d), (b, Y(b) + o, -d), 0.024 if k == 0 else 0.013, "steel_ext", 10, tess=0)
    # collision: outer rail and inner wall
    for h in ALL:
        with sc.at(face(h)):
            collide((-3.75, yd - .3, -8.95), (3.75, yd + 2.6, -8.70), tag="glass")
            if h != 180: collide((-3.2, yd - 0.3, -7.46), (3.2, 50.75, -7.2)); collide((-3.55, 50.75, -7.62), (3.55, 53.9, -7.36), tag="glass")
            else:
                for a, b in ((-3.2, -.575), (.575, 3.2)): collide((a, yd - .3, -7.46), (b, 50.75, -7.2)); collide((a, 50.75, -7.62), (b, 53.9, -7.36), tag="glass")
                collide((-.575, yd - .3, -7.46), (.575, 50, -7.2)); collide((-.575, 52.12, -7.62), (.575, 53.9, -7.2), tag="glass")
                collide((-.72, yd - .2, -8.8), (.72, 50, -7.3))
                for sx in (-1, 1):   # ramp over the outside steps
                    L = math.hypot(1.14, 0.95); an = math.degrees(math.atan2(0.95, 1.14)); m = T(sx * (0.72 + 0.57), CAB - 0.475 + .010, -8.05) @ RZ(-sx * an) @ T(0, -0.1, 0)
                    collide((-L / 2 - .02, -0.1, -0.75), (L / 2 + .02, 0.1, 0.75), m)
            collide((-3.9, yd - .2, -8.9), (3.9, yd, -7.3))


# ================================================================== shell of the cab
def cab():
    sc.group = "cab"; TESS[0] = 0.2; sc.push(T(0, CAB, 0))
    cabin.floor(sc, HOLE)
    # the floor to stand on: the octagon in four convex pieces around the stair opening
    R8 = 7.36 / math.cos(math.radians(22.5)); octo = [(R8 * math.cos(math.radians(22.5 + 45 * i)), R8 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    def clip(poly, ax, lim, keep_less):
        out = []
        for a, b in zip(poly, poly[1:] + poly[:1]):
            ia, ib = ((a[ax] <= lim) == keep_less, (b[ax] <= lim) == keep_less)
            if ia: out.append(a)
            if ia != ib: t = (lim - a[ax]) / (b[ax] - a[ax]); out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        return out
    mid = clip(clip(octo, 1, SZ0, False), 1, SZ1, True)
    OUT["HULLS"] = [[[round(x, 4), CAB + y, round(z, 4)] for x, z in q for y in (0, -.3)] for q in (clip(octo, 1, SZ0, True), clip(octo, 1, SZ1, False), clip(mid, 0, HOLE[0], True), clip(mid, 0, XT, False))]
    # wall below the sill, skirting, sill
    nd = [h for h in ALL if h != 180]
    for f, rng in ((nd, (None, None)), ([180], (None, -0.575)), ([180], (0.575, None))):
        sc.ring([(AP, 0), (AP, SILL - .03)], f, "plaster", *rng)
        sc.ring([(AP - .012, 0.0), (AP - .012, 0.10), (AP, 0.105)], f, "rubber", *rng)
        sc.ring([(AP - .03, SILL - .035), (AP - .035, SILL - .03), (AP - .035, SILL - .005), (AP - .03, SILL), (GD, SILL), (GD + .03, SILL + .005)], f, "alu", *rng)
        sc.ring([(AP, SILL - .035), (AP - .03, SILL - .035)][::-1], f, "alu", *rng)
    # window frames: posts on the corners, thin butt joints in the panes, head frame
    for i in range(8):
        a = math.radians(22.5 + 45 * i); c, s_ = math.cos(a), math.sin(a); k = 1 / math.cos(math.radians(22.5)); p = lambda d, y: (d * k * c, y, d * k * s_)
        beam(sc, p(gd(.72) - .015, .72), p(gd(3.95) - .015, 3.95), 0.10, 0.11, "metal_dark", (c, 0, s_), 0.012)
        beam(sc, p(gd(.72) + .075, .72), p(gd(3.95) + .075, 3.95), 0.13, 0.05, "alu", (c, 0, s_), 0.008)
    cabin.columns(sc, gd); cabin.sill(sc, gd)
    for h in ALL:
        with sc.at(face(h)):
            y0 = 2.16 if h == 180 else SILL
            beam(sc, (0, y0, -gd(y0)), (0, HEAD, -gd(HEAD)), 0.014, 0.022, "rubber", (0, 0, 1), 0.002)
    sc.ring([(gd(HEAD) + .10, HEAD - .02), (gd(HEAD) - .10, HEAD - .02), (gd(HEAD) - .10, HEAD + .12)], ALL, "metal_dark")
    # roller blind cassettes and a dark pelmet up to the ceiling
    sc.ring([(7.78, 3.86), (7.78, 3.66), (7.62, 3.66), (7.62, 3.86)], ALL, "metal_dark"); sc.ring([(7.62, 3.60), (7.62, 3.90)], ALL, "metal_dark"); sc.ring([(7.64, 3.60), (7.62, 3.60)], ALL, "metal_dark")
    # door portal in the south glazing
    with sc.at(face(180)):
        yt = 2.12
        for sx in (-1, 1):
            zb, zt = -(gd(yt) + .06), -7.2005      # half a millimetre behind the plaster beside it
            sc.prism([(zt, 0), (zt, yt + .06), (zb, yt + .06), (-(gd(SILL) + .20), SILL), (-7.47, SILL), (-7.47, 0)], 0.055, "metal_dark", T(sx * .575, 0, 0) @ RY(-90) @ S(1, 1, 1), 0.004)
        sc.boxa((-.60, yt, -(gd(yt) + .07)), (.60, yt + .06, -7.19), "metal_dark", 0.004)
        sc.boxa((-.55, -.02, -7.48), (.55, .012, -7.18), "steel", 0.004)
        spot("door", T(0.50, 0.014, -7.30), w=1.0, h=yt - .02)
        pic("doorsign", 0.13, T(.74, 0.98, -7.30) @ RX(-15)); sc.box((.34, .16, .045), "plastic_white", T(0, 2.40, -gd(2.40) + .07) @ RX(0), 0.006); pic("exit", 0.31, T(0, 2.40, -gd(2.40) + .0945), mat="print_glow")
    # ceiling
    interior.ceiling_stub = None      # ceiling, deck, furniture: tools/make_interior.py
    # stair well: frame of the opening (the boards below it: radar()), high wall with the boards, glass balustrade
    for z in (SZ0, SZ1): sc.boxa((HOLE[0] - .025, -.006, z - .025), (XT + .025, .014, z + .025), "brass", 0.004)
    sc.boxa((HOLE[0] - .025, -.006, SZ0), (HOLE[0] + .025, .014, SZ1), "brass", 0.004)
    # the edge of the top step: a metal nosing as wide as a foot is thick, with two strips of rubber
    sc.boxa((XT - .012, -.006, SZ0 + .026), (XT + .085, .010, SZ1 - .026), "alu", .003); sc.boxa((XT - .012, -.055, SZ0 + .004), (XT - .001, .006, SZ1 - .004), "alu", .002)
    for x in (.016, .050): sc.boxa((XT + x, .009, SZ0 + .05), (XT + x + .022, .0125, SZ1 - .05), "rubber", .001)
    W0 = -1.62; W1 = cabin.wall(sc, SZ0, HOLE[0], XT, None)      # oak wall with the name, clocks, boards and shelves
    sc.boxa((W0, 0, SZ0 - .005), (W0 + .10, 1.02, SZ1 + .05), "plaster", 0.006); sc.boxa((W0 - .01, 1.02, SZ0 - .0), (W0 + .115, 1.045, SZ1 + .06), "oak", 0.004); collide((W0, -.3, SZ0), (W0 + .07, 1.1, SZ1 + .05))
    props.balustrade(sc, [(W1, 0, SZ0 - .05), (XT - .03, 0, SZ0 - .05)]); collide((W1, -.3, SZ0 - .09), (XT, 1.1, SZ0 - .01))
    props.balustrade(sc, [(XT - .03, 0, SZ1 + .05), (1.66, 0, SZ1 + .05)]); collide((W0, -.3, SZ1 + .01), (XT, 1.1, SZ1 + .09)); cabin.coat_wall(sc, SZ1 + .03, W0); cabin.fire_point(sc)
    consoles()
    furniture()
    interior.build(sc, globals())
    sc.pop()


TS = {"DEL": -.80, "GND": -1.60, "TWR": 1.10}                # middle of each row of screens and of its chair, sideways along the desk
SL = 26.0; YL = 0.68; DF = 6.15; DS = 6.40; SLEN = 0.62       # console: slope angle, ledge height, front edge, start of slope
def slope(t, s): return T(t, YL + s * math.sin(math.radians(SL)), -(DS + s * math.cos(math.radians(SL)))) @ RX(-(90 - SL))      # point on the sloped face, +Z out of it

def consoles():
    """The desks between the stations: weather and strips on the north-west side, runway lights, alarms and a free seat on the north-east side."""
    de = DS + SLEN * math.cos(math.radians(SL)); ye = YL + SLEN * math.sin(math.radians(SL)); mid = SLEN / 2
    cabin.low_cabinets(sc); cabin.radio_feet(sc); TESS[0] = 0.13
    top = [(DF, YL - .022), (DF, YL - .006), (DF + .006, YL), (DS - .004, YL), (DS + .004, YL + .003), (de - .004, ye - .002), (de + .004, ye), (7.07, ye), (7.075, ye - .005), (7.075, ye - .05)]
    for h, r in ((315, cabin.SPAN[315]), (45, cabin.SPAN[45])):
        sc.ring(top, [h], "laminate", *r); lo, hi = r
        sc.ring([(7.075, ye - .05), (7.075, .60), (6.55, .60), (DF + .02, YL - .022)], [h], "metal_dark", *r)      # what is under the top: tools/make_cab.py
        with sc.at(face(h)):
            collide((lo, -.2, -7.2), (hi, ye, -(de + .01))); collide((lo, -.2, -7.2), (hi, YL, -DF)); collide((lo, 0, -.25), (hi, SLEN, -.008), slope(0, 0))
            for t in (lo - .012, hi + .012): sc.prism([(-DF, .04), (-DF, YL), (-DS, YL), (-de, ye), (-7.07, ye), (-7.07, .04)][::-1], .03, "walnut", T(t, 0, 0) @ RY(90) @ S(-1, 1, -1), .004)
    with sc.at(face(0)):
        props.snake_plant(sc, T(-2.72, .735, -6.93), .52, 7)
    with sc.at(face(315)):
        cabin.fascia(sc, slope, .64, 1.16, .045, .585)
        panel("atis", slope(.90, mid + .015) @ T(0, 0, .006), .010, .02); props.strip_printer(sc, T(1.80, YL - .002, -(DF + .34))); cabin.barograph(sc, slope(1.40, .30) @ RX(64) @ T(0, .001, 0) @ RX(26))
        props.headset(sc, T(.80, YL, -(DF + .13)) @ RY(-25)); props.pad(sc, T(1.16, YL, -(DF + .125)) @ RY(5), "freqs", .14); props.pen(sc, T(1.28, YL, -(DF + .12)) @ RY(80)); props.stripstack(sc, T(1.72, ye, -7.01), 7); props.desk_lamp(sc, T(1.95, ye, -7.03), 25)
    with sc.at(face(45)):
        cabin.fascia(sc, slope, -2.315, -.445, .045, .585)
        for id, t in (("lighting", -1.89), ("emergency", -1.41), ("runway_config", -.70)): panel(id, slope(t, mid + .015) @ T(0, 0, .006), .010, .02, "red" if id == "emergency" else "plastic_black")
        props.crash_phone(sc, slope(-1.10, mid) @ RX(90)); pic("crash", .16, slope(-1.10, .085) @ T(0, 0, .0065)); spot("crash_phone", slope(-1.10, mid) @ T(0, 0, .05))
        pic("n_SPR", .15, slope(.81, .06) @ T(0, 0, .002)); props.desk_lamp(sc, T(.275, ye, -7.03), 0); props.desk_lamp(sc, T(2.1, ye, -7.03), -20)
        props.laptop(sc, T(.62, YL, -(DF + .14))); props.pad(sc, T(1.05, YL, -(DF + .13)) @ RY(-8), "paper", .19); props.mug(sc, T(1.62, YL, -(DF + .12)), "plastic_black", 60); props.headset(sc, T(1.40, YL, -(DF + .14)) @ RY(-15)); props.books(sc, T(1.2, ye - .001, -7.0), 4)
    for p, h, t, d in (("DEL", 315, TS["DEL"], 5.42), ("GND", 0, TS["GND"], 5.42), ("TWR", 0, TS["TWR"], 5.42)):
        with sc.at(face(h)):
            OUT["SEATS"][p] = {"stand": g3(sc.M() @ T(t, 1.68, -(d - .06)) @ RY(-13) @ RX(-27)), "sit": g3(sc.M() @ T(t, 1.46, -(d + .06)) @ RY(-15) @ RX(-25)), "out": g3(sc.M() @ T(t, 1.46, -(d + .10)) @ RX(-13))}        # both glasses and the metal under the radio whole in one look, the runways above them; out = straight ahead out of the window
            OUT["CHAIRS"].append([p, g3(sc.M() @ T(t + .78, 0, -(d - .55)) @ RY({"DEL": 40, "GND": 28, "TWR": -24}[p])), g3(sc.M() @ T(t, 0, -(d + .06)))])
    with sc.at(face(45)): OUT["CHAIRS"].append(["SPARE", g3(T(0, CAB, 0) @ face(45) @ T(.75, 0, -5.35) @ RY(-16)), g3(T(0, CAB, 0) @ face(45) @ T(.75, 0, -5.55))]); OUT["SEATS"]["SPARE"] = {"stand": g3(sc.M() @ T(.65, 1.68, -5.42) @ RX(-7)), "sit": g3(sc.M() @ T(.65, 1.46, -5.5) @ RX(-7))}


def furniture():
    TESS[0] = 0.16
    # low cabinets under the west and east windows
    for h, t0, t1 in ((270, -2.45, -.42), (90, .50, 2.45)):
        with sc.at(face(h)):
            sc.boxa((t0, .08, -7.2), (t1, .70, -6.72), "metal_dark", .004); sc.boxa((t0 - .01, .70, -7.2), (t1 + .01, .735, -6.69), "oak", .004); sc.boxa((t0 + .02, 0, -7.19), (t1 - .02, .08, -6.77), "rubber", 0); collide((t0, -.2, -7.2), (t1, .735, -6.7))
            n = 6 if t1 - t0 > 3 else 3; w = (t1 - t0) / n
            for i in range(n):
                sc.boxa((t0 + i * w + .004, .10, -6.72), (t0 + (i + 1) * w - .004, .69, -6.702), "oak_mid", .003); hx = t0 + (i + (1 if i % 2 == 0 else 0)) * w + (-.05 if i % 2 == 0 else .05)
                sc.rod((hx, .50, -6.688), (hx, .62, -6.688), .005, "brass", 8)
    with sc.at(face(270)):
        props.shade_lamp(sc, T(-2.22, .735, -6.95), .36, .12, 2.4, False); props.printer(sc, T(-1.36, .735, -6.96)); props.books(sc, T(-.82, .735, -6.98), 6)
    with sc.at(face(90)):
        props.binocase(sc, T(.72, .735, -6.93) @ RY(14)); props.radio(sc, T(1.14, .735, -6.98)); props.photo_stand(sc, T(.94, .735, -7.02) @ RY(-12), "photo", .17); props.snake_plant(sc, T(2.28, .735, -6.96), .7, 5)
    spot("binoculars", face(0) @ T(2.68, .736, -6.86) @ RY(70))
    # kitchenette on the south-east side
    with sc.at(face(135)):
        t0, t1 = -2.40, 2.55
        sc.boxa((t0, .08, -7.2), (t1, .86, -6.62), "metal_dark", .004); sc.boxa((t0 + .02, 0, -7.19), (t1 - .02, .08, -6.68), "rubber", 0); collide((t0, -.2, -7.2), (t1, .90, -6.6))
        bx0, bx1 = .55, 1.0
        for a, b in (((t0 - .01, .86, -7.2), (bx0, .90, -6.59)), ((bx1, .86, -7.2), (t1 + .01, .90, -6.59)), ((bx0, .86, -7.2), (bx1, .90, -7.05)), ((bx0, .86, -6.72), (bx1, .90, -6.59))): sc.boxa(a, b, "oak", .003)
        props.sink(sc, bx0, bx1, .90, -7.05, -6.72)
        w = (t1 - t0) / 8
        for i in range(8):
            if i == 1: props.fridge(sc, t0 + i * w + .004, t0 + (i + 1) * w - .004, -6.62); continue
            sc.boxa((t0 + i * w + .004, .10, -6.62), (t0 + (i + 1) * w - .004, .85, -6.602), "cabinet_green", .003); hx = t0 + (i + (1 if i % 2 == 0 else 0)) * w + (-.05 if i % 2 == 0 else .05); sc.rod((hx, .66, -6.588), (hx, .78, -6.588), .005, "brass", 8)
        props.coffee_machine(sc, T(-.62, .90, -6.93)); spot("coffee", T(-.62, 1.08, -6.80)); props.kettle(sc, T(1.55, .90, -6.95)); props.microwave(sc, T(-1.75, .90, -6.94))
        for i, (x, z, m) in enumerate(((-.12, -6.93, "plastic_white"), (.02, -6.98, "marker_blue"), (.13, -6.90, "plastic_white"))): props.mug(sc, T(x, .90, z), m, 40 + i * 80)
        props.snake_plant(sc, T(-2.18, .90, -6.98), .6, 7); props.towel(sc, T(1.27, .90, -7.05)); props.jar(sc, T(-1.05, .90, -7.0)); props.jar(sc, T(-.95, .90, -7.06), .8)
        pic("fridge_note", .16, T(t0 + 1.5 * w, .62, -6.597) @ RZ(-4), .006)
    # south-west corner: coats, bins, extinguisher
    with sc.at(face(225)):
        props.bag(sc, T(.72, 0, -6.86))
        props.coat_stand(sc, T(1.12, 0, -6.62) @ RY(25)); collide((1.0, -.2, -6.74), (1.24, 1.7, -6.50)); props.shade_lamp(sc, T(-2.55, 0, -6.70), 1.50, .19, 5.0); collide((-2.68, -.2, -6.83), (-2.42, 1.3, -6.57))
        props.rug(sc, T(-.75, 0, -5.55), 2.5, 1.35); props.side_table(sc, T(.40, 0, -6.72)); collide((.22, -.2, -6.90), (.58, .46, -6.54)); props.mug(sc, T(.32, .46, -6.62), "plastic_white", 130); props.pad(sc, T(.46, .46, -6.77) @ RY(24), "notam", .19)
    props.extinguisher(sc, T(-.92, 0, 6.98)); pic("extsign", .10, T(-.92, .64, 7.186) @ RY(180)); props.bin(sc, T(2.05, 0, 6.42)); props.bin(sc, T(2.42, 0, 6.42), "marker_blue"); collide((1.85, -.2, 6.25), (2.6, .5, 6.6))
    # light gun reel over the tower position
    REEL = 3.522
    with sc.at(T(2.55, REEL, -4.55)):
        sc.cyl(.075, .05, "metal_dark", T(0, -.026, 0), 28, .006); sc.cyl(.10, .055, "metal_light", T(0, -.10, 0) @ RZ(90), 32, .012); sc.boxa((-.012, -.10, -.05), (.012, -.03, .05), "metal_dark", .003); spot("gun_reel", T(0, -.20, 0)); spot("light_gun", T(0, 1.98 - REEL, 0))
    props.dimmer(sc, T(cabin.W1 + .012, 1.25, SZ0 - .06) @ RY(90)); spot("dimmer", T(cabin.W1 + .030, 1.25, SZ0 - .06) @ RY(90))
    props.exit_box(sc, T(XT + .1, 2.86, 3.48) @ RY(-90), REEL - 2.86)


# ================================================================== radar room and stair
def stair_y(i): return -RISE * i
def radar():
    sc.group = "radar"; TESS[0] = 0.2
    with sc.at(T(0, CAB, 0)):     # the flight, measured down from the cab floor
        xs = []
        for i in range(1, 25):
            if i <= 11: x1 = XT - TREAD * (i - 1); x0 = x1 - TREAD
            elif i == 12: x1 = XT - TREAD * 11; x0 = x1 - 1.0
            else: x1 = XT - TREAD * 11 - 1.0 - TREAD * (i - 13); x0 = x1 - TREAD
            y = stair_y(i); xs.append((x0, x1, y))
            sc.boxa((x0 - .0, y - .035, SZ0 + .01), (x1 + .0, y, SZ1 - .01), "carpet", .002); sc.boxa((x0 - .018, y - .0355, SZ0 + .0095), (x0 + .03, y + .003, SZ1 - .0095), "rubber", .003); sc.boxa((x1 - .02, y, SZ0 + .01), (x1, y + RISE - .03, SZ1 - .01), "metal_dark", .0)
            sc.boxa((x0 + .001, y + .0035, SZ0 + .1), (x0 + .012, y + .0045, SZ1 - .1), "glowstrip", 0)
        # smooth walking ramps under the feet: upper flight, landing, lower flight
        def ramp(xa, ya, xb, yb):
            L = math.hypot(xa - xb, ya - yb); an = math.degrees(math.atan2(ya - yb, xa - xb)); collide((-L / 2 - .02, -.2, -.60), (L / 2 + .02, 0, .60), T((xa + xb) / 2, (ya + yb) / 2, (SZ0 + SZ1) / 2) @ RZ(an))
        xl1 = XT - TREAD * 11; ramp(XT, .012, xl1, stair_y(12) + .004); collide((xl1 - 1.0, stair_y(12) - .3, SZ0), (xl1, stair_y(12), SZ1)); ramp(xl1 - 1.0, stair_y(12) + .010, xl1 - 1.0 - TREAD * 12 - .24, -4.5)
        # handrails on both sides
        for z in (SZ0 + .07, SZ1 - .07):
            pts = [(XT - .1, .92, z), (xl1 + .05, stair_y(12) + 1.0, z), (xl1 - .95, stair_y(12) + .98, z), (xl1 - 1 - TREAD * 12, stair_y(24) + .95, z), (xl1 - 1.3 - TREAD * 12, stair_y(24) + .95, z)]
            sc.tube(smooth(pts, 1), .019, "oak", seg=14, tess=.25)
            for a, b in zip(pts, pts[1:]):
                for f in ((.3, .8) if abs(a[0] - b[0]) > 1.5 else (.5,)): p = [a[i] + (b[i] - a[i]) * f for i in range(3)]; w = SZ0 if z < 3.5 else SZ1; sc.tube([(p[0], p[1] - .02, p[2]), (p[0], p[1] - .06, p[2]), (p[0], p[1] - .07, w)], .007, "steel", seg=8, tess=0)
        # The slab between the ceiling below and this floor: solid boards on all four sides, 2 mm proud of the walls below and 2 cm over their joint. West of the opening the soffit
        # climbs from the ceiling to the slab over the heads of those who go down, and the sides go with it.
        y0 = RCEIL + RAD - CAB; xw = -3.05
        for z in (SZ0 - .013, SZ1 + .013): sc.prism([(xw - .04, y0 - .02), (XT + .03, y0 - .02), (XT + .03, -.003), (HOLE[0] - .04, -.003), (HOLE[0] - .04, -.37), (xw - .04, y0 + .02)], .030, "plaster", T(0, 0, z), .002)
        sc.boxa((XT - .002, y0 - .02, SZ0 - .02), (XT + .03, -.003, SZ1 + .02), "plaster", .002)
        sc.prism([(xw - .04, y0 - .012), (xw, y0 - .012), (HOLE[0], -.412), (HOLE[0], -.003), (HOLE[0] - .04, -.003), (HOLE[0] - .04, -.36), (xw - .04, y0 + .03)], SZ1 - SZ0 + .02, "plaster", T(0, 0, (SZ0 + SZ1) / 2), .002)
    sc.push(T(0, RAD, 0))
    octa(sc, 7.05, 0, "carpet"); collide((-7.4, -.3, -7.4), (7.4, 0, 7.4))
    octa(sc, 7.05, RCEIL, "ceiling_dark", False, (-3.05, SZ0, XT, SZ1), tess=.3)
    WY0, WY1 = 1.84, 2.82; wf = [270, 315, 0, 45, 90]
    sc.ring([(RAP, 0), (RAP, WY0)], wf, "wall_blue"); sc.ring([(RAP, WY1), (RAP, RCEIL)], wf, "plaster_dark"); sc.ring([(RAP, 0), (RAP, RCEIL)], [135], "wall_blue"); sc.ring([(RAP, 0), (RAP, RCEIL)], [225], "wall_blue", 1.22, None); sc.ring([(RAP - .014, 0), (RAP - .014, .10), (RAP, .105)], [h for h in ALL if h != 225], "rubber"); sc.ring([(RAP - .014, 0), (RAP - .014, .10), (RAP, .105)], [225], "rubber", 1.22, None)
    sc.ring([(RAP - .02, WY0 - .03), (RAP - .02, WY0), (7.40, WY0)], wf, "oak"); sc.ring([(7.40, WY1), (RAP, WY1)], wf, "plaster_dark")
    for h in wf:
        with sc.at(face(h)):
            for k in range(-2, 3): sc.boxa((k * 1.2 - .02, WY0, -7.36), (k * 1.2 + .02, WY1, -7.30), "metal_dark", .003)
            for k in range(-2, 3): sc.boxa((k * 1.16 - .56, .22, -7.0), (k * 1.16 + .56, WY0 - .10, -6.965), "fabric_dark", .008) if h != 0 or True else None
    for h in ALL:            # the slanting wall in the south-west ends at the partition: behind it runs the lift
        with sc.at(face(h)): collide((-3.1 if h != 225 else 1.25, -.2, -7.4), (3.1, RCEIL, -6.96))
    for h in (225, 270, 315, 0, 45, 90, 135):        # light cove: a lip that hides an LED strip washing the wall and the ceiling edge
        with sc.at(face(h)):
            sc.boxa((-2.76, RCEIL - .13, -6.80), (2.76, RCEIL - .002, -6.782), "alu", .003); sc.boxa((-2.76, RCEIL - .13, -6.86), (2.76, RCEIL - .118, -6.80), "alu", .002)
            sc.boxa((-2.70, RCEIL - .117, -6.846), (2.70, RCEIL - .110, -6.812), "cove", 0); m = sc.M(); OUT["COVES"].append([list(m @ Vector((0, RCEIL - .095, -6.83))), list(m.to_3x3() @ Vector((1, 0, 0))), list((m.to_3x3() @ Vector((0, .15, -1))).normalized())])
    # south partition behind the stair, and the wall under the flight
    # (the equipment room of systems/room/ lies behind it: its door is at x 3.97 to 4.93, see CUTS in systems/room/places.gd)
    LA, LB, LT = -5.61, -4.69, 2.10         # the opening of the lift (floors/lift.gd, tools/make_floors.py)
    for xa, xb, ya, yb in ((-6.3, LA, 0, RCEIL), (LB, 2.95, 0, RCEIL), (LA, LB, LT, RCEIL)): sc.quads([[(xb, ya, SZ1), (xa, ya, SZ1), (xa, yb, SZ1), (xb, yb, SZ1)]], "plaster_dark"); collide((xa - (.1 if xa < -6 else 0), ya - (.2 if ya == 0 else 0), SZ1), (xb, 4.45, SZ1 + .1))
    xl1 = XT - TREAD * 11; x_b = xl1 - 1.0 - TREAD * 12; off = .30
    line = [(x_b - .02, .0), (3.97, 0), (3.97, 2.12), (4.93, 2.12), (4.93, 0), (6.3, 0), (6.3, RCEIL), (XT - TREAD * (4.5 - RCEIL - off) / RISE, RCEIL), (xl1, 4.5 + stair_y(12) + off), (xl1 - 1.0, 4.5 + stair_y(12) + off), (x_b - .02, .18 + off)]
    sc.prism(line, .06, "plaster_dark", T(0, 0, SZ0 - .03), .004); collide((xl1 - 1.0, -.2, SZ0 - .06), (3.97, 4.45, SZ0)); collide((4.93, -.2, SZ0 - .06), (6.4, 4.45, SZ0)); collide((3.97, 2.12, SZ0 - .06), (4.93, 4.45, SZ0)); collide((x_b, -.2, SZ0 - .06), (xl1 - 1.0, 2.9, SZ0))
    for a, b in ((x_b, 3.90), (5.0, 6.2)): sc.boxa((a, 0, SZ0 - .075), (b, .10, SZ0 - .058), "rubber", .003)
    # a shut door for that opening: tower.gd shows it only while systems/room/ is not there with the real one
    sc.group = "dyn_plantdoor"; zf = SZ0 - .06
    for a, b, y0, y1 in ((3.975, 4.025, 0, 2.115), (4.875, 4.925, 0, 2.115), (4.025, 4.875, 2.065, 2.115)): sc.boxa((a, y0, zf - .012), (b, y1, SZ0), "metal_dark", .004, tess=.3)
    sc.boxa((4.028, .008, zf + .004), (4.872, 2.062, zf + .046), "cabinet", .003, tess=.2); sc.boxa((4.05, .03, zf + .002), (4.85, .26, zf + .005), "steel", .001, tess=.2)
    sc.boxa((4.075, .96, zf - .002), (4.120, 1.16, zf + .005), "steel", .002); sc.rod((4.098, 1.06, zf + .004), (4.098, 1.06, zf - .050), .009, "steel", 14); sc.rod((4.092, 1.06, zf - .046), (4.215, 1.06, zf - .046), .009, "steel", 14)
    sc.group = "radar"
    dl = [(-3.0, -1.5), (0, -1.5), (3.0, -1.5), (-4.2, 1.5), (-1.2, 1.5), (1.8, 1.5), (4.6, 1.2), (-1.8, -4.5), (1.8, -4.5)]
    for x, z in dl: props.downlight(sc, x, RCEIL, z); OUT["DOWNLIGHTS"].append([x, RAD + RCEIL - .02, z, 58])
    for x, z in ((-.4, 0.3), (5.2, -.6)): props.diffuser(sc, x, RCEIL, z)
    radar_console(); radar_furniture()
    sc.pop()


def radar_console():
    """Approach has a curved desk of its own (tools/make_station_desk.py). Beside it stands a narrow cabinet with the weather."""
    TESS[0] = .14; 
    with sc.at(T(1.90, 0, -5.25) @ RY(-72)):
        w, d = .56, .46; sc.boxa((-w / 2 + .01, .06, -d / 2), (w / 2 - .01, .70, d / 2 - .02), "metal_dark", .003); sc.boxa((-w / 2 + .03, 0, -d / 2 + .02), (w / 2 - .03, .06, d / 2 - .06), "rubber", 0, tess=0); sc.boxa((-w / 2, .70, -d / 2), (w / 2, .73, d / 2), "oak", .005)
        for y0, y1 in ((.075, .38), (.385, .69)): interior.slat(sc, (w - .03, y1 - y0, .018), "oak", T(0, (y0 + y1) / 2, d / 2 - .010), .003, tess=.15); sc.rod((-.07, y1 - .04, d / 2 + .022), (.07, y1 - .04, d / 2 + .022), .005, "brass", 10, tess=0)
        sc.prism([(-d / 2, .73), (-d / 2, 1.13), (-d / 2 + .06, 1.13), (.06, .73)], w - .02, "metal_dark", RY(90) @ S(-1, 1, -1) @ S(1, 1, 1), .006); a = math.degrees(math.atan2(.06 + d / 2 - .06, .40)); m = T(0, .93, (.06 - d / 2 + .06) / 2) @ RX(-a)
        panel("weather_app", m @ T(0, 0, .009), .012, .02); sc.prism([(.050, .73), (.050, .80), (.180, .745), (.180, .73)][::-1], .41, "metal_dark", RY(90) @ S(-1, 1, -1), .003); collide((-w / 2, -.2, -d / 2), (w / 2, .73, d / 2)); collide((-w / 2, .73, -d / 2), (w / 2, 1.13, -.19))
    OUT["SEATS"]["APP"] = {"stand": g3(sc.M() @ T(0, 1.68, -4.45) @ RY(-14) @ RX(-28)), "sit": g3(sc.M() @ T(0, 1.32, -4.70) @ RY(-15) @ RX(-20)), "out": g3(sc.M() @ T(0, 1.32, -4.76) @ RX(-10))}
    OUT["CHAIRS"].append(["APP", g3(sc.M() @ T(.85, 0, -4.05) @ RY(-35)), g3(sc.M() @ T(0, 0, -4.70))])


def radar_furniture():
    TESS[0] = 0.18
    with sc.at(face(90)):      # equipment racks
        for i in range(4): props.rack(sc, T(-1.35 + i * .62, 0, -6.55), i)
        collide((-1.7, -.2, -6.97), (.85, 2.0, -6.1))
    with sc.at(face(270)):     # lockers and a small table
        for i in range(5): props.locker(sc, T(-1.9 + i * .38, 0, -6.72), i)
        collide((-2.1, -.2, -6.97), (-.2, 1.85, -6.45)); props.water_cooler(sc, T(.45, 0, -6.68)); collide((.25, -.2, -6.95), (.65, 1.3, -6.45))
    sc.cyl(.42, .03, "oak", T(-4.1, .73, .3), 48, .006, tess=.12); sc.cyl(.035, .70, "metal_dark", T(-4.1, .37, .3), 20); sc.cyl(.24, .02, "metal_dark", T(-4.1, .012, .3), 36, .006); collide((-4.4, -.2, 0), (-3.8, .74, .6)); props.mug(sc, T(-4.22, .745, .2), "marker_blue", 10); props.pad(sc, T(-3.98, .745, .38) @ RY(30), "notam", .2)
    OUT["CHAIRS"].append(["SPARE2", g3(sc.M() @ T(-4.95, 0, .55) @ RY(-70)), g3(sc.M() @ T(-4.95, 0, .55) @ RY(-70))]); OUT["CHAIRS"].append(["SPARE3", g3(sc.M() @ T(-3.4, 0, -.35) @ RY(140)), g3(sc.M() @ T(-3.4, 0, -.35) @ RY(140))])
    props.shade_lamp(sc, T(-5.35, 0, -.75), 1.50, .19, 5.0); collide((-5.48, -.2, -.88), (-5.22, 1.3, -.62)); props.rug(sc, T(-4.2, 0, .2) @ RY(8), 2.6, 1.9)
    with sc.at(T(1.35, 0, .55) @ RY(-14)):         # planning table: the airport under glass
        for x in (-.82, .82): sc.box((.07, .84, .74), "metal_dark", T(x, .42, 0), .006); sc.box((.10, .03, .84), "rubber", T(x, .015, 0), .004)
        sc.box((1.58, .10, .04), "metal_dark", T(0, .30, 0), .004); sc.box((1.98, .045, 1.24), "oak", T(0, .865, 0), .012, 3)
        sc.box((1.62, .006, 1.10), "rubber", T(0, .8895, 0), .002); pic("diagram", 1.56, T(0, .8935, 0) @ RX(-90), mat="print_gloss")
        props.pad(sc, T(-.72, .896, .30) @ RY(18), "notam", .20); props.pen(sc, T(-.56, .897, .34) @ RY(60)); props.mug(sc, T(.80, .888, -.36), "marker_blue", 40); props.stripstack(sc, T(.78, .888, .38), 5); props.pad(sc, T(.52, .896, .40) @ RY(-9), "wx", .19)
        collide((-1.0, -.2, -.63), (1.0, .89, .63))
    with sc.at(T(0, 0, SZ0 - .06) @ RY(180)):      # long wall behind the controller; local x runs west
        frame(sc, 1.50, 1.00, .03, .03, "metal_dark", T(-2.84, 1.55, .012), .004); pic("diagram", 1.50, T(-2.84, 1.55, .014)); frame(sc, .90, .60, .035, .03, "oak", T(-5.68, 1.62, .012), .004); pic("photo", .90, T(-5.68, 1.62, .013), mat="print_gloss")
        frame(sc, 1.20, .80, .03, .03, "alu", T(-1.42, 1.55, .010), .004); sc.box((1.20, .80, .01), "cork", T(-1.42, 1.55, .004), 0)
        for n, w, x, y, r in (("roster", .30, -1.12, 1.74, 1), ("freqs", .20, -1.78, 1.68, -2), ("lightgun", .26, -1.50, 1.74, 1), ("wx", .20, -1.50, 1.40, -2), ("paper", .20, -1.16, 1.36, 2), ("stick_g", .08, -1.76, 1.32, 5), ("stick_b", .08, -1.30, 1.55, -5)): pic(n, w, T(x, y, .011) @ RZ(r), .008); props.pin(sc, T(x, y + w * RECT[n][3] / RECT[n][2] / 2 - .012, .014))
        spot("wall_clock", T(-3.20, 2.42, .02)); props.wall_clock(sc, T(-3.20, 2.42, 0)); props.dimmer(sc, T(-.62, 1.2, .005)); spot("dimmer_radar", T(-.62, 1.2, .03))
    with sc.at(T(0, 0, SZ1) @ RY(180)): pic("poster", .42, T(2.35, 1.75, .02)); frame(sc, .42, .60, .018, .02, "metal_dark", T(2.35, 1.75, .012), .003); props.extinguisher(sc, T(4.42, 0, .14)); pic("extsign", .10, T(4.42, .75, .004))
    with sc.at(face(135)): props.ficus(sc, T(-2.62, 0, -6.20), 3); collide((-2.82, -.2, -6.4), (-2.42, 1, -6.0))


# ================================================================== glass
def glazing():
    TESS[0] = 10
    for side in (0, 1):
        sc.group = "glass"; mat = "glass_in" if side == 0 else "glass_out"; o = -.004 if side == 0 else .008
        def pane(x0, x1, y0, y1, h):
            # corners follow the octagon when x is None
            d0, d1 = gd(y0 - 0), gd(y1); q = []
            for y, d in ((y0, d0), (y1, d1)): q.append(((-d * T225 if x0 is None else x0), CAB + y, -(d + o))); q.append(((d * T225 if x1 is None else x1), CAB + y, -(d + o)))
            p = [q[0], q[1], q[3], q[2]]
            with sc.at(face(h)): sc.quads([p if side == 0 else p[::-1]], mat, smooth=1)
        for h in ALL:
            if h == 180: pane(None, -.575, SILL, HEAD, h); pane(.575, None, SILL, HEAD, h); pane(-.575, .575, 2.18, HEAD, h)
            else: pane(None, None, SILL, HEAD, h)
        for h in (270, 315, 0, 45, 90):
            hl = 7.33 * T225; p = [(-hl, RAD + 1.84, -7.33 - o), (hl, RAD + 1.84, -7.33 - o), (hl, RAD + 2.82, -7.33 - o), (-hl, RAD + 2.82, -7.33 - o)]
            with sc.at(face(h)): sc.quads([p if side == 0 else p[::-1]], mat + "_low", smooth=1)


# ================================================================== light baking
ALBEDO = {"carpet": .07, "ceiling": .34, "ceiling_dark": .30, "plaster": .42, "plaster_dark": .36, "wall_blue": .26, "laminate": .10, "cabinet": .40, "oak": .30, "metal_dark": .05, "alu": .45, "steel": .4, "rubber": .04, "plastic_black": .04, "plastic_white": .7, "print": .6, "print_gloss": .7, "concrete": .4, "clad": .6, "clad_dark": .15, "roof": .35, "plate": .25, "soffit": .44, "felt_night": .015, "oak_dark": .10, "oak_mid": .24, "leather_green": .03, "leather_tan": .13, "velvet": .05, "wool": .2, "terracotta": .16, "enamel_green": .04, "glass_green": .04, "croissant": .25, "print2": .55, "cabinet_green": .09, "sky_ceiling": .5, "case_glass": 0.0, "soil": .03, "felt_band": .10, "felt_petrol": .06, "engraved": .08, "engraved_floor": .35, "carpet_walk": .15, "carpet_lid": .12, "locker_blue": .20, "fabric_dark": .08, "fabric_petrol": .07, "print_cab": .5, "velvet_dark": .05, "walnut": .11}; ALBEDO.update(__import__("make_cab_things").tones())
def gpu():
    """The graphics chip of a Mac bakes this in a minute or two; everything else uses the processor."""
    import bpy
    try:
        c = bpy.context.preferences.addons["cycles"].preferences; c.compute_device_type = "METAL"; c.get_devices()
        for d in c.devices: d.use = d.type == "METAL"
        if any(d.use for d in c.devices): return "GPU"
    except Exception as e: print("no graphics chip for the bake:", e)
    return "CPU"

def guests():
    """The curved desks and the desk of the boss are models of their own, but they stand in the light: they throw their shade into the bake and are taken out again."""
    import bpy, make_station_desk as desk
    from mathutils import Matrix as Mx
    C = Mx(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))); out = []; m12 = lambda a: Mx(((a[3], a[6], a[9], a[0]), (a[4], a[7], a[10], a[1]), (a[5], a[8], a[11], a[2]), (0, 0, 0, 1)))
    def bring(path, places):
        old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=ROOT + path); new = [o for o in bpy.data.objects if o not in old]; solid = [o for o in new if o.type == "MESH" and o.name.split("__")[0] == "desk" and not o.name.split("__")[1].startswith(("shadow", "opal", "shade"))]
        for a in places:
            for o in solid: c = o.copy(); bpy.context.collection.objects.link(c); c.matrix_world = C @ (m12(a) if isinstance(a, (list, tuple)) else a) @ C.inverted() @ o.matrix_world; out.append(c)
        for o in new: bpy.data.objects.remove(o)
    bring("/assets/tower/station_desk_two.glb", [desk.base(k) for k in desk.STAND]); bring("/assets/boss/boss_desk.glb", [OUT["SPOTS"]["boss_desk"][0]])
    return out

def bake(obs, samples):
    import bpy
    away = guests()
    s = bpy.context.scene; s.render.engine = "CYCLES"; s.cycles.device = gpu(); s.cycles.samples = samples; s.cycles.use_denoising = False; s.cycles.max_bounces = 5; s.cycles.diffuse_bounces = 5; s.cycles.use_adaptive_sampling = False; s.render.threads_mode = "FIXED"; s.render.threads = 4
    s.cycles.caustics_reflective = False; s.cycles.caustics_refractive = False
    for m in bpy.data.materials:
        m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); o = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfDiffuse"); a = ALBEDO.get(m.name, .2); b.inputs[0].default_value = (a, a, a, 1); nt.links.new(b.outputs[0], o.inputs[0])
        if m.name == "linen":      # lamp shades let half of the light through
            tl = nt.nodes.new("ShaderNodeBsdfTranslucent"); mx = nt.nodes.new("ShaderNodeMixShader"); b.inputs[0].default_value = tl.inputs[0].default_value = (.75, .75, .75, 1); nt.links.new(b.outputs[0], mx.inputs[1]); nt.links.new(tl.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], o.inputs[0])
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True; nt = w.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputWorld"); bg = nt.nodes.new("ShaderNodeBackground"); nt.links.new(bg.outputs[0], o.inputs[0])
    tc = nt.nodes.new("ShaderNodeTexCoord"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeMapRange"); nt.links.new(tc.outputs["Generated"], sep.inputs[0]); nt.links.new(sep.outputs["Z"], ramp.inputs["Value"])
    ramp.inputs["From Min"].default_value = -.02; ramp.inputs["From Max"].default_value = .02; ramp.inputs["To Min"].default_value = .22; ramp.inputs["To Max"].default_value = 1.0; nt.links.new(ramp.outputs[0], bg.inputs[0])
    lamps = {"r": [], "g": [], "b": []}
    def disc(ch, p, r, power, spot_deg=None):
        if spot_deg: l = bpy.data.lights.new("l", "SPOT"); l.spot_size = math.radians(spot_deg); l.spot_blend = 1.0; l.shadow_soft_size = r
        else: l = bpy.data.lights.new("l", "AREA"); l.shape = "DISK"; l.size = r * 2
        l.energy = power; ob = bpy.data.objects.new("l", l); ob.location = (p[0], -p[2], p[1]); bpy.context.collection.objects.link(ob); lamps[ch].append(ob)
    for p in OUT["DOWNLIGHTS"]: disc("g", (p[0], p[1] - .02, p[2]), .07, p[3] if len(p) > 3 else 34, 130)
    from mathutils import Matrix as Mx
    for p, x, d in OUT["COVES"]:
        l = bpy.data.lights.new("l", "AREA"); l.shape = "RECTANGLE"; l.size = 5.3; l.size_y = .04; l.energy = 60; f = lambda v: Vector((v[0], -v[2], v[1])); X, Z = f(x), -f(d); Y = Z.cross(X); r = Mx((X, Y, Z)).transposed().to_4x4(); r.translation = f(p); ob = bpy.data.objects.new("l", l); ob.matrix_world = r; bpy.context.collection.objects.link(ob); lamps["g"].append(ob)
    for p in OUT["SHADES"]: l = bpy.data.lights.new("l", "POINT"); l.shadow_soft_size = .035; l.energy = p[3]; ob = bpy.data.objects.new("l", l); ob.location = (p[0], -p[2], p[1]); bpy.context.collection.objects.link(ob); lamps["b"].append(ob)
    for p in OUT["LAMPS"]: disc("b", (p[0], p[1] - .012, p[2]), .025, p[3] if len(p) > 3 else 2.4, 150)
    for ch, p, x, d, L, w_, e in OUT["STRIPS"]:
        l = bpy.data.lights.new("l", "AREA"); l.shape = "RECTANGLE"; l.size = L; l.size_y = w_; l.energy = e; f = lambda v: Vector((v[0], -v[2], v[1])).normalized(); X, Z = f(x), -f(d); Z = (Z - X * Z.dot(X)).normalized(); Y = Z.cross(X); r = Mx((X, Y, Z)).transposed().to_4x4(); r.translation = Vector((p[0], -p[2], p[1])); ob = bpy.data.objects.new("l", l); ob.matrix_world = r; bpy.context.collection.objects.link(ob); lamps[ch].append(ob)
    if "SKYLIGHT" in OUT: p, r_, e = OUT["SKYLIGHT"]; l = bpy.data.lights.new("l", "AREA"); l.shape = "DISK"; l.size = r_ * 2; l.energy = e; ob = bpy.data.objects.new("l", l); ob.location = (p[0], -p[2], p[1]); bpy.context.collection.objects.link(ob); lamps["r"].append(ob)
    # bake one joined copy per set (every bake call rebuilds the whole scene, so calls are what costs time)
    def joined(name, objs, pick=None):
        """pick: for every object the numbers of the faces to take. Returns the object; its corners stand in the order of COR (one array of corner numbers for every object)."""
        me = bpy.data.meshes.new(name); V, F, N, mi, off, COR = [], [], [], [], 0, []
        for k, o in enumerate(objs):
            d = o.data; me.materials.append(d.materials[0]); nv = len(d.vertices); c = np.empty(nv * 3, np.float32); d.vertices.foreach_get("co", c); V.append(c.reshape(-1, 3)); n = np.empty(len(d.loops) * 3, np.float32); d.corner_normals.foreach_get("vector", n); n = n.reshape(-1, 3); cor = []
            for p in d.polygons if pick is None else [d.polygons[int(i)] for i in pick[k]]: F.append([v + off for v in p.vertices]); mi.append(k); cor.extend(p.loop_indices)
            off += nv; cor = np.array(cor, np.int64); COR.append(cor); N.append(n[cor])
        me.from_pydata(np.concatenate(V).tolist(), [], F); me.polygons.foreach_set("material_index", mi); me.shade_smooth(); me.normals_split_custom_set(np.concatenate(N).tolist())
        me.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); me.color_attributes.active_color_index = 0; j = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(j); return j, COR
    dyn = [o for n, o in obs.items() if n.startswith("dyn")]; stat = [o for n, o in obs.items() if not n.startswith("dyn") and not n.startswith("glass") and not n.endswith("__case_glass")]
    res = {o: np.zeros((len(o.data.loops), 4), np.float32) for o in stat + dyn}
    for o in obs.values():
        o.hide_render = True; o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
    bk = s.render.bake; bk.target = "VERTEX_COLORS"; bk.use_pass_direct = True; bk.use_pass_indirect = True; bk.use_pass_color = False; bk.margin = 0
    def run(j, objs, chans, cor):
        for x in bpy.context.selected_objects: x.select_set(False)
        j.select_set(True); bpy.context.view_layer.objects.active = j; bpy.ops.object.bake(type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="VERTEX_COLORS")
        a = np.empty(len(j.data.loops) * 4, np.float32); j.data.color_attributes[0].data.foreach_get("color", a); a = a.reshape(-1, 4)[:, 0]; i = 0
        for o, q in zip(objs, cor):
            for c in chans: res[o][q, c] = a[i:i + len(q)]
            i += len(q)
    def show(k):
        bg.inputs[1].default_value = 1.0 if k == "r" else 0.0
        for c in "rgb":
            for l in lamps[c]: l.hide_render = c != k
    # nearly all of what one sees are a sixth of the faces, the large ones: they get many samples, screws and leaves few
    BIG = .0016; SAMPLES = {"r": (samples, max(8, samples // 4)), "g": (samples * 3, max(8, samples // 3)), "b": (samples * 3, max(8, samples // 3))}; pick = [[], []]
    for o in stat: ar = np.empty(len(o.data.polygons), np.float32); o.data.polygons.foreach_get("area", ar); pick[0].append(np.nonzero(ar > BIG)[0]); pick[1].append(np.nonzero(ar <= BIG)[0])
    J = [joined("static%d" % i, stat, pick[i]) for i in range(2)]; print("corners to bake", [sum(len(q) for q in c) for _, c in J], "samples", SAMPLES, flush=True)
    keep = os.environ.get("BAKE_KEEP", ""); mark = sum(len(o.data.loops) * (i % 97 + 1) for i, o in enumerate(stat))      # BAKE_KEEP=/some/file: every finished light is kept there, a bake that was stopped goes on where it was
    for ch, k in enumerate("rgb"):
        for i, (j, cor) in enumerate(J):
            t = time.time(); n_ = SAMPLES[k][i]; f = "%s_%s%d_%d_%d.npy" % (keep, k, i, n_, mark)
            if keep and os.path.exists(f):
                a, x = np.load(f), 0
                for o, q in zip(stat, cor): res[o][q, ch] = a[x:x + len(q)]; x += len(q)
                print("bake", k, i, "kept", flush=True); continue
            show(k); s.cycles.samples = n_; run(j, stat, [ch], cor); print("bake", k, i, round(time.time() - t), "s", flush=True)
            if keep: np.save(f, np.concatenate([res[o][q, ch] for o, q in zip(stat, cor)]))
    for o in away: bpy.data.objects.remove(o)
    show("r"); ramp.inputs["To Min"].default_value = .75; [setattr(j, "hide_render", True) for j, _ in J]; s.cycles.samples = 64
    for pre in sorted({d.name.split("__")[0] for d in dyn}): m = [d for d in dyn if d.name.startswith(pre + "__")]; j, c = joined(pre, m); run(j, m, [0, 1, 2], c); j.hide_render = True; bpy.data.objects.remove(j)
    for j, _ in J: bpy.data.objects.remove(j)
    # smooth out noise: average corners that share a vertex and point the same way, store square roots
    for o, a in res.items():
        me = o.data; nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); nn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
        key = np.stack([vi, *(np.round(nn * 3).astype(np.int32)).T], 1); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel(); cnt = np.bincount(inv)
        for c in range(3): a[:, c] = (np.bincount(inv, a[:, c]) / cnt)[inv]
        a[:, 3] = paths(o); a[:, :3] = np.sqrt(np.clip(a[:, :3], 0, 1)); me.color_attributes[0].data.foreach_set("color", a.ravel())
        print(o.name, "mean", (a[:, :3] ** 2).mean(0).round(3), "max", (a[:, :3] ** 2).max(0).round(2))


def paths(o):
    """The alpha of the vertex colour is free: on the carpets of the cab it says how worn the pile is (1 = new)."""
    if o.name not in ("cab__carpet", "cab__carpet_walk", "cab__carpet_blue"): return 1.0
    me = o.data; vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", vi); return np.array([1.0 - .85 * cabin.worn(v.co.x, -v.co.y) for v in me.vertices], np.float32)[vi]

def denoise(obs):
    """Evens out sampling noise: every point takes a weighted mean of its neighbours on the same flat surface (big surfaces reach further)."""
    from scipy.spatial import cKDTree
    for name, o in obs.items():
        if name.startswith(("glass", "ext")): continue
        me = o.data; nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
        a = np.empty(nl * 4, np.float32); me.color_attributes[0].data.foreach_get("color", a); a = a.reshape(-1, 4); big = name.split("__")[1] in ("carpet", "ceiling", "ceiling_dark", "plaster", "plaster_dark", "wall_blue"); sig = .20 if big else (.10 if name.split("__")[1] in ("cabinet_green", "oak_mid", "soffit", "cabinet", "carpet_walk", "carpet_blue", "felt_band", "walnut") else .05)
        key = np.round(np.hstack([co * 500, nn * 4])).astype(np.int64); _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); P = np.hstack([co[first], nn[first] * sig * 4]); lit = a[:, :3] ** 2; cnt = np.bincount(inv); V = np.stack([np.bincount(inv, lit[:, c]) / cnt for c in range(3)], 1); k = min(24, len(P))
        if k < 3: continue
        d, j = cKDTree(P).query(P, k=k, workers=2); w = np.exp(-(d / sig) ** 2); a[:, :3] = np.sqrt((V[j] * w[..., None]).sum(1) / w.sum(1)[:, None])[inv]; me.color_attributes[0].data.foreach_set("color", a.ravel())


def reuse(obs, path, up=0.0):
    """Copies the light of an earlier bake by nearest surface point: quick look at small changes without baking again. up: what lies below 32.4 m takes it from that much further up."""
    from scipy.spatial import cKDTree
    import json, struct
    raw = open(path, "rb").read(); n = struct.unpack("<I", raw[12:16])[0]; js = json.loads(raw[20:20 + n]); body = raw[28 + n:]
    def acc(i):
        a = js["accessors"][i]; bv = js["bufferViews"][a["bufferView"]]; dt = {5126: np.float32, 5123: np.uint16, 5121: np.uint8}[a["componentType"]]; w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        v = np.frombuffer(body, dt, a["count"] * w, bv.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w).astype(np.float32); return v / {5123: 65535.0, 5121: 255.0}.get(a["componentType"], 1.0) if a.get("normalized") else v
    P, N, C, G = [], [], [], []
    for nd in js["nodes"]:
        if "mesh" not in nd: continue
        for pr in js["meshes"][nd["mesh"]]["primitives"]:
            at = pr["attributes"]
            if "COLOR_0" in at: p = acc(at["POSITION"]); P.append(p); N.append(acc(at["NORMAL"])); C.append(acc(at["COLOR_0"])[:, :3]); G += [nd["name"].split("__")[0]] * len(p)
    P, N, C, G = np.concatenate(P), np.concatenate(N), np.concatenate(C), np.array(G); far = 0; groups = set(G)
    q = next((x.split("=")[1] for x in sys.argv if x.startswith("--forget=")), "")      # --forget=45,.105,.16: something stood there on the desk that faces 45 degrees, 0.105 m to the right. Its shadow is not taken over
    if q:
        h, t, w = map(float, q.split(",")); r = math.radians(h); side = P[:, 0] * math.cos(r) + P[:, 2] * math.sin(r); deep = P[:, 0] * math.sin(r) - P[:, 2] * math.cos(r)
        keep = ~((G == "cab") & (np.abs(side - t) < w) & (deep > 6.05) & (deep < 7.12) & (P[:, 1] % 50.0 > .55) & (P[:, 1] % 50.0 < 1.6)); print("light forgotten at", int((~keep).sum()), "corners"); P, N, C, G = P[keep], N[keep], C[keep], G[keep]
    for g in groups:
        i = (G == g) | ((G == "stair") if g in ("cab", "radar") else False); tree = cKDTree(np.hstack([P[i], N[i] * .15])); cc = C[i]
        for name, o in obs.items():
            if name.split("__")[0] != g and not (g == "radar" and name.split("__")[0] not in groups): continue      # a new moving part borrows the light of the radar room
            me = o.data; nl = len(me.loops); vi = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", vi); co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)[vi]; nn = np.empty(nl * 3, np.float32); me.corner_normals.foreach_get("vector", nn); nn = nn.reshape(-1, 3)
            f = lambda v: np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1); q = f(co); q[q[:, 1] < 32.4, 1] += up; d, j = tree.query(np.hstack([q, f(nn) * .15]), workers=2); far += int((d > .05).sum())
            a = np.ones((nl, 4), np.float32); a[:, 3] = paths(o); a[:, :3] = cc[j]; me.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); me.color_attributes[0].data.foreach_set("color", a.ravel()); me.color_attributes.active_color_index = 0; me.color_attributes.render_color_index = 0
    print("light reused; corners without a close match:", far)


def fmt(v):
    if isinstance(v, dict): return "{" + ", ".join(f'"{k}": {fmt(x)}' for k, x in v.items()) + "}"
    if isinstance(v, (list, tuple)): return "[" + ", ".join(fmt(x) for x in v) + "]"
    if isinstance(v, str): return f'"{v}"'
    if isinstance(v, (int, float)): return repr(round(float(v), 4))
    raise TypeError(v)


def outside(up):
    """New walls round the old rooms."""
    import bpy, make_grain, make_lean, make_merge
    dst = ROOT + "/assets/tower/tower.glb"; tmp = ROOT + "/assets/tower/_outside.glb"; bpy.ops.wm.read_factory_settings(use_empty=True); interior.setup(globals()); exterior(); interior.build_outside(sc)
    for g in [g for g in sc.groups if g[0] != "ext"]: del sc.groups[g]
    obs = build_objects(sc); print("outside:", tri_count(obs), "triangles"); reuse(obs, dst, up)
    for ob in list(bpy.data.objects):
        if ob.type != "MESH": bpy.data.objects.remove(ob)
    for m in bpy.data.materials: m.use_nodes = True
    bpy.ops.export_scene.gltf(filepath=tmp, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_lights=False, export_cameras=False, export_image_format="NONE")
    make_grain.fix(tmp); make_merge.merge(tmp); make_lean.rooms(tmp, make_lean.FEET["tower/tower.glb"]); js, old = make_merge.load(dst); new = {k: v for k, v in make_merge.load(tmp)[1].items() if k.startswith("ext__")}; out = {}
    for n, p in old.items():
        if not n.startswith("ext__"): out[n] = p
        elif n in new: out[n] = new.pop(n)
    out.update(new); make_merge.save(dst, js, out); os.remove(tmp); print("done", os.path.getsize(dst) // 1024, "KB")


def main():
    import bpy
    far = next((a for a in sys.argv if a.startswith("--outside")), None)
    if far: return outside(float((far.split("=") + ["0"])[1]))
    bpy.ops.wm.read_factory_settings(use_empty=True); t = time.time()
    interior.setup(globals()); exterior(); interior.build_outside(sc); radar(); interior.build_radar(sc); cab(); glazing(); props.dynamics(sc)
    print("modelled", round(time.time() - t), "s")
    with open(ROOT + "/tower/layout.gd", "w") as f:
        f.write("class_name TowerLayout\nextends RefCounted\n## GENERATED by tools/make_tower.py, do not edit. Positions are relative to Airport.TOWER_POS; a transform is [origin, x axis, y axis, z axis] as 12 numbers.\n\n")
        for k, v in OUT.items():
            if k in ("COVES", "PROPS", "STRIPS", "SKYLIGHT"): continue
            if isinstance(v, dict): f.write(f"const {k} := {{\n" + "".join(f'\t"{a}": {fmt(b)},\n' for a, b in v.items()) + "}\n")
            else: f.write(f"const {k} := [\n" + "".join(f"\t{fmt(b)},\n" for b in v) + "]\n")
        f.write("\nstatic func xf(a: Array) -> Transform3D:\n\treturn Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))\n")
    obs = build_objects(sc); print("tris", tri_count(obs)); 
    for g in sorted({n.split("__")[0] for n in obs}): print("  ", g, sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items() if n.startswith(g + "__")))
    n = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--samples=")), 192)
    old = next((a.split("=")[1] for a in sys.argv if a.startswith("--reuse=")), None)
    if old:
        reuse(obs, old)      # it was smoothed when it was baked
        for o in obs.values():
            if not len(o.data.color_attributes): o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER")
    elif "--nobake" not in sys.argv: bake(obs, n); denoise(obs)
    else:
        for o in obs.values():
            a = np.tile(np.array([.6, .5, .3, 1], np.float32), (len(o.data.loops), 1)); a[:, 3] = paths(o); o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); o.data.color_attributes[0].data.foreach_set("color", a.ravel()); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
    for o in obs.values(): o.hide_render = False
    for ob in list(bpy.data.objects):
        if ob.type != "MESH": bpy.data.objects.remove(ob)
    for m in bpy.data.materials: m.use_nodes = True
    bpy.ops.export_scene.gltf(filepath=ROOT + "/assets/tower/tower.glb", export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False, export_skins=False, export_morph=False, export_lights=False, export_cameras=False, export_image_format="NONE")
    import make_grain; make_grain.fix(ROOT + "/assets/tower/tower.glb")      # grain and brushing along every part
    import make_merge; make_merge.merge(ROOT + "/assets/tower/tower.glb")    # one mesh for each family of surfaces, one for all shadows
    import make_lean; make_lean.main(["tower"], False)                        # without what nobody can see
    import make_station_desk; make_station_desk.patch_layout()                # the screens of the four curved desks
    print("done", round(time.time() - t), "s", os.path.getsize(ROOT + "/assets/tower/tower.glb") // 1024, "KB")


if __name__ == "__main__": main()
