"""The curved desk of a station (Delivery, Ground, Tower, Approach): the smaller sister of the boss desk. Same walnut, black metal, leather edge and light line, one bent wall of glass:
left face = voice panel and Planes, middle face = the large screen, right face = the middle screen and Talk, the status bar in three parts above them. The metal strips with the
real controls (core/control_strip.gd) hang under the glass on a slope of their own. All four stations share one model.
Writes assets/tower/station_desk.glb and tower/station_places.gd and puts the places of the screens into tower/layout.gd.
    python3 tools/make_station_desk.py [--samples=48 | --nobake | --places]          --places: only the numbers, no model

Frame (metres): the origin is on the floor straight below the head of whoever sits there; x right, y up, z back; that person looks along -z. Shapes come from tools/make_boss_desk.py:
its sweep() draws one profile along three faces and mitres it; here only the numbers of the faces and the profile are different.
What has to stay visible: from the eye (EYE) the near edge of runway 27L lies 10 degrees below the horizon; nothing may reach higher than that."""
import os, sys, math, random
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
import make_boss_desk as B
from make_tower_lib import *
import make_tower_props as P
R = random.Random(23); P.R = R; B.R = R

EYE = 1.46; TURN = B.TURN = 42.0; OFF_X, OFF_Z = .158, .040; SI, CO = math.sin(math.radians(TURN)), math.cos(math.radians(TURN))
B.FACE = FACE = {"L": RY(TURN) @ T(-OFF_X, 0, -OFF_Z), "M": Matrix.Identity(4), "R": RY(-TURN) @ T(OFF_X, 0, -OFF_Z)}
def m_(z): return (OFF_Z - (1 - CO) * z) / SI                       # half length of the middle face at the mitre
def s_(z): return -CO * m_(z) - SI * z + OFF_X                      # how far a side face reaches towards the mitre
B.m_, B.s_ = m_, s_; TOP = B.TOP = .700; FRONT = B.FRONT = -.335; WING = B.WING = .470
sweep, loc, glob = B.sweep, B.loc, B.glob

# ---- the profile, front to back: strip (34 degrees from flat), glass (48), bar (62). A point is (z, y)
GT, ST, BT = 48.0, 34.0, 62.0; GH, BH, SH = .468, .063, .100
d_ = lambda t: (-math.cos(math.radians(t)), math.sin(math.radians(t))); n_ = lambda t: (math.sin(math.radians(t)), math.cos(math.radians(t)))
def go(p, t, a, up=0.0): u, n = d_(t), n_(t); return (p[0] + u[0] * a + n[0] * up, p[1] + u[1] * a + n[1] * up)
S0 = (-.595, .722); S1 = go(S0, ST, SH); G0 = go(go(S1, GT, .013), GT, 0, -.006); G1 = go(G0, GT, GH); B0 = go(G1, 55, .0125); B1 = go(B0, BT, BH)
mid = lambda a, b: ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
UP = .345; FRONT_ = .0158                                            # the clock and the lamps between two faces: how far up the slope, how far their front stands out
GAP = .020; OUT = .325; BAR_IN = .480                                # a side face carries 69 cm of glass, from its cheek to the corner; the bars run on to the corner and make one band
def rows():
    g, b = mid(G0, G1), mid(B0, B1); o = {}; low = go(G0, GT, .45 / 2 + .009)
    o["voice"] = ("L", -OUT + .18, low[1], low[0], GT, .36, .45); o["planes"] = ("L", -OUT + .36 + GAP + .155, g[1], g[0], GT, .31, GH)
    o["large"] = ("M", 0, g[1], g[0], GT, .62, GH)
    o["second"] = ("R", OUT - .288 - GAP - .191, g[1], g[0], GT, .382, GH); o["talk"] = ("R", OUT - .144, g[1], g[0], GT, .288, GH)
    w = OUT + BAR_IN; o["bar_l"] = ("L", w / 2 - OUT, b[1], b[0], BT, w, BH); o["bar"] = ("M", 0, b[1], b[0], BT, .86, BH); o["bar_r"] = ("R", OUT - w / 2, b[1], b[0], BT, w, BH)
    return o
SCREENS = rows()
def in_corner(s, a): p = go(G0, GT, a); return T(s * m_(p[0]), p[1], p[0]) @ RY(-s * TURN / 2) @ RX(-(90 - GT) * .93) @ T(0, 0, .004)      # the slope between two faces, a metres above its foot: the speakers, and above them the clock (left) and the lamps (right)
# which screen of the game stands where, and where the desks stand: seat (x, z), floor, turn
STATIONS = {"TWR": {"voice": "voice_twr", "planes": "strips_twr", "large": "asde_twr", "second": "radar_twr", "talk": "command_twr", "bar_l": "bar_twr_l", "bar": "bar_twr", "bar_r": "bar_twr_r"},
            "GND": {"voice": "voice_gnd", "planes": "strips_gnd", "large": "asde_gnd", "second": "gates_gnd", "talk": "command_gnd", "bar_l": "bar_gnd_l", "bar": "bar_gnd", "bar_r": "bar_gnd_r"},
            "DEL": {"voice": "voice_del", "planes": "strips_del", "large": "delivery", "second": "departures_del", "talk": "command_del", "bar_l": "bar_del_l", "bar": "bar_del", "bar_r": "bar_del_r"},
            "APP": {"voice": "voice_app", "planes": "strips_app", "large": "radar_app", "second": "order_app", "talk": "command_app", "bar_l": "bar_app_l", "bar": "bar_app", "bar_r": "bar_app_r"}}
STAND = {"TWR": (1.10, 50.0, -5.52, 0.0), "GND": (-1.60, 50.0, -5.52, 0.0), "DEL": (-4.4689, 50.0, -3.3375, 45.0), "APP": (0.0, 45.5, -4.76, 0.0)}
def base(st): x, y, z, a = STAND[st]; return T(x, y, z) @ RY(a)
def tilt(f, x, y, z, t): return FACE[f] @ T(x, y, z) @ RX(-(90 - t))      # local +z is the front of the glass
def twelve(m): return "[" + ", ".join(repr(round(float(v), 4) + 0.0) for v in (*m.translation, m[0][0], m[1][0], m[2][0], m[0][1], m[1][1], m[2][1], m[0][2], m[1][2], m[2][2])) + "]"
def panel_places(): return {i: twelve(base(st) @ tilt(*SCREENS[k][:5])) for st, d in STATIONS.items() for k, i in d.items()}
def patch_layout():
    """Our screens into tower/layout.gd (also after tools/make_tower.py has written it)."""
    import re
    p = ROOT + "/tower/layout.gd"; s = open(p).read(); a = s.index("const PANELS := {"); b = s.index("\n}\n", a); body = s[a:b]
    for i, t in panel_places().items():
        line = '\t"%s": %s,' % (i, t); body, n = re.subn(r'(?m)^\t"%s": \[[^\]]*\],$' % i, lambda m: line, body)
        if not n: body += "\n" + line
    open(p, "w").write(s[:a] + body + s[b:]); print("screens in tower/layout.gd:", len(panel_places()))

# the microphone stands in the corner left of the middle strip
B.CORNERS = {"mic_neck": (-1, .050)}
def slope(v): return go(S0, ST, v, -.0015)
def corner(side, v, up=0.0): z, y = slope(v); return T(side * m_(z), y, z) @ RY(-side * TURN / 2) @ RX(ST * 1.05) @ T(0, up, 0)
B.slope, B.corner = slope, corner
MUG = ("R", .395, -.470); PHONE = ("L", -.330, -.470); NOTE = ("R", .180, -.455); SET = ("L", -.150, -.460)

def desk(sc):
    TESS[0] = .05; C = B.front_curve(cut=.150); mates = "LMR"
    # ---- the wood
    k1 = min(range(len(C)), key=lambda i: abs(loc("L", *C[i])[0] - s_(loc("L", *C[i])[1])) + (0 if C[i][0] < 0 else 9)); k2 = len(C) - 1 - k1; back, far, r, th = -.640, -.700, .055, .034
    wing = [(-WING + r - r * math.cos(math.radians(a)), FRONT - r + r * math.sin(math.radians(a))) for a in range(0, 91, 10)][::-1]
    wing_b = [(-WING + r - r * math.cos(math.radians(a)), far + r - r * math.sin(math.radians(a))) for a in range(0, 91, 10)]
    left = [loc("L", *p) for p in C[:k1 + 1]]; polyL = left[::-1] + wing + wing_b + [(-.33, far), (-.33, back), (s_(back), back)]
    for f, poly in (("L", polyL), ("R", [(-x, z) for x, z in polyL][::-1]), ("M", C[k1:k2 + 1][::-1] + [(-m_(back), back), (m_(back), back)])):
        ox, oz = {"L": (.4, 1.1), "M": (1.75, 2.3), "R": (2.2, .8)}[f]; pp = [(x + ox, -z + oz) for x, z in poly]
        if sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pp, pp[1:] + pp[:1])) < 0: pp.reverse()
        sc.prism(pp, th, "walnut", FACE[f] @ T(-ox, TOP - th / 2, oz) @ RX(-90), .0022, 2, tess=.034)
    # ---- leather where the wrists rest, two seams, a brass line
    def off(d):
        out = []
        for i, p in enumerate(C): a, b = C[max(i - 1, 0)], C[min(i + 1, len(C) - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); out.append((p[0] + t.y * d, p[1] - t.x * d))
        return out
    e = off(.018); n = len(e)
    def roll(u, v):
        i = min(int(u * (n - 1) + .5), n - 1); a, b = e[max(i - 1, 0)], e[min(i + 1, n - 1)]; t = Vector((b[0] - a[0], b[1] - a[1])).normalized(); w = 2 * math.pi * v; end = min(1.0, .30 + 24 * min(u, 1 - u)); q = lambda c, p: math.copysign(abs(c) ** p, c)
        h = -.0300 * q(math.cos(w), .62) * end; y = .0170 * q(math.sin(w), .70) * end; return (e[i][0] + t.y * h, TOP - .0090 + y, e[i][1] - t.x * h)
    sc.surf(roll, n - 1, 22, "leather", smooth=80, tess=0, flip=True)
    for d, y in ((-.0050, TOP + .0066), (.0405, TOP + .0068)):
        L = off(d)
        for i in range(2, n - 3): a, b = Vector((L[i][0], y, L[i][1])), Vector((L[i + 1][0], y, L[i + 1][1])); [sc.rod(a + (b - a) * ((q + .18) / 3), a + (b - a) * ((q + .82) / 3), .00055, "thread", 4, tess=0) for q in range(3)]
    I0, I1 = off(.0560), off(.0580); sc.surf(lambda u, v: ((I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][0], TOP + .00025, (I0 if v < .5 else I1)[min(int(u * (n - 1) + .5), n - 1)][1]), n - 1, 1, "brass", tess=0)
    # ---- one black body: up from the wood, the slope of the strips, the glass, the bars, over the top and down the back
    ends = (-.345, .345); body = lambda p, t: go(p, t, 0, -.005); lip = go(S0, ST, -.010)
    face_ = [(lip[0], TOP - .001), (lip[0], lip[1] - .005), go(lip, ST, .001, -.003), body(S1, ST), body(G0, GT), body(G1, GT), body(B0, BT), go(B1, BT, .006, -.005)]
    top = go(B1, BT, .014, -.002); cap = [top, (top[0] - .008, top[1] + .001), (top[0] - .014, top[1] - .002), (top[0] - .017, top[1] - .008)]
    rear = [(top[0] - .016, 1.130), (-1.000, .930), (-.930, .700), (-.915, .656), (-.560, .656), (-.560, TOP - .036)]
    sweep(sc, face_ + cap + rear, "black_metal", ends, tess=.045)
    foot = go(S0, ST, -.0085); sweep(sc, [(foot[0] + .0022, foot[1] - .0100), (foot[0] + .0022, foot[1] - .0050)], "opal", ends, tess=.05)          # a line of light along the foot of the slope: it washes over the wood and the hands
    h0 = go(B1, BT, .012, .018); sweep(sc, [go(B1, BT, .012, -.002), go(B1, BT, .012, .020), go(B1, BT, .0095, .020), go(B1, BT, .0075, -.002)][::-1], "bezel", ends, True, tess=.05)
    sweep(sc, [go(B1, BT, .0088, .0180), go(B1, BT, .0082, .0105)], "opal", ends, tess=.05)                                   # and one under the lip on top, for the strips
    bz = lambda t: (top[0] - .0162, 1.150 + t); sweep(sc, [(top[0] - .0168, top[1] - .014), (top[0] - .0166, top[1] - .017)], "brass", ends, tess=0)
    # air slots in the back
    for f in "LMR":
        for row in range(4):
            y = .800 + row * .013; z = -.930 - (y - .700) * .3043 - .0010; [sc.box((.045, .0035, .0016), "shadow", FACE[f] @ T(-.225 + .075 * i, y, z), 0, tess=0) for i in range(7)]
    for i, (f, x, y, z, t, w, h) in SCREENS.items(): frame(sc, w, h, .0056, .010, "bezel", tilt(f, x, y, z, t), .004, .0028, .0014, False, tess=.06)
    # under the voice panel: the loudspeaker of the desk behind its own plate
    # speakers in the two corners between the faces
    for s in (-1, 1):
        m = in_corner(s, .190); sc.rbox((.044, .100, .004), .010, "bezel", m, .0012, tess=0)
        for r_ in range(10):
            for c_ in range(3): sc.cyl(.0020, .0008, "shadow", m @ T((c_ - 1.0 + (r_ % 2) * .5 - .25) * .0105, (r_ - 4.5) * .0088, .0022) @ RX(90), 8, tess=0)
    # above them two housings: a clock on the left, three lamps on the right (dial, hands and lamps: tower/station_desk.gd)
    m = in_corner(-1, UP); sc.cyl(.0450, .034, "bezel", m @ T(0, 0, FRONT_ - .017) @ RX(90), 48, .0020, tess=0); m = in_corner(1, UP); sc.rbox((.082, .144, .034), .006, "bezel", m @ T(0, 0, FRONT_ - .017), .0016, tess=0)
    # ---- walnut cheeks carry it, down to the floor
    out = [(-.5560, TOP - .034), (S0[0] + .026, TOP + .008), (go(S0, ST, 0, .012)), go(S1, 41, .004, .013), go(G1, GT, 0, .013), go(B1, BT, .016, .014), go(B1, BT, .024, .006), (top[0] - .026, top[1] - .010), (top[0] - .024, 1.130), (-1.010, .930), (-.942, .700), (-.900, .30), (-.885, .0), (-.560, .0), (-.545, .20), (-.545, .56)]
    for f, x in (("L", -.3560), ("R", .3560)): sc.prism([(-z, y) for z, y in out], .020, "walnut", FACE[f] @ T(x, 0, 0) @ RY(90), .003, 2, tess=.05); [sc.cyl(.0045, .0016, "brass", FACE[f] @ T(x + (.0104 if x > 0 else -.0104), y, z) @ RZ(90), 16, .0004, tess=0) for z, y in ((-.66, .755), (-1.030, 1.165), (-.93, .79))]
    for f, x in (("L", -.4400), ("R", .4400)): sc.prism([(-z, y) for z, y in ((-.395, TOP - .034), (-.690, TOP - .034), (-.665, .010), (-.445, .010))], .024, "walnut", FACE[f] @ T(x, 0, 0) @ RY(90), .003, 2, tess=.05); sc.box((.032, .010, .245), "brass", FACE[f] @ T(x, .005, -.555), .002, tess=0)
    for s in (-1, 1): a = Vector((s * m_(-.72), 0, -.72)); m = T(a.x, 0, a.z) @ RY(-s * TURN / 2); sc.prism([(-.13, .0), (.13, .0), (.16, .655), (-.15, .655)], .022, "black_metal", m @ RY(90), .003, tess=.06); sc.box((.050, .008, .30), "brass", m @ T(0, .004, 0), .002, tess=0)
    # ---- a rail, walnut slats between the legs, light on the floor, a rail for the feet
    sweep(sc, [(-.450, .660), (-.450, .628), (-.490, .628), (-.490, .660)], "black_metal", (-.430, .430), True, tess=.08); sweep(sc, [(-.5660, .6545), (-.5780, .6545)][::-1], "opal", (-.345, .345), tess=.05)
    zb = -.840
    for f, a, b in (("L", -.325, s_(zb) - .025), ("M", -m_(zb) + .025, m_(zb) - .025), ("R", -s_(zb) + .025, .325)):
        k = int((b - a) / .040); [B.slat(sc, (.560, .026, .016), "walnut", FACE[f] @ T(a + (b - a) * (i + .5) / k, .350, zb) @ RZ(90), .002, tess=.09) for i in range(k)]
        for y in (.095, .605): sc.box((b - a, .018, .010), "black_metal", FACE[f] @ T((a + b) / 2, y, zb - .013), .002, tess=.15)
        sc.rod(FACE[f] @ Vector((a + .02, .165, zb + .16)), FACE[f] @ Vector((b - .05, .165, zb + .16)), .0125, "steel", 18, .003, tess=0)
        for x in (a + .06, b - .09): sc.rod(FACE[f] @ Vector((x, .165, zb + .16)), FACE[f] @ Vector((x, .140, zb + .01)), .0060, "black_metal", 10, tess=0)
    # ---- cables under the screens, down one leg into the floor box
    tr = -.690; sweep(sc, [(tr + .055, .632), (tr + .055, .600), (tr - .055, .600), (tr - .055, .632)][::-1], "black_metal", (-.320, .320), inset=.012, tess=.15); a = Vector((m_(-.72), 0, -.72)); down = T(a.x, 0, a.z) @ RY(-TURN / 2)
    for i, mat in enumerate(("cable_black", "cable_blue", "cable_black", "cable_amber", "cable_black")):
        z = tr + (i - 2) * .013; w = (i - 2) * .013; pts = [B.on("L", -.29, .608, z).translation, B.on("L", 0, .608, z).translation, B.on("L", .24, .608, z).translation, B.on("M", -.22, .608, z).translation, B.on("M", 0, .608, z).translation, B.on("M", .22, .608, z).translation]
        pts += [down @ Vector((-.030, .600, w)), down @ Vector((-.022, .52, w)), down @ Vector((-.022, .30, w)), down @ Vector((-.022, .06, w)), down @ Vector((-.050, .018, w * 1.2)), down @ Vector((-.080, .008, w * 1.2))]; sc.tube(smooth([tuple(p) for p in pts], 6), .0042, mat, seg=7, tess=0)
    for y in (.50, .38, .26, .14): sc.box((.0115, .010, .066), "cable_tie", down @ T(-.022, y, 0), .003, tess=0)
    sc.rbox((.150, .110, .008), .012, "steel", down @ T(-.105, .004, 0) @ RX(-90), .002, tess=0)

def things(sc):
    """What lies on the wood, each its own group: the game decides which desk gets which."""
    keep = sc.group; on = lambda q, a=0: FACE[q[0]] @ T(q[1], TOP, q[2]) @ RY(a)
    sc.group = "mug"
    with sc.at(on(MUG)): sc.cyl(.048, .003, "leather", T(0, .0015, 0), 40, .001, tess=0); P.mug(sc, T(0, .003, 0), "mug_blue", 215)
    sc.group = "headset"; P.headset(sc, on(SET, 24) @ T(0, .001, 0) @ S(.82)); sc.group = "phone"
    was = B.con; B.con = lambda f, x, v, up=0.0: on(PHONE, 0); g = B.GROUPS.get("phone_1"); B.GROUPS["phone_1"] = ("L", 0, 0, .146, .176); B.phone(sc, "phone_1"); B.con = was; B.GROUPS["phone_1"] = g
    sc.group = keep

def lights():
    """r daylight through the windows, g the lamps of the room, b the lines of light in the desk. In the frame of the desk; the middle of the room is 5.5 m behind the seat."""
    out = {"r": [], "g": [], "b": []}; at = lambda x, y, z: (x + .25, y, z + 5.52)
    for i in range(8): a = math.radians(45 * i); out["r"].append(dict(kind="area", at=at(7.1 * math.sin(a), 2.25, -7.1 * math.cos(a)), size=(5.4, 2.4), power=220, to=(-math.sin(a), -.10, math.cos(a))))
    out["g"] = [dict(kind="area", at=at(-.25, 3.4, -4.6), size=(5.0, 1.0), power=70, to=(0, -1, .10)), dict(kind="area", at=at(0, 3.5, 0), size=(9, 9), power=110, to=(0, -1, 0))]
    lip = go(B1, BT, .006, .014); ft = go(S0, ST, -.012)
    for f, a, b in (("L", -.33, .33), ("M", -.27, .27), ("R", -.33, .33)):
        for i in range(3):
            x = a + (b - a) * (i + .5) / 3; w = (b - a) / 3; r3 = FACE[f].to_3x3()
            out["b"] += [dict(kind="area", at=tuple(FACE[f] @ Vector((x, lip[1], lip[0]))), size=(w, .006), power=2.4, to=tuple(r3 @ Vector((0, -.78, .62)))), dict(kind="area", at=tuple(FACE[f] @ Vector((x, ft[1] - .004, ft[0] + .008))), size=(w, .005), power=.55, to=tuple(r3 @ Vector((0, -.35, 1)))),
                         dict(kind="area", at=tuple(FACE[f] @ Vector((x, .6530, -.572))), size=(w, .012), power=.85, to=(0, -1, 0))]
    return out

AIM = {"r": .155, "g": .115, "b": .27}                              # what the wood in front of the middle screen gets, like the desks of the room
def main():
    patch_layout(); X = ROOT + "/tower/station_places.gd"
    with open(X, "w") as F:
        F.write("class_name StationPlaces\nextends RefCounted\n## GENERATED by tools/make_station_desk.py, do not edit. The curved desks of the four stations: where they stand, in the frame of the tower. A place is [origin, x, y, z axis] as 12 numbers.\n")
        F.write("const TOP := %s\nconst EYE := %s\nconst DESKS := {%s}\n" % (TOP, EYE, ", ".join('"%s": %s' % (s, twelve(base(s))) for s in STAND)))
        F.write("## which screen of the game stands where on the desk\nconst SCREENS := {%s}\n" % ", ".join('"%s": {%s}' % (s, ", ".join('"%s": "%s"' % kv for kv in d.items())) for s, d in STATIONS.items()))
        F.write("## the bare metal under the voice panel, 0.36 x 0.10 m, in the frame of the desk; y runs up the slope, z comes out of the metal\nconst PLATE := %s\n" % twelve(FACE["L"] @ T(SCREENS["voice"][1], *mid(S0, S1)[::-1]) @ RX(-(90 - ST))))
        F.write("## the middle of the slope between two faces, above the speakers: the clock and the lamps; z comes out of the metal\nconst CORNERS := {\"L\": %s, \"R\": %s}\n" % (twelve(in_corner(-1, UP) @ T(0, 0, FRONT_)), twelve(in_corner(1, UP) @ T(0, 0, FRONT_))))
        def box(f, w, h, d, z, y, t=90.0): return "[[%.3f, %.3f, %.3f], %s]" % (w, h, d, twelve(FACE[f] @ T(0, y, z) @ RX(-(90 - t))))
        g = go(mid(S0, B1), 48, 0, -.045); W = {"L": .74, "M": .64, "R": .74}     # a thin slab behind the glass, so that a hand reaches every screen, and the body below for feet and chairs
        F.write("## solid parts: size, place\nconst BOXES := [%s]\n" % ", ".join(q for f in "LMR" for q in (box(f, W[f], .640, .03, *g, 48.0), box(f, W[f], .66, .26, -.800, .33))))
        F.write("\nstatic func at(a: Array) -> Transform3D: return Transform3D(Basis(Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8]), Vector3(a[9], a[10], a[11])), Vector3(a[0], a[1], a[2]))\n")
    top = max(go(B1, BT, .012, .020)[1], go(B1, BT, .014)[1]); print("highest point %.3f at %.3f: %.1f degrees below the horizon" % (top, B1[0], math.degrees(math.atan2(EYE - top, -B1[0]))))
    if "--places" in sys.argv: return
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = Scene(); sc.group = "desk"; samples = next((int(a.split("=")[1]) for a in sys.argv if a.startswith("--samples=")), 48)
    desk(sc); B.mic(sc); things(sc); sc.group = "aux"; sc.box((8, .02, 7), "aux_floor", T(0, -.01, 1.2), 0, tess=.4)
    obs = build_objects(sc); print("triangles", {g: sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items() if n.startswith(g + "__")) for g in sorted({n.split("__")[0] for n in obs})}, flush=True)
    import make_plant_kit as K
    solo = {"mug", "headset", "phone"}
    if "--nobake" in sys.argv: res = {o: np.tile(np.array([.15, .12, .05], np.float32), (len(o.data.loops), 1)) for o in obs.values()}
    else:
        res = K.bake(obs, {}, lights(), samples, B.ALBEDO, solo); K.denoise(obs, res, {"walnut": .04, "black_metal": .05, "leather": .03})
        q = np.concatenate([res[o][up & (np.abs(co[:, 0]) < .16) & (co[:, 2] > TOP - .003) & (co[:, 1] < .60)] for o, co, up in B.flat(obs, ("desk__walnut",))]); print("on the wood before", q.mean(0).round(4), len(q))
        k = np.array([AIM[c] / max(q[:, i].mean(), 1e-6) for i, c in enumerate("rgb")], np.float32); print("scaled by", k.round(3))
        for n, o in obs.items():
            if n.split("__")[0] not in solo: res[o] = res[o] * k
    for n, o in obs.items():
        a = np.ones((len(o.data.loops), 4), np.float32); a[:, :3] = np.sqrt(np.clip(res[o], 0, 1)); at = o.data.color_attributes.new("bake", "FLOAT_COLOR", "CORNER"); at.data.foreach_set("color", a.ravel()); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
    for ob in list(bpy.data.objects):
        if ob.type != "MESH" or ob.name.startswith("aux__") or ob not in obs.values(): bpy.data.objects.remove(ob)
    out = ROOT + "/assets/tower/station_desk.glb"
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_normals=True, export_tangents=False, export_texcoords=True, export_materials="PLACEHOLDER", export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_animations=False)
    print("kB", os.path.getsize(out) // 1024)

if __name__ == "__main__": main()
